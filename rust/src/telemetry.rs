//! Strictly online-only desktop telemetry bridge backed by `libreokey-telemetry`.
//!
//! Privacy & zero-offline-telemetry guarantees:
//! - Defaults to [`TelemetryMode::Offline`], in which NO [`OnlineTelemetryContext`] is ever
//!   allocated, every timing and pointer sample is immediately dropped, and flush always returns
//!   `has_batch = false`.
//! - Private friend rooms (`table_kind == "friend_table"`) are also forced into
//!   [`TelemetryMode::Offline`] so friends on private tables never emit telemetry.
//! - During active eligible online matches (`public_casual` / `ranked`), raw mouse pointer
//!   coordinates are folded locally into kinematic summaries via [`DesktopPointerAccumulator`] and
//!   never leave the client.

use libreokey_core::Seat;
use libreokey_protocol::TableId;
use libreokey_telemetry::{
    ClientInputSummary, DesktopPointerAccumulator, MoveTimingAccumulator, MoveTimingSample,
    OnlineTelemetryContext, PointerPoint, TelemetryMode,
};
use serde::{Deserialize, Serialize};

/// Maximum ephemeral pointer points buffered in a single in-flight stroke before auto-folding.
const MAX_ACTIVE_STROKE_POINTS: usize = 512;

/// Returns `true` strictly for online table kinds eligible for statistical telemetry (`public_casual`
/// and `ranked`). Private friend tables (`friend_table`) and offline sessions always return `false`.
pub fn is_table_kind_eligible_for_telemetry(table_kind: &str) -> bool {
    matches!(
        table_kind.trim().to_ascii_lowercase().as_str(),
        "public_casual" | "ranked"
    )
}

/// Parses a seat identifier (`"south"`, `"east"`, `"north"`, `"west"`) case-insensitively.
fn parse_seat(raw: &str) -> Option<Seat> {
    match raw.trim().to_ascii_lowercase().as_str() {
        "south" => Some(Seat::South),
        "east" => Some(Seat::East),
        "north" => Some(Seat::North),
        "west" => Some(Seat::West),
        _ => None,
    }
}

/// Parses a telemetry mode string strictly; anything other than `"online"` resolves to
/// [`TelemetryMode::Offline`].
fn parse_telemetry_mode(raw: &str) -> TelemetryMode {
    match raw.trim().to_ascii_lowercase().as_str() {
        "online" => TelemetryMode::Online,
        _ => TelemetryMode::Offline,
    }
}

/// JSON response returned by [`DesktopTelemetryCollector::configure_online_json`] and
/// [`DesktopTelemetryCollector::set_offline_json`].
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct TelemetryConfigResponse {
    /// Whether the configuration request succeeded without invalid online identifiers.
    pub ok: bool,
    /// Active telemetry mode (`"offline"` or `"online"`).
    pub mode: TelemetryMode,
    /// `true` strictly when an [`OnlineTelemetryContext`] is active and accepting samples.
    pub active: bool,
    /// Optional human-readable reason when disabled or invalid.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub reason: Option<String>,
}

/// JSON response returned by [`DesktopTelemetryCollector::flush_batch_json`].
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct TelemetryFlushResponse {
    /// Whether the flush operation executed cleanly.
    pub ok: bool,
    /// Active telemetry mode (`"offline"` or `"online"`).
    pub mode: TelemetryMode,
    /// `true` strictly when a validated `OnlineMatchTelemetryBatch` JSON string was emitted.
    pub has_batch: bool,
    /// Validated `OnlineMatchTelemetryBatch` JSON ready for `POST /api/v1/telemetry/match`.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub batch_json: Option<String>,
    /// Number of move timing samples summarized in the emitted batch (`0` when `has_batch == false`).
    pub move_count: u32,
    /// Number of pointer strokes summarized in the emitted batch (`0` when `has_batch == false`).
    pub stroke_count: u32,
    /// Optional explanation when no batch was emitted (e.g. `"offline_mode"` or `"insufficient_samples"`).
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub reason: Option<String>,
}

