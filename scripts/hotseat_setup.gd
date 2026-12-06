extends Control
## Hotseat Pass-and-Play configuration screen:
## Configure 1..=4 seats as Human (custom display name + optional 4–6 digit PIN)
## or AI Bot (Easy / Medium / Hard), pick per-seat CC0 portraits, variant & Solo/2v2 mode,
## and launch the table.

const MAIN_SCENE_PATH := "res://scenes/main.tscn"
const GAME_TABLE_SCENE_PATH := "res://scenes/game_table.tscn"

const SEATS_ORDER: PackedStringArray = ["south", "east", "north", "west"]
const SEAT_LABEL_KEYS: Dictionary = {
	"south": "SEAT_SOUTH",
	"east": "SEAT_EAST",
	"north": "SEAT_NORTH",
	"west": "SEAT_WEST",
}

@onready var _back_button: Button = %BackButton
@onready var _title_label: Label = %TitleLabel
@onready var _subtitle_label: Label = %SubtitleLabel
@onready var _lang_toggle_button: Button = %LangToggleButton
@onready var _colorblind_toggle: CheckButton = %ColorblindToggle

@onready var _variant_classic_button: Button = %VariantClassicButton
@onready var _variant_101_non_folding_button: Button = %Variant101NonFoldingButton
@onready var _variant_101_folding_button: Button = %Variant101FoldingButton
@onready var _mode_solo_button: Button = %ModeSoloButton
@onready var _mode_partnership_button: Button = %ModePartnershipButton

@onready var _preset_2h_2ai_button: Button = %Preset2H2AiButton
@onready var _preset_3h_1ai_button: Button = %Preset3H1AiButton
@onready var _preset_4h_button: Button = %Preset4HButton

@onready var _seats_grid: GridContainer = %SeatsGrid
@onready var _error_banner_panel: PanelContainer = %ErrorBannerPanel
@onready var _error_banner_label: Label = %ErrorBannerLabel
@onready var _start_hotseat_button: Button = %StartHotseatButton

var _variant_id: String = "classic"
var _folding_mode: String = "non_folding"
var _play_mode: String = "solo"
var _seed: int = 2026

## Per-seat editable config state keyed by seat string ("south", "east", "north", "west").
var _seat_configs: Dictionary = {}
## Per-seat UI widget references for syncing without losing focus while typing.
var _seat_widgets: Dictionary = {}


func _ready() -> void:
	_variant_id = ShortcutManager.pending_variant_id
	_folding_mode = ShortcutManager.pending_folding_mode
	_play_mode = ShortcutManager.pending_play_mode
	_seed = ShortcutManager.pending_seed

	_init_default_seat_configs()
	_apply_static_styles()
	_connect_signals()
	_build_seat_cards()
	_sync_controls()
	_refresh_all()


func _init_default_seat_configs() -> void:
	var default_portraits := PortraitCatalog.assign_seat_portraits(
		PortraitCatalog.get_player_portrait_id(),
		{},
		_seed
	)
	# If returning from a previous hotseat setup, restore it cleanly (without retaining PINs).
	var prev: Dictionary = ShortcutManager.pending_hotseat_config
	var prev_portraits: Dictionary = prev.get("seat_portraits", {}) if prev.get("seat_portraits", null) is Dictionary else {}
	if not prev.is_empty() and prev.has("seats") and prev["seats"] is Array:
		for entry in prev["seats"]:
			if entry is Dictionary and entry.has("seat"):
				var seat_key := String(entry["seat"])
				if SEATS_ORDER.has(seat_key):
					var raw_pid := String(entry.get("portrait_id", prev_portraits.get(seat_key, default_portraits.get(seat_key, PortraitCatalog.DEFAULT_PORTRAIT_ID))))
					_seat_configs[seat_key] = {
						"seat": seat_key,
						"kind": String(entry.get("kind", "human")),
						"name": String(entry.get("name", "")),
						"pin": "",
						"pin_visible": false,
						"difficulty": ShortcutManager.normalize_ai_difficulty(String(entry.get("difficulty", "medium"))),
						"portrait_id": PortraitCatalog.normalize_portrait_id(raw_pid),
					}
	if _seat_configs.size() == 4:
		return

	# Default preset: 2 Humans (South & North) + 2 AI Bots (East & West)
	_apply_preset_data(2)


