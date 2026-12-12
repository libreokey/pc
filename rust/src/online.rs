//! Pure-Rust online protocol bridge, registration Proof-of-Work solver, quick-chat catalog,
//! achievement metadata/badge formatting, and authoritative `PlayerView` -> 2D table projection.
//!
//! Kept decoupled from Godot bindings so every codec path, PoW vector, room code validator,
//! catalog entry, and online view projection is directly verifiable via `cargo test`.

use std::collections::{HashMap, HashSet};
use std::sync::Arc;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::mpsc::{self, Receiver, TryRecvError};
use std::time::Instant;

use libreokey_101::{Okey101Action, TurnPhase as Okey101TurnPhase};
use libreokey_achievements::{
    AchievementCatalog, AchievementCategory, AchievementScope, AchievementTier,
    RarestBadgeSelection, RarityTier,
};
use libreokey_ai::{AiDifficulty, SuggestedAction, suggest_classic_hint, suggest_okey101_hint};
use libreokey_classic::{ClassicAction, TurnPhase as ClassicTurnPhase, validate_winning_hand};
use libreokey_core::{
    Indicator, PlayMode, Rack, RackSlot, Seat, SeededRng, Tile, TileId, VariantId,
};
use libreokey_protocol::{
    ClientEnvelope, ClientMessage, DEFAULT_QUICK_CHAT_COOLDOWN_MS, PROTOCOL_VERSION, ProtocolError,
    QuickChatPhrase, RequestId, RoomCode, SeatOccupant, ServerEnvelope,
    TableSnapshot as ProtocolTableSnapshot,
};
use libreokey_view::PlayerView;
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};

use crate::core_logic::{BridgeErrorResponse, parse_godot_json};
use crate::session::{
    DiscardGuardResponse, HintResponse, MeldSlotView, PairMeldView, SeatSnapshot, TableMeldView,
    TableSnapshot, TeamScoresView, TileView,
};

/// Domain separator prefix prepended to all registration Proof-of-Work digests.
///
/// Must match `libreokey/server/src/auth/pow.rs` byte-for-byte:
/// `SHA-256("libreokey:register_pow:v1:" || username_normalized || ":" || decimal(pow_nonce))`.
pub const POW_DOMAIN_PREFIX: &str = "libreokey:register_pow:v1:";

/// Maximum PoW leading-zero-bit difficulty solved synchronously by the desktop client.
pub const MAX_SUPPORTED_POW_DIFFICULTY: u8 = 28;

/// Computes the 32-byte SHA-256 Proof-of-Work digest for `(username_normalized, pow_nonce)`.
pub fn pow_digest(username_normalized: &str, pow_nonce: u64) -> [u8; 32] {
    let mut hasher = Sha256::new();
    hasher.update(POW_DOMAIN_PREFIX.as_bytes());
    hasher.update(username_normalized.as_bytes());
    hasher.update(b":");
    hasher.update(pow_nonce.to_string().as_bytes());
    hasher.finalize().into()
}

/// Counts the number of leading zero bits in a 256-bit digest.
pub fn leading_zero_bits(digest: &[u8; 32]) -> u32 {
    let mut total = 0_u32;
    for &byte in digest {
        if byte == 0 {
            total += 8;
        } else {
            total += byte.leading_zeros();
            break;
        }
    }
    total
}

/// Verifies whether `pow_nonce` satisfies `difficulty` leading zero bits for `username_normalized`.
pub fn verify_pow(username_normalized: &str, pow_nonce: u64, difficulty: u8) -> bool {
    if difficulty == 0 {
        return true;
    }
    let digest = pow_digest(username_normalized, pow_nonce);
    leading_zero_bits(&digest) >= u32::from(difficulty)
}

/// Solves for the lowest `pow_nonce` satisfying `difficulty` leading zero bits for `username`.
///
/// Normalizes `username` via trimming and ASCII lowercasing, matching `libreokey/server`.
pub fn solve_pow_nonce(username: &str, difficulty: u8) -> u64 {
    if difficulty == 0 {
        return 0;
    }
    let normalized = username.trim().to_ascii_lowercase();
    for nonce in 0..=u64::MAX {
        if verify_pow(&normalized, nonce, difficulty) {
            return nonce;
        }
    }
    unreachable!("256-bit SHA-256 search space always finds a nonce for difficulty <= 28")
}

/// Cancellable variant of [`solve_pow_nonce`] used by [`AsyncPowSolver`] on a pure-Rust worker
/// thread (never touching Godot FFI bindings off the main thread).
pub fn solve_pow_nonce_cancellable(
    username: &str,
    difficulty: u8,
    cancel: &AtomicBool,
) -> Option<u64> {
    if difficulty == 0 {
        return (!cancel.load(Ordering::Relaxed)).then_some(0);
    }
    let normalized = username.trim().to_ascii_lowercase();
    for nonce in 0..=u64::MAX {
        if (nonce & 0x0FFF) == 0 && cancel.load(Ordering::Relaxed) {
            return None;
        }
        if verify_pow(&normalized, nonce, difficulty) {
            return Some(nonce);
        }
    }
    None
}

/// Bridge helper returning the decimal `pow_nonce` string (or empty string on invalid difficulty).
pub fn solve_registration_pow(username: &str, difficulty: i32) -> String {
    if difficulty < 0 || difficulty > i32::from(MAX_SUPPORTED_POW_DIFFICULTY) {
        return String::new();
    }
    let nonce = solve_pow_nonce(username, difficulty as u8);
    nonce.to_string()
}

/// Response returned by [`AsyncPowSolver::start_json`].
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct PowAsyncStartResponse {
    pub ok: bool,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub error: Option<String>,
}

/// Response returned by [`AsyncPowSolver::poll_json`].
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct PowAsyncPollResponse {
    pub status: String,
    pub ok: bool,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub nonce: Option<String>,
    pub elapsed_ms: u64,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub error: Option<String>,
}

#[derive(Debug)]
struct PowJobOutcome {
    nonce: Option<u64>,
    elapsed_ms: u64,
}

/// Pure-Rust background registration PoW solver.
///
/// Runs SHA-256 nonce search on a standard Rust OS thread (`std::thread::Builder`) with zero
/// Godot FFI calls off the main thread, and exposes non-blocking polling for `_process()`.
#[derive(Debug, Default)]
pub struct AsyncPowSolver {
    cancel_flag: Option<Arc<AtomicBool>>,
    receiver: Option<Receiver<PowJobOutcome>>,
    started_at: Option<Instant>,
}

impl AsyncPowSolver {
    pub fn new() -> Self {
        Self::default()
    }

    /// Cancels any previous job and starts a new background PoW search on a pure-Rust thread.
    pub fn start_json(&mut self, username: &str, difficulty: i32) -> String {
        self.cancel();

        if difficulty < 0 || difficulty > i32::from(MAX_SUPPORTED_POW_DIFFICULTY) {
            return serde_json::to_string(&PowAsyncStartResponse {
                ok: false,
                error: Some(format!(
                    "unsupported pow difficulty {difficulty} (expected 0..={MAX_SUPPORTED_POW_DIFFICULTY})"
                )),
            })
            .expect("pow start error serializes");
        }

        let diff_u8 = difficulty as u8;
        let user_owned = username.to_owned();
        let cancel = Arc::new(AtomicBool::new(false));
        let worker_cancel = Arc::clone(&cancel);
        let (tx, rx) = mpsc::channel();
        let started = Instant::now();

        match std::thread::Builder::new()
            .name("libreokey-pow".to_owned())
            .spawn(move || {
                let nonce = solve_pow_nonce_cancellable(&user_owned, diff_u8, &worker_cancel);
                let elapsed_ms = u64::try_from(started.elapsed().as_millis()).unwrap_or(u64::MAX);
                let _ = tx.send(PowJobOutcome { nonce, elapsed_ms });
            }) {
            Ok(_) => {
                self.cancel_flag = Some(cancel);
                self.receiver = Some(rx);
                self.started_at = Some(started);
                serde_json::to_string(&PowAsyncStartResponse {
                    ok: true,
                    error: None,
                })
                .expect("pow start response serializes")
            }
            Err(err) => serde_json::to_string(&PowAsyncStartResponse {
                ok: false,
                error: Some(format!("failed to spawn PoW worker thread: {err}")),
            })
            .expect("pow start error serializes"),
        }
    }

