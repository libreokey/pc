//! Godot 4 GDExtension entry point for `libreokey-core`, `libreokey-classic`, `libreokey-101`,
//! `libreokey-view`, `libreokey-ai`, `libreokey-tutorial`, `libreokey-protocol`, and
//! `libreokey-achievements`.

pub mod core_logic;
pub mod online;
pub mod session;
pub mod tutorial;

use godot::prelude::*;

use crate::online::OnlineMatchViewState;
use crate::session::TableSession;
use crate::tutorial::TutorialController;

struct LibreOkeyExtension;

#[gdextension]
unsafe impl ExtensionLibrary for LibreOkeyExtension {}

/// Godot-facing bridge to LibreOkey's Rust engines (Single-Player AI, Hotseat, Tutorial,
/// Online Protocol, Quick Chat, and Achievements).
#[derive(GodotClass)]
#[class(init, base=RefCounted)]
pub struct LibreOkeyBridge {
    base: Base<RefCounted>,
    session: TableSession,
    tutorial: TutorialController,
    online_view: OnlineMatchViewState,
}

#[godot_api]
impl LibreOkeyBridge {
    // -------------------------------------------------------------------------
    // pc#1 baseline methods (preserved for landing shell & compatibility)
    // -------------------------------------------------------------------------

    /// Returns the semantic version string of the `libreokey-core` bridge.
    #[func]
    pub fn core_version(&self) -> GString {
        GString::from(core_logic::core_version())
    }

    /// Returns the standard Turkish Okey deck tile count (`106`).
    #[func]
    pub fn standard_deck_size(&self) -> i32 {
        core_logic::standard_deck_size()
    }

    /// Returns a JSON array of default [`libreokey_core::VariantDescriptor`] entries.
    #[func]
    pub fn default_variant_descriptors_json(&self) -> GString {
        GString::from(core_logic::default_variant_descriptors_json().as_str())
    }

    /// Deals a deterministic preview round for `variant_id` (`"classic"` or `"okey101"`).
    #[func]
    pub fn preview_deal_json(&self, variant_id: GString, seed: i64) -> GString {
        let variant = variant_id.to_string();
        GString::from(core_logic::preview_deal_json(&variant, seed).as_str())
    }

    /// Resolves an indicator tile (`color`, `number`) into the round's real Okey and false okey semantics.
    #[func]
    pub fn resolve_indicator_json(&self, color: GString, number: i32) -> GString {
        let color_str = color.to_string();
        GString::from(core_logic::resolve_indicator_json(&color_str, number).as_str())
    }

    // -------------------------------------------------------------------------
    // pc#2 & pc#3 live game table session (Single-Player AI & Hotseat)
    // -------------------------------------------------------------------------

    /// Starts a live local round (`classic` or `okey101`, `solo` or `partnership`,
    /// `non_folding` or `folding`) with default Medium AI opponents.
    #[func]
    pub fn start_session_json(
        &mut self,
        variant_id: GString,
        play_mode: GString,
        folding_mode: GString,
        seed: i64,
    ) -> GString {
        let variant = variant_id.to_string();
        let mode = play_mode.to_string();
        let folding = folding_mode.to_string();
        GString::from(
            self.session
                .start_session_json(&variant, &mode, &folding, seed)
                .as_str(),
        )
    }

    /// Starts a Single-Player offline round with configurable `ai_difficulty`
    /// (`"easy"`, `"medium"`, or `"hard"`).
    #[func]
    pub fn start_single_player_session_json(
        &mut self,
        variant_id: GString,
        play_mode: GString,
        folding_mode: GString,
        ai_difficulty: GString,
        seed: i64,
    ) -> GString {
        let variant = variant_id.to_string();
        let mode = play_mode.to_string();
        let folding = folding_mode.to_string();
        let difficulty = ai_difficulty.to_string();
        GString::from(
            self.session
                .start_single_player_session_json(&variant, &mode, &folding, &difficulty, seed)
                .as_str(),
        )
    }

    /// Starts a Hotseat pass-and-play session (1..=4 Human + AI fill, optional per-seat PIN).
    #[func]
    pub fn start_hotseat_session_json(&mut self, config_json: GString) -> GString {
        let raw = config_json.to_string();
        GString::from(self.session.start_hotseat_session_json(&raw).as_str())
    }

