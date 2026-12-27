extends Control
## Interactive Spotlight Tutorial Player backed by `libreokey-tutorial` (`TutorialSession`)
## over zero-information-leakage `PlayerView` snapshots.
## Features dimmed spotlight cutout + pulsing glow ring + "Şimdi buna bas / Press this now"
## callout badge, CC0 seat portraits, AudioManager SFX feedback, 2D WinCelebration overlay,
## step progress bar, curated + live AI hints, gentle wrong-move feedback,
## and local completion badge persistence (`user://tutorial_progress.cfg`).

const BRIDGE_CLASS_NAME := &"LibreOkeyBridge"
const TUTORIAL_MENU_SCENE_PATH := "res://scenes/tutorial_menu.tscn"

const COLOR_LABEL_KEYS: Dictionary = {
	"red": "TILE_COLOR_RED",
	"yellow": "TILE_COLOR_YELLOW",
	"blue": "TILE_COLOR_BLUE",
	"black": "TILE_COLOR_BLACK",
}

const SEAT_LABEL_KEYS: Dictionary = {
	"south": "SEAT_SOUTH",
	"east": "SEAT_EAST",
	"north": "SEAT_NORTH",
	"west": "SEAT_WEST",
}

@onready var _top_bar_panel: PanelContainer = %TopBarPanel
@onready var _back_to_list_button: Button = %BackToListButton
@onready var _scenario_title_label: Label = %ScenarioTitleLabel
@onready var _step_progress_label: Label = %StepProgressLabel
@onready var _step_progress_bar: ProgressBar = %StepProgressBar
@onready var _stats_label: Label = %StatsLabel
@onready var _colorblind_toggle: CheckButton = %ColorblindToggle
@onready var _lang_toggle_button: Button = %LangToggleButton
@onready var _reset_button: Button = %ResetButton

@onready var _instruction_panel: PanelContainer = %InstructionPanel
@onready var _step_title_label: Label = %StepTitleLabel
@onready var _step_instruction_label: Label = %StepInstructionLabel
@onready var _tutorial_hint_button: Button = %TutorialHintButton
@onready var _feedback_panel: PanelContainer = %FeedbackPanel
@onready var _feedback_label: Label = %FeedbackLabel

@onready var _table_stage: Control = %TableStage
@onready var _felt_table_panel: PanelContainer = %FeltTablePanel
@onready var _north_portrait_frame: PanelContainer = %NorthPortraitFrame
@onready var _north_portrait_texture: TextureRect = %NorthPortraitTexture
@onready var _north_seat_name_label: Label = %NorthSeatNameLabel
@onready var _north_partner_badge: PanelContainer = %NorthPartnerBadge
@onready var _north_partner_badge_label: Label = %NorthPartnerBadgeLabel
@onready var _north_meta_label: Label = %NorthMetaLabel
@onready var _north_discard_zone: DiscardZone = %NorthDiscardZone

@onready var _west_portrait_frame: PanelContainer = %WestPortraitFrame
@onready var _west_portrait_texture: TextureRect = %WestPortraitTexture
@onready var _west_seat_name_label: Label = %WestSeatNameLabel
@onready var _west_meta_label: Label = %WestMetaLabel
@onready var _west_discard_zone: DiscardZone = %WestDiscardZone

@onready var _east_portrait_frame: PanelContainer = %EastPortraitFrame
@onready var _east_portrait_texture: TextureRect = %EastPortraitTexture
@onready var _east_seat_name_label: Label = %EastSeatNameLabel
@onready var _east_meta_label: Label = %EastMetaLabel
@onready var _east_discard_zone: DiscardZone = %EastDiscardZone

@onready var _indicator_caption_label: Label = %IndicatorCaptionLabel
@onready var _indicator_tile_holder: CenterContainer = %IndicatorTileHolder
@onready var _real_okey_info_label: Label = %RealOkeyInfoLabel
@onready var _stock_button: Button = %StockButton
@onready var _south_discard_zone: DiscardZone = %SouthDiscardZone

@onready var _table_melds_section: PanelContainer = %TableMeldsSection
@onready var _table_melds_header_label: Label = %TableMeldsHeaderLabel
@onready var _table_melds_threshold_label: Label = %TableMeldsThresholdLabel
@onready var _table_melds_flow: HFlowContainer = %TableMeldsFlow
@onready var _table_melds_empty_label: Label = %TableMeldsEmptyLabel

@onready var _draw_stock_button: Button = %DrawStockButton
@onready var _draw_discard_button: Button = %DrawDiscardButton
@onready var _discard_button: Button = %DiscardButton
@onready var _declare_indicator_button: Button = %DeclareIndicatorButton
@onready var _finish_classic_button: Button = %FinishClassicButton
@onready var _open_series_button: Button = %OpenSeriesButton
@onready var _open_pairs_button: Button = %OpenPairsButton
@onready var _lay_off_button: Button = %LayOffButton
@onready var _sort_runs_button: Button = %SortRunsButton
@onready var _sort_sets_button: Button = %SortSetsButton
@onready var _rack_view: RackView = %RackView
@onready var _spotlight_overlay: SpotlightOverlay = %SpotlightOverlay
@onready var _win_celebration: Control = %WinCelebration

var _bridge: RefCounted = null
var _tutorial_id: String = "classic_basics"
var _ordered_tutorial_ids: PackedStringArray = []
var _state: Dictionary = {}
var _meld_card_nodes: Dictionary = {}
var _seat_portraits: Dictionary = {}
var _last_completion_summary_tr: String = ""
var _last_completion_summary_en: String = ""
var _override_spotlight: Dictionary = {}
var _completion_celebration_shown: bool = false
var _feedback_builder: Callable = Callable()
var _feedback_tone: String = "info"


func _ready() -> void:
	_tutorial_id = ShortcutManager.pending_tutorial_id
	_seat_portraits = PortraitCatalog.assign_seat_portraits(PortraitCatalog.get_player_portrait_id())
	_apply_static_styles()
	_connect_signals()
	_initialize_bridge()
	_load_tutorial_order()
	_sync_controls()
	_refresh_localized_chrome()
	_start_tutorial(_tutorial_id)


func _apply_static_styles() -> void:
	var top_style := ThemeManager.create_badge_stylebox(ThemeManager.COLOR_UI_PANEL, ThemeManager.COLOR_UI_BORDER)
	top_style.content_margin_left = 10.0
	top_style.content_margin_right = 10.0
	top_style.content_margin_top = 4.0
	top_style.content_margin_bottom = 4.0
	_top_bar_panel.add_theme_stylebox_override("panel", top_style)
	var table_style := ThemeManager.create_table_stylebox()
	table_style.content_margin_top = 8.0
	table_style.content_margin_bottom = 8.0
	_felt_table_panel.add_theme_stylebox_override("panel", table_style)
	_instruction_panel.add_theme_stylebox_override(
		"panel",
		ThemeManager.create_badge_stylebox(ThemeManager.COLOR_UI_PANEL, ThemeManager.COLOR_FOCUS_RING)
	)
	_north_partner_badge.add_theme_stylebox_override(
		"panel",
		ThemeManager.create_badge_stylebox(ThemeManager.COLOR_PARTNER_BADGE, ThemeManager.COLOR_STATUS_OK)
	)
	_table_melds_section.add_theme_stylebox_override(
		"panel",
		ThemeManager.create_discard_zone_stylebox(false)
	)
	_stats_label.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_MUTED)
	_step_title_label.add_theme_color_override("font_color", ThemeManager.COLOR_TILE_IVORY)
	_step_instruction_label.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_PRIMARY)
	_north_meta_label.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_MUTED)
	_west_meta_label.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_MUTED)
	_east_meta_label.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_MUTED)
	_real_okey_info_label.add_theme_color_override("font_color", ThemeManager.COLOR_TILE_IVORY)
	_table_melds_threshold_label.add_theme_color_override("font_color", ThemeManager.COLOR_STATUS_WARN)
	_table_melds_empty_label.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_MUTED)