    /// Non-blocking poll invoked from Godot's main thread (`_process`).
    pub fn poll_json(&mut self) -> String {
        let Some(rx) = self.receiver.as_ref() else {
            return serde_json::to_string(&PowAsyncPollResponse {
                status: "idle".to_owned(),
                ok: false,
                nonce: None,
                elapsed_ms: 0,
                error: None,
            })
            .expect("pow poll idle serializes");
        };

        let elapsed_now = self
            .started_at
            .map(|t| u64::try_from(t.elapsed().as_millis()).unwrap_or(u64::MAX))
            .unwrap_or(0);

        match rx.try_recv() {
            Ok(outcome) => {
                self.cancel_flag = None;
                self.receiver = None;
                self.started_at = None;
                match outcome.nonce {
                    Some(nonce) => serde_json::to_string(&PowAsyncPollResponse {
                        status: "done".to_owned(),
                        ok: true,
                        nonce: Some(nonce.to_string()),
                        elapsed_ms: outcome.elapsed_ms,
                        error: None,
                    })
                    .expect("pow poll done serializes"),
                    None => serde_json::to_string(&PowAsyncPollResponse {
                        status: "done".to_owned(),
                        ok: false,
                        nonce: None,
                        elapsed_ms: outcome.elapsed_ms,
                        error: Some("pow_cancelled".to_owned()),
                    })
                    .expect("pow poll cancelled serializes"),
                }
            }
            Err(TryRecvError::Empty) => serde_json::to_string(&PowAsyncPollResponse {
                status: "running".to_owned(),
                ok: true,
                nonce: None,
                elapsed_ms: elapsed_now,
                error: None,
            })
            .expect("pow poll running serializes"),
            Err(TryRecvError::Disconnected) => {
                self.cancel_flag = None;
                self.receiver = None;
                self.started_at = None;
                serde_json::to_string(&PowAsyncPollResponse {
                    status: "done".to_owned(),
                    ok: false,
                    nonce: None,
                    elapsed_ms: elapsed_now,
                    error: Some("pow_worker_disconnected".to_owned()),
                })
                .expect("pow poll disconnected serializes")
            }
        }
    }

    /// Signals any active background PoW thread to stop and detaches it.
    pub fn cancel(&mut self) {
        if let Some(flag) = self.cancel_flag.take() {
            flag.store(true, Ordering::Relaxed);
        }
        self.receiver = None;
        self.started_at = None;
    }
}

impl Drop for AsyncPowSolver {
    fn drop(&mut self) {
        self.cancel();
    }
}

/// Validates and normalizes an `OKY-XXXX` room code via [`RoomCode`], returning canonical uppercase
/// form on success or empty string if invalid.
pub fn validate_room_code(raw_code: &str) -> String {
    RoomCode::parse(raw_code)
        .map(|code| code.as_str().to_owned())
        .unwrap_or_default()
}

/// Response returned by [`encode_client_envelope_json`].
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct EncodedEnvelopeResponse {
    pub ok: bool,
    pub protocol_version: u16,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub request_id: Option<u64>,
    pub wire_json: String,
}

/// Validates a serialized [`ClientMessage`] and wraps it in a [`ClientEnvelope`] stamped with
/// [`PROTOCOL_VERSION`].
pub fn encode_client_envelope_json(request_id: i64, message_json: &str) -> String {
    let message: ClientMessage = match parse_godot_json(message_json) {
        Ok(msg) => msg,
        Err(err) => {
            return serde_json::to_string(&BridgeErrorResponse {
                ok: false,
                error: format!("invalid client message JSON: {err}"),
            })
            .expect("error serializes");
        }
    };

    let req_id = if request_id > 0 {
        Some(RequestId(request_id as u64))
    } else {
        None
    };

    let envelope = match req_id {
        Some(id) => ClientEnvelope::with_request_id(id, message),
        None => ClientEnvelope::new(message),
    };

    match envelope.to_json() {
        Ok(wire_json) => serde_json::to_string(&EncodedEnvelopeResponse {
            ok: true,
            protocol_version: PROTOCOL_VERSION,
            request_id: req_id.map(RequestId::value),
            wire_json,
        })
        .expect("encoded response serializes"),
        Err(err) => serde_json::to_string(&BridgeErrorResponse {
            ok: false,
            error: format!("failed to encode client envelope: {err}"),
        })
        .expect("error serializes"),
    }
}

/// Response returned by [`decode_server_envelope_json`] on success.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct DecodedServerEnvelopeResponse {
    pub ok: bool,
    pub protocol_version: u16,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub request_id: Option<u64>,
    pub message_type: String,
    pub payload: serde_json::Value,
    pub envelope: ServerEnvelope,
}

/// Structured error response returned by [`decode_server_envelope_json`] on failure.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct DecodeEnvelopeErrorResponse {
    pub ok: bool,
    pub error_kind: String,
    pub error: String,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub expected_version: Option<u16>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub received_version: Option<u16>,
}

/// Decodes a raw server JSON frame into a validated [`ServerEnvelope`] enforcing
/// [`PROTOCOL_VERSION`].
pub fn decode_server_envelope_json(raw_json: &str) -> String {
    match ServerEnvelope::from_json(raw_json) {
        Ok(envelope) => {
            let msg_value =
                serde_json::to_value(&envelope.message).expect("server message serializes");
            let message_type = msg_value
                .get("type")
                .and_then(serde_json::Value::as_str)
                .unwrap_or("unknown")
                .to_owned();
            let payload = msg_value
                .get("payload")
                .cloned()
                .unwrap_or(serde_json::Value::Null);

            serde_json::to_string(&DecodedServerEnvelopeResponse {
                ok: true,
                protocol_version: envelope.protocol_version,
                request_id: envelope.request_id.map(RequestId::value),
                message_type,
                payload,
                envelope,
            })
            .expect("decoded response serializes")
        }
        Err(ProtocolError::UnsupportedProtocolVersion { expected, received }) => {
            serde_json::to_string(&DecodeEnvelopeErrorResponse {
                ok: false,
                error_kind: "unsupported_protocol_version".to_owned(),
                error: format!("unsupported protocol version {received} (expected {expected})"),
                expected_version: Some(expected),
                received_version: Some(received),
            })
            .expect("decode error serializes")
        }
        Err(err) => serde_json::to_string(&DecodeEnvelopeErrorResponse {
            ok: false,
            error_kind: "decode_error".to_owned(),
            error: err.to_string(),
            expected_version: None,
            received_version: None,
        })
        .expect("decode error serializes"),
    }
}

/// Curated Quick Chat phrase item serialized for the PC client UI.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct QuickChatPhraseEntry {
    pub id: String,
    pub i18n_key: String,
    pub tr: String,
    pub en: String,
}

/// Response returned by [`list_quick_chat_phrases_json`].
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct QuickChatCatalogResponse {
    pub ok: bool,
    pub default_cooldown_ms: u64,
    pub phrases: Vec<QuickChatPhraseEntry>,
}

