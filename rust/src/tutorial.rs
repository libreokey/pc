//! Pure-Rust interactive tutorial bridge controller backed by [`libreokey_tutorial`].
//!
//! All table projections are derived strictly from [`TutorialSession::player_view`]
//! (zero-information-leakage [`PlayerView`]).

use std::collections::{BTreeMap, HashSet};
use std::str::FromStr;

use libreokey_101::{FoldingMode, LayOffTarget, OpenKind, TurnPhase as Okey101TurnPhase};
use libreokey_classic::{TurnPhase as ClassicTurnPhase, validate_winning_hand};
use libreokey_core::{
    Indicator, PlayMode, Rack, RackDimensions, RackSlot, Seat, Team, Tile, TileFace, TileId,
    VariantId,
};
use libreokey_tutorial::{
    SpotlightTarget, StepOutcome, TutorialAction, TutorialCatalog, TutorialDescriptor,
    TutorialHint, TutorialId, TutorialProgress, TutorialSession, TutorialStepSpec, TutorialTier,
};
use libreokey_view::{PlayerEvent, PlayerView};
use serde::{Deserialize, Serialize};

use crate::core_logic::{BridgeErrorResponse, parse_godot_json};
use crate::session::{MeldSlotView, PairMeldView, TableMeldView, TileView};

/// Serialized catalog listing all built-in tutorial scenarios grouped by tier.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct TutorialCatalogResponse {
    pub ok: bool,
    pub basic: Vec<TutorialDescriptor>,
    pub advanced: Vec<TutorialDescriptor>,
    pub all: Vec<TutorialDescriptor>,
}

/// Serialized UI-ready view of a single tutorial step.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct TutorialStepView {
    pub step_index: usize,
    pub title_key: String,
    pub instruction_key: String,
    pub hint_key: String,
    pub title_tr: String,
    pub title_en: String,
    pub instruction_tr: String,
    pub instruction_en: String,
    pub spotlight: SpotlightTarget,
    pub prompt_cta_key: String,
    pub prompt_cta_tr: String,
    pub prompt_cta_en: String,
    pub canonical_action: TutorialAction,
}

impl TutorialStepView {
    fn from_spec(spec: &TutorialStepSpec) -> Self {
        Self {
            step_index: spec.step_index,
            title_key: spec.title_key.to_string(),
            instruction_key: spec.instruction_key.to_string(),
            hint_key: spec.hint_key.to_string(),
            title_tr: spec.title_tr.to_string(),
            title_en: spec.title_en.to_string(),
            instruction_tr: spec.instruction_tr.to_string(),
            instruction_en: spec.instruction_en.to_string(),
            spotlight: spec.spotlight.clone(),
            prompt_cta_key: spec.prompt_cta_key.to_string(),
            prompt_cta_tr: spec.prompt_cta_tr.to_string(),
            prompt_cta_en: spec.prompt_cta_en.to_string(),
            canonical_action: spec.canonical_action.clone(),
        }
    }
}

/// Serialized seat summary projected strictly from [`PlayerView`].
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct TutorialSeatView {
    pub seat: Seat,
    pub team: Team,
    pub is_partner_of_south: bool,
    pub tile_count: usize,
    pub discard_pile: Vec<TileView>,
    pub top_discard: Option<TileView>,
    pub has_opened: bool,
    pub open_kind: Option<OpenKind>,
    pub in_round_penalties: i32,
}

