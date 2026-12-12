//! Pure-Rust logic backing [`crate::LibreOkeyBridge`].
//!
//! Kept decoupled from Godot runtime bindings so all domain interactions, JSON schemas,
//! and edge cases are directly verifiable via `cargo test`.

use libreokey_core::{
    Deck, DeckSpec, EffectiveTile, HandSpec, Indicator, PlayMode, STANDARD_DECK_SIZE, Seat,
    SeededRng, Tile, TileColor, TileFace, TileId, TileKind, TileNumber, VariantDescriptor,
    VariantId, VariantRegistry,
};
use serde::{Deserialize, Serialize, de::DeserializeOwned};

/// Semantic version reported by the bridge crate (aligned with `libreokey-core`).
pub const CORE_VERSION: &str = env!("CARGO_PKG_VERSION");

/// JSON error envelope returned when a bridge call receives invalid input.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct BridgeErrorResponse {
    pub ok: bool,
    pub error: String,
}

impl BridgeErrorResponse {
    fn new(error: impl Into<String>) -> Self {
        Self {
            ok: false,
            error: error.into(),
        }
    }
}

/// Tile projection serialized for Godot UI previews and hand rendering.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct PreviewTile {
    pub id: u8,
    pub is_false_okey: bool,
    pub color: Option<TileColor>,
    pub number: Option<u8>,
    pub is_real_okey: bool,
    pub effective: EffectiveTile,
}

impl PreviewTile {
    fn from_tile(tile: &Tile, indicator: &Indicator) -> Self {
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

/// Serializable summary of a deterministic initial deal preview.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct PreviewDealResponse {
    pub ok: bool,
    pub variant_id: String,
    pub seed: i64,
    pub deck_size: usize,
    pub indicator: TileFace,
    pub okey_face: TileFace,
    pub starting_seat: Seat,
    pub remaining_stock: usize,
    pub hand_counts: [usize; 4],
    pub south_hand: Vec<PreviewTile>,
}

/// Serializable resolution of an indicator tile into its real Okey and false okey semantics.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct IndicatorResolutionResponse {
    pub ok: bool,
    pub indicator: TileFace,
    pub okey_face: TileFace,
    pub real_okey_effective: EffectiveTile,
    pub false_okey_effective: EffectiveTile,
}

/// Returns the core bridge version string.
pub fn core_version() -> &'static str {
    CORE_VERSION
}

/// Returns the canonical Turkish Okey standard deck size (`106`).
pub fn standard_deck_size() -> i32 {
    i32::try_from(STANDARD_DECK_SIZE).expect("standard deck size fits in i32")
}

/// Builds the default [`VariantRegistry`] containing Klasik and 101 Okey descriptors.
pub fn default_variant_registry() -> VariantRegistry {
    let mut registry = VariantRegistry::new();

    registry
        .register(VariantDescriptor {
            id: VariantId::new(VariantId::CLASSIC).expect("valid classic id"),
            name_key: "VARIANT_CLASSIC_NAME".to_owned(),
            description_key: "VARIANT_CLASSIC_DESC".to_owned(),
            supported_modes: vec![PlayMode::Solo, PlayMode::Partnership],
            deck_spec: DeckSpec::standard_106(),
            hand_spec: HandSpec::classic(),
        })
        .expect("classic descriptor is valid");

    registry
        .register(VariantDescriptor {
            id: VariantId::new(VariantId::OKEY_101).expect("valid okey101 id"),
            name_key: "VARIANT_101_NAME".to_owned(),
            description_key: "VARIANT_101_DESC".to_owned(),
            supported_modes: vec![PlayMode::Solo, PlayMode::Partnership],
            deck_spec: DeckSpec::standard_106(),
            hand_spec: HandSpec::okey_101(),
        })
        .expect("okey101 descriptor is valid");

    registry
}

/// Serializes the default variant descriptors as JSON.
pub fn default_variant_descriptors_json() -> String {
    let registry = default_variant_registry();
    let descriptors: Vec<&VariantDescriptor> = registry.list().collect();
    serde_json::to_string(&descriptors).expect("variant descriptors serialize to JSON")
}