    /// Verifies a Hotseat player's optional PIN (or curtain confirmation when no PIN is set)
    /// and unlocks that seat's private rack view.
    #[func]
    pub fn verify_hotseat_pin_json(&mut self, seat: GString, pin: GString) -> GString {
        let seat_str = seat.to_string();
        let pin_str = pin.to_string();
        GString::from(
            self.session
                .verify_hotseat_pin_json(&seat_str, &pin_str)
                .as_str(),
        )
    }

    /// Manually re-locks the Hotseat privacy curtain so the active rack is hidden.
    #[func]
    pub fn lock_hotseat_curtain_json(&mut self) -> GString {
        GString::from(self.session.lock_hotseat_curtain_json().as_str())
    }

    /// Returns strictly `seat`'s zero-information-leakage `PlayerView` snapshot once unlocked.
    #[func]
    pub fn get_seat_view_json(&self, seat: GString) -> GString {
        let seat_str = seat.to_string();
        GString::from(self.session.get_seat_view_json(&seat_str).as_str())
    }

    /// Submits a typed action JSON payload for an unlocked human `seat`.
    #[func]
    pub fn submit_seat_action_json(&mut self, seat: GString, action_json: GString) -> GString {
        let seat_str = seat.to_string();
        let action_str = action_json.to_string();
        GString::from(
            self.session
                .submit_seat_action_json(&seat_str, &action_str)
                .as_str(),
        )
    }

    /// Returns the latest full JSON table snapshot for the active round.
    #[func]
    pub fn get_table_snapshot_json(&self) -> GString {
        GString::from(self.session.get_table_snapshot_json().as_str())
    }

    /// Moves or swaps a tile on the active unlocked human seat's 2-row rack.
    #[func]
    pub fn move_rack_tile_json(
        &mut self,
        from_row: i32,
        from_col: i32,
        to_row: i32,
        to_col: i32,
    ) -> GString {
        GString::from(
            self.session
                .move_rack_tile_json(from_row, from_col, to_row, to_col)
                .as_str(),
        )
    }

    /// Sorts the active unlocked human seat's rack by `"runs"` (`Seri Diz`) or `"sets"` (`Per Diz`).
    #[func]
    pub fn sort_rack_json(&mut self, mode: GString) -> GString {
        let mode_str = mode.to_string();
        GString::from(self.session.sort_rack_json(&mode_str).as_str())
    }

    /// Draws the top tile from the center stock for the active unlocked human seat.
    #[func]
    pub fn draw_from_stock_json(&mut self) -> GString {
        GString::from(self.session.draw_from_stock_json().as_str())
    }

    /// Draws the top tile from the previous seat's discard pile for the active unlocked human seat.
    #[func]
    pub fn draw_from_discard_json(&mut self) -> GString {
        GString::from(self.session.draw_from_discard_json().as_str())
    }

    /// Evaluates discard guard risk for `tile_id` on the active unlocked viewer's rack.
    #[func]
    pub fn check_discard_guard_json(&self, tile_id: i32) -> GString {
        GString::from(self.session.check_discard_guard_json(tile_id).as_str())
    }

    /// Lists all risky tiles (`işler taş` / non-winning real Okeys) on the active viewer's rack.
    #[func]
    pub fn list_risky_discards_json(&self) -> GString {
        GString::from(self.session.list_risky_discards_json().as_str())
    }

    /// Discards `tile_id` from the active human seat's rack, respecting the 101 move guard unless `force` is true.
    #[func]
    pub fn discard_tile_json(&mut self, tile_id: i32, force: bool) -> GString {
        GString::from(self.session.discard_tile_json(tile_id, force).as_str())
    }

    /// Finishes a Klasik Okey round by discarding `tile_id` with a valid 14-tile winning hand.
    #[func]
    pub fn finish_classic_round_json(&mut self, tile_id: i32) -> GString {
        GString::from(self.session.finish_classic_round_json(tile_id).as_str())
    }

    /// Declares gösterge (matching indicator copy) in Klasik Okey mode.
    #[func]
    pub fn declare_indicator_json(&mut self) -> GString {
        GString::from(self.session.declare_indicator_json().as_str())
    }

