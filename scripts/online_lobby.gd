extends Control
## Online Lobby, Public Table Browser, Friend Table (`OKY-XXXX`) Creator &
## Waiting Room, plus 27-entry Achievements Drawer (`online_lobby.tscn`).

const MAIN_SCENE_PATH := "res://scenes/main.tscn"
const ONLINE_AUTH_SCENE_PATH := "res://scenes/online_auth.tscn"
const GAME_TABLE_SCENE_PATH := "res://scenes/game_table.tscn"

const SEAT_PORTRAIT_FALLBACKS := {
	"south": "avatar_amber",
	"east": "avatar_cobalt",
	"north": "avatar_crimson",
	"west": "avatar_emerald",
}

@onready var _back_main_button: Button = %BackMainButton
@onready var _profile_portrait_frame: PanelContainer = %ProfilePortraitFrame
@onready var _profile_portrait_tex: TextureRect = %ProfilePortraitTex
@onready var _profile_username_label: Label = %ProfileUsernameLabel
@onready var _server_badge_panel: PanelContainer = %ServerBadgePanel
@onready var _server_badge_label: Label = %ServerBadgeLabel
@onready var _rarest_badge_panel: PanelContainer = %RarestBadgePanel
@onready var _rarest_badge_label: Label = %RarestBadgeLabel
@onready var _profile_server_sub_label: Label = %ProfileServerSubLabel
@onready var _achievements_drawer_button: Button = %AchievementsDrawerButton
@onready var _switch_server_button: Button = %SwitchServerButton
@onready var _sign_out_button: Button = %SignOutButton
@onready var _lang_tr_button: Button = %LangTrButton
@onready var _lang_en_button: Button = %LangEnButton

@onready var _lobby_feedback_banner: PanelContainer = %LobbyFeedbackBanner
@onready var _lobby_feedback_label: Label = %LobbyFeedbackLabel
@onready var _lobby_columns_hbox: HBoxContainer = %LobbyColumnsHBox

@onready var _browser_title_label: Label = %BrowserTitleLabel
@onready var _refresh_tables_button: Button = %RefreshTablesButton
@onready var _filter_variant_option: OptionButton = %FilterVariantOption
@onready var _filter_mode_option: OptionButton = %FilterModeOption
@onready var _filter_search_input: LineEdit = %FilterSearchInput
@onready var _filter_hide_full_check: CheckBox = %FilterHideFullCheck
@onready var _filter_hide_password_check: CheckBox = %FilterHidePasswordCheck
@onready var _tables_list_vbox: VBoxContainer = %TablesListVBox

@onready var _join_code_title_label: Label = %JoinCodeTitleLabel
@onready var _join_room_code_input: LineEdit = %JoinRoomCodeInput
@onready var _join_code_password_input: LineEdit = %JoinCodePasswordInput
@onready var _join_by_code_button: Button = %JoinByCodeButton

@onready var _create_table_title_label: Label = %CreateTableTitleLabel
@onready var _kind_public_button: Button = %KindPublicButton
@onready var _kind_friend_button: Button = %KindFriendButton
@onready var _create_name_input: LineEdit = %CreateNameInput
@onready var _create_classic_button: Button = %CreateClassicButton
@onready var _create_101_non_fold_button: Button = %Create101NonFoldButton
@onready var _create_101_fold_button: Button = %Create101FoldButton
@onready var _create_solo_button: Button = %CreateSoloButton
@onready var _create_partnership_button: Button = %CreatePartnershipButton
@onready var _classic_score_row: HBoxContainer = %ClassicScoreRow
@onready var _classic_score_label: Label = %ClassicScoreLabel
@onready var _classic_score_spin: SpinBox = %ClassicScoreSpin
@onready var _create_fill_ai_check: CheckBox = %CreateFillAiCheck
@onready var _create_ai_difficulty_option: OptionButton = %CreateAiDifficultyOption
@onready var _create_password_input: LineEdit = %CreatePasswordInput
@onready var _create_table_submit_button: Button = %CreateTableSubmitButton

@onready var _waiting_room_panel: PanelContainer = %WaitingRoomPanel
@onready var _waiting_table_name_label: Label = %WaitingTableNameLabel
@onready var _waiting_table_rules_label: Label = %WaitingTableRulesLabel
@onready var _room_code_share_panel: PanelContainer = %RoomCodeSharePanel
@onready var _room_code_share_label: Label = %RoomCodeShareLabel
@onready var _copy_room_code_button: Button = %CopyRoomCodeButton
@onready var _waiting_seats_grid: GridContainer = %WaitingSeatsGrid
@onready var _waiting_hint_label: Label = %WaitingHintLabel
@onready var _leave_table_button: Button = %LeaveTableButton
@onready var _start_match_button: Button = %StartMatchButton