func _apply_preset_data(human_count: int) -> void:
	var human_seats: PackedStringArray
	if human_count == 2:
		human_seats = ["south", "north"]
	elif human_count == 3:
		human_seats = ["south", "east", "north"]
	else:
		human_seats = ["south", "east", "north", "west"]

	var default_portraits := PortraitCatalog.assign_seat_portraits(
		PortraitCatalog.get_player_portrait_id(),
		{},
		_seed
	)
	var player_num := 1
	for seat_key in SEATS_ORDER:
		var is_human := human_seats.has(seat_key)
		var existing: Dictionary = _seat_configs.get(seat_key, {})
		var prev_pin := String(existing.get("pin", ""))
		var prev_diff := String(existing.get("difficulty", ShortcutManager.pending_ai_difficulty))
		var prev_portrait := String(existing.get("portrait_id", default_portraits.get(seat_key, PortraitCatalog.DEFAULT_PORTRAIT_ID)))
		var default_name := ""
		if is_human:
			default_name = "%s %d" % [tr("SEAT_KIND_HUMAN"), player_num]
			player_num += 1
		else:
			default_name = "AI %s" % tr(String(SEAT_LABEL_KEYS[seat_key]))

		_seat_configs[seat_key] = {
			"seat": seat_key,
			"kind": "human" if is_human else "ai",
			"name": default_name,
			"pin": prev_pin if is_human else "",
			"pin_visible": false,
			"difficulty": ShortcutManager.normalize_ai_difficulty(prev_diff),
			"portrait_id": PortraitCatalog.normalize_portrait_id(prev_portrait),
		}


func _apply_static_styles() -> void:
	_subtitle_label.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_MUTED)
	_error_banner_panel.add_theme_stylebox_override(
		"panel",
		ThemeManager.create_badge_stylebox(ThemeManager.COLOR_UI_PANEL, ThemeManager.COLOR_STATUS_DANGER)
	)
	_error_banner_label.add_theme_color_override("font_color", ThemeManager.COLOR_STATUS_DANGER)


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

	_variant_classic_button.pressed.connect(func() -> void:
		AudioManager.play_tile_select()
		_variant_id = "classic"
		_folding_mode = "non_folding"
		_refresh_options()
	)
	_variant_101_non_folding_button.pressed.connect(func() -> void:
		AudioManager.play_tile_select()
		_variant_id = "okey101"
		_folding_mode = "non_folding"
		_refresh_options()
	)
	_variant_101_folding_button.pressed.connect(func() -> void:
		AudioManager.play_tile_select()
		_variant_id = "okey101"
		_folding_mode = "folding"
		_refresh_options()
	)
	_mode_solo_button.pressed.connect(func() -> void:
		AudioManager.play_tile_select()
		_play_mode = "solo"
		_refresh_options()
		_refresh_seat_cards()
	)
	_mode_partnership_button.pressed.connect(func() -> void:
		AudioManager.play_tile_select()
		_play_mode = "partnership"
		_refresh_options()
		_refresh_seat_cards()
	)

	_preset_2h_2ai_button.pressed.connect(func() -> void:
		AudioManager.play_tile_select()
		_apply_preset_data(2)
		_refresh_seat_cards()
		_hide_error()
	)
	_preset_3h_1ai_button.pressed.connect(func() -> void:
		AudioManager.play_tile_select()
		_apply_preset_data(3)
		_refresh_seat_cards()
		_hide_error()
	)
	_preset_4h_button.pressed.connect(func() -> void:
		AudioManager.play_tile_select()
		_apply_preset_data(4)
		_refresh_seat_cards()
		_hide_error()
	)

	_start_hotseat_button.pressed.connect(_on_start_hotseat_pressed)

	ThemeManager.theme_changed.connect(func(_enabled: bool) -> void:
		_sync_controls()
	)
	I18nManager.locale_changed.connect(func(_locale: String) -> void:
		_sync_controls()
		_refresh_all()
	)


