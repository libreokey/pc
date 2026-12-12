//! Pure-Rust stateful game table session controller backing [`crate::LibreOkeyBridge`].
//!
//! Manages live local Klasik Okey and 101 Okey rounds (Solo 4p & 2v2 Ortili, Katlamasız &
//! Katlamalı), Single-Player offline matches with 3-tier zero-leakage AI (`Easy`, `Medium`,
//! `Hard`), Hotseat pass-and-play (1..=4 Human + AI fill with salted SHA-256 per-player PIN
//! privacy curtain), 2-row visual rack arrangements, real AI hints, and 101 move-guard pre-checks.

use std::collections::HashSet;

use libreokey_101::{
    DiscardRiskReason, DiscardRiskReport, FoldingMode, LayOffPlacement, LayOffTarget, MeldId,
    MeldKind, Okey101, Okey101Action, Okey101Config, Okey101Event, Okey101State, OpenKind,
    TurnPhase as Okey101TurnPhase, check_discard_risk, list_risky_discards,
};
use libreokey_ai::{
    AiDifficulty, HintReason, SuggestedAction, choose_classic_action, choose_okey101_action,
    suggest_classic_hint, suggest_okey101_hint,
};
use libreokey_classic::{
    ClassicAction, ClassicConfig, ClassicMatch, ClassicOkey, ClassicState,
    TurnPhase as ClassicTurnPhase,
};
use libreokey_core::{
    EffectiveTile, Indicator, OkeyVariant, PlayMode, Rack, RackDimensions, RackSlot, Seat,
    SeededRng, Team, Tile, TileFace, TileId, TileKind, VariantId,
};
use libreokey_view::{PlayerView, project_classic_view, project_okey101_view};
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};

use crate::core_logic::{BridgeErrorResponse, parse_godot_json};

const MAX_AI_SUBACTIONS_PER_TURN: usize = 24;
const PIN_HASH_DOMAIN: &[u8] = b"libreokey.hotseat.pin.v1";

/// Serialized tile projection shared across rack slots, discard piles, and table melds.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct TileView {
    pub id: u8,
    pub is_false_okey: bool,
    pub color: Option<libreokey_core::TileColor>,
    pub number: Option<u8>,
    pub is_real_okey: bool,
    pub effective: EffectiveTile,
}

impl TileView {
    pub fn from_tile(tile: &Tile, indicator: &Indicator) -> Self {
        let (color, number) = match tile.kind() {
            TileKind::Numbered(face) => (Some(face.color), Some(face.number.value())),
            TileKind::FalseOkey => (None, None),
        };
        Self {
            id: tile.id().value(),
            is_false_okey: tile.is_false_okey(),
            color,
            number,
            is_real_okey: indicator.is_real_okey(tile),
            effective: indicator.effective_tile(tile),
        }
    }
}

/// Serialized slot within an opened 101 table meld.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct MeldSlotView {
    pub tile: TileView,
    pub represented_face: TileFace,
    pub is_wildcard: bool,
}

/// Serialized run or set opened onto the 101 table.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct TableMeldView {
    pub id: u16,
    pub owner: Seat,
    pub kind: MeldKind,
    pub points: u16,
    pub slots: Vec<MeldSlotView>,
}

/// Serialized pair opened onto the 101 table.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct PairMeldView {
    pub owner: Seat,
    pub tiles: [TileView; 2],
    pub represented_face: Option<TileFace>,
}

/// Serialized seat status around the 4-player table.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct SeatSnapshot {
    pub seat: Seat,
    pub team: Team,
    pub is_partner_of_south: bool,
    #[serde(default)]
    pub is_partner_of_viewer: bool,
    #[serde(default)]
    pub display_name: String,
    #[serde(default)]
    pub is_human: bool,
    #[serde(default)]
    pub ai_difficulty: Option<AiDifficulty>,
    #[serde(default)]
    pub has_pin: bool,
    pub tile_count: usize,
    pub discard_pile: Vec<TileView>,
    pub top_discard: Option<TileView>,
    pub has_opened: bool,
    pub open_kind: Option<OpenKind>,
    pub in_round_penalties: i32,
    pub score: i32,
}

/// Aggregated team scores for 2v2 Ortili mode.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub struct TeamScoresView {
    pub team_a: i32,
    pub team_b: i32,
}

/// Complete table snapshot serialized to JSON for the Godot 2D table UI.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct TableSnapshot {
    pub ok: bool,
    pub variant_id: String,
    pub play_mode: PlayMode,
    pub folding_mode: Option<FoldingMode>,
    pub seed: i64,
    #[serde(default)]
    pub is_hotseat: bool,
    #[serde(default)]
    pub ai_difficulty: AiDifficulty,
    #[serde(default)]
    pub viewer_seat: Option<Seat>,
    #[serde(default)]
    pub curtain_required: bool,
    #[serde(default)]
    pub current_turn_is_human: bool,
    #[serde(default)]
    pub current_turn_name: String,
    #[serde(default)]
    pub current_turn_has_pin: bool,
    pub indicator: TileFace,
    pub okey_face: TileFace,
    pub current_turn: Seat,
    pub turn_phase: String,
    pub turn_number: u32,
    pub stock_remaining: usize,
    pub seats: Vec<SeatSnapshot>,
    pub team_scores: Option<TeamScoresView>,
    pub rack_dimensions: RackDimensions,
    /// Visual 2-row rack slots for the currently unlocked viewer seat (empty when curtain is up).
    pub south_rack_slots: Vec<Vec<Option<TileView>>>,
    pub risky_tile_ids: Vec<u8>,
    pub can_declare_indicator: bool,
    pub indicator_declared_by: Option<Seat>,
    pub legal_finish_tile_ids: Vec<u8>,
    pub can_draw_from_stock: bool,
    pub can_draw_from_discard: bool,
    pub table_melds: Vec<TableMeldView>,
    pub table_pairs: Vec<PairMeldView>,
    pub required_series_open_points: Option<u16>,
    pub required_pairs_open_count: Option<usize>,
    pub turn_drawn_from_discard: Option<u8>,
    pub turn_used_discard_tile: bool,
    pub outcome: Option<serde_json::Value>,
}

/// Structured response for `check_discard_guard_json`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct DiscardGuardResponse {
    pub ok: bool,
    pub variant_id: String,
    pub tile_id: u8,
    pub is_safe: bool,
    pub expected_penalty: i32,
    pub is_playable_on_table: bool,
    pub playable_targets: Vec<LayOffTarget>,
    pub is_real_okey_discard: bool,
    pub would_finish_round: bool,
    pub reasons: Vec<DiscardRiskReason>,
}

/// Structured response for `list_risky_discards_json`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct RiskyDiscardsResponse {
    pub ok: bool,
    pub variant_id: String,
    pub risky_tiles: Vec<DiscardRiskReport>,
}

/// Structured response for `discard_tile_json`, capturing 101 guard blocks and applied penalties.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct DiscardActionResponse {
    pub ok: bool,
    pub discarded: bool,
    pub guard_blocked: bool,
    pub guard_report: Option<DiscardGuardResponse>,
    pub penalty_applied: i32,
    pub snapshot: TableSnapshot,
}

/// Structured response for `step_opponent_turn_json` / `step_ai_turn_json`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct OpponentStepResponse {
    pub ok: bool,
    pub seat: Seat,
    #[serde(default)]
    pub difficulty: AiDifficulty,
    #[serde(default)]
    pub actions_taken: usize,
    pub snapshot: TableSnapshot,
}

/// Structured hint response for the `[H]` / "İpucu Al" button backed by `libreokey-ai`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct HintResponse {
    pub ok: bool,
    pub variant_id: String,
    pub hint_key: String,
    pub risky_count: usize,
    pub recommended_tile_id: Option<u8>,
    pub playable_meld_ids: Vec<u16>,
    #[serde(default)]
    pub action: Option<SuggestedAction>,
    #[serde(default)]
    pub reason: Option<HintReason>,
    #[serde(default)]
    pub reason_key: String,
    #[serde(default)]
    pub summary_tr: String,
    #[serde(default)]
    pub summary_en: String,
    #[serde(default)]
    pub confidence: u8,
    #[serde(default)]
    pub target_seat: Option<Seat>,
}

/// Input configuration for a single seat in `start_hotseat_session_json`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct HotseatSeatInput {
    pub seat: Seat,
    pub kind: String,
    #[serde(default)]
    pub name: String,
    #[serde(default)]
    pub pin: Option<String>,
    #[serde(default)]
    pub difficulty: Option<String>,
}

/// Top-level JSON configuration accepted by `start_hotseat_session_json`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct HotseatConfigInput {
    pub variant_id: String,
    #[serde(default)]
    pub play_mode: String,
    #[serde(default)]
    pub folding_mode: String,
    #[serde(default = "default_hotseat_seed")]
    pub seed: i64,
    pub seats: Vec<HotseatSeatInput>,
}

const fn default_hotseat_seed() -> i64 {
    2026
}

/// Response returned by `verify_hotseat_pin_json`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct VerifyPinResponse {
    pub ok: bool,
    pub seat: Seat,
    pub verified: bool,
    pub unlocked: bool,
    pub error_key: Option<String>,
    pub snapshot: TableSnapshot,
}

/// Zero-leakage seat-scoped view returned by `get_seat_view_json`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct SeatViewResponse {
    pub ok: bool,
    pub seat: Seat,
    pub display_name: String,
    pub player_view: PlayerView,
    pub snapshot: TableSnapshot,
}

/// Seat-scoped action execution response returned by `submit_seat_action_json`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct SeatActionResponse {
    pub ok: bool,
    pub seat: Seat,
    pub snapshot: TableSnapshot,
}

#[derive(Debug, Clone, Copy)]
struct PinDigest {
    salt: [u8; 16],
    hash: [u8; 32],
}

#[derive(Debug, Clone)]
enum SeatController {
    Human {
        name: String,
        pin: Option<PinDigest>,
    },
    Ai {
        name: String,
        difficulty: AiDifficulty,
    },
}

impl SeatController {
    fn human(name: String, pin: Option<&str>, seed: i64, seat: Seat) -> Result<Self, String> {
        let trimmed_name = name.trim();
        let display_name = if trimmed_name.is_empty() {
            default_seat_name(seat, true).to_owned()
        } else {
            trimmed_name.to_owned()
        };

        let pin_digest = match pin.map(str::trim).filter(|s| !s.is_empty()) {
            None => None,
            Some(raw_pin) => {
                validate_pin_format(raw_pin)?;
                let salt = derive_pin_salt(seed, seat);
                let hash = hash_pin(salt, raw_pin);
                Some(PinDigest { salt, hash })
            }
        };

        Ok(Self::Human {
            name: display_name,
            pin: pin_digest,
        })
    }

    fn ai(name: String, difficulty: AiDifficulty, seat: Seat) -> Self {
        let trimmed_name = name.trim();
        let display_name = if trimmed_name.is_empty() {
            default_seat_name(seat, false).to_owned()
        } else {
            trimmed_name.to_owned()
        };
        Self::Ai {
            name: display_name,
            difficulty,
        }
    }

    fn is_human(&self) -> bool {
        matches!(self, Self::Human { .. })
    }

    fn display_name(&self) -> &str {
        match self {
            Self::Human { name, .. } | Self::Ai { name, .. } => name.as_str(),
        }
    }

    fn ai_difficulty(&self) -> Option<AiDifficulty> {
        match self {
            Self::Human { .. } => None,
            Self::Ai { difficulty, .. } => Some(*difficulty),
        }
    }

    fn has_pin(&self) -> bool {
        matches!(self, Self::Human { pin: Some(_), .. })
    }

    fn verify_pin(&self, candidate: &str) -> bool {
        match self {
            Self::Human {
                pin: Some(digest), ..
            } => {
                let actual = hash_pin(digest.salt, candidate.trim());
                ct_eq(&actual, &digest.hash)
            }
            Self::Human { pin: None, .. } => true,
            Self::Ai { .. } => false,
        }
    }
}

#[derive(Debug, Clone)]
enum ActiveRound {
    Classic {
        state: Box<ClassicState>,
        match_tracker: ClassicMatch,
        round_recorded: bool,
    },
    Okey101 {
        state: Box<Okey101State>,
        visual_racks: [Rack; 4],
        cumulative_scores: [i32; 4],
        cumulative_team_scores: Option<[i32; 2]>,
        round_recorded: bool,
    },
}

/// Stateful controller owning the active local game table round (Single-Player or Hotseat).
#[derive(Debug, Clone)]
pub struct TableSession {
    active: Option<ActiveRound>,
    seed: i64,
    is_hotseat: bool,
    default_ai_difficulty: AiDifficulty,
    seats: [SeatController; 4],
    unlocked_seat: Option<Seat>,
    ai_rng: SeededRng,
}

impl Default for TableSession {
    fn default() -> Self {
        Self {
            active: None,
            seed: 2026,
            is_hotseat: false,
            default_ai_difficulty: AiDifficulty::Medium,
            seats: default_single_player_seats(AiDifficulty::Medium),
            unlocked_seat: Some(Seat::South),
            ai_rng: SeededRng::from_u64(2026),
        }
    }
}

impl TableSession {
    /// Creates an empty session with no active round.
    pub fn new() -> Self {
        Self::default()
    }

    /// Starts a new Single-Player Klasik or 101 Okey round with default (`Medium`) AI opponents.
    ///
    /// Preserved for `pc#2` compatibility.
    pub fn start_session_json(
        &mut self,
        variant_id: &str,
        play_mode: &str,
        folding_mode: &str,
        seed: i64,
    ) -> String {
        self.start_single_player_session_json(variant_id, play_mode, folding_mode, "medium", seed)
    }