/// UI-ready tutorial table snapshot projected strictly from [`PlayerView`].
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct TutorialTableView {
    pub variant_id: String,
    pub play_mode: PlayMode,
    pub folding_mode: Option<FoldingMode>,
    pub indicator: TileFace,
    pub okey_face: TileFace,
    pub current_turn: Seat,
    pub turn_phase: String,
    pub turn_number: u32,
    pub stock_remaining: usize,
    pub seats: Vec<TutorialSeatView>,
    pub rack_dimensions: RackDimensions,
    pub rack_slots: Vec<Vec<Option<TileView>>>,
    pub risky_tile_ids: Vec<u8>,
    pub playable_targets_by_tile: BTreeMap<String, Vec<LayOffTarget>>,
    pub can_declare_indicator: bool,
    pub indicator_declared_by: Option<Seat>,
    pub legal_finish_tile_ids: Vec<u8>,
    pub can_draw_from_stock: bool,
    pub can_draw_from_discard: bool,
    pub table_melds: Vec<TableMeldView>,
    pub table_pairs: Vec<PairMeldView>,
    pub required_series_open_points: Option<u16>,
    pub required_pairs_open_count: Option<usize>,
    pub must_use_discard_tile: Option<u8>,
    pub outcome: Option<serde_json::Value>,
}

/// Full serialized response for `start_tutorial_json` and `reset_tutorial_json`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct TutorialStateResponse {
    pub ok: bool,
    pub descriptor: TutorialDescriptor,
    pub progress: TutorialProgress,
    pub current_step: Option<TutorialStepView>,
    pub player_view: PlayerView,
    pub table: TutorialTableView,
    pub initial_events: Vec<PlayerEvent>,
}

/// Full serialized response for `submit_tutorial_action_json`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct TutorialActionResponse {
    pub ok: bool,
    pub outcome: StepOutcome,
    pub state: TutorialStateResponse,
}

/// Full serialized response for `request_tutorial_hint_json`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct TutorialHintResponse {
    pub ok: bool,
    pub hint: TutorialHint,
    pub progress: TutorialProgress,
}

/// Stateful pure-Rust controller managing the active interactive tutorial session.
#[derive(Debug, Default, Clone)]
pub struct TutorialController {
    session: Option<TutorialSession>,
    visual_rack: Option<Rack>,
}

impl TutorialController {
    /// Creates an idle tutorial controller with no active scenario.
    pub fn new() -> Self {
        Self::default()
    }

    /// Lists all 7 built-in tutorials grouped into `basic` (3) and `advanced` (4).
    pub fn list_tutorials_json() -> String {
        let all: Vec<TutorialDescriptor> = TutorialCatalog::all().to_vec();
        let basic: Vec<TutorialDescriptor> = all
            .iter()
            .filter(|d| d.tier == TutorialTier::Basic)
            .cloned()
            .collect();
        let advanced: Vec<TutorialDescriptor> = all
            .iter()
            .filter(|d| d.tier == TutorialTier::Advanced)
            .cloned()
            .collect();
        let response = TutorialCatalogResponse {
            ok: true,
            basic,
            advanced,
            all,
        };
        serde_json::to_string(&response).expect("tutorial catalog serializes to JSON")
    }

    /// Starts a deterministic tutorial session for `tutorial_id` (e.g. `"classic_basics"`).
    pub fn start_tutorial_json(&mut self, tutorial_id: &str) -> String {
        let id = match TutorialId::from_str(tutorial_id.trim()) {
            Ok(parsed) => parsed,
            Err(err) => return serialize_error(err.to_string()),
        };

        let session = match TutorialSession::start(id) {
            Ok(started) => started,
            Err(err) => return serialize_error(err.to_string()),
        };

        let view = session.player_view();
        self.visual_rack = Some(view.my_rack().clone());
        self.session = Some(session);
        self.serialize_current_state()
    }

    /// Returns the active tutorial state snapshot as JSON.
    pub fn get_tutorial_state_json(&self) -> String {
        self.serialize_current_state()
    }

