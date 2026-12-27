extends Control
## 2D Okey Game Table controller for Klasik Okey and 101 Okey (Katlamasız/Katlamalı),
## Solo 4p & 2v2 Ortili partnership tables, Single-Player offline 3-tier AI (`libreokey-ai`),
## Hotseat local pass-and-play (1..=4 humans + AI fill + Privacy Curtain & optional PIN),
## CC0 seat portraits, AudioManager SFX, 2D WinCelebration overlay,
## live AI move hints (`[H]`), keyboard navigation, and configurable 101 `işler taş` move guard.

const BRIDGE_CLASS_NAME := &"LibreOkeyBridge"
const MAIN_SCENE_PATH := "res://scenes/main.tscn"
const ONLINE_LOBBY_SCENE_PATH := "res://scenes/online_lobby.tscn"

const SEATS_CCW: PackedStringArray = ["south", "east", "north", "west"]
const TELEMETRY_FLUSH_MOVE_THRESHOLD := 4
const POINTER_SAMPLE_INTERVAL_MS := 8
const POINTER_STROKE_GAP_MS := 350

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

const AI_DIFF_KEYS: Dictionary = {
	"easy": "AI_DIFFICULTY_EASY",
	"medium": "AI_DIFFICULTY_MEDIUM",
	"hard": "AI_DIFFICULTY_HARD",
}

@onready var _top_bar_panel: PanelContainer = %TopBarPanel
@onready var _back_to_menu_button: Button = %BackToMenuButton
@onready var _table_mode_label: Label = %TableModeLabel
@onready var _turn_status_label: Label = %TurnStatusLabel
@onready var _online_timer_badge: PanelContainer = %OnlineTimerBadge
@onready var _online_timer_label: Label = %OnlineTimerLabel
@onready var _online_ping_label: Label = %OnlinePingLabel
@onready var _hide_hand_button: Button = %HideHandButton
@onready var _new_round_button: Button = %NewRoundButton
@onready var _table_settings_button: Button = %TableSettingsButton

@onready var _table_settings_overlay: Control = %TableSettingsOverlay
@onready var _table_settings_shade: ColorRect = %TableSettingsShade
@onready var _table_settings_title_label: Label = %TableSettingsTitleLabel
@onready var _table_settings_close_button: Button = %TableSettingsCloseButton
@onready var _guard_mode_row: HBoxContainer = %GuardModeRow
@onready var _guard_mode_label: Label = %GuardModeLabel
@onready var _guard_mode_option: OptionButton = %GuardModeOption
@onready var _audio_mute_button: Button = %AudioMuteButton
@onready var _shortcut_hints_toggle: CheckButton = %ShortcutHintsToggle
@onready var _colorblind_toggle: CheckButton = %ColorblindToggle
@onready var _lang_toggle_button: Button = %LangToggleButton

@onready var _confirm_modal_backdrop: Control = %ConfirmModalBackdrop
@onready var _confirm_modal_shade: ColorRect = %ConfirmModalShade
@onready var _confirm_modal_title_label: Label = %ConfirmModalTitleLabel
@onready var _confirm_modal_body_label: Label = %ConfirmModalBodyLabel
@onready var _confirm_cancel_button: Button = %ConfirmCancelButton
@onready var _confirm_action_button: Button = %ConfirmActionButton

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

@onready var _hint_banner_panel: PanelContainer = %HintBannerPanel
@onready var _hint_title_label: Label = %HintTitleLabel
@onready var _hint_summary_label: Label = %HintSummaryLabel
@onready var _hint_confidence_label: Label = %HintConfidenceLabel
@onready var _hint_close_button: Button = %HintCloseButton

@onready var _status_banner_panel: PanelContainer = %StatusBannerPanel
@onready var _status_banner_label: Label = %StatusBannerLabel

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
@onready var _hint_button: Button = %HintButton
@onready var _shortcuts_help_button: Button = %ShortcutsHelpButton

@onready var _rack_view: RackView = %RackView
@onready var _south_portrait_frame: PanelContainer = %SouthPortraitFrame
@onready var _south_portrait_texture: TextureRect = %SouthPortraitTexture
@onready var _south_seat_label: Label = %SouthSeatLabel
@onready var _south_team_badge: PanelContainer = %SouthTeamBadge
@onready var _south_team_badge_label: Label = %SouthTeamBadgeLabel
@onready var _south_stats_label: Label = %SouthStatsLabel
@onready var _focused_tile_info_label: Label = %FocusedTileInfoLabel
@onready var _quick_chat_toggle_button: Button = %QuickChatToggleButton

@onready var _guard_modal_backdrop: Control = %GuardModalBackdrop
@onready var _guard_modal_title_label: Label = %GuardModalTitleLabel
@onready var _guard_modal_body_label: Label = %GuardModalBodyLabel
@onready var _guard_modal_penalty_label: Label = %GuardModalPenaltyLabel
@onready var _guard_cancel_button: Button = %GuardCancelButton
@onready var _guard_force_discard_button: Button = %GuardForceDiscardButton

@onready var _shortcuts_overlay: Control = %ShortcutsOverlay
@onready var _hotseat_curtain: Control = %HotseatCurtain
@onready var _win_celebration: Control = %WinCelebration
@onready var _reconnect_banner_panel: PanelContainer = %ReconnectBannerPanel
@onready var _reconnect_banner_label: Label = %ReconnectBannerLabel

@onready var _north_rarest_badge: PanelContainer = %NorthRarestBadge
@onready var _north_rarest_badge_label: Label = %NorthRarestBadgeLabel
@onready var _north_conn_badge: PanelContainer = %NorthConnBadge
@onready var _north_conn_badge_label: Label = %NorthConnBadgeLabel
@onready var _north_chat_bubble: PanelContainer = %NorthChatBubble
@onready var _north_chat_bubble_label: Label = %NorthChatBubbleLabel

@onready var _west_rarest_badge: PanelContainer = %WestRarestBadge
@onready var _west_rarest_badge_label: Label = %WestRarestBadgeLabel
@onready var _west_conn_badge: PanelContainer = %WestConnBadge
@onready var _west_conn_badge_label: Label = %WestConnBadgeLabel
@onready var _west_chat_bubble: PanelContainer = %WestChatBubble
@onready var _west_chat_bubble_label: Label = %WestChatBubbleLabel

@onready var _east_rarest_badge: PanelContainer = %EastRarestBadge
@onready var _east_rarest_badge_label: Label = %EastRarestBadgeLabel
@onready var _east_conn_badge: PanelContainer = %EastConnBadge
@onready var _east_conn_badge_label: Label = %EastConnBadgeLabel
@onready var _east_chat_bubble: PanelContainer = %EastChatBubble
@onready var _east_chat_bubble_label: Label = %EastChatBubbleLabel

@onready var _south_rarest_badge: PanelContainer = %SouthRarestBadge
@onready var _south_rarest_badge_label: Label = %SouthRarestBadgeLabel
@onready var _south_conn_badge: PanelContainer = %SouthConnBadge
@onready var _south_conn_badge_label: Label = %SouthConnBadgeLabel
@onready var _south_chat_bubble: PanelContainer = %SouthChatBubble
@onready var _south_chat_bubble_label: Label = %SouthChatBubbleLabel

@onready var _quick_chat_panel: PanelContainer = %QuickChatPanel
@onready var _achievement_toast_panel: PanelContainer = %AchievementToastPanel
@onready var _achievement_toast_title_label: Label = %AchievementToastTitleLabel
@onready var _achievement_toast_body_label: Label = %AchievementToastBodyLabel

@onready var _opponent_step_timer: Timer = %OpponentStepTimer

var _bridge: RefCounted = null
var _snapshot: Dictionary = {}
var _session_kind: String = ShortcutManager.SESSION_KIND_SINGLE_PLAYER


class MeldDropCard extends PanelContainer:
	signal tile_dropped(tile_id: int, meld_id: int)

	var meld_id: int = -1
	var guard_highlighted: bool = false
	var playable_target: bool = false
	var _drop_hover: bool = false

	func _init(p_meld_id: int, p_guard_highlighted: bool, p_playable_target: bool) -> void:
		meld_id = p_meld_id
		guard_highlighted = p_guard_highlighted
		playable_target = p_playable_target
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_exited.connect(_on_mouse_exited)
		_apply_style()

	func _apply_style() -> void:
		var highlight := _drop_hover or guard_highlighted or playable_target
		var accent := ThemeManager.COLOR_STATUS_OK
		if _drop_hover:
			accent = ThemeManager.COLOR_STATUS_OK
		elif guard_highlighted:
			accent = ThemeManager.COLOR_STATUS_WARN
		var style := ThemeManager.create_meld_card_stylebox(highlight, accent)
		if _drop_hover:
			style.set_border_width_all(3)
		add_theme_stylebox_override("panel", style)

	func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
		var ok := data is Dictionary and String(data.get("type", "")) == "okey_tile"
		if _drop_hover != ok:
			_drop_hover = ok
			_apply_style()
		return ok

	func _drop_data(_at_position: Vector2, data: Variant) -> void:
		_drop_hover = false
		_apply_style()
		if not (data is Dictionary):
			return
		var dropped_id := int(data.get("tile_id", -1))
		if dropped_id >= 0:
			tile_dropped.emit(dropped_id, meld_id)

	func _on_mouse_exited() -> void:
		if _drop_hover:
			_drop_hover = false
			_apply_style()

	func _notification(what: int) -> void:
		if what == NOTIFICATION_DRAG_END and _drop_hover:
			_drop_hover = false
			_apply_style()
var _variant_id: String = "classic"
var _play_mode: String = "solo"
var _folding_mode: String = "non_folding"
var _ai_difficulty: String = ShortcutManager.AI_DIFFICULTY_MEDIUM
var _hotseat_config: Dictionary = {}
var _seed: int = 2026
var _seat_portraits: Dictionary = {}
var _round_celebration_shown: bool = false

var _pending_guard_tile_id: int = -1
var _pending_confirm_action: String = ""
var _highlighted_meld_ids: Dictionary = {}
var _focused_guard_report: Dictionary = {}
var _recommended_tile_id: int = -1
var _last_hint_data: Dictionary = {}
var _banner_tone: String = "info"
var _banner_builder: Callable = Callable()
var _chat_bubble_timers: Dictionary = {"top": 0.0, "left": 0.0, "right": 0.0, "bottom": 0.0}
var _achievement_toast_timer: float = 0.0
var _online_turn_deadline_ms: int = 0
var _last_displayed_timer_sec: int = -1
var _last_displayed_timer_tier: String = ""
var _last_displayed_rtt_ms: int = -2
var _telemetry_online_active: bool = false
var _telemetry_configured_table_id: String = ""
var _telemetry_turn_started_ms: int = 0
var _telemetry_last_turn_key: String = ""
var _last_pointer_sample_ms: int = 0


func _ready() -> void:
	_session_kind = ShortcutManager.pending_session_kind
	_variant_id = ShortcutManager.pending_variant_id
	_play_mode = ShortcutManager.pending_play_mode
	_folding_mode = ShortcutManager.pending_folding_mode
	_ai_difficulty = ShortcutManager.pending_ai_difficulty
	_hotseat_config = ShortcutManager.pending_hotseat_config.duplicate(true)
	_seed = ShortcutManager.pending_seed

	_apply_static_styles()
	_populate_guard_mode_options()
	_connect_signals()
	_initialize_bridge()
	_sync_settings_controls()
	_refresh_localized_labels()
	_start_new_session()


func _is_online_mode() -> bool:
	return _session_kind == ShortcutManager.SESSION_KIND_ONLINE


func _exit_tree() -> void:
	_reset_telemetry_offline(true)


func _process(delta: float) -> void:
	for slot in ["top", "left", "right", "bottom"]:
		var remaining := float(_chat_bubble_timers.get(slot, 0.0))
		if remaining > 0.0:
			remaining -= delta
			_chat_bubble_timers[slot] = maxf(0.0, remaining)
			if remaining <= 0.0:
				_set_slot_chat_bubble_visible(slot, false)
	if not _is_online_mode():
		return
	_update_online_timer_and_ping()
	if _achievement_toast_timer > 0.0:
		_achievement_toast_timer -= delta
		if _achievement_toast_timer <= 0.0:
			_hide_achievement_toast()