    /// Starts a new Single-Player offline round with configurable `ai_difficulty`
    /// (`"easy"`, `"medium"`, or `"hard"`).
    pub fn start_single_player_session_json(
        &mut self,
        variant_id: &str,
        play_mode: &str,
        folding_mode: &str,
        ai_difficulty: &str,
        seed: i64,
    ) -> String {
        let Some(difficulty) = parse_ai_difficulty(ai_difficulty) else {
            return serialize_error(format!(
                "unsupported ai_difficulty '{ai_difficulty}': expected 'easy', 'medium', or 'hard'"
            ));
        };

        let seats = default_single_player_seats(difficulty);
        self.start_round_with_seats(
            variant_id,
            play_mode,
            folding_mode,
            seed,
            false,
            difficulty,
            seats,
        )
    }

    /// Starts a Hotseat pass-and-play session (1..=4 Human seats + AI fill, optional per-seat PIN).
    pub fn start_hotseat_session_json(&mut self, config_json: &str) -> String {
        let config: HotseatConfigInput = match parse_godot_json(config_json) {
            Ok(parsed) => parsed,
            Err(err) => return serialize_error(format!("invalid hotseat config JSON: {err}")),
        };

        let seats = match build_hotseat_seats(&config.seats, config.seed) {
            Ok(seats) => seats,
            Err(err) => return serialize_error(err),
        };

        let default_diff = seats
            .iter()
            .find_map(SeatController::ai_difficulty)
            .unwrap_or(AiDifficulty::Medium);

        self.start_round_with_seats(
            &config.variant_id,
            &config.play_mode,
            &config.folding_mode,
            config.seed,
            true,
            default_diff,
            seats,
        )
    }

    /// Verifies a Hotseat player's optional PIN (or confirms privacy curtain when no PIN is set)
    /// and unlocks that seat's private rack view if it is currently their turn.
    pub fn verify_hotseat_pin_json(&mut self, seat_str: &str, pin: &str) -> String {
        let Some(seat) = parse_seat(seat_str) else {
            return serialize_error(format!(
                "invalid seat '{seat_str}': expected south, east, north, or west"
            ));
        };

        let Some(active) = self.active.as_ref() else {
            return serialize_error("no active game session".to_owned());
        };

        let current_turn = active_current_turn(active);
        if active_is_finished(active) {
            return serialize_error("round is already finished".to_owned());
        }

        let controller = &self.seats[seat.index()];
        if !controller.is_human() {
            return serialize_error(format!("seat '{seat}' is controlled by AI"));
        }

        if self.is_hotseat && seat != current_turn {
            return serialize_error(format!(
                "cannot unlock seat '{seat}': it is currently {current_turn}'s turn"
            ));
        }

        let verified = controller.verify_pin(pin);
        if verified {
            self.unlocked_seat = Some(seat);
            let snapshot = self.build_snapshot().expect("active session exists");
            let response = VerifyPinResponse {
                ok: true,
                seat,
                verified: true,
                unlocked: true,
                error_key: None,
                snapshot,
            };
            serde_json::to_string(&response).expect("verify pin response serializes to JSON")
        } else {
            let snapshot = self.build_snapshot().expect("active session exists");
            let response = VerifyPinResponse {
                ok: true,
                seat,
                verified: false,
                unlocked: false,
                error_key: Some("HOTSEAT_PIN_WRONG".to_owned()),
                snapshot,
            };
            serde_json::to_string(&response).expect("verify pin response serializes to JSON")
        }
    }

    /// Locks the Hotseat privacy curtain immediately, hiding the active human rack.
    pub fn lock_hotseat_curtain_json(&mut self) -> String {
        if self.active.is_none() {
            return serialize_error("no active game session".to_owned());
        }
        if self.is_hotseat {
            self.unlocked_seat = None;
        }
        self.get_table_snapshot_json()
    }

    /// Returns strictly `seat`'s zero-information-leakage [`PlayerView`] and scoped snapshot.
    ///
    /// In Hotseat mode, rejects requests unless `seat` has been unlocked via
    /// [`Self::verify_hotseat_pin_json`].
    pub fn get_seat_view_json(&self, seat_str: &str) -> String {
        let Some(seat) = parse_seat(seat_str) else {
            return serialize_error(format!(
                "invalid seat '{seat_str}': expected south, east, north, or west"
            ));
        };

        let Some(active) = self.active.as_ref() else {
            return serialize_error("no active game session".to_owned());
        };

        if !self.seats[seat.index()].is_human() {
            return serialize_error(format!("seat '{seat}' is an AI seat"));
        }

        if self.is_hotseat {
            if self.unlocked_seat != Some(seat) {
                return serialize_error(format!(
                    "seat '{seat}' is locked; confirm privacy curtain or verify PIN first"
                ));
            }
        } else if seat != Seat::South {
            return serialize_error(
                "only South seat view is available in single-player mode".to_owned(),
            );
        }

        let player_view = match active {
            ActiveRound::Classic { state, .. } => {
                PlayerView::from(project_classic_view(state, seat))
            }
            ActiveRound::Okey101 { state, .. } => {
                PlayerView::from(project_okey101_view(state, seat))
            }
        };

        let snapshot = match self.build_snapshot() {
            Ok(snap) => snap,
            Err(err) => return serialize_error(err),
        };

        let response = SeatViewResponse {
            ok: true,
            seat,
            display_name: self.seats[seat.index()].display_name().to_owned(),
            player_view,
            snapshot,
        };
        serde_json::to_string(&response).expect("seat view response serializes to JSON")
    }

    /// Submits a typed [`SuggestedAction`] JSON payload on behalf of an unlocked human `seat`.
    pub fn submit_seat_action_json(&mut self, seat_str: &str, action_json: &str) -> String {
        let Some(seat) = parse_seat(seat_str) else {
            return serialize_error(format!(
                "invalid seat '{seat_str}': expected south, east, north, or west"
            ));
        };

        let action: SuggestedAction = match parse_godot_json(action_json) {
            Ok(parsed) => parsed,
            Err(err) => return serialize_error(format!("invalid seat action JSON: {err}")),
        };

        let acting_seat = match self.require_unlocked_human_seat() {
            Ok(s) => s,
            Err(err) => return serialize_error(err),
        };
        if acting_seat != seat {
            return serialize_error(format!(
                "seat '{seat}' is not the currently unlocked active seat ('{acting_seat}')"
            ));
        }

        let Some(active) = self.active.as_mut() else {
            return serialize_error("no active game session".to_owned());
        };

        let turn_ended = match (active, action) {
            (
                ActiveRound::Classic {
                    state,
                    match_tracker,
                    round_recorded,
                },
                SuggestedAction::Classic(classic_action),
            ) => {
                if let Err(err) = ClassicOkey.apply_action(state, seat, classic_action) {
                    return serialize_error(err.to_string());
                }
                record_classic_if_finished(state, match_tracker, round_recorded);
                state.current_turn() != seat || state.phase() == ClassicTurnPhase::Finished
            }
            (
                ActiveRound::Okey101 {
                    state,
                    visual_racks,
                    cumulative_scores,
                    cumulative_team_scores,
                    round_recorded,
                },
                SuggestedAction::Okey101(o101_action),
            ) => {
                if let Err(err) = Okey101::new().apply_action(state, seat, o101_action) {
                    return serialize_error(err.to_string());
                }
                sync_visual_rack(state.rack(seat), &mut visual_racks[seat.index()]);
                record_okey101_if_finished(
                    state,
                    cumulative_scores,
                    cumulative_team_scores,
                    round_recorded,
                );
                state.current_turn() != seat || state.phase() == Okey101TurnPhase::Finished
            }
            _ => {
                return serialize_error("action variant does not match active session".to_owned());
            }
        };

        if self.is_hotseat && turn_ended {
            self.unlocked_seat = None;
        }

        let snapshot = self.build_snapshot().expect("active session exists");
        let response = SeatActionResponse {
            ok: true,
            seat,
            snapshot,
        };
        serde_json::to_string(&response).expect("seat action response serializes to JSON")
    }

    /// Serializes the current [`TableSnapshot`] as JSON.
    pub fn get_table_snapshot_json(&self) -> String {
        match self.build_snapshot() {
            Ok(snapshot) => {
                serde_json::to_string(&snapshot).expect("table snapshot serializes to JSON")
            }
            Err(err) => serialize_error(err),
        }
    }

    /// Moves or swaps a tile on the active human viewer's 2-row rack and returns the updated snapshot.
    pub fn move_rack_tile_json(
        &mut self,
        from_row: i32,
        from_col: i32,
        to_row: i32,
        to_col: i32,
    ) -> String {
        let Some(from) = parse_rack_slot(from_row, from_col) else {
            return serialize_error(format!("invalid source rack slot ({from_row}, {from_col})"));
        };
        let Some(to) = parse_rack_slot(to_row, to_col) else {
            return serialize_error(format!("invalid target rack slot ({to_row}, {to_col})"));
        };

        let seat = match self.require_unlocked_viewer_seat() {
            Ok(s) => s,
            Err(err) => return serialize_error(err),
        };

        let Some(active) = self.active.as_mut() else {
            return serialize_error("no active game session".to_owned());
        };

        let result = match active {
            ActiveRound::Classic { state, .. } => state.rack_mut(seat).move_or_swap(from, to),
            ActiveRound::Okey101 { visual_racks, .. } => {
                visual_racks[seat.index()].move_or_swap(from, to)
            }
        };

        match result {
            Ok(()) => self.get_table_snapshot_json(),
            Err(err) => serialize_error(err.to_string()),
        }
    }

    /// Sorts the active human viewer's rack by `"runs"` (`Seri Diz`) or `"sets"` (`Per Diz`).
    pub fn sort_rack_json(&mut self, mode: &str) -> String {
        let normalized = mode.trim().to_ascii_lowercase();
        let sort_runs = match normalized.as_str() {
            "runs" | "seri" => true,
            "sets" | "per" => false,
            _ => {
                return serialize_error(format!(
                    "unsupported sort mode '{mode}': expected 'runs' or 'sets'"
                ));
            }
        };

        let seat = match self.require_unlocked_viewer_seat() {
            Ok(s) => s,
            Err(err) => return serialize_error(err),
        };

        let Some(active) = self.active.as_mut() else {
            return serialize_error("no active game session".to_owned());
        };

        match active {
            ActiveRound::Classic { state, .. } => {
                let indicator = state.indicator();
                if sort_runs {
                    state.rack_mut(seat).sort_for_runs(Some(&indicator));
                } else {
                    state.rack_mut(seat).sort_for_sets(Some(&indicator));
                }
            }
            ActiveRound::Okey101 {
                state,
                visual_racks,
                ..
            } => {
                let indicator = state.indicator();
                if sort_runs {
                    visual_racks[seat.index()].sort_for_runs(Some(&indicator));
                } else {
                    visual_racks[seat.index()].sort_for_sets(Some(&indicator));
                }
            }
        }

        self.get_table_snapshot_json()
    }

    /// Draws the top tile from the center stock for the unlocked active human seat.
    pub fn draw_from_stock_json(&mut self) -> String {
        let seat = match self.require_unlocked_human_seat() {
            Ok(s) => s,
            Err(err) => return serialize_error(err),
        };

        let Some(active) = self.active.as_mut() else {
            return serialize_error("no active game session".to_owned());
        };

        match active {
            ActiveRound::Classic { state, .. } => {
                if let Err(err) =
                    ClassicOkey.apply_action(state, seat, ClassicAction::DrawFromStock)
                {
                    return serialize_error(err.to_string());
                }
            }
            ActiveRound::Okey101 {
                state,
                visual_racks,
                ..
            } => {
                if let Err(err) =
                    Okey101::new().apply_action(state, seat, Okey101Action::DrawFromStock)
                {
                    return serialize_error(err.to_string());
                }
                sync_visual_rack(state.rack(seat), &mut visual_racks[seat.index()]);
            }
        }

        self.get_table_snapshot_json()
    }

    /// Draws the top tile from the previous seat's discard pile for the unlocked active human seat.
    pub fn draw_from_discard_json(&mut self) -> String {
        let seat = match self.require_unlocked_human_seat() {
            Ok(s) => s,
            Err(err) => return serialize_error(err),
        };

        let Some(active) = self.active.as_mut() else {
            return serialize_error("no active game session".to_owned());
        };

        match active {
            ActiveRound::Classic { state, .. } => {
                if let Err(err) =
                    ClassicOkey.apply_action(state, seat, ClassicAction::DrawFromDiscard)
                {
                    return serialize_error(err.to_string());
                }
            }
            ActiveRound::Okey101 {
                state,
                visual_racks,
                ..
            } => {
                if let Err(err) =
                    Okey101::new().apply_action(state, seat, Okey101Action::DrawFromDiscard)
                {
                    return serialize_error(err.to_string());
                }
                sync_visual_rack(state.rack(seat), &mut visual_racks[seat.index()]);
            }
        }

        self.get_table_snapshot_json()
    }

    /// Evaluates discard guard risk for `tile_id` on the active viewer's rack.
    pub fn check_discard_guard_json(&self, tile_id: i32) -> String {
        let Some(parsed_id) = parse_tile_id(tile_id) else {
            return serialize_error(format!("invalid tile_id {tile_id}: expected 0..=255"));
        };
        let seat = match self.require_unlocked_viewer_seat() {
            Ok(s) => s,
            Err(err) => return serialize_error(err),
        };
        match self.evaluate_discard_guard(seat, parsed_id) {
            Ok(report) => {
                serde_json::to_string(&report).expect("discard guard report serializes to JSON")
            }
            Err(err) => serialize_error(err),
        }
    }

