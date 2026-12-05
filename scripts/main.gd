extends Control
## Main landing shell showcasing LibreOkey branding, eye-friendly theme, TR+EN i18n,
## colorblind-safe tile preview, live libreokey/core GDExtension status, and the
## 2D Game Table launcher (Klasik / 101 Katlamasız / 101 Katlamalı × Tekli 4p / 2v2 Ortili).

const BRIDGE_CLASS_NAME := &"LibreOkeyBridge"
const GAME_TABLE_SCENE_PATH := "res://scenes/game_table.tscn"

const SAMPLE_TILE_NUMBERS: Dictionary = {
	"red": 7,
	"yellow": 11,
	"blue": 4,
	"black": 13,
}
const COLOR_LABEL_KEYS: Dictionary = {
	"red": "TILE_COLOR_RED",
	"yellow": "TILE_COLOR_YELLOW",
	"blue": "TILE_COLOR_BLUE",
	"black": "TILE_COLOR_BLACK",
}

@onready var _title_label: Label = %TitleLabel
@onready var _subtitle_label: Label = %SubtitleLabel
@onready var _lang_tr_button: Button = %LangTrButton
@onready var _lang_en_button: Button = %LangEnButton
@onready var _colorblind_toggle: CheckButton = %ColorblindToggle

@onready var _launcher_heading: Label = %LauncherHeading
@onready var _launch_classic_button: Button = %LaunchClassicButton
@onready var _launch_101_non_folding_button: Button = %Launch101NonFoldingButton
@onready var _launch_101_folding_button: Button = %Launch101FoldingButton
@onready var _launch_mode_solo_button: Button = %LaunchModeSoloButton
@onready var _launch_mode_partnership_button: Button = %LaunchModePartnershipButton
@onready var _launch_table_button: Button = %LaunchTableButton

@onready var _table_panel: PanelContainer = %TablePreviewPanel
@onready var _palette_heading: Label = %PaletteHeading
@onready var _palette_mode_label: Label = %PaletteModeLabel
@onready var _colorblind_hint_label: Label = %ColorblindHintLabel
@onready var _tile_swatch_row: HBoxContainer = %TileSwatchRow
@onready var _surface_swatch_row: HBoxContainer = %SurfaceSwatchRow

@onready var _core_heading: Label = %CoreHeading
@onready var _core_status_label: Label = %CoreStatusLabel
@onready var _core_meta_label: Label = %CoreMetaLabel
@onready var _variant_classic_button: Button = %VariantClassicButton
@onready var _variant_101_button: Button = %Variant101Button
@onready var _redeal_button: Button = %RedealButton
@onready var _core_deal_summary_label: Label = %CoreDealSummaryLabel
@onready var _core_hand_flow: HFlowContainer = %CoreHandFlow
@onready var _core_fallback_label: Label = %CoreFallbackLabel

var _bridge: RefCounted = null
var _selected_variant: String = "classic"
var _deal_seed: int = 2026

var _launch_variant_id: String = "classic"
var _launch_folding_mode: String = "non_folding"
var _launch_play_mode: String = "solo"


func _ready() -> void:
	_launch_variant_id = ShortcutManager.pending_variant_id
	_launch_folding_mode = ShortcutManager.pending_folding_mode
	_launch_play_mode = ShortcutManager.pending_play_mode
	_deal_seed = ShortcutManager.pending_seed

	_apply_static_styles()
	_connect_signals()
	_initialize_core_bridge()
	_sync_controls_from_managers()
	_refresh_all()


func _apply_static_styles() -> void:
	_table_panel.add_theme_stylebox_override("panel", ThemeManager.create_table_stylebox())
	_subtitle_label.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_MUTED)
	_palette_mode_label.add_theme_color_override("font_color", ThemeManager.COLOR_TILE_IVORY)
	_colorblind_hint_label.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_MUTED)
	_core_meta_label.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_MUTED)
	_core_fallback_label.add_theme_color_override("font_color", ThemeManager.COLOR_STATUS_WARN)