/// Deals a deterministic preview round for `variant_id` (`"classic"` or `"okey101"`) using `seed`.
pub fn preview_deal_json(variant_id: &str, seed: i64) -> String {
    let normalized = variant_id.trim().to_ascii_lowercase();
    let hand_spec = match normalized.as_str() {
        VariantId::CLASSIC => HandSpec::classic(),
        VariantId::OKEY_101 => HandSpec::okey_101(),
        _ => {
            return serialize_error(format!(
                "unsupported variant '{variant_id}': expected 'classic' or 'okey101'"
            ));
        }
    };

    let mut deck = Deck::standard_106();
    let mut rng = SeededRng::from_u64(seed as u64);
    deck.shuffle(&mut rng);

    let deal = match deck.deal_initial(hand_spec, Seat::South, &mut rng) {
        Ok(deal) => deal,
        Err(err) => return serialize_error(err.to_string()),
    };

    let hand_counts = [
        deal.hand(Seat::South).len(),
        deal.hand(Seat::East).len(),
        deal.hand(Seat::North).len(),
        deal.hand(Seat::West).len(),
    ];

    let south_hand = deal
        .hand(Seat::South)
        .iter()
        .map(|tile| PreviewTile::from_tile(tile, &deal.indicator))
        .collect();

    let response = PreviewDealResponse {
        ok: true,
        variant_id: normalized,
        seed,
        deck_size: STANDARD_DECK_SIZE,
        indicator: deal.indicator.face(),
        okey_face: deal.indicator.okey_face(),
        starting_seat: deal.starting_seat,
        remaining_stock: deck.remaining(),
        hand_counts,
        south_hand,
    };

    serde_json::to_string(&response).expect("preview deal response serializes to JSON")
}

/// Resolves an indicator `(color, number)` into the real Okey face and false okey semantics.
pub fn resolve_indicator_json(color: &str, number: i32) -> String {
    let Some(tile_color) = parse_tile_color(color) else {
        return serialize_error(format!(
            "invalid tile color '{color}': expected red, yellow, blue, or black"
        ));
    };

    let Ok(raw_number) = u8::try_from(number) else {
        return serialize_error(format!(
            "invalid tile number {number}: expected value in 1..=13"
        ));
    };

    let tile_number = match TileNumber::new(raw_number) {
        Ok(valid) => valid,
        Err(err) => return serialize_error(err.to_string()),
    };

    let indicator_tile = Tile::numbered(TileId(0), tile_color, tile_number);
    let indicator = match Indicator::new(indicator_tile) {
        Ok(ind) => ind,
        Err(err) => return serialize_error(err.to_string()),
    };

    let okey_face = indicator.okey_face();
    let real_okey_sample = Tile::numbered(TileId(1), okey_face.color, okey_face.number);
    let false_okey_sample = Tile::false_okey(TileId(104));

    let response = IndicatorResolutionResponse {
        ok: true,
        indicator: indicator.face(),
        okey_face,
        real_okey_effective: indicator.effective_tile(&real_okey_sample),
        false_okey_effective: indicator.effective_tile(&false_okey_sample),
    };

    serde_json::to_string(&response).expect("indicator resolution serializes to JSON")
}

fn parse_tile_color(raw: &str) -> Option<TileColor> {
    match raw.trim().to_lowercase().as_str() {
        "red" | "kirmizi" | "kırmızı" => Some(TileColor::Red),
        "yellow" | "sari" | "sarı" => Some(TileColor::Yellow),
        "blue" | "mavi" => Some(TileColor::Blue),
        "black" | "siyah" => Some(TileColor::Black),
        _ => None,
    }
}