    /// Lists all risky tiles (`işler taş` or non-winning real Okeys) on the active viewer's rack.
    pub fn list_risky_discards_json(&self) -> String {
        let seat = match self.require_unlocked_viewer_seat() {
            Ok(s) => s,
            Err(err) => return serialize_error(err),
        };
        let Some(active) = self.active.as_ref() else {
            return serialize_error("no active game session".to_owned());
        };

        let response = match active {
            ActiveRound::Classic { .. } => RiskyDiscardsResponse {
                ok: true,
                variant_id: VariantId::CLASSIC.to_owned(),
                risky_tiles: Vec::new(),
            },
            ActiveRound::Okey101 { state, .. } => RiskyDiscardsResponse {
                ok: true,
                variant_id: VariantId::OKEY_101.to_owned(),
                risky_tiles: list_risky_discards(state, seat),
            },
        };

        serde_json::to_string(&response).expect("risky discards response serializes to JSON")
    }

    /// Discards `tile_id` from the unlocked active human seat's rack, respecting the 101 move guard
    /// unless `force == true`.
    pub fn discard_tile_json(&mut self, tile_id: i32, force: bool) -> String {
        let Some(parsed_id) = parse_tile_id(tile_id) else {
            return serialize_error(format!("invalid tile_id {tile_id}: expected 0..=255"));
        };

        let seat = match self.require_unlocked_human_seat() {
            Ok(s) => s,
            Err(err) => return serialize_error(err),
        };

        let guard_report = match self.evaluate_discard_guard(seat, parsed_id) {
            Ok(report) => report,
            Err(err) => return serialize_error(err),
        };

        let Some(active) = self.active.as_mut() else {
            return serialize_error("no active game session".to_owned());
        };

        match active {
            ActiveRound::Classic {
                state,
                match_tracker,
                round_recorded,
            } => {
                if let Err(err) =
                    ClassicOkey.apply_action(state, seat, ClassicAction::Discard(parsed_id))
                {
                    return serialize_error(err.to_string());
                }
                record_classic_if_finished(state, match_tracker, round_recorded);
                if self.is_hotseat {
                    self.unlocked_seat = None;
                }
                let snapshot = self.build_snapshot().expect("active session exists");
                let response = DiscardActionResponse {
                    ok: true,
                    discarded: true,
                    guard_blocked: false,
                    guard_report: Some(guard_report),
                    penalty_applied: 0,
                    snapshot,
                };
                serde_json::to_string(&response).expect("discard response serializes to JSON")
            }
            ActiveRound::Okey101 {
                state,
                visual_racks,
                cumulative_scores,
                cumulative_team_scores,
                round_recorded,
            } => {
                if let Err(err) =
                    Okey101::new().validate_action(state, seat, &Okey101Action::Discard(parsed_id))
                {
                    return serialize_error(err.to_string());
                }

                if !force && !guard_report.is_safe {
                    let snapshot = self.build_snapshot().expect("active session exists");
                    let response = DiscardActionResponse {
                        ok: true,
                        discarded: false,
                        guard_blocked: true,
                        guard_report: Some(guard_report),
                        penalty_applied: 0,
                        snapshot,
                    };
                    return serde_json::to_string(&response)
                        .expect("blocked discard response serializes to JSON");
                }

                let events = match Okey101::new().apply_action(
                    state,
                    seat,
                    Okey101Action::Discard(parsed_id),
                ) {
                    Ok(events) => events,
                    Err(err) => return serialize_error(err.to_string()),
                };

                sync_visual_rack(state.rack(seat), &mut visual_racks[seat.index()]);
                record_okey101_if_finished(
                    state,
                    cumulative_scores,
                    cumulative_team_scores,
                    round_recorded,
                );

                let penalty_applied: i32 = events
                    .iter()
                    .filter_map(|event| match event {
                        Okey101Event::PenaltyApplied(record) if record.seat == seat => {
                            Some(record.points)
                        }
                        _ => None,
                    })
                    .sum();

                if self.is_hotseat {
                    self.unlocked_seat = None;
                }

                let snapshot = self.build_snapshot().expect("active session exists");
                let response = DiscardActionResponse {
                    ok: true,
                    discarded: true,
                    guard_blocked: false,
                    guard_report: Some(guard_report),
                    penalty_applied,
                    snapshot,
                };
                serde_json::to_string(&response).expect("discard response serializes to JSON")
            }
        }
    }

    /// Finishes a Klasik Okey round by discarding `tile_id` with a valid 14-tile winning hand.
    pub fn finish_classic_round_json(&mut self, tile_id: i32) -> String {
        let Some(parsed_id) = parse_tile_id(tile_id) else {
            return serialize_error(format!("invalid tile_id {tile_id}: expected 0..=255"));
        };

        let seat = match self.require_unlocked_human_seat() {
            Ok(s) => s,
            Err(err) => return serialize_error(err),
        };

        let Some(active) = self.active.as_mut() else {
            return serialize_error("no active game session".to_owned());
        };

        match active {
            ActiveRound::Classic {
                state,
                match_tracker,
                round_recorded,
            } => {
                if let Err(err) = ClassicOkey.apply_action(
                    state,
                    seat,
                    ClassicAction::FinishRound {
                        discard_tile: parsed_id,
                    },
                ) {
                    return serialize_error(err.to_string());
                }
                record_classic_if_finished(state, match_tracker, round_recorded);
                if self.is_hotseat {
                    self.unlocked_seat = None;
                }
                self.get_table_snapshot_json()
            }
            ActiveRound::Okey101 { .. } => serialize_error(
                "finish_classic_round_json is only available in Klasik Okey mode".to_owned(),
            ),
        }
    }

    /// Declares gösterge (matching indicator copy) in Klasik Okey mode.
    pub fn declare_indicator_json(&mut self) -> String {
        let seat = match self.require_unlocked_human_seat() {
            Ok(s) => s,
            Err(err) => return serialize_error(err),
        };

        let Some(active) = self.active.as_mut() else {
            return serialize_error("no active game session".to_owned());
        };

        match active {
            ActiveRound::Classic { state, .. } => {
                if let Err(err) =
                    ClassicOkey.apply_action(state, seat, ClassicAction::DeclareIndicator)
                {
                    return serialize_error(err.to_string());
                }
                self.get_table_snapshot_json()
            }
            ActiveRound::Okey101 { .. } => serialize_error(
                "declare_indicator_json is only available in Klasik Okey mode".to_owned(),
            ),
        }
    }

    /// Opens one or more runs/sets onto the 101 table from a JSON array of tile-ID arrays.
    pub fn open_101_series_json(&mut self, melds_json: &str) -> String {
        let raw_melds: Vec<Vec<u8>> = match parse_godot_json(melds_json) {
            Ok(melds) => melds,
            Err(err) => return serialize_error(format!("invalid melds_json: {err}")),
        };
        let melds: Vec<Vec<TileId>> = raw_melds
            .into_iter()
            .map(|group| group.into_iter().map(TileId).collect())
            .collect();

        let seat = match self.require_unlocked_human_seat() {
            Ok(s) => s,
            Err(err) => return serialize_error(err),
        };

        let Some(active) = self.active.as_mut() else {
            return serialize_error("no active game session".to_owned());
        };

        match active {
            ActiveRound::Okey101 {
                state,
                visual_racks,
                cumulative_scores,
                cumulative_team_scores,
                round_recorded,
            } => {
                if let Err(err) =
                    Okey101::new().apply_action(state, seat, Okey101Action::OpenSeries { melds })
                {
                    return serialize_error(err.to_string());
                }
                sync_visual_rack(state.rack(seat), &mut visual_racks[seat.index()]);
                record_okey101_if_finished(
                    state,
                    cumulative_scores,
                    cumulative_team_scores,
                    round_recorded,
                );
                if self.is_hotseat && state.phase() == Okey101TurnPhase::Finished {
                    self.unlocked_seat = None;
                }
                self.get_table_snapshot_json()
            }
            ActiveRound::Classic { .. } => serialize_error(
                "open_101_series_json is only available in 101 Okey mode".to_owned(),
            ),
        }
    }

    /// Opens one or more pairs (`çift`) onto the 101 table from a JSON array of `[id0, id1]` pairs.
    pub fn open_101_pairs_json(&mut self, pairs_json: &str) -> String {
        let raw_pairs: Vec<[u8; 2]> = match parse_godot_json(pairs_json) {
            Ok(pairs) => pairs,
            Err(err) => return serialize_error(format!("invalid pairs_json: {err}")),
        };
        let pairs: Vec<[TileId; 2]> = raw_pairs
            .into_iter()
            .map(|[a, b]| [TileId(a), TileId(b)])
            .collect();

        let seat = match self.require_unlocked_human_seat() {
            Ok(s) => s,
            Err(err) => return serialize_error(err),
        };

        let Some(active) = self.active.as_mut() else {
            return serialize_error("no active game session".to_owned());
        };

        match active {
            ActiveRound::Okey101 {
                state,
                visual_racks,
                cumulative_scores,
                cumulative_team_scores,
                round_recorded,
            } => {
                if let Err(err) =
                    Okey101::new().apply_action(state, seat, Okey101Action::OpenPairs { pairs })
                {
                    return serialize_error(err.to_string());
                }
                sync_visual_rack(state.rack(seat), &mut visual_racks[seat.index()]);
                record_okey101_if_finished(
                    state,
                    cumulative_scores,
                    cumulative_team_scores,
                    round_recorded,
                );
                if self.is_hotseat && state.phase() == Okey101TurnPhase::Finished {
                    self.unlocked_seat = None;
                }
                self.get_table_snapshot_json()
            }
            ActiveRound::Classic { .. } => {
                serialize_error("open_101_pairs_json is only available in 101 Okey mode".to_owned())
            }
        }
    }

    /// Lays off (`işleme`) a tile from the unlocked active human seat's rack onto an opened 101 meld.
    pub fn lay_off_101_json(&mut self, tile_id: i32, meld_id: i32, placement: &str) -> String {
        let Some(parsed_tile_id) = parse_tile_id(tile_id) else {
            return serialize_error(format!("invalid tile_id {tile_id}: expected 0..=255"));
        };
        let Ok(raw_meld_id) = u16::try_from(meld_id) else {
            return serialize_error(format!("invalid meld_id {meld_id}"));
        };
        let target_meld_id = MeldId(raw_meld_id);

        let seat = match self.require_unlocked_human_seat() {
            Ok(s) => s,
            Err(err) => return serialize_error(err),
        };

        let Some(active) = self.active.as_mut() else {
            return serialize_error("no active game session".to_owned());
        };

        match active {
            ActiveRound::Okey101 {
                state,
                visual_racks,
                cumulative_scores,
                cumulative_team_scores,
                round_recorded,
            } => {
                let resolved_placement = match resolve_lay_off_placement(
                    state,
                    seat,
                    parsed_tile_id,
                    target_meld_id,
                    placement,
                ) {
                    Ok(p) => p,
                    Err(err) => return serialize_error(err),
                };

                if let Err(err) = Okey101::new().apply_action(
                    state,
                    seat,
                    Okey101Action::LayOff {
                        tile_id: parsed_tile_id,
                        target_meld_id,
                        placement: resolved_placement,
                    },
                ) {
                    return serialize_error(err.to_string());
                }
                sync_visual_rack(state.rack(seat), &mut visual_racks[seat.index()]);
                record_okey101_if_finished(
                    state,
                    cumulative_scores,
                    cumulative_team_scores,
                    round_recorded,
                );
                if self.is_hotseat && state.phase() == Okey101TurnPhase::Finished {
                    self.unlocked_seat = None;
                }
                self.get_table_snapshot_json()
            }
            ActiveRound::Classic { .. } => {
                serialize_error("lay_off_101_json is only available in 101 Okey mode".to_owned())
            }
        }
    }

    /// Executes one full AI turn using `libreokey-ai` strictly over a zero-leakage `PlayerView`.
    ///
    /// Preserved as alias for `step_ai_turn_json` (`pc#2` compatibility).
    pub fn step_opponent_turn_json(&mut self) -> String {
        self.step_ai_turn_json()
    }

    /// Executes one full AI turn for the active AI-controlled seat using its configured
    /// [`AiDifficulty`] strictly over a zero-information-leakage [`PlayerView`].
    pub fn step_ai_turn_json(&mut self) -> String {
        let Some(active) = self.active.as_mut() else {
            return serialize_error("no active game session".to_owned());
        };

        if active_is_finished(active) {
            return serialize_error("round is already finished".to_owned());
        }

        let seat = active_current_turn(active);
        let Some(difficulty) = self.seats[seat.index()].ai_difficulty() else {
            return serialize_error(format!(
                "it is currently {seat}'s turn ({} is a human seat)",
                self.seats[seat.index()].display_name()
            ));
        };

        let mut actions_taken = 0usize;
        match active {
            ActiveRound::Classic {
                state,
                match_tracker,
                round_recorded,
            } => {
                while state.current_turn() == seat
                    && state.phase() != ClassicTurnPhase::Finished
                    && actions_taken < MAX_AI_SUBACTIONS_PER_TURN
                {
                    let view = project_classic_view(state, seat);
                    let action = match choose_classic_action(&view, difficulty, &mut self.ai_rng) {
                        Ok(chosen) => chosen,
                        Err(err) => return serialize_error(err.to_string()),
                    };
                    if let Err(err) = ClassicOkey.apply_action(state, seat, action) {
                        return serialize_error(err.to_string());
                    }
                    actions_taken += 1;
                }
                record_classic_if_finished(state, match_tracker, round_recorded);
            }
            ActiveRound::Okey101 {
                state,
                visual_racks,
                cumulative_scores,
                cumulative_team_scores,
                round_recorded,
            } => {
                while state.current_turn() == seat
                    && state.phase() != Okey101TurnPhase::Finished
                    && actions_taken < MAX_AI_SUBACTIONS_PER_TURN
                {
                    let view = project_okey101_view(state, seat);
                    let action = match choose_okey101_action(&view, difficulty, &mut self.ai_rng) {
                        Ok(chosen) => chosen,
                        Err(err) => return serialize_error(err.to_string()),
                    };
                    if let Err(err) = Okey101::new().apply_action(state, seat, action) {
                        return serialize_error(err.to_string());
                    }
                    sync_visual_rack(state.rack(seat), &mut visual_racks[seat.index()]);
                    actions_taken += 1;
                }
                record_okey101_if_finished(
                    state,
                    cumulative_scores,
                    cumulative_team_scores,
                    round_recorded,
                );
            }
        }

        if self.is_hotseat {
            self.unlocked_seat = None;
        }

        let snapshot = self.build_snapshot().expect("active session exists");
        let response = OpponentStepResponse {
            ok: true,
            seat,
            difficulty,
            actions_taken,
            snapshot,
        };
        serde_json::to_string(&response).expect("opponent step response serializes to JSON")
    }