func _connect_signals() -> void:
	_back_to_list_button.pressed.connect(_on_back_to_list_pressed)
	_lang_toggle_button.pressed.connect(func() -> void:
		AudioManager.play_tile_select()
		I18nManager.toggle_locale()
		_lang_toggle_button.release_focus()
	)
	_colorblind_toggle.toggled.connect(func(enabled: bool) -> void:
		ThemeManager.set_colorblind_mode(enabled)
		_colorblind_toggle.release_focus()
	)
	_reset_button.pressed.connect(_on_reset_pressed)
	_tutorial_hint_button.pressed.connect(_on_tutorial_hint_pressed)

	_stock_button.pressed.connect(_on_draw_stock_pressed)
	_west_discard_zone.discard_draw_clicked.connect(_on_draw_discard_pressed)
	_south_discard_zone.tile_dropped.connect(_on_tile_dropped_to_discard)
	_indicator_tile_holder.gui_input.connect(_on_indicator_holder_input)

	_draw_stock_button.pressed.connect(_on_draw_stock_pressed)
	_draw_discard_button.pressed.connect(_on_draw_discard_pressed)
	_discard_button.pressed.connect(_on_discard_focused_pressed)
	_declare_indicator_button.pressed.connect(_on_declare_indicator_pressed)
	_finish_classic_button.pressed.connect(_on_finish_classic_pressed)
	_open_series_button.pressed.connect(_on_open_series_pressed)
	_open_pairs_button.pressed.connect(_on_open_pairs_pressed)
	_lay_off_button.pressed.connect(_on_lay_off_pressed)
	_sort_runs_button.pressed.connect(_on_sort_runs_pressed)
	_sort_sets_button.pressed.connect(_on_sort_sets_pressed)

	_rack_view.tile_move_requested.connect(_on_rack_tile_move_requested)
	_rack_view.tile_activated.connect(_on_rack_tile_activated)
	_rack_view.focus_changed.connect(func(_r: int, _c: int, _tid: int) -> void:
		_update_action_button_states()
	)

	_win_celebration.connect("next_tutorial_requested", _on_next_tutorial_pressed)
	_win_celebration.connect("play_again_requested", _on_reset_pressed)
	_win_celebration.connect("tutorial_menu_requested", _on_back_to_list_pressed)

	get_viewport().size_changed.connect(func() -> void:
		call_deferred("_refresh_spotlight")
	)
	_table_stage.resized.connect(func() -> void:
		call_deferred("_refresh_spotlight")
	)

	ThemeManager.theme_changed.connect(func(_enabled: bool) -> void:
		_sync_controls()
		_rack_view.refresh_theme()
		_render_state()
	)
	I18nManager.locale_changed.connect(func(_locale: String) -> void:
		_sync_controls()
		_refresh_localized_chrome()
		_refresh_feedback_text()
		_render_state()
	)
	ShortcutManager.shortcut_hints_changed.connect(_on_shortcut_hints_changed)


func _initialize_bridge() -> void:
	if ClassDB.class_exists(BRIDGE_CLASS_NAME):
		var instance: Variant = ClassDB.instantiate(BRIDGE_CLASS_NAME)
		if instance is RefCounted:
			_bridge = instance


func _load_tutorial_order() -> void:
	_ordered_tutorial_ids = []
	if _bridge == null:
		return
	var raw := String(_bridge.call("list_tutorials_json"))
	var parsed := _parse_json_dict(raw)
	if bool(parsed.get("ok", false)):
		for entry in parsed.get("all", []):
			if entry is Dictionary and entry.has("id"):
				_ordered_tutorial_ids.append(String(entry["id"]))


func _sync_controls() -> void:
	_lang_toggle_button.text = I18nManager.get_locale().to_upper()
	_colorblind_toggle.set_pressed_no_signal(ThemeManager.is_colorblind_mode())


func _on_shortcut_hints_changed(_visible: bool) -> void:
	_refresh_localized_chrome()
	_render_state()


func _refresh_localized_chrome() -> void:
	_back_to_list_button.text = "← %s" % tr("TUTORIAL_BACK_TO_LIST")
	_colorblind_toggle.text = tr("SETTING_COLORBLIND_SHORT")
	_lang_toggle_button.text = I18nManager.get_locale().to_upper()
	_reset_button.text = tr("ACTION_RESET")
	ShortcutManager.apply_shortcut_badge(_tutorial_hint_button, tr("ACTION_HINT"), "H")

	_north_seat_name_label.text = tr("SEAT_NORTH")
	_west_seat_name_label.text = tr("SEAT_WEST")
	_east_seat_name_label.text = tr("SEAT_EAST")
	_north_partner_badge_label.text = tr("BADGE_PARTNER_2V2")
	_indicator_caption_label.text = tr("TILE_INDICATOR")
	_table_melds_header_label.text = tr("TABLE_101_MELDS_HEADER")
	_table_melds_empty_label.text = tr("TABLE_101_MELDS_EMPTY")

	ShortcutManager.apply_shortcut_badge(_draw_stock_button, tr("ACTION_DRAW_STOCK"), "D")
	ShortcutManager.apply_shortcut_badge(_draw_discard_button, tr("ACTION_DRAW_DISCARD"), "Shift+D")
	ShortcutManager.apply_shortcut_badge(_discard_button, tr("ACTION_DISCARD"), "Space")
	ShortcutManager.apply_shortcut_badge(_declare_indicator_button, tr("ACTION_DECLARE_INDICATOR"), "G")
	ShortcutManager.apply_shortcut_badge(_finish_classic_button, tr("ACTION_FINISH_ROUND"), "F")
	ShortcutManager.apply_shortcut_badge(_open_series_button, tr("ACTION_OPEN_SERIES"), "O")
	ShortcutManager.apply_shortcut_badge(_open_pairs_button, tr("ACTION_OPEN_PAIRS"), "P")
	ShortcutManager.apply_shortcut_badge(_lay_off_button, tr("ACTION_LAY_OFF"), "L")
	ShortcutManager.apply_shortcut_badge(_sort_runs_button, tr("ACTION_SORT_RUNS"), "S")
	ShortcutManager.apply_shortcut_badge(_sort_sets_button, tr("ACTION_SORT_SETS"), "C")


func _start_tutorial(tutorial_id: String) -> void:
	_tutorial_id = tutorial_id
	ShortcutManager.set_pending_tutorial(_tutorial_id)
	_override_spotlight = {}
	_last_completion_summary_tr = ""
	_last_completion_summary_en = ""
	_completion_celebration_shown = false
	_win_celebration.call("hide_silent")
	_hide_feedback()

	if _bridge == null:
		_show_feedback_localized(func() -> String: return tr("CORE_FALLBACK_HINT"), "warn")
		return

	var raw := String(_bridge.call("start_tutorial_json", _tutorial_id))
	var parsed := _parse_json_dict(raw)
	if not bool(parsed.get("ok", false)):
		_show_feedback(String(parsed.get("error", tr("TABLE_SESSION_ERROR"))), "danger")
		return

	_state = parsed
	_render_state()