func _build_seat_cards() -> void:
	for child in _seats_grid.get_children():
		_seats_grid.remove_child(child)
		child.queue_free()
	_seat_widgets.clear()

	for seat_key in SEATS_ORDER:
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_seats_grid.add_child(card)

		var vbox := VBoxContainer.new()
		vbox.add_theme_constant_override("separation", 10)
		card.add_child(vbox)

		# Header row: portrait frame + seat title + team badge + Human / AI buttons
		var header_hbox := HBoxContainer.new()
		header_hbox.add_theme_constant_override("separation", 8)
		vbox.add_child(header_hbox)

		var portrait_frame := PanelContainer.new()
		portrait_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		portrait_frame.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var portrait_texture := TextureRect.new()
		portrait_texture.mouse_filter = Control.MOUSE_FILTER_IGNORE
		portrait_frame.add_child(portrait_texture)
		header_hbox.add_child(portrait_frame)

		var seat_title := Label.new()
		seat_title.add_theme_font_size_override("font_size", 17)
		seat_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		header_hbox.add_child(seat_title)

		var team_badge := PanelContainer.new()
		var is_team_a := (seat_key == "south" or seat_key == "north")
		team_badge.add_theme_stylebox_override(
			"panel",
			ThemeManager.create_badge_stylebox(
				ThemeManager.COLOR_PARTNER_BADGE if is_team_a else ThemeManager.COLOR_UI_BASE,
				ThemeManager.COLOR_STATUS_OK if is_team_a else ThemeManager.COLOR_FOCUS_RING
			)
		)
		var team_label := Label.new()
		team_label.add_theme_font_size_override("font_size", 11)
		team_badge.add_child(team_label)
		header_hbox.add_child(team_badge)

		var human_btn := Button.new()
		human_btn.toggle_mode = true
		header_hbox.add_child(human_btn)

		var ai_btn := Button.new()
		ai_btn.toggle_mode = true
		header_hbox.add_child(ai_btn)

		# Portrait chooser row
		var portrait_hbox := HBoxContainer.new()
		portrait_hbox.add_theme_constant_override("separation", 8)
		vbox.add_child(portrait_hbox)

		var portrait_label := Label.new()
		portrait_label.add_theme_font_size_override("font_size", 12)
		portrait_label.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_MUTED)
		portrait_hbox.add_child(portrait_label)

		var portrait_name_label := Label.new()
		portrait_name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		portrait_name_label.add_theme_font_size_override("font_size", 12)
		portrait_name_label.add_theme_color_override("font_color", ThemeManager.COLOR_TILE_IVORY)
		portrait_hbox.add_child(portrait_name_label)

		var portrait_prev_btn := Button.new()
		portrait_prev_btn.text = "◀"
		portrait_prev_btn.custom_minimum_size = Vector2(32, 0)
		portrait_hbox.add_child(portrait_prev_btn)

		var portrait_next_btn := Button.new()
		portrait_hbox.add_child(portrait_next_btn)

		# Display Name row
		var name_input := LineEdit.new()
		name_input.max_length = 24
		vbox.add_child(name_input)

		# Human PIN section
		var pin_vbox := VBoxContainer.new()
		pin_vbox.add_theme_constant_override("separation", 4)
		vbox.add_child(pin_vbox)

		var pin_label := Label.new()
		pin_label.add_theme_font_size_override("font_size", 12)
		pin_label.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_MUTED)
		pin_vbox.add_child(pin_label)

		var pin_hbox := HBoxContainer.new()
		pin_hbox.add_theme_constant_override("separation", 6)
		pin_vbox.add_child(pin_hbox)

		var pin_input := LineEdit.new()
		pin_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pin_input.secret = true
		pin_input.secret_character = "•"
		pin_input.max_length = 6
		pin_hbox.add_child(pin_input)

		var pin_toggle_btn := Button.new()
		pin_toggle_btn.toggle_mode = true
		pin_hbox.add_child(pin_toggle_btn)

		# AI Difficulty section
		var ai_hbox := HBoxContainer.new()
		ai_hbox.add_theme_constant_override("separation", 6)
		vbox.add_child(ai_hbox)

		var ai_diff_label := Label.new()
		ai_diff_label.add_theme_font_size_override("font_size", 12)
		ai_diff_label.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_MUTED)
		ai_hbox.add_child(ai_diff_label)

		var easy_btn := Button.new()
		easy_btn.toggle_mode = true
		ai_hbox.add_child(easy_btn)

		var medium_btn := Button.new()
		medium_btn.toggle_mode = true
		ai_hbox.add_child(medium_btn)

		var hard_btn := Button.new()
		hard_btn.toggle_mode = true
		ai_hbox.add_child(hard_btn)

		# Bind signals for this seat
		portrait_frame.gui_input.connect(func(event: InputEvent) -> void:
			if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
				_cycle_seat_portrait(seat_key, 1)
		)
		portrait_prev_btn.pressed.connect(func() -> void:
			_cycle_seat_portrait(seat_key, -1)
		)
		portrait_next_btn.pressed.connect(func() -> void:
			_cycle_seat_portrait(seat_key, 1)
		)
		human_btn.pressed.connect(func() -> void:
			AudioManager.play_tile_select()
			_set_seat_kind(seat_key, "human")
		)
		ai_btn.pressed.connect(func() -> void:
			AudioManager.play_tile_select()
			_set_seat_kind(seat_key, "ai")
		)
		name_input.text_changed.connect(func(new_text: String) -> void:
			_seat_configs[seat_key]["name"] = new_text
			_hide_error()
		)
		pin_input.text_changed.connect(func(new_text: String) -> void:
			_seat_configs[seat_key]["pin"] = new_text.strip_edges()
			_hide_error()
		)
		pin_toggle_btn.toggled.connect(func(show_plain: bool) -> void:
			_seat_configs[seat_key]["pin_visible"] = show_plain
			pin_input.secret = not show_plain
			pin_toggle_btn.text = tr("HOTSEAT_PIN_HIDE") if show_plain else tr("HOTSEAT_PIN_SHOW")
		)
		easy_btn.pressed.connect(func() -> void:
			AudioManager.play_tile_select()
			_seat_configs[seat_key]["difficulty"] = ShortcutManager.AI_DIFFICULTY_EASY
			_refresh_single_seat_card(seat_key)
		)
		medium_btn.pressed.connect(func() -> void:
			AudioManager.play_tile_select()
			_seat_configs[seat_key]["difficulty"] = ShortcutManager.AI_DIFFICULTY_MEDIUM
			_refresh_single_seat_card(seat_key)
		)
		hard_btn.pressed.connect(func() -> void:
			AudioManager.play_tile_select()
			_seat_configs[seat_key]["difficulty"] = ShortcutManager.AI_DIFFICULTY_HARD
			_refresh_single_seat_card(seat_key)
		)

		_seat_widgets[seat_key] = {
			"card": card,
			"portrait_frame": portrait_frame,
			"portrait_texture": portrait_texture,
			"portrait_label": portrait_label,
			"portrait_name_label": portrait_name_label,
			"portrait_next_btn": portrait_next_btn,
			"seat_title": seat_title,
			"team_badge": team_badge,
			"team_label": team_label,
			"human_btn": human_btn,
			"ai_btn": ai_btn,
			"name_input": name_input,
			"pin_vbox": pin_vbox,
			"pin_label": pin_label,
			"pin_input": pin_input,
			"pin_toggle_btn": pin_toggle_btn,
			"ai_hbox": ai_hbox,
			"ai_diff_label": ai_diff_label,
			"easy_btn": easy_btn,
			"medium_btn": medium_btn,
			"hard_btn": hard_btn,
		}