    /// Computes a zero-information-leakage tactical hint powered by `libreokey-ai`
    /// (`suggest_classic_hint` / `suggest_okey101_hint`) for the active unlocked human seat.
    pub fn get_hint_json(&self) -> String {
        let Some(active) = self.active.as_ref() else {
            return serialize_error("no active game session".to_owned());
        };

        let variant_id = match active {
            ActiveRound::Classic { .. } => VariantId::CLASSIC,
            ActiveRound::Okey101 { .. } => VariantId::OKEY_101,
        };

        let Some(viewer) = self.current_viewer_seat() else {
            let response = HintResponse {
                ok: true,
                variant_id: variant_id.to_owned(),
                hint_key: "HOTSEAT_CURTAIN_LOCKED".to_owned(),
                risky_count: 0,
                recommended_tile_id: None,
                playable_meld_ids: Vec::new(),
                action: None,
                reason: None,
                reason_key: "hint.hotseat.locked".to_owned(),
                summary_tr: "İpucu almak için önce gizlilik perdesini açın.".to_owned(),
                summary_en: "Unlock the privacy curtain first to request a hint.".to_owned(),
                confidence: 0,
                target_seat: None,
            };
            return serde_json::to_string(&response).expect("hint response serializes to JSON");
        };

        if active_is_finished(active) {
            let response = HintResponse {
                ok: true,
                variant_id: variant_id.to_owned(),
                hint_key: "HINT_ROUND_FINISHED".to_owned(),
                risky_count: 0,
                recommended_tile_id: None,
                playable_meld_ids: Vec::new(),
                action: None,
                reason: None,
                reason_key: "hint.round_finished".to_owned(),
                summary_tr: "El sona erdi — yeni el başlatabilirsiniz.".to_owned(),
                summary_en: "Round finished — start a new round.".to_owned(),
                confidence: 0,
                target_seat: Some(viewer),
            };
            return serde_json::to_string(&response).expect("hint response serializes to JSON");
        }

        if active_current_turn(active) != viewer {
            let response = HintResponse {
                ok: true,
                variant_id: variant_id.to_owned(),
                hint_key: "HINT_WAIT_OPPONENT".to_owned(),
                risky_count: 0,
                recommended_tile_id: None,
                playable_meld_ids: Vec::new(),
                action: None,
                reason: None,
                reason_key: "hint.wait_opponent".to_owned(),
                summary_tr: "Diğer oyuncuların hamlesi bekleniyor.".to_owned(),
                summary_en: "Waiting for other seats to finish their turn.".to_owned(),
                confidence: 0,
                target_seat: Some(viewer),
            };
            return serde_json::to_string(&response).expect("hint response serializes to JSON");
        }

        let response = match active {
            ActiveRound::Classic { state, .. } => {
                let view = project_classic_view(state, viewer);
                let mut hint_rng = SeededRng::from_u64(
                    (self.seed as u64)
                        ^ ((u64::from(state.turn_number())) << 8)
                        ^ 0x4849_4E54_0001u64,
                );
                match suggest_classic_hint(&view, &mut hint_rng) {
                    Ok(hint) => {
                        let (hint_key, recommended_tile_id, playable_meld_ids) =
                            map_hint_reason_to_ui_fields(
                                &hint.reason,
                                &SuggestedAction::Classic(hint.action),
                            );
                        HintResponse {
                            ok: true,
                            variant_id: VariantId::CLASSIC.to_owned(),
                            hint_key: hint_key.to_owned(),
                            risky_count: 0,
                            recommended_tile_id,
                            playable_meld_ids,
                            action: Some(SuggestedAction::Classic(hint.action)),
                            reason: Some(hint.reason),
                            reason_key: hint.reason_key.to_owned(),
                            summary_tr: hint.summary_tr,
                            summary_en: hint.summary_en,
                            confidence: hint.confidence,
                            target_seat: Some(viewer),
                        }
                    }
                    Err(err) => return serialize_error(err.to_string()),
                }
            }
            ActiveRound::Okey101 { state, .. } => {
                let view = project_okey101_view(state, viewer);
                let risky_count = view.discard_risks().len();
                let mut hint_rng = SeededRng::from_u64(
                    (self.seed as u64)
                        ^ ((u64::from(state.turn_number())) << 8)
                        ^ 0x4849_4E54_0101u64,
                );
                match suggest_okey101_hint(&view, &mut hint_rng) {
                    Ok(hint) => {
                        let suggested = SuggestedAction::Okey101(hint.action.clone());
                        let (hint_key, recommended_tile_id, playable_meld_ids) =
                            map_hint_reason_to_ui_fields(&hint.reason, &suggested);
                        HintResponse {
                            ok: true,
                            variant_id: VariantId::OKEY_101.to_owned(),
                            hint_key: hint_key.to_owned(),
                            risky_count,
                            recommended_tile_id,
                            playable_meld_ids,
                            action: Some(suggested),
                            reason: Some(hint.reason),
                            reason_key: hint.reason_key.to_owned(),
                            summary_tr: hint.summary_tr,
                            summary_en: hint.summary_en,
                            confidence: hint.confidence,
                            target_seat: Some(viewer),
                        }
                    }
                    Err(err) => return serialize_error(err.to_string()),
                }
            }
        };

        serde_json::to_string(&response).expect("hint response serializes to JSON")
    }

    #[allow(clippy::too_many_arguments)]
    fn start_round_with_seats(
        &mut self,
        variant_id: &str,
        play_mode: &str,
        folding_mode: &str,
        seed: i64,
        is_hotseat: bool,
        default_ai_difficulty: AiDifficulty,
        seats: [SeatController; 4],
    ) -> String {
        let Some(parsed_play_mode) = parse_play_mode(play_mode) else {
            return serialize_error(format!(
                "unsupported play_mode '{play_mode}': expected 'solo' or 'partnership'"
            ));
        };

        let mut rng = SeededRng::from_u64(seed as u64);
        let normalized_variant = variant_id.trim().to_ascii_lowercase();

        let active = match normalized_variant.as_str() {
            VariantId::CLASSIC | "klasik" => {
                let config = match parsed_play_mode {
                    PlayMode::Solo => ClassicConfig::solo(),
                    PlayMode::Partnership => ClassicConfig::partnership(),
                };
                let match_tracker = match ClassicMatch::new(config.clone(), Seat::South) {
                    Ok(tracker) => tracker,
                    Err(err) => return serialize_error(err.to_string()),
                };
                let started = match ClassicOkey.start_round(&config, Seat::South, &mut rng) {
                    Ok(round) => round,
                    Err(err) => return serialize_error(err.to_string()),
                };
                ActiveRound::Classic {
                    state: Box::new(started.state),
                    match_tracker,
                    round_recorded: false,
                }
            }
            VariantId::OKEY_101 | "101" => {
                let Some(parsed_folding) = parse_folding_mode(folding_mode) else {
                    return serialize_error(format!(
                        "unsupported folding_mode '{folding_mode}': expected 'non_folding' or 'folding'"
                    ));
                };
                let config = match parsed_play_mode {
                    PlayMode::Solo => Okey101Config::solo(parsed_folding),
                    PlayMode::Partnership => Okey101Config::partnership(parsed_folding),
                };
                let started = match Okey101::new().start_round(&config, Seat::South, &mut rng) {
                    Ok(round) => round,
                    Err(err) => return serialize_error(err.to_string()),
                };
                let visual_racks = Seat::ALL.map(|seat| started.state.rack(seat).clone());
                let cumulative_team_scores = match parsed_play_mode {
                    PlayMode::Solo => None,
                    PlayMode::Partnership => Some([0, 0]),
                };
                ActiveRound::Okey101 {
                    state: Box::new(started.state),
                    visual_racks,
                    cumulative_scores: [0; 4],
                    cumulative_team_scores,
                    round_recorded: false,
                }
            }
            _ => {
                return serialize_error(format!(
                    "unsupported variant '{variant_id}': expected 'classic' or 'okey101'"
                ));
            }
        };

        self.seed = seed;
        self.is_hotseat = is_hotseat;
        self.default_ai_difficulty = default_ai_difficulty;
        self.seats = seats;
        self.unlocked_seat = if is_hotseat { None } else { Some(Seat::South) };
        self.ai_rng = SeededRng::from_u64((seed as u64) ^ 0xA1B2_C3D4_E5F6_0708);
        self.active = Some(active);
        self.get_table_snapshot_json()
    }

    fn current_viewer_seat(&self) -> Option<Seat> {
        if self.is_hotseat {
            self.unlocked_seat
        } else {
            Some(Seat::South)
        }
    }

    fn require_unlocked_viewer_seat(&self) -> Result<Seat, String> {
        if self.active.is_none() {
            return Err("no active game session".to_owned());
        }
        self.current_viewer_seat()
            .ok_or_else(|| "privacy curtain is active; unlock the current player first".to_owned())
    }

    fn require_unlocked_human_seat(&self) -> Result<Seat, String> {
        let Some(active) = self.active.as_ref() else {
            return Err("no active game session".to_owned());
        };
        let viewer = self.current_viewer_seat().ok_or_else(|| {
            "privacy curtain is active; unlock the current player first".to_owned()
        })?;
        if self.is_hotseat {
            let current = active_current_turn(active);
            if viewer != current {
                return Err(format!(
                    "seat '{viewer}' is not active; it is currently {current}'s turn"
                ));
            }
        }
        if !self.seats[viewer.index()].is_human() {
            return Err(format!("seat '{viewer}' is controlled by AI"));
        }
        Ok(viewer)
    }