func _render_state() -> void:
	if _state.is_empty():
		return

	var is_tr := I18nManager.get_locale() == "tr"
	var desc: Dictionary = _state.get("descriptor", {})
	var progress: Dictionary = _state.get("progress", {})
	var step: Variant = _state.get("current_step", null)
	var table: Dictionary = _state.get("table", {})

	var variant_id := String(table.get("variant_id", "classic"))
	var is_101 := variant_id == "okey101"
	var is_partnership := String(table.get("play_mode", "solo")) == "partnership"
	var completed := bool(progress.get("completed", false))
	var total_steps := maxi(int(progress.get("total_steps", 1)), 1)
	var step_idx := int(progress.get("step_index", 0))
	var mistakes := int(progress.get("mistakes_made", 0))
	var hints_used := int(progress.get("hints_used", 0))

	_scenario_title_label.text = String(desc.get("title_tr", _tutorial_id)) if is_tr else String(desc.get("title_en", _tutorial_id))
	var display_step := total_steps if completed else mini(step_idx + 1, total_steps)
	_step_progress_label.text = tr("TUTORIAL_STEP_PROGRESS") % [display_step, total_steps]
	_step_progress_bar.max_value = float(total_steps)
	_step_progress_bar.value = float(total_steps if completed else step_idx)
	_stats_label.text = tr("TUTORIAL_STATS_FORMAT") % [mistakes, hints_used]

	if step is Dictionary and not completed:
		_step_title_label.text = String(step.get("title_tr", "")) if is_tr else String(step.get("title_en", ""))
		_step_instruction_label.text = String(step.get("instruction_tr", "")) if is_tr else String(step.get("instruction_en", ""))
		_tutorial_hint_button.disabled = false
	else:
		_step_title_label.text = tr("TUTORIAL_COMPLETE_TITLE")
		var summary := _last_completion_summary_tr if is_tr else _last_completion_summary_en
		if summary.is_empty():
			summary = String(desc.get("summary_tr", "")) if is_tr else String(desc.get("summary_en", ""))
		_step_instruction_label.text = summary
		_tutorial_hint_button.disabled = true

	_render_indicator_and_stock(table)
	_render_seats(table, is_101, is_partnership)

	_table_melds_section.visible = is_101
	_meld_card_nodes.clear()
	if is_101:
		_render_101_table_melds(table, step)

	var dims: Dictionary = table.get("rack_dimensions", {"rows": 2, "cols": 14})
	var slots_rows: Array = table.get("rack_slots", [])
	var risky_ids: Array = table.get("risky_tile_ids", [])
	var finish_ids: Array = table.get("legal_finish_tile_ids", [])
	_rack_view.set_okey_face(table.get("okey_face", {}))
	_rack_view.set_highlight_101_groups(is_101)
	_rack_view.update_from_snapshot(dims, slots_rows, risky_ids, finish_ids, -1)

	# Apply spotlight tile highlighting on the rack & focus target tile if applicable
	var active_spot := _get_active_spotlight()
	var spot_tile_ids := _extract_spotlight_tile_ids(active_spot)
	_rack_view.set_spotlight_tiles(spot_tile_ids)
	if not spot_tile_ids.is_empty():
		_rack_view.focus_tile_by_id(int(spot_tile_ids[0]))

	_update_action_button_states()

	if completed:
		_spotlight_overlay.clear_spotlight()
		if not _completion_celebration_shown:
			_completion_celebration_shown = true
			_present_completion_celebration(desc, progress)
	else:
		_win_celebration.call("hide_silent")
		call_deferred("_refresh_spotlight")


func _render_indicator_and_stock(table: Dictionary) -> void:
	for child in _indicator_tile_holder.get_children():
		_indicator_tile_holder.remove_child(child)
		child.queue_free()

	var ind: Dictionary = table.get("indicator", {})
	if not ind.is_empty():
		var ind_tile := {
			"id": 0,
			"is_false_okey": false,
			"is_real_okey": false,
			"color": ind.get("color", "red"),
			"number": ind.get("number", 1),
		}
		var widget := TileWidget.new()
		widget.configure(ind_tile, true, false)
		widget.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_indicator_tile_holder.add_child(widget)

	var okey: Dictionary = table.get("okey_face", {})
	_real_okey_info_label.text = "%s: %s" % [tr("CORE_DEAL_OKEY_LABEL"), _format_face(okey)]

	var stock_remaining := int(table.get("stock_remaining", 0))
	var base_stock := "%s\n%d %s" % [tr("TABLE_STOCK_LABEL"), stock_remaining, tr("CORE_TILES_UNIT")]
	ShortcutManager.apply_shortcut_badge(_stock_button, base_stock, "D")
	_stock_button.disabled = not bool(table.get("can_draw_from_stock", false))


func _render_seats(table: Dictionary, is_101: bool, is_partnership: bool) -> void:
	var seats: Array = table.get("seats", [])
	var seat_map: Dictionary = {}
	for entry in seats:
		if entry is Dictionary:
			seat_map[String(entry.get("seat", ""))] = entry

	var north: Dictionary = seat_map.get("north", {})
	var west: Dictionary = seat_map.get("west", {})
	var east: Dictionary = seat_map.get("east", {})
	var south: Dictionary = seat_map.get("south", {})
	var current_turn := String(table.get("current_turn", "south"))

	PortraitCatalog.style_portrait_frame(
		_north_portrait_frame,
		_north_portrait_texture,
		String(_seat_portraits.get("north", PortraitCatalog.DEFAULT_PORTRAIT_ID)),
		32,
		current_turn == "north"
	)
	PortraitCatalog.style_portrait_frame(
		_west_portrait_frame,
		_west_portrait_texture,
		String(_seat_portraits.get("west", PortraitCatalog.DEFAULT_PORTRAIT_ID)),
		32,
		current_turn == "west"
	)
	PortraitCatalog.style_portrait_frame(
		_east_portrait_frame,
		_east_portrait_texture,
		String(_seat_portraits.get("east", PortraitCatalog.DEFAULT_PORTRAIT_ID)),
		32,
		current_turn == "east"
	)

	_north_partner_badge.visible = is_partnership and bool(north.get("is_partner_of_south", false))
	_north_meta_label.text = _format_seat_meta(north, is_101)
	_west_meta_label.text = _format_seat_meta(west, is_101)
	_east_meta_label.text = _format_seat_meta(east, is_101)

	var can_draw_discard := bool(table.get("can_draw_from_discard", false))
	var can_south_discard := (
		current_turn == "south"
		and String(table.get("turn_phase", "")) == "must_discard"
	)

	_north_discard_zone.set_zone_state(
		tr("DISCARD_PILE_LABEL"),
		north.get("top_discard", null),
		(north.get("discard_pile", []) as Array).size(),
		"—"
	)
	_east_discard_zone.set_zone_state(
		tr("DISCARD_PILE_LABEL"),
		east.get("top_discard", null),
		(east.get("discard_pile", []) as Array).size(),
		"—"
	)
	var west_title := ShortcutManager.format_button_label(tr("DISCARD_PILE_LABEL"), "Shift+D") if can_draw_discard else tr("DISCARD_PILE_LABEL")
	_west_discard_zone.set_zone_state(
		west_title,
		west.get("top_discard", null),
		(west.get("discard_pile", []) as Array).size(),
		"—",
		can_draw_discard,
		false
	)
	_south_discard_zone.set_zone_state(
		tr("SOUTH_DISCARD_ZONE_TITLE"),
		south.get("top_discard", null),
		(south.get("discard_pile", []) as Array).size(),
		tr("SOUTH_DISCARD_DROP_HINT"),
		false,
		can_south_discard
	)