func _cycle_seat_portrait(seat_key: String, step: int) -> void:
	var cfg: Dictionary = _seat_configs[seat_key]
	var cur := String(cfg.get("portrait_id", PortraitCatalog.DEFAULT_PORTRAIT_ID))
	cfg["portrait_id"] = PortraitCatalog.get_next_portrait_id(cur, step)
	AudioManager.play_tile_select()
	_refresh_single_seat_card(seat_key)


func _set_seat_kind(seat_key: String, kind: String) -> void:
	var cfg: Dictionary = _seat_configs[seat_key]
	if String(cfg.get("kind", "")) == kind:
		_refresh_single_seat_card(seat_key)
		return
	cfg["kind"] = kind
	if kind == "ai":
		cfg["pin"] = ""
		if String(cfg.get("name", "")).strip_edges().is_empty():
			cfg["name"] = "AI %s" % tr(String(SEAT_LABEL_KEYS[seat_key]))
	else:
		var cur_name := String(cfg.get("name", "")).strip_edges()
		if cur_name.is_empty() or cur_name.begins_with("AI "):
			cfg["name"] = tr(String(SEAT_LABEL_KEYS[seat_key]))
	_hide_error()
	_refresh_single_seat_card(seat_key)


func _sync_controls() -> void:
	_lang_toggle_button.text = I18nManager.get_locale().to_upper()
	_colorblind_toggle.set_pressed_no_signal(ThemeManager.is_colorblind_mode())