/// JSON response returned by [`DesktopTelemetryCollector::status_json`].
///
/// Intentionally exposes only aggregate counts and mode status—never raw coordinates or samples.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct TelemetryStatusResponse {
    /// Active telemetry mode (`"offline"` or `"online"`).
    pub mode: TelemetryMode,
    /// `true` strictly when an [`OnlineTelemetryContext`] is live.
    pub active: bool,
    /// Number of move timing samples accumulated in the current window.
    pub pending_moves: usize,
    /// Number of folded desktop pointer strokes in the current window.
    pub pending_strokes: u32,
}

/// Pure-Rust desktop telemetry collector enforcing strict online-only capture.
#[derive(Debug)]
pub struct DesktopTelemetryCollector {
    mode: TelemetryMode,
    context: Option<OnlineTelemetryContext>,
    timing: MoveTimingAccumulator,
    pointer: DesktopPointerAccumulator,
    active_stroke: Vec<PointerPoint>,
    window_start_turn: Option<u64>,
    window_end_turn: u64,
}

impl Default for DesktopTelemetryCollector {
    fn default() -> Self {
        Self::new()
    }
}

impl DesktopTelemetryCollector {
    /// Creates a new collector initialized strictly in [`TelemetryMode::Offline`].
    pub fn new() -> Self {
        Self {
            mode: TelemetryMode::Offline,
            context: None,
            timing: MoveTimingAccumulator::new(),
            pointer: DesktopPointerAccumulator::new(),
            active_stroke: Vec::new(),
            window_start_turn: None,
            window_end_turn: 0,
        }
    }

    /// Returns the current [`TelemetryMode`].
    pub const fn mode(&self) -> TelemetryMode {
        self.mode
    }

    /// Returns `true` strictly when running in [`TelemetryMode::Online`] with a live
    /// [`OnlineTelemetryContext`].
    pub fn is_online_active(&self) -> bool {
        self.mode.is_online() && self.context.is_some()
    }

    /// Forces [`TelemetryMode::Offline`], dropping any [`OnlineTelemetryContext`] and clearing all
    /// local accumulators.
    pub fn set_offline(&mut self) {
        self.mode = TelemetryMode::Offline;
        self.context = None;
        self.clear_accumulators();
    }

    /// Forces [`TelemetryMode::Offline`] and returns a serialized [`TelemetryConfigResponse`].
    pub fn set_offline_json(&mut self) -> String {
        self.set_offline();
        serde_json::to_string(&TelemetryConfigResponse {
            ok: true,
            mode: TelemetryMode::Offline,
            active: false,
            reason: Some("offline_mode".to_owned()),
        })
        .expect("telemetry config serializes")
    }