func _render_101_table_melds(table: Dictionary, _step: Variant) -> void:
	for child in _table_melds_flow.get_children():
		_table_melds_flow.remove_child(child)
		child.queue_free()

	var req_pts := int(table.get("required_series_open_points", 101))
	var req_pairs := int(table.get("required_pairs_open_count", 5))
	_table_melds_threshold_label.text = tr("TABLE_101_THRESHOLDS") % [req_pts, req_pairs]

	var melds: Array = table.get("table_melds", [])
	var pairs: Array = table.get("table_pairs", [])
	_table_melds_empty_label.visible = melds.is_empty() and pairs.is_empty()

	var active_spot := _get_active_spotlight()
	var spotlight_meld_id := -1
	if String(active_spot.get("target", "")) == "table_meld":
		spotlight_meld_id = int(active_spot.get("meld_id", -1))

	for meld_entry in melds:
		if meld_entry is Dictionary:
			var meld_id := int(meld_entry.get("id", -1))
			var is_spot := meld_id == spotlight_meld_id
			var card := _build_meld_card(meld_entry, is_spot)
			_table_melds_flow.add_child(card)
			_meld_card_nodes[meld_id] = card

	for pair_entry in pairs:
		if pair_entry is Dictionary:
			_table_melds_flow.add_child(_build_pair_card(pair_entry))


func _build_meld_card(meld: Dictionary, spotlighted: bool) -> Control:
	var meld_id := int(meld.get("id", 0))
	var owner := String(meld.get("owner", "south"))
	var points := int(meld.get("points", 0))
	var slots: Array = meld.get("slots", [])

	var card := PanelContainer.new()
	var accent := ThemeManager.COLOR_STATUS_WARN if spotlighted else ThemeManager.COLOR_STATUS_OK
	card.add_theme_stylebox_override("panel", ThemeManager.create_meld_card_stylebox(spotlighted, accent))
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	card.add_child(vbox)

	var header := Label.new()
	header.text = "#%d • %s (%d)" % [meld_id, tr(String(SEAT_LABEL_KEYS.get(owner, owner))), points]
	header.add_theme_font_size_override("font_size", 11)
	header.add_theme_color_override("font_color", ThemeManager.COLOR_STATUS_WARN if spotlighted else ThemeManager.COLOR_TEXT_MUTED)
	vbox.add_child(header)

	var tiles_row := HBoxContainer.new()
	tiles_row.add_theme_constant_override("separation", 2)
	vbox.add_child(tiles_row)

	for slot_entry in slots:
		if slot_entry is Dictionary:
			var widget := TileWidget.new()
			widget.configure(slot_entry.get("tile", {}), true, false)
			widget.mouse_filter = Control.MOUSE_FILTER_IGNORE
			tiles_row.add_child(widget)

	card.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			_on_table_meld_clicked(meld_id)
	)
	return card


func _build_pair_card(pair: Dictionary) -> Control:
	var owner := String(pair.get("owner", "south"))
	var tiles: Array = pair.get("tiles", [])

	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", ThemeManager.create_meld_card_stylebox(false))

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	card.add_child(vbox)

	var header := Label.new()
	header.text = "%s (%s)" % [tr("MELD_PAIR_LABEL"), tr(String(SEAT_LABEL_KEYS.get(owner, owner)))]
	header.add_theme_font_size_override("font_size", 11)
	header.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_MUTED)
	vbox.add_child(header)

	var tiles_row := HBoxContainer.new()
	tiles_row.add_theme_constant_override("separation", 2)
	vbox.add_child(tiles_row)

	for tile_entry in tiles:
		if tile_entry is Dictionary:
			var widget := TileWidget.new()
			widget.configure(tile_entry, true, false)
			widget.mouse_filter = Control.MOUSE_FILTER_IGNORE
			tiles_row.add_child(widget)

	return card


func _update_action_button_states() -> void:
	if _state.is_empty():
		return
	var progress: Dictionary = _state.get("progress", {})
	var completed := bool(progress.get("completed", false))
	var table: Dictionary = _state.get("table", {})
	var is_101 := String(table.get("variant_id", "classic")) == "okey101"
	var phase := String(table.get("turn_phase", ""))
	var is_discard_phase := (not completed) and String(table.get("current_turn", "")) == "south" and phase == "must_discard"
	var focused_id := _rack_view.get_focused_tile_id()

	_draw_stock_button.disabled = completed or not bool(table.get("can_draw_from_stock", false))
	_draw_discard_button.disabled = completed or not bool(table.get("can_draw_from_discard", false))
	_discard_button.disabled = not (is_discard_phase and focused_id >= 0)
	_sort_runs_button.disabled = completed
	_sort_sets_button.disabled = completed

	_declare_indicator_button.visible = not is_101
	_finish_classic_button.visible = not is_101
	if not is_101:
		_declare_indicator_button.disabled = completed or not bool(table.get("can_declare_indicator", false))
		var finish_ids: Array = table.get("legal_finish_tile_ids", [])
		_finish_classic_button.disabled = not (is_discard_phase and not finish_ids.is_empty())

	_open_series_button.visible = is_101
	_open_pairs_button.visible = is_101
	_lay_off_button.visible = is_101
	if is_101:
		_open_series_button.disabled = not is_discard_phase
		_open_pairs_button.disabled = not is_discard_phase
		var targets_map: Dictionary = table.get("playable_targets_by_tile", {})
		_lay_off_button.disabled = not (is_discard_phase and not targets_map.is_empty())


# -----------------------------------------------------------------------------
# Keyboard shortcut handling (matching game_table.gd)
# -----------------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key_event := event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return
	if key_event.ctrl_pressed or key_event.alt_pressed or key_event.meta_pressed:
		return

	# Win celebration overlay active: let WinCelebration handle Esc / Space / buttons.
	if _win_celebration.visible:
		return

	var completed := bool(_state.get("progress", {}).get("completed", false))

	match key_event.keycode:
		KEY_LEFT:
			if key_event.shift_pressed:
				_rack_view.shift_focused_tile(-1)
			else:
				_rack_view.move_focus(-1)
			get_viewport().set_input_as_handled()
		KEY_RIGHT:
			if key_event.shift_pressed:
				_rack_view.shift_focused_tile(1)
			else:
				_rack_view.move_focus(1)
			get_viewport().set_input_as_handled()
		KEY_UP, KEY_DOWN:
			_rack_view.toggle_focus_row()
			get_viewport().set_input_as_handled()
		KEY_D:
			if not completed:
				if key_event.shift_pressed:
					_on_draw_discard_pressed()
				else:
					_on_draw_stock_pressed()
			get_viewport().set_input_as_handled()
		KEY_SPACE, KEY_ENTER, KEY_KP_ENTER:
			if not completed:
				_on_discard_focused_pressed()
			get_viewport().set_input_as_handled()
		KEY_S:
			if not _sort_runs_button.disabled:
				_on_sort_runs_pressed()
			get_viewport().set_input_as_handled()
		KEY_C:
			if not _sort_sets_button.disabled:
				_on_sort_sets_pressed()
			get_viewport().set_input_as_handled()
		KEY_H:
			if not _tutorial_hint_button.disabled:
				_on_tutorial_hint_pressed()
			get_viewport().set_input_as_handled()
		KEY_G:
			if _declare_indicator_button.visible and not _declare_indicator_button.disabled:
				_on_declare_indicator_pressed()
				get_viewport().set_input_as_handled()
		KEY_F:
			if _finish_classic_button.visible and not _finish_classic_button.disabled:
				_on_finish_classic_pressed()
				get_viewport().set_input_as_handled()
		KEY_O:
			if _open_series_button.visible and not _open_series_button.disabled:
				_on_open_series_pressed()
				get_viewport().set_input_as_handled()
		KEY_P:
			if _open_pairs_button.visible and not _open_pairs_button.disabled:
				_on_open_pairs_pressed()
				get_viewport().set_input_as_handled()
		KEY_L:
			if _lay_off_button.visible and not _lay_off_button.disabled:
				_on_lay_off_pressed()
				get_viewport().set_input_as_handled()