/// Lists all 12 curated [`QuickChatPhrase::ALL`] presets with TR/EN text and i18n keys.
pub fn list_quick_chat_phrases_json() -> String {
    let phrases = QuickChatPhrase::ALL
        .into_iter()
        .map(|phrase| QuickChatPhraseEntry {
            id: phrase.as_str().to_owned(),
            i18n_key: phrase.i18n_key().to_owned(),
            tr: phrase.tr().to_owned(),
            en: phrase.en().to_owned(),
        })
        .collect();

    serde_json::to_string(&QuickChatCatalogResponse {
        ok: true,
        default_cooldown_ms: DEFAULT_QUICK_CHAT_COOLDOWN_MS,
        phrases,
    })
    .expect("quick chat catalog serializes")
}

/// Achievement catalog entry serialized for the PC client achievements drawer and unlock toasts.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AchievementCatalogEntry {
    pub id: String,
    pub title_key: String,
    pub description_key: String,
    pub scope: AchievementScope,
    pub category: AchievementCategory,
    pub tier: AchievementTier,
    pub badge_icon: String,
    pub hidden: bool,
    pub target_progress: u32,
    pub online_eligible: bool,
    pub local_eligible: bool,
}

/// Response returned by [`list_achievements_catalog_json`].
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AchievementsCatalogResponse {
    pub ok: bool,
    pub count: usize,
    pub achievements: Vec<AchievementCatalogEntry>,
}

/// Lists all 27 standard [`AchievementCatalog::standard()`] definitions with scope/tier metadata.
pub fn list_achievements_catalog_json() -> String {
    let catalog = AchievementCatalog::standard();
    let achievements: Vec<AchievementCatalogEntry> = catalog
        .all()
        .map(|def| AchievementCatalogEntry {
            id: def.id.as_str().to_owned(),
            title_key: def.title_key.to_string(),
            description_key: def.description_key.to_string(),
            scope: def.scope,
            category: def.category,
            tier: def.tier,
            badge_icon: def.badge_icon.to_string(),
            hidden: def.hidden,
            target_progress: def.target_progress,
            online_eligible: def.scope.is_online_eligible(),
            local_eligible: def.scope.is_local_eligible(),
        })
        .collect();

    serde_json::to_string(&AchievementsCatalogResponse {
        ok: true,
        count: achievements.len(),
        achievements,
    })
    .expect("achievements catalog serializes")
}

/// Formatted rarest online achievement badge for profile headers and online table nameplates.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct FormattedRarestBadgeResponse {
    pub ok: bool,
    pub achievement_id: String,
    pub title_key: String,
    pub description_key: String,
    pub badge_icon: String,
    pub tier: AchievementTier,
    pub rarity: RarityTier,
    pub rarity_label_key: String,
    pub unlock_percentage: f64,
    pub unlock_percentage_text: String,
    pub unlocked_players: u64,
    pub active_players: u64,
}

/// Formats a serialized [`RarestBadgeSelection`] with catalog metadata and rounded rarity percentage.
pub fn format_rarest_badge_json(badge_json: &str) -> String {
    let badge: RarestBadgeSelection = match parse_godot_json(badge_json) {
        Ok(value) => value,
        Err(err) => {
            return serde_json::to_string(&BridgeErrorResponse {
                ok: false,
                error: format!("invalid rarest badge JSON: {err}"),
            })
            .expect("error serializes");
        }
    };

    let def = badge.achievement_id.definition();
    let pct = badge.unlock_rate.percentage();
    let unlock_percentage_text = if pct < 1.0 && pct > 0.0 {
        format!("{pct:.2}%")
    } else {
        format!("{pct:.1}%")
    };

    serde_json::to_string(&FormattedRarestBadgeResponse {
        ok: true,
        achievement_id: badge.achievement_id.as_str().to_owned(),
        title_key: def.title_key.to_string(),
        description_key: def.description_key.to_string(),
        badge_icon: badge.badge_icon.to_string(),
        tier: badge.tier,
        rarity: badge.rarity,
        rarity_label_key: badge.rarity.label_key().to_owned(),
        unlock_percentage: pct,
        unlock_percentage_text,
        unlocked_players: badge.unlock_rate.unlocked_players,
        active_players: badge.unlock_rate.active_players,
    })
    .expect("formatted badge serializes")
}

// -----------------------------------------------------------------------------
// Authoritative Online PlayerView -> Local 2D Table Snapshot & Visual Rack State
// -----------------------------------------------------------------------------

/// Client-side state for an active online match, keeping the player's local 2-row visual rack
/// arrangement intact across authoritative `MatchStateSync` / `Reconnected` updates.
#[derive(Debug, Default)]
pub struct OnlineMatchViewState {
    table: Option<ProtocolTableSnapshot>,
    view: Option<PlayerView>,
    visual_rack: Option<Rack>,
}

impl OnlineMatchViewState {
    pub fn new() -> Self {
        Self::default()
    }

    /// Synchronizes an authoritative [`ProtocolTableSnapshot`] and [`PlayerView`] from the server,
    /// reconciling the player's local 2-row rack layout and returning a [`TableSnapshot`] JSON
    /// compatible with `game_table.gd`.
    pub fn sync_view_json(&mut self, table_json: &str, view_json: &str) -> String {
        let table: ProtocolTableSnapshot = match parse_godot_json(table_json) {
            Ok(t) => t,
            Err(err) => {
                return serde_json::to_string(&BridgeErrorResponse {
                    ok: false,
                    error: format!("invalid protocol table snapshot JSON: {err}"),
                })
                .expect("error serializes");
            }
        };

        let view: PlayerView = match parse_godot_json(view_json) {
            Ok(v) => v,
            Err(err) => {
                return serde_json::to_string(&BridgeErrorResponse {
                    ok: false,
                    error: format!("invalid PlayerView JSON: {err}"),
                })
                .expect("error serializes");
            }
        };

        let is_same_table = self
            .table
            .as_ref()
            .is_some_and(|prev| prev.table_id == table.table_id);

        let target_dims = view.my_rack().dimensions();
        let next_visual = if is_same_table
            && let Some(prev_rack) = self.visual_rack.as_ref()
            && prev_rack.dimensions() == target_dims
        {
            reconcile_visual_rack(prev_rack, view.my_rack())
        } else {
            view.my_rack().clone()
        };

        self.table = Some(table);
        self.view = Some(view);
        self.visual_rack = Some(next_visual);

        self.build_snapshot_json()
    }

    /// Reorders or swaps a tile on the player's local 2-row online rack without changing server state.
    pub fn move_rack_tile_json(
        &mut self,
        from_row: i32,
        from_col: i32,
        to_row: i32,
        to_col: i32,
    ) -> String {
        let Some(rack) = self.visual_rack.as_mut() else {
            return err_json("no active online match view");
        };
        let (Ok(fr), Ok(fc), Ok(tr), Ok(tc)) = (
            u8::try_from(from_row),
            u8::try_from(from_col),
            u8::try_from(to_row),
            u8::try_from(to_col),
        ) else {
            return err_json("rack coordinates must be valid non-negative indices");
        };

        let from = RackSlot::new(fr, fc);
        let to = RackSlot::new(tr, tc);
        if let Err(err) = rack.move_or_swap(from, to) {
            return err_json(err.to_string());
        }
        self.build_snapshot_json()
    }

    /// Sorts the player's local 2-row online rack (`"runs"` or `"sets"`).
    pub fn sort_rack_json(&mut self, mode: &str) -> String {
        let (Some(view), Some(rack)) = (self.view.as_ref(), self.visual_rack.as_mut()) else {
            return err_json("no active online match view");
        };
        let indicator = view.indicator();
        match mode.trim().to_ascii_lowercase().as_str() {
            "runs" | "seri" => rack.sort_for_runs(Some(&indicator)),
            "sets" | "groups" | "per" => rack.sort_for_sets(Some(&indicator)),
            other => return err_json(format!("unsupported sort mode '{other}'")),
        }
        self.build_snapshot_json()
    }