func _apply_static_styles() -> void:
	var top_style := ThemeManager.create_badge_stylebox(ThemeManager.COLOR_UI_PANEL, ThemeManager.COLOR_UI_BORDER)
	top_style.content_margin_left = 8.0
	top_style.content_margin_right = 8.0
	top_style.content_margin_top = 4.0
	top_style.content_margin_bottom = 4.0
	_top_bar_panel.add_theme_stylebox_override("panel", top_style)
	var table_style := ThemeManager.create_table_stylebox()
	table_style.content_margin_top = 8.0
	table_style.content_margin_bottom = 8.0
	_felt_table_panel.add_theme_stylebox_override("panel", table_style)
	_north_partner_badge.add_theme_stylebox_override(
		"panel",
		ThemeManager.create_badge_stylebox(ThemeManager.COLOR_PARTNER_BADGE, ThemeManager.COLOR_STATUS_OK)
	)
	_south_team_badge.add_theme_stylebox_override(
		"panel",
		ThemeManager.create_badge_stylebox(ThemeManager.COLOR_PARTNER_BADGE, ThemeManager.COLOR_STATUS_OK)
	)
	_hint_banner_panel.add_theme_stylebox_override(
		"panel",
		ThemeManager.create_badge_stylebox(ThemeManager.COLOR_UI_BASE, ThemeManager.COLOR_STATUS_OK)
	)
	_hint_title_label.add_theme_color_override("font_color", ThemeManager.COLOR_STATUS_OK)
	_hint_summary_label.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_PRIMARY)
	_hint_confidence_label.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_MUTED)
	_status_banner_panel.add_theme_stylebox_override(
		"panel",
		ThemeManager.create_badge_stylebox(ThemeManager.COLOR_UI_PANEL, ThemeManager.COLOR_UI_BORDER)
	)
	_table_melds_section.add_theme_stylebox_override(
		"panel",
		ThemeManager.create_discard_zone_stylebox(false)
	)
	_north_meta_label.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_MUTED)
	_west_meta_label.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_MUTED)
	_east_meta_label.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_MUTED)
	_real_okey_info_label.add_theme_color_override("font_color", ThemeManager.COLOR_TILE_IVORY)
	_table_melds_threshold_label.add_theme_color_override("font_color", ThemeManager.COLOR_STATUS_WARN)
	_table_melds_empty_label.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_MUTED)
	_guard_modal_title_label.add_theme_color_override("font_color", ThemeManager.COLOR_STATUS_WARN)
	_guard_modal_penalty_label.add_theme_color_override("font_color", ThemeManager.COLOR_STATUS_DANGER)
	_confirm_modal_title_label.add_theme_color_override("font_color", ThemeManager.COLOR_STATUS_WARN)
	_table_settings_title_label.add_theme_color_override("font_color", ThemeManager.COLOR_TILE_IVORY)
	_online_timer_badge.add_theme_stylebox_override(
		"panel",
		ThemeManager.create_badge_stylebox(ThemeManager.COLOR_UI_BASE, ThemeManager.COLOR_UI_BORDER)
	)
	_online_timer_label.add_theme_color_override("font_color", ThemeManager.COLOR_TILE_IVORY)
	_online_ping_label.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_MUTED)
	_reconnect_banner_panel.add_theme_stylebox_override(
		"panel",
		ThemeManager.create_badge_stylebox(ThemeManager.COLOR_UI_BASE, ThemeManager.COLOR_STATUS_WARN)
	)
	_reconnect_banner_label.add_theme_color_override("font_color", ThemeManager.COLOR_STATUS_WARN)
	_achievement_toast_panel.add_theme_stylebox_override(
		"panel",
		ThemeManager.create_badge_stylebox(ThemeManager.COLOR_TABLE_FELT_DEEP, ThemeManager.COLOR_STATUS_WARN)
	)
	_achievement_toast_title_label.add_theme_color_override("font_color", ThemeManager.COLOR_STATUS_WARN)
	_achievement_toast_body_label.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_PRIMARY)
	for bubble in [_north_chat_bubble, _west_chat_bubble, _east_chat_bubble, _south_chat_bubble]:
		bubble.add_theme_stylebox_override(
			"panel",
			ThemeManager.create_badge_stylebox(ThemeManager.COLOR_UI_PANEL, ThemeManager.COLOR_TILE_IVORY)
		)


func _connect_signals() -> void:
	_back_to_menu_button.pressed.connect(_on_back_to_menu_pressed)
	_hide_hand_button.pressed.connect(_on_hide_hand_pressed)
	_new_round_button.pressed.connect(_on_new_round_pressed)
	_table_settings_button.pressed.connect(_on_table_settings_button_pressed)
	_table_settings_close_button.pressed.connect(_close_table_settings_overlay)
	_table_settings_shade.gui_input.connect(_on_table_settings_shade_gui_input)
	_confirm_cancel_button.pressed.connect(_on_confirm_cancel_pressed)
	_confirm_action_button.pressed.connect(_on_confirm_action_pressed)
	_confirm_modal_shade.gui_input.connect(_on_confirm_modal_shade_gui_input)
	_quick_chat_toggle_button.pressed.connect(_on_quick_chat_toggle_pressed)
	_quick_chat_panel.connect("closed", _on_quick_chat_closed)
	_audio_mute_button.toggled.connect(func(muted: bool) -> void:
		AudioManager.set_muted(muted)
		_audio_mute_button.release_focus()
	)
	_lang_toggle_button.pressed.connect(func() -> void:
		AudioManager.play_tile_select()
		I18nManager.toggle_locale()
		_lang_toggle_button.release_focus()
	)
	_colorblind_toggle.toggled.connect(func(enabled: bool) -> void:
		ThemeManager.set_colorblind_mode(enabled)
		_colorblind_toggle.release_focus()
	)
	_shortcut_hints_toggle.toggled.connect(func(enabled: bool) -> void:
		ShortcutManager.set_shortcut_hints_enabled(enabled)
		_shortcut_hints_toggle.release_focus()
	)
	_guard_mode_option.item_selected.connect(func(idx: int) -> void:
		ShortcutManager.set_guard_mode(ShortcutManager.guard_mode_from_index(idx))
		_guard_mode_option.release_focus()
	)

	_stock_button.pressed.connect(_on_draw_stock_pressed)
	_west_discard_zone.discard_draw_clicked.connect(_on_draw_discard_pressed)
	_south_discard_zone.tile_dropped.connect(_on_tile_dropped_to_discard)
	_hint_close_button.pressed.connect(_clear_hint_banner)

	_draw_stock_button.pressed.connect(_on_draw_stock_pressed)
	_draw_discard_button.pressed.connect(_on_draw_discard_pressed)
	_discard_button.pressed.connect(_on_discard_focused_pressed)
	_declare_indicator_button.pressed.connect(_on_declare_indicator_pressed)
	_finish_classic_button.pressed.connect(_on_finish_classic_pressed)
	_open_series_button.pressed.connect(_on_open_series_pressed)
	_open_pairs_button.pressed.connect(_on_open_pairs_pressed)
	_lay_off_button.pressed.connect(_on_lay_off_focused_pressed)
	_sort_runs_button.pressed.connect(_on_sort_runs_pressed)
	_sort_sets_button.pressed.connect(_on_sort_sets_pressed)
	_hint_button.pressed.connect(_on_hint_pressed)
	_shortcuts_help_button.pressed.connect(_on_shortcuts_help_pressed)

	_rack_view.tile_move_requested.connect(_on_rack_tile_move_requested)
	_rack_view.tile_activated.connect(_on_rack_tile_activated)
	_rack_view.focus_changed.connect(_on_rack_focus_changed)

	_guard_cancel_button.pressed.connect(_on_guard_cancel_pressed)
	_guard_force_discard_button.pressed.connect(_on_guard_force_discard_pressed)
	_hotseat_curtain.connect("unlock_requested", _on_hotseat_curtain_unlock_requested)
	_win_celebration.connect("play_again_requested", _execute_new_round)
	_win_celebration.connect("main_menu_requested", _execute_leave_table)
	_opponent_step_timer.timeout.connect(_on_opponent_step_timeout)

	ThemeManager.theme_changed.connect(func(_enabled: bool) -> void:
		_sync_settings_controls()
		_rack_view.refresh_theme()
		_render_snapshot()
	)
	AudioManager.audio_settings_changed.connect(func(_vol: float, _muted: bool) -> void:
		_sync_settings_controls()
		_refresh_audio_mute_label()
	)
	I18nManager.locale_changed.connect(func(_locale: String) -> void:
		_populate_guard_mode_options()
		_sync_settings_controls()
		_refresh_localized_labels()
		_refresh_confirm_modal_texts()
		_refresh_hint_banner_text()
		_refresh_banner_text()
		_update_online_timer_and_ping(true)
		_render_snapshot()
	)
	ShortcutManager.shortcut_hints_changed.connect(func(_visible: bool) -> void:
		_sync_settings_controls()
		_refresh_localized_labels()
		_render_snapshot()
	)
	ShortcutManager.guard_mode_changed.connect(func(_mode: String) -> void:
		_sync_settings_controls()
		_refresh_focused_tile_info()
	)
	if _is_online_mode():
		OnlineClient.match_state_synced.connect(_on_online_match_state_synced)
		OnlineClient.reconnected.connect(_on_online_reconnected)
		OnlineClient.table_updated.connect(_on_online_table_updated)
		OnlineClient.player_connection_changed.connect(_on_online_player_connection_changed)
		OnlineClient.quick_chat_received.connect(_on_online_quick_chat_received)
		OnlineClient.chat_cooldown_updated.connect(_on_online_chat_cooldown_updated)
		OnlineClient.achievements_unlocked.connect(_on_online_achievements_unlocked)
		OnlineClient.connection_state_changed.connect(_on_online_connection_state_changed)
		OnlineClient.protocol_error.connect(_on_online_protocol_error)
		OnlineClient.table_left.connect(_on_online_table_left)


func _initialize_bridge() -> void:
	if ClassDB.class_exists(BRIDGE_CLASS_NAME):
		var instance: Variant = ClassDB.instantiate(BRIDGE_CLASS_NAME)
		if instance is RefCounted:
			_bridge = instance


func _populate_guard_mode_options() -> void:
	_guard_mode_option.clear()
	_guard_mode_option.add_item(tr("GUARD_MODE_WARN"), 0)
	_guard_mode_option.add_item(tr("GUARD_MODE_BLOCK"), 1)
	_guard_mode_option.add_item(tr("GUARD_MODE_OFF"), 2)
	_guard_mode_option.select(ShortcutManager.guard_mode_index())


func _sync_settings_controls() -> void:
	_audio_mute_button.set_pressed_no_signal(AudioManager.is_muted())
	_colorblind_toggle.set_pressed_no_signal(ThemeManager.is_colorblind_mode())
	_shortcut_hints_toggle.set_pressed_no_signal(ShortcutManager.is_shortcut_hints_enabled())
	_guard_mode_option.select(ShortcutManager.guard_mode_index())
	var is_101 := _variant_id == "okey101"
	_guard_mode_row.visible = is_101
	_guard_mode_label.visible = is_101
	_guard_mode_option.visible = is_101


func _refresh_audio_mute_label() -> void:
	_audio_mute_button.text = tr("AUDIO_MUTE_ON") if AudioManager.is_muted() else tr("AUDIO_MUTE_OFF")


func _refresh_localized_labels() -> void:
	_back_to_menu_button.text = "← %s" % tr("ACTION_BACK_TO_MENU")
	_hide_hand_button.text = tr("ACTION_HIDE_HAND")
	_guard_mode_label.text = "%s:" % tr("SETTING_101_GUARD_MODE")
	_refresh_audio_mute_label()
	_shortcut_hints_toggle.text = tr("SETTING_SHORTCUT_HINTS_SHORT")
	_colorblind_toggle.text = tr("SETTING_COLORBLIND_SHORT")
	_lang_toggle_button.text = I18nManager.get_locale().to_upper()
	_new_round_button.text = tr("ACTION_NEW_ROUND")
	_table_settings_button.text = tr("ACTION_SETTINGS")
	_table_settings_title_label.text = tr("TABLE_SETTINGS_TITLE")
	ShortcutManager.apply_shortcut_badge(_table_settings_close_button, tr("ACTION_CLOSE"), "Esc")

	_north_partner_badge_label.text = tr("BADGE_PARTNER_2V2")
	_south_team_badge_label.text = tr("BADGE_TEAM_A")
	_indicator_caption_label.text = tr("TILE_INDICATOR")
	_table_melds_header_label.text = tr("TABLE_101_MELDS_HEADER")
	_table_melds_empty_label.text = tr("TABLE_101_MELDS_EMPTY")
	_hint_title_label.text = "%s:" % tr("HINT_BANNER_TITLE")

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
	ShortcutManager.apply_shortcut_badge(_hint_button, tr("ACTION_HINT"), "H")
	ShortcutManager.apply_shortcut_badge(_shortcuts_help_button, tr("ACTION_SHORTCUTS"), "?")
	_refresh_quick_chat_toggle_label()

	_guard_modal_title_label.text = tr("GUARD_MODAL_TITLE")
	_guard_cancel_button.text = tr("ACTION_CANCEL")
	_guard_force_discard_button.text = tr("ACTION_DISCARD_ANYWAY")
	_confirm_cancel_button.text = tr("ACTION_CANCEL")


func _resolve_seat_portraits() -> Dictionary:
	var overrides: Dictionary = {}
	if _session_kind == ShortcutManager.SESSION_KIND_HOTSEAT and not _hotseat_config.is_empty():
		var cfg_map: Variant = _hotseat_config.get("seat_portraits", null)
		if cfg_map is Dictionary:
			for seat_key in cfg_map.keys():
				overrides[String(seat_key)] = String(cfg_map[seat_key])
		var seats_cfg: Variant = _hotseat_config.get("seats", null)
		if seats_cfg is Array:
			for entry in seats_cfg:
				if entry is Dictionary and entry.has("seat") and entry.has("portrait_id"):
					var sk := String(entry["seat"])
					var pid := String(entry["portrait_id"]).strip_edges()
					if not pid.is_empty():
						overrides[sk] = pid
	return PortraitCatalog.assign_seat_portraits(
		PortraitCatalog.get_player_portrait_id(),
		overrides,
		_seed
	)