# -----------------------------------------------------------------------------
# Spotlight target resolution
# -----------------------------------------------------------------------------

func _get_active_spotlight() -> Dictionary:
	if not _override_spotlight.is_empty():
		return _override_spotlight
	var step: Variant = _state.get("current_step", null)
	if step is Dictionary:
		var spot: Variant = step.get("spotlight", null)
		if spot is Dictionary:
			return spot
	return {}


func _extract_spotlight_tile_ids(spot: Dictionary) -> Array:
	var target_kind := String(spot.get("target", ""))
	if target_kind == "rack_tile" and spot.has("tile_id"):
		return [int(spot["tile_id"])]
	if target_kind == "rack_tiles" and spot.has("tile_ids") and spot["tile_ids"] is Array:
		return spot["tile_ids"]
	var canonical_tile_id := _get_canonical_tile_id()
	if canonical_tile_id >= 0:
		if target_kind == "partner_badge" or target_kind == "table_meld":
			return [canonical_tile_id]
		if target_kind == "discard_pile" and String(spot.get("seat", "west")) != "west":
			return [canonical_tile_id]
	return []


func _refresh_spotlight() -> void:
	if _state.is_empty():
		_spotlight_overlay.clear_spotlight()
		return
	var progress: Dictionary = _state.get("progress", {})
	if bool(progress.get("completed", false)):
		_spotlight_overlay.clear_spotlight()
		return

	var spot := _get_active_spotlight()
	if spot.is_empty():
		_spotlight_overlay.clear_spotlight()
		return

	var resolved := _resolve_spotlight_target(spot)
	var rect: Rect2 = resolved.get("rect", Rect2())
	var cta := String(resolved.get("cta", ""))
	if cta.strip_edges().is_empty():
		var is_tr := I18nManager.get_locale() == "tr"
		var step: Variant = _state.get("current_step", null)
		cta = tr("TUTORIAL_PRESS_CTA_DEFAULT")
		if step is Dictionary:
			var step_cta := String(step.get("prompt_cta_tr", "")) if is_tr else String(step.get("prompt_cta_en", ""))
			if not step_cta.strip_edges().is_empty():
				cta = step_cta

	_spotlight_overlay.set_spotlight(rect, cta)


func _resolve_spotlight_target(spot: Dictionary) -> Dictionary:
	var target_kind := String(spot.get("target", ""))
	var canonical_name := _get_canonical_action_name()
	var canonical_tile_id := _get_canonical_tile_id()
	var tile_cta := (
		tr("TUTORIAL_CTA_DOUBLE_CLICK_FINISH")
		if canonical_name == "finish_round"
		else tr("TUTORIAL_CTA_DOUBLE_CLICK_DISCARD")
	)

	match target_kind:
		"rack_tile":
			return {
				"rect": _rack_view.get_tile_global_rect(int(spot.get("tile_id", -1))),
				"cta": tile_cta,
			}
		"rack_tiles":
			# Highlighted tiles stay outlined on the rack; point the clickable spotlight at the action button.
			if canonical_name == "open_series" and _open_series_button.visible:
				return {
					"rect": _open_series_button.get_global_rect(),
					"cta": tr("TUTORIAL_CTA_CLICK_OPEN_SERIES"),
				}
			if canonical_name == "open_pairs" and _open_pairs_button.visible:
				return {
					"rect": _open_pairs_button.get_global_rect(),
					"cta": tr("TUTORIAL_CTA_CLICK_OPEN_PAIRS"),
				}
			var ids: Array = spot.get("tile_ids", [])
			var union_rect := _rack_view.get_tiles_union_global_rect(ids)
			if union_rect.size.x > 0.0:
				return {"rect": union_rect, "cta": tile_cta}
			return {
				"rect": _open_series_button.get_global_rect() if _open_series_button.visible else _rack_view.get_global_rect(),
				"cta": tr("TUTORIAL_CTA_CLICK_OPEN_SERIES") if _open_series_button.visible else tile_cta,
			}
		"stock_pile":
			return {
				"rect": _stock_button.get_global_rect(),
				"cta": tr("TUTORIAL_CTA_CLICK_DRAW_STOCK"),
			}
		"discard_pile":
			var seat := String(spot.get("seat", "west"))
			if seat == "west":
				return {
					"rect": _west_discard_zone.get_global_rect(),
					"cta": tr("TUTORIAL_CTA_CLICK_DRAW_DISCARD"),
				}
			# Non-west discard piles are informational only; point the interactive spotlight to the tile to discard.
			if (canonical_name == "discard" or canonical_name == "finish_round") and canonical_tile_id >= 0:
				return {
					"rect": _rack_view.get_tile_global_rect(canonical_tile_id),
					"cta": tile_cta,
				}
			match seat:
				"east":
					return {"rect": _east_discard_zone.get_global_rect(), "cta": ""}
				"north":
					return {"rect": _north_discard_zone.get_global_rect(), "cta": ""}
				_:
					return {"rect": _south_discard_zone.get_global_rect(), "cta": ""}
		"indicator_tile":
			return {
				"rect": _indicator_tile_holder.get_global_rect(),
				"cta": tr("TUTORIAL_CTA_CLICK_DECLARE_INDICATOR"),
			}
		"table_meld":
			var mid := int(spot.get("meld_id", -1))
			if _meld_card_nodes.has(mid):
				var card: Control = _meld_card_nodes[mid]
				if is_instance_valid(card):
					return {
						"rect": card.get_global_rect(),
						"cta": tr("TUTORIAL_CTA_CLICK_LAY_OFF"),
					}
			return {
				"rect": _table_melds_section.get_global_rect(),
				"cta": tr("TUTORIAL_CTA_CLICK_LAY_OFF"),
			}
		"action_button":
			var action_id := String(spot.get("action_id", ""))
			match action_id:
				"declare_indicator":
					return {"rect": _declare_indicator_button.get_global_rect(), "cta": tr("TUTORIAL_CTA_CLICK_DECLARE_INDICATOR")}
				"finish_round":
					return {"rect": _finish_classic_button.get_global_rect(), "cta": tr("TUTORIAL_CTA_CLICK_FINISH")}
				"draw_stock":
					return {"rect": _draw_stock_button.get_global_rect(), "cta": tr("TUTORIAL_CTA_CLICK_DRAW_STOCK")}
				"draw_discard":
					return {"rect": _draw_discard_button.get_global_rect(), "cta": tr("TUTORIAL_CTA_CLICK_DRAW_DISCARD")}
				"open_series":
					return {"rect": _open_series_button.get_global_rect(), "cta": tr("TUTORIAL_CTA_CLICK_OPEN_SERIES")}
				"open_pairs":
					return {"rect": _open_pairs_button.get_global_rect(), "cta": tr("TUTORIAL_CTA_CLICK_OPEN_PAIRS")}
				"lay_off":
					return {"rect": _lay_off_button.get_global_rect(), "cta": tr("TUTORIAL_CTA_CLICK_LAY_OFF")}
				"discard":
					return {"rect": _discard_button.get_global_rect(), "cta": tr("TUTORIAL_CTA_CLICK_BUTTON")}
				_:
					return {"rect": _rack_view.get_global_rect(), "cta": tr("TUTORIAL_CTA_CLICK_BUTTON")}
		"partner_badge":
			# Partner badge is informational; aim the interactive spotlight at the canonical tile to discard.
			if (canonical_name == "discard" or canonical_name == "finish_round") and canonical_tile_id >= 0:
				return {
					"rect": _rack_view.get_tile_global_rect(canonical_tile_id),
					"cta": tile_cta,
				}
			if _north_partner_badge.visible:
				return {"rect": _north_partner_badge.get_global_rect(), "cta": ""}
			return {"rect": _north_seat_name_label.get_global_rect(), "cta": ""}
	return {"rect": Rect2(), "cta": ""}


