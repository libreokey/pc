extends Control
## Interactive Tutorial selection menu grouping all 7 built-in scenarios into
## Basic (3) and Advanced (4) tiers with locally persisted completion badges.

const BRIDGE_CLASS_NAME := &"LibreOkeyBridge"
const MAIN_SCENE_PATH := "res://scenes/main.tscn"
const TUTORIAL_PLAYER_SCENE_PATH := "res://scenes/tutorial_player.tscn"

@onready var _back_button: Button = %BackButton
@onready var _title_label: Label = %TitleLabel
@onready var _subtitle_label: Label = %SubtitleLabel
@onready var _overall_progress_label: Label = %OverallProgressLabel
@onready var _overall_progress_bar: ProgressBar = %OverallProgressBar
@onready var _lang_toggle_button: Button = %LangToggleButton
@onready var _colorblind_toggle: CheckButton = %ColorblindToggle
@onready var _reset_progress_button: Button = %ResetProgressButton
@onready var _fallback_banner_panel: PanelContainer = %FallbackBannerPanel
@onready var _fallback_banner_label: Label = %FallbackBannerLabel

@onready var _basic_tier_heading: Label = %BasicTierHeading
@onready var _basic_grid: GridContainer = %BasicGrid
@onready var _advanced_tier_heading: Label = %AdvancedTierHeading
@onready var _advanced_grid: GridContainer = %AdvancedGrid

@onready var _reset_confirm_overlay: Control = %ResetConfirmOverlay
@onready var _reset_confirm_backdrop: ColorRect = %ResetConfirmBackdrop
@onready var _reset_confirm_title_label: Label = %ResetConfirmTitleLabel
@onready var _reset_confirm_body_label: Label = %ResetConfirmBodyLabel
@onready var _reset_cancel_button: Button = %ResetCancelButton
@onready var _reset_confirm_button: Button = %ResetConfirmButton

var _bridge: RefCounted = null
var _basic_tutorials: Array = []
var _advanced_tutorials: Array = []
var _all_tutorial_ids: PackedStringArray = []


func _ready() -> void:
	_apply_static_styles()
	_connect_signals()
	_initialize_bridge()
	_load_catalog()
	_sync_controls()
	_refresh_all()


func _apply_static_styles() -> void:
	_subtitle_label.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_MUTED)
	_overall_progress_label.add_theme_color_override("font_color", ThemeManager.COLOR_STATUS_OK)
	_basic_tier_heading.add_theme_color_override("font_color", ThemeManager.COLOR_TILE_IVORY)
	_advanced_tier_heading.add_theme_color_override("font_color", ThemeManager.COLOR_STATUS_WARN)
	_fallback_banner_panel.add_theme_stylebox_override(
		"panel",
		ThemeManager.create_badge_stylebox(ThemeManager.COLOR_UI_PANEL, ThemeManager.COLOR_STATUS_WARN)
	)
	_fallback_banner_label.add_theme_color_override("font_color", ThemeManager.COLOR_STATUS_WARN)
	_reset_confirm_title_label.add_theme_color_override("font_color", ThemeManager.COLOR_STATUS_WARN)
	_reset_confirm_body_label.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_PRIMARY)


func _connect_signals() -> void:
	_back_button.pressed.connect(func() -> void:
		AudioManager.play_tile_select()
		get_tree().change_scene_to_file(MAIN_SCENE_PATH)
	)
	_lang_toggle_button.pressed.connect(func() -> void:
		AudioManager.play_tile_select()
		I18nManager.toggle_locale()
	)
	_colorblind_toggle.toggled.connect(func(enabled: bool) -> void: ThemeManager.set_colorblind_mode(enabled))
	_reset_progress_button.pressed.connect(_on_reset_progress_pressed)
	_reset_confirm_backdrop.gui_input.connect(_on_reset_backdrop_gui_input)
	_reset_cancel_button.pressed.connect(_on_reset_cancel_pressed)
	_reset_confirm_button.pressed.connect(_on_reset_confirm_pressed)

	ThemeManager.theme_changed.connect(func(_enabled: bool) -> void:
		_sync_controls()
	)
	I18nManager.locale_changed.connect(func(_locale: String) -> void:
		_sync_controls()
		_refresh_all()
	)