    fn evaluate_discard_guard(
        &self,
        seat: Seat,
        tile_id: TileId,
    ) -> Result<DiscardGuardResponse, String> {
        let Some(active) = self.active.as_ref() else {
            return Err("no active game session".to_owned());
        };

        match active {
            ActiveRound::Classic { state, .. } => {
                let rack = state.rack(seat);
                let slot = rack
                    .slot_of(tile_id)
                    .ok_or_else(|| format!("tile {} is not on {seat}'s rack", tile_id.value()))?;
                let tile = rack
                    .get(slot)
                    .map_err(|err| err.to_string())?
                    .expect("slot_of returned occupied slot");
                let indicator = state.indicator();
                let is_real_okey_discard = indicator.is_real_okey(&tile);
                let would_finish_round = state.legal_finish_tiles(seat).contains(&tile_id);

                Ok(DiscardGuardResponse {
                    ok: true,
                    variant_id: VariantId::CLASSIC.to_owned(),
                    tile_id: tile_id.value(),
                    is_safe: true,
                    expected_penalty: 0,
                    is_playable_on_table: false,
                    playable_targets: Vec::new(),
                    is_real_okey_discard,
                    would_finish_round,
                    reasons: Vec::new(),
                })
            }
            ActiveRound::Okey101 { state, .. } => {
                let report =
                    check_discard_risk(state, seat, tile_id).map_err(|err| err.to_string())?;
                Ok(DiscardGuardResponse {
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
            }
        }
    }

    fn build_snapshot(&self) -> Result<TableSnapshot, String> {
        let Some(active) = self.active.as_ref() else {
            return Err("no active game session".to_owned());
        };

        let current_turn = active_current_turn(active);
        let finished = active_is_finished(active);
        let current_ctrl = &self.seats[current_turn.index()];
        let current_turn_is_human = current_ctrl.is_human();
        let current_turn_name = current_ctrl.display_name().to_owned();
        let current_turn_has_pin = current_ctrl.has_pin();
        let viewer_seat = self.current_viewer_seat();
        let curtain_required = self.is_hotseat
            && !finished
            && current_turn_is_human
            && viewer_seat != Some(current_turn);

        match active {
            ActiveRound::Classic {
                state,
                match_tracker,
                ..
            } => {
                let indicator = state.indicator();
                let play_mode = state.config().play_mode;
                let seats = Seat::ALL
                    .into_iter()
                    .map(|seat| {
                        let ctrl = &self.seats[seat.index()];
                        let discard_pile: Vec<TileView> = state
                            .discard_pile(seat)
                            .iter()
                            .map(|tile| TileView::from_tile(tile, &indicator))
                            .collect();
                        let top_discard = discard_pile.last().cloned();
                        let is_partner_of_viewer = play_mode == PlayMode::Partnership
                            && viewer_seat.is_some_and(|v| seat == v.partner());
                        SeatSnapshot {
                            seat,
                            team: seat.team(),
                            is_partner_of_south: play_mode == PlayMode::Partnership
                                && seat == Seat::North,
                            is_partner_of_viewer,
                            display_name: ctrl.display_name().to_owned(),
                            is_human: ctrl.is_human(),
                            ai_difficulty: ctrl.ai_difficulty(),
                            has_pin: ctrl.has_pin(),
                            tile_count: state.rack(seat).tile_count(),
                            discard_pile,
                            top_discard,
                            has_opened: false,
                            open_kind: None,
                            in_round_penalties: 0,
                            score: match_tracker.score_for_seat(seat),
                        }
                    })
                    .collect();

                let team_scores = match play_mode {
                    PlayMode::Solo => None,
                    PlayMode::Partnership => Some(TeamScoresView {
                        team_a: match_tracker.score_for_team(Team::TeamA).unwrap_or(0),
                        team_b: match_tracker.score_for_team(Team::TeamB).unwrap_or(0),
                    }),
                };

                let rack_dimensions = state.rack(Seat::South).dimensions();
                let (
                    south_rack_slots,
                    can_declare_indicator,
                    legal_finish_tile_ids,
                    can_draw_from_stock,
                    can_draw_from_discard,
                ) = if let Some(viewer) = viewer_seat {
                    let viewer_rack = state.rack(viewer);
                    let slots = serialize_rack_slots(viewer_rack, &indicator);
                    let can_stock = state.current_turn() == viewer
                        && state.phase() == ClassicTurnPhase::MustDraw
                        && state.stock_remaining() > 0;
                    let can_discard = state.current_turn() == viewer
                        && state.phase() == ClassicTurnPhase::MustDraw
                        && state.top_discard(viewer.prev()).is_some();
                    let finish_ids = state
                        .legal_finish_tiles(viewer)
                        .into_iter()
                        .map(TileId::value)
                        .collect();
                    (
                        slots,
                        state.can_declare_indicator(viewer),
                        finish_ids,
                        can_stock,
                        can_discard,
                    )
                } else {
                    (Vec::new(), false, Vec::new(), false, false)
                };

                let turn_phase = match state.phase() {
                    ClassicTurnPhase::MustDraw => "must_draw",
                    ClassicTurnPhase::MustDiscard => "must_discard",
                    ClassicTurnPhase::Finished => "finished",
                }
                .to_owned();

                let outcome = state
                    .summary()
                    .map(|summary| serde_json::to_value(summary).expect("summary serializes"));

                Ok(TableSnapshot {
                    ok: true,
                    variant_id: VariantId::CLASSIC.to_owned(),
                    play_mode,
                    folding_mode: None,
                    seed: self.seed,
                    is_hotseat: self.is_hotseat,
                    ai_difficulty: self.default_ai_difficulty,
                    viewer_seat,
                    curtain_required,
                    current_turn_is_human,
                    current_turn_name,
                    current_turn_has_pin,
                    indicator: indicator.face(),
                    okey_face: indicator.okey_face(),
                    current_turn: state.current_turn(),
                    turn_phase,
                    turn_number: state.turn_number(),
                    stock_remaining: state.stock_remaining(),
                    seats,
                    team_scores,
                    rack_dimensions,
                    south_rack_slots,
                    risky_tile_ids: Vec::new(),
                    can_declare_indicator,
                    indicator_declared_by: state.indicator_declared_by(),
                    legal_finish_tile_ids,
                    can_draw_from_stock,
                    can_draw_from_discard,
                    table_melds: Vec::new(),
                    table_pairs: Vec::new(),
                    required_series_open_points: None,
                    required_pairs_open_count: None,
                    turn_drawn_from_discard: None,
                    turn_used_discard_tile: false,
                    outcome,
                })
            }
            ActiveRound::Okey101 {
                state,
                visual_racks,
                cumulative_scores,
                cumulative_team_scores,
                round_recorded,
            } => {
                let indicator = state.indicator();
                let play_mode = state.config().play_mode;
                let seats = Seat::ALL
                    .into_iter()
                    .map(|seat| {
                        let ctrl = &self.seats[seat.index()];
                        let discard_pile: Vec<TileView> = state
                            .discard_pile(seat)
                            .iter()
                            .map(|tile| TileView::from_tile(tile, &indicator))
                            .collect();
                        let top_discard = discard_pile.last().cloned();
                        let in_round_penalties = state.total_penalty_points(seat);
                        let score = if *round_recorded {
                            cumulative_scores[seat.index()]
                        } else {
                            cumulative_scores[seat.index()] + in_round_penalties
                        };
                        let is_partner_of_viewer = play_mode == PlayMode::Partnership
                            && viewer_seat.is_some_and(|v| seat == v.partner());
                        SeatSnapshot {
                            seat,
                            team: seat.team(),
                            is_partner_of_south: play_mode == PlayMode::Partnership
                                && seat == Seat::North,
                            is_partner_of_viewer,
                            display_name: ctrl.display_name().to_owned(),
                            is_human: ctrl.is_human(),
                            ai_difficulty: ctrl.ai_difficulty(),
                            has_pin: ctrl.has_pin(),
                            tile_count: state.rack(seat).tile_count(),
                            discard_pile,
                            top_discard,
                            has_opened: state.has_seat_opened(seat),
                            open_kind: state.opening(seat).map(|rec| rec.kind),
                            in_round_penalties,
                            score,
                        }
                    })
                    .collect();

                let team_scores = match (play_mode, cumulative_team_scores) {
                    (PlayMode::Partnership, Some([base_a, base_b])) => {
                        if *round_recorded {
                            Some(TeamScoresView {
                                team_a: *base_a,
                                team_b: *base_b,
                            })
                        } else {
                            Some(TeamScoresView {
                                team_a: *base_a + state.team_penalty_points(Team::TeamA),
                                team_b: *base_b + state.team_penalty_points(Team::TeamB),
                            })
                        }
                    }
                    _ => None,
                };

                let rack_dimensions = visual_racks[Seat::South.index()].dimensions();
                let (south_rack_slots, risky_tile_ids, can_draw_from_stock, can_draw_from_discard) =
                    if let Some(viewer) = viewer_seat {
                        let viewer_rack = &visual_racks[viewer.index()];
                        let slots = serialize_rack_slots(viewer_rack, &indicator);
                        let risky = list_risky_discards(state, viewer)
                            .into_iter()
                            .map(|report| report.tile_id.value())
                            .collect();
                        let can_stock = state.current_turn() == viewer
                            && state.phase() == Okey101TurnPhase::MustDraw
                            && state.stock_remaining() > 0;
                        let can_discard = state.current_turn() == viewer
                            && state.phase() == Okey101TurnPhase::MustDraw
                            && state.top_discard_for(viewer).is_some();
                        (slots, risky, can_stock, can_discard)
                    } else {
                        (Vec::new(), Vec::new(), false, false)
                    };

                let turn_phase = match state.phase() {
                    Okey101TurnPhase::MustDraw => "must_draw",
                    Okey101TurnPhase::MustDiscard => "must_discard",
                    Okey101TurnPhase::Finished => "finished",
                }
                .to_owned();

                let table_melds = state
                    .table_melds()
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

                let table_pairs = state
                    .table_pairs()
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

                let outcome = state
                    .summary()
                    .map(|summary| serde_json::to_value(summary).expect("summary serializes"));

                Ok(TableSnapshot {
                    ok: true,
                    variant_id: VariantId::OKEY_101.to_owned(),
                    play_mode,
                    folding_mode: Some(state.config().folding),
                    seed: self.seed,
                    is_hotseat: self.is_hotseat,
                    ai_difficulty: self.default_ai_difficulty,
                    viewer_seat,
                    curtain_required,
                    current_turn_is_human,
                    current_turn_name,
                    current_turn_has_pin,
                    indicator: indicator.face(),
                    okey_face: indicator.okey_face(),
                    current_turn: state.current_turn(),
                    turn_phase,
                    turn_number: state.turn_number(),
                    stock_remaining: state.stock_remaining(),
                    seats,
                    team_scores,
                    rack_dimensions,
                    south_rack_slots,
                    risky_tile_ids,
                    can_declare_indicator: false,
                    indicator_declared_by: None,
                    legal_finish_tile_ids: Vec::new(),
                    can_draw_from_stock,
                    can_draw_from_discard,
                    table_melds,
                    table_pairs,
                    required_series_open_points: Some(state.required_series_open_points()),
                    required_pairs_open_count: Some(state.required_pairs_open_count()),
                    turn_drawn_from_discard: state.turn_drawn_from_discard().map(TileId::value),
                    turn_used_discard_tile: state.turn_used_discard_tile(),
                    outcome,
                })
            }
        }
    }

    #[cfg(test)]
    pub(crate) fn from_okey101_state(state: Okey101State, seed: i64) -> Self {
        let visual_racks = Seat::ALL.map(|seat| state.rack(seat).clone());
        let cumulative_team_scores = match state.config().play_mode {
            PlayMode::Solo => None,
            PlayMode::Partnership => Some([0, 0]),
        };
        Self {
            active: Some(ActiveRound::Okey101 {
                state: Box::new(state),
                visual_racks,
                cumulative_scores: [0; 4],
                cumulative_team_scores,
                round_recorded: false,
            }),
            seed,
            is_hotseat: false,
            default_ai_difficulty: AiDifficulty::Medium,
            seats: default_single_player_seats(AiDifficulty::Medium),
            unlocked_seat: Some(Seat::South),
            ai_rng: SeededRng::from_u64((seed as u64) ^ 0xA1B2_C3D4_E5F6_0708),
        }
    }

    #[cfg(test)]
    pub(crate) fn from_classic_state(state: ClassicState, seed: i64) -> Self {
        let match_tracker =
            ClassicMatch::new(state.config().clone(), state.starting_seat()).expect("valid config");
        Self {
            active: Some(ActiveRound::Classic {
                state: Box::new(state),
                match_tracker,
                round_recorded: false,
            }),
            seed,
            is_hotseat: false,
            default_ai_difficulty: AiDifficulty::Medium,
            seats: default_single_player_seats(AiDifficulty::Medium),
            unlocked_seat: Some(Seat::South),
            ai_rng: SeededRng::from_u64((seed as u64) ^ 0xA1B2_C3D4_E5F6_0708),
        }
    }
}

fn default_single_player_seats(difficulty: AiDifficulty) -> [SeatController; 4] {
    [
        SeatController::Human {
            name: default_seat_name(Seat::South, true).to_owned(),
            pin: None,
        },
        SeatController::ai(String::new(), difficulty, Seat::East),
        SeatController::ai(String::new(), difficulty, Seat::North),
        SeatController::ai(String::new(), difficulty, Seat::West),
    ]
}

fn default_seat_name(seat: Seat, is_human: bool) -> &'static str {
    match (seat, is_human) {
        (Seat::South, true) => "Güney",
        (Seat::East, true) => "Doğu",
        (Seat::North, true) => "Kuzey",
        (Seat::West, true) => "Batı",
        (Seat::South, false) => "Bot Güney",
        (Seat::East, false) => "Bot Doğu",
        (Seat::North, false) => "Bot Kuzey",
        (Seat::West, false) => "Bot Batı",
    }
}

fn build_hotseat_seats(
    inputs: &[HotseatSeatInput],
    seed: i64,
) -> Result<[SeatController; 4], String> {
    let mut slots: [Option<SeatController>; 4] = [None, None, None, None];
    let mut human_count = 0usize;

    for input in inputs {
        let idx = input.seat.index();
        if slots[idx].is_some() {
            return Err(format!("duplicate seat configuration for '{}'", input.seat));
        }
        let kind = input.kind.trim().to_ascii_lowercase();
        let ctrl = match kind.as_str() {
            "human" | "player" | "insan" => {
                human_count += 1;
                SeatController::human(input.name.clone(), input.pin.as_deref(), seed, input.seat)?
            }
            "ai" | "bot" => {
                let diff_str = input.difficulty.as_deref().unwrap_or("medium");
                let difficulty = parse_ai_difficulty(diff_str).ok_or_else(|| {
                    format!(
                        "unsupported ai difficulty '{diff_str}' for seat '{}'",
                        input.seat
                    )
                })?;
                SeatController::ai(input.name.clone(), difficulty, input.seat)
            }
            other => {
                return Err(format!(
                    "unsupported seat kind '{other}' for seat '{}': expected 'human' or 'ai'",
                    input.seat
                ));
            }
        };
        slots[idx] = Some(ctrl);
    }

    if human_count == 0 {
        return Err("hotseat session requires at least 1 human seat".to_owned());
    }

    let resolved = [
        slots[0].take().unwrap_or_else(|| {
            SeatController::ai(String::new(), AiDifficulty::Medium, Seat::South)
        }),
        slots[1]
            .take()
            .unwrap_or_else(|| SeatController::ai(String::new(), AiDifficulty::Medium, Seat::East)),
        slots[2].take().unwrap_or_else(|| {
            SeatController::ai(String::new(), AiDifficulty::Medium, Seat::North)
        }),
        slots[3]
            .take()
            .unwrap_or_else(|| SeatController::ai(String::new(), AiDifficulty::Medium, Seat::West)),
    ];

    Ok(resolved)
}

fn validate_pin_format(pin: &str) -> Result<(), String> {
    if !(4..=6).contains(&pin.len()) || !pin.bytes().all(|b| b.is_ascii_digit()) {
        return Err("PIN must be 4 to 6 numeric digits (0-9)".to_owned());
    }
    Ok(())
}

fn derive_pin_salt(seed: i64, seat: Seat) -> [u8; 16] {
    let mut hasher = Sha256::new();
    hasher.update(PIN_HASH_DOMAIN);
    hasher.update(seed.to_le_bytes());
    hasher.update([seat.index() as u8]);
    let digest = hasher.finalize();
    let mut salt = [0u8; 16];
    salt.copy_from_slice(&digest[..16]);
    salt
}

fn hash_pin(salt: [u8; 16], pin: &str) -> [u8; 32] {
    let mut hasher = Sha256::new();
    hasher.update(PIN_HASH_DOMAIN);
    hasher.update(salt);
    hasher.update(pin.as_bytes());
    let digest = hasher.finalize();
    let mut out = [0u8; 32];
    out.copy_from_slice(&digest);
    out
}

fn ct_eq(a: &[u8; 32], b: &[u8; 32]) -> bool {
    let mut diff = 0u8;
    for (x, y) in a.iter().zip(b.iter()) {
        diff |= x ^ y;
    }
    diff == 0
}

fn active_current_turn(active: &ActiveRound) -> Seat {
    match active {
        ActiveRound::Classic { state, .. } => state.current_turn(),
        ActiveRound::Okey101 { state, .. } => state.current_turn(),
    }
}

fn active_is_finished(active: &ActiveRound) -> bool {
    match active {
        ActiveRound::Classic { state, .. } => state.phase() == ClassicTurnPhase::Finished,
        ActiveRound::Okey101 { state, .. } => state.phase() == Okey101TurnPhase::Finished,
    }
}

fn map_hint_reason_to_ui_fields(
    reason: &HintReason,
    action: &SuggestedAction,
) -> (&'static str, Option<u8>, Vec<u16>) {
    match reason {
        HintReason::FinishRound { discard_tile, .. } => (
            "HINT_CLASSIC_CAN_FINISH",
            Some(discard_tile.value()),
            Vec::new(),
        ),
        HintReason::DeclareIndicator => ("HINT_CLASSIC_CAN_DECLARE", None, Vec::new()),
        HintReason::DrawDiscardToWin { tile } | HintReason::DrawDiscardImprovesHand { tile } => {
            ("HINT_DRAW_TURN", Some(tile.id().value()), Vec::new())
        }
        HintReason::DrawStockSafe => ("HINT_DRAW_TURN", None, Vec::new()),
        HintReason::OpenSeriesThresholdMet { .. } => {
            let first_tile = match action {
                SuggestedAction::Okey101(Okey101Action::OpenSeries { melds }) => {
                    melds.first().and_then(|g| g.first()).map(|t| t.value())
                }
                _ => None,
            };
            ("HINT_101_OPEN_SERIES", first_tile, Vec::new())
        }
        HintReason::OpenPairsThresholdMet { .. } => {
            let first_tile = match action {
                SuggestedAction::Okey101(Okey101Action::OpenPairs { pairs }) => {
                    pairs.first().map(|pair| pair[0].value())
                }
                _ => None,
            };
            ("HINT_101_OPEN_PAIRS", first_tile, Vec::new())
        }
        HintReason::LayOffPlayableTile {
            tile_id, meld_id, ..
        }
        | HintReason::SwapTableWildcard { tile_id, meld_id } => (
            "HINT_101_LAY_OFF_AVAILABLE",
            Some(tile_id.value()),
            vec![meld_id.value()],
        ),
        HintReason::FinishOkey101 { tile_id, .. } => {
            ("HINT_CLASSIC_CAN_FINISH", Some(tile_id.value()), Vec::new())
        }
        HintReason::AvoidIslerTasPenalty { tile_id, .. } => {
            ("HINT_101_AVOID_RISKY", Some(tile_id.value()), Vec::new())
        }
        HintReason::DiscardHighDeadwood { tile_id }
        | HintReason::DiscardSafeDefensive { tile_id } => {
            ("HINT_DISCARD_SAFE", Some(tile_id.value()), Vec::new())
        }
    }
}

fn serialize_rack_slots(rack: &Rack, indicator: &Indicator) -> Vec<Vec<Option<TileView>>> {
    let dims = rack.dimensions();
    let mut rows = Vec::with_capacity(usize::from(dims.rows));
    for r in 0..dims.rows {
        let row_slice = rack.row(r).expect("row index within rack dimensions");
        let row_views = row_slice
            .iter()
            .map(|slot| {
                slot.as_ref()
                    .map(|tile| TileView::from_tile(tile, indicator))
            })
            .collect();
        rows.push(row_views);
    }
    rows
}

fn sync_visual_rack(authoritative: &Rack, visual: &mut Rack) {
    let auth_ids: HashSet<TileId> = authoritative.tiles().map(|tile| tile.id()).collect();
    let dims = visual.dimensions();
    for r in 0..dims.rows {
        for c in 0..dims.cols {
            let slot = RackSlot::new(r, c);
            if let Ok(Some(tile)) = visual.get(slot)
                && !auth_ids.contains(&tile.id())
            {
                let _ = visual.remove_at(slot);
            }
        }
    }
    for tile in authoritative.tiles() {
        if !visual.contains(tile.id()) {
            let _ = visual.push_first_empty(tile);
        }
    }
}

fn record_classic_if_finished(
    state: &ClassicState,
    match_tracker: &mut ClassicMatch,
    round_recorded: &mut bool,
) {
    if !*round_recorded && let Some(summary) = state.summary() {
        let _ = match_tracker.record_round(summary.clone());
        *round_recorded = true;
    }
}

fn record_okey101_if_finished(
    state: &Okey101State,
    cumulative_scores: &mut [i32; 4],
    cumulative_team_scores: &mut Option<[i32; 2]>,
    round_recorded: &mut bool,
) {
    if !*round_recorded && let Some(summary) = state.summary() {
        for seat in Seat::ALL {
            cumulative_scores[seat.index()] += summary.deltas.for_seat(seat);
        }
        if let Some([team_a, team_b]) = cumulative_team_scores.as_mut() {
            *team_a += summary.deltas.for_team(Team::TeamA).unwrap_or(0);
            *team_b += summary.deltas.for_team(Team::TeamB).unwrap_or(0);
        }
        *round_recorded = true;
    }
}

fn resolve_lay_off_placement(
    state: &Okey101State,
    seat: Seat,
    tile_id: TileId,
    meld_id: MeldId,
    raw_placement: &str,
) -> Result<LayOffPlacement, String> {
    match raw_placement.trim().to_ascii_lowercase().as_str() {
        "extend_run_low" => Ok(LayOffPlacement::ExtendRunLow),
        "extend_run_high" => Ok(LayOffPlacement::ExtendRunHigh),
        "extend_set" => Ok(LayOffPlacement::ExtendSet),
        "swap_wildcard" => Ok(LayOffPlacement::SwapWildcard),
        "auto" | "" => {
            let rack = state.rack(seat);
            let slot = rack
                .slot_of(tile_id)
                .ok_or_else(|| format!("tile {} is not on {seat}'s rack", tile_id.value()))?;
            let tile = rack
                .get(slot)
                .map_err(|err| err.to_string())?
                .expect("slot_of returned occupied slot");
            let meld = state
                .table_meld(meld_id)
                .ok_or_else(|| format!("table meld {} not found", meld_id.value()))?;
            let indicator = state.indicator();
            let options = meld.possible_lay_offs(tile, &indicator);
            options.into_iter().next().ok_or_else(|| {
                format!(
                    "tile {} cannot be laid off onto meld {}",
                    tile_id.value(),
                    meld_id.value()
                )
            })
        }
        other => Err(format!(
            "unsupported lay-off placement '{other}': expected extend_run_low, extend_run_high, extend_set, swap_wildcard, or auto"
        )),
    }
}

fn parse_play_mode(raw: &str) -> Option<PlayMode> {
    match raw.trim().to_ascii_lowercase().as_str() {
        "solo" | "tekli" | "4p" | "" => Some(PlayMode::Solo),
        "partnership" | "ortili" | "2v2" => Some(PlayMode::Partnership),
        _ => None,
    }
}

fn parse_folding_mode(raw: &str) -> Option<FoldingMode> {
    match raw.trim().to_ascii_lowercase().as_str() {
        "non_folding" | "nonfolding" | "katlamasiz" | "katlamasız" | "" => {
            Some(FoldingMode::NonFolding)
        }
        "folding" | "katlamali" | "katlamalı" => Some(FoldingMode::Folding),
        _ => None,
    }
}

fn parse_ai_difficulty(raw: &str) -> Option<AiDifficulty> {
    match raw.trim().to_ascii_lowercase().as_str() {
        "easy" | "kolay" => Some(AiDifficulty::Easy),
        "medium" | "orta" | "" => Some(AiDifficulty::Medium),
        "hard" | "zor" => Some(AiDifficulty::Hard),
        _ => None,
    }
}

fn parse_seat(raw: &str) -> Option<Seat> {
    match raw.trim().to_ascii_lowercase().as_str() {
        "south" | "guney" | "güney" => Some(Seat::South),
        "east" | "dogu" | "doğu" => Some(Seat::East),
        "north" | "kuzey" => Some(Seat::North),
        "west" | "bati" | "batı" => Some(Seat::West),
        _ => None,
    }
}

fn parse_tile_id(raw: i32) -> Option<TileId> {
    u8::try_from(raw).ok().map(TileId)
}

fn parse_rack_slot(row: i32, col: i32) -> Option<RackSlot> {
    let r = u8::try_from(row).ok()?;
    let c = u8::try_from(col).ok()?;
    Some(RackSlot::new(r, c))
}

fn serialize_error(message: String) -> String {
    serde_json::to_string(&BridgeErrorResponse {
        ok: false,
        error: message,
    })
    .expect("error response serializes to JSON")
}

#[cfg(test)]
mod tests {
    use libreokey_core::{Deck, InitialDeal, TileColor, TileNumber};