# -----------------------------------------------------------------------------
# Submitting learner actions to `TutorialSession`
# -----------------------------------------------------------------------------

func _submit_tutorial_action(action_dict: Dictionary) -> void:
	if _bridge == null or _state.is_empty():
		return
	var inner_action: Dictionary = action_dict.get("action", {}) if action_dict.get("action", null) is Dictionary else {}
	var action_name := String(inner_action.get("action", ""))
	var raw := String(_bridge.call("submit_tutorial_action_json", JSON.stringify(action_dict)))
	var parsed := _parse_json_dict(raw)
	if not bool(parsed.get("ok", false)):
		AudioManager.play_guard_warn()
		_show_feedback(String(parsed.get("error", "")), "warn")
		return

	var outcome: Dictionary = parsed.get("outcome", {})
	var next_state: Dictionary = parsed.get("state", _state)
	var outcome_kind := String(outcome.get("outcome", ""))
	var is_tr := I18nManager.get_locale() == "tr"

	_state = next_state

	match outcome_kind:
		"wrong_move":
			AudioManager.play_guard_warn()
			var fb_tr := String(outcome.get("feedback_tr", ""))
			var fb_en := String(outcome.get("feedback_en", ""))
			var spot: Variant = outcome.get("spotlight", null)
			if spot is Dictionary:
				_override_spotlight = spot
			_show_feedback_localized(func() -> String:
				var fb_text := fb_tr if I18nManager.get_locale() == "tr" else fb_en
				return "%s %s" % [tr("TUTORIAL_WRONG_MOVE_PREFIX"), fb_text]
			, "warn")
			_play_instruction_shake()
			_render_state()
		"advanced":
			_play_action_sfx(action_name)
			_override_spotlight = {}
			_hide_feedback()
			_render_state()
		"completed":
			_override_spotlight = {}
			_hide_feedback()
			_last_completion_summary_tr = String(outcome.get("summary_tr", ""))
			_last_completion_summary_en = String(outcome.get("summary_en", ""))
			TutorialProgressStore.mark_completed(
				_tutorial_id,
				int(outcome.get("mistakes_made", 0)),
				int(outcome.get("hints_used", 0))
			)
			_render_state()


func _play_action_sfx(action_name: String) -> void:
	match action_name:
		"draw_from_stock", "draw_from_discard":
			AudioManager.play_tile_draw()
		"discard":
			AudioManager.play_tile_discard()
		"declare_indicator":
			AudioManager.play_indicator_declare()
		"open_series", "open_pairs", "lay_off":
			AudioManager.play_meld_open()
		"finish_round":
			AudioManager.play_round_win()
		_:
			AudioManager.play_tile_select()


func _build_variant_action(action_name: String, payload: Variant = null) -> Dictionary:
	var table: Dictionary = _state.get("table", {})
	var variant := String(table.get("variant_id", "classic"))
	var inner: Dictionary = {"action": action_name}
	if payload != null:
		inner["payload"] = payload
	return {"variant": variant, "action": inner}


func _on_draw_stock_pressed() -> void:
	_draw_stock_button.release_focus()
	_stock_button.release_focus()
	_submit_tutorial_action(_build_variant_action("draw_from_stock"))


func _on_draw_discard_pressed() -> void:
	_draw_discard_button.release_focus()
	_submit_tutorial_action(_build_variant_action("draw_from_discard"))


func _on_indicator_holder_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		var table: Dictionary = _state.get("table", {})
		if bool(table.get("can_declare_indicator", false)):
			_on_declare_indicator_pressed()


func _on_declare_indicator_pressed() -> void:
	_declare_indicator_button.release_focus()
	_submit_tutorial_action({"variant": "classic", "action": {"action": "declare_indicator"}})


func _on_finish_classic_pressed() -> void:
	_finish_classic_button.release_focus()
	var table: Dictionary = _state.get("table", {})
	var finish_ids: Array = table.get("legal_finish_tile_ids", [])
	var tile_id := _rack_view.get_focused_tile_id()
	if not _array_contains_int(finish_ids, tile_id) and not finish_ids.is_empty():
		tile_id = int(finish_ids[0])
	if tile_id < 0:
		AudioManager.play_guard_warn()
		_show_feedback_localized(func() -> String: return tr("TABLE_BANNER_SELECT_TILE_FIRST"), "warn")
		return
	_submit_tutorial_action({
		"variant": "classic",
		"action": {"action": "finish_round", "payload": {"discard_tile": tile_id}},
	})


func _on_discard_focused_pressed() -> void:
	_discard_button.release_focus()
	var tile_id := _rack_view.get_focused_tile_id()
	if tile_id < 0:
		AudioManager.play_guard_warn()
		_show_feedback_localized(func() -> String: return tr("TABLE_BANNER_SELECT_TILE_FIRST"), "warn")
		return
	_submit_tile_discard_or_finish(tile_id)


func _on_rack_tile_activated(tile_id: int) -> void:
	_submit_tile_discard_or_finish(tile_id)


func _on_tile_dropped_to_discard(tile_id: int) -> void:
	_submit_tile_discard_or_finish(tile_id)


func _submit_tile_discard_or_finish(tile_id: int) -> void:
	var table: Dictionary = _state.get("table", {})
	var variant := String(table.get("variant_id", "classic"))
	if variant == "classic":
		var finish_ids: Array = table.get("legal_finish_tile_ids", [])
		var canonical_action_name := _get_canonical_action_name()
		if _array_contains_int(finish_ids, tile_id) and canonical_action_name == "finish_round":
			_submit_tutorial_action({
				"variant": "classic",
				"action": {"action": "finish_round", "payload": {"discard_tile": tile_id}},
			})
			return
	_submit_tutorial_action(_build_variant_action("discard", tile_id))


func _on_open_series_pressed() -> void:
	_open_series_button.release_focus()
	var groups := _rack_view.collect_contiguous_groups(3)
	var canonical := _get_canonical_action()
	var canonical_inner: Dictionary = canonical.get("action", {})
	if String(canonical_inner.get("action", "")) == "open_series":
		var canonical_payload: Variant = canonical_inner.get("payload", null)
		if canonical_payload is Dictionary and canonical_payload.has("melds"):
			var guided_melds := _normalize_int_groups(canonical_payload["melds"])
			# In guided tutorial steps, use the highlighted melds cleanly unless the learner
			# already separated the exact same number of rack groups with empty-slot gaps.
			if groups.size() != guided_melds.size():
				_submit_tutorial_action({
					"variant": "okey101",
					"action": {"action": "open_series", "payload": {"melds": guided_melds}},
				})
				return
	if groups.is_empty():
		AudioManager.play_guard_warn()
		_show_feedback_localized(func() -> String: return tr("TABLE_101_GROUP_SERIES_HINT"), "warn")
		return
	_submit_tutorial_action({
		"variant": "okey101",
		"action": {"action": "open_series", "payload": {"melds": groups}},
	})


