extends Control
## Offline-first Main Menu Hub for LibreOkey (zero account / login gate):
## 1) Single Player offline AI (Klasik / 101 Katlamasız / 101 Katlamalı × 4p / 2v2 × Easy/Medium/Hard)
## 2) Online Hub (Official or Self-Hosted server, OKY-XXXX friend tables, Ranked & Leaderboards)
## 3) Hotseat local pass-and-play setup (1..=4 humans + AI fill + optional PIN privacy curtain)
## 4) Interactive Spotlight Tutorials (3 Basic + 4 Advanced with local progress badges)
## Plus clean modal overlays for Settings & Accessibility (CC0 Portrait, SFX, Colorblind, Reduced Motion,
## Eye-Friendly Palette Preview) and Core Engine Diagnostics (live libreokey/core GDExtension status).

const BRIDGE_CLASS_NAME := &"LibreOkeyBridge"
const GAME_TABLE_SCENE_PATH := "res://scenes/game_table.tscn"
const HOTSEAT_SETUP_SCENE_PATH := "res://scenes/hotseat_setup.tscn"
const TUTORIAL_MENU_SCENE_PATH := "res://scenes/tutorial_menu.tscn"
const ONLINE_AUTH_SCENE_PATH := "res://scenes/online_auth.tscn"
const ONLINE_LOBBY_SCENE_PATH := "res://scenes/online_lobby.tscn"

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
@onready var _offline_badge_panel: PanelContainer = %OfflineBadgePanel
@onready var _offline_badge_label: Label = %OfflineBadgeLabel
@onready var _subtitle_label: Label = %SubtitleLabel
@onready var _lang_tr_button: Button = %LangTrButton
@onready var _lang_en_button: Button = %LangEnButton
@onready var _settings_button: Button = %SettingsButton
@onready var _diagnostics_button: Button = %DiagnosticsButton

@onready var _launcher_heading: Label = %LauncherHeading
@onready var _launch_classic_button: Button = %LaunchClassicButton
@onready var _launch_101_non_folding_button: Button = %Launch101NonFoldingButton
@onready var _launch_101_folding_button: Button = %Launch101FoldingButton
@onready var _launch_mode_solo_button: Button = %LaunchModeSoloButton
@onready var _launch_mode_partnership_button: Button = %LaunchModePartnershipButton
@onready var _ai_difficulty_label: Label = %AiDifficultyLabel
@onready var _launch_ai_easy_button: Button = %LaunchAiEasyButton
@onready var _launch_ai_medium_button: Button = %LaunchAiMediumButton
@onready var _launch_ai_hard_button: Button = %LaunchAiHardButton
@onready var _launch_table_button: Button = %LaunchTableButton

@onready var _online_hub_title: Label = %OnlineHubTitle
@onready var _online_status_badge: PanelContainer = %OnlineStatusBadge
@onready var _online_status_label: Label = %OnlineStatusLabel
@onready var _online_hub_desc: Label = %OnlineHubDesc
@onready var _open_online_button: Button = %OpenOnlineButton

@onready var _hotseat_hub_title: Label = %HotseatHubTitle
@onready var _hotseat_hub_desc: Label = %HotseatHubDesc
@onready var _open_hotseat_button: Button = %OpenHotseatButton

@onready var _tutorial_hub_title: Label = %TutorialHubTitle
@onready var _tutorial_progress_badge: PanelContainer = %TutorialProgressBadge
@onready var _tutorial_progress_label: Label = %TutorialProgressLabel
@onready var _tutorial_hub_desc: Label = %TutorialHubDesc
@onready var _open_tutorial_button: Button = %OpenTutorialButton

@onready var _settings_modal_overlay: ColorRect = %SettingsModalOverlay
@onready var _settings_modal_panel: PanelContainer = %SettingsModalPanel
@onready var _settings_modal_title: Label = %SettingsModalTitle
@onready var _settings_modal_close_button: Button = %SettingsModalCloseButton