    /// Attempts to configure online desktop telemetry for an active match.
    ///
    /// Guarantees:
    /// - If `mode_str` is not `"online"` (e.g. `"offline"`), stays in [`TelemetryMode::Offline`]
    ///   and NEVER allocates an [`OnlineTelemetryContext`].
    /// - If `table_kind` is not `"public_casual"` or `"ranked"` (e.g. `"friend_table"`), forces
    ///   [`TelemetryMode::Offline`] and drops any prior context.
    pub fn configure_online_json(
        &mut self,
        mode_str: &str,
        table_kind: &str,
        table_id: &str,
        match_id: &str,
        seat_str: &str,
    ) -> String {
        let mode = parse_telemetry_mode(mode_str);
        if mode.is_offline() {
            // Double-check against libreokey_telemetry's mode guard invariant:
            // OnlineTelemetryContext::try_new(Offline, ...) always fails and allocates nothing.
            self.set_offline();
            return serde_json::to_string(&TelemetryConfigResponse {
                ok: true,
                mode: TelemetryMode::Offline,
                active: false,
                reason: Some("offline_mode".to_owned()),
            })
            .expect("telemetry config serializes");
        }

        if !is_table_kind_eligible_for_telemetry(table_kind) {
            self.set_offline();
            return serde_json::to_string(&TelemetryConfigResponse {
                ok: true,
                mode: TelemetryMode::Offline,
                active: false,
                reason: Some("table_kind_excluded".to_owned()),
            })
            .expect("telemetry config serializes");
        }

        let parsed_table_id = match TableId::new(table_id.trim()) {
            Ok(id) => id,
            Err(err) => {
                self.set_offline();
                return serde_json::to_string(&TelemetryConfigResponse {
                    ok: false,
                    mode: TelemetryMode::Offline,
                    active: false,
                    reason: Some(format!("invalid table_id: {err}")),
                })
                .expect("telemetry config serializes");
            }
        };

        let Some(seat) = parse_seat(seat_str) else {
            self.set_offline();
            return serde_json::to_string(&TelemetryConfigResponse {
                ok: false,
                mode: TelemetryMode::Offline,
                active: false,
                reason: Some(format!("invalid seat '{seat_str}'")),
            })
            .expect("telemetry config serializes");
        };

        let effective_match_id = if match_id.trim().is_empty() {
            parsed_table_id.as_str().to_owned()
        } else {
            match_id.trim().to_owned()
        };

        match OnlineTelemetryContext::try_new(mode, parsed_table_id, effective_match_id, seat) {
            Ok(ctx) => {
                self.clear_accumulators();
                self.mode = TelemetryMode::Online;
                self.context = Some(ctx);
                serde_json::to_string(&TelemetryConfigResponse {
                    ok: true,
                    mode: TelemetryMode::Online,
                    active: true,
                    reason: None,
                })
                .expect("telemetry config serializes")
            }
            Err(err) => {
                self.set_offline();
                serde_json::to_string(&TelemetryConfigResponse {
                    ok: false,
                    mode: TelemetryMode::Offline,
                    active: false,
                    reason: Some(err.to_string()),
                })
                .expect("telemetry config serializes")
            }
        }
    }

    /// Records a single move think time (ms) during an active online match.
    ///
    /// Immediately drops the sample and returns `false` when in [`TelemetryMode::Offline`].
    pub fn record_move_timing(
        &mut self,
        turn_seq: u64,
        think_time_ms: u32,
        action_kind: &str,
    ) -> bool {
        if !self.is_online_active() {
            return false;
        }
        let sample = MoveTimingSample::new(turn_seq, think_time_ms, action_kind);
        self.timing.record_sample(&sample);
        match self.window_start_turn {
            Some(start) => {
                if turn_seq < start {
                    self.window_start_turn = Some(turn_seq);
                }
                if turn_seq > self.window_end_turn {
                    self.window_end_turn = turn_seq;
                }
            }
            None => {
                self.window_start_turn = Some(turn_seq);
                self.window_end_turn = turn_seq;
            }
        }
        true
    }

    /// Appends a single ephemeral desktop pointer coordinate to the in-flight stroke buffer.
    ///
    /// Immediately drops the coordinate and returns `false` when in [`TelemetryMode::Offline`].
    /// Raw coordinates never leave this struct—they are folded locally by
    /// [`DesktopPointerAccumulator`] and cleared.
    pub fn record_pointer_point(&mut self, x: f32, y: f32, t_ms: u64) -> bool {
        if !self.is_online_active() {
            return false;
        }
        if !x.is_finite() || !y.is_finite() {
            return false;
        }
        let point = PointerPoint::new(x, y, t_ms);
        self.active_stroke.push(point);
        if self.active_stroke.len() >= MAX_ACTIVE_STROKE_POINTS {
            self.pointer.record_stroke(&self.active_stroke);
            self.active_stroke.clear();
            self.active_stroke.push(point);
        }
        true
    }