    use super::*;

    fn numbered(id: u8, color: TileColor, num: u8) -> Tile {
        Tile::numbered(TileId(id), color, TileNumber::new(num).expect("valid num"))
    }

    fn build_scripted_101_session(
        folding: FoldingMode,
        play_mode: PlayMode,
        south_tiles: Vec<Tile>,
        indicator_tile: Tile,
        stock_tiles: Vec<Tile>,
    ) -> TableSession {
        let mut used_ids: HashSet<u8> = HashSet::new();
        used_ids.insert(indicator_tile.id().value());
        for tile in &south_tiles {
            used_ids.insert(tile.id().value());
        }
        for tile in &stock_tiles {
            used_ids.insert(tile.id().value());
        }

        let mut filler_pool: Vec<Tile> = Deck::standard_106()
            .tiles()
            .iter()
            .copied()
            .filter(|t| !used_ids.contains(&t.id().value()))
            .collect();

        let east_hand: Vec<Tile> = filler_pool.drain(0..21).collect();
        let north_hand: Vec<Tile> = filler_pool.drain(0..21).collect();
        let west_hand: Vec<Tile> = filler_pool.drain(0..21).collect();

        let deal = InitialDeal {
            indicator: Indicator::new(indicator_tile).expect("valid indicator"),
            starting_seat: Seat::South,
            hands: [south_tiles, east_hand, north_hand, west_hand],
        };
        let stock = Deck::from_tiles(stock_tiles).expect("valid stock");
        let config = Okey101Config {
            play_mode,
            folding,
            ..Okey101Config::default()
        };
        let started = Okey101::new()
            .start_round_from_deal(&config, deal, stock)
            .expect("scripted 101 deal valid");
        TableSession::from_okey101_state(started.state, 999)
    }

    #[test]
    fn classic_solo_and_partnership_sessions_expose_partner_badges_and_rack_ops() {
        let mut session = TableSession::new();
        let snap: TableSnapshot =
            serde_json::from_str(&session.start_session_json("classic", "partnership", "", 2026))
                .expect("valid snapshot");

        assert!(snap.ok);
        assert_eq!(snap.variant_id, "classic");
        assert_eq!(snap.play_mode, PlayMode::Partnership);
        assert_eq!(snap.folding_mode, None);
        assert_eq!(snap.rack_dimensions, RackDimensions::CLASSIC);
        assert_eq!(snap.south_rack_slots.len(), 2);
        assert_eq!(snap.south_rack_slots[0].len(), 14);
        assert_eq!(snap.current_turn, Seat::South);
        assert_eq!(snap.turn_phase, "must_discard");
        assert!(snap.team_scores.is_some());
        assert!(!snap.seats[0].is_partner_of_south);
        assert!(!snap.seats[1].is_partner_of_south);
        assert!(snap.seats[2].is_partner_of_south);
        assert!(!snap.seats[3].is_partner_of_south);
        assert_eq!(snap.seats[0].tile_count, 15);
        assert_eq!(snap.seats[1].tile_count, 14);

        let moved_tile_id = snap.south_rack_slots[0][0].as_ref().unwrap().id;
        let moved: TableSnapshot =
            serde_json::from_str(&session.move_rack_tile_json(0, 0, 1, 13)).expect("valid JSON");
        assert!(moved.ok);
        assert!(moved.south_rack_slots[0][0].is_none());
        assert_eq!(
            moved.south_rack_slots[1][13].as_ref().unwrap().id,
            moved_tile_id
        );

        let sorted_runs: TableSnapshot =
            serde_json::from_str(&session.sort_rack_json("runs")).expect("valid JSON");
        assert!(sorted_runs.ok);
        assert_eq!(sorted_runs.seats[0].tile_count, 15);

        let sorted_sets: TableSnapshot =
            serde_json::from_str(&session.sort_rack_json("sets")).expect("valid JSON");
        assert!(sorted_sets.ok);
        assert_eq!(sorted_sets.seats[0].tile_count, 15);

        let first_id = sorted_sets.south_rack_slots[0][0].as_ref().unwrap().id;
        let discard_resp: DiscardActionResponse =
            serde_json::from_str(&session.discard_tile_json(i32::from(first_id), false))
                .expect("valid discard JSON");
        assert!(discard_resp.ok);
        assert!(discard_resp.discarded);
        assert!(!discard_resp.guard_blocked);
        assert_eq!(discard_resp.snapshot.current_turn, Seat::East);

        for expected_seat in [Seat::East, Seat::North, Seat::West] {
            let step: OpponentStepResponse =
                serde_json::from_str(&session.step_opponent_turn_json()).expect("valid step JSON");
            assert!(step.ok);
            assert_eq!(step.seat, expected_seat);
            assert!(step.actions_taken >= 2);
        }

        let after_orbit: TableSnapshot =
            serde_json::from_str(&session.get_table_snapshot_json()).expect("valid snapshot");
        assert_eq!(after_orbit.current_turn, Seat::South);
        assert_eq!(after_orbit.turn_phase, "must_draw");
        assert!(after_orbit.can_draw_from_stock);
        assert!(after_orbit.can_draw_from_discard);

        let drawn: TableSnapshot =
            serde_json::from_str(&session.draw_from_discard_json()).expect("valid JSON");
        assert!(drawn.ok);
        assert_eq!(drawn.turn_phase, "must_discard");
        assert_eq!(drawn.seats[0].tile_count, 15);
    }