/// Recursively converts integral floating-point JSON numbers (e.g. `20.0`, `0.0`, `-101.0`)
/// emitted by GDScript's `JSON.parse_string()` -> `JSON.stringify()` round-trips back into
/// integer `serde_json::Number` values so strongly-typed integer fields deserialize cleanly.
///
/// Non-integral floats (e.g. `12.5`) are preserved verbatim.
pub fn normalize_godot_json_value(value: &mut serde_json::Value) {
    match value {
        serde_json::Value::Number(num) => {
            if !num.is_i64()
                && !num.is_u64()
                && let Some(f) = num.as_f64()
                && f.is_finite()
                && f.fract() == 0.0
            {
                // `u64::MAX as f64` rounds up to 2^64, so strictly `< u64::MAX as f64` guarantees
                // exact unsigned conversion without saturation. `i64::MIN as f64` is exact (-2^63).
                if f >= 0.0 && f < (u64::MAX as f64) {
                    *num = serde_json::Number::from(f as u64);
                } else if f >= (i64::MIN as f64) && f < 0.0 {
                    *num = serde_json::Number::from(f as i64);
                }
            }
        }
        serde_json::Value::Array(items) => {
            for item in items {
                normalize_godot_json_value(item);
            }
        }
        serde_json::Value::Object(map) => {
            for val in map.values_mut() {
                normalize_godot_json_value(val);
            }
        }
        _ => {}
    }
}

/// Parses JSON originating from GDScript (where `JSON.parse_string()` decodes all numbers as
/// `float`) into a strongly-typed Rust value by normalizing integral floats before deserializing.
pub fn parse_godot_json<T: DeserializeOwned>(raw: &str) -> Result<T, serde_json::Error> {
    let mut value: serde_json::Value = serde_json::from_str(raw)?;
    normalize_godot_json_value(&mut value);
    serde_json::from_value(value)
}

fn serialize_error(message: String) -> String {
    serde_json::to_string(&BridgeErrorResponse::new(message))
        .expect("error response serializes to JSON")
}

#[cfg(test)]
mod tests {
    use std::collections::HashSet;

    use super::*;

    #[test]
    fn reports_version_and_standard_deck_size() {
        assert!(!core_version().is_empty());
        assert_eq!(standard_deck_size(), 106);
    }

    #[test]
    fn default_variant_descriptors_include_classic_and_okey_101() {
        let json = default_variant_descriptors_json();
        let descriptors: Vec<VariantDescriptor> =
            serde_json::from_str(&json).expect("valid descriptors JSON");

        assert_eq!(descriptors.len(), 2);
        assert_eq!(descriptors[0].id.as_str(), VariantId::CLASSIC);
        assert_eq!(descriptors[0].hand_spec, HandSpec::classic());
        assert_eq!(descriptors[1].id.as_str(), VariantId::OKEY_101);
        assert_eq!(descriptors[1].hand_spec, HandSpec::okey_101());
    }

    #[test]
    fn preview_deal_is_deterministic_for_classic_and_101() {
        let classic_a: PreviewDealResponse =
            serde_json::from_str(&preview_deal_json("classic", 2026)).expect("valid JSON");
        let classic_b: PreviewDealResponse =
            serde_json::from_str(&preview_deal_json("classic", 2026)).expect("valid JSON");

        assert!(classic_a.ok);
        assert_eq!(classic_a, classic_b);
        assert_eq!(classic_a.deck_size, 106);
        assert_eq!(classic_a.starting_seat, Seat::South);
        assert_eq!(classic_a.hand_counts, [15, 14, 14, 14]);
        assert_eq!(classic_a.remaining_stock, 48);
        assert_eq!(classic_a.south_hand.len(), 15);
        assert_eq!(
            classic_a.hand_counts.iter().sum::<usize>() + classic_a.remaining_stock + 1,
            STANDARD_DECK_SIZE
        );
        assert_eq!(
            classic_a.okey_face,
            TileFace::new(
                classic_a.indicator.color,
                classic_a.indicator.number.next_cyclic()
            )
        );

        let ids: HashSet<u8> = classic_a.south_hand.iter().map(|t| t.id).collect();
        assert_eq!(ids.len(), classic_a.south_hand.len());
        for tile in &classic_a.south_hand {
            if tile.is_real_okey {
                assert_eq!(tile.effective, EffectiveTile::Wildcard);
            } else if tile.is_false_okey {
                assert_eq!(tile.effective, EffectiveTile::Fixed(classic_a.okey_face));
            }
        }

        let okey101: PreviewDealResponse =
            serde_json::from_str(&preview_deal_json("okey101", 101)).expect("valid JSON");
        assert!(okey101.ok);
        assert_eq!(okey101.hand_counts, [22, 21, 21, 21]);
        assert_eq!(okey101.remaining_stock, 20);
        assert_eq!(okey101.south_hand.len(), 22);
        assert_eq!(
            okey101.hand_counts.iter().sum::<usize>() + okey101.remaining_stock + 1,
            STANDARD_DECK_SIZE
        );
    }