@onready var _achievements_overlay: ColorRect = %AchievementsOverlay
@onready var _achievements_title_label: Label = %AchievementsTitleLabel
@onready var _close_achievements_button: Button = %CloseAchievementsButton
@onready var _ach_filter_all_button: Button = %AchFilterAllButton
@onready var _ach_filter_online_button: Button = %AchFilterOnlineButton
@onready var _ach_filter_local_button: Button = %AchFilterLocalButton
@onready var _achievements_list_vbox: VBoxContainer = %AchievementsListVBox

@onready var _password_overlay: ColorRect = %PasswordOverlay
@onready var _password_modal_title: Label = %PasswordModalTitle
@onready var _password_modal_input: LineEdit = %PasswordModalInput
@onready var _password_cancel_button: Button = %PasswordCancelButton
@onready var _password_confirm_button: Button = %PasswordConfirmButton

var _create_kind: String = "public_casual"
var _create_variant_id: String = "classic"
var _create_folding_mode: String = "non_folding"
var _create_play_mode: String = "solo"
var _ach_filter: String = "all"
var _cached_tables: Array = []
var _pending_password_table_id: String = ""
var _room_code_copied: bool = false


func _ready() -> void:
	if not OnlineClient.is_authenticated():
		call_deferred("_go_to_auth")
		return

	_apply_static_styles()
	_connect_ui_signals()
	_connect_online_signals()
	_rebuild_filter_options()
	_refresh_all_texts()
	_refresh_profile_header()
	_refresh_create_controls()

	if OnlineClient.has_active_match():
		call_deferred("_enter_online_game_table")
		return

	if not OnlineClient.get_current_table().is_empty():
		_show_waiting_room(OnlineClient.get_current_table())
	else:
		_show_browser_view()
		_request_table_list()


func _apply_static_styles() -> void:
	PortraitCatalog.style_portrait_frame(
		_profile_portrait_frame,
		_profile_portrait_tex,
		PortraitCatalog.get_player_portrait_id(),
		44,
		true
	)
	_profile_server_sub_label.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_MUTED)
	_waiting_table_rules_label.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_MUTED)
	_waiting_hint_label.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_MUTED)
	_room_code_share_panel.add_theme_stylebox_override(
		"panel",
		ThemeManager.create_badge_stylebox(ThemeManager.COLOR_TABLE_FELT_DEEP, ThemeManager.COLOR_STATUS_WARN)
	)
	_room_code_share_label.add_theme_color_override("font_color", ThemeManager.COLOR_TILE_IVORY)


func _connect_ui_signals() -> void:
	_back_main_button.pressed.connect(func() -> void:
		AudioManager.play_tile_select()
		get_tree().change_scene_to_file(MAIN_SCENE_PATH)
	)
	_lang_tr_button.pressed.connect(func() -> void: I18nManager.set_locale("tr"))
	_lang_en_button.pressed.connect(func() -> void: I18nManager.set_locale("en"))
	_achievements_drawer_button.pressed.connect(_open_achievements_drawer)
	_close_achievements_button.pressed.connect(func() -> void:
		AudioManager.play_tile_select()
		_achievements_overlay.visible = false
	)
	_switch_server_button.pressed.connect(func() -> void:
		AudioManager.play_tile_select()
		OnlineClient.disconnect_from_server(true)
		_go_to_auth()
	)
	_sign_out_button.pressed.connect(func() -> void:
		AudioManager.play_tile_select()
		OnlineClient.sign_out()
		_go_to_auth()
	)

	_refresh_tables_button.pressed.connect(func() -> void:
		AudioManager.play_tile_select()
		_request_table_list()
	)
	_filter_variant_option.item_selected.connect(func(_i: int) -> void: _request_table_list())
	_filter_mode_option.item_selected.connect(func(_i: int) -> void: _request_table_list())
	_filter_hide_full_check.toggled.connect(func(_b: bool) -> void: _request_table_list())
	_filter_hide_password_check.toggled.connect(func(_b: bool) -> void: _request_table_list())
	_filter_search_input.text_submitted.connect(func(_t: String) -> void: _request_table_list())

	_join_by_code_button.pressed.connect(_on_join_by_code_pressed)
	_join_room_code_input.text_submitted.connect(func(_t: String) -> void: _on_join_by_code_pressed())

	_kind_public_button.pressed.connect(func() -> void:
		AudioManager.play_tile_select()
		_create_kind = "public_casual"
		_refresh_create_controls()
	)
	_kind_friend_button.pressed.connect(func() -> void:
		AudioManager.play_tile_select()
		_create_kind = "friend_table"
		_refresh_create_controls()
	)
	_create_classic_button.pressed.connect(func() -> void:
		AudioManager.play_tile_select()
		_create_variant_id = "classic"
		_create_folding_mode = "non_folding"
		_refresh_create_controls()
	)
	_create_101_non_fold_button.pressed.connect(func() -> void:
		AudioManager.play_tile_select()
		_create_variant_id = "okey101"
		_create_folding_mode = "non_folding"
		_refresh_create_controls()
	)
	_create_101_fold_button.pressed.connect(func() -> void:
		AudioManager.play_tile_select()
		_create_variant_id = "okey101"
		_create_folding_mode = "folding"
		_refresh_create_controls()
	)
	_create_solo_button.pressed.connect(func() -> void:
		AudioManager.play_tile_select()
		_create_play_mode = "solo"
		_refresh_create_controls()
	)
	_create_partnership_button.pressed.connect(func() -> void:
		AudioManager.play_tile_select()
		_create_play_mode = "partnership"
		_refresh_create_controls()
	)
	_create_fill_ai_check.toggled.connect(func(enabled: bool) -> void:
		_create_ai_difficulty_option.disabled = not enabled
	)
	_create_table_submit_button.pressed.connect(_on_create_table_pressed)

	_copy_room_code_button.pressed.connect(_on_copy_room_code_pressed)
	_leave_table_button.pressed.connect(func() -> void:
		AudioManager.play_tile_select()
		OnlineClient.leave_table()
	)
	_start_match_button.pressed.connect(func() -> void:
		AudioManager.play_tile_select()
		OnlineClient.start_table_match()
	)

	_ach_filter_all_button.pressed.connect(func() -> void: _set_ach_filter("all"))
	_ach_filter_online_button.pressed.connect(func() -> void: _set_ach_filter("online"))
	_ach_filter_local_button.pressed.connect(func() -> void: _set_ach_filter("local"))

	_password_cancel_button.pressed.connect(func() -> void:
		_pending_password_table_id = ""
		_password_overlay.visible = false
	)
	_password_confirm_button.pressed.connect(_on_password_join_confirmed)
	_password_modal_input.text_submitted.connect(func(_t: String) -> void: _on_password_join_confirmed())

	I18nManager.locale_changed.connect(func(_loc: String) -> void:
		_rebuild_filter_options()
		_refresh_all_texts()
		_refresh_profile_header()
		_rebuild_tables_list()
		if _waiting_room_panel.visible:
			_show_waiting_room(OnlineClient.get_current_table())
		if _achievements_overlay.visible:
			_rebuild_achievements_list()
	)