func _initialize_bridge() -> void:
	if ClassDB.class_exists(BRIDGE_CLASS_NAME):
		var instance: Variant = ClassDB.instantiate(BRIDGE_CLASS_NAME)
		if instance is RefCounted:
			_bridge = instance


func _load_catalog() -> void:
	_basic_tutorials.clear()
	_advanced_tutorials.clear()
	_all_tutorial_ids = []

	if _bridge == null:
		_fallback_banner_panel.visible = true
		_fallback_banner_label.text = tr("CORE_FALLBACK_HINT")
		return

	var raw := String(_bridge.call("list_tutorials_json"))
	var parsed: Variant = JSON.parse_string(raw)
	if not (parsed is Dictionary) or not bool(parsed.get("ok", false)):
		_fallback_banner_panel.visible = true
		_fallback_banner_label.text = tr("CORE_FALLBACK_HINT")
		return

	_fallback_banner_panel.visible = false
	_basic_tutorials = parsed.get("basic", [])
	_advanced_tutorials = parsed.get("advanced", [])
	for item in parsed.get("all", []):
		if item is Dictionary and item.has("id"):
			_all_tutorial_ids.append(String(item["id"]))


func _sync_controls() -> void:
	_lang_toggle_button.text = I18nManager.get_locale().to_upper()
	_colorblind_toggle.set_pressed_no_signal(ThemeManager.is_colorblind_mode())


func _refresh_all() -> void:
	_back_button.text = "← %s" % tr("ACTION_BACK_TO_MENU")
	_title_label.text = tr("TUTORIAL_MENU_TITLE")
	_subtitle_label.text = tr("TUTORIAL_MENU_SUBTITLE")
	_lang_toggle_button.text = I18nManager.get_locale().to_upper()
	_colorblind_toggle.text = tr("SETTING_COLORBLIND_SHORT")
	_reset_progress_button.text = tr("TUTORIAL_RESET_PROGRESS")
	_basic_tier_heading.text = tr("TUTORIAL_TIER_BASIC")
	_advanced_tier_heading.text = tr("TUTORIAL_TIER_ADVANCED")

	var total := _all_tutorial_ids.size() if not _all_tutorial_ids.is_empty() else 7
	var completed := TutorialProgressStore.get_completed_count(_all_tutorial_ids)
	_overall_progress_label.text = tr("TUTORIAL_PROGRESS_BADGE") % [completed, total]
	_overall_progress_bar.max_value = float(maxi(total, 1))
	_overall_progress_bar.value = float(completed)
	_reset_progress_button.disabled = completed == 0

	_reset_confirm_title_label.text = tr("TUTORIAL_RESET_CONFIRM_TITLE")
	_reset_confirm_body_label.text = tr("TUTORIAL_RESET_CONFIRM_BODY")
	_reset_cancel_button.text = tr("ACTION_CANCEL")
	_reset_confirm_button.text = tr("TUTORIAL_RESET_CONFIRM_ACTION")

	if _fallback_banner_panel.visible:
		_fallback_banner_label.text = tr("CORE_FALLBACK_HINT")

	_populate_grid(_basic_grid, _basic_tutorials, false)
	_populate_grid(_advanced_grid, _advanced_tutorials, true)


func _populate_grid(grid: GridContainer, items: Array, is_advanced: bool) -> void:
	for child in grid.get_children():
		grid.remove_child(child)
		child.queue_free()

	for entry in items:
		if entry is Dictionary:
			grid.add_child(_build_tutorial_card(entry, is_advanced))