func _connect_signals() -> void:
	_lang_tr_button.pressed.connect(func() -> void: I18nManager.set_locale("tr"))
	_lang_en_button.pressed.connect(func() -> void: I18nManager.set_locale("en"))
	_colorblind_toggle.toggled.connect(func(enabled: bool) -> void: ThemeManager.set_colorblind_mode(enabled))

	_launch_classic_button.pressed.connect(func() -> void:
		_launch_variant_id = "classic"
		_launch_folding_mode = "non_folding"
		_refresh_launcher_section()
	)
	_launch_101_non_folding_button.pressed.connect(func() -> void:
		_launch_variant_id = "okey101"
		_launch_folding_mode = "non_folding"
		_refresh_launcher_section()
	)
	_launch_101_folding_button.pressed.connect(func() -> void:
		_launch_variant_id = "okey101"
		_launch_folding_mode = "folding"
		_refresh_launcher_section()
	)
	_launch_mode_solo_button.pressed.connect(func() -> void:
		_launch_play_mode = "solo"
		_refresh_launcher_section()
	)
	_launch_mode_partnership_button.pressed.connect(func() -> void:
		_launch_play_mode = "partnership"
		_refresh_launcher_section()
	)
	_launch_table_button.pressed.connect(_on_launch_table_pressed)

	_variant_classic_button.pressed.connect(func() -> void:
		_selected_variant = "classic"
		_refresh_core_section()
	)
	_variant_101_button.pressed.connect(func() -> void:
		_selected_variant = "okey101"
		_refresh_core_section()
	)
	_redeal_button.pressed.connect(func() -> void:
		_deal_seed += 1
		_refresh_core_section()
	)

	ThemeManager.theme_changed.connect(func(_enabled: bool) -> void:
		_sync_controls_from_managers()
		_refresh_palette_section()
		_refresh_core_section()
	)
	I18nManager.locale_changed.connect(func(_locale: String) -> void:
		_sync_controls_from_managers()
		_refresh_all()
	)


func _initialize_core_bridge() -> void:
	if ClassDB.class_exists(BRIDGE_CLASS_NAME):
		var instance: Variant = ClassDB.instantiate(BRIDGE_CLASS_NAME)
		if instance is RefCounted:
			_bridge = instance


func _sync_controls_from_managers() -> void:
	var locale := I18nManager.get_locale()
	_lang_tr_button.button_pressed = locale == "tr"
	_lang_en_button.button_pressed = locale == "en"
	_colorblind_toggle.set_pressed_no_signal(ThemeManager.is_colorblind_mode())


func _refresh_all() -> void:
	_refresh_header()
	_refresh_launcher_section()
	_refresh_palette_section()
	_refresh_core_section()


func _refresh_header() -> void:
	_title_label.text = tr("APP_NAME")
	_subtitle_label.text = tr("APP_SUBTITLE")
	_lang_tr_button.text = "TR"
	_lang_en_button.text = "EN"
	_colorblind_toggle.text = tr("SETTING_COLORBLIND")


func _refresh_launcher_section() -> void:
	_launcher_heading.text = tr("SECTION_TABLE_LAUNCHER")
	_launch_classic_button.text = tr("VARIANT_CLASSIC_NAME")
	_launch_101_non_folding_button.text = tr("VARIANT_101_NON_FOLDING")
	_launch_101_folding_button.text = tr("VARIANT_101_FOLDING")
	_launch_mode_solo_button.text = tr("PLAY_MODE_SOLO")
	_launch_mode_partnership_button.text = tr("PLAY_MODE_PARTNERSHIP")
	_launch_table_button.text = "%s →" % tr("ACTION_LAUNCH_TABLE")

	_launch_classic_button.button_pressed = _launch_variant_id == "classic"
	_launch_101_non_folding_button.button_pressed = (
		_launch_variant_id == "okey101" and _launch_folding_mode == "non_folding"
	)
	_launch_101_folding_button.button_pressed = (
		_launch_variant_id == "okey101" and _launch_folding_mode == "folding"
	)
	_launch_mode_solo_button.button_pressed = _launch_play_mode == "solo"
	_launch_mode_partnership_button.button_pressed = _launch_play_mode == "partnership"


func _on_launch_table_pressed() -> void:
	ShortcutManager.set_pending_session(
		_launch_variant_id,
		_launch_play_mode,
		_launch_folding_mode,
		_deal_seed
	)
	get_tree().change_scene_to_file(GAME_TABLE_SCENE_PATH)