    /// Submits a serialized [`TutorialAction`] JSON payload to the active [`TutorialSession`].
    pub fn submit_tutorial_action_json(&mut self, action_json: &str) -> String {
        let action: TutorialAction = match parse_godot_json(action_json) {
            Ok(parsed) => parsed,
            Err(err) => return serialize_error(format!("invalid tutorial action JSON: {err}")),
        };

        let Some(session) = self.session.as_mut() else {
            return serialize_error("no active tutorial session".to_owned());
        };

        let outcome = match session.submit_action(action) {
            Ok(res) => res,
            Err(err) => return serialize_error(err.to_string()),
        };

        let view = session.player_view();
        if let Some(visual) = self.visual_rack.as_mut() {
            sync_visual_rack(view.my_rack(), visual);
        } else {
            self.visual_rack = Some(view.my_rack().clone());
        }

        let state = self.build_state_response().expect("active tutorial exists");
        let response = TutorialActionResponse {
            ok: true,
            outcome,
            state,
        };
        serde_json::to_string(&response).expect("tutorial action response serializes to JSON")
    }

    /// Requests a guided hint (curated TR/EN guidance + spotlight + live AI hint) for the active step.
    pub fn request_tutorial_hint_json(&mut self) -> String {
        let Some(session) = self.session.as_mut() else {
            return serialize_error("no active tutorial session".to_owned());
        };

        let hint = session.request_hint();
        let progress = session.progress();
        let response = TutorialHintResponse {
            ok: true,
            hint,
            progress,
        };
        serde_json::to_string(&response).expect("tutorial hint response serializes to JSON")
    }

    /// Deterministically resets the active tutorial session back to Step 0.
    pub fn reset_tutorial_json(&mut self) -> String {
        let Some(session) = self.session.as_mut() else {
            return serialize_error("no active tutorial session".to_owned());
        };

        session.reset();
        let view = session.player_view();
        self.visual_rack = Some(view.my_rack().clone());
        self.serialize_current_state()
    }

    /// Moves or swaps a tile on the learner's visual 2-row tutorial rack without mutating step state.
    pub fn move_tutorial_rack_tile_json(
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
        let Some(visual) = self.visual_rack.as_mut() else {
            return serialize_error("no active tutorial session".to_owned());
        };

        if let Err(err) = visual.move_or_swap(from, to) {
            return serialize_error(err.to_string());
        }
        self.serialize_current_state()
    }

    /// Sorts the learner's visual 2-row tutorial rack by `"runs"` or `"sets"`.
    pub fn sort_tutorial_rack_json(&mut self, mode: &str) -> String {
        let sort_runs = match mode.trim().to_ascii_lowercase().as_str() {
            "runs" | "seri" => true,
            "sets" | "per" => false,
            _ => {
                return serialize_error(format!(
                    "unsupported sort mode '{mode}': expected 'runs' or 'sets'"
                ));
            }
        };

        let Some(session) = self.session.as_ref() else {
            return serialize_error("no active tutorial session".to_owned());
        };
        let indicator = session.player_view().indicator();
        let Some(visual) = self.visual_rack.as_mut() else {
            return serialize_error("no active tutorial session".to_owned());
        };

        if sort_runs {
            visual.sort_for_runs(Some(&indicator));
        } else {
            visual.sort_for_sets(Some(&indicator));
        }
        self.serialize_current_state()
    }

    fn serialize_current_state(&self) -> String {
        match self.build_state_response() {
            Ok(state) => serde_json::to_string(&state).expect("tutorial state serializes to JSON"),
            Err(err) => serialize_error(err),
        }
    }

    fn build_state_response(&self) -> Result<TutorialStateResponse, String> {
        let Some(session) = self.session.as_ref() else {
            return Err("no active tutorial session".to_owned());
        };

        let player_view = session.player_view();
        let visual_rack = self
            .visual_rack
            .as_ref()
            .unwrap_or_else(|| player_view.my_rack());
        let table = project_tutorial_table(&player_view, visual_rack);

        Ok(TutorialStateResponse {
            ok: true,
            descriptor: session.descriptor().clone(),
            progress: session.progress(),
            current_step: session.current_step().map(TutorialStepView::from_spec),
            player_view,
            table,
            initial_events: session.initial_events().to_vec(),
        })
    }
}