    #[test]
    fn preview_deal_handles_negative_seeds_deterministically() {
        let a: PreviewDealResponse =
            serde_json::from_str(&preview_deal_json("classic", -42)).expect("valid JSON");
        let b: PreviewDealResponse =
            serde_json::from_str(&preview_deal_json("classic", -42)).expect("valid JSON");
        assert!(a.ok);
        assert_eq!(a, b);
    }

    #[test]
    fn preview_deal_rejects_unknown_variant() {
        let err: BridgeErrorResponse =
            serde_json::from_str(&preview_deal_json("unknown", 42)).expect("valid error JSON");
        assert!(!err.ok);
        assert!(err.error.contains("unsupported variant"));
    }

    #[test]
    fn resolve_indicator_handles_cyclic_wrap_and_false_okey_semantics() {
        let resolved: IndicatorResolutionResponse =
            serde_json::from_str(&resolve_indicator_json("red", 13)).expect("valid JSON");

        assert!(resolved.ok);
        assert_eq!(
            resolved.indicator,
            TileFace::new(TileColor::Red, TileNumber::new(13).unwrap())
        );
        let expected_okey = TileFace::new(TileColor::Red, TileNumber::new(1).unwrap());
        assert_eq!(resolved.okey_face, expected_okey);
        assert_eq!(resolved.real_okey_effective, EffectiveTile::Wildcard);
        assert_eq!(
            resolved.false_okey_effective,
            EffectiveTile::Fixed(expected_okey)
        );

        let turkish: IndicatorResolutionResponse =
            serde_json::from_str(&resolve_indicator_json("Sarı", 6)).expect("valid JSON");
        assert!(turkish.ok);
        assert_eq!(turkish.okey_face.color, TileColor::Yellow);
        assert_eq!(turkish.okey_face.number.value(), 7);
    }

    #[test]
    fn resolve_indicator_rejects_invalid_color_or_number() {
        let bad_color: BridgeErrorResponse =
            serde_json::from_str(&resolve_indicator_json("purple", 5)).expect("valid JSON");
        assert!(!bad_color.ok);
        assert!(bad_color.error.contains("invalid tile color"));

        let bad_low: BridgeErrorResponse =
            serde_json::from_str(&resolve_indicator_json("blue", 0)).expect("valid JSON");
        assert!(!bad_low.ok);
        assert!(bad_low.error.contains("invalid tile number"));

        let bad_high: BridgeErrorResponse =
            serde_json::from_str(&resolve_indicator_json("black", 14)).expect("valid JSON");
        assert!(!bad_high.ok);
        assert!(bad_high.error.contains("invalid tile number"));
    }

    #[test]
    fn parse_godot_json_normalizes_integral_floats_and_preserves_fractional_floats() {
        #[derive(Debug, PartialEq, Deserialize)]
        struct Sample {
            count_u64: u64,
            delta_i32: i32,
            tile_id_u8: u8,
            ratio_f64: f64,
            whole_f64: f64,
            nested: Vec<i32>,
        }

        let gdscript_json = r#"{
            "count_u64": 40.0,
            "delta_i32": -101.0,
            "tile_id_u8": 0.0,
            "ratio_f64": 12.5,
            "whole_f64": 20.0,
            "nested": [1.0, 2.0, 3.0]
        }"#;

        let parsed: Sample = parse_godot_json(gdscript_json).expect("normalizes GDScript floats");
        assert_eq!(parsed.count_u64, 40);
        assert_eq!(parsed.delta_i32, -101);
        assert_eq!(parsed.tile_id_u8, 0);
        assert!((parsed.ratio_f64 - 12.5).abs() < f64::EPSILON);
        assert!((parsed.whole_f64 - 20.0).abs() < f64::EPSILON);
        assert_eq!(parsed.nested, vec![1, 2, 3]);
    }
}