@onready var _profile_audio_heading: Label = %ProfileAudioHeading
@onready var _portrait_label: Label = %PortraitLabel
@onready var _portrait_selector_row: HFlowContainer = %PortraitSelectorRow
@onready var _sfx_volume_label: Label = %SfxVolumeLabel
@onready var _sfx_volume_slider: HSlider = %SfxVolumeSlider
@onready var _sfx_volume_value_label: Label = %SfxVolumeValueLabel
@onready var _mute_sfx_button: Button = %MuteSfxButton
@onready var _test_sfx_button: Button = %TestSfxButton
@onready var _colorblind_toggle: CheckButton = %ColorblindToggle
@onready var _reduced_motion_toggle: CheckButton = %ReducedMotionToggle

@onready var _table_panel: PanelContainer = %TablePreviewPanel
@onready var _palette_heading: Label = %PaletteHeading
@onready var _palette_mode_label: Label = %PaletteModeLabel
@onready var _colorblind_hint_label: Label = %ColorblindHintLabel
@onready var _tile_swatch_row: HBoxContainer = %TileSwatchRow
@onready var _surface_swatch_row: HFlowContainer = %SurfaceSwatchRow

@onready var _diagnostics_modal_overlay: ColorRect = %DiagnosticsModalOverlay
@onready var _diagnostics_modal_panel: PanelContainer = %DiagnosticsModalPanel
@onready var _diagnostics_modal_title: Label = %DiagnosticsModalTitle
@onready var _diagnostics_modal_close_button: Button = %DiagnosticsModalCloseButton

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
var _launch_ai_difficulty: String = "medium"
var _selected_portrait_id: String = PortraitCatalog.DEFAULT_PORTRAIT_ID
var _known_tutorial_ids: PackedStringArray = []


func _ready() -> void:
	_launch_variant_id = ShortcutManager.pending_variant_id
	_launch_folding_mode = ShortcutManager.pending_folding_mode
	_launch_play_mode = ShortcutManager.pending_play_mode
	_launch_ai_difficulty = ShortcutManager.pending_ai_difficulty
	_deal_seed = ShortcutManager.pending_seed
	_selected_portrait_id = PortraitCatalog.get_player_portrait_id()

	_apply_static_styles()
	_connect_signals()
	_initialize_core_bridge()
	_load_known_tutorial_ids()
	_sync_controls_from_managers()
	_refresh_all()


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		if _settings_modal_overlay.visible:
			_close_settings_modal()
			get_viewport().set_input_as_handled()
		elif _diagnostics_modal_overlay.visible:
			_close_diagnostics_modal()
			get_viewport().set_input_as_handled()


func _apply_static_styles() -> void:
	_table_panel.add_theme_stylebox_override("panel", ThemeManager.create_table_stylebox())
	_settings_modal_panel.add_theme_stylebox_override("panel", ThemeManager.create_modal_panel_stylebox())
	_diagnostics_modal_panel.add_theme_stylebox_override("panel", ThemeManager.create_modal_panel_stylebox())
	_settings_modal_overlay.color = ThemeManager.COLOR_MODAL_BACKDROP
	_diagnostics_modal_overlay.color = ThemeManager.COLOR_MODAL_BACKDROP

	_offline_badge_panel.add_theme_stylebox_override(
		"panel",
		ThemeManager.create_badge_stylebox(ThemeManager.COLOR_PARTNER_BADGE, ThemeManager.COLOR_STATUS_OK)
	)
	_offline_badge_label.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_PRIMARY)
	_tutorial_progress_badge.add_theme_stylebox_override(
		"panel",
		ThemeManager.create_badge_stylebox(ThemeManager.COLOR_UI_BASE, ThemeManager.COLOR_STATUS_OK)
	)
	_tutorial_progress_label.add_theme_color_override("font_color", ThemeManager.COLOR_STATUS_OK)
	_subtitle_label.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_MUTED)
	_ai_difficulty_label.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_MUTED)
	_online_status_badge.add_theme_stylebox_override(
		"panel",
		ThemeManager.create_badge_stylebox(ThemeManager.COLOR_UI_BASE, ThemeManager.COLOR_STATUS_WARN)
	)
	_online_status_label.add_theme_color_override("font_color", ThemeManager.COLOR_TILE_IVORY)
	_online_hub_desc.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_MUTED)
	_hotseat_hub_desc.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_MUTED)
	_tutorial_hub_desc.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_MUTED)
	_portrait_label.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_MUTED)
	_sfx_volume_label.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_MUTED)
	_sfx_volume_value_label.add_theme_color_override("font_color", ThemeManager.COLOR_TILE_IVORY)
	_palette_mode_label.add_theme_color_override("font_color", ThemeManager.COLOR_TILE_IVORY)
	_colorblind_hint_label.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_MUTED)
	_core_meta_label.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_MUTED)
	_core_fallback_label.add_theme_color_override("font_color", ThemeManager.COLOR_STATUS_WARN)