func _refresh_all() -> void:
	_back_button.text = "← %s" % tr("ACTION_BACK_TO_MENU")
	_title_label.text = tr("HOTSEAT_SETUP_TITLE")
	_subtitle_label.text = tr("HOTSEAT_SETUP_SUBTITLE")
	_lang_toggle_button.text = I18nManager.get_locale().to_upper()
	_colorblind_toggle.text = tr("SETTING_COLORBLIND_SHORT")

	_preset_2h_2ai_button.text = tr("HOTSEAT_PRESET_2H_2AI")
	_preset_3h_1ai_button.text = tr("HOTSEAT_PRESET_3H_1AI")
	_preset_4h_button.text = tr("HOTSEAT_PRESET_4H")
	_start_hotseat_button.text = "%s →" % tr("HOTSEAT_START_BUTTON")

	_refresh_options()
	_refresh_seat_cards()


func _refresh_options() -> void:
	_variant_classic_button.text = tr("VARIANT_CLASSIC_NAME")
	_variant_101_non_folding_button.text = tr("VARIANT_101_NON_FOLDING")
	_variant_101_folding_button.text = tr("VARIANT_101_FOLDING")
	_mode_solo_button.text = tr("PLAY_MODE_SOLO")
	_mode_partnership_button.text = tr("PLAY_MODE_PARTNERSHIP")

	_variant_classic_button.button_pressed = _variant_id == "classic"
	_variant_101_non_folding_button.button_pressed = (_variant_id == "okey101" and _folding_mode == "non_folding")
	_variant_101_folding_button.button_pressed = (_variant_id == "okey101" and _folding_mode == "folding")
	_mode_solo_button.button_pressed = _play_mode == "solo"
	_mode_partnership_button.button_pressed = _play_mode == "partnership"


func _refresh_seat_cards() -> void:
	for seat_key in SEATS_ORDER:
		_refresh_single_seat_card(seat_key)


func _refresh_single_seat_card(seat_key: String) -> void:
	var cfg: Dictionary = _seat_configs[seat_key]
	var w: Dictionary = _seat_widgets[seat_key]
	var is_human := String(cfg.get("kind", "human")) == "human"
	var diff := String(cfg.get("difficulty", "medium"))
	var pin_visible := bool(cfg.get("pin_visible", false))
	var is_team_a := (seat_key == "south" or seat_key == "north")
	var portrait_id := PortraitCatalog.normalize_portrait_id(String(cfg.get("portrait_id", PortraitCatalog.DEFAULT_PORTRAIT_ID)))

	PortraitCatalog.style_portrait_frame(
		w["portrait_frame"] as PanelContainer,
		w["portrait_texture"] as TextureRect,
		portrait_id,
		42,
		false
	)
	(w["portrait_label"] as Label).text = tr("HOTSEAT_PORTRAIT_LABEL")
	(w["portrait_name_label"] as Label).text = PortraitCatalog.get_portrait_name(portrait_id)
	(w["portrait_next_btn"] as Button).text = "%s ▶" % tr("HOTSEAT_PORTRAIT_CHANGE")

	(w["seat_title"] as Label).text = tr(String(SEAT_LABEL_KEYS[seat_key]))
	(w["team_badge"] as PanelContainer).visible = _play_mode == "partnership"
	(w["team_label"] as Label).text = tr("TEAM_A_SHORT") if is_team_a else tr("TEAM_B_SHORT")

	var human_btn: Button = w["human_btn"]
	var ai_btn: Button = w["ai_btn"]
	human_btn.text = tr("SEAT_KIND_HUMAN")
	ai_btn.text = tr("SEAT_KIND_AI")
	human_btn.button_pressed = is_human
	ai_btn.button_pressed = not is_human

	var name_input: LineEdit = w["name_input"]
	name_input.placeholder_text = tr("HOTSEAT_SEAT_NAME_PLACEHOLDER")
	if name_input.text != String(cfg.get("name", "")):
		name_input.text = String(cfg.get("name", ""))

	(w["pin_vbox"] as VBoxContainer).visible = is_human
	(w["pin_label"] as Label).text = tr("HOTSEAT_PIN_LABEL")
	var pin_input: LineEdit = w["pin_input"]
	pin_input.placeholder_text = tr("HOTSEAT_PIN_PLACEHOLDER")
	pin_input.secret = not pin_visible
	if pin_input.text != String(cfg.get("pin", "")):
		pin_input.text = String(cfg.get("pin", ""))

	var pin_toggle_btn: Button = w["pin_toggle_btn"]
	pin_toggle_btn.set_pressed_no_signal(pin_visible)
	pin_toggle_btn.text = tr("HOTSEAT_PIN_HIDE") if pin_visible else tr("HOTSEAT_PIN_SHOW")

	(w["ai_hbox"] as HBoxContainer).visible = not is_human
	(w["ai_diff_label"] as Label).text = tr("AI_DIFFICULTY_LABEL")
	var easy_btn: Button = w["easy_btn"]
	var medium_btn: Button = w["medium_btn"]
	var hard_btn: Button = w["hard_btn"]
	easy_btn.text = tr("AI_DIFFICULTY_EASY")
	medium_btn.text = tr("AI_DIFFICULTY_MEDIUM")
	hard_btn.text = tr("AI_DIFFICULTY_HARD")
	easy_btn.button_pressed = diff == ShortcutManager.AI_DIFFICULTY_EASY
	medium_btn.button_pressed = diff == ShortcutManager.AI_DIFFICULTY_MEDIUM
	hard_btn.button_pressed = diff == ShortcutManager.AI_DIFFICULTY_HARD


