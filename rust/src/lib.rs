//! Godot 4 GDExtension entry point for `libreokey-core`, `libreokey-classic`, and `libreokey-101`.

pub mod core_logic;
pub mod session;

use godot::prelude::*;

use crate::session::TableSession;

struct LibreOkeyExtension;

#[gdextension]
unsafe impl ExtensionLibrary for LibreOkeyExtension {}

/// Godot-facing bridge to `libreokey-core`, `libreokey-classic`, and `libreokey-101`.
#[derive(GodotClass)]
#[class(init, base=RefCounted)]
pub struct LibreOkeyBridge {
    base: Base<RefCounted>,
    session: TableSession,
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
    // pc#2 live game table session & 101 move-guard methods
    // -------------------------------------------------------------------------

    /// Starts a live local round (`classic` or `okey101`, `solo` or `partnership`,
    /// `non_folding` or `folding`) and returns the full JSON table snapshot.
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

    /// Returns the latest full JSON table snapshot for the active round.
    #[func]
    pub fn get_table_snapshot_json(&self) -> GString {
        GString::from(self.session.get_table_snapshot_json().as_str())
    }

    /// Moves or swaps a tile on South's 2-row rack (`Rack::move_or_swap`).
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

    /// Sorts South's rack by `"runs"` (`Seri Diz`) or `"sets"` (`Per Diz`).
    #[func]
    pub fn sort_rack_json(&mut self, mode: GString) -> GString {
        let mode_str = mode.to_string();
        GString::from(self.session.sort_rack_json(&mode_str).as_str())
    }

    /// Draws the top tile from the center stock for South.
    #[func]
    pub fn draw_from_stock_json(&mut self) -> GString {
        GString::from(self.session.draw_from_stock_json().as_str())
    }

    /// Draws the top tile from the previous seat's discard pile for South.
    #[func]
    pub fn draw_from_discard_json(&mut self) -> GString {
        GString::from(self.session.draw_from_discard_json().as_str())
    }

    /// Evaluates discard guard risk for `tile_id` on South's rack.
    #[func]
    pub fn check_discard_guard_json(&self, tile_id: i32) -> GString {
        GString::from(self.session.check_discard_guard_json(tile_id).as_str())
    }

    /// Lists all risky tiles (`işler taş` / non-winning real Okeys) on South's rack.
    #[func]
    pub fn list_risky_discards_json(&self) -> GString {
        GString::from(self.session.list_risky_discards_json().as_str())
    }

    /// Discards `tile_id` from South's rack, respecting the 101 move guard unless `force` is true.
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

    /// Lays off (`işleme`) a tile from South's rack onto an opened 101 table meld.
    #[func]
    pub fn lay_off_101_json(&mut self, tile_id: i32, meld_id: i32, placement: GString) -> GString {
        let placement_str = placement.to_string();
        GString::from(
            self.session
                .lay_off_101_json(tile_id, meld_id, &placement_str)
                .as_str(),
        )
    }

    /// Steps one opponent seat (`East`, `North`, or `West`) through a legal draw + discard turn.
    #[func]
    pub fn step_opponent_turn_json(&mut self) -> GString {
        GString::from(self.session.step_opponent_turn_json().as_str())
    }

    /// Returns a tabletop / guard hint payload for the `[H]` shortcut (wired for `pc#3` AI hints).
    #[func]
    pub fn get_hint_json(&self) -> GString {
        GString::from(self.session.get_hint_json().as_str())
    }
}