func _start_new_session() -> void:
	_opponent_step_timer.stop()
	_highlighted_meld_ids.clear()
	_recommended_tile_id = -1
	_pending_guard_tile_id = -1
	_pending_confirm_action = ""
	_round_celebration_shown = false
	_online_turn_deadline_ms = 0
	_last_displayed_timer_sec = -1
	_last_displayed_timer_tier = ""
	_last_displayed_rtt_ms = -2
	_guard_modal_backdrop.visible = false
	_confirm_modal_backdrop.visible = false
	_table_settings_overlay.visible = false
	_rack_view.clear_newly_drawn_tile()
	for slot in ["top", "left", "right", "bottom"]:
		_chat_bubble_timers[slot] = 0.0
		_set_slot_chat_bubble_visible(slot, false)
	_clear_hint_banner()
	_hotseat_curtain.call("hide_curtain")
	_win_celebration.call("hide_silent")
	_seat_portraits = _resolve_seat_portraits()

	if _bridge == null:
		_set_banner_localized(func() -> String: return tr("CORE_FALLBACK_HINT"), "warn")
		_update_action_button_states()
		return

	if _is_online_mode():
		_quick_chat_toggle_button.visible = true
		_quick_chat_toggle_button.set_pressed_no_signal(false)
		_quick_chat_panel.call("set_expanded", false)
		_refresh_quick_chat_toggle_label()
		_new_round_button.visible = false
		_sync_from_online_client()
		_update_online_reconnect_banner()
		_update_online_timer_and_ping(true)
		return

	# Offline single-player & hotseat MUST stay strictly in TelemetryMode::Offline (zero telemetry).
	_reset_telemetry_offline(false)
	_quick_chat_toggle_button.visible = false
	_quick_chat_panel.visible = false
	_online_timer_badge.visible = false
	_online_ping_label.visible = false
	_new_round_button.visible = true
	var raw := ""
	if _session_kind == ShortcutManager.SESSION_KIND_HOTSEAT and not _hotseat_config.is_empty():
		var cfg := _hotseat_config.duplicate(true)
		cfg["seed"] = _seed
		raw = String(_bridge.call("start_hotseat_session_json", JSON.stringify(cfg)))
	else:
		raw = String(_bridge.call(
			"start_single_player_session_json",
			_variant_id,
			_play_mode,
			_folding_mode,
			_ai_difficulty,
			_seed
		))

	var parsed := _parse_json_dict(raw)
	if not bool(parsed.get("ok", false)):
		_set_banner(String(parsed.get("error", tr("TABLE_SESSION_ERROR"))), "danger")
		return

	_snapshot = parsed
	_render_snapshot()
	if not bool(_snapshot.get("curtain_required", false)):
		_set_banner_localized(func() -> String: return tr("TABLE_BANNER_READY"), "info")


func _render_snapshot() -> void:
	if _snapshot.is_empty():
		return

	_variant_id = String(_snapshot.get("variant_id", _variant_id))
	_play_mode = String(_snapshot.get("play_mode", _play_mode))
	var is_101 := _variant_id == "okey101"
	var is_partnership := _play_mode == "partnership"
	var is_hotseat := bool(_snapshot.get("is_hotseat", false))
	var curtain_required := bool(_snapshot.get("curtain_required", false))
	var current_turn := String(_snapshot.get("current_turn", "south"))
	var current_turn_is_human := bool(_snapshot.get("current_turn_is_human", current_turn == "south"))
	var current_turn_name := String(_snapshot.get("current_turn_name", ""))
	var current_turn_has_pin := bool(_snapshot.get("current_turn_has_pin", false))
	var phase := String(_snapshot.get("turn_phase", "must_discard"))
	var turn_num := int(_snapshot.get("turn_number", 1))
	var ai_diff_str := String(_snapshot.get("ai_difficulty", _ai_difficulty))

	_sync_settings_controls()

	# Mode header string
	var variant_name := tr("VARIANT_101_NAME") if is_101 else tr("VARIANT_CLASSIC_NAME")
	var mode_name := tr("PLAY_MODE_PARTNERSHIP") if is_partnership else tr("PLAY_MODE_SOLO")
	var extra_tag := ""
	if _is_online_mode():
		var online_kind := String(OnlineClient.get_current_table().get("kind", "")).to_lower()
		extra_tag = tr("ONLINE_RANKED_BADGE") if online_kind == "ranked" else tr("ONLINE_TABLE_BADGE")
	elif is_hotseat:
		extra_tag = tr("HOTSEAT_BADGE_MODE")
	else:
		var diff_key := String(AI_DIFF_KEYS.get(ai_diff_str, "AI_DIFFICULTY_MEDIUM"))
		extra_tag = "%s %s" % [tr("AI_DIFFICULTY_LABEL"), tr(diff_key)]

	if is_101:
		var folding_str := String(_snapshot.get("folding_mode", "non_folding"))
		var folding_name := tr("FOLDING_MODE_FOLDING") if folding_str == "folding" else tr("FOLDING_MODE_NON_FOLDING")
		_table_mode_label.text = "%s • %s • %s • %s" % [variant_name, folding_name, mode_name, extra_tag]
	else:
		_table_mode_label.text = "%s • %s • %s" % [variant_name, mode_name, extra_tag]

	_hide_hand_button.visible = is_hotseat and not curtain_required and phase != "finished"

	# Turn status
	_turn_status_label.text = _format_turn_status(current_turn, current_turn_name, phase, turn_num)
	if phase == "finished":
		_turn_status_label.add_theme_color_override("font_color", ThemeManager.COLOR_STATUS_OK)
	elif current_turn_is_human and not curtain_required:
		_turn_status_label.add_theme_color_override("font_color", ThemeManager.COLOR_TILE_IVORY)
	else:
		_turn_status_label.add_theme_color_override("font_color", ThemeManager.COLOR_STATUS_WARN)

	# Indicator & Real Okey
	_render_indicator_and_stock()

	# Seats, portraits & discard zones (rotated relative to viewer seat in Hotseat!)
	var viewer_seat := _resolve_viewer_seat()
	_render_seats(is_101, is_partnership, is_hotseat, viewer_seat, curtain_required, current_turn, phase)

	# 101 Table melds
	_table_melds_section.visible = is_101
	if is_101:
		_render_101_table_melds()

	# Active viewer's 2-row Istaka (strictly hidden whenever privacy curtain is required!)
	if is_hotseat and curtain_required and phase != "finished":
		_rack_view.clear_rack_display()
		_clear_hint_banner()
		var turn_portrait := String(_seat_portraits.get(current_turn, PortraitCatalog.get_player_portrait_id()))
		_hotseat_curtain.call("present_for_seat", current_turn, current_turn_name, current_turn_has_pin, turn_portrait)
		_set_banner_localized(func() -> String: return tr("HOTSEAT_CURTAIN_LOCKED_BANNER"), "warn")
	else:
		_hotseat_curtain.call("hide_curtain")
		_rack_view.set_okey_face(_snapshot.get("okey_face", {}))
		_rack_view.set_highlight_101_groups(is_101)
		var dims: Dictionary = _snapshot.get("rack_dimensions", {"rows": 2, "cols": 14})
		var slots_rows: Array = _snapshot.get("south_rack_slots", [])
		var risky_ids: Array = _snapshot.get("risky_tile_ids", [])
		var finish_ids: Array = _snapshot.get("legal_finish_tile_ids", [])
		_rack_view.update_from_snapshot(dims, slots_rows, risky_ids, finish_ids, _recommended_tile_id)

	_update_action_button_states()
	_refresh_focused_tile_info()
	if _is_online_mode():
		_update_online_timer_and_ping()

	if _is_online_mode() and _telemetry_online_active:
		if phase == "finished":
			_reset_telemetry_offline(true)
		elif current_turn == viewer_seat:
			var turn_key := "%d:%s:%s" % [OnlineClient.get_last_turn_seq(), current_turn, phase]
			if turn_key != _telemetry_last_turn_key:
				_telemetry_last_turn_key = turn_key
				_telemetry_turn_started_ms = Time.get_ticks_msec()
		else:
			_telemetry_turn_started_ms = 0

	if phase == "finished":
		_opponent_step_timer.stop()
		_render_round_outcome_banner()
		if not _round_celebration_shown:
			_round_celebration_shown = true
			if _did_viewer_win_snapshot():
				AudioManager.play_round_win()
			_win_celebration.call("present_round_outcome", _snapshot, _seat_portraits, _is_online_mode())
	elif _is_online_mode():
		var viewer := _resolve_viewer_seat()
		if current_turn != viewer:
			var actor_label := current_turn_name if not current_turn_name.is_empty() else tr(String(SEAT_LABEL_KEYS.get(current_turn, current_turn)))
			_set_banner_localized(func() -> String: return tr("ONLINE_WAITING_TURN_BANNER") % actor_label, "info")
	elif not current_turn_is_human:
		var seat_info := _find_seat_entry(current_turn)
		var seat_diff := String(seat_info.get("ai_difficulty", ai_diff_str))
		var seat_diff_label := tr(String(AI_DIFF_KEYS.get(seat_diff, "AI_DIFFICULTY_MEDIUM")))
		var actor_label := current_turn_name if not current_turn_name.is_empty() else tr(String(SEAT_LABEL_KEYS.get(current_turn, current_turn)))
		_set_banner_localized(func() -> String: return tr("AI_THINKING_BANNER") % [actor_label, seat_diff_label], "info")
		if _opponent_step_timer.is_stopped():
			_opponent_step_timer.start()


func _did_viewer_win_snapshot() -> bool:
	if _win_celebration != null:
		return bool(_win_celebration.call("did_viewer_win", _snapshot))
	return false


func _resolve_viewer_seat() -> String:
	var viewer_val: Variant = _snapshot.get("viewer_seat", null)
	if viewer_val != null and not String(viewer_val).is_empty():
		return String(viewer_val)
	if bool(_snapshot.get("is_hotseat", false)):
		if bool(_snapshot.get("current_turn_is_human", false)):
			return String(_snapshot.get("current_turn", "south"))
		var seats: Array = _snapshot.get("seats", [])
		for entry in seats:
			if entry is Dictionary and bool(entry.get("is_human", false)):
				return String(entry.get("seat", "south"))
	return "south"


func _seat_offset(base_seat: String, steps_ccw: int) -> String:
	var idx := SEATS_CCW.find(base_seat)
	if idx < 0:
		idx = 0
	return SEATS_CCW[posmod(idx + steps_ccw, SEATS_CCW.size())]


func _find_seat_entry(seat_key: String) -> Dictionary:
	var seats: Array = _snapshot.get("seats", [])
	for entry in seats:
		if entry is Dictionary and String(entry.get("seat", "")) == seat_key:
			return entry
	return {}


func _render_indicator_and_stock() -> void:
	for child in _indicator_tile_holder.get_children():
		_indicator_tile_holder.remove_child(child)
		child.queue_free()

	var ind: Dictionary = _snapshot.get("indicator", {})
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

	var okey: Dictionary = _snapshot.get("okey_face", {})
	_real_okey_info_label.text = "%s: %s" % [tr("CORE_DEAL_OKEY_LABEL"), _format_face(okey)]

	var stock_remaining := int(_snapshot.get("stock_remaining", 0))
	var base_stock := "%s\n%d %s" % [tr("TABLE_STOCK_LABEL"), stock_remaining, tr("CORE_TILES_UNIT")]
	ShortcutManager.apply_shortcut_badge(_stock_button, base_stock, "D")
	_stock_button.disabled = not bool(_snapshot.get("can_draw_from_stock", false))


func _render_seats(
	is_101: bool,
	is_partnership: bool,
	is_hotseat: bool,
	viewer_seat: String,
	curtain_required: bool,
	current_turn: String,
	phase: String
) -> void:
	var seats: Array = _snapshot.get("seats", [])
	var seat_map: Dictionary = {}
	for entry in seats:
		if entry is Dictionary:
			seat_map[String(entry.get("seat", ""))] = entry

	# Rotate perspective relative to viewer_seat so viewer is always at the bottom rack!
	var bottom_key := viewer_seat
	var right_key := _seat_offset(viewer_seat, 1)
	var top_key := _seat_offset(viewer_seat, 2)
	var left_key := _seat_offset(viewer_seat, 3)

	var bottom: Dictionary = seat_map.get(bottom_key, {})
	var right: Dictionary = seat_map.get(right_key, {})
	var top: Dictionary = seat_map.get(top_key, {})
	var left: Dictionary = seat_map.get(left_key, {})

	var is_active_round := phase != "finished"
	PortraitCatalog.style_portrait_frame(
		_south_portrait_frame,
		_south_portrait_texture,
		String(_seat_portraits.get(bottom_key, PortraitCatalog.DEFAULT_PORTRAIT_ID)),
		28,
		is_active_round and current_turn == bottom_key
	)
	PortraitCatalog.style_portrait_frame(
		_east_portrait_frame,
		_east_portrait_texture,
		String(_seat_portraits.get(right_key, PortraitCatalog.DEFAULT_PORTRAIT_ID)),
		32,
		is_active_round and current_turn == right_key
	)
	PortraitCatalog.style_portrait_frame(
		_north_portrait_frame,
		_north_portrait_texture,
		String(_seat_portraits.get(top_key, PortraitCatalog.DEFAULT_PORTRAIT_ID)),
		32,
		is_active_round and current_turn == top_key
	)
	PortraitCatalog.style_portrait_frame(
		_west_portrait_frame,
		_west_portrait_texture,
		String(_seat_portraits.get(left_key, PortraitCatalog.DEFAULT_PORTRAIT_ID)),
		32,
		is_active_round and current_turn == left_key
	)

	_south_seat_label.text = _format_seat_heading(bottom, bottom_key, is_hotseat, true)
	_east_seat_name_label.text = _format_seat_heading(right, right_key, is_hotseat, false)
	_north_seat_name_label.text = _format_seat_heading(top, top_key, is_hotseat, false)
	_west_seat_name_label.text = _format_seat_heading(left, left_key, is_hotseat, false)

	var top_is_partner := bool(top.get("is_partner_of_viewer", bool(top.get("is_partner_of_south", false))))
	_north_partner_badge.visible = is_partnership and top_is_partner
	_south_team_badge.visible = is_partnership

	_north_meta_label.text = _format_seat_meta(top, is_101)
	_west_meta_label.text = _format_seat_meta(left, is_101)
	_east_meta_label.text = _format_seat_meta(right, is_101)
	_south_stats_label.text = _format_seat_meta(bottom, is_101)
	if _is_online_mode():
		_render_online_seat_overlays(bottom_key, right_key, top_key, left_key)

	if is_partnership:
		var team_scores: Variant = _snapshot.get("team_scores", null)
		if team_scores is Dictionary:
			_south_team_badge_label.text = "%s: %d  |  %s: %d" % [
				tr("TEAM_A_SHORT"),
				int(team_scores.get("team_a", 0)),
				tr("TEAM_B_SHORT"),
				int(team_scores.get("team_b", 0)),
			]

	var can_draw_discard := bool(_snapshot.get("can_draw_from_discard", false)) and not curtain_required
	var can_viewer_discard := (
		not curtain_required
		and bool(_snapshot.get("current_turn_is_human", false))
		and String(_snapshot.get("current_turn", "")) == viewer_seat
		and String(_snapshot.get("turn_phase", "")) == "must_discard"
	)

	_north_discard_zone.set_zone_state(
		tr("DISCARD_PILE_LABEL"),
		top.get("top_discard", null),
		(top.get("discard_pile", []) as Array).size(),
		"—"
	)
	_east_discard_zone.set_zone_state(
		tr("DISCARD_PILE_LABEL"),
		right.get("top_discard", null),
		(right.get("discard_pile", []) as Array).size(),
		"—"
	)
	var west_title := ShortcutManager.format_button_label(tr("DISCARD_PILE_LABEL"), "Shift+D") if can_draw_discard else tr("DISCARD_PILE_LABEL")
	_west_discard_zone.set_zone_state(
		west_title,
		left.get("top_discard", null),
		(left.get("discard_pile", []) as Array).size(),
		"—",
		can_draw_discard,
		false
	)
	_south_discard_zone.set_zone_state(
		tr("SOUTH_DISCARD_ZONE_TITLE"),
		bottom.get("top_discard", null),
		(bottom.get("discard_pile", []) as Array).size(),
		tr("SOUTH_DISCARD_DROP_HINT"),
		false,
		can_viewer_discard
	)