func _on_open_pairs_pressed() -> void:
	_open_pairs_button.release_focus()
	var pairs := _rack_view.collect_contiguous_pairs()
	var canonical := _get_canonical_action()
	var canonical_inner: Dictionary = canonical.get("action", {})
	if String(canonical_inner.get("action", "")) == "open_pairs":
		var canonical_payload: Variant = canonical_inner.get("payload", null)
		if canonical_payload is Dictionary and canonical_payload.has("pairs"):
			var guided_pairs := _normalize_int_groups(canonical_payload["pairs"])
			if pairs.size() != guided_pairs.size():
				_submit_tutorial_action({
					"variant": "okey101",
					"action": {"action": "open_pairs", "payload": {"pairs": guided_pairs}},
				})
				return
	if pairs.is_empty():
		AudioManager.play_guard_warn()
		_show_feedback_localized(func() -> String: return tr("TABLE_101_GROUP_PAIRS_HINT"), "warn")
		return
	_submit_tutorial_action({
		"variant": "okey101",
		"action": {"action": "open_pairs", "payload": {"pairs": pairs}},
	})


func _on_lay_off_pressed() -> void:
	_lay_off_button.release_focus()
	var focused_id := _rack_view.get_focused_tile_id()
	var table: Dictionary = _state.get("table", {})
	var targets_by_tile: Dictionary = table.get("playable_targets_by_tile", {})

	if focused_id >= 0 and targets_by_tile.has(str(focused_id)):
		var list: Array = targets_by_tile[str(focused_id)]
		if not list.is_empty() and list[0] is Dictionary:
			var first: Dictionary = list[0]
			_submit_lay_off(focused_id, int(first.get("meld_id", 0)), String(first.get("placement", "extend_run_high")))
			return

	# Fallback: check if any spotlighted/playable tile has a lay-off target
	for tile_key in targets_by_tile.keys():
		var list: Array = targets_by_tile[tile_key]
		if not list.is_empty() and list[0] is Dictionary:
			var first: Dictionary = list[0]
			_submit_lay_off(int(tile_key), int(first.get("meld_id", 0)), String(first.get("placement", "extend_run_high")))
			return

	AudioManager.play_guard_warn()
	_show_feedback_localized(func() -> String: return tr("TUTORIAL_CLICK_SPOTLIGHT_HINT"), "warn")


func _on_table_meld_clicked(meld_id: int) -> void:
	var table: Dictionary = _state.get("table", {})
	var targets_by_tile: Dictionary = table.get("playable_targets_by_tile", {})
	var focused_id := _rack_view.get_focused_tile_id()

	# 1. Check focused tile first for a legal placement onto `meld_id`.
	if focused_id >= 0 and targets_by_tile.has(str(focused_id)):
		for target in targets_by_tile[str(focused_id)]:
			if target is Dictionary and int(target.get("meld_id", -1)) == meld_id:
				_submit_lay_off(focused_id, meld_id, String(target.get("placement", "extend_run_high")))
				return

	# 2. Check canonical lay-off tile if it targets this meld.
	var canonical_inner: Dictionary = _get_canonical_action().get("action", {})
	if String(canonical_inner.get("action", "")) == "lay_off":
		var cp: Variant = canonical_inner.get("payload", null)
		if cp is Dictionary and int(cp.get("target_meld_id", -1)) == meld_id:
			_submit_lay_off(int(cp.get("tile_id", -1)), meld_id, String(cp.get("placement", "extend_run_high")))
			return

	# 3. Check any rack tile that has a legal target on `meld_id`.
	for tile_key in targets_by_tile.keys():
		for target in targets_by_tile[tile_key]:
			if target is Dictionary and int(target.get("meld_id", -1)) == meld_id:
				_submit_lay_off(int(tile_key), meld_id, String(target.get("placement", "extend_run_high")))
				return

	AudioManager.play_guard_warn()
	_show_feedback_localized(func() -> String: return tr("TUTORIAL_CLICK_SPOTLIGHT_HINT"), "warn")


func _submit_lay_off(tile_id: int, meld_id: int, placement: String) -> void:
	if tile_id < 0 or meld_id < 0:
		return
	_submit_tutorial_action({
		"variant": "okey101",
		"action": {
			"action": "lay_off",
			"payload": {
				"tile_id": tile_id,
				"target_meld_id": meld_id,
				"placement": placement,
			},
		},
	})


func _on_rack_tile_move_requested(from_row: int, from_col: int, to_row: int, to_col: int) -> void:
	if _bridge == null:
		return
	var raw := String(_bridge.call("move_tutorial_rack_tile_json", from_row, from_col, to_row, to_col))
	var parsed := _parse_json_dict(raw)
	if bool(parsed.get("ok", false)):
		_state = parsed
		_render_state()


func _on_sort_runs_pressed() -> void:
	_sort_runs_button.release_focus()
	if _bridge == null:
		return
	var raw := String(_bridge.call("sort_tutorial_rack_json", "runs"))
	var parsed := _parse_json_dict(raw)
	if bool(parsed.get("ok", false)):
		AudioManager.play_tile_sort()
		_state = parsed
		_render_state()


func _on_sort_sets_pressed() -> void:
	_sort_sets_button.release_focus()
	if _bridge == null:
		return
	var raw := String(_bridge.call("sort_tutorial_rack_json", "sets"))
	var parsed := _parse_json_dict(raw)
	if bool(parsed.get("ok", false)):
		AudioManager.play_tile_sort()
		_state = parsed
		_render_state()


func _on_tutorial_hint_pressed() -> void:
	_tutorial_hint_button.release_focus()
	if _bridge == null:
		return
	var raw := String(_bridge.call("request_tutorial_hint_json"))
	var parsed := _parse_json_dict(raw)
	if not bool(parsed.get("ok", false)):
		AudioManager.play_guard_warn()
		_show_feedback(String(parsed.get("error", "")), "warn")
		return

	AudioManager.play_tile_select()
	var hint: Dictionary = parsed.get("hint", {})
	var progress: Dictionary = parsed.get("progress", {})
	if not progress.is_empty():
		_state["progress"] = progress
		_stats_label.text = tr("TUTORIAL_STATS_FORMAT") % [
			int(progress.get("mistakes_made", 0)),
			int(progress.get("hints_used", 0)),
		]

	var spot: Variant = hint.get("spotlight", null)
	if spot is Dictionary:
		_override_spotlight = spot
		var spot_tile_ids := _extract_spotlight_tile_ids(spot)
		_rack_view.set_spotlight_tiles(spot_tile_ids)
		if not spot_tile_ids.is_empty():
			_rack_view.focus_tile_by_id(int(spot_tile_ids[0]))
		call_deferred("_refresh_spotlight")

	var hint_tr := String(hint.get("hint_tr", ""))
	var hint_en := String(hint.get("hint_en", ""))
	var ai_hint: Variant = hint.get("ai_hint", null)
	var ai_tr := String(ai_hint.get("summary_tr", "")) if ai_hint is Dictionary else ""
	var ai_en := String(ai_hint.get("summary_en", "")) if ai_hint is Dictionary else ""
	_show_feedback_localized(func() -> String:
		var use_tr := I18nManager.get_locale() == "tr"
		var body := hint_tr if use_tr else hint_en
		var ai_text := ai_tr if use_tr else ai_en
		if not ai_text.strip_edges().is_empty():
			body = "%s\n%s %s" % [body, tr("TUTORIAL_AI_NOTE_PREFIX"), ai_text]
		return "%s %s" % [tr("TUTORIAL_HINT_PREFIX"), body]
	, "ok")