func _connect_online_signals() -> void:
	OnlineClient.connection_state_changed.connect(_on_connection_state_changed)
	OnlineClient.table_list_received.connect(_on_table_list_received)
	OnlineClient.table_joined.connect(_on_table_joined)
	OnlineClient.table_updated.connect(_on_table_updated)
	OnlineClient.table_left.connect(_on_table_left)
	OnlineClient.match_state_synced.connect(_on_match_state_synced)
	OnlineClient.reconnected.connect(_on_reconnected)
	OnlineClient.achievements_unlocked.connect(_on_achievements_unlocked)
	OnlineClient.protocol_error.connect(_on_protocol_error)


func _rebuild_filter_options() -> void:
	var prev_var := _filter_variant_option.selected
	var prev_mode := _filter_mode_option.selected
	var prev_ai := _create_ai_difficulty_option.selected

	_filter_variant_option.clear()
	_filter_variant_option.add_item(tr("ONLINE_FILTER_ALL_VARIANTS"), 0)
	_filter_variant_option.add_item(tr("VARIANT_CLASSIC_NAME"), 1)
	_filter_variant_option.add_item(tr("VARIANT_101_NAME"), 2)
	_filter_variant_option.select(maxi(0, prev_var))

	_filter_mode_option.clear()
	_filter_mode_option.add_item(tr("ONLINE_FILTER_ALL_MODES"), 0)
	_filter_mode_option.add_item(tr("PLAY_MODE_SOLO"), 1)
	_filter_mode_option.add_item(tr("PLAY_MODE_PARTNERSHIP"), 2)
	_filter_mode_option.select(maxi(0, prev_mode))

	_create_ai_difficulty_option.clear()
	_create_ai_difficulty_option.add_item(tr("AI_DIFFICULTY_EASY"), 0)
	_create_ai_difficulty_option.add_item(tr("AI_DIFFICULTY_MEDIUM"), 1)
	_create_ai_difficulty_option.add_item(tr("AI_DIFFICULTY_HARD"), 2)
	_create_ai_difficulty_option.select(1 if prev_ai < 0 else prev_ai)