func _format_seat_heading(seat_data: Dictionary, seat_key: String, is_hotseat: bool, is_bottom: bool) -> String:
	var seat_label := tr(String(SEAT_LABEL_KEYS.get(seat_key, seat_key)))
	var display_name := String(seat_data.get("display_name", "")).strip_edges()
	var is_human := bool(seat_data.get("is_human", seat_key == "south"))
	if not is_hotseat:
		if is_bottom:
			return tr("SEAT_SOUTH_YOU")
		var diff_str := String(seat_data.get("ai_difficulty", _ai_difficulty))
		var diff_label := tr(String(AI_DIFF_KEYS.get(diff_str, "AI_DIFFICULTY_MEDIUM")))
		return "%s (%s)" % [seat_label, diff_label]

	var shown := display_name if not display_name.is_empty() else seat_label
	if is_human:
		return "%s (%s)" % [shown, seat_label]
	var ai_diff_str := String(seat_data.get("ai_difficulty", "medium"))
	var ai_diff_label := tr(String(AI_DIFF_KEYS.get(ai_diff_str, "AI_DIFFICULTY_MEDIUM")))
	return "%s (%s • %s)" % [shown, seat_label, ai_diff_label]


func _render_101_table_melds() -> void:
	for child in _table_melds_flow.get_children():
		_table_melds_flow.remove_child(child)
		child.queue_free()

	var req_pts := int(_snapshot.get("required_series_open_points", 101))
	var req_pairs := int(_snapshot.get("required_pairs_open_count", 5))
	_table_melds_threshold_label.text = tr("TABLE_101_THRESHOLDS") % [req_pts, req_pairs]

	var melds: Array = _snapshot.get("table_melds", [])
	var pairs: Array = _snapshot.get("table_pairs", [])
	_table_melds_empty_label.visible = melds.is_empty() and pairs.is_empty()

	var playable_for_focused: Dictionary = {}
	if not _focused_guard_report.is_empty():
		var targets: Array = _focused_guard_report.get("playable_targets", [])
		for target in targets:
			if target is Dictionary:
				playable_for_focused[int(target.get("meld_id", -1))] = true

	for meld_entry in melds:
		if meld_entry is Dictionary:
			var meld_id := int(meld_entry.get("id", -1))
			var is_guard_highlighted := _highlighted_meld_ids.has(meld_id)
			var is_playable_target := playable_for_focused.has(meld_id)
			_table_melds_flow.add_child(
				_build_meld_card(meld_entry, is_guard_highlighted, is_playable_target)
			)

	for pair_entry in pairs:
		if pair_entry is Dictionary:
			_table_melds_flow.add_child(_build_pair_card(pair_entry))


func _build_meld_card(meld: Dictionary, guard_highlighted: bool, playable_target: bool) -> Control:
	var meld_id := int(meld.get("id", 0))
	var owner := String(meld.get("owner", "south"))
	var points := int(meld.get("points", 0))
	var slots: Array = meld.get("slots", [])

	var card := MeldDropCard.new(meld_id, guard_highlighted, playable_target)
	var highlight := guard_highlighted or playable_target
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if highlight else Control.CURSOR_ARROW

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(vbox)

	var header := Label.new()
	var owner_name := tr(String(SEAT_LABEL_KEYS.get(owner, owner)))
	header.text = "#%d • %s (%d)" % [meld_id, owner_name, points]
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_theme_font_size_override("font_size", 11)
	header.add_theme_color_override(
		"font_color",
		ThemeManager.COLOR_STATUS_WARN if guard_highlighted else ThemeManager.COLOR_TEXT_MUTED
	)
	vbox.add_child(header)

	var tiles_row := HBoxContainer.new()
	tiles_row.add_theme_constant_override("separation", 2)
	tiles_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(tiles_row)

	var okey_face: Dictionary = _snapshot.get("okey_face", {})
	for slot_entry in slots:
		if slot_entry is Dictionary:
			var tile_dict: Dictionary = slot_entry.get("tile", {})
			var widget := TileWidget.new()
			widget.configure(tile_dict, true, false, -1, -1, false, false, false, false, false, okey_face)
			widget.mouse_filter = Control.MOUSE_FILTER_IGNORE
			tiles_row.add_child(widget)

	card.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			_on_table_meld_clicked(meld_id)
	)
	card.tile_dropped.connect(func(dropped_tile_id: int, target_meld_id: int) -> void:
		_perform_lay_off(dropped_tile_id, target_meld_id, "auto")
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
	var has_bridge := _bridge != null and not _snapshot.is_empty()
	var is_101 := _variant_id == "okey101"
	var curtain_required := bool(_snapshot.get("curtain_required", false))
	var current_turn_is_human := bool(_snapshot.get("current_turn_is_human", false))
	var phase := String(_snapshot.get("turn_phase", ""))
	var viewer_unlocked := has_bridge and not curtain_required and _snapshot.get("viewer_seat", null) != null
	var is_my_turn := String(_snapshot.get("current_turn", "")) == _resolve_viewer_seat()
	var is_human_discard := viewer_unlocked and current_turn_is_human and is_my_turn and phase == "must_discard"
	var focused_id := _rack_view.get_focused_tile_id()

	_draw_stock_button.disabled = not (viewer_unlocked and bool(_snapshot.get("can_draw_from_stock", false)))
	_draw_discard_button.disabled = not (viewer_unlocked and bool(_snapshot.get("can_draw_from_discard", false)))
	_discard_button.disabled = not (is_human_discard and focused_id >= 0)
	_sort_runs_button.disabled = not viewer_unlocked
	_sort_sets_button.disabled = not viewer_unlocked
	_hint_button.disabled = not viewer_unlocked

	# Classic-only controls
	_declare_indicator_button.visible = not is_101
	_finish_classic_button.visible = not is_101
	if not is_101:
		_declare_indicator_button.disabled = not (viewer_unlocked and bool(_snapshot.get("can_declare_indicator", false)))
		var finish_ids: Array = _snapshot.get("legal_finish_tile_ids", [])
		var can_finish := is_human_discard and not finish_ids.is_empty()
		_finish_classic_button.disabled = not can_finish

	# 101-only controls
	_open_series_button.visible = is_101
	_open_pairs_button.visible = is_101
	_lay_off_button.visible = is_101
	if is_101:
		_open_series_button.disabled = not is_human_discard
		_open_pairs_button.disabled = not is_human_discard
		var preview := _rack_view.compute_101_opening_preview()
		var req_pts := int(_snapshot.get("required_series_open_points", 101))
		var req_pairs := int(_snapshot.get("required_pairs_open_count", 5))
		var series_pts := int(preview.get("series_points", 0))
		var pairs_count := int(preview.get("pairs_count", 0))

		var series_label := tr("ACTION_OPEN_SERIES")
		if series_pts > 0:
			var series_fmt := tr("ACTION_OPEN_SERIES_READY") if series_pts >= req_pts else tr("ACTION_OPEN_SERIES_PTS")
			series_label = series_fmt % [series_pts, req_pts]
		ShortcutManager.apply_shortcut_badge(_open_series_button, series_label, "O")
		_open_series_button.theme_type_variation = &"PrimaryButton" if (is_human_discard and series_pts >= req_pts) else &""

		var pairs_label := tr("ACTION_OPEN_PAIRS")
		if pairs_count > 0:
			var pairs_fmt := tr("ACTION_OPEN_PAIRS_READY") if pairs_count >= req_pairs else tr("ACTION_OPEN_PAIRS_COUNT")
			pairs_label = pairs_fmt % [pairs_count, req_pairs]
		ShortcutManager.apply_shortcut_badge(_open_pairs_button, pairs_label, "P")
		_open_pairs_button.theme_type_variation = &"PrimaryButton" if (is_human_discard and pairs_count >= req_pairs) else &""

		var has_layoff_target := false
		if is_human_discard and not _focused_guard_report.is_empty():
			var viewer_opened := _is_viewer_opened()
			var targets: Array = _focused_guard_report.get("playable_targets", [])
			has_layoff_target = viewer_opened and not targets.is_empty()
		_lay_off_button.disabled = not has_layoff_target


func _refresh_focused_tile_info() -> void:
	_focused_guard_report = {}
	if bool(_snapshot.get("curtain_required", false)):
		_focused_tile_info_label.text = ""
		_update_action_button_states()
		return

	var tile_data := _rack_view.get_focused_tile_data()
	var coords := _rack_view.get_focus_coords()
	if tile_data.is_empty():
		_focused_tile_info_label.text = tr("FOCUSED_SLOT_EMPTY") % [coords.y + 1, coords.x + 1]
		_focused_tile_info_label.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_MUTED)
		_update_action_button_states()
		return

	var tid := int(tile_data.get("id", -1))
	var name_str := _format_tile_data(tile_data)
	var suffix := ""
	var text_color := ThemeManager.COLOR_TEXT_PRIMARY

	if _bridge != null and tid >= 0:
		var guard_fn := "check_online_discard_guard_json" if _is_online_mode() else "check_discard_guard_json"
		var guard_raw := String(_bridge.call(guard_fn, tid))
		var guard_data := _parse_json_dict(guard_raw)
		if bool(guard_data.get("ok", false)):
			_focused_guard_report = guard_data
			if _variant_id == "okey101" and not bool(guard_data.get("is_safe", true)):
				suffix = " • %s" % tr("FOCUSED_TILE_RISKY_TAG")
				text_color = ThemeManager.COLOR_STATUS_WARN
			elif bool(guard_data.get("would_finish_round", false)):
				suffix = " • %s" % tr("FOCUSED_TILE_FINISH_TAG")
				text_color = ThemeManager.COLOR_STATUS_OK

	_focused_tile_info_label.text = "%s (%d,%d)%s" % [name_str, coords.y + 1, coords.x + 1, suffix]
	_focused_tile_info_label.add_theme_color_override("font_color", text_color)
	_update_action_button_states()
	if _variant_id == "okey101":
		_render_101_table_melds()


# -----------------------------------------------------------------------------
# Keyboard shortcut handling (←/→, ↑/↓, Shift+←/→, D, Shift+D, Space/Enter, G, F, O, P, L, T, S, C, H, ?, Esc)
# -----------------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	_record_online_pointer_event(event)
	if not (event is InputEventKey):
		return
	var key_event := event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return

	# Win celebration overlay active: let WinCelebration handle Esc / Space / buttons.
	if _win_celebration.visible:
		return

	# Hotseat Privacy Curtain active: let PIN LineEdit / Ready button handle all keys.
	if _hotseat_curtain.visible:
		return

	# Confirm modal active: only Esc cancels; default focused Cancel handles Enter/Space.
	if _confirm_modal_backdrop.visible:
		if key_event.keycode == KEY_ESCAPE:
			_on_confirm_cancel_pressed()
			get_viewport().set_input_as_handled()
		return

	# Guard confirmation modal active: only Esc cancels; default focused Cancel handles Enter/Space.
	if _guard_modal_backdrop.visible:
		if key_event.keycode == KEY_ESCAPE:
			_on_guard_cancel_pressed()
			get_viewport().set_input_as_handled()
		return

	# Shortcuts help overlay active: Esc or ? closes it.
	if _shortcuts_overlay.visible:
		if key_event.keycode == KEY_ESCAPE or _is_question_mark_key(key_event):
			_shortcuts_overlay.call("close_overlay")
			get_viewport().set_input_as_handled()
		return

	# Table settings overlay active: let GuardModeOption popup handle keys if open; Esc closes overlay.
	if _table_settings_overlay.visible:
		if _guard_mode_option.get_popup().visible:
			return
		if key_event.keycode == KEY_ESCAPE:
			_close_table_settings_overlay()
			get_viewport().set_input_as_handled()
		return

	# Don't steal navigation keys while GuardModeOption dropdown popup is open.
	if _guard_mode_option.get_popup().visible:
		return

	# Esc closes open QuickChatPanel.
	if key_event.keycode == KEY_ESCAPE and _quick_chat_panel.visible:
		_quick_chat_panel.call("set_expanded", false)
		get_viewport().set_input_as_handled()
		return

	if key_event.ctrl_pressed or key_event.alt_pressed or key_event.meta_pressed:
		return

	if _is_question_mark_key(key_event):
		AudioManager.play_tile_select()
		_shortcuts_overlay.call("toggle_overlay")
		get_viewport().set_input_as_handled()
		return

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
			if key_event.shift_pressed:
				_on_draw_discard_pressed()
			else:
				_on_draw_stock_pressed()
			get_viewport().set_input_as_handled()
		KEY_SPACE, KEY_ENTER, KEY_KP_ENTER:
			_on_discard_focused_pressed()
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
				_on_lay_off_focused_pressed()
				get_viewport().set_input_as_handled()
		KEY_T:
			if _is_online_mode():
				_on_quick_chat_toggle_pressed()
				get_viewport().set_input_as_handled()
		KEY_S:
			_on_sort_runs_pressed()
			get_viewport().set_input_as_handled()
		KEY_C:
			_on_sort_sets_pressed()
			get_viewport().set_input_as_handled()
		KEY_H:
			_on_hint_pressed()
			get_viewport().set_input_as_handled()