func _refresh_palette_section() -> void:
	var colorblind := ThemeManager.is_colorblind_mode()
	_palette_heading.text = tr("SECTION_PALETTE")
	_palette_mode_label.text = tr("PALETTE_MODE_COLORBLIND") if colorblind else tr("PALETTE_MODE_STANDARD")
	_colorblind_hint_label.text = tr("SETTING_COLORBLIND_HINT")

	_clear_children(_tile_swatch_row)
	for color_key in ThemeManager.TILE_COLOR_ORDER:
		_tile_swatch_row.add_child(_build_tile_swatch_card(color_key, colorblind))

	_clear_children(_surface_swatch_row)
	_surface_swatch_row.add_child(_build_surface_chip(tr("SURFACE_UI_BASE"), "#1E242B", ThemeManager.COLOR_UI_BASE))
	_surface_swatch_row.add_child(_build_surface_chip(tr("SURFACE_TABLE_FELT"), "#1F4A38", ThemeManager.COLOR_TABLE_FELT))
	_surface_swatch_row.add_child(_build_surface_chip(tr("SURFACE_TILE_IVORY"), "#F4EFE6", ThemeManager.COLOR_TILE_IVORY))


func _build_tile_swatch_card(color_key: String, show_symbol: bool) -> Control:
	var wrapper := VBoxContainer.new()
	wrapper.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wrapper.alignment = BoxContainer.ALIGNMENT_CENTER
	wrapper.add_theme_constant_override("separation", 6)

	var tile_color := ThemeManager.get_tile_color(color_key)
	var symbol := ThemeManager.get_tile_symbol(color_key)
	var sample_number := int(SAMPLE_TILE_NUMBERS.get(color_key, 1))

	var tile_panel := PanelContainer.new()
	tile_panel.custom_minimum_size = Vector2(76, 108)
	tile_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	tile_panel.add_theme_stylebox_override("panel", ThemeManager.create_tile_stylebox())

	var tile_vbox := VBoxContainer.new()
	tile_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	tile_vbox.add_theme_constant_override("separation", 4)

	var number_label := Label.new()
	number_label.text = str(sample_number)
	number_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	number_label.add_theme_font_size_override("font_size", 30)
	number_label.add_theme_color_override("font_color", tile_color)
	tile_vbox.add_child(number_label)

	var pip_label := Label.new()
	pip_label.text = symbol if show_symbol else "•"
	pip_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pip_label.add_theme_font_size_override("font_size", 18 if show_symbol else 14)
	pip_label.add_theme_color_override("font_color", tile_color)
	tile_vbox.add_child(pip_label)

	tile_panel.add_child(tile_vbox)
	wrapper.add_child(tile_panel)

	var color_name_label := Label.new()
	var label_key := String(COLOR_LABEL_KEYS.get(color_key, color_key))
	color_name_label.text = "%s %s" % [tr(label_key), symbol] if show_symbol else tr(label_key)
	color_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	color_name_label.add_theme_font_size_override("font_size", 13)
	wrapper.add_child(color_name_label)

	var hex_label := Label.new()
	hex_label.text = ThemeManager.get_tile_color_hex(color_key)
	hex_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hex_label.add_theme_font_size_override("font_size", 11)
	hex_label.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_MUTED)
	wrapper.add_child(hex_label)

	return wrapper


func _build_surface_chip(label_text: String, hex_code: String, swatch_color: Color) -> Control:
	var hbox := HBoxContainer.new()
	hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hbox.add_theme_constant_override("separation", 8)

	var chip := Panel.new()
	chip.custom_minimum_size = Vector2(22, 22)
	chip.add_theme_stylebox_override("panel", ThemeManager.create_swatch_stylebox(swatch_color))
	hbox.add_child(chip)

	var info := Label.new()
	info.text = "%s (%s)" % [label_text, hex_code]
	info.add_theme_font_size_override("font_size", 12)
	info.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_PRIMARY)
	hbox.add_child(info)

	return hbox