func _build_tutorial_card(desc: Dictionary, is_advanced: bool) -> Control:
	var tutorial_id := String(desc.get("id", ""))
	var is_tr := I18nManager.get_locale() == "tr"
	var title_text := String(desc.get("title_tr", tutorial_id)) if is_tr else String(desc.get("title_en", tutorial_id))
	var summary_text := String(desc.get("summary_tr", "")) if is_tr else String(desc.get("summary_en", ""))
	var variant_id := String(desc.get("variant_id", "classic"))
	var play_mode := String(desc.get("play_mode", "solo"))
	var step_count := int(desc.get("step_count", 1))
	var completed := TutorialProgressStore.is_completed(tutorial_id)

	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var border_color := ThemeManager.COLOR_STATUS_OK if completed else (ThemeManager.COLOR_STATUS_WARN if is_advanced else ThemeManager.COLOR_UI_BORDER)
	card.add_theme_stylebox_override("panel", ThemeManager.create_badge_stylebox(ThemeManager.COLOR_UI_PANEL, border_color))

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	card.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	margin.add_child(vbox)

	# Top badges row: variant/steps meta + completed badge
	var meta_row := HBoxContainer.new()
	meta_row.add_theme_constant_override("separation", 8)
	vbox.add_child(meta_row)

	var variant_name := tr("VARIANT_101_NAME") if variant_id == "okey101" else tr("VARIANT_CLASSIC_NAME")
	var meta_parts: PackedStringArray = [variant_name]
	if play_mode == "partnership":
		meta_parts.append(tr("PLAY_MODE_PARTNERSHIP"))
	meta_parts.append(tr("TUTORIAL_STEPS_UNIT") % step_count)

	var meta_label := Label.new()
	meta_label.text = " • ".join(meta_parts)
	meta_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	meta_label.add_theme_font_size_override("font_size", 11)
	meta_label.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_MUTED)
	meta_row.add_child(meta_label)

	var status_badge := PanelContainer.new()
	status_badge.add_theme_stylebox_override(
		"panel",
		ThemeManager.create_badge_stylebox(
			ThemeManager.COLOR_PARTNER_BADGE if completed else ThemeManager.COLOR_UI_BASE,
			ThemeManager.COLOR_STATUS_OK if completed else ThemeManager.COLOR_UI_BORDER
		)
	)
	var status_label := Label.new()
	status_label.text = tr("TUTORIAL_STATUS_COMPLETED") if completed else tr("TUTORIAL_STATUS_NEW")
	status_label.add_theme_font_size_override("font_size", 11)
	status_label.add_theme_color_override(
		"font_color",
		ThemeManager.COLOR_TEXT_PRIMARY if completed else ThemeManager.COLOR_TEXT_MUTED
	)
	status_badge.add_child(status_label)
	meta_row.add_child(status_badge)

	# Title
	var title_label := Label.new()
	title_label.text = title_text
	title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_label.add_theme_font_size_override("font_size", 16)
	vbox.add_child(title_label)

	# Summary
	var summary_label := Label.new()
	summary_label.text = summary_text
	summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	summary_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	summary_label.add_theme_font_size_override("font_size", 12)
	summary_label.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_MUTED)
	vbox.add_child(summary_label)

	# Action button
	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_END
	vbox.add_child(btn_row)

	var start_btn := Button.new()
	start_btn.text = "%s →" % (tr("ACTION_REPLAY") if completed else tr("ACTION_START"))
	start_btn.custom_minimum_size = Vector2(130, 36)
	start_btn.pressed.connect(func() -> void:
		AudioManager.play_tile_select()
		ShortcutManager.set_pending_tutorial(tutorial_id)
		get_tree().change_scene_to_file(TUTORIAL_PLAYER_SCENE_PATH)
	)
	btn_row.add_child(start_btn)

	return card


func _input(event: InputEvent) -> void:
	if not _reset_confirm_overlay.visible:
		return
	if event is InputEventKey:
		var key_event := event as InputEventKey
		if key_event.pressed and not key_event.echo and key_event.keycode == KEY_ESCAPE:
			_on_reset_cancel_pressed()
			get_viewport().set_input_as_handled()


func _on_reset_progress_pressed() -> void:
	if _reset_progress_button.disabled:
		return
	AudioManager.play_tile_select()
	_reset_confirm_overlay.visible = true
	_reset_cancel_button.grab_focus()


func _on_reset_backdrop_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_on_reset_cancel_pressed()


func _on_reset_cancel_pressed() -> void:
	AudioManager.play_tile_select()
	_reset_confirm_overlay.visible = false


func _on_reset_confirm_pressed() -> void:
	AudioManager.play_tile_select()
	_reset_confirm_overlay.visible = false
	TutorialProgressStore.reset_all()
	_refresh_all()