func _connect_signals() -> void:
	_lang_tr_button.pressed.connect(func() -> void: I18nManager.set_locale("tr"))
	_lang_en_button.pressed.connect(func() -> void: I18nManager.set_locale("en"))
	_settings_button.pressed.connect(_open_settings_modal)
	_diagnostics_button.pressed.connect(_open_diagnostics_modal)
	_settings_modal_close_button.pressed.connect(_close_settings_modal)
	_diagnostics_modal_close_button.pressed.connect(_close_diagnostics_modal)
	_settings_modal_overlay.gui_input.connect(_on_settings_backdrop_gui_input)
	_diagnostics_modal_overlay.gui_input.connect(_on_diagnostics_backdrop_gui_input)

	_colorblind_toggle.toggled.connect(func(enabled: bool) -> void: ThemeManager.set_colorblind_mode(enabled))
	_reduced_motion_toggle.toggled.connect(func(enabled: bool) -> void: ThemeManager.set_reduced_motion(enabled))

	_sfx_volume_slider.value_changed.connect(func(val: float) -> void:
		AudioManager.set_volume(val / 100.0)
	)
	_mute_sfx_button.toggled.connect(func(muted: bool) -> void:
		AudioManager.set_muted(muted)
	)
	_test_sfx_button.pressed.connect(func() -> void:
		AudioManager.play_meld_open()
	)

	_launch_classic_button.pressed.connect(func() -> void:
		AudioManager.play_tile_select()
		_launch_variant_id = "classic"
		_launch_folding_mode = "non_folding"
		_refresh_launcher_section()
	)
	_launch_101_non_folding_button.pressed.connect(func() -> void:
		AudioManager.play_tile_select()
		_launch_variant_id = "okey101"
		_launch_folding_mode = "non_folding"
		_refresh_launcher_section()
	)
	_launch_101_folding_button.pressed.connect(func() -> void:
		AudioManager.play_tile_select()
		_launch_variant_id = "okey101"
		_launch_folding_mode = "folding"
		_refresh_launcher_section()
	)
	_launch_mode_solo_button.pressed.connect(func() -> void:
		AudioManager.play_tile_select()
		_launch_play_mode = "solo"
		_refresh_launcher_section()
	)
	_launch_mode_partnership_button.pressed.connect(func() -> void:
		AudioManager.play_tile_select()
		_launch_play_mode = "partnership"
		_refresh_launcher_section()
	)
	_launch_ai_easy_button.pressed.connect(func() -> void:
		AudioManager.play_tile_select()
		_launch_ai_difficulty = ShortcutManager.AI_DIFFICULTY_EASY
		_refresh_launcher_section()
	)
	_launch_ai_medium_button.pressed.connect(func() -> void:
		AudioManager.play_tile_select()
		_launch_ai_difficulty = ShortcutManager.AI_DIFFICULTY_MEDIUM
		_refresh_launcher_section()
	)
	_launch_ai_hard_button.pressed.connect(func() -> void:
		AudioManager.play_tile_select()
		_launch_ai_difficulty = ShortcutManager.AI_DIFFICULTY_HARD
		_refresh_launcher_section()
	)
	_launch_table_button.pressed.connect(_on_launch_table_pressed)

	_open_online_button.pressed.connect(_on_open_online_pressed)
	_open_hotseat_button.pressed.connect(_on_open_hotseat_pressed)
	_open_tutorial_button.pressed.connect(_on_open_tutorial_pressed)

	_variant_classic_button.pressed.connect(func() -> void:
		AudioManager.play_tile_select()
		_selected_variant = "classic"
		_refresh_core_section()
	)
	_variant_101_button.pressed.connect(func() -> void:
		AudioManager.play_tile_select()
		_selected_variant = "okey101"
		_refresh_core_section()
	)
	_redeal_button.pressed.connect(func() -> void:
		AudioManager.play_tile_sort()
		_deal_seed += 1
		_refresh_core_section()
	)

	ThemeManager.theme_changed.connect(func(_enabled: bool) -> void:
		_sync_controls_from_managers()
		_refresh_palette_section()
		_refresh_core_section()
	)
	ThemeManager.reduced_motion_changed.connect(func(_enabled: bool) -> void:
		_sync_controls_from_managers()
	)
	AudioManager.audio_settings_changed.connect(func(_vol: float, _muted: bool) -> void:
		_sync_controls_from_managers()
		_refresh_audio_labels()
	)
	I18nManager.locale_changed.connect(func(_locale: String) -> void:
		_sync_controls_from_managers()
		_refresh_all()
	)