    #[test]
    fn single_player_supports_easy_medium_hard_ai_and_real_hints() {
        for diff in ["easy", "medium", "hard"] {
            let mut session = TableSession::new();
            let snap: TableSnapshot =
                serde_json::from_str(&session.start_single_player_session_json(
                    "classic",
                    "solo",
                    "non_folding",
                    diff,
                    2026,
                ))
                .expect("valid single-player snapshot");
            assert!(snap.ok);
            assert!(!snap.is_hotseat);
            assert_eq!(snap.ai_difficulty.as_str(), diff);

            // Real AI hint returns structured action, reason_key, bilingual summaries, confidence
            let hint: HintResponse =
                serde_json::from_str(&session.get_hint_json()).expect("valid hint JSON");
            assert!(hint.ok);
            assert!(hint.action.is_some());
            assert!(hint.reason.is_some());
            assert!(!hint.reason_key.is_empty());
            assert!(!hint.summary_tr.is_empty());
            assert!(!hint.summary_en.is_empty());
            assert!(hint.confidence > 0 && hint.confidence <= 100);

            // Discard a tile and step East, North, West with real libreokey-ai at `diff`
            let discard_id = snap.south_rack_slots[0][0].as_ref().unwrap().id;
            let disc: DiscardActionResponse =
                serde_json::from_str(&session.discard_tile_json(i32::from(discard_id), false))
                    .unwrap();
            assert!(disc.ok && disc.discarded);

            for expected_seat in [Seat::East, Seat::North, Seat::West] {
                let step: OpponentStepResponse =
                    serde_json::from_str(&session.step_ai_turn_json()).unwrap();
                assert!(step.ok);
                assert_eq!(step.seat, expected_seat);
                assert_eq!(step.difficulty.as_str(), diff);
                if step.snapshot.turn_phase == "finished" {
                    break;
                }
            }
        }
    }

    #[test]
    fn hotseat_enforces_pin_privacy_curtain_ai_fill_and_zero_leakage() {
        let mut session = TableSession::new();
        let config_json = serde_json::json!({
            "variant_id": "classic",
            "play_mode": "partnership",
            "folding_mode": "non_folding",
            "seed": 777,
            "seats": [
                {"seat": "south", "kind": "human", "name": "Ahmet", "pin": "1234"},
                {"seat": "east", "kind": "ai", "name": "Bot Doğu", "difficulty": "hard"},
                {"seat": "north", "kind": "human", "name": "Ayşe", "pin": ""},
                {"seat": "west", "kind": "ai", "name": "Bot Batı", "difficulty": "easy"}
            ]
        })
        .to_string();

        let initial_raw = session.start_hotseat_session_json(&config_json);
        // Never leak plaintext PIN anywhere in JSON snapshot!
        assert!(!initial_raw.contains("1234"));
        let initial: TableSnapshot = serde_json::from_str(&initial_raw).unwrap();
        assert!(initial.ok);
        assert!(initial.is_hotseat);
        assert!(initial.curtain_required);
        assert_eq!(initial.viewer_seat, None);
        assert!(initial.south_rack_slots.is_empty());
        assert!(initial.current_turn_is_human);
        assert!(initial.current_turn_has_pin);
        assert_eq!(initial.current_turn_name, "Ahmet");
        assert!(initial.seats[0].has_pin);
        assert!(!initial.seats[2].has_pin);
        assert!(!initial.seats[1].is_human);

        // Locked seat view is rejected!
        let locked_view: BridgeErrorResponse =
            serde_json::from_str(&session.get_seat_view_json("south")).unwrap();
        assert!(!locked_view.ok);

        // Wrong PIN rejected and keeps curtain locked
        let wrong_pin: VerifyPinResponse =
            serde_json::from_str(&session.verify_hotseat_pin_json("south", "9999")).unwrap();
        assert!(wrong_pin.ok);
        assert!(!wrong_pin.verified);
        assert!(!wrong_pin.unlocked);
        assert_eq!(wrong_pin.error_key.as_deref(), Some("HOTSEAT_PIN_WRONG"));
        assert!(wrong_pin.snapshot.curtain_required);
        assert!(wrong_pin.snapshot.south_rack_slots.is_empty());

        // Correct PIN unlocks South's rack
        let right_pin: VerifyPinResponse =
            serde_json::from_str(&session.verify_hotseat_pin_json("south", "1234")).unwrap();
        assert!(right_pin.ok);
        assert!(right_pin.verified);
        assert!(right_pin.unlocked);
        assert!(!right_pin.snapshot.curtain_required);
        assert_eq!(right_pin.snapshot.viewer_seat, Some(Seat::South));
        assert_eq!(right_pin.snapshot.south_rack_slots.len(), 2);

        // get_seat_view_json works for unlocked South and still rejects North!
        let south_view: SeatViewResponse =
            serde_json::from_str(&session.get_seat_view_json("south")).unwrap();
        assert!(south_view.ok);
        assert_eq!(south_view.seat, Seat::South);
        assert_eq!(south_view.player_view.viewer(), Seat::South);
        let north_blocked: BridgeErrorResponse =
            serde_json::from_str(&session.get_seat_view_json("north")).unwrap();
        assert!(!north_blocked.ok);

        // South discards -> curtain drops automatically! Turn moves to East (AI).
        let tile_id = right_pin.snapshot.south_rack_slots[0][0]
            .as_ref()
            .unwrap()
            .id;
        let disc: DiscardActionResponse =
            serde_json::from_str(&session.discard_tile_json(i32::from(tile_id), false)).unwrap();
        assert!(disc.ok && disc.discarded);
        assert_eq!(disc.snapshot.current_turn, Seat::East);
        assert_eq!(disc.snapshot.viewer_seat, None);
        assert!(disc.snapshot.south_rack_slots.is_empty());

        // East (Hard AI) plays automatically -> turn moves to North (Human, no PIN) with curtain!
        let east_step: OpponentStepResponse =
            serde_json::from_str(&session.step_ai_turn_json()).unwrap();
        assert!(east_step.ok);
        assert_eq!(east_step.seat, Seat::East);
        assert_eq!(east_step.difficulty, AiDifficulty::Hard);
        assert_eq!(east_step.snapshot.current_turn, Seat::North);
        assert!(east_step.snapshot.curtain_required);
        assert!(!east_step.snapshot.current_turn_has_pin);
        assert!(east_step.snapshot.south_rack_slots.is_empty());

        // North has no PIN -> confirming curtain with "" unlocks North!
        let north_unlock: VerifyPinResponse =
            serde_json::from_str(&session.verify_hotseat_pin_json("north", "")).unwrap();
        assert!(north_unlock.ok && north_unlock.verified && north_unlock.unlocked);
        assert_eq!(north_unlock.snapshot.viewer_seat, Some(Seat::North));
        assert!(!north_unlock.snapshot.south_rack_slots.is_empty());

        // North draws from stock using submit_seat_action_json
        let draw_action =
            serde_json::to_string(&SuggestedAction::Classic(ClassicAction::DrawFromStock)).unwrap();
        let draw_resp: SeatActionResponse =
            serde_json::from_str(&session.submit_seat_action_json("north", &draw_action)).unwrap();
        assert!(draw_resp.ok);
        assert_eq!(draw_resp.snapshot.turn_phase, "must_discard");
        assert_eq!(draw_resp.snapshot.viewer_seat, Some(Seat::North));
    }

    #[test]
    fn hotseat_rejects_invalid_pin_and_zero_humans() {
        let mut session = TableSession::new();
        let bad_pin = serde_json::json!({
            "variant_id": "classic",
            "seats": [
                {"seat": "south", "kind": "human", "name": "A", "pin": "12"},
                {"seat": "east", "kind": "ai"},
                {"seat": "north", "kind": "ai"},
                {"seat": "west", "kind": "ai"}
            ]
        })
        .to_string();
        let err: BridgeErrorResponse =
            serde_json::from_str(&session.start_hotseat_session_json(&bad_pin)).unwrap();
        assert!(!err.ok);
        assert!(err.error.contains("PIN"));

        let no_humans = serde_json::json!({
            "variant_id": "classic",
            "seats": [
                {"seat": "south", "kind": "ai"},
                {"seat": "east", "kind": "ai"},
                {"seat": "north", "kind": "ai"},
                {"seat": "west", "kind": "ai"}
            ]
        })
        .to_string();
        let err2: BridgeErrorResponse =
            serde_json::from_str(&session.start_hotseat_session_json(&no_humans)).unwrap();
        assert!(!err2.ok);
        assert!(err2.error.contains("human"));
    }

    #[test]
    fn classic_declare_indicator_and_finish_round_work() {
        let indicator = numbered(100, TileColor::Red, 4);
        let south_hand = vec![
            numbered(1, TileColor::Red, 4),
            numbered(2, TileColor::Blue, 4),
            numbered(3, TileColor::Yellow, 4),
            numbered(4, TileColor::Blue, 1),
            numbered(5, TileColor::Blue, 2),
            numbered(6, TileColor::Blue, 3),
            numbered(7, TileColor::Black, 7),
            numbered(8, TileColor::Black, 8),
            numbered(9, TileColor::Black, 9),
            numbered(10, TileColor::Black, 10),
            numbered(11, TileColor::Red, 11),
            numbered(12, TileColor::Blue, 11),
            numbered(13, TileColor::Yellow, 11),
            numbered(14, TileColor::Black, 11),
            numbered(15, TileColor::Yellow, 13),
        ];

        let mut used: HashSet<u8> = south_hand.iter().map(|t| t.id().value()).collect();
        used.insert(indicator.id().value());
        let mut pool: Vec<Tile> = Deck::standard_106()
            .tiles()
            .iter()
            .copied()
            .filter(|t| !used.contains(&t.id().value()))
            .collect();
        let east = pool.drain(0..14).collect();
        let north = pool.drain(0..14).collect();
        let west = pool.drain(0..14).collect();
        let deal = InitialDeal {
            indicator: Indicator::new(indicator).unwrap(),
            starting_seat: Seat::South,
            hands: [south_hand, east, north, west],
        };
        let state =
            ClassicState::from_deal(ClassicConfig::solo(), deal, Deck::from_tiles(pool).unwrap())
                .unwrap();
        let mut session = TableSession::from_classic_state(state, 42);

        let snap: TableSnapshot = serde_json::from_str(&session.get_table_snapshot_json()).unwrap();
        assert!(snap.can_declare_indicator);
        assert!(snap.legal_finish_tile_ids.contains(&15));

        let declared: TableSnapshot =
            serde_json::from_str(&session.declare_indicator_json()).unwrap();
        assert_eq!(declared.indicator_declared_by, Some(Seat::South));
        assert!(!declared.can_declare_indicator);

        let finished: TableSnapshot =
            serde_json::from_str(&session.finish_classic_round_json(15)).unwrap();
        assert_eq!(finished.turn_phase, "finished");
        assert!(finished.outcome.is_some());
        assert_eq!(finished.seats[0].score, 20);
        assert_eq!(finished.seats[1].score, 17);
    }