    /// Opens one or more runs/sets onto the 101 table (`melds_json`: `[[tile_id, ...], ...]`).
    #[func]
    pub fn open_101_series_json(&mut self, melds_json: GString) -> GString {
        let raw = melds_json.to_string();
        GString::from(self.session.open_101_series_json(&raw).as_str())
    }

    /// Opens one or more pairs onto the 101 table (`pairs_json`: `[[id0, id1], ...]`).
    #[func]
    pub fn open_101_pairs_json(&mut self, pairs_json: GString) -> GString {
        let raw = pairs_json.to_string();
        GString::from(self.session.open_101_pairs_json(&raw).as_str())
    }

    /// Lays off (`işleme`) a tile from the active human seat's rack onto an opened 101 table meld.
    #[func]
    pub fn lay_off_101_json(&mut self, tile_id: i32, meld_id: i32, placement: GString) -> GString {
        let placement_str = placement.to_string();
        GString::from(
            self.session
                .lay_off_101_json(tile_id, meld_id, &placement_str)
                .as_str(),
        )
    }

    /// Steps the active AI-controlled seat using `libreokey-ai` (alias of `step_ai_turn_json`).
    #[func]
    pub fn step_opponent_turn_json(&mut self) -> GString {
        GString::from(self.session.step_opponent_turn_json().as_str())
    }

    /// Runs `libreokey-ai` for the current AI seat using its configured difficulty.
    #[func]
    pub fn step_ai_turn_json(&mut self) -> GString {
        GString::from(self.session.step_ai_turn_json().as_str())
    }

    /// Returns a zero-leakage tactical hint powered by `libreokey-ai` for the `[H]` button.
    #[func]
    pub fn get_hint_json(&self) -> GString {
        GString::from(self.session.get_hint_json().as_str())
    }

    // -------------------------------------------------------------------------
    // pc#3 Interactive Tutorial Engine (`libreokey-tutorial`)
    // -------------------------------------------------------------------------

    /// Lists all 7 built-in tutorial scenarios grouped into `basic` (3) and `advanced` (4).
    #[func]
    pub fn list_tutorials_json(&self) -> GString {
        GString::from(TutorialController::list_tutorials_json().as_str())
    }

    /// Starts a deterministic interactive tutorial scenario by ID (e.g. `"classic_basics"`).
    #[func]
    pub fn start_tutorial_json(&mut self, tutorial_id: GString) -> GString {
        let id = tutorial_id.to_string();
        GString::from(self.tutorial.start_tutorial_json(&id).as_str())
    }

    /// Returns the latest tutorial state snapshot as JSON.
    #[func]
    pub fn get_tutorial_state_json(&self) -> GString {
        GString::from(self.tutorial.get_tutorial_state_json().as_str())
    }

    /// Submits a serialized `TutorialAction` JSON payload to the active tutorial session.
    #[func]
    pub fn submit_tutorial_action_json(&mut self, action_json: GString) -> GString {
        let raw = action_json.to_string();
        GString::from(self.tutorial.submit_tutorial_action_json(&raw).as_str())
    }

    /// Requests a curated + live AI hint for the active tutorial step.
    #[func]
    pub fn request_tutorial_hint_json(&mut self) -> GString {
        GString::from(self.tutorial.request_tutorial_hint_json().as_str())
    }

    /// Deterministically resets the active tutorial session back to Step 0.
    #[func]
    pub fn reset_tutorial_json(&mut self) -> GString {
        GString::from(self.tutorial.reset_tutorial_json().as_str())
    }

    /// Moves or swaps a tile on the learner's visual 2-row tutorial rack.
    #[func]
    pub fn move_tutorial_rack_tile_json(
        &mut self,
        from_row: i32,
        from_col: i32,
        to_row: i32,
        to_col: i32,
    ) -> GString {
        GString::from(
            self.tutorial
                .move_tutorial_rack_tile_json(from_row, from_col, to_row, to_col)
                .as_str(),
        )
    }

    /// Sorts the learner's visual 2-row tutorial rack by `"runs"` or `"sets"`.
    #[func]
    pub fn sort_tutorial_rack_json(&mut self, mode: GString) -> GString {
        let mode_str = mode.to_string();
        GString::from(self.tutorial.sort_tutorial_rack_json(&mode_str).as_str())
    }