func _is_question_mark_key(key_event: InputEventKey) -> bool:
	return (
		key_event.unicode == 63
		or key_event.keycode == KEY_QUESTION
		or (key_event.keycode == KEY_SLASH and key_event.shift_pressed)
	)


# -----------------------------------------------------------------------------
# Hotseat Privacy Curtain handlers
# -----------------------------------------------------------------------------

func _on_hotseat_curtain_unlock_requested(seat: String, pin: String) -> void:
	if _bridge == null:
		return
	var raw := String(_bridge.call("verify_hotseat_pin_json", seat, pin))
	var parsed := _parse_json_dict(raw)
	if not bool(parsed.get("ok", false)):
		_hotseat_curtain.call("show_pin_error", String(parsed.get("error", tr("HOTSEAT_PIN_WRONG"))))
		return

	if bool(parsed.get("verified", false)) and bool(parsed.get("unlocked", false)):
		_hotseat_curtain.call("hide_curtain")
		_snapshot = parsed.get("snapshot", _snapshot)
		# Verify zero-leakage PlayerView access is unlocked for this seat.
		var _seat_view_raw := String(_bridge.call("get_seat_view_json", seat))
		_render_snapshot()
		_set_banner_localized(func() -> String: return tr("TABLE_BANNER_READY"), "info")
	else:
		var err_key := String(parsed.get("error_key", "HOTSEAT_PIN_WRONG"))
		if err_key.is_empty():
			err_key = "HOTSEAT_PIN_WRONG"
		_hotseat_curtain.call("show_pin_error", tr(err_key))


func _on_hide_hand_pressed() -> void:
	_hide_hand_button.release_focus()
	AudioManager.play_tile_select()
	if _bridge == null:
		return
	var raw := String(_bridge.call("lock_hotseat_curtain_json"))
	var parsed := _parse_json_dict(raw)
	if bool(parsed.get("ok", false)):
		_snapshot = parsed
		_render_snapshot()


# -----------------------------------------------------------------------------
# Player actions & 101 Move Guard flow
# -----------------------------------------------------------------------------

func _on_back_to_menu_pressed() -> void:
	_back_to_menu_button.release_focus()
	var is_active_round := not _snapshot.is_empty() and String(_snapshot.get("turn_phase", "")) != "finished"
	if is_active_round:
		_open_confirm_modal("leave")
		return
	_execute_leave_table()


func _execute_leave_table() -> void:
	AudioManager.play_tile_select()
	_opponent_step_timer.stop()
	if _is_online_mode():
		_reset_telemetry_offline(true)
		OnlineClient.leave_table()
		get_tree().change_scene_to_file(ONLINE_LOBBY_SCENE_PATH)
		return
	get_tree().change_scene_to_file(MAIN_SCENE_PATH)


func _on_new_round_pressed() -> void:
	if _is_online_mode():
		_on_back_to_menu_pressed()
		return
	_new_round_button.release_focus()
	var phase := String(_snapshot.get("turn_phase", ""))
	var turn_num := int(_snapshot.get("turn_number", 1))
	var is_mid_round := (
		not _snapshot.is_empty()
		and phase != "finished"
		and (turn_num > 1 or _has_any_discard_or_meld())
	)
	if is_mid_round:
		_open_confirm_modal("new_round")
		return
	_execute_new_round()


func _execute_new_round() -> void:
	if _is_online_mode():
		_execute_leave_table()
		return
	AudioManager.play_tile_select()
	_seed += 1
	ShortcutManager.pending_seed = _seed
	_start_new_session()


func _has_any_discard_or_meld() -> bool:
	var melds: Array = _snapshot.get("table_melds", [])
	var pairs: Array = _snapshot.get("table_pairs", [])
	if not melds.is_empty() or not pairs.is_empty():
		return true
	var seats: Array = _snapshot.get("seats", [])
	for entry in seats:
		if entry is Dictionary:
			var pile: Array = entry.get("discard_pile", [])
			if not pile.is_empty():
				return true
	return false


func _open_confirm_modal(action_kind: String) -> void:
	AudioManager.play_tile_select()
	_pending_confirm_action = action_kind
	_refresh_confirm_modal_texts()
	_confirm_modal_backdrop.visible = true
	_confirm_cancel_button.grab_focus()


func _refresh_confirm_modal_texts() -> void:
	_confirm_cancel_button.text = tr("ACTION_CANCEL")
	if _pending_confirm_action == "leave":
		_confirm_modal_title_label.text = tr("CONFIRM_LEAVE_TITLE")
		_confirm_modal_body_label.text = tr("CONFIRM_LEAVE_BODY_ONLINE") if _is_online_mode() else tr("CONFIRM_LEAVE_BODY_OFFLINE")
		_confirm_action_button.text = tr("CONFIRM_LEAVE_ACTION")
	elif _pending_confirm_action == "new_round":
		_confirm_modal_title_label.text = tr("CONFIRM_NEW_ROUND_TITLE")
		_confirm_modal_body_label.text = tr("CONFIRM_NEW_ROUND_BODY")
		_confirm_action_button.text = tr("CONFIRM_NEW_ROUND_ACTION")


func _on_confirm_cancel_pressed() -> void:
	AudioManager.play_tile_select()
	_confirm_modal_backdrop.visible = false
	_pending_confirm_action = ""


func _on_confirm_action_pressed() -> void:
	var action_kind := _pending_confirm_action
	_confirm_modal_backdrop.visible = false
	_pending_confirm_action = ""
	if action_kind == "leave":
		_execute_leave_table()
	elif action_kind == "new_round":
		_execute_new_round()


func _on_confirm_modal_shade_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_on_confirm_cancel_pressed()


func _on_table_settings_button_pressed() -> void:
	AudioManager.play_tile_select()
	_table_settings_button.release_focus()
	if _table_settings_overlay.visible:
		_close_table_settings_overlay()
	else:
		_sync_settings_controls()
		_table_settings_overlay.visible = true
		_table_settings_close_button.grab_focus()


func _close_table_settings_overlay() -> void:
	if not _table_settings_overlay.visible:
		return
	AudioManager.play_tile_select()
	_table_settings_overlay.visible = false


func _on_table_settings_shade_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_close_table_settings_overlay()


func _on_quick_chat_toggle_pressed() -> void:
	if not _is_online_mode():
		return
	AudioManager.play_tile_select()
	_quick_chat_toggle_button.release_focus()
	_quick_chat_panel.call("toggle_panel")
	_quick_chat_toggle_button.set_pressed_no_signal(_quick_chat_panel.visible)


func _on_quick_chat_closed() -> void:
	_quick_chat_toggle_button.set_pressed_no_signal(false)


func _on_online_chat_cooldown_updated(remaining_ms: int, _total_ms: int) -> void:
	_refresh_quick_chat_toggle_label(remaining_ms)


func _refresh_quick_chat_toggle_label(remaining_ms: int = -1) -> void:
	if _quick_chat_toggle_button == null:
		return
	var cd_ms := remaining_ms
	if cd_ms < 0:
		cd_ms = OnlineClient.get_chat_cooldown_remaining_ms() if _is_online_mode() else 0
	var base_label := tr("QUICK_CHAT_TITLE")
	if cd_ms > 0:
		base_label = "%s (%.1fs)" % [base_label, float(cd_ms) / 1000.0]
	ShortcutManager.apply_shortcut_badge(_quick_chat_toggle_button, base_label, "T")


func _on_rack_tile_move_requested(from_row: int, from_col: int, to_row: int, to_col: int) -> void:
	if _bridge == null:
		return
	var move_fn := "move_online_rack_tile_json" if _is_online_mode() else "move_rack_tile_json"
	var raw := String(_bridge.call(move_fn, from_row, from_col, to_row, to_col))
	var parsed := _parse_json_dict(raw)
	if bool(parsed.get("ok", false)):
		_snapshot = parsed
		_render_snapshot()
	else:
		AudioManager.play_guard_warn()
		_set_banner(String(parsed.get("error", "")), "warn")


func _on_rack_tile_activated(tile_id: int) -> void:
	_attempt_discard(tile_id)


func _on_rack_focus_changed(_row: int, _col: int, _tile_id: int) -> void:
	_refresh_focused_tile_info()


func _on_tile_dropped_to_discard(tile_id: int) -> void:
	_attempt_discard(tile_id)


func _on_draw_stock_pressed() -> void:
	_draw_stock_button.release_focus()
	_stock_button.release_focus()
	if _bridge == null:
		return
	if _is_online_mode():
		AudioManager.play_tile_draw()
		_highlighted_meld_ids.clear()
		_recommended_tile_id = -1
		_clear_hint_banner()
		_record_online_move_telemetry("draw_from_stock")
		OnlineClient.submit_game_action(_variant_id, {"type": "draw_from_stock"})
		return
	var prev_ids := _collect_rack_tile_ids(_snapshot)
	var raw := String(_bridge.call("draw_from_stock_json"))
	var parsed := _parse_json_dict(raw)
	if bool(parsed.get("ok", false)):
		AudioManager.play_tile_draw()
		_highlighted_meld_ids.clear()
		_recommended_tile_id = -1
		_clear_hint_banner()
		_snapshot = parsed
		_rack_view.set_newly_drawn_tile(_find_added_tile_id(prev_ids, _snapshot))
		_render_snapshot()
		_set_banner_localized(func() -> String: return tr("TABLE_BANNER_DRAWN_STOCK"), "info")
	else:
		AudioManager.play_guard_warn()
		_set_banner(String(parsed.get("error", "")), "warn")


func _on_draw_discard_pressed() -> void:
	_draw_discard_button.release_focus()
	if _bridge == null:
		return
	if _is_online_mode():
		AudioManager.play_tile_draw()
		_highlighted_meld_ids.clear()
		_recommended_tile_id = -1
		_clear_hint_banner()
		_record_online_move_telemetry("draw_from_discard")
		OnlineClient.submit_game_action(_variant_id, {"type": "draw_from_discard"})
		return
	var prev_ids := _collect_rack_tile_ids(_snapshot)
	var raw := String(_bridge.call("draw_from_discard_json"))
	var parsed := _parse_json_dict(raw)
	if bool(parsed.get("ok", false)):
		AudioManager.play_tile_draw()
		_highlighted_meld_ids.clear()
		_recommended_tile_id = -1
		_clear_hint_banner()
		_snapshot = parsed
		_rack_view.set_newly_drawn_tile(_find_added_tile_id(prev_ids, _snapshot))
		_render_snapshot()
		_set_banner_localized(func() -> String: return tr("TABLE_BANNER_DRAWN_DISCARD"), "info")
	else:
		AudioManager.play_guard_warn()
		_set_banner(String(parsed.get("error", "")), "warn")


func _is_legal_finish_tile(tile_id: int) -> bool:
	if tile_id < 0:
		return false
	var finish_ids: Array = _snapshot.get("legal_finish_tile_ids", [])
	for id_val in finish_ids:
		if int(id_val) == tile_id:
			return true
	return false


func _on_discard_focused_pressed() -> void:
	_discard_button.release_focus()
	var focused_id := _rack_view.get_focused_tile_id()
	if focused_id < 0:
		AudioManager.play_guard_warn()
		_set_banner_localized(func() -> String: return tr("TABLE_BANNER_SELECT_TILE_FIRST"), "warn")
		return
	_attempt_discard(focused_id)


func _attempt_discard(tile_id: int, force_override: bool = false) -> void:
	if _bridge == null or tile_id < 0:
		return

	# In Classic mode, throwing a legal winning finish tile (via Discard, Space, double-click,
	# or drag-and-drop to the discard zone) finishes the round cleanly instead of passing the turn.
	if _variant_id == "classic" and _is_legal_finish_tile(tile_id):
		_finish_classic_tile(tile_id)
		return

	var guard_mode := ShortcutManager.get_guard_mode()
	var should_force := force_override or (_variant_id == "okey101" and guard_mode == ShortcutManager.GUARD_MODE_OFF)

	if _is_online_mode():
		if _variant_id == "okey101" and not should_force:
			var guard_raw := String(_bridge.call("check_online_discard_guard_json", tile_id))
			var guard_data := _parse_json_dict(guard_raw)
			if bool(guard_data.get("ok", false)) and not bool(guard_data.get("is_safe", true)):
				_handle_101_guard_block(tile_id, guard_data, guard_mode)
				return
		_highlighted_meld_ids.clear()
		_recommended_tile_id = -1
		_pending_guard_tile_id = -1
		_clear_hint_banner()
		AudioManager.play_tile_discard()
		_record_online_move_telemetry("discard")
		OnlineClient.submit_game_action(_variant_id, {"type": "discard", "tile_id": tile_id})
		return
	var raw := String(_bridge.call("discard_tile_json", tile_id, should_force))
	var parsed := _parse_json_dict(raw)
	if not bool(parsed.get("ok", false)):
		AudioManager.play_guard_warn()
		_set_banner(String(parsed.get("error", "")), "warn")
		return

	if bool(parsed.get("guard_blocked", false)):
		var report: Dictionary = parsed.get("guard_report", {})
		_handle_101_guard_block(tile_id, report, guard_mode)
		return

	# Discard succeeded
	_highlighted_meld_ids.clear()
	_recommended_tile_id = -1
	_pending_guard_tile_id = -1
	_clear_hint_banner()
	var penalty := int(parsed.get("penalty_applied", 0))
	_snapshot = parsed.get("snapshot", _snapshot)

	if penalty > 0:
		AudioManager.play_guard_warn()
	elif String(_snapshot.get("turn_phase", "")) != "finished":
		AudioManager.play_tile_discard()

	_render_snapshot()

	if not bool(_snapshot.get("curtain_required", false)):
		if penalty > 0:
			_set_banner_localized(func() -> String: return tr("TABLE_BANNER_DISCARDED_WITH_PENALTY") % penalty, "danger")
		elif bool(_snapshot.get("current_turn_is_human", false)) and String(_snapshot.get("turn_phase", "")) != "finished":
			_set_banner_localized(func() -> String: return tr("TABLE_BANNER_DISCARDED"), "info")