func _refresh_core_section() -> void:
	_core_heading.text = tr("SECTION_CORE_BRIDGE")
	_variant_classic_button.text = tr("VARIANT_CLASSIC_NAME")
	_variant_101_button.text = tr("VARIANT_101_NAME")
	_redeal_button.text = tr("CORE_DEAL_PREVIEW_BTN")
	_variant_classic_button.button_pressed = _selected_variant == "classic"
	_variant_101_button.button_pressed = _selected_variant == "okey101"

	_clear_children(_core_hand_flow)

	if _bridge == null:
		_core_status_label.text = tr("CORE_STATUS_FALLBACK")
		_core_status_label.add_theme_color_override("font_color", ThemeManager.COLOR_STATUS_WARN)
		_core_meta_label.text = "%s: 106 %s" % [tr("CORE_DECK_SIZE_LABEL"), tr("CORE_TILES_UNIT")]
		_core_deal_summary_label.text = ""
		_core_fallback_label.visible = true
		_core_fallback_label.text = tr("CORE_FALLBACK_HINT")
		_variant_classic_button.disabled = true
		_variant_101_button.disabled = true
		_redeal_button.disabled = true
		return

	_core_fallback_label.visible = false
	_variant_classic_button.disabled = false
	_variant_101_button.disabled = false
	_redeal_button.disabled = false

	_core_status_label.text = tr("CORE_STATUS_CONNECTED")
	_core_status_label.add_theme_color_override("font_color", ThemeManager.COLOR_STATUS_OK)

	var version_str := String(_bridge.call("core_version"))
	var deck_size := int(_bridge.call("standard_deck_size"))
	var variants_raw := String(_bridge.call("default_variant_descriptors_json"))
	var variants_parsed: Variant = JSON.parse_string(variants_raw)
	var variant_names: PackedStringArray = []
	if variants_parsed is Array:
		for item in variants_parsed:
			if item is Dictionary and item.has("name_key"):
				variant_names.append(tr(String(item["name_key"])))

	_core_meta_label.text = "%s: v%s  •  %s: %d %s\n%s: %s" % [
		tr("CORE_VERSION_LABEL"),
		version_str,
		tr("CORE_DECK_SIZE_LABEL"),
		deck_size,
		tr("CORE_TILES_UNIT"),
		tr("CORE_VARIANTS_LABEL"),
		", ".join(variant_names),
	]

	var deal_raw := String(_bridge.call("preview_deal_json", _selected_variant, _deal_seed))
	var deal_data: Variant = JSON.parse_string(deal_raw)
	if not (deal_data is Dictionary) or not bool(deal_data.get("ok", false)):
		_core_deal_summary_label.text = String(deal_data.get("error", "Deal preview unavailable")) if deal_data is Dictionary else "Invalid JSON"
		return

	var ind: Dictionary = deal_data.get("indicator", {})
	var okey: Dictionary = deal_data.get("okey_face", {})
	var stock := int(deal_data.get("remaining_stock", 0))
	var south_hand: Array = deal_data.get("south_hand", [])

	_core_deal_summary_label.text = "%s: %s  •  %s: %s  •  %s: %d %s  •  %s: %d %s" % [
		tr("CORE_DEAL_INDICATOR_LABEL"),
		_format_face(ind),
		tr("CORE_DEAL_OKEY_LABEL"),
		_format_face(okey),
		tr("CORE_DEAL_STOCK_LABEL"),
		stock,
		tr("CORE_TILES_UNIT"),
		tr("CORE_DEAL_HAND_LABEL"),
		south_hand.size(),
		tr("CORE_TILES_UNIT"),
	]

	var colorblind := ThemeManager.is_colorblind_mode()
	for tile_entry in south_hand:
		if tile_entry is Dictionary:
			_core_hand_flow.add_child(_build_mini_tile_chip(tile_entry, colorblind))


func _format_face(face: Dictionary) -> String:
	var color_key := String(face.get("color", ""))
	var number := int(face.get("number", 0))
	var color_label := tr(String(COLOR_LABEL_KEYS.get(color_key, color_key)))
	if ThemeManager.is_colorblind_mode():
		return "%s %s %d" % [ThemeManager.get_tile_symbol(color_key), color_label, number]
	return "%s %d" % [color_label, number]


func _build_mini_tile_chip(tile_entry: Dictionary, show_symbol: bool) -> Control:
	var is_false := bool(tile_entry.get("is_false_okey", false))
	var is_real_okey := bool(tile_entry.get("is_real_okey", false))
	var border_color := ThemeManager.COLOR_STATUS_OK if is_real_okey else ThemeManager.COLOR_TILE_BORDER

	var tile_panel := PanelContainer.new()
	tile_panel.custom_minimum_size = Vector2(44, 58)
	tile_panel.add_theme_stylebox_override("panel", ThemeManager.create_tile_stylebox(border_color))

	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 14)

	if is_false:
		label.text = "★"
		label.tooltip_text = tr("TILE_FALSE_OKEY")
		label.add_theme_color_override("font_color", ThemeManager.COLOR_STATUS_WARN)
	else:
		var color_key := String(tile_entry.get("color", "black"))
		var number := int(tile_entry.get("number", 0))
		var symbol := ThemeManager.get_tile_symbol(color_key)
		label.text = "%d\n%s" % [number, symbol] if show_symbol else str(number)
		label.add_theme_color_override("font_color", ThemeManager.get_tile_color(color_key))

	tile_panel.add_child(label)
	return tile_panel


func _clear_children(container: Node) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()