    /// Evaluates local 101 move-guard / Classic finish risk for `tile_id` strictly against the
    /// viewer-scoped [`PlayerView`].
    pub fn check_discard_guard_json(&self, tile_id: i32) -> String {
        let Some(view) = self.view.as_ref() else {
            return err_json("no active online match view");
        };
        let Ok(raw_id) = u8::try_from(tile_id) else {
            return err_json("invalid tile_id");
        };
        let tid = TileId(raw_id);

        match view {
            PlayerView::Classic(classic) => {
                let is_real_okey = classic
                    .my_rack
                    .tiles()
                    .find(|tile| tile.id() == tid)
                    .is_some_and(|tile| classic.indicator.is_real_okey(&tile));
                let would_finish = classic_legal_finish_ids(classic).contains(&raw_id);
                serde_json::to_string(&DiscardGuardResponse {
                    ok: true,
                    variant_id: VariantId::CLASSIC.to_owned(),
                    tile_id: raw_id,
                    is_safe: true,
                    expected_penalty: 0,
                    is_playable_on_table: false,
                    playable_targets: Vec::new(),
                    is_real_okey_discard: is_real_okey,
                    would_finish_round: would_finish,
                    reasons: Vec::new(),
                })
                .expect("classic guard serializes")
            }
            PlayerView::Okey101(o101) => match o101.check_discard_risk(tid) {
                Ok(report) => serde_json::to_string(&DiscardGuardResponse {
                    ok: true,
                    variant_id: VariantId::OKEY_101.to_owned(),
                    tile_id: report.tile_id.value(),
                    is_safe: report.is_safe,
                    expected_penalty: report.expected_penalty,
                    is_playable_on_table: report.is_playable_on_table,
                    playable_targets: report.playable_targets,
                    is_real_okey_discard: report.is_real_okey_discard,
                    would_finish_round: report.would_finish_round,
                    reasons: report.reasons,
                })
                .expect("101 guard serializes"),
                Err(err) => err_json(err.to_string()),
            },
        }
    }

    /// Generates a zero-leakage tactical hint from the synced [`PlayerView`] via `libreokey-ai`.
    pub fn get_hint_json(&self) -> String {
        let Some(view) = self.view.as_ref() else {
            return err_json("no active online match view");
        };
        if view.is_finished() {
            return serde_json::to_string(&HintResponse {
                ok: true,
                variant_id: view.variant_id().to_owned(),
                hint_key: "HINT_ROUND_FINISHED".to_owned(),
                risky_count: 0,
                recommended_tile_id: None,
                playable_meld_ids: Vec::new(),
                action: None,
                reason: None,
                reason_key: String::new(),
                summary_tr: String::new(),
                summary_en: String::new(),
                confidence: 0,
                target_seat: Some(view.viewer()),
            })
            .expect("hint serializes");
        }
        if !view.is_my_turn() {
            return serde_json::to_string(&HintResponse {
                ok: true,
                variant_id: view.variant_id().to_owned(),
                hint_key: "HINT_WAIT_OPPONENT".to_owned(),
                risky_count: 0,
                recommended_tile_id: None,
                playable_meld_ids: Vec::new(),
                action: None,
                reason: None,
                reason_key: String::new(),
                summary_tr: String::new(),
                summary_en: String::new(),
                confidence: 0,
                target_seat: Some(view.viewer()),
            })
            .expect("hint serializes");
        }

        let mut hint_rng =
            SeededRng::from_u64((u64::from(view.turn_number()) << 8) ^ 0x4F4E_4C49_4E45u64);

        let response = match view {
            PlayerView::Classic(classic) => match suggest_classic_hint(classic, &mut hint_rng) {
                Ok(hint) => {
                    let rec_tile = match hint.action {
                        ClassicAction::Discard(tid)
                        | ClassicAction::FinishRound { discard_tile: tid } => Some(tid.value()),
                        _ => None,
                    };
                    HintResponse {
                        ok: true,
                        variant_id: VariantId::CLASSIC.to_owned(),
                        hint_key: "HINT_DISCARD_SAFE".to_owned(),
                        risky_count: 0,
                        recommended_tile_id: rec_tile,
                        playable_meld_ids: Vec::new(),
                        action: Some(SuggestedAction::Classic(hint.action)),
                        reason: Some(hint.reason),
                        reason_key: hint.reason_key.to_owned(),
                        summary_tr: hint.summary_tr,
                        summary_en: hint.summary_en,
                        confidence: hint.confidence,
                        target_seat: Some(classic.viewer),
                    }
                }
                Err(err) => return err_json(err.to_string()),
            },
            PlayerView::Okey101(o101) => {
                let risky_count = o101.discard_risks().len();
                match suggest_okey101_hint(o101, &mut hint_rng) {
                    Ok(hint) => {
                        let (rec_tile, playable_meld_ids) = match &hint.action {
                            Okey101Action::Discard(tid) => (Some(tid.value()), Vec::new()),
                            Okey101Action::LayOff {
                                tile_id,
                                target_meld_id,
                                ..
                            } => (Some(tile_id.value()), vec![target_meld_id.value()]),
                            _ => (None, Vec::new()),
                        };
                        HintResponse {
                            ok: true,
                            variant_id: VariantId::OKEY_101.to_owned(),
                            hint_key: "HINT_DISCARD_SAFE".to_owned(),
                            risky_count,
                            recommended_tile_id: rec_tile,
                            playable_meld_ids,
                            action: Some(SuggestedAction::Okey101(hint.action)),
                            reason: Some(hint.reason),
                            reason_key: hint.reason_key.to_owned(),
                            summary_tr: hint.summary_tr,
                            summary_en: hint.summary_en,
                            confidence: hint.confidence,
                            target_seat: Some(o101.viewer),
                        }
                    }
                    Err(err) => return err_json(err.to_string()),
                }
            }
        };

        serde_json::to_string(&response).expect("hint serializes")
    }

    fn build_snapshot_json(&self) -> String {
        let (Some(table), Some(view), Some(visual_rack)) = (
            self.table.as_ref(),
            self.view.as_ref(),
            self.visual_rack.as_ref(),
        ) else {
            return err_json("no active online match view");
        };

        let snapshot = project_online_table_snapshot(table, view, visual_rack);
        serde_json::to_string(&snapshot).expect("online table snapshot serializes")
    }
}

fn err_json(msg: impl Into<String>) -> String {
    serde_json::to_string(&BridgeErrorResponse {
        ok: false,
        error: msg.into(),
    })
    .expect("error serializes")
}

/// Preserves the player's local 2-row visual rack arrangement when new tiles arrive or discarded
/// tiles leave from the authoritative server `PlayerView`.
fn reconcile_visual_rack(prev_visual: &Rack, server_rack: &Rack) -> Rack {
    let dims = server_rack.dimensions();
    let Ok(mut reconciled) = Rack::new(dims) else {
        return server_rack.clone();
    };
    let server_tiles: HashMap<TileId, Tile> =
        server_rack.tiles().map(|tile| (tile.id(), tile)).collect();
    let mut placed: HashSet<TileId> = HashSet::new();

    for row in 0..dims.rows {
        for col in 0..dims.cols {
            let slot = RackSlot::new(row, col);
            if let Some(prev_tile) = prev_visual.get(slot).ok().flatten()
                && let Some(&fresh_tile) = server_tiles.get(&prev_tile.id())
                && reconciled.place_at(slot, fresh_tile).is_ok()
            {
                placed.insert(fresh_tile.id());
            }
        }
    }

    for tile in server_rack.tiles() {
        if !placed.contains(&tile.id()) {
            let _ = reconciled.push_first_empty(tile);
        }
    }

    reconciled
}

fn serialize_rack_slots(rack: &Rack, indicator: &Indicator) -> Vec<Vec<Option<TileView>>> {
    let dims = rack.dimensions();
    (0..dims.rows)
        .map(|row| {
            (0..dims.cols)
                .map(|col| {
                    rack.get(RackSlot::new(row, col))
                        .ok()
                        .flatten()
                        .map(|tile| TileView::from_tile(&tile, indicator))
                })
                .collect()
        })
        .collect()
}