    /// Folds the in-flight pointer stroke into [`DesktopPointerAccumulator`] and clears the raw
    /// coordinate buffer.
    ///
    /// Always clears any buffer and returns `false` when in [`TelemetryMode::Offline`].
    pub fn commit_pointer_stroke(&mut self) -> bool {
        if !self.is_online_active() {
            self.active_stroke.clear();
            return false;
        }
        if self.active_stroke.len() < 2 {
            self.active_stroke.clear();
            return false;
        }
        let before = self.pointer.stroke_count();
        self.pointer.record_stroke(&self.active_stroke);
        self.active_stroke.clear();
        self.pointer.stroke_count() > before
    }

    /// Returns `true` when online telemetry is active and enough move timing and pointer stroke
    /// samples are accumulated to emit a validated batch.
    pub fn should_flush(&self, min_moves: usize) -> bool {
        if !self.is_online_active() {
            return false;
        }
        let threshold = min_moves.max(1);
        let has_pointer = self.pointer.stroke_count() > 0 || self.active_stroke.len() >= 2;
        self.timing.len() >= threshold && has_pointer
    }

    /// Builds and validates an [`libreokey_telemetry::OnlineMatchTelemetryBatch`] JSON string from
    /// accumulated online samples, clearing the window accumulators upon emission.
    ///
    /// Under [`TelemetryMode::Offline`], strictly returns `has_batch: false` with `batch_json: None`.
    pub fn flush_batch_json(&mut self) -> String {
        if self.mode.is_offline() {
            return serde_json::to_string(&TelemetryFlushResponse {
                ok: true,
                mode: TelemetryMode::Offline,
                has_batch: false,
                batch_json: None,
                move_count: 0,
                stroke_count: 0,
                reason: Some("offline_mode".to_owned()),
            })
            .expect("flush response serializes");
        }

        if self.active_stroke.len() >= 2 {
            self.pointer.record_stroke(&self.active_stroke);
        }
        self.active_stroke.clear();

        let Some(ctx) = self.context.as_ref() else {
            return serde_json::to_string(&TelemetryFlushResponse {
                ok: true,
                mode: TelemetryMode::Offline,
                has_batch: false,
                batch_json: None,
                move_count: 0,
                stroke_count: 0,
                reason: Some("no_online_context".to_owned()),
            })
            .expect("flush response serializes");
        };

        let (Some(timing_summary), Some(pointer_summary)) =
            (self.timing.summarize(), self.pointer.summarize())
        else {
            return serde_json::to_string(&TelemetryFlushResponse {
                ok: true,
                mode: TelemetryMode::Online,
                has_batch: false,
                batch_json: None,
                move_count: u32::try_from(self.timing.len()).unwrap_or(u32::MAX),
                stroke_count: self.pointer.stroke_count(),
                reason: Some("insufficient_samples".to_owned()),
            })
            .expect("flush response serializes");
        };

        let start_turn = self.window_start_turn.unwrap_or(0);
        let end_turn = self.window_end_turn.max(start_turn);
        let move_count = timing_summary.sample_count;
        let stroke_count = pointer_summary.stroke_count;

        match ctx
            .build_batch(
                start_turn,
                end_turn,
                timing_summary,
                ClientInputSummary::Desktop(pointer_summary),
            )
            .and_then(|batch| batch.to_json())
        {
            Ok(batch_json) => {
                self.clear_accumulators();
                serde_json::to_string(&TelemetryFlushResponse {
                    ok: true,
                    mode: TelemetryMode::Online,
                    has_batch: true,
                    batch_json: Some(batch_json),
                    move_count,
                    stroke_count,
                    reason: None,
                })
                .expect("flush response serializes")
            }
            Err(err) => {
                self.clear_accumulators();
                serde_json::to_string(&TelemetryFlushResponse {
                    ok: false,
                    mode: TelemetryMode::Online,
                    has_batch: false,
                    batch_json: None,
                    move_count: 0,
                    stroke_count: 0,
                    reason: Some(err.to_string()),
                })
                .expect("flush response serializes")
            }
        }
    }

    /// Returns a compact JSON status snapshot for diagnostics or UI assertions.
    pub fn status_json(&self) -> String {
        serde_json::to_string(&TelemetryStatusResponse {
            mode: self.mode,
            active: self.is_online_active(),
            pending_moves: self.timing.len(),
            pending_strokes: self.pointer.stroke_count(),
        })
        .expect("status serializes")
    }