fn project_tutorial_table(view: &PlayerView, visual_rack: &Rack) -> TutorialTableView {
    match view {
        PlayerView::Classic(classic) => {
            let indicator = classic.indicator;
            let play_mode = classic.config.play_mode;
            let seats = Seat::ALL
                .into_iter()
                .map(|seat| {
                    let discard_pile: Vec<TileView> = classic
                        .discard_pile(seat)
                        .iter()
                        .map(|tile| TileView::from_tile(tile, &indicator))
                        .collect();
                    let top_discard = discard_pile.last().cloned();
                    TutorialSeatView {
                        seat,
                        team: seat.team(),
                        is_partner_of_south: play_mode == PlayMode::Partnership
                            && seat == Seat::North,
                        tile_count: classic.tile_count(seat),
                        discard_pile,
                        top_discard,
                        has_opened: false,
                        open_kind: None,
                        in_round_penalties: 0,
                    }
                })
                .collect();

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

            let legal_finish_tile_ids =
                if classic.is_my_turn() && classic.turn_phase == ClassicTurnPhase::MustDiscard {
                    compute_classic_finish_tile_ids(&classic.my_rack, &indicator)
                } else {
                    Vec::new()
                };

            let outcome = classic
                .summary
                .as_ref()
                .map(|s| serde_json::to_value(s).expect("classic summary serializes"));

            TutorialTableView {
                variant_id: VariantId::CLASSIC.to_owned(),
                play_mode,
                folding_mode: None,
                indicator: indicator.face(),
                okey_face: indicator.okey_face(),
                current_turn: classic.current_turn,
                turn_phase,
                turn_number: classic.turn_number,
                stock_remaining: classic.stock_remaining,
                seats,
                rack_dimensions: visual_rack.dimensions(),
                rack_slots: serialize_rack_slots(visual_rack, &indicator),
                risky_tile_ids: Vec::new(),
                playable_targets_by_tile: BTreeMap::new(),
                can_declare_indicator: classic.can_declare_indicator(),
                indicator_declared_by: classic.indicator_declared_by,
                legal_finish_tile_ids,
                can_draw_from_stock,
                can_draw_from_discard,
                table_melds: Vec::new(),
                table_pairs: Vec::new(),
                required_series_open_points: None,
                required_pairs_open_count: None,
                must_use_discard_tile: None,
                outcome,
            }
        }
        PlayerView::Okey101(o101) => {
            let indicator = o101.indicator;
            let play_mode = o101.config.play_mode;
            let seats = Seat::ALL
                .into_iter()
                .map(|seat| {
                    let discard_pile: Vec<TileView> = o101
                        .discard_pile(seat)
                        .iter()
                        .map(|tile| TileView::from_tile(tile, &indicator))
                        .collect();
                    let top_discard = discard_pile.last().cloned();
                    TutorialSeatView {
                        seat,
                        team: seat.team(),
                        is_partner_of_south: play_mode == PlayMode::Partnership
                            && seat == Seat::North,
                        tile_count: o101.tile_count(seat),
                        discard_pile,
                        top_discard,
                        has_opened: o101.has_seat_opened(seat),
                        open_kind: o101.opening(seat).map(|rec| rec.kind),
                        in_round_penalties: o101.total_penalty_points(seat),
                    }
                })
                .collect();

            let turn_phase = match o101.turn_phase {
                Okey101TurnPhase::MustDraw => "must_draw",
                Okey101TurnPhase::MustDiscard => "must_discard",
                Okey101TurnPhase::Finished => "finished",
            }
            .to_owned();

            let can_draw_from_stock = o101.is_my_turn()
                && o101.turn_phase == Okey101TurnPhase::MustDraw
                && o101.stock_remaining > 0;
            let can_draw_from_discard = o101.is_my_turn()
                && o101.turn_phase == Okey101TurnPhase::MustDraw
                && o101.drawable_discard().is_some();

            let risks = o101.discard_risks();
            let risky_tile_ids: Vec<u8> = risks.iter().map(|r| r.tile_id.value()).collect();
            let mut playable_targets_by_tile: BTreeMap<String, Vec<LayOffTarget>> = BTreeMap::new();
            for tile in o101.my_rack.tiles() {
                if let Ok(report) = o101.check_discard_risk(tile.id())
                    && !report.playable_targets.is_empty()
                {
                    playable_targets_by_tile
                        .insert(tile.id().value().to_string(), report.playable_targets);
                }
            }

            let table_melds = o101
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

            let table_pairs = o101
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

            let outcome = o101
                .summary
                .as_ref()
                .map(|s| serde_json::to_value(s).expect("101 summary serializes"));

            TutorialTableView {
                variant_id: VariantId::OKEY_101.to_owned(),
                play_mode,
                folding_mode: Some(o101.config.folding),
                indicator: indicator.face(),
                okey_face: indicator.okey_face(),
                current_turn: o101.current_turn,
                turn_phase,
                turn_number: o101.turn_number,
                stock_remaining: o101.stock_remaining,
                seats,
                rack_dimensions: visual_rack.dimensions(),
                rack_slots: serialize_rack_slots(visual_rack, &indicator),
                risky_tile_ids,
                playable_targets_by_tile,
                can_declare_indicator: false,
                indicator_declared_by: None,
                legal_finish_tile_ids: Vec::new(),
                can_draw_from_stock,
                can_draw_from_discard,
                table_melds,
                table_pairs,
                required_series_open_points: Some(o101.required_series_open_points()),
                required_pairs_open_count: Some(o101.required_pairs_open_count()),
                must_use_discard_tile: o101.must_use_discard_tile.map(TileId::value),
                outcome,
            }
        }
    }
}