func _refresh_all_texts() -> void:
	var locale := I18nManager.get_locale()
	_lang_tr_button.button_pressed = locale == "tr"
	_lang_en_button.button_pressed = locale == "en"

	_back_main_button.text = "← %s" % tr("ACTION_BACK_MAIN")
	var catalog_count := OnlineClient.get_achievements_catalog().size()
	_achievements_drawer_button.text = tr("ONLINE_ACHIEVEMENTS_BTN") % catalog_count
	_switch_server_button.text = tr("ONLINE_SWITCH_SERVER")
	_sign_out_button.text = tr("ONLINE_SIGN_OUT")

	_browser_title_label.text = tr("ONLINE_BROWSER_TITLE")
	_refresh_tables_button.text = tr("ONLINE_REFRESH_BTN")
	_filter_search_input.placeholder_text = tr("ONLINE_SEARCH_PH")
	_filter_hide_full_check.text = tr("ONLINE_FILTER_HIDE_FULL")
	_filter_hide_password_check.text = tr("ONLINE_FILTER_HIDE_PW")

	_join_code_title_label.text = tr("ONLINE_JOIN_CODE_TITLE")
	_join_room_code_input.placeholder_text = "OKY-XXXX"
	_join_code_password_input.placeholder_text = tr("ONLINE_PASSWORD_OPT_PH")
	_join_by_code_button.text = tr("ONLINE_JOIN_BTN")

	_create_table_title_label.text = tr("ONLINE_CREATE_TABLE_TITLE")
	_kind_public_button.text = tr("ONLINE_KIND_PUBLIC")
	_kind_friend_button.text = tr("ONLINE_KIND_FRIEND")
	_create_name_input.placeholder_text = tr("ONLINE_TABLE_NAME_PH")
	_create_classic_button.text = tr("VARIANT_CLASSIC_NAME")
	_create_101_non_fold_button.text = tr("VARIANT_101_NON_FOLDING")
	_create_101_fold_button.text = tr("VARIANT_101_FOLDING")
	_create_solo_button.text = tr("PLAY_MODE_SOLO")
	_create_partnership_button.text = tr("PLAY_MODE_PARTNERSHIP")
	_classic_score_label.text = tr("ONLINE_CLASSIC_START_SCORE")
	_create_fill_ai_check.text = tr("ONLINE_FILL_AI_CHECK")
	_create_password_input.placeholder_text = tr("ONLINE_TABLE_PW_OPT_PH")
	_create_table_submit_button.text = "%s →" % tr("ONLINE_CREATE_SUBMIT")

	_copy_room_code_button.text = tr("ONLINE_COPIED_BTN") if _room_code_copied else tr("ONLINE_COPY_BTN")
	_leave_table_button.text = tr("ONLINE_LEAVE_TABLE")
	_start_match_button.text = "%s →" % tr("ONLINE_START_MATCH")

	_achievements_title_label.text = tr("ONLINE_ACH_DRAWER_TITLE")
	_close_achievements_button.text = tr("ACTION_CLOSE")
	_ach_filter_all_button.text = tr("ONLINE_ACH_FILTER_ALL") % catalog_count
	_ach_filter_online_button.text = tr("ONLINE_ACH_FILTER_ONLINE")
	_ach_filter_local_button.text = tr("ONLINE_ACH_FILTER_LOCAL")

	_password_modal_title.text = tr("ONLINE_PASSWORD_REQUIRED_TITLE")
	_password_modal_input.placeholder_text = tr("ONLINE_PASSWORD_LABEL")
	_password_cancel_button.text = tr("ACTION_CANCEL")
	_password_confirm_button.text = tr("ONLINE_JOIN_BTN")


func _refresh_profile_header() -> void:
	_profile_username_label.text = OnlineClient.get_username()
	var hello := OnlineClient.get_server_hello()
	var is_official := OnlineClient.is_official_server_selected()
	var badge_border := ThemeManager.COLOR_STATUS_OK if is_official else ThemeManager.COLOR_STATUS_WARN
	_server_badge_panel.add_theme_stylebox_override(
		"panel",
		ThemeManager.create_badge_stylebox(ThemeManager.COLOR_UI_BASE, badge_border)
	)
	_server_badge_label.text = tr("ONLINE_BADGE_OFFICIAL") if is_official else tr("ONLINE_BADGE_SELF_HOSTED")
	_server_badge_label.add_theme_color_override("font_color", badge_border)

	var srv_name := String(hello.get("server_name", OnlineClient.get_selected_server_url()))
	_profile_server_sub_label.text = "%s • %s" % [srv_name, OnlineClient.get_selected_server_url()]

	var rarest := OnlineClient.get_rarest_badge()
	_apply_rarest_badge_to_pill(_rarest_badge_panel, _rarest_badge_label, rarest)


func _apply_rarest_badge_to_pill(panel: PanelContainer, label: Label, badge: Dictionary) -> void:
	if badge.is_empty():
		panel.visible = false
		return
	var formatted := OnlineClient.format_rarest_badge(badge)
	if not bool(formatted.get("ok", false)):
		panel.visible = false
		return
	var ach_id := String(formatted.get("achievement_id", ""))
	var rarity := String(formatted.get("rarity", "common"))
	var pct_text := String(formatted.get("unlock_percentage_text", ""))
	var color := OnlineClient.get_rarity_color(rarity)
	panel.add_theme_stylebox_override(
		"panel",
		ThemeManager.create_badge_stylebox(ThemeManager.COLOR_UI_BASE, color)
	)
	label.add_theme_color_override("font_color", color)
	label.text = "★ %s (%s • %s)" % [
		OnlineClient.get_achievement_title(ach_id),
		OnlineClient.get_rarity_label(rarity),
		pct_text,
	]
	panel.visible = true