    // -------------------------------------------------------------------------
    // pc#5 Online Protocol, PoW Solver, Quick Chat & Achievements
    // -------------------------------------------------------------------------

    /// Solves the deterministic SHA-256 registration Proof-of-Work challenge matching
    /// `libreokey/server` (`libreokey:register_pow:v1:{username_normalized}:{nonce}`).
    #[func]
    pub fn solve_registration_pow(&self, username: GString, difficulty: i32) -> GString {
        let user = username.to_string();
        GString::from(online::solve_registration_pow(&user, difficulty).as_str())
    }

    /// Validates a serialized `ClientMessage` JSON payload and encodes it into a versioned
    /// `ClientEnvelope` (`PROTOCOL_VERSION = 1`).
    #[func]
    pub fn encode_client_envelope_json(&self, request_id: i64, message_json: GString) -> GString {
        let raw = message_json.to_string();
        GString::from(online::encode_client_envelope_json(request_id, &raw).as_str())
    }

    /// Decodes a raw server JSON frame into a validated `ServerEnvelope` with structured error info.
    #[func]
    pub fn decode_server_envelope_json(&self, raw_json: GString) -> GString {
        let raw = raw_json.to_string();
        GString::from(online::decode_server_envelope_json(&raw).as_str())
    }

    /// Returns all 12 curated `QuickChatPhrase::ALL` presets with `id`, `i18n_key`, `tr`, and `en`.
    #[func]
    pub fn list_quick_chat_phrases_json(&self) -> GString {
        GString::from(online::list_quick_chat_phrases_json().as_str())
    }

    /// Returns all 27 standard `AchievementCatalog::standard()` entries with scope/tier metadata.
    #[func]
    pub fn list_achievements_catalog_json(&self) -> GString {
        GString::from(online::list_achievements_catalog_json().as_str())
    }

    /// Validates and normalizes an `OKY-XXXX` friend-table room code via `libreokey_protocol::RoomCode`.
    #[func]
    pub fn validate_room_code(&self, code: GString) -> GString {
        let raw = code.to_string();
        GString::from(online::validate_room_code(&raw).as_str())
    }

    /// Formats a serialized `RarestBadgeSelection` with catalog title/description keys and rarity %.
    #[func]
    pub fn format_rarest_badge_json(&self, badge_json: GString) -> GString {
        let raw = badge_json.to_string();
        GString::from(online::format_rarest_badge_json(&raw).as_str())
    }

    /// Projects an authoritative server `TableSnapshot` + `PlayerView` into the 2D table snapshot
    /// format while preserving the player's local 2-row visual rack arrangement.
    #[func]
    pub fn sync_online_match_view_json(
        &mut self,
        table_json: GString,
        view_json: GString,
    ) -> GString {
        let table_raw = table_json.to_string();
        let view_raw = view_json.to_string();
        GString::from(
            self.online_view
                .sync_view_json(&table_raw, &view_raw)
                .as_str(),
        )
    }

    /// Moves or swaps a tile on the player's local 2-row online rack.
    #[func]
    pub fn move_online_rack_tile_json(
        &mut self,
        from_row: i32,
        from_col: i32,
        to_row: i32,
        to_col: i32,
    ) -> GString {
        GString::from(
            self.online_view
                .move_rack_tile_json(from_row, from_col, to_row, to_col)
                .as_str(),
        )
    }

    /// Sorts the player's local 2-row online rack (`"runs"` or `"sets"`).
    #[func]
    pub fn sort_online_rack_json(&mut self, mode: GString) -> GString {
        let mode_str = mode.to_string();
        GString::from(self.online_view.sort_rack_json(&mode_str).as_str())
    }

    /// Evaluates local 101 move-guard / Classic finish risk strictly against the synced `PlayerView`.
    #[func]
    pub fn check_online_discard_guard_json(&self, tile_id: i32) -> GString {
        GString::from(self.online_view.check_discard_guard_json(tile_id).as_str())
    }

    /// Returns a zero-leakage tactical hint powered by `libreokey-ai` for the synced online `PlayerView`.
    #[func]
    pub fn get_online_hint_json(&self) -> GString {
        GString::from(self.online_view.get_hint_json().as_str())
    }
}