func _open_settings_modal() -> void:
	AudioManager.play_tile_select()
	_diagnostics_modal_overlay.visible = false
	_settings_modal_overlay.visible = true
	_sync_controls_from_managers()
	_refresh_profile_audio_section()
	_refresh_palette_section()
	_settings_modal_close_button.grab_focus()


func _close_settings_modal() -> void:
	if not _settings_modal_overlay.visible:
		return
	AudioManager.play_tile_select()
	_settings_modal_overlay.visible = false
	_settings_button.grab_focus()


func _open_diagnostics_modal() -> void:
	AudioManager.play_tile_select()
	_settings_modal_overlay.visible = false
	_diagnostics_modal_overlay.visible = true
	_refresh_core_section()
	_diagnostics_modal_close_button.grab_focus()


func _close_diagnostics_modal() -> void:
	if not _diagnostics_modal_overlay.visible:
		return
	AudioManager.play_tile_select()
	_diagnostics_modal_overlay.visible = false
	_diagnostics_button.grab_focus()


func _on_settings_backdrop_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_close_settings_modal()


func _on_diagnostics_backdrop_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_close_diagnostics_modal()


func _initialize_core_bridge() -> void:
	if ClassDB.class_exists(BRIDGE_CLASS_NAME):
		var instance: Variant = ClassDB.instantiate(BRIDGE_CLASS_NAME)
		if instance is RefCounted:
			_bridge = instance


func _load_known_tutorial_ids() -> void:
	_known_tutorial_ids = []
	if _bridge == null:
		return
	var raw := String(_bridge.call("list_tutorials_json"))
	var parsed: Variant = JSON.parse_string(raw)
	if parsed is Dictionary and bool(parsed.get("ok", false)):
		var all_items: Array = parsed.get("all", [])
		for entry in all_items:
			if entry is Dictionary and entry.has("id"):
				_known_tutorial_ids.append(String(entry["id"]))


func _sync_controls_from_managers() -> void:
	var locale := I18nManager.get_locale()
	_lang_tr_button.button_pressed = locale == "tr"
	_lang_en_button.button_pressed = locale == "en"
	_colorblind_toggle.set_pressed_no_signal(ThemeManager.is_colorblind_mode())
	_reduced_motion_toggle.set_pressed_no_signal(ThemeManager.is_reduced_motion())
	_sfx_volume_slider.set_value_no_signal(round(AudioManager.get_volume() * 100.0))
	_mute_sfx_button.set_pressed_no_signal(AudioManager.is_muted())


func _refresh_all() -> void:
	_refresh_header()
	_refresh_launcher_section()
	_refresh_mode_hub_cards()
	_refresh_modal_headers()
	_refresh_profile_audio_section()
	_refresh_palette_section()
	_refresh_core_section()


func _refresh_header() -> void:
	_title_label.text = tr("APP_NAME")
	_offline_badge_label.text = tr("SECTION_OFFLINE_BADGE")
	_subtitle_label.text = tr("APP_SUBTITLE")
	_lang_tr_button.text = "TR"
	_lang_en_button.text = "EN"
	_settings_button.text = tr("ACTION_SETTINGS")
	_diagnostics_button.text = tr("ACTION_DIAGNOSTICS")


func _refresh_modal_headers() -> void:
	_settings_modal_title.text = tr("SETTINGS_MODAL_TITLE")
	_settings_modal_close_button.text = tr("ACTION_CLOSE")
	_diagnostics_modal_title.text = tr("DIAGNOSTICS_MODAL_TITLE")
	_diagnostics_modal_close_button.text = tr("ACTION_CLOSE")