func _refresh_create_controls() -> void:
	_kind_public_button.button_pressed = _create_kind == "public_casual"
	_kind_friend_button.button_pressed = _create_kind == "friend_table"
	_create_classic_button.button_pressed = _create_variant_id == "classic"
	_create_101_non_fold_button.button_pressed = (_create_variant_id == "okey101" and _create_folding_mode == "non_folding")
	_create_101_fold_button.button_pressed = (_create_variant_id == "okey101" and _create_folding_mode == "folding")
	_create_solo_button.button_pressed = _create_play_mode == "solo"
	_create_partnership_button.button_pressed = _create_play_mode == "partnership"
	_classic_score_row.visible = _create_variant_id == "classic"
	_create_ai_difficulty_option.disabled = not _create_fill_ai_check.button_pressed


func _request_table_list() -> void:
	var filter: Dictionary = {
		"hide_full": _filter_hide_full_check.button_pressed,
		"hide_in_progress": false,
		"hide_password_protected": _filter_hide_password_check.button_pressed,
		"search_query": _filter_search_input.text.strip_edges(),
	}
	match _filter_variant_option.selected:
		1:
			filter["variant_id"] = "classic"
		2:
			filter["variant_id"] = "okey101"
	match _filter_mode_option.selected:
		1:
			filter["play_mode"] = "solo"
		2:
			filter["play_mode"] = "partnership"
	OnlineClient.list_tables(filter)


func _on_table_list_received(tables: Array) -> void:
	_cached_tables = tables.duplicate(true)
	_rebuild_tables_list()


func _rebuild_tables_list() -> void:
	for child in _tables_list_vbox.get_children():
		child.queue_free()

	if _cached_tables.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = tr("ONLINE_NO_TABLES_FOUND")
		empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty_lbl.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_MUTED)
		_tables_list_vbox.add_child(empty_lbl)
		return

	for entry in _cached_tables:
		if not (entry is Dictionary):
			continue
		var card := PanelContainer.new()
		card.add_theme_stylebox_override(
			"panel",
			ThemeManager.create_badge_stylebox(ThemeManager.COLOR_UI_BASE, ThemeManager.COLOR_UI_BORDER)
		)
		var hbox := HBoxContainer.new()
		hbox.add_theme_constant_override("separation", 10)
		card.add_child(hbox)

		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_constant_override("separation", 3)
		hbox.add_child(info)

		var table_id := String(entry.get("table_id", ""))
		var tname := String(entry.get("name", table_id))
		var variant_id := String(entry.get("variant_id", "classic"))
		var play_mode := String(entry.get("play_mode", "solo"))
		var humans := int(entry.get("human_count", 0))
		var ai_count := int(entry.get("ai_count", 0))
		var has_pw := bool(entry.get("has_password", false))
		var in_progress := bool(entry.get("in_progress", false))
		var host := String(entry.get("host_username", ""))

		var title_lbl := Label.new()
		var lock_prefix := "[🔒] " if has_pw else ""
		title_lbl.text = "%s%s" % [lock_prefix, tname]
		title_lbl.add_theme_font_size_override("font_size", 15)
		info.add_child(title_lbl)

		var variant_txt := tr("VARIANT_101_NAME") if variant_id == "okey101" else tr("VARIANT_CLASSIC_NAME")
		var mode_txt := tr("PLAY_MODE_PARTNERSHIP") if play_mode == "partnership" else tr("PLAY_MODE_SOLO")
		var meta_lbl := Label.new()
		meta_lbl.text = tr("ONLINE_TABLE_ROW_META") % [variant_txt, mode_txt, humans, ai_count, host]
		meta_lbl.add_theme_font_size_override("font_size", 12)
		meta_lbl.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_MUTED)
		info.add_child(meta_lbl)

		var join_btn := Button.new()
		join_btn.custom_minimum_size = Vector2(96, 38)
		join_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		join_btn.disabled = in_progress or humans >= 4
		join_btn.text = tr("ONLINE_IN_PROGRESS_TAG") if in_progress else tr("ONLINE_JOIN_BTN")
		join_btn.pressed.connect(func() -> void:
			AudioManager.play_tile_select()
			if has_pw:
				_pending_password_table_id = table_id
				_password_modal_input.text = ""
				_password_overlay.visible = true
				_password_modal_input.grab_focus()
			else:
				OnlineClient.join_table(table_id)
		)
		hbox.add_child(join_btn)
		_tables_list_vbox.add_child(card)


func _on_password_join_confirmed() -> void:
	if _pending_password_table_id.is_empty():
		return
	AudioManager.play_tile_select()
	var tid := _pending_password_table_id
	var pw := _password_modal_input.text
	_pending_password_table_id = ""
	_password_overlay.visible = false
	OnlineClient.join_table(tid, pw)


