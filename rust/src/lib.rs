//! Godot 4 GDExtension entry point for `libreokey-core`.

pub mod core_logic;

use godot::prelude::*;

struct LibreOkeyExtension;

#[gdextension]
unsafe impl ExtensionLibrary for LibreOkeyExtension {}

/// Godot-facing bridge to `libreokey-core` domain models, dealing, and rule helpers.
#[derive(GodotClass)]
#[class(init, base=RefCounted)]
pub struct LibreOkeyBridge {
    base: Base<RefCounted>,
}

#[godot_api]
impl LibreOkeyBridge {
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
}