fn classic_legal_finish_ids(classic: &libreokey_view::ClassicPlayerView) -> Vec<u8> {
    if !classic.is_my_turn() || classic.turn_phase != ClassicTurnPhase::MustDiscard {
        return Vec::new();
    }
    let tiles: Vec<Tile> = classic.my_rack.tiles().collect();
    if tiles.len() != 15 {
        return Vec::new();
    }
    let mut finish_ids = Vec::new();
    for (idx, candidate) in tiles.iter().enumerate() {
        let mut remaining = Vec::with_capacity(14);
        for (j, tile) in tiles.iter().enumerate() {
            if j != idx {
                remaining.push(*tile);
            }
        }
        if validate_winning_hand(&remaining, &classic.indicator).is_some() {
            finish_ids.push(candidate.id().value());
        }
    }
    finish_ids
}

fn seat_meta_from_table(
    table: &ProtocolTableSnapshot,
    seat: Seat,
) -> (String, bool, Option<AiDifficulty>) {
    for entry in &table.seats {
        if entry.seat == seat {
            return match &entry.occupant {
                SeatOccupant::Human { username, .. } => (username.clone(), true, None),
                SeatOccupant::AiBot { difficulty, .. } => {
                    let parsed = match difficulty.trim().to_ascii_lowercase().as_str() {
                        "easy" => AiDifficulty::Easy,
                        "hard" => AiDifficulty::Hard,
                        _ => AiDifficulty::Medium,
                    };
                    (format!("AI ({difficulty})"), false, Some(parsed))
                }
                SeatOccupant::Empty => (String::new(), false, None),
            };
        }
    }
    (String::new(), false, None)
}