func _on_join_by_code_pressed() -> void:
	AudioManager.play_tile_select()
	_clear_feedback()
	var code_raw := _join_room_code_input.text.strip_edges()
	var check := OnlineClient.validate_room_code(code_raw)
	if not bool(check.get("ok", false)):
		_show_feedback(tr("ONLINE_ERR_INVALID_ROOM_CODE"), true)
		return
	var normalized := String(check.get("normalized", ""))
	_join_room_code_input.text = normalized
	OnlineClient.join_by_room_code(normalized, _join_code_password_input.text)


func _on_create_table_pressed() -> void:
	AudioManager.play_tile_select()
	_clear_feedback()
	var table_name := _create_name_input.text.strip_edges()
	if table_name.is_empty():
		var default_prefix := tr("ONLINE_KIND_FRIEND") if _create_kind == "friend_table" else tr("ONLINE_KIND_PUBLIC")
		table_name = "%s — %s" % [OnlineClient.get_username(), default_prefix]

	var ai_diff := "medium"
	match _create_ai_difficulty_option.selected:
		0:
			ai_diff = "easy"
		2:
			ai_diff = "hard"

	OnlineClient.create_table(
		table_name,
		_create_kind,
		_create_variant_id,
		_create_play_mode,
		_create_folding_mode,
		int(_classic_score_spin.value),
		_create_password_input.text,
		_create_fill_ai_check.button_pressed,
		ai_diff,
		30
	)


func _show_browser_view() -> void:
	_lobby_columns_hbox.visible = true
	_waiting_room_panel.visible = false


func _show_waiting_room(table_snap: Dictionary) -> void:
	_lobby_columns_hbox.visible = false
	_waiting_room_panel.visible = true
	_room_code_copied = false
	_copy_room_code_button.text = tr("ONLINE_COPY_BTN")

	_waiting_table_name_label.text = String(table_snap.get("name", tr("ONLINE_KIND_FRIEND")))
	var rules: Dictionary = table_snap.get("rules", {})
	var variant_id := String(rules.get("variant_id", "classic"))
	var play_mode := String(rules.get("play_mode", "solo"))
	var variant_txt := tr("VARIANT_101_NAME") if variant_id == "okey101" else tr("VARIANT_CLASSIC_NAME")
	if variant_id == "okey101":
		var o101: Dictionary = rules.get("okey101_config", {})
		var folding := String(o101.get("folding", "non_folding"))
		variant_txt = tr("VARIANT_101_FOLDING") if folding == "folding" else tr("VARIANT_101_NON_FOLDING")
	var mode_txt := tr("PLAY_MODE_PARTNERSHIP") if play_mode == "partnership" else tr("PLAY_MODE_SOLO")
	var ai_fill_txt := tr("ONLINE_AI_FILL_ON") if bool(rules.get("fill_empty_with_ai", true)) else tr("ONLINE_AI_FILL_OFF")
	_waiting_table_rules_label.text = "%s • %s • %s" % [variant_txt, mode_txt, ai_fill_txt]

	var room_code_val: Variant = table_snap.get("room_code", null)
	var room_code := String(room_code_val) if room_code_val != null else ""
	_room_code_share_panel.visible = not room_code.is_empty()
	_room_code_share_label.text = "%s: %s" % [tr("ONLINE_ROOM_CODE_LABEL"), room_code]

	var host_id := String(table_snap.get("host_account_id", ""))
	var is_host := host_id == OnlineClient.get_account_id()
	_start_match_button.visible = is_host
	_waiting_hint_label.text = tr("ONLINE_WAITING_HOST_HINT") if is_host else tr("ONLINE_WAITING_GUEST_HINT")

	for child in _waiting_seats_grid.get_children():
		child.queue_free()

	var seats: Array = table_snap.get("seats", [])
	for seat_entry in seats:
		if not (seat_entry is Dictionary):
			continue
		_waiting_seats_grid.add_child(_build_waiting_seat_card(seat_entry, host_id))