func _refresh_launcher_section() -> void:
	_launcher_heading.text = tr("SECTION_TABLE_LAUNCHER")
	_launch_classic_button.text = tr("VARIANT_CLASSIC_NAME")
	_launch_101_non_folding_button.text = tr("VARIANT_101_NON_FOLDING")
	_launch_101_folding_button.text = tr("VARIANT_101_FOLDING")
	_launch_mode_solo_button.text = tr("PLAY_MODE_SOLO")
	_launch_mode_partnership_button.text = tr("PLAY_MODE_PARTNERSHIP")
	_ai_difficulty_label.text = tr("AI_DIFFICULTY_LABEL")
	_launch_ai_easy_button.text = tr("AI_DIFFICULTY_EASY")
	_launch_ai_medium_button.text = tr("AI_DIFFICULTY_MEDIUM")
	_launch_ai_hard_button.text = tr("AI_DIFFICULTY_HARD")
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
	_launch_ai_easy_button.button_pressed = _launch_ai_difficulty == ShortcutManager.AI_DIFFICULTY_EASY
	_launch_ai_medium_button.button_pressed = _launch_ai_difficulty == ShortcutManager.AI_DIFFICULTY_MEDIUM
	_launch_ai_hard_button.button_pressed = _launch_ai_difficulty == ShortcutManager.AI_DIFFICULTY_HARD


func _refresh_mode_hub_cards() -> void:
	_online_hub_title.text = tr("SECTION_ONLINE_TITLE")
	_online_hub_desc.text = tr("SECTION_ONLINE_DESC")
	_open_online_button.text = "%s →" % tr("ACTION_PLAY_ONLINE")
	if OnlineClient.is_authenticated():
		_online_status_label.text = tr("ONLINE_SIGNED_IN_AS") % OnlineClient.get_username()
	else:
		_online_status_label.text = tr("ONLINE_HUB_BADGE")

	_hotseat_hub_title.text = tr("SECTION_HOTSEAT_TITLE")
	_hotseat_hub_desc.text = tr("SECTION_HOTSEAT_DESC")
	_open_hotseat_button.text = "%s →" % tr("ACTION_OPEN_HOTSEAT")

	_tutorial_hub_title.text = tr("SECTION_TUTORIAL_TITLE")
	_tutorial_hub_desc.text = tr("SECTION_TUTORIAL_DESC")
	_open_tutorial_button.text = "%s →" % tr("ACTION_OPEN_TUTORIAL")

	var total_tutorials := _known_tutorial_ids.size() if not _known_tutorial_ids.is_empty() else 7
	var completed_count := TutorialProgressStore.get_completed_count(_known_tutorial_ids)
	_tutorial_progress_label.text = tr("TUTORIAL_PROGRESS_BADGE") % [completed_count, total_tutorials]


func _refresh_profile_audio_section() -> void:
	_profile_audio_heading.text = tr("SECTION_PROFILE_AUDIO")
	_portrait_label.text = tr("PROFILE_PORTRAIT_LABEL")
	_sfx_volume_label.text = tr("AUDIO_SFX_LABEL")
	_test_sfx_button.text = tr("AUDIO_TEST_BTN")
	_colorblind_toggle.text = tr("SETTING_COLORBLIND")
	_reduced_motion_toggle.text = tr("SETTING_REDUCED_MOTION")
	_refresh_audio_labels()
	_rebuild_portrait_selector()


func _refresh_audio_labels() -> void:
	var pct := int(round(AudioManager.get_volume() * 100.0))
	var muted := AudioManager.is_muted()
	_sfx_volume_value_label.text = "0%" if muted else ("%d%%" % pct)
	_mute_sfx_button.text = tr("AUDIO_MUTE_ON") if muted else tr("AUDIO_MUTE_OFF")