fn project_online_table_snapshot(
    table: &ProtocolTableSnapshot,
    view: &PlayerView,
    visual_rack: &Rack,
) -> TableSnapshot {
    let viewer = view.viewer();
    let current_turn = view.current_turn();
    let (current_turn_name, _ct_is_human, _) = seat_meta_from_table(table, current_turn);
    let current_turn_is_local_viewer = current_turn == viewer;
    let default_ai_difficulty = table
        .rules
        .ai_difficulty
        .as_deref()
        .map(|d| match d.trim().to_ascii_lowercase().as_str() {
            "easy" => AiDifficulty::Easy,
            "hard" => AiDifficulty::Hard,
            _ => AiDifficulty::Medium,
        })
        .unwrap_or(AiDifficulty::Medium);

    match view {
        PlayerView::Classic(classic) => {
            let indicator = classic.indicator;
            let play_mode = classic.config.play_mode;
            let seats: Vec<SeatSnapshot> = Seat::ALL
                .into_iter()
                .map(|seat| {
                    let (display_name, is_human, ai_difficulty) = seat_meta_from_table(table, seat);
                    let discard_pile: Vec<TileView> = classic
                        .discard_pile(seat)
                        .iter()
                        .map(|t| TileView::from_tile(t, &indicator))
                        .collect();
                    let top_discard = discard_pile.last().cloned();
                    SeatSnapshot {
                        seat,
                        team: seat.team(),
                        is_partner_of_south: play_mode == PlayMode::Partnership
                            && seat == Seat::North,
                        is_partner_of_viewer: play_mode == PlayMode::Partnership
                            && seat == viewer.partner(),
                        display_name,
                        is_human,
                        ai_difficulty,
                        has_pin: false,
                        tile_count: classic.tile_count(seat),
                        discard_pile,
                        top_discard,
                        has_opened: false,
                        open_kind: None,
                        in_round_penalties: 0,
                        score: classic.config.starting_score,
                    }
                })
                .collect();

            let team_scores = match play_mode {
                PlayMode::Solo => None,
                PlayMode::Partnership => Some(TeamScoresView {
                    team_a: classic.config.starting_score,
                    team_b: classic.config.starting_score,
                }),
            };

            let turn_phase = match classic.turn_phase {
                ClassicTurnPhase::MustDraw => "must_draw",
                ClassicTurnPhase::MustDiscard => "must_discard",
                ClassicTurnPhase::Finished => "finished",
            }
            .to_owned();

            let can_draw_from_stock = classic.is_my_turn()
                && classic.turn_phase == ClassicTurnPhase::MustDraw
                && classic.stock_remaining > 0;
            let can_draw_from_discard = classic.is_my_turn()
                && classic.turn_phase == ClassicTurnPhase::MustDraw
                && classic.drawable_discard().is_some();

            let outcome = classic
                .summary
                .as_ref()
                .map(|s| serde_json::to_value(s).expect("summary serializes"));

            TableSnapshot {
                ok: true,
                variant_id: VariantId::CLASSIC.to_owned(),
                play_mode,
                folding_mode: None,
                seed: 0,
                is_hotseat: false,
                ai_difficulty: default_ai_difficulty,
                viewer_seat: Some(viewer),
                curtain_required: false,
                current_turn_is_human: current_turn_is_local_viewer,
                current_turn_name,
                current_turn_has_pin: false,
                indicator: indicator.face(),
                okey_face: indicator.okey_face(),
                current_turn,
                turn_phase,
                turn_number: classic.turn_number,
                stock_remaining: classic.stock_remaining,
                seats,
                team_scores,
                rack_dimensions: visual_rack.dimensions(),
                south_rack_slots: serialize_rack_slots(visual_rack, &indicator),
                risky_tile_ids: Vec::new(),
                can_declare_indicator: classic.can_declare_indicator(),
                indicator_declared_by: classic.indicator_declared_by,
                legal_finish_tile_ids: classic_legal_finish_ids(classic),
                can_draw_from_stock,
                can_draw_from_discard,
                table_melds: Vec::new(),
                table_pairs: Vec::new(),
                required_series_open_points: None,
                required_pairs_open_count: None,
                turn_drawn_from_discard: None,
                turn_used_discard_tile: false,
                outcome,
            }
        }
        PlayerView::Okey101(o101) => {
            let indicator = o101.indicator;
            let play_mode = o101.config.play_mode;
            let seats: Vec<SeatSnapshot> = Seat::ALL
                .into_iter()
                .map(|seat| {
                    let (display_name, is_human, ai_difficulty) = seat_meta_from_table(table, seat);
                    let discard_pile: Vec<TileView> = o101
                        .discard_pile(seat)
                        .iter()
                        .map(|t| TileView::from_tile(t, &indicator))
                        .collect();
                    let top_discard = discard_pile.last().cloned();
                    let opening = o101.opening(seat);
                    SeatSnapshot {
                        seat,
                        team: seat.team(),
                        is_partner_of_south: play_mode == PlayMode::Partnership
                            && seat == Seat::North,
                        is_partner_of_viewer: play_mode == PlayMode::Partnership
                            && seat == viewer.partner(),
                        display_name,
                        is_human,
                        ai_difficulty,
                        has_pin: false,
                        tile_count: o101.tile_count(seat),
                        discard_pile,
                        top_discard,
                        has_opened: opening.is_some(),
                        open_kind: opening.map(|rec| rec.kind),
                        in_round_penalties: o101.total_penalty_points(seat),
                        score: o101.total_penalty_points(seat),
                    }
                })
                .collect();

            let team_scores = match play_mode {
                PlayMode::Solo => None,
                PlayMode::Partnership => Some(TeamScoresView {
                    team_a: o101.team_penalty_points(libreokey_core::Team::TeamA),
                    team_b: o101.team_penalty_points(libreokey_core::Team::TeamB),
                }),
            };

            let turn_phase = match o101.turn_phase {
                Okey101TurnPhase::MustDraw => "must_draw",
                Okey101TurnPhase::MustDiscard => "must_discard",
                Okey101TurnPhase::Finished => "finished",
            }
            .to_owned();

            let table_melds: Vec<TableMeldView> = o101
                .table_melds
                .iter()
                .map(|meld| TableMeldView {
                    id: meld.id.value(),
                    owner: meld.owner,
                    kind: meld.kind,
                    points: meld.point_value(),
                    slots: meld
                        .slots
                        .iter()
                        .map(|slot| MeldSlotView {
                            tile: TileView::from_tile(&slot.tile, &indicator),
                            represented_face: slot.represented_face,
                            is_wildcard: slot.is_wildcard,
                        })
                        .collect(),
                })
                .collect();

            let table_pairs: Vec<PairMeldView> = o101
                .table_pairs
                .iter()
                .map(|pair| PairMeldView {
                    owner: pair.owner,
                    tiles: [
                        TileView::from_tile(&pair.tiles[0], &indicator),
                        TileView::from_tile(&pair.tiles[1], &indicator),
                    ],
                    represented_face: pair.represented_face,
                })
                .collect();

            let risky_tile_ids: Vec<u8> = o101
                .discard_risks()
                .into_iter()
                .map(|r| r.tile_id.value())
                .collect();

            let can_draw_from_stock = o101.is_my_turn()
                && o101.turn_phase == Okey101TurnPhase::MustDraw
                && o101.stock_remaining > 0;
            let can_draw_from_discard = o101.is_my_turn()
                && o101.turn_phase == Okey101TurnPhase::MustDraw
                && o101.drawable_discard().is_some();

            let outcome = o101
                .summary
                .as_ref()
                .map(|s| serde_json::to_value(s).expect("summary serializes"));

            TableSnapshot {
                ok: true,
                variant_id: VariantId::OKEY_101.to_owned(),
                play_mode,
                folding_mode: Some(o101.config.folding),
                seed: 0,
                is_hotseat: false,
                ai_difficulty: default_ai_difficulty,
                viewer_seat: Some(viewer),
                curtain_required: false,
                current_turn_is_human: current_turn_is_local_viewer,
                current_turn_name,
                current_turn_has_pin: false,
                indicator: indicator.face(),
                okey_face: indicator.okey_face(),
                current_turn,
                turn_phase,
                turn_number: o101.turn_number,
                stock_remaining: o101.stock_remaining,
                seats,
                team_scores,
                rack_dimensions: visual_rack.dimensions(),
                south_rack_slots: serialize_rack_slots(visual_rack, &indicator),
                risky_tile_ids,
                can_declare_indicator: false,
                indicator_declared_by: None,
                legal_finish_tile_ids: Vec::new(),
                can_draw_from_stock,
                can_draw_from_discard,
                table_melds,
                table_pairs,
                required_series_open_points: Some(o101.required_series_open_points()),
                required_pairs_open_count: Some(o101.required_pairs_open_count()),
                turn_drawn_from_discard: o101.must_use_discard_tile.map(TileId::value),
                turn_used_discard_tile: o101.must_use_discard_tile.is_none(),
                outcome,
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use libreokey_achievements::{AchievementId, UnlockRate};
    use libreokey_classic::{ClassicConfig, ClassicOkey};
    use libreokey_core::OkeyVariant;
    use libreokey_protocol::{
        AccountId, ClientPlatform, ErrorCode, Hello, ProtocolErrorPayload, SeatOccupancy,
        ServerHello, ServerMessage, TableId, TableKind, TableRuleConfig,
    };
    use libreokey_view::project_classic_view;

    #[test]
    fn pow_solver_matches_server_sha256_format_byte_for_byte() {
        assert_eq!(POW_DOMAIN_PREFIX, "libreokey:register_pow:v1:");
        assert_eq!(solve_pow_nonce("Alice", 0), 0);
        assert_eq!(solve_registration_pow("Alice", 0), "0");
        assert_eq!(solve_registration_pow("Alice", -1), "");
        assert_eq!(solve_registration_pow("Alice", 64), "");

        let difficulty = 12_u8;
        let nonce_str = solve_registration_pow("  OkeyMaster  ", i32::from(difficulty));
        let nonce: u64 = nonce_str.parse().expect("valid u64 nonce");

        // Independently recompute using the exact server wire formula:
        // SHA-256("libreokey:register_pow:v1:" || username_normalized || ":" || decimal(pow_nonce))
        let mut hasher = Sha256::new();
        hasher.update(format!("libreokey:register_pow:v1:okeymaster:{nonce}").as_bytes());
        let digest: [u8; 32] = hasher.finalize().into();

        assert!(leading_zero_bits(&digest) >= u32::from(difficulty));
        assert!(verify_pow("okeymaster", nonce, difficulty));
    }

    #[test]
    fn room_code_validation_normalizes_and_rejects_ambiguous_chars() {
        assert_eq!(validate_room_code("  oky-ab23  "), "OKY-AB23");
        assert_eq!(validate_room_code("OKY-K9M7"), "OKY-K9M7");
        // Visually ambiguous characters (0, O, 1, I, L) must be rejected
        assert_eq!(validate_room_code("OKY-0000"), "");
        assert_eq!(validate_room_code("OKY-O1IL"), "");
        assert_eq!(validate_room_code("BAD-AB23"), "");
        assert_eq!(validate_room_code("OKY-AB2"), "");
    }

    #[test]
    fn client_envelope_encode_roundtrips_protocol_version_1() {
        let hello = ClientMessage::Hello(Hello {
            client_platform: ClientPlatform::Linux,
            client_version: "0.1.0".to_owned(),
            locale: "tr-TR".to_owned(),
            device_fingerprint: "dev-fp-123".to_owned(),
        });
        let msg_json = serde_json::to_string(&hello).unwrap();
        let encoded_raw = encode_client_envelope_json(42, &msg_json);
        let encoded: EncodedEnvelopeResponse = serde_json::from_str(&encoded_raw).unwrap();

        assert!(encoded.ok);
        assert_eq!(encoded.protocol_version, PROTOCOL_VERSION);
        assert_eq!(encoded.request_id, Some(42));

        let decoded_env = ClientEnvelope::from_json(&encoded.wire_json).unwrap();
        assert_eq!(decoded_env.protocol_version, 1);
        assert_eq!(decoded_env.request_id, Some(RequestId(42)));
        assert_eq!(decoded_env.message, hello);
    }

    #[test]
    fn server_envelope_decode_handles_valid_error_and_version_mismatch() {
        let server_env = ServerEnvelope::reply(
            Some(RequestId(7)),
            ServerMessage::ServerHello(ServerHello {
                server_name: "LibreOkey Official".to_owned(),
                server_version: "0.1.0".to_owned(),
                is_official: true,
                supported_variants: vec![
                    VariantId::new("classic").unwrap(),
                    VariantId::new("okey101").unwrap(),
                ],
                pow_difficulty: 16,
                inactive_account_ttl_days: 180,
            }),
        );
        let wire = server_env.to_json().unwrap();
        let decoded_raw = decode_server_envelope_json(&wire);
        let decoded: DecodedServerEnvelopeResponse = serde_json::from_str(&decoded_raw).unwrap();

        assert!(decoded.ok);
        assert_eq!(decoded.protocol_version, 1);
        assert_eq!(decoded.request_id, Some(7));
        assert_eq!(decoded.message_type, "server_hello");
        assert_eq!(decoded.payload["pow_difficulty"], 16);

        // Structured UsernameTaken with suggestions
        let err_env = ServerEnvelope::reply(
            Some(RequestId(8)),
            ServerMessage::Error(
                ProtocolErrorPayload::from_code(ErrorCode::UsernameTaken)
                    .with_suggestions(["deniz_42", "deniz_okey"]),
            ),
        );
        let decoded_err_raw = decode_server_envelope_json(&err_env.to_json().unwrap());
        let decoded_err: DecodedServerEnvelopeResponse =
            serde_json::from_str(&decoded_err_raw).unwrap();
        assert!(decoded_err.ok);
        assert_eq!(decoded_err.message_type, "error");
        assert_eq!(decoded_err.payload["code"], "username_taken");
        assert_eq!(decoded_err.payload["suggestions"][0], "deniz_42");

        // Unsupported protocol version returns clean structured error
        let bad_ver = r#"{"protocol_version":99,"message":{"type":"heartbeat_pong","payload":{"client_time_ms":1,"server_time_ms":2}}}"#;
        let bad_raw = decode_server_envelope_json(bad_ver);
        let bad: DecodeEnvelopeErrorResponse = serde_json::from_str(&bad_raw).unwrap();
        assert!(!bad.ok);
        assert_eq!(bad.error_kind, "unsupported_protocol_version");
        assert_eq!(bad.expected_version, Some(1));
        assert_eq!(bad.received_version, Some(99));
    }

    #[test]
    fn quick_chat_catalog_exposes_all_12_curated_phrases() {
        let raw = list_quick_chat_phrases_json();
        let catalog: QuickChatCatalogResponse = serde_json::from_str(&raw).unwrap();
        assert!(catalog.ok);
        assert_eq!(catalog.default_cooldown_ms, DEFAULT_QUICK_CHAT_COOLDOWN_MS);
        assert_eq!(catalog.phrases.len(), 12);
        assert_eq!(catalog.phrases[0].id, "good_luck");
        assert_eq!(catalog.phrases[0].i18n_key, "quick_chat.good_luck");
        assert!(!catalog.phrases[0].tr.is_empty());
        assert!(!catalog.phrases[0].en.is_empty());
    }

    #[test]
    fn achievements_catalog_exposes_all_27_entries_and_formats_rarest_badge() {
        let raw = list_achievements_catalog_json();
        let catalog: AchievementsCatalogResponse = serde_json::from_str(&raw).unwrap();
        assert!(catalog.ok);
        assert_eq!(catalog.count, 27);
        assert_eq!(catalog.achievements.len(), 27);

        let badge = RarestBadgeSelection {
            achievement_id: AchievementId::Okey101EldenOkeyMaster,
            badge_icon: std::borrow::Cow::Borrowed("badge_101_elden_okey"),
            tier: AchievementTier::Platinum,
            rarity: RarityTier::UltraRare,
            unlock_rate: UnlockRate::from_bps(42),
        };
        let formatted_raw = format_rarest_badge_json(&serde_json::to_string(&badge).unwrap());
        let formatted: FormattedRarestBadgeResponse = serde_json::from_str(&formatted_raw).unwrap();
        assert!(formatted.ok);
        assert_eq!(formatted.achievement_id, "okey101_elden_okey_master");
        assert_eq!(formatted.rarity, RarityTier::UltraRare);
        assert_eq!(formatted.unlock_percentage_text, "0.42%");
    }

    #[test]
    fn online_match_view_projects_classic_player_view_and_preserves_rack_moves() {
        let mut rng = SeededRng::from_u64(42);
        let config = ClassicConfig::default();
        let round_start = ClassicOkey
            .start_round(&config, Seat::South, &mut rng)
            .expect("round starts");
        let state = round_start.state;
        let view = PlayerView::from(project_classic_view(&state, Seat::South));

        let proto_table = ProtocolTableSnapshot {
            table_id: TableId::new("tbl-1").unwrap(),
            room_code: Some(RoomCode::parse("OKY-AB23").unwrap()),
            name: "Arkadaş Masası".to_owned(),
            kind: TableKind::FriendTable,
            rules: TableRuleConfig::classic(config),
            has_password: false,
            in_progress: true,
            host_account_id: AccountId::new("acc-1").unwrap(),
            seats: [
                SeatOccupancy {
                    seat: Seat::South,
                    occupant: SeatOccupant::Human {
                        account_id: AccountId::new("acc-1").unwrap(),
                        username: "deniz".to_owned(),
                        connected: true,
                        rarest_badge: None,
                    },
                },
                SeatOccupancy {
                    seat: Seat::East,
                    occupant: SeatOccupant::AiBot {
                        difficulty: "medium".to_owned(),
                        replacing_account_id: None,
                    },
                },
                SeatOccupancy {
                    seat: Seat::North,
                    occupant: SeatOccupant::AiBot {
                        difficulty: "medium".to_owned(),
                        replacing_account_id: None,
                    },
                },
                SeatOccupancy {
                    seat: Seat::West,
                    occupant: SeatOccupant::AiBot {
                        difficulty: "medium".to_owned(),
                        replacing_account_id: None,
                    },
                },
            ],
        };

        let mut online_state = OnlineMatchViewState::new();
        let table_json = serde_json::to_string(&proto_table).unwrap();
        let view_json = serde_json::to_string(&view).unwrap();
        let snap_raw = online_state.sync_view_json(&table_json, &view_json);
        let snap: TableSnapshot = serde_json::from_str(&snap_raw).unwrap();

        assert!(snap.ok);
        assert_eq!(snap.variant_id, "classic");
        assert_eq!(snap.viewer_seat, Some(Seat::South));
        assert!(snap.current_turn_is_human);
        assert_eq!(snap.seats[0].display_name, "deniz");

        // Move a tile locally and verify next sync preserves its new slot
        let moved_raw = online_state.move_rack_tile_json(0, 0, 1, 13);
        let moved: TableSnapshot = serde_json::from_str(&moved_raw).unwrap();
        assert!(moved.ok);
        let moved_tile_id = moved.south_rack_slots[1][13]
            .as_ref()
            .expect("tile moved to (1,13)")
            .id;

        let resync_raw = online_state.sync_view_json(&table_json, &view_json);
        let resync: TableSnapshot = serde_json::from_str(&resync_raw).unwrap();
        assert_eq!(
            resync.south_rack_slots[1][13].as_ref().unwrap().id,
            moved_tile_id
        );

        // Sort and hint work cleanly
        let sorted_raw = online_state.sort_rack_json("runs");
        let sorted: TableSnapshot = serde_json::from_str(&sorted_raw).unwrap();
        assert!(sorted.ok);

        let hint_raw = online_state.get_hint_json();
        let hint: HintResponse = serde_json::from_str(&hint_raw).unwrap();
        assert!(hint.ok);
    }

    #[test]
    fn gdscript_client_messages_encode_cleanly_for_lobby_and_gameplay() {
        let samples = [
            serde_json::json!({
                "type": "create_table",
                "payload": {
                    "name": "Akşam 101",
                    "kind": "friend_table",
                    "password": "secret",
                    "rules": {
                        "variant_id": "okey101",
                        "play_mode": "partnership",
                        "okey101_config": {
                            "play_mode": "partnership",
                            "folding": "folding",
                            "min_series_open": 101,
                            "min_pairs_open": 5,
                            "foul_penalty": 101,
                            "unopened_penalty": 202,
                            "win_bonus": -101
                        },
                        "fill_empty_with_ai": true,
                        "ai_difficulty": "hard",
                        "turn_timeout_secs": 30
                    }
                }
            }),
            serde_json::json!({
                "type": "create_table",
                "payload": {
                    "name": "Klasik Masa",
                    "kind": "public_casual",
                    "rules": {
                        "variant_id": "classic",
                        "play_mode": "solo",
                        "classic_config": {
                            "play_mode": "solo",
                            "starting_score": 20,
                            "allow_indicator_declaration": true
                        },
                        "fill_empty_with_ai": true,
                        "ai_difficulty": "medium",
                        "turn_timeout_secs": 30
                    }
                }
            }),
            serde_json::json!({
                "type": "join_by_room_code",
                "payload": {
                    "room_code": "OKY-AB23"
                }
            }),
            serde_json::json!({
                "type": "submit_action",
                "payload": {
                    "table_id": "tbl-1",
                    "turn_seq": 4,
                    "action": {
                        "variant": "okey101",
                        "action": {
                            "type": "lay_off",
                            "tile_id": 12,
                            "target_meld_id": 1,
                            "placement": "extend_run_high"
                        }
                    }
                }
            }),
            serde_json::json!({
                "type": "send_quick_chat",
                "payload": {
                    "table_id": "tbl-1",
                    "phrase": "well_played"
                }
            }),
            serde_json::json!({
                "type": "set_seat_mute",
                "payload": {
                    "table_id": "tbl-1",
                    "target_seat": "east",
                    "muted": true
                }
            }),
        ];

        for (i, msg) in samples.iter().enumerate() {
            let encoded = encode_client_envelope_json((i + 1) as i64, &msg.to_string());
            let parsed: EncodedEnvelopeResponse = serde_json::from_str(&encoded)
                .unwrap_or_else(|e| panic!("sample {i} returned {encoded}: {e}"));
            assert!(parsed.ok, "sample {i} failed");
            let wire = parsed.wire_json;
            let env = ClientEnvelope::from_json(&wire).expect("valid wire envelope");
            assert_eq!(env.protocol_version, PROTOCOL_VERSION);
        }
    }

    #[test]
    fn async_pow_solver_completes_off_thread_and_supports_cancellation() {
        let mut solver = AsyncPowSolver::new();

        // Idle before starting
        let idle: PowAsyncPollResponse = serde_json::from_str(&solver.poll_json()).unwrap();
        assert_eq!(idle.status, "idle");

        // Rejects invalid difficulty
        let bad: PowAsyncStartResponse =
            serde_json::from_str(&solver.start_json("deniz", 99)).unwrap();
        assert!(!bad.ok);

        // Solves difficulty 8 asynchronously and matches synchronous solver
        let started: PowAsyncStartResponse =
            serde_json::from_str(&solver.start_json("  Deniz_PC  ", 8)).unwrap();
        assert!(started.ok);

        let mut finished: Option<PowAsyncPollResponse> = None;
        for _ in 0..200 {
            let poll: PowAsyncPollResponse = serde_json::from_str(&solver.poll_json()).unwrap();
            if poll.status == "done" {
                finished = Some(poll);
                break;
            }
            assert_eq!(poll.status, "running");
            std::thread::sleep(std::time::Duration::from_millis(5));
        }

        let done = finished.expect("async PoW solver finished within timeout");
        assert!(done.ok);
        let nonce_str = done.nonce.expect("nonce present");
        let nonce: u64 = nonce_str.parse().expect("decimal nonce");
        assert!(verify_pow("deniz_pc", nonce, 8));
        assert_eq!(nonce_str, solve_registration_pow("  Deniz_PC  ", 8));

        // Returns to idle after completion
        let after: PowAsyncPollResponse = serde_json::from_str(&solver.poll_json()).unwrap();
        assert_eq!(after.status, "idle");

        // Cancellation resets cleanly to idle
        let started_hard: PowAsyncStartResponse =
            serde_json::from_str(&solver.start_json("cancel_test", 24)).unwrap();
        assert!(started_hard.ok);
        solver.cancel();
        let after_cancel: PowAsyncPollResponse = serde_json::from_str(&solver.poll_json()).unwrap();
        assert_eq!(after_cancel.status, "idle");
    }

    #[test]
    fn gdscript_float_encoded_online_payloads_sync_and_format_cleanly() {
        fn convert_ints_to_floats(val: &mut serde_json::Value) {
            match val {
                serde_json::Value::Number(num) => {
                    if let Some(i) = num.as_i64() {
                        *num = serde_json::Number::from_f64(i as f64).unwrap();
                    } else if let Some(u) = num.as_u64() {
                        *num = serde_json::Number::from_f64(u as f64).unwrap();
                    }
                }
                serde_json::Value::Array(items) => {
                    for item in items {
                        convert_ints_to_floats(item);
                    }
                }
                serde_json::Value::Object(map) => {
                    for v in map.values_mut() {
                        convert_ints_to_floats(v);
                    }
                }
                _ => {}
            }
        }

        // 1. GDScript-round-tripped RarestBadgeSelection (unlocked_players: 5.0, active_players: 40.0)
        let badge = RarestBadgeSelection {
            achievement_id: AchievementId::Okey101EldenOkeyMaster,
            badge_icon: std::borrow::Cow::Borrowed("badge_101_elden_okey"),
            tier: AchievementTier::Bronze,
            rarity: RarityTier::Uncommon,
            unlock_rate: UnlockRate {
                unlocked_players: 5,
                active_players: 40,
            },
        };
        let mut badge_val = serde_json::to_value(&badge).unwrap();
        convert_ints_to_floats(&mut badge_val);
        let gdscript_badge_json = serde_json::to_string(&badge_val).unwrap();
        assert!(gdscript_badge_json.contains("40.0"));

        let formatted_raw = format_rarest_badge_json(&gdscript_badge_json);
        let formatted: FormattedRarestBadgeResponse = serde_json::from_str(&formatted_raw).unwrap();
        assert!(formatted.ok);
        assert_eq!(formatted.unlocked_players, 5);
        assert_eq!(formatted.active_players, 40);
        assert_eq!(formatted.unlock_percentage_text, "12.5%");

        // 2. GDScript-round-tripped TableSnapshot + PlayerView (starting_score: 20.0, tile ids: 0.0, etc.)
        let mut rng = SeededRng::from_u64(99);
        let config = ClassicConfig::default();
        let round_start = ClassicOkey
            .start_round(&config, Seat::South, &mut rng)
            .expect("round starts");
        let view = PlayerView::from(project_classic_view(&round_start.state, Seat::South));
        let proto_table = ProtocolTableSnapshot {
            table_id: TableId::new("tbl-float").unwrap(),
            room_code: None,
            name: "Float Test".to_owned(),
            kind: TableKind::PublicCasual,
            rules: TableRuleConfig::classic(config),
            has_password: false,
            in_progress: true,
            host_account_id: AccountId::new("acc-1").unwrap(),
            seats: [
                SeatOccupancy {
                    seat: Seat::South,
                    occupant: SeatOccupant::Human {
                        account_id: AccountId::new("acc-1").unwrap(),
                        username: "deniz".to_owned(),
                        connected: true,
                        rarest_badge: Some(badge),
                    },
                },
                SeatOccupancy {
                    seat: Seat::East,
                    occupant: SeatOccupant::AiBot {
                        difficulty: "medium".to_owned(),
                        replacing_account_id: None,
                    },
                },
                SeatOccupancy {
                    seat: Seat::North,
                    occupant: SeatOccupant::AiBot {
                        difficulty: "medium".to_owned(),
                        replacing_account_id: None,
                    },
                },
                SeatOccupancy {
                    seat: Seat::West,
                    occupant: SeatOccupant::AiBot {
                        difficulty: "medium".to_owned(),
                        replacing_account_id: None,
                    },
                },
            ],
        };

        let mut table_val = serde_json::to_value(&proto_table).unwrap();
        let mut view_val = serde_json::to_value(&view).unwrap();
        convert_ints_to_floats(&mut table_val);
        convert_ints_to_floats(&mut view_val);
        let gdscript_table_json = serde_json::to_string(&table_val).unwrap();
        let gdscript_view_json = serde_json::to_string(&view_val).unwrap();
        assert!(gdscript_table_json.contains("20.0"));

        let mut online_state = OnlineMatchViewState::new();
        let snap_raw = online_state.sync_view_json(&gdscript_table_json, &gdscript_view_json);
        let snap: TableSnapshot = serde_json::from_str(&snap_raw)
            .unwrap_or_else(|e| panic!("sync_view_json failed: {snap_raw} ({e})"));
        assert!(snap.ok);
        assert_eq!(snap.variant_id, "classic");
        assert_eq!(snap.viewer_seat, Some(Seat::South));
    }
}