func _build_waiting_seat_card(seat_entry: Dictionary, host_account_id: String) -> Control:
	var seat_id := String(seat_entry.get("seat", "south")).to_lower()
	var occupant: Dictionary = seat_entry.get("occupant", {})
	var occ_type := String(occupant.get("type", "empty"))
	var is_me := seat_id == OnlineClient.get_your_seat().to_lower()

	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var border := ThemeManager.COLOR_STATUS_OK if is_me else ThemeManager.COLOR_UI_BORDER
	card.add_theme_stylebox_override(
		"panel",
		ThemeManager.create_badge_stylebox(ThemeManager.COLOR_UI_BASE, border)
	)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 10)
	card.add_child(hbox)

	var portrait_frame := PanelContainer.new()
	portrait_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var portrait_tex := TextureRect.new()
	portrait_frame.add_child(portrait_tex)
	var pid := PortraitCatalog.get_player_portrait_id() if is_me else String(SEAT_PORTRAIT_FALLBACKS.get(seat_id, "avatar_slate"))
	PortraitCatalog.style_portrait_frame(portrait_frame, portrait_tex, pid, 46, is_me)
	hbox.add_child(portrait_frame)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 4)
	hbox.add_child(vbox)

	var seat_title := Label.new()
	seat_title.text = _seat_label(seat_id)
	seat_title.add_theme_font_size_override("font_size", 11)
	seat_title.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_MUTED)
	vbox.add_child(seat_title)

	var name_lbl := Label.new()
	name_lbl.add_theme_font_size_override("font_size", 16)
	vbox.add_child(name_lbl)

	if occ_type == "human":
		var uname := String(occupant.get("username", ""))
		var acc_id := String(occupant.get("account_id", ""))
		var tags := PackedStringArray()
		if acc_id == host_account_id:
			tags.append(tr("ONLINE_HOST_TAG"))
		if is_me:
			tags.append(tr("ONLINE_YOU_TAG"))
		name_lbl.text = uname if tags.is_empty() else ("%s (%s)" % [uname, ", ".join(tags)])

		var badge_val: Variant = occupant.get("rarest_badge", null)
		if badge_val is Dictionary and not badge_val.is_empty():
			var pill := PanelContainer.new()
			pill.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			var pill_lbl := Label.new()
			pill_lbl.add_theme_font_size_override("font_size", 11)
			pill.add_child(pill_lbl)
			_apply_rarest_badge_to_pill(pill, pill_lbl, badge_val)
			vbox.add_child(pill)
	elif occ_type == "ai_bot":
		var diff := String(occupant.get("difficulty", "medium"))
		name_lbl.text = "%s (%s)" % [tr("ONLINE_AI_BOT_LABEL"), diff.capitalize()]
		name_lbl.add_theme_color_override("font_color", ThemeManager.COLOR_TILE_IVORY)
	else:
		name_lbl.text = tr("ONLINE_SEAT_EMPTY")
		name_lbl.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_MUTED)

	return card


func _seat_label(seat_id: String) -> String:
	match seat_id:
		"south":
			return tr("SEAT_SOUTH")
		"east":
			return tr("SEAT_EAST")
		"north":
			return tr("SEAT_NORTH")
		"west":
			return tr("SEAT_WEST")
		_:
			return seat_id.capitalize()


func _on_copy_room_code_pressed() -> void:
	var table_snap := OnlineClient.get_current_table()
	var code := String(table_snap.get("room_code", ""))
	if code.is_empty():
		return
	DisplayServer.clipboard_set(code)
	_room_code_copied = true
	_copy_room_code_button.text = tr("ONLINE_COPIED_BTN")
	AudioManager.play_tile_select()


func _open_achievements_drawer() -> void:
	AudioManager.play_tile_select()
	_achievements_overlay.visible = true
	_rebuild_achievements_list()


func _set_ach_filter(filter_id: String) -> void:
	AudioManager.play_tile_select()
	_ach_filter = filter_id
	_ach_filter_all_button.button_pressed = filter_id == "all"
	_ach_filter_online_button.button_pressed = filter_id == "online"
	_ach_filter_local_button.button_pressed = filter_id == "local"
	_rebuild_achievements_list()


func _rebuild_achievements_list() -> void:
	for child in _achievements_list_vbox.get_children():
		child.queue_free()

	var unlocked_ids := OnlineClient.get_unlocked_online_achievement_ids()
	var catalog := OnlineClient.get_achievements_catalog()

	for entry in catalog:
		if not (entry is Dictionary):
			continue
		var scope := String(entry.get("scope", "both"))
		if _ach_filter == "online" and scope == "local_single_player":
			continue
		if _ach_filter == "local" and scope == "online_verified":
			continue

		var ach_id := String(entry.get("id", ""))
		var tier := String(entry.get("tier", "bronze"))
		var unlocked := unlocked_ids.has(ach_id)
		var tier_color := OnlineClient.get_tier_color(tier)

		var row_card := PanelContainer.new()
		var border := tier_color if unlocked else ThemeManager.COLOR_UI_BORDER
		row_card.add_theme_stylebox_override(
			"panel",
			ThemeManager.create_badge_stylebox(ThemeManager.COLOR_UI_BASE, border)
		)

		var hbox := HBoxContainer.new()
		hbox.add_theme_constant_override("separation", 10)
		row_card.add_child(hbox)

		var badge_dot := Label.new()
		badge_dot.text = "★" if unlocked else "☆"
		badge_dot.add_theme_font_size_override("font_size", 20)
		badge_dot.add_theme_color_override("font_color", tier_color if unlocked else ThemeManager.COLOR_TEXT_MUTED)
		hbox.add_child(badge_dot)

		var text_vbox := VBoxContainer.new()
		text_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text_vbox.add_theme_constant_override("separation", 2)
		hbox.add_child(text_vbox)

		var title_lbl := Label.new()
		title_lbl.text = OnlineClient.get_achievement_title(ach_id)
		title_lbl.add_theme_font_size_override("font_size", 14)
		title_lbl.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_PRIMARY if unlocked else ThemeManager.COLOR_TILE_IVORY)
		text_vbox.add_child(title_lbl)

		var desc_lbl := Label.new()
		desc_lbl.text = OnlineClient.get_achievement_description(ach_id)
		desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc_lbl.add_theme_font_size_override("font_size", 12)
		desc_lbl.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_MUTED)
		text_vbox.add_child(desc_lbl)

		var meta_vbox := VBoxContainer.new()
		meta_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
		hbox.add_child(meta_vbox)

		var scope_lbl := Label.new()
		scope_lbl.text = _scope_label(scope)
		scope_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		scope_lbl.add_theme_font_size_override("font_size", 11)
		scope_lbl.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_MUTED)
		meta_vbox.add_child(scope_lbl)

		var status_lbl := Label.new()
		status_lbl.text = tr("ONLINE_ACH_UNLOCKED") if unlocked else tr("ONLINE_ACH_LOCKED")
		status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		status_lbl.add_theme_font_size_override("font_size", 11)
		status_lbl.add_theme_color_override("font_color", tier_color if unlocked else ThemeManager.COLOR_TEXT_MUTED)
		meta_vbox.add_child(status_lbl)

		_achievements_list_vbox.add_child(row_card)