func _handle_101_guard_block(tile_id: int, report: Dictionary, guard_mode: String) -> void:
	AudioManager.play_guard_warn()
	_highlighted_meld_ids.clear()
	var target_meld_nums: PackedStringArray = []
	var targets: Array = report.get("playable_targets", [])
	for target in targets:
		if target is Dictionary:
			var mid := int(target.get("meld_id", -1))
			if mid >= 0 and not _highlighted_meld_ids.has(mid):
				_highlighted_meld_ids[mid] = true
				target_meld_nums.append("#%d" % mid)

	_render_101_table_melds()

	var explanation := _build_guard_explanation(report, target_meld_nums)
	var penalty_pts := int(report.get("expected_penalty", 101))

	if guard_mode == ShortcutManager.GUARD_MODE_BLOCK:
		_set_banner_localized(func() -> String: return "%s — %s" % [tr("GUARD_BLOCKED_PREFIX"), explanation], "danger")
		return

	# Default: "warn" mode -> show confirmation modal with Cancel focused by default!
	_pending_guard_tile_id = tile_id
	_guard_modal_body_label.text = explanation
	_guard_modal_penalty_label.text = tr("GUARD_MODAL_PENALTY_LINE") % penalty_pts
	_guard_modal_backdrop.visible = true
	_guard_cancel_button.grab_focus()


func _build_guard_explanation(report: Dictionary, target_meld_nums: PackedStringArray) -> String:
	var is_real_okey := bool(report.get("is_real_okey_discard", false))
	var is_playable := bool(report.get("is_playable_on_table", false))
	if is_real_okey:
		return tr("GUARD_REASON_REAL_OKEY")
	if is_playable and not target_meld_nums.is_empty():
		return tr("GUARD_REASON_PLAYABLE_MELDS") % ", ".join(target_meld_nums)
	return tr("GUARD_REASON_GENERIC")


func _on_guard_cancel_pressed() -> void:
	AudioManager.play_tile_select()
	_guard_modal_backdrop.visible = false
	_pending_guard_tile_id = -1
	_set_banner_localized(func() -> String: return tr("GUARD_CANCELLED_BANNER"), "info")


func _on_guard_force_discard_pressed() -> void:
	var tile_id := _pending_guard_tile_id
	_guard_modal_backdrop.visible = false
	_pending_guard_tile_id = -1
	if tile_id >= 0:
		_attempt_discard(tile_id, true)


func _on_declare_indicator_pressed() -> void:
	_declare_indicator_button.release_focus()
	if _bridge == null:
		return
	if _is_online_mode():
		AudioManager.play_indicator_declare()
		_clear_hint_banner()
		_record_online_move_telemetry("declare_indicator")
		OnlineClient.submit_game_action("classic", {"type": "declare_indicator"})
		return
	var raw := String(_bridge.call("declare_indicator_json"))
	var parsed := _parse_json_dict(raw)
	if bool(parsed.get("ok", false)):
		AudioManager.play_indicator_declare()
		_clear_hint_banner()
		_snapshot = parsed
		_render_snapshot()
		_set_banner_localized(func() -> String: return tr("TABLE_BANNER_INDICATOR_DECLARED"), "ok")
	else:
		AudioManager.play_guard_warn()
		_set_banner(String(parsed.get("error", "")), "warn")


func _on_finish_classic_pressed() -> void:
	_finish_classic_button.release_focus()
	if _bridge == null:
		return
	var tile_id := _rack_view.get_focused_tile_id()
	if not _is_legal_finish_tile(tile_id):
		var finish_ids: Array = _snapshot.get("legal_finish_tile_ids", [])
		if finish_ids.is_empty():
			return
		tile_id = int(finish_ids[0])
	_finish_classic_tile(tile_id)


func _finish_classic_tile(tile_id: int) -> void:
	if _bridge == null or tile_id < 0:
		return
	if _is_online_mode():
		_highlighted_meld_ids.clear()
		_recommended_tile_id = -1
		_pending_guard_tile_id = -1
		_clear_hint_banner()
		_record_online_move_telemetry("finish_round")
		OnlineClient.submit_game_action("classic", {"type": "finish_round", "discard_tile": tile_id})
		return
	var raw := String(_bridge.call("finish_classic_round_json", tile_id))
	var parsed := _parse_json_dict(raw)
	if bool(parsed.get("ok", false)):
		_highlighted_meld_ids.clear()
		_recommended_tile_id = -1
		_pending_guard_tile_id = -1
		_clear_hint_banner()
		_snapshot = parsed
		_render_snapshot()
	else:
		AudioManager.play_guard_warn()
		_set_banner(String(parsed.get("error", "")), "warn")


func _on_open_series_pressed() -> void:
	_open_series_button.release_focus()
	if _bridge == null:
		return
	var groups := _rack_view.collect_contiguous_groups(3)
	if groups.is_empty():
		AudioManager.play_guard_warn()
		_set_banner_localized(func() -> String: return tr("TABLE_101_GROUP_SERIES_HINT"), "warn")
		return
	if _is_online_mode():
		AudioManager.play_meld_open()
		_highlighted_meld_ids.clear()
		_clear_hint_banner()
		_record_online_move_telemetry("open_series")
		OnlineClient.submit_game_action("okey101", {"type": "open_series", "melds": groups})
		return
	var raw := String(_bridge.call("open_101_series_json", JSON.stringify(groups)))
	var parsed := _parse_json_dict(raw)
	if bool(parsed.get("ok", false)):
		AudioManager.play_meld_open()
		_highlighted_meld_ids.clear()
		_clear_hint_banner()
		_snapshot = parsed
		_render_snapshot()
		_set_banner_localized(func() -> String: return tr("TABLE_101_OPENED_SERIES"), "ok")
	else:
		AudioManager.play_guard_warn()
		_set_banner(String(parsed.get("error", "")), "warn")


func _on_open_pairs_pressed() -> void:
	_open_pairs_button.release_focus()
	if _bridge == null:
		return
	var pairs := _rack_view.collect_contiguous_pairs()
	if pairs.is_empty():
		AudioManager.play_guard_warn()
		_set_banner_localized(func() -> String: return tr("TABLE_101_GROUP_PAIRS_HINT"), "warn")
		return
	if _is_online_mode():
		AudioManager.play_meld_open()
		_highlighted_meld_ids.clear()
		_clear_hint_banner()
		_record_online_move_telemetry("open_pairs")
		OnlineClient.submit_game_action("okey101", {"type": "open_pairs", "pairs": pairs})
		return
	var raw := String(_bridge.call("open_101_pairs_json", JSON.stringify(pairs)))
	var parsed := _parse_json_dict(raw)
	if bool(parsed.get("ok", false)):
		AudioManager.play_meld_open()
		_highlighted_meld_ids.clear()
		_clear_hint_banner()
		_snapshot = parsed
		_render_snapshot()
		_set_banner_localized(func() -> String: return tr("TABLE_101_OPENED_PAIRS"), "ok")
	else:
		AudioManager.play_guard_warn()
		_set_banner(String(parsed.get("error", "")), "warn")


func _on_lay_off_focused_pressed() -> void:
	_lay_off_button.release_focus()
	var focused_id := _rack_view.get_focused_tile_id()
	if focused_id < 0 or _focused_guard_report.is_empty():
		return
	var targets: Array = _focused_guard_report.get("playable_targets", [])
	if targets.is_empty():
		return
	var first_target: Dictionary = targets[0]
	var meld_id := int(first_target.get("meld_id", -1))
	var placement := String(first_target.get("placement", "auto"))
	_perform_lay_off(focused_id, meld_id, placement)


func _on_table_meld_clicked(meld_id: int) -> void:
	var focused_id := _rack_view.get_focused_tile_id()
	if focused_id < 0:
		AudioManager.play_guard_warn()
		_set_banner_localized(func() -> String: return tr("TABLE_BANNER_SELECT_TILE_FIRST"), "warn")
		return
	_perform_lay_off(focused_id, meld_id, "auto")


func _perform_lay_off(tile_id: int, meld_id: int, placement: String) -> void:
	if _bridge == null or tile_id < 0 or meld_id < 0:
		return
	if _is_online_mode():
		var resolved_placement := placement
		if resolved_placement == "auto":
			resolved_placement = ""
			for target in _focused_guard_report.get("playable_targets", []):
				if target is Dictionary and int(target.get("meld_id", -1)) == meld_id:
					resolved_placement = String(target.get("placement", ""))
					break
		if resolved_placement.is_empty():
			AudioManager.play_guard_warn()
			_set_banner_localized(func() -> String: return tr("ONLINE_ERR_INVALID_LAYOFF"), "warn")
			return
		AudioManager.play_meld_open()
		_highlighted_meld_ids.clear()
		_recommended_tile_id = -1
		_clear_hint_banner()
		_record_online_move_telemetry("lay_off")
		OnlineClient.submit_game_action("okey101", {
			"type": "lay_off",
			"tile_id": tile_id,
			"target_meld_id": meld_id,
			"placement": resolved_placement,
		})
		return
	var raw := String(_bridge.call("lay_off_101_json", tile_id, meld_id, placement))
	var parsed := _parse_json_dict(raw)
	if bool(parsed.get("ok", false)):
		AudioManager.play_meld_open()
		_highlighted_meld_ids.clear()
		_recommended_tile_id = -1
		_clear_hint_banner()
		_snapshot = parsed
		_render_snapshot()
		_set_banner_localized(func() -> String: return tr("TABLE_101_LAID_OFF") % meld_id, "ok")
	else:
		AudioManager.play_guard_warn()
		_set_banner(String(parsed.get("error", "")), "warn")


func _on_sort_runs_pressed() -> void:
	_sort_runs_button.release_focus()
	if _bridge == null:
		return
	var sort_fn := "sort_online_rack_json" if _is_online_mode() else "sort_rack_json"
	var raw := String(_bridge.call(sort_fn, "runs"))
	var parsed := _parse_json_dict(raw)
	if bool(parsed.get("ok", false)):
		AudioManager.play_tile_sort()
		_snapshot = parsed
		_render_snapshot()
		_set_banner_localized(func() -> String: return tr("TABLE_BANNER_SORTED_RUNS"), "info")


func _on_sort_sets_pressed() -> void:
	_sort_sets_button.release_focus()
	if _bridge == null:
		return
	var sort_fn := "sort_online_rack_json" if _is_online_mode() else "sort_rack_json"
	var raw := String(_bridge.call(sort_fn, "sets"))
	var parsed := _parse_json_dict(raw)
	if bool(parsed.get("ok", false)):
		AudioManager.play_tile_sort()
		_snapshot = parsed
		_render_snapshot()
		_set_banner_localized(func() -> String: return tr("TABLE_BANNER_SORTED_SETS"), "info")


func _on_hint_pressed() -> void:
	_hint_button.release_focus()
	if _bridge == null:
		return
	var hint_fn := "get_online_hint_json" if _is_online_mode() else "get_hint_json"
	var raw := String(_bridge.call(hint_fn))
	var parsed := _parse_json_dict(raw)
	if not bool(parsed.get("ok", false)):
		AudioManager.play_guard_warn()
		_set_banner(String(parsed.get("error", "")), "warn")
		return

	AudioManager.play_tile_select()
	_last_hint_data = parsed

	var rec_val: Variant = parsed.get("recommended_tile_id", null)
	_recommended_tile_id = int(rec_val) if rec_val != null else -1
	_rack_view.set_recommended_tile(_recommended_tile_id)
	if _recommended_tile_id >= 0:
		_rack_view.focus_tile_by_id(_recommended_tile_id)

	_highlighted_meld_ids.clear()
	var melds: Array = parsed.get("playable_meld_ids", [])
	for mid in melds:
		_highlighted_meld_ids[int(mid)] = true
	if _variant_id == "okey101":
		_render_101_table_melds()

	_refresh_hint_banner_text()
	_hint_banner_panel.visible = true


func _refresh_hint_banner_text() -> void:
	if _last_hint_data.is_empty():
		return
	var is_tr := I18nManager.get_locale() == "tr"
	var summary := String(_last_hint_data.get("summary_tr", "")) if is_tr else String(_last_hint_data.get("summary_en", ""))
	if summary.strip_edges().is_empty():
		var hint_key := String(_last_hint_data.get("hint_key", "HINT_DISCARD_SAFE"))
		summary = tr(hint_key)
		if hint_key == "HINT_101_AVOID_RISKY":
			summary = summary % int(_last_hint_data.get("risky_count", 0))

	_hint_title_label.text = "%s:" % tr("HINT_BANNER_TITLE")
	_hint_summary_label.text = summary
	var confidence := int(_last_hint_data.get("confidence", 0))
	if confidence > 0:
		_hint_confidence_label.text = tr("HINT_CONFIDENCE_FORMAT") % confidence
		_hint_confidence_label.visible = true
	else:
		_hint_confidence_label.visible = false


func _clear_hint_banner() -> void:
	_last_hint_data = {}
	_hint_banner_panel.visible = false


func _on_shortcuts_help_pressed() -> void:
	AudioManager.play_tile_select()
	_shortcuts_help_button.release_focus()
	_shortcuts_overlay.call("toggle_overlay")