func _on_reset_pressed() -> void:
	AudioManager.play_tile_select()
	_reset_button.release_focus()
	if _bridge == null:
		return
	_override_spotlight = {}
	_last_completion_summary_tr = ""
	_last_completion_summary_en = ""
	_completion_celebration_shown = false
	_win_celebration.call("hide_silent")
	_hide_feedback()
	var raw := String(_bridge.call("reset_tutorial_json"))
	var parsed := _parse_json_dict(raw)
	if bool(parsed.get("ok", false)):
		_state = parsed
		_render_state()


func _on_back_to_list_pressed() -> void:
	AudioManager.play_tile_select()
	get_tree().change_scene_to_file(TUTORIAL_MENU_SCENE_PATH)


func _on_next_tutorial_pressed() -> void:
	AudioManager.play_tile_select()
	var next_id := _find_next_tutorial_id()
	if not next_id.is_empty():
		_start_tutorial(next_id)
	else:
		_on_back_to_list_pressed()


func _present_completion_celebration(desc: Dictionary, progress: Dictionary) -> void:
	AudioManager.play_round_win()
	var title_tr := String(desc.get("title_tr", _tutorial_id))
	var title_en := String(desc.get("title_en", _tutorial_id))
	var summary_tr := _last_completion_summary_tr if not _last_completion_summary_tr.is_empty() else String(desc.get("summary_tr", title_tr))
	var summary_en := _last_completion_summary_en if not _last_completion_summary_en.is_empty() else String(desc.get("summary_en", title_en))
	var mistakes := int(progress.get("mistakes_made", 0))
	var hints_used := int(progress.get("hints_used", 0))
	var has_next := not _find_next_tutorial_id().is_empty()
	_win_celebration.call(
		"present_tutorial_complete",
		title_tr,
		title_en,
		summary_tr,
		summary_en,
		mistakes,
		hints_used,
		has_next,
		PortraitCatalog.get_player_portrait_id()
	)


func _find_next_tutorial_id() -> String:
	var idx := _ordered_tutorial_ids.find(_tutorial_id)
	if idx >= 0 and idx + 1 < _ordered_tutorial_ids.size():
		return _ordered_tutorial_ids[idx + 1]
	return ""


func _get_canonical_action() -> Dictionary:
	var step: Variant = _state.get("current_step", null)
	if step is Dictionary and step.get("canonical_action", null) is Dictionary:
		return step["canonical_action"]
	return {}


func _get_canonical_action_name() -> String:
	var canonical := _get_canonical_action()
	var inner: Variant = canonical.get("action", null)
	if inner is Dictionary:
		return String(inner.get("action", ""))
	return ""


func _get_canonical_tile_id() -> int:
	var canonical := _get_canonical_action()
	var inner: Variant = canonical.get("action", null)
	if not (inner is Dictionary):
		return -1
	var payload: Variant = inner.get("payload", null)
	if payload is int or payload is float:
		return int(payload)
	if payload is Dictionary:
		if payload.has("discard_tile"):
			return int(payload["discard_tile"])
		if payload.has("tile_id"):
			return int(payload["tile_id"])
	return -1


func _show_feedback_localized(builder: Callable, tone: String = "info") -> void:
	_feedback_builder = builder
	_feedback_tone = tone
	_apply_feedback_visual(String(builder.call()), tone)


func _refresh_feedback_text() -> void:
	if _feedback_panel.visible and _feedback_builder.is_valid():
		_apply_feedback_visual(String(_feedback_builder.call()), _feedback_tone)


func _show_feedback(message: String, tone: String = "info") -> void:
	_feedback_builder = Callable()
	_feedback_tone = tone
	_apply_feedback_visual(message, tone)


func _apply_feedback_visual(message: String, tone: String = "info") -> void:
	_feedback_label.text = message
	_feedback_panel.visible = true
	var border := ThemeManager.COLOR_UI_BORDER
	var text_col := ThemeManager.COLOR_TEXT_PRIMARY
	match tone:
		"ok":
			border = ThemeManager.COLOR_STATUS_OK
			text_col = ThemeManager.COLOR_STATUS_OK
		"warn":
			border = ThemeManager.COLOR_STATUS_WARN
			text_col = ThemeManager.COLOR_STATUS_WARN
		"danger":
			border = ThemeManager.COLOR_STATUS_DANGER
			text_col = ThemeManager.COLOR_STATUS_DANGER
	_feedback_panel.add_theme_stylebox_override(
		"panel",
		ThemeManager.create_badge_stylebox(ThemeManager.COLOR_UI_BASE, border)
	)
	_feedback_label.add_theme_color_override("font_color", text_col)
	call_deferred("_refresh_spotlight")


func _hide_feedback() -> void:
	_feedback_builder = Callable()
	_feedback_panel.visible = false
	_feedback_label.text = ""
	call_deferred("_refresh_spotlight")


func _play_instruction_shake() -> void:
	if ThemeManager.is_reduced_motion():
		return
	var base_x := _instruction_panel.position.x
	var tween := create_tween()
	tween.tween_property(_instruction_panel, "position:x", base_x - 8.0, 0.04)
	tween.tween_property(_instruction_panel, "position:x", base_x + 8.0, 0.04)
	tween.tween_property(_instruction_panel, "position:x", base_x - 5.0, 0.04)
	tween.tween_property(_instruction_panel, "position:x", base_x, 0.04)


func _format_seat_meta(seat_data: Dictionary, is_101: bool) -> String:
	var tiles := int(seat_data.get("tile_count", 0))
	if is_101:
		var open_tag := tr("SEAT_OPENED_TAG") if bool(seat_data.get("has_opened", false)) else tr("SEAT_UNOPENED_TAG")
		return "%d %s • %s" % [tiles, tr("CORE_TILES_UNIT"), open_tag]
	return "%d %s" % [tiles, tr("CORE_TILES_UNIT")]


func _format_face(face: Dictionary) -> String:
	var color_key := String(face.get("color", ""))
	var number := int(face.get("number", 0))
	var color_label := tr(String(COLOR_LABEL_KEYS.get(color_key, color_key)))
	if ThemeManager.is_colorblind_mode():
		return "%s %s %d" % [ThemeManager.get_tile_symbol(color_key), color_label, number]
	return "%s %d" % [color_label, number]


func _array_contains_int(arr: Array, target: int) -> bool:
	for item in arr:
		if (item is int or item is float) and int(item) == target:
			return true
	return false


func _normalize_int_groups(raw_groups: Variant) -> Array:
	var out: Array = []
	if not (raw_groups is Array):
		return out
	for group in raw_groups:
		if group is Array:
			var ints: Array = []
			for item in group:
				ints.append(int(item))
			out.append(ints)
	return out


func _parse_json_dict(raw: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(raw)
	return parsed if parsed is Dictionary else {"ok": false, "error": "Invalid JSON response"}