    fn clear_accumulators(&mut self) {
        self.timing.clear();
        self.pointer.clear();
        self.active_stroke.clear();
        self.window_start_turn = None;
        self.window_end_turn = 0;
    }
}

#[cfg(test)]
mod tests {
    use libreokey_telemetry::{
        OnlineMatchTelemetryBatch, TELEMETRY_SCHEMA_VERSION, TelemetryError,
    };

    use super::*;

    #[test]
    fn offline_mode_strictly_forbids_context_and_emits_zero_batches() {
        // Direct guard invariant check against libreokey_telemetry
        let table_id = TableId::new("tbl-offline-check").unwrap();
        let err = OnlineTelemetryContext::try_new(
            TelemetryMode::Offline,
            table_id,
            "match-1",
            Seat::South,
        )
        .expect_err("Offline mode must forbid OnlineTelemetryContext creation");
        assert!(matches!(err, TelemetryError::OfflineTelemetryForbidden));

        // Collector defaults to Offline
        let mut collector = DesktopTelemetryCollector::new();
        assert_eq!(collector.mode(), TelemetryMode::Offline);
        assert!(!collector.is_online_active());

        // Attempting to configure with "offline" stays offline
        let cfg_raw =
            collector.configure_online_json("offline", "ranked", "tbl-1", "match-1", "south");
        let cfg: TelemetryConfigResponse = serde_json::from_str(&cfg_raw).unwrap();
        assert!(cfg.ok);
        assert_eq!(cfg.mode, TelemetryMode::Offline);
        assert!(!cfg.active);

        // Feeding moves and pointer strokes in offline mode drops all samples
        assert!(!collector.record_move_timing(1, 950, "draw_from_stock"));
        assert!(!collector.record_move_timing(2, 1340, "discard"));
        assert!(!collector.record_pointer_point(10.0, 20.0, 100));
        assert!(!collector.record_pointer_point(65.0, 48.0, 140));
        assert!(!collector.record_pointer_point(140.0, 92.0, 190));
        assert!(!collector.commit_pointer_stroke());
        assert!(!collector.should_flush(1));

        // Flush emits zero batches
        let flush_raw = collector.flush_batch_json();
        let flush: TelemetryFlushResponse = serde_json::from_str(&flush_raw).unwrap();
        assert!(flush.ok);
        assert_eq!(flush.mode, TelemetryMode::Offline);
        assert!(!flush.has_batch);
        assert!(flush.batch_json.is_none());
        assert_eq!(flush.move_count, 0);
        assert_eq!(flush.stroke_count, 0);
    }

    #[test]
    fn friend_table_is_excluded_from_online_telemetry() {
        let mut collector = DesktopTelemetryCollector::new();
        assert!(!is_table_kind_eligible_for_telemetry("friend_table"));
        assert!(is_table_kind_eligible_for_telemetry("public_casual"));
        assert!(is_table_kind_eligible_for_telemetry("ranked"));

        let cfg_raw = collector.configure_online_json(
            "online",
            "friend_table",
            "tbl-friend-1",
            "match-friend-1",
            "south",
        );
        let cfg: TelemetryConfigResponse = serde_json::from_str(&cfg_raw).unwrap();
        assert!(cfg.ok);
        assert_eq!(cfg.mode, TelemetryMode::Offline);
        assert!(!cfg.active);
        assert_eq!(cfg.reason.as_deref(), Some("table_kind_excluded"));

        assert!(!collector.record_move_timing(1, 800, "discard"));
        assert!(!collector.record_pointer_point(12.0, 14.0, 10));
        assert!(!collector.record_pointer_point(80.0, 95.0, 40));

        let flush: TelemetryFlushResponse =
            serde_json::from_str(&collector.flush_batch_json()).unwrap();
        assert!(!flush.has_batch);
        assert!(flush.batch_json.is_none());
    }