func _on_opponent_step_timeout() -> void:
	if _bridge == null or _snapshot.is_empty():
		return
	var current_turn_is_human := bool(_snapshot.get("current_turn_is_human", false))
	var phase := String(_snapshot.get("turn_phase", "finished"))
	if current_turn_is_human or phase == "finished":
		return

	var actor_seat := String(_snapshot.get("current_turn", ""))
	var prev_stock := int(_snapshot.get("stock_remaining", 0))
	var prev_melds := (_snapshot.get("table_melds", []) as Array).size() + (_snapshot.get("table_pairs", []) as Array).size()
	var raw := String(_bridge.call("step_ai_turn_json"))
	var parsed := _parse_json_dict(raw)
	if bool(parsed.get("ok", false)):
		_snapshot = parsed.get("snapshot", _snapshot)
		var next_phase := String(_snapshot.get("turn_phase", ""))
		var next_stock := int(_snapshot.get("stock_remaining", 0))
		var next_melds := (_snapshot.get("table_melds", []) as Array).size() + (_snapshot.get("table_pairs", []) as Array).size()
		if next_phase != "finished":
			if next_melds > prev_melds:
				AudioManager.play_meld_open()
			else:
				AudioManager.play_tile_discard()
			var action_note := tr("OPPONENT_ACTION_DISCARDED")
			if next_melds > prev_melds:
				action_note = tr("OPPONENT_ACTION_OPENED_MELD")
			elif next_stock < prev_stock:
				action_note = tr("OPPONENT_ACTION_DREW_STOCK")
			else:
				action_note = tr("OPPONENT_ACTION_DREW_DISCARD")
			if not actor_seat.is_empty() and actor_seat != _resolve_viewer_seat():
				var slot := _seat_to_visual_slot(actor_seat)
				_show_slot_chat_bubble(slot, action_note)
				_chat_bubble_timers[slot] = 2.2
		_render_snapshot()


# -----------------------------------------------------------------------------
# Formatting helpers
# -----------------------------------------------------------------------------

func _is_viewer_opened() -> bool:
	var viewer_seat := _resolve_viewer_seat()
	var seat_entry := _find_seat_entry(viewer_seat)
	return bool(seat_entry.get("has_opened", false))


func _format_turn_status(seat_str: String, seat_display_name: String, phase: String, turn_num: int) -> String:
	var seat_name := seat_display_name if not seat_display_name.is_empty() else tr(String(SEAT_LABEL_KEYS.get(seat_str, seat_str)))
	var phase_text := tr("PHASE_MUST_DRAW")
	if phase == "must_discard":
		phase_text = tr("PHASE_MUST_DISCARD")
	elif phase == "finished":
		phase_text = tr("PHASE_FINISHED")
	return tr("TURN_STATUS_FORMAT") % [turn_num, seat_name, phase_text]


func _format_seat_meta(seat_data: Dictionary, is_101: bool) -> String:
	var tiles := int(seat_data.get("tile_count", 0))
	var score := int(seat_data.get("score", 0))
	if is_101:
		var open_tag := tr("SEAT_OPENED_TAG") if bool(seat_data.get("has_opened", false)) else tr("SEAT_UNOPENED_TAG")
		var pen := int(seat_data.get("in_round_penalties", 0))
		if pen > 0:
			return "%d %s • %s • +%d" % [tiles, tr("CORE_TILES_UNIT"), open_tag, pen]
		return "%d %s • %s" % [tiles, tr("CORE_TILES_UNIT"), open_tag]
	return "%d %s • %s: %d" % [tiles, tr("CORE_TILES_UNIT"), tr("SCORE_LABEL"), score]


func _format_face(face: Dictionary) -> String:
	var color_key := String(face.get("color", ""))
	var number := int(face.get("number", 0))
	var color_label := tr(String(COLOR_LABEL_KEYS.get(color_key, color_key)))
	if ThemeManager.is_colorblind_mode():
		return "%s %s %d" % [ThemeManager.get_tile_symbol(color_key), color_label, number]
	return "%s %d" % [color_label, number]


func _format_tile_data(tile_data: Dictionary) -> String:
	if bool(tile_data.get("is_false_okey", false)):
		var okey_face: Dictionary = _snapshot.get("okey_face", {})
		if not okey_face.is_empty():
			return tr("TILE_FALSE_OKEY_AS") % _format_face(okey_face)
		return tr("TILE_FALSE_OKEY")
	var base := _format_face(tile_data)
	if bool(tile_data.get("is_real_okey", false)):
		return "%s (%s)" % [base, tr("TILE_REAL_OKEY")]
	return base


func _collect_rack_tile_ids(snap: Dictionary) -> Dictionary:
	var ids: Dictionary = {}
	var rows: Array = snap.get("south_rack_slots", [])
	for row_arr in rows:
		if row_arr is Array:
			for entry in row_arr:
				if entry is Dictionary:
					var tid := int(entry.get("id", -1))
					if tid >= 0:
						ids[tid] = true
	return ids


func _find_added_tile_id(prev_ids: Dictionary, next_snap: Dictionary) -> int:
	var added_id := -1
	var added_count := 0
	var next_ids := _collect_rack_tile_ids(next_snap)
	for tid in next_ids.keys():
		if not prev_ids.has(tid):
			added_id = int(tid)
			added_count += 1
	return added_id if added_count == 1 else -1


func _render_round_outcome_banner() -> void:
	var outcome: Variant = _snapshot.get("outcome", null)
	if not (outcome is Dictionary):
		_set_banner_localized(func() -> String: return tr("ROUND_FINISHED_GENERIC"), "ok")
		return
	var inner: Variant = outcome.get("outcome", {})
	if inner is Dictionary:
		var kind := String(inner.get("outcome", ""))
		if kind == "won" or kind == "win":
			var winner := String(inner.get("winner", "south"))
			var seat_info := _find_seat_entry(winner)
			var winner_name := String(seat_info.get("display_name", "")).strip_edges()
			if winner_name.is_empty():
				winner_name = tr(String(SEAT_LABEL_KEYS.get(winner, winner)))
			var banner_tone := "ok" if _did_viewer_win_snapshot() else "warn"
			_set_banner_localized(func() -> String: return tr("ROUND_FINISHED_WINNER") % winner_name, banner_tone)
			return
		if kind == "draw_stock_exhausted" or kind == "draw":
			_set_banner_localized(func() -> String: return tr("ROUND_FINISHED_DRAW"), "warn")
			return
	_set_banner_localized(func() -> String: return tr("ROUND_FINISHED_GENERIC"), "ok")


func _set_banner_localized(builder: Callable, tone: String = "info") -> void:
	_banner_builder = builder
	_apply_banner_visual(String(builder.call()), tone)


func _refresh_banner_text() -> void:
	if _banner_builder.is_valid():
		_apply_banner_visual(String(_banner_builder.call()), _banner_tone)


func _set_banner(message: String, tone: String = "info") -> void:
	_banner_builder = Callable()
	_apply_banner_visual(message, tone)


func _apply_banner_visual(message: String, tone: String = "info") -> void:
	_banner_tone = tone
	_status_banner_label.text = message
	var border_color := ThemeManager.COLOR_UI_BORDER
	var text_color := ThemeManager.COLOR_TEXT_PRIMARY
	match tone:
		"ok":
			border_color = ThemeManager.COLOR_STATUS_OK
			text_color = ThemeManager.COLOR_STATUS_OK
		"warn":
			border_color = ThemeManager.COLOR_STATUS_WARN
			text_color = ThemeManager.COLOR_STATUS_WARN
		"danger":
			border_color = ThemeManager.COLOR_STATUS_DANGER
			text_color = ThemeManager.COLOR_STATUS_DANGER
	_status_banner_panel.add_theme_stylebox_override(
		"panel",
		ThemeManager.create_badge_stylebox(ThemeManager.COLOR_UI_PANEL, border_color)
	)
	_status_banner_label.add_theme_color_override("font_color", text_color)