fn compute_classic_finish_tile_ids(rack: &Rack, indicator: &Indicator) -> Vec<u8> {
    let tiles: Vec<Tile> = rack.tiles().collect();
    if tiles.len() != 15 {
        return Vec::new();
    }
    let mut finish_ids = Vec::new();
    let mut remaining = Vec::with_capacity(14);
    for (idx, candidate) in tiles.iter().enumerate() {
        remaining.clear();
        for (other_idx, &tile) in tiles.iter().enumerate() {
            if other_idx != idx {
                remaining.push(tile);
            }
        }
        if validate_winning_hand(&remaining, indicator).is_some() {
            finish_ids.push(candidate.id().value());
        }
    }
    finish_ids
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
    use libreokey_classic::ClassicAction;

    use super::*;

    #[test]
    fn lists_all_seven_tutorials_grouped_by_basic_and_advanced() {
        let catalog: TutorialCatalogResponse =
            serde_json::from_str(&TutorialController::list_tutorials_json()).unwrap();
        assert!(catalog.ok);
        assert_eq!(catalog.all.len(), 7);
        assert_eq!(catalog.basic.len(), 3);
        assert_eq!(catalog.advanced.len(), 4);
        for desc in &catalog.all {
            assert!(!desc.title_tr.is_empty());
            assert!(!desc.title_en.is_empty());
            assert!(!desc.summary_tr.is_empty());
            assert!(!desc.summary_en.is_empty());
            assert!(desc.step_count > 0);
        }
    }

    #[test]
    fn wrong_move_returns_guidance_without_mutating_step_and_hint_works() {
        let mut ctrl = TutorialController::new();
        let started: TutorialStateResponse =
            serde_json::from_str(&ctrl.start_tutorial_json("classic_basics")).unwrap();
        assert!(started.ok);
        assert_eq!(started.progress.step_index, 0);
        assert_eq!(started.progress.mistakes_made, 0);
        assert!(started.current_step.is_some());

        // Step 0 expects DeclareIndicator; submitting DrawFromStock is wrong & illegal in MustDiscard.
        let wrong_action =
            serde_json::to_string(&TutorialAction::Classic(ClassicAction::DrawFromStock)).unwrap();
        let wrong_resp: TutorialActionResponse =
            serde_json::from_str(&ctrl.submit_tutorial_action_json(&wrong_action)).unwrap();
        assert!(wrong_resp.ok);
        assert!(matches!(wrong_resp.outcome, StepOutcome::WrongMove { .. }));
        assert_eq!(wrong_resp.state.progress.step_index, 0);
        assert_eq!(wrong_resp.state.progress.mistakes_made, 1);
        assert_eq!(wrong_resp.state.player_view, started.player_view);

        // Request hint
        let hint_resp: TutorialHintResponse =
            serde_json::from_str(&ctrl.request_tutorial_hint_json()).unwrap();
        assert!(hint_resp.ok);
        assert_eq!(hint_resp.progress.hints_used, 1);
        assert!(!hint_resp.hint.hint_tr.is_empty());
        assert!(!hint_resp.hint.hint_en.is_empty());
        assert!(hint_resp.hint.suggested_tutorial_action.is_some());

        // Reset restores step_index, mistakes, hints to 0
        let reset: TutorialStateResponse =
            serde_json::from_str(&ctrl.reset_tutorial_json()).unwrap();
        assert!(reset.ok);
        assert_eq!(reset.progress.step_index, 0);
        assert_eq!(reset.progress.mistakes_made, 0);
        assert_eq!(reset.progress.hints_used, 0);
    }

    #[test]
    fn full_walkthrough_of_all_seven_scenarios_via_bridge_json() {
        let catalog: TutorialCatalogResponse =
            serde_json::from_str(&TutorialController::list_tutorials_json()).unwrap();
        let mut ctrl = TutorialController::new();

        for descriptor in catalog.all {
            let mut state: TutorialStateResponse =
                serde_json::from_str(&ctrl.start_tutorial_json(descriptor.id.as_str())).unwrap();
            assert!(state.ok);
            assert_eq!(state.progress.total_steps, descriptor.step_count);

            let mut completed = false;
            for step_idx in 0..descriptor.step_count {
                let step = state
                    .current_step
                    .clone()
                    .expect("active step before completion");
                assert_eq!(step.step_index, step_idx);
                assert!(!step.prompt_cta_tr.is_empty());
                assert!(!step.prompt_cta_en.is_empty());

                let action_json = serde_json::to_string(&step.canonical_action).unwrap();
                let resp: TutorialActionResponse =
                    serde_json::from_str(&ctrl.submit_tutorial_action_json(&action_json)).unwrap();
                assert!(resp.ok);
                state = resp.state;

                if step_idx + 1 < descriptor.step_count {
                    assert!(matches!(resp.outcome, StepOutcome::Advanced { .. }));
                } else {
                    assert!(matches!(resp.outcome, StepOutcome::Completed { .. }));
                    assert!(state.progress.completed);
                    assert!(state.current_step.is_none());
                    completed = true;
                }
            }
            assert!(completed, "scenario {} did not complete", descriptor.id);
        }
    }

    #[test]
    fn tutorial_rack_sort_and_invalid_inputs_handled_cleanly() {
        let mut ctrl = TutorialController::new();
        let no_session: BridgeErrorResponse =
            serde_json::from_str(&ctrl.reset_tutorial_json()).unwrap();
        assert!(!no_session.ok);

        let bad_id: BridgeErrorResponse =
            serde_json::from_str(&ctrl.start_tutorial_json("nonexistent_tutorial")).unwrap();
        assert!(!bad_id.ok);

        let started: TutorialStateResponse =
            serde_json::from_str(&ctrl.start_tutorial_json("okey101_basics")).unwrap();
        assert!(started.ok);

        let sorted: TutorialStateResponse =
            serde_json::from_str(&ctrl.sort_tutorial_rack_json("runs")).unwrap();
        assert!(sorted.ok);
        assert_eq!(sorted.table.variant_id, "okey101");

        let moved: TutorialStateResponse =
            serde_json::from_str(&ctrl.move_tutorial_rack_tile_json(0, 0, 1, 14)).unwrap();
        assert!(moved.ok);
    }
}