func _on_start_hotseat_pressed() -> void:
	var human_count := 0
	var seats_payload: Array = []
	var seat_portraits: Dictionary = {}

	for seat_key in SEATS_ORDER:
		var cfg: Dictionary = _seat_configs[seat_key]
		var kind := String(cfg.get("kind", "human"))
		var portrait_id := PortraitCatalog.normalize_portrait_id(String(cfg.get("portrait_id", PortraitCatalog.DEFAULT_PORTRAIT_ID)))
		seat_portraits[seat_key] = portrait_id
		var display_name := String(cfg.get("name", "")).strip_edges()
		if display_name.is_empty():
			display_name = tr(String(SEAT_LABEL_KEYS[seat_key]))

		if kind == "human":
			human_count += 1
			var pin_str := String(cfg.get("pin", "")).strip_edges()
			if not pin_str.is_empty() and not _is_valid_pin(pin_str):
				_show_error(tr("HOTSEAT_ERR_INVALID_PIN") % display_name)
				return
			var seat_entry := {
				"seat": seat_key,
				"kind": "human",
				"name": display_name,
				"portrait_id": portrait_id,
			}
			if not pin_str.is_empty():
				seat_entry["pin"] = pin_str
			seats_payload.append(seat_entry)
		else:
			seats_payload.append({
				"seat": seat_key,
				"kind": "ai",
				"name": display_name,
				"difficulty": String(cfg.get("difficulty", ShortcutManager.AI_DIFFICULTY_MEDIUM)),
				"portrait_id": portrait_id,
			})

	if human_count == 0:
		_show_error(tr("HOTSEAT_ERR_NO_HUMAN"))
		return

	AudioManager.play_tile_select()
	var config := {
		"variant_id": _variant_id,
		"play_mode": _play_mode,
		"folding_mode": _folding_mode,
		"seed": _seed,
		"seats": seats_payload,
		"seat_portraits": seat_portraits,
	}
	ShortcutManager.set_pending_hotseat(config)
	get_tree().change_scene_to_file(GAME_TABLE_SCENE_PATH)


func _is_valid_pin(pin_str: String) -> bool:
	if pin_str.length() < 4 or pin_str.length() > 6:
		return false
	for i in range(pin_str.length()):
		var code := pin_str.unicode_at(i)
		if code < 48 or code > 57:
			return false
	return true


func _show_error(message: String) -> void:
	AudioManager.play_guard_warn()
	_error_banner_label.text = message
	_error_banner_panel.visible = true


func _hide_error() -> void:
	_error_banner_panel.visible = false
	_error_banner_label.text = ""