func _parse_json_dict(raw: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(raw)
	return parsed if parsed is Dictionary else {"ok": false, "error": "Invalid JSON response"}


# -----------------------------------------------------------------------------
# Online Match Sync, Seat Badges, Connection Status, Quick Chat & Achievements
# -----------------------------------------------------------------------------

func _sync_from_online_client() -> void:
	if _bridge == null:
		return
	var table_snap := OnlineClient.get_current_table()
	var player_view := OnlineClient.get_last_player_view()
	if table_snap.is_empty() or player_view.is_empty():
		return

	var raw := String(_bridge.call(
		"sync_online_match_view_json",
		JSON.stringify(table_snap),
		JSON.stringify(player_view)
	))
	var parsed := _parse_json_dict(raw)
	if not bool(parsed.get("ok", false)):
		_set_banner(String(parsed.get("error", tr("TABLE_SESSION_ERROR"))), "danger")
		return

	var prev_ids := _collect_rack_tile_ids(_snapshot)
	_snapshot = parsed
	if not prev_ids.is_empty():
		var newly_drawn := _find_added_tile_id(prev_ids, _snapshot)
		if newly_drawn >= 0:
			_rack_view.set_newly_drawn_tile(newly_drawn)
	_online_turn_deadline_ms = OnlineClient.get_last_turn_deadline_ms()
	_configure_online_quick_chat(table_snap)
	_configure_online_telemetry_from_table(table_snap)
	_render_snapshot()
	_update_online_timer_and_ping(true)


func _update_online_timer_and_ping(force_refresh: bool = false) -> void:
	if not _is_online_mode():
		_online_timer_badge.visible = false
		_online_ping_label.visible = false
		return

	var phase := String(_snapshot.get("turn_phase", ""))
	if phase == "finished" or _online_turn_deadline_ms <= 0:
		_online_timer_badge.visible = false
		_last_displayed_timer_sec = -1
		_last_displayed_timer_tier = ""
	else:
		var now_unix_ms := int(Time.get_unix_time_from_system() * 1000.0)
		var remaining_ms := maxi(0, _online_turn_deadline_ms - now_unix_ms)
		var remaining_sec := int(ceil(float(remaining_ms) / 1000.0))
		var tier := "normal"
		if remaining_sec <= 5:
			tier = "danger"
		elif remaining_sec <= 10:
			tier = "warn"
		_online_timer_badge.visible = true
		if force_refresh or remaining_sec != _last_displayed_timer_sec or tier != _last_displayed_timer_tier:
			_last_displayed_timer_sec = remaining_sec
			_last_displayed_timer_tier = tier
			_online_timer_label.text = tr("ONLINE_TURN_TIMER_FMT") % remaining_sec
			var accent := ThemeManager.COLOR_TILE_IVORY
			var border := ThemeManager.COLOR_UI_BORDER
			if tier == "danger":
				accent = ThemeManager.COLOR_STATUS_DANGER
				border = ThemeManager.COLOR_STATUS_DANGER
			elif tier == "warn":
				accent = ThemeManager.COLOR_STATUS_WARN
				border = ThemeManager.COLOR_STATUS_WARN
			_online_timer_label.add_theme_color_override("font_color", accent)
			_online_timer_badge.add_theme_stylebox_override(
				"panel",
				ThemeManager.create_badge_stylebox(ThemeManager.COLOR_UI_BASE, border)
			)

	var rtt_ms := OnlineClient.get_last_rtt_ms()
	if rtt_ms < 0:
		_online_ping_label.visible = false
		_last_displayed_rtt_ms = -1
	else:
		_online_ping_label.visible = true
		if force_refresh or rtt_ms != _last_displayed_rtt_ms:
			_last_displayed_rtt_ms = rtt_ms
			_online_ping_label.text = tr("ONLINE_PING_FMT") % rtt_ms
			var ping_color := ThemeManager.COLOR_STATUS_OK
			if rtt_ms >= 250:
				ping_color = ThemeManager.COLOR_STATUS_DANGER
			elif rtt_ms >= 100:
				ping_color = ThemeManager.COLOR_STATUS_WARN
			_online_ping_label.add_theme_color_override("font_color", ping_color)


func _configure_online_quick_chat(table_snap: Dictionary) -> void:
	var names := {}
	for seat_entry in table_snap.get("seats", []):
		if not (seat_entry is Dictionary):
			continue
		var seat_id := String(seat_entry.get("seat", "")).to_lower()
		var occ: Dictionary = seat_entry.get("occupant", {})
		var occ_type := String(occ.get("type", "empty"))
		if occ_type == "human":
			names[seat_id] = String(occ.get("username", seat_id.capitalize()))
		elif occ_type == "ai_bot":
			names[seat_id] = tr("ONLINE_AI_BOT_LABEL")
		else:
			names[seat_id] = tr(String(SEAT_LABEL_KEYS.get(seat_id, seat_id)))
	_quick_chat_panel.call("configure_seats", _resolve_viewer_seat(), names)


func _render_online_seat_overlays(bottom_key: String, right_key: String, top_key: String, left_key: String) -> void:
	var table_snap := OnlineClient.get_current_table()
	var occ_by_seat := {}
	for entry in table_snap.get("seats", []):
		if entry is Dictionary:
			occ_by_seat[String(entry.get("seat", "")).to_lower()] = entry.get("occupant", {})
	var conn_statuses := OnlineClient.get_seat_connection_statuses()

	_apply_online_seat_badges(bottom_key, occ_by_seat, conn_statuses, _south_rarest_badge, _south_rarest_badge_label, _south_conn_badge, _south_conn_badge_label)
	_apply_online_seat_badges(right_key, occ_by_seat, conn_statuses, _east_rarest_badge, _east_rarest_badge_label, _east_conn_badge, _east_conn_badge_label)
	_apply_online_seat_badges(top_key, occ_by_seat, conn_statuses, _north_rarest_badge, _north_rarest_badge_label, _north_conn_badge, _north_conn_badge_label)
	_apply_online_seat_badges(left_key, occ_by_seat, conn_statuses, _west_rarest_badge, _west_rarest_badge_label, _west_conn_badge, _west_conn_badge_label)


func _apply_online_seat_badges(
	seat_key: String,
	occ_by_seat: Dictionary,
	conn_statuses: Dictionary,
	rarest_panel: PanelContainer,
	rarest_label: Label,
	conn_panel: PanelContainer,
	conn_label: Label
) -> void:
	var occ: Dictionary = occ_by_seat.get(seat_key, {})
	var occ_type := String(occ.get("type", "empty"))

	# 1) Rarest online achievement badge
	var badge_val: Variant = occ.get("rarest_badge", null) if occ_type == "human" else null
	if badge_val is Dictionary and not badge_val.is_empty():
		var formatted := OnlineClient.format_rarest_badge(badge_val)
		if bool(formatted.get("ok", false)):
			var ach_id := String(formatted.get("achievement_id", ""))
			var rarity := String(formatted.get("rarity", "common"))
			var pct_text := String(formatted.get("unlock_percentage_text", ""))
			var color := OnlineClient.get_rarity_color(rarity)
			rarest_panel.add_theme_stylebox_override(
				"panel",
				ThemeManager.create_badge_stylebox(ThemeManager.COLOR_UI_BASE, color)
			)
			rarest_label.add_theme_color_override("font_color", color)
			rarest_label.text = "★ %s (%s)" % [OnlineClient.get_achievement_title(ach_id), pct_text]
			rarest_panel.visible = true
		else:
			rarest_panel.visible = false
	else:
		rarest_panel.visible = false

	# 2) Connection / AI-takeover status badge
	var status_dict: Dictionary = conn_statuses.get(seat_key, {})
	var status_kind := String(status_dict.get("status", "connected"))
	if status_kind == "disconnected_grace":
		conn_panel.add_theme_stylebox_override(
			"panel",
			ThemeManager.create_badge_stylebox(ThemeManager.COLOR_UI_BASE, ThemeManager.COLOR_STATUS_WARN)
		)
		conn_label.add_theme_color_override("font_color", ThemeManager.COLOR_STATUS_WARN)
		conn_label.text = tr("ONLINE_SEAT_DISCONNECTED_GRACE")
		conn_panel.visible = true
	elif status_kind == "ai_takeover":
		conn_panel.add_theme_stylebox_override(
			"panel",
			ThemeManager.create_badge_stylebox(ThemeManager.COLOR_UI_BASE, ThemeManager.COLOR_STATUS_DANGER)
		)
		conn_label.add_theme_color_override("font_color", ThemeManager.COLOR_STATUS_DANGER)
		conn_label.text = tr("ONLINE_SEAT_AI_TAKEOVER")
		conn_panel.visible = true
	elif status_kind == "reclaimed":
		conn_panel.add_theme_stylebox_override(
			"panel",
			ThemeManager.create_badge_stylebox(ThemeManager.COLOR_UI_BASE, ThemeManager.COLOR_STATUS_OK)
		)
		conn_label.add_theme_color_override("font_color", ThemeManager.COLOR_STATUS_OK)
		conn_label.text = tr("ONLINE_SEAT_RECLAIMED")
		conn_panel.visible = true
	else:
		conn_panel.visible = false


func _update_online_reconnect_banner() -> void:
	if not _is_online_mode():
		_reconnect_banner_panel.visible = false
		return
	var state := OnlineClient.get_connection_state()
	if state == OnlineClient.CONN_RECONNECTING or state == OnlineClient.CONN_CONNECTING or state == OnlineClient.CONN_HANDSHAKING:
		_reconnect_banner_label.text = tr("ONLINE_RECONNECTING_BANNER")
		_reconnect_banner_panel.visible = true
	elif state == OnlineClient.CONN_DISCONNECTED:
		_reconnect_banner_label.text = tr("ONLINE_DISCONNECTED_BANNER")
		_reconnect_banner_panel.visible = true
	else:
		_reconnect_banner_panel.visible = false


func _on_online_match_state_synced(_table_id: String, _turn_seq: int, _view: Dictionary, deadline_ms: int) -> void:
	_online_turn_deadline_ms = deadline_ms
	_sync_from_online_client()


func _on_online_reconnected(_table_snap: Dictionary, _your_seat: String, _turn_seq: int, _view: Dictionary, deadline_ms: int) -> void:
	_reconnect_banner_panel.visible = false
	_online_turn_deadline_ms = deadline_ms
	_sync_from_online_client()
	_set_banner_localized(func() -> String: return tr("ONLINE_RECONNECTED_BANNER"), "ok")
	AudioManager.play_meld_open()


func _on_online_table_updated(_table_snap: Dictionary) -> void:
	_sync_from_online_client()


func _on_online_player_connection_changed(_table_id: String, seat: String, status: Dictionary) -> void:
	var viewer_seat := _resolve_viewer_seat()
	_render_online_seat_overlays(
		viewer_seat,
		_seat_offset(viewer_seat, 1),
		_seat_offset(viewer_seat, 2),
		_seat_offset(viewer_seat, 3)
	)
	var status_kind := String(status.get("status", ""))
	var seat_name := tr(String(SEAT_LABEL_KEYS.get(seat, seat)))
	if status_kind == "disconnected_grace":
		_set_banner_localized(func() -> String: return tr("ONLINE_BANNER_SEAT_GRACE") % seat_name, "warn")
	elif status_kind == "ai_takeover":
		_set_banner_localized(func() -> String: return tr("ONLINE_BANNER_SEAT_AI_TAKEOVER") % seat_name, "warn")
	elif status_kind == "reclaimed":
		_set_banner_localized(func() -> String: return tr("ONLINE_BANNER_SEAT_RECLAIMED") % seat_name, "ok")


func _on_online_quick_chat_received(payload: Dictionary) -> void:
	var from_seat := String(payload.get("from_seat", "")).to_lower()
	if OnlineClient.is_seat_muted(from_seat):
		return
	var phrase_id := String(payload.get("phrase", ""))
	var phrase_text := OnlineClient.get_phrase_text(phrase_id)
	var slot := _seat_to_visual_slot(from_seat)
	_show_slot_chat_bubble(slot, phrase_text)
	AudioManager.play_tile_select()


func _seat_to_visual_slot(seat_key: String) -> String:
	var viewer := _resolve_viewer_seat()
	if seat_key == viewer:
		return "bottom"
	if seat_key == _seat_offset(viewer, 1):
		return "right"
	if seat_key == _seat_offset(viewer, 2):
		return "top"
	return "left"


func _show_slot_chat_bubble(slot: String, text: String) -> void:
	match slot:
		"top":
			_north_chat_bubble_label.text = text
		"left":
			_west_chat_bubble_label.text = text
		"right":
			_east_chat_bubble_label.text = text
		_:
			_south_chat_bubble_label.text = text
	_set_slot_chat_bubble_visible(slot, true)
	_chat_bubble_timers[slot] = 3.6


func _set_slot_chat_bubble_visible(slot: String, is_visible: bool) -> void:
	match slot:
		"top":
			_north_chat_bubble.visible = is_visible
		"left":
			_west_chat_bubble.visible = is_visible
		"right":
			_east_chat_bubble.visible = is_visible
		_:
			_south_chat_bubble.visible = is_visible


func _on_online_achievements_unlocked(unlocks: Array, _updated_badge: Dictionary) -> void:
	if unlocks.is_empty():
		return
	var titles := PackedStringArray()
	for item in unlocks:
		if item is Dictionary:
			var ach_id := String(item.get("achievement_id", ""))
			if not ach_id.is_empty():
				titles.append(OnlineClient.get_achievement_title(ach_id))
	if titles.is_empty():
		return
	_achievement_toast_title_label.text = "★ %s" % tr("ACH_UNLOCKED_TOAST_TITLE")
	_achievement_toast_body_label.text = ", ".join(titles)
	_achievement_toast_panel.visible = true
	_achievement_toast_timer = 5.0
	if ThemeManager.is_reduced_motion():
		_achievement_toast_panel.modulate = Color(1, 1, 1, 1)
	else:
		_achievement_toast_panel.modulate = Color(1, 1, 1, 0)
		var tw := create_tween()
		tw.tween_property(_achievement_toast_panel, "modulate:a", 1.0, 0.25)
	AudioManager.play_round_win()
	var viewer_seat := _resolve_viewer_seat()
	_render_online_seat_overlays(
		viewer_seat,
		_seat_offset(viewer_seat, 1),
		_seat_offset(viewer_seat, 2),
		_seat_offset(viewer_seat, 3)
	)


func _hide_achievement_toast() -> void:
	if ThemeManager.is_reduced_motion():
		_achievement_toast_panel.visible = false
		return
	var tw := create_tween()
	tw.tween_property(_achievement_toast_panel, "modulate:a", 0.0, 0.25)
	tw.tween_callback(func() -> void:
		_achievement_toast_panel.visible = false
	)


func _on_online_connection_state_changed(state: String, _detail: String) -> void:
	if state == OnlineClient.CONN_DISCONNECTED or state == OnlineClient.CONN_RECONNECTING:
		_flush_online_telemetry_if_ready(true)
	_update_online_reconnect_banner()


func _on_online_protocol_error(payload: Dictionary) -> void:
	AudioManager.play_guard_warn()
	_set_banner(OnlineClient.format_error_message(payload), "danger")


func _on_online_table_left(_table_id: String) -> void:
	_reset_telemetry_offline(true)
	get_tree().change_scene_to_file(ONLINE_LOBBY_SCENE_PATH)


# -----------------------------------------------------------------------------
# Strictly Online-Only Desktop Telemetry (`libreokey-telemetry`, ZERO Offline)
# -----------------------------------------------------------------------------

func _reset_telemetry_offline(flush_before_reset: bool = false) -> void:
	if flush_before_reset and _telemetry_online_active:
		_flush_online_telemetry_if_ready(true)
	_telemetry_online_active = false
	_telemetry_configured_table_id = ""
	_telemetry_turn_started_ms = 0
	_telemetry_last_turn_key = ""
	_last_pointer_sample_ms = 0
	if _bridge != null:
		_bridge.call("telemetry_set_offline")


func _configure_online_telemetry_from_table(table_snap: Dictionary) -> void:
	if not _is_online_mode() or _bridge == null:
		_reset_telemetry_offline(false)
		return
	if String(_snapshot.get("turn_phase", "")) == "finished":
		return
	var table_kind := String(table_snap.get("kind", "")).to_lower()
	var table_id := String(table_snap.get("table_id", OnlineClient.get_active_table_id())).strip_edges()
	# Friend tables and non-eligible tables stay strictly offline (matching server policy).
	if table_kind != "public_casual" and table_kind != "ranked":
		_reset_telemetry_offline(false)
		return
	if _telemetry_online_active and _telemetry_configured_table_id == table_id:
		return
	var seat := OnlineClient.get_your_seat().strip_edges().to_lower()
	if seat.is_empty():
		seat = _resolve_viewer_seat().to_lower()
	var match_id := String(table_snap.get("match_id", table_id)).strip_edges()
	var raw := String(_bridge.call(
		"telemetry_configure_online",
		"online",
		table_kind,
		table_id,
		match_id,
		seat
	))
	var parsed := _parse_json_dict(raw)
	if bool(parsed.get("ok", false)) and bool(parsed.get("active", false)):
		_telemetry_online_active = true
		_telemetry_configured_table_id = table_id
		_telemetry_turn_started_ms = 0
		_telemetry_last_turn_key = ""
		_last_pointer_sample_ms = 0
	else:
		_telemetry_online_active = false
		_telemetry_configured_table_id = ""


func _record_online_pointer_event(event: InputEvent) -> void:
	if not _is_online_mode() or not _telemetry_online_active or _bridge == null:
		return
	if event is InputEventMouseMotion:
		var now_ms := Time.get_ticks_msec()
		if _last_pointer_sample_ms > 0 and (now_ms - _last_pointer_sample_ms) > POINTER_STROKE_GAP_MS:
			_bridge.call("telemetry_commit_pointer_stroke")
		if _last_pointer_sample_ms == 0 or (now_ms - _last_pointer_sample_ms) >= POINTER_SAMPLE_INTERVAL_MS:
			_last_pointer_sample_ms = now_ms
			var motion := event as InputEventMouseMotion
			_bridge.call("telemetry_record_pointer_point", motion.position.x, motion.position.y, now_ms)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		var now_ms := Time.get_ticks_msec()
		_last_pointer_sample_ms = now_ms
		_bridge.call("telemetry_record_pointer_point", mb.position.x, mb.position.y, now_ms)
		_bridge.call("telemetry_commit_pointer_stroke")


func _record_online_move_telemetry(action_kind: String) -> void:
	if not _is_online_mode() or not _telemetry_online_active or _bridge == null:
		return
	_bridge.call("telemetry_commit_pointer_stroke")
	var now_ms := Time.get_ticks_msec()
	var think_ms := maxi(0, now_ms - _telemetry_turn_started_ms) if _telemetry_turn_started_ms > 0 else 0
	var turn_seq := OnlineClient.get_last_turn_seq()
	_bridge.call("telemetry_record_move", turn_seq, think_ms, action_kind)
	_telemetry_turn_started_ms = now_ms
	_flush_online_telemetry_if_ready(false)


func _flush_online_telemetry_if_ready(force: bool) -> void:
	if not _is_online_mode() or not _telemetry_online_active or _bridge == null:
		return
	_bridge.call("telemetry_commit_pointer_stroke")
	if not force and not bool(_bridge.call("telemetry_should_flush", TELEMETRY_FLUSH_MOVE_THRESHOLD)):
		return
	var raw := String(_bridge.call("telemetry_flush_batch_json"))
	var parsed := _parse_json_dict(raw)
	if bool(parsed.get("ok", false)) and bool(parsed.get("has_batch", false)):
		var batch_json := String(parsed.get("batch_json", "")).strip_edges()
		if not batch_json.is_empty():
			OnlineClient.submit_online_telemetry_batch(batch_json)