    #[test]
    fn okey101_discard_guard_blocks_isler_tas_and_allows_forced_discard_with_penalty() {
        let indicator = numbered(100, TileColor::Yellow, 1);
        let south_hand = vec![
            numbered(1, TileColor::Red, 10),
            numbered(2, TileColor::Red, 11),
            numbered(3, TileColor::Red, 12),
            numbered(4, TileColor::Red, 13),
            numbered(5, TileColor::Blue, 10),
            numbered(6, TileColor::Blue, 11),
            numbered(7, TileColor::Blue, 12),
            numbered(8, TileColor::Blue, 13),
            numbered(9, TileColor::Black, 5),
            numbered(10, TileColor::Black, 6),
            numbered(11, TileColor::Black, 7),
            numbered(20, TileColor::Red, 9),
            numbered(21, TileColor::Yellow, 2),
            numbered(22, TileColor::Black, 1),
            numbered(23, TileColor::Black, 2),
            numbered(24, TileColor::Black, 13),
            numbered(25, TileColor::Yellow, 5),
            numbered(26, TileColor::Yellow, 8),
            numbered(27, TileColor::Yellow, 11),
            numbered(28, TileColor::Red, 1),
            numbered(29, TileColor::Red, 3),
            numbered(30, TileColor::Blue, 1),
        ];

        let stock = vec![
            numbered(80, TileColor::Blue, 4),
            numbered(81, TileColor::Blue, 5),
            numbered(82, TileColor::Black, 10),
            numbered(83, TileColor::Red, 5),
        ];

        let mut session = build_scripted_101_session(
            FoldingMode::Folding,
            PlayMode::Partnership,
            south_hand,
            indicator,
            stock,
        );

        let initial: TableSnapshot =
            serde_json::from_str(&session.get_table_snapshot_json()).unwrap();
        assert_eq!(initial.variant_id, "okey101");
        assert_eq!(initial.folding_mode, Some(FoldingMode::Folding));
        assert_eq!(initial.rack_dimensions, RackDimensions::OKEY_101);
        assert_eq!(initial.required_series_open_points, Some(101));
        assert!(initial.seats[2].is_partner_of_south);

        let opened: TableSnapshot =
            serde_json::from_str(&session.open_101_series_json("[[1,2,3,4],[5,6,7,8],[9,10,11]]"))
                .unwrap();
        assert!(opened.ok);
        assert!(opened.seats[0].has_opened);
        assert_eq!(opened.table_melds.len(), 3);
        assert_eq!(opened.required_series_open_points, Some(111));
        assert!(opened.risky_tile_ids.contains(&20));
        assert!(opened.risky_tile_ids.contains(&21));
        assert!(!opened.risky_tile_ids.contains(&22));

        let guard_red9: DiscardGuardResponse =
            serde_json::from_str(&session.check_discard_guard_json(20)).unwrap();
        assert!(guard_red9.ok);
        assert!(!guard_red9.is_safe);
        assert_eq!(guard_red9.expected_penalty, 101);
        assert!(guard_red9.is_playable_on_table);
        assert_eq!(guard_red9.playable_targets.len(), 1);
        assert_eq!(guard_red9.playable_targets[0].meld_id, MeldId(1));

        let risky_list: RiskyDiscardsResponse =
            serde_json::from_str(&session.list_risky_discards_json()).unwrap();
        assert!(risky_list.ok);
        assert!(
            risky_list
                .risky_tiles
                .iter()
                .any(|r| r.tile_id == TileId(20))
        );
        assert!(
            risky_list
                .risky_tiles
                .iter()
                .any(|r| r.tile_id == TileId(21))
        );

        let blocked: DiscardActionResponse =
            serde_json::from_str(&session.discard_tile_json(20, false)).unwrap();
        assert!(blocked.ok);
        assert!(!blocked.discarded);
        assert!(blocked.guard_blocked);
        assert_eq!(blocked.penalty_applied, 0);
        assert_eq!(blocked.snapshot.current_turn, Seat::South);
        assert_eq!(blocked.snapshot.seats[0].in_round_penalties, 0);

        let forced: DiscardActionResponse =
            serde_json::from_str(&session.discard_tile_json(20, true)).unwrap();
        assert!(forced.ok);
        assert!(forced.discarded);
        assert!(!forced.guard_blocked);
        assert_eq!(forced.penalty_applied, 101);
        assert_eq!(forced.snapshot.seats[0].in_round_penalties, 101);
        assert_eq!(forced.snapshot.current_turn, Seat::East);
    }

    #[test]
    fn okey101_winning_real_okey_discard_passes_guard_safely() {
        let indicator = numbered(100, TileColor::Yellow, 1);
        let south_hand = vec![
            numbered(1, TileColor::Red, 1),
            numbered(2, TileColor::Red, 2),
            numbered(3, TileColor::Red, 3),
            numbered(4, TileColor::Red, 4),
            numbered(5, TileColor::Red, 5),
            numbered(6, TileColor::Red, 6),
            numbered(7, TileColor::Red, 7),
            numbered(8, TileColor::Blue, 1),
            numbered(9, TileColor::Blue, 2),
            numbered(10, TileColor::Blue, 3),
            numbered(11, TileColor::Blue, 4),
            numbered(12, TileColor::Blue, 5),
            numbered(13, TileColor::Blue, 6),
            numbered(14, TileColor::Blue, 7),
            numbered(15, TileColor::Black, 7),
            numbered(16, TileColor::Black, 8),
            numbered(17, TileColor::Black, 9),
            numbered(18, TileColor::Black, 10),
            numbered(19, TileColor::Black, 11),
            numbered(20, TileColor::Black, 12),
            numbered(22, TileColor::Black, 13),
            numbered(21, TileColor::Yellow, 2),
        ];

        let mut session = build_scripted_101_session(
            FoldingMode::NonFolding,
            PlayMode::Solo,
            south_hand,
            indicator,
            vec![numbered(80, TileColor::Red, 10)],
        );

        let opened: TableSnapshot =
            serde_json::from_str(&session.open_101_series_json(
                "[[1,2,3,4,5,6,7],[8,9,10,11,12,13,14],[15,16,17,18,19,20,22]]",
            ))
            .unwrap();
        assert!(opened.ok);
        assert_eq!(opened.seats[0].tile_count, 1);

        let guard: DiscardGuardResponse =
            serde_json::from_str(&session.check_discard_guard_json(21)).unwrap();
        assert!(guard.ok);
        assert!(guard.is_real_okey_discard);
        assert!(guard.would_finish_round);
        assert!(guard.is_safe);
        assert_eq!(guard.expected_penalty, 0);

        let win_resp: DiscardActionResponse =
            serde_json::from_str(&session.discard_tile_json(21, false)).unwrap();
        assert!(win_resp.ok);
        assert!(win_resp.discarded);
        assert!(!win_resp.guard_blocked);
        assert_eq!(win_resp.penalty_applied, 0);
        assert_eq!(win_resp.snapshot.turn_phase, "finished");
        assert!(win_resp.snapshot.outcome.is_some());
    }

    #[test]
    fn okey101_lay_off_and_wildcard_swap_sync_south_rack() {
        let indicator = numbered(100, TileColor::Yellow, 1);
        let south_hand = vec![
            numbered(1, TileColor::Red, 10),
            numbered(2, TileColor::Yellow, 2),
            numbered(3, TileColor::Red, 12),
            numbered(4, TileColor::Red, 13),
            numbered(5, TileColor::Blue, 10),
            numbered(6, TileColor::Blue, 11),
            numbered(7, TileColor::Blue, 12),
            numbered(8, TileColor::Blue, 13),
            numbered(9, TileColor::Black, 5),
            numbered(10, TileColor::Black, 6),
            numbered(11, TileColor::Black, 7),
            numbered(20, TileColor::Red, 11),
            numbered(21, TileColor::Red, 9),
            numbered(22, TileColor::Black, 1),
            numbered(23, TileColor::Black, 2),
            numbered(24, TileColor::Black, 3),
            numbered(25, TileColor::Yellow, 5),
            numbered(26, TileColor::Yellow, 6),
            numbered(27, TileColor::Yellow, 7),
            numbered(28, TileColor::Yellow, 8),
            numbered(29, TileColor::Blue, 1),
            numbered(30, TileColor::Blue, 2),
        ];

        let mut session = build_scripted_101_session(
            FoldingMode::NonFolding,
            PlayMode::Solo,
            south_hand,
            indicator,
            vec![numbered(80, TileColor::Blue, 9)],
        );

        let _ = session.open_101_series_json("[[1,2,3,4],[5,6,7,8],[9,10,11]]");

        // Real AI hint should recommend swapping the real Okey wildcard or laying off onto Meld #1!
        let hint: HintResponse = serde_json::from_str(&session.get_hint_json()).unwrap();
        assert!(hint.ok);
        assert_eq!(hint.hint_key, "HINT_101_LAY_OFF_AVAILABLE");
        assert!(hint.playable_meld_ids.contains(&1));
        assert!(!hint.summary_tr.is_empty());
        assert!(!hint.summary_en.is_empty());
        assert!(hint.confidence > 0);

        let extended: TableSnapshot =
            serde_json::from_str(&session.lay_off_101_json(21, 1, "auto")).unwrap();
        assert!(extended.ok);
        assert_eq!(extended.table_melds[0].slots.len(), 5);
        assert_eq!(extended.seats[0].tile_count, 10);

        let swapped: TableSnapshot =
            serde_json::from_str(&session.lay_off_101_json(20, 1, "swap_wildcard")).unwrap();
        assert!(swapped.ok);
        let rack_ids: Vec<u8> = swapped
            .south_rack_slots
            .iter()
            .flatten()
            .flatten()
            .map(|t| t.id)
            .collect();
        assert!(rack_ids.contains(&2));
        assert!(!rack_ids.contains(&20));
    }

    #[test]
    fn okey101_open_pairs_works() {
        let indicator = numbered(100, TileColor::Yellow, 1);
        let south_hand = vec![
            numbered(1, TileColor::Red, 5),
            numbered(51, TileColor::Red, 5),
            numbered(2, TileColor::Blue, 6),
            numbered(52, TileColor::Blue, 6),
            numbered(3, TileColor::Black, 7),
            numbered(53, TileColor::Black, 7),
            numbered(4, TileColor::Yellow, 8),
            numbered(54, TileColor::Yellow, 8),
            numbered(5, TileColor::Red, 9),
            numbered(55, TileColor::Red, 9),
            numbered(6, TileColor::Blue, 1),
            numbered(7, TileColor::Blue, 2),
            numbered(8, TileColor::Blue, 3),
            numbered(9, TileColor::Black, 1),
            numbered(10, TileColor::Black, 2),
            numbered(11, TileColor::Black, 3),
            numbered(12, TileColor::Yellow, 4),
            numbered(13, TileColor::Yellow, 5),
            numbered(14, TileColor::Red, 1),
            numbered(15, TileColor::Red, 2),
            numbered(16, TileColor::Red, 3),
            numbered(17, TileColor::Red, 13),
        ];

        let mut session = build_scripted_101_session(
            FoldingMode::NonFolding,
            PlayMode::Solo,
            south_hand,
            indicator,
            vec![numbered(80, TileColor::Blue, 10)],
        );

        let opened: TableSnapshot = serde_json::from_str(
            &session.open_101_pairs_json("[[1,51],[2,52],[3,53],[4,54],[5,55]]"),
        )
        .unwrap();
        assert!(opened.ok);
        assert!(opened.seats[0].has_opened);
        assert_eq!(opened.table_pairs.len(), 5);
        assert_eq!(opened.seats[0].tile_count, 12);
    }

    #[test]
    fn okey101_non_winning_real_okey_discard_is_guarded_and_forceable() {
        let indicator = numbered(100, TileColor::Red, 6);
        let mut south_hand: Vec<Tile> = (1..=13).map(|n| numbered(n, TileColor::Blue, n)).collect();
        south_hand.extend([
            numbered(21, TileColor::Red, 7),
            numbered(22, TileColor::Black, 1),
            numbered(23, TileColor::Black, 2),
            numbered(24, TileColor::Black, 3),
            numbered(25, TileColor::Yellow, 1),
            numbered(26, TileColor::Yellow, 2),
            numbered(27, TileColor::Yellow, 3),
            numbered(28, TileColor::Red, 1),
            numbered(29, TileColor::Red, 2),
        ]);
        let mut session = build_scripted_101_session(
            FoldingMode::NonFolding,
            PlayMode::Solo,
            south_hand,
            indicator,
            vec![numbered(80, TileColor::Black, 10)],
        );

        let guard: DiscardGuardResponse =
            serde_json::from_str(&session.check_discard_guard_json(21)).unwrap();
        assert!(guard.ok);
        assert!(!guard.is_safe);
        assert!(guard.is_real_okey_discard);
        assert!(!guard.would_finish_round);
        assert_eq!(guard.expected_penalty, 101);
        assert_eq!(guard.reasons, vec![DiscardRiskReason::DiscardingRealOkey]);

        let blocked: DiscardActionResponse =
            serde_json::from_str(&session.discard_tile_json(21, false)).unwrap();
        assert!(blocked.ok);
        assert!(blocked.guard_blocked);
        assert!(!blocked.discarded);
        assert_eq!(blocked.snapshot.seats[0].tile_count, 22);

        let forced: DiscardActionResponse =
            serde_json::from_str(&session.discard_tile_json(21, true)).unwrap();
        assert!(forced.ok);
        assert!(forced.discarded);
        assert!(!forced.guard_blocked);
        assert_eq!(forced.penalty_applied, 101);
        assert_eq!(forced.snapshot.seats[0].in_round_penalties, 101);
    }

    #[test]
    fn classic_guard_reports_real_okey_cleanly_and_invalid_inputs_return_errors() {
        let mut session = TableSession::new();
        let no_session: BridgeErrorResponse =
            serde_json::from_str(&session.get_table_snapshot_json()).unwrap();
        assert!(!no_session.ok);

        let bad_variant: BridgeErrorResponse =
            serde_json::from_str(&session.start_session_json("invalid", "solo", "", 1)).unwrap();
        assert!(!bad_variant.ok);

        let snap: TableSnapshot =
            serde_json::from_str(&session.start_session_json("classic", "solo", "", 2026)).unwrap();
        assert!(snap.ok);
        let first_tile = snap.south_rack_slots[0][0].as_ref().unwrap();
        let guard: DiscardGuardResponse =
            serde_json::from_str(&session.check_discard_guard_json(i32::from(first_tile.id)))
                .unwrap();
        assert!(guard.ok);
        assert!(guard.is_safe);
        assert_eq!(guard.expected_penalty, 0);
        assert_eq!(guard.is_real_okey_discard, first_tile.is_real_okey);

        let risky: RiskyDiscardsResponse =
            serde_json::from_str(&session.list_risky_discards_json()).unwrap();
        assert!(risky.ok);
        assert!(risky.risky_tiles.is_empty());

        let bad_sort: BridgeErrorResponse =
            serde_json::from_str(&session.sort_rack_json("invalid")).unwrap();
        assert!(!bad_sort.ok);
    }
}