    #[test]
    fn online_mode_aggregates_timing_and_pointer_strokes_into_validated_batch() {
        let mut collector = DesktopTelemetryCollector::new();
        let cfg_raw = collector.configure_online_json(
            "online",
            "ranked",
            "tbl-ranked-42",
            "match-ranked-42",
            "east",
        );
        let cfg: TelemetryConfigResponse = serde_json::from_str(&cfg_raw).unwrap();
        assert!(cfg.ok);
        assert_eq!(cfg.mode, TelemetryMode::Online);
        assert!(cfg.active);

        // Feed move timings across turns 3..=6
        assert!(collector.record_move_timing(3, 620, "draw_from_stock"));
        assert!(collector.record_move_timing(4, 1480, "discard"));
        assert!(collector.record_move_timing(5, 910, "draw_from_discard"));
        assert!(collector.record_move_timing(6, 2150, "discard"));

        // Feed two curved human-like pointer strokes
        assert!(collector.record_pointer_point(100.0, 500.0, 1000));
        assert!(collector.record_pointer_point(160.0, 470.0, 1020));
        assert!(collector.record_pointer_point(235.0, 425.0, 1055));
        assert!(collector.record_pointer_point(310.0, 410.0, 1110));
        assert!(collector.commit_pointer_stroke());

        assert!(collector.record_pointer_point(310.0, 410.0, 2000));
        assert!(collector.record_pointer_point(390.0, 445.0, 2030));
        assert!(collector.record_pointer_point(480.0, 515.0, 2075));
        assert!(collector.commit_pointer_stroke());

        assert!(collector.should_flush(4));

        let flush_raw = collector.flush_batch_json();
        let flush: TelemetryFlushResponse = serde_json::from_str(&flush_raw).unwrap();
        assert!(flush.ok);
        assert_eq!(flush.mode, TelemetryMode::Online);
        assert!(flush.has_batch);
        assert_eq!(flush.move_count, 4);
        assert_eq!(flush.stroke_count, 2);

        let batch_json = flush.batch_json.expect("batch_json must be present");
        // Verify batch strictly passes libreokey_telemetry::OnlineMatchTelemetryBatch::from_json
        let batch = OnlineMatchTelemetryBatch::from_json(&batch_json)
            .expect("emitted batch must pass OnlineMatchTelemetryBatch::from_json");
        assert_eq!(batch.schema_version, TELEMETRY_SCHEMA_VERSION);
        assert_eq!(batch.table_id.as_str(), "tbl-ranked-42");
        assert_eq!(batch.match_id, "match-ranked-42");
        assert_eq!(batch.seat, Seat::East);
        assert_eq!(batch.window_start_turn, 3);
        assert_eq!(batch.window_end_turn, 6);
        assert_eq!(batch.timing.sample_count, 4);
        assert_eq!(batch.timing.min_ms, 620);
        assert_eq!(batch.timing.max_ms, 2150);

        match &batch.input {
            ClientInputSummary::Desktop(summary) => {
                assert_eq!(summary.stroke_count, 2);
                assert!(summary.mean_straightness_ratio > 0.0);
                assert!(summary.mean_straightness_ratio <= 1.0);
                assert!(summary.mean_curvature_entropy >= 0.0);
                assert!(summary.mean_velocity_cv >= 0.0);
            }
            other => panic!("expected Desktop summary, got {other:?}"),
        }

        // Accumulators must be cleared after flush
        let status: TelemetryStatusResponse =
            serde_json::from_str(&collector.status_json()).unwrap();
        assert!(status.active);
        assert_eq!(status.pending_moves, 0);
        assert_eq!(status.pending_strokes, 0);

        // Switching back to offline clears state and prevents future emission
        let off: TelemetryConfigResponse =
            serde_json::from_str(&collector.set_offline_json()).unwrap();
        assert_eq!(off.mode, TelemetryMode::Offline);
        assert!(!off.active);
        assert!(!collector.record_move_timing(7, 1000, "discard"));
    }
}