func _rebuild_portrait_selector(refocus_selected: bool = false) -> void:
	_clear_children(_portrait_selector_row)
	var selected_button: Button = null
	var focus_style := ThemeManager.create_focus_ring_stylebox(8)

	for entry in PortraitCatalog.get_all_portraits():
		var pid := String(entry["id"])
		var is_selected := (pid == _selected_portrait_id)
		var portrait_name := PortraitCatalog.get_portrait_name(pid)

		var chip := Button.new()
		chip.toggle_mode = true
		chip.button_pressed = is_selected
		chip.focus_mode = Control.FOCUS_ALL
		chip.custom_minimum_size = Vector2(114, 44)
		chip.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		chip.tooltip_text = portrait_name
		chip.add_theme_stylebox_override("normal", ThemeManager.create_portrait_button_stylebox(false, false))
		chip.add_theme_stylebox_override("hover", ThemeManager.create_portrait_button_stylebox(false, true))
		chip.add_theme_stylebox_override("pressed", ThemeManager.create_portrait_button_stylebox(true, false))
		chip.add_theme_stylebox_override("hover_pressed", ThemeManager.create_portrait_button_stylebox(true, true))
		chip.add_theme_stylebox_override("focus", focus_style)

		var content_margin := MarginContainer.new()
		content_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		content_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		content_margin.add_theme_constant_override("margin_left", 6)
		content_margin.add_theme_constant_override("margin_top", 4)
		content_margin.add_theme_constant_override("margin_right", 8)
		content_margin.add_theme_constant_override("margin_bottom", 4)
		chip.add_child(content_margin)

		var hbox := HBoxContainer.new()
		hbox.add_theme_constant_override("separation", 6)
		hbox.alignment = BoxContainer.ALIGNMENT_BEGIN
		hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		content_margin.add_child(hbox)

		var frame := PanelContainer.new()
		frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var tex := TextureRect.new()
		tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.add_child(tex)
		PortraitCatalog.style_portrait_frame(frame, tex, pid, 30, is_selected)
		hbox.add_child(frame)

		var name_lbl := Label.new()
		name_lbl.text = portrait_name
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		name_lbl.add_theme_font_size_override("font_size", 12)
		name_lbl.add_theme_color_override(
			"font_color",
			ThemeManager.COLOR_TILE_IVORY if is_selected else ThemeManager.COLOR_TEXT_MUTED
		)
		hbox.add_child(name_lbl)

		chip.pressed.connect(func() -> void:
			_on_portrait_selected(pid)
		)
		_portrait_selector_row.add_child(chip)
		if is_selected:
			selected_button = chip

	if refocus_selected and selected_button != null and _settings_modal_overlay.visible:
		selected_button.grab_focus()


func _on_portrait_selected(portrait_id: String) -> void:
	_selected_portrait_id = PortraitCatalog.set_player_portrait_id(portrait_id)
	AudioManager.play_tile_select()
	_rebuild_portrait_selector(true)


func _on_launch_table_pressed() -> void:
	AudioManager.play_tile_select()
	ShortcutManager.set_pending_single_player(
		_launch_variant_id,
		_launch_play_mode,
		_launch_folding_mode,
		_launch_ai_difficulty,
		_deal_seed
	)
	get_tree().change_scene_to_file(GAME_TABLE_SCENE_PATH)


func _on_open_online_pressed() -> void:
	AudioManager.play_tile_select()
	if OnlineClient.is_authenticated():
		get_tree().change_scene_to_file(ONLINE_LOBBY_SCENE_PATH)
	else:
		get_tree().change_scene_to_file(ONLINE_AUTH_SCENE_PATH)


func _on_open_hotseat_pressed() -> void:
	AudioManager.play_tile_select()
	get_tree().change_scene_to_file(HOTSEAT_SETUP_SCENE_PATH)


func _on_open_tutorial_pressed() -> void:
	AudioManager.play_tile_select()
	get_tree().change_scene_to_file(TUTORIAL_MENU_SCENE_PATH)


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
	tile_panel.custom_minimum_size = Vector2(68, 86)
	tile_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	tile_panel.add_theme_stylebox_override("panel", ThemeManager.create_tile_stylebox())

	var tile_vbox := VBoxContainer.new()
	tile_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	tile_vbox.add_theme_constant_override("separation", 4)

	var number_label := Label.new()
	number_label.text = str(sample_number)
	number_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	number_label.add_theme_font_size_override("font_size", 28)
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
	hbox.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	hbox.add_theme_constant_override("separation", 8)

	var chip := Panel.new()
	chip.custom_minimum_size = Vector2(20, 20)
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
	tile_panel.custom_minimum_size = Vector2(38, 48)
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