func _scope_label(scope: String) -> String:
	match scope:
		"online_verified":
			return tr("ONLINE_ACH_SCOPE_ONLINE")
		"local_single_player":
			return tr("ONLINE_ACH_SCOPE_LOCAL")
		_:
			return tr("ONLINE_ACH_SCOPE_BOTH")


func _on_table_joined(table_snap: Dictionary, _your_seat: String) -> void:
	_clear_feedback()
	AudioManager.play_meld_open()
	_show_waiting_room(table_snap)


func _on_table_updated(table_snap: Dictionary) -> void:
	if _waiting_room_panel.visible:
		_show_waiting_room(table_snap)


func _on_table_left(_table_id: String) -> void:
	_show_browser_view()
	_request_table_list()


func _on_match_state_synced(_table_id: String, _turn_seq: int, _view: Dictionary, _deadline_ms: int) -> void:
	_enter_online_game_table()


func _on_reconnected(_table_snap: Dictionary, _your_seat: String, _turn_seq: int, _view: Dictionary, _deadline_ms: int) -> void:
	_enter_online_game_table()


func _on_achievements_unlocked(unlocks: Array, _updated_badge: Dictionary) -> void:
	_refresh_profile_header()
	if not unlocks.is_empty() and unlocks[0] is Dictionary:
		var ach_id := String(unlocks[0].get("achievement_id", ""))
		_show_feedback("%s: %s" % [tr("ACH_UNLOCKED_TOAST_TITLE"), OnlineClient.get_achievement_title(ach_id)], false)


func _on_connection_state_changed(state: String, _detail: String) -> void:
	if state == OnlineClient.CONN_RECONNECTING:
		_show_feedback(tr("ONLINE_RECONNECTING_BANNER"), true)
	elif state == OnlineClient.CONN_CONNECTED:
		_clear_feedback()


func _on_protocol_error(payload: Dictionary) -> void:
	_show_feedback(OnlineClient.format_error_message(payload), true)


func _enter_online_game_table() -> void:
	var table_snap := OnlineClient.get_current_table()
	var rules: Dictionary = table_snap.get("rules", {})
	var variant_id := String(rules.get("variant_id", "classic"))
	var play_mode := String(rules.get("play_mode", "solo"))
	var folding_mode := "non_folding"
	if variant_id == "okey101":
		var o101: Dictionary = rules.get("okey101_config", {})
		folding_mode = String(o101.get("folding", "non_folding"))
	ShortcutManager.set_pending_online(
		OnlineClient.get_active_table_id(),
		variant_id,
		play_mode,
		folding_mode
	)
	get_tree().change_scene_to_file(GAME_TABLE_SCENE_PATH)


func _go_to_auth() -> void:
	get_tree().change_scene_to_file(ONLINE_AUTH_SCENE_PATH)


func _show_feedback(message: String, is_error: bool) -> void:
	var border := ThemeManager.COLOR_STATUS_DANGER if is_error else ThemeManager.COLOR_STATUS_OK
	_lobby_feedback_banner.add_theme_stylebox_override(
		"panel",
		ThemeManager.create_badge_stylebox(ThemeManager.COLOR_UI_BASE, border)
	)
	_lobby_feedback_label.add_theme_color_override("font_color", border if is_error else ThemeManager.COLOR_TILE_IVORY)
	_lobby_feedback_label.text = message
	_lobby_feedback_banner.visible = true


func _clear_feedback() -> void:
	_lobby_feedback_banner.visible = false
	_lobby_feedback_label.text = ""
