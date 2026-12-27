extends Control
## Online Lobby: 4-Ladder Ranked Queue (Solo + 2v2 Solo/Duo), 10-Match Training Tier
## Indicator, Account Ratings Strip, 7/30/365 Rolling Leaderboards, Public Table Browser,
## Friend Table (`OKY-XXXX`) Creator & Waiting Room, plus 27-entry Achievements Drawer
## (`online_lobby.tscn`).

const MAIN_SCENE_PATH := "res://scenes/main.tscn"
const ONLINE_AUTH_SCENE_PATH := "res://scenes/online_auth.tscn"
const GAME_TABLE_SCENE_PATH := "res://scenes/game_table.tscn"

const RANKED_LADDERS_ORDER: PackedStringArray = [
	"classic_solo",
	"classic_partnership",
	"okey101_solo",
	"okey101_partnership",
]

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

@onready var _lobby_mode_tabs_hbox: HBoxContainer = %LobbyModeTabsHBox
@onready var _lobby_tab_ranked_button: Button = %LobbyTabRankedButton
@onready var _lobby_tab_leaderboards_button: Button = %LobbyTabLeaderboardsButton
@onready var _lobby_tab_tables_button: Button = %LobbyTabTablesButton

@onready var _ranked_view_hbox: HBoxContainer = %RankedViewHBox
@onready var _ranked_queue_title_label: Label = %RankedQueueTitleLabel
@onready var _training_tier_panel: PanelContainer = %TrainingTierPanel
@onready var _training_tier_title_label: Label = %TrainingTierTitleLabel
@onready var _training_tier_count_label: Label = %TrainingTierCountLabel
@onready var _training_progress_bar: ProgressBar = %TrainingProgressBar
@onready var _training_status_label: Label = %TrainingStatusLabel
@onready var _same_network_notice_panel: PanelContainer = %SameNetworkNoticePanel
@onready var _same_network_notice_label: Label = %SameNetworkNoticeLabel
@onready var _ranked_ladder_heading_label: Label = %RankedLadderHeadingLabel
@onready var _ladder_classic_solo_button: Button = %LadderClassicSoloButton
@onready var _ladder_classic_part_button: Button = %LadderClassicPartButton
@onready var _ladder_101_solo_button: Button = %Ladder101SoloButton
@onready var _ladder_101_part_button: Button = %Ladder101PartButton
@onready var _duo_queue_section: VBoxContainer = %DuoQueueSection
@onready var _duo_mode_heading_label: Label = %DuoModeHeadingLabel
@onready var _queue_mode_solo_button: Button = %QueueModeSoloButton
@onready var _queue_mode_duo_button: Button = %QueueModeDuoButton
@onready var _duo_partner_row: VBoxContainer = %DuoPartnerRow
@onready var _duo_partner_uuid_input: LineEdit = %DuoPartnerUuidInput
@onready var _own_account_id_label: Label = %OwnAccountIdLabel
@onready var _copy_account_id_button: Button = %CopyAccountIdButton
@onready var _queue_status_panel: PanelContainer = %QueueStatusPanel
@onready var _queue_status_title_label: Label = %QueueStatusTitleLabel
@onready var _queue_status_detail_label: Label = %QueueStatusDetailLabel
@onready var _join_ranked_queue_button: Button = %JoinRankedQueueButton
@onready var _leave_ranked_queue_button: Button = %LeaveRankedQueueButton
@onready var _account_ratings_title_label: Label = %AccountRatingsTitleLabel
@onready var _refresh_ranked_button: Button = %RefreshRankedButton
@onready var _ratings_cards_vbox: VBoxContainer = %RatingsCardsVBox

@onready var _leaderboards_view_panel: PanelContainer = %LeaderboardsViewPanel
@onready var _leaderboards_title_label: Label = %LeaderboardsTitleLabel
@onready var _refresh_leaderboard_button: Button = %RefreshLeaderboardButton
@onready var _lb_ladder_classic_solo_btn: Button = %LbLadderClassicSoloBtn
@onready var _lb_ladder_classic_part_btn: Button = %LbLadderClassicPartBtn
@onready var _lb_ladder_101_solo_btn: Button = %LbLadder101SoloBtn
@onready var _lb_ladder_101_part_btn: Button = %LbLadder101PartBtn
@onready var _lb_window_7d_btn: Button = %LbWindow7dBtn
@onready var _lb_window_30d_btn: Button = %LbWindow30dBtn
@onready var _lb_window_365d_btn: Button = %LbWindow365dBtn
@onready var _leaderboard_meta_label: Label = %LeaderboardMetaLabel
@onready var _leaderboard_list_vbox: VBoxContainer = %LeaderboardListVBox

@onready var _lobby_columns_hbox: HBoxContainer = %LobbyColumnsHBox
@onready var _browser_title_label: Label = %BrowserTitleLabel
@onready var _refresh_tables_button: Button = %RefreshTablesButton
@onready var _filter_variant_option: OptionButton = %FilterVariantOption
@onready var _filter_mode_option: OptionButton = %FilterModeOption
@onready var _filter_search_input: LineEdit = %FilterSearchInput
@onready var _filter_search_clear_button: Button = %FilterSearchClearButton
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

var _active_lobby_tab: String = "ranked"
var _selected_ranked_ladder: String = "classic_solo"
var _selected_queue_duo: bool = false
var _account_id_copied: bool = false
var _account_id_copy_token: int = 0
var _ranked_eligibility: Dictionary = {}
var _ranked_ratings: Dictionary = {}
var _ranked_queue_state: Dictionary = {"status": "idle"}

var _selected_lb_ladder: String = "classic_solo"
var _selected_lb_window: String = "7d"
var _cached_leaderboard: Dictionary = {}
var _leaderboard_loaded: bool = false

var _create_kind: String = "public_casual"
var _create_variant_id: String = "classic"
var _create_folding_mode: String = "non_folding"
var _create_play_mode: String = "solo"
var _ach_filter: String = "all"
var _cached_tables: Array = []
var _pending_password_table_id: String = ""
var _room_code_copied: bool = false
var _room_code_copy_token: int = 0
var _search_debounce_timer: Timer = null


func _ready() -> void:
	if not OnlineClient.is_authenticated():
		call_deferred("_go_to_auth")
		return

	_ranked_eligibility = OnlineClient.get_ranked_eligibility()
	_ranked_ratings = OnlineClient.get_ranked_ratings()
	_ranked_queue_state = OnlineClient.get_ranked_queue_state()

	_search_debounce_timer = Timer.new()
	_search_debounce_timer.one_shot = true
	_search_debounce_timer.wait_time = 0.30
	_search_debounce_timer.timeout.connect(_request_table_list)
	add_child(_search_debounce_timer)

	_apply_static_styles()
	_connect_ui_signals()
	_connect_online_signals()
	_rebuild_filter_options()
	_refresh_all_texts()
	_refresh_profile_header()
	_refresh_create_controls()
	_refresh_ranked_controls()
	_render_training_tier()
	_render_account_ratings()
	_render_ranked_queue_status()
	_refresh_leaderboard_controls()

	if OnlineClient.has_active_match():
		call_deferred("_enter_online_game_table")
		return

	if not OnlineClient.get_current_table().is_empty():
		_show_waiting_room(OnlineClient.get_current_table())
	else:
		_set_lobby_tab("ranked")
		_request_ranked_data()
		_request_table_list()


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		if _password_overlay.visible:
			_close_password_overlay()
			get_viewport().set_input_as_handled()
		elif _achievements_overlay.visible:
			_close_achievements_overlay()
			get_viewport().set_input_as_handled()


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
	_own_account_id_label.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_MUTED)
	_leaderboard_meta_label.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_MUTED)

	_room_code_share_panel.add_theme_stylebox_override(
		"panel",
		ThemeManager.create_badge_stylebox(ThemeManager.COLOR_TABLE_FELT_DEEP, ThemeManager.COLOR_STATUS_WARN)
	)
	_room_code_share_label.add_theme_color_override("font_color", ThemeManager.COLOR_TILE_IVORY)

	_training_tier_panel.add_theme_stylebox_override(
		"panel",
		ThemeManager.create_badge_stylebox(ThemeManager.COLOR_UI_BASE, ThemeManager.COLOR_UI_BORDER)
	)
	_same_network_notice_panel.add_theme_stylebox_override(
		"panel",
		ThemeManager.create_badge_stylebox(ThemeManager.COLOR_UI_BASE, ThemeManager.COLOR_STATUS_WARN)
	)
	_same_network_notice_label.add_theme_color_override("font_color", ThemeManager.COLOR_STATUS_WARN)
	_queue_status_panel.add_theme_stylebox_override(
		"panel",
		ThemeManager.create_badge_stylebox(ThemeManager.COLOR_UI_BASE, ThemeManager.COLOR_UI_BORDER)
	)


func _connect_ui_signals() -> void:
	_back_main_button.pressed.connect(func() -> void:
		AudioManager.play_tile_select()
		get_tree().change_scene_to_file(MAIN_SCENE_PATH)
	)
	_lang_tr_button.pressed.connect(func() -> void: I18nManager.set_locale("tr"))
	_lang_en_button.pressed.connect(func() -> void: I18nManager.set_locale("en"))
	_achievements_drawer_button.pressed.connect(_open_achievements_drawer)
	_close_achievements_button.pressed.connect(_close_achievements_overlay)
	_achievements_overlay.gui_input.connect(_on_achievements_overlay_gui_input)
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

	# Lobby top navigation tabs
	_lobby_tab_ranked_button.pressed.connect(func() -> void:
		AudioManager.play_tile_select()
		_set_lobby_tab("ranked")
	)
	_lobby_tab_leaderboards_button.pressed.connect(func() -> void:
		AudioManager.play_tile_select()
		_set_lobby_tab("leaderboards")
	)
	_lobby_tab_tables_button.pressed.connect(func() -> void:
		AudioManager.play_tile_select()
		_set_lobby_tab("tables")
	)

	# Ranked queue ladder & mode controls
	_ladder_classic_solo_button.pressed.connect(func() -> void: _select_ranked_ladder("classic_solo"))
	_ladder_classic_part_button.pressed.connect(func() -> void: _select_ranked_ladder("classic_partnership"))
	_ladder_101_solo_button.pressed.connect(func() -> void: _select_ranked_ladder("okey101_solo"))
	_ladder_101_part_button.pressed.connect(func() -> void: _select_ranked_ladder("okey101_partnership"))
	_queue_mode_solo_button.pressed.connect(func() -> void:
		AudioManager.play_tile_select()
		_selected_queue_duo = false
		_refresh_ranked_controls()
	)
	_queue_mode_duo_button.pressed.connect(func() -> void:
		AudioManager.play_tile_select()
		_selected_queue_duo = true
		_refresh_ranked_controls()
	)
	_copy_account_id_button.pressed.connect(_on_copy_account_id_pressed)
	_join_ranked_queue_button.pressed.connect(_on_join_ranked_queue_pressed)
	_leave_ranked_queue_button.pressed.connect(_on_leave_ranked_queue_pressed)
	_refresh_ranked_button.pressed.connect(func() -> void:
		AudioManager.play_tile_select()
		_request_ranked_data()
	)

	# Leaderboard selector controls
	_lb_ladder_classic_solo_btn.pressed.connect(func() -> void: _select_leaderboard("classic_solo", _selected_lb_window))
	_lb_ladder_classic_part_btn.pressed.connect(func() -> void: _select_leaderboard("classic_partnership", _selected_lb_window))
	_lb_ladder_101_solo_btn.pressed.connect(func() -> void: _select_leaderboard("okey101_solo", _selected_lb_window))
	_lb_ladder_101_part_btn.pressed.connect(func() -> void: _select_leaderboard("okey101_partnership", _selected_lb_window))
	_lb_window_7d_btn.pressed.connect(func() -> void: _select_leaderboard(_selected_lb_ladder, "7d"))
	_lb_window_30d_btn.pressed.connect(func() -> void: _select_leaderboard(_selected_lb_ladder, "30d"))
	_lb_window_365d_btn.pressed.connect(func() -> void: _select_leaderboard(_selected_lb_ladder, "365d"))
	_refresh_leaderboard_button.pressed.connect(func() -> void:
		AudioManager.play_tile_select()
		_request_leaderboard()
	)

	# Public / Friend tables controls
	_refresh_tables_button.pressed.connect(func() -> void:
		AudioManager.play_tile_select()
		_request_table_list()
	)
	_filter_variant_option.item_selected.connect(func(_i: int) -> void: _request_table_list())
	_filter_mode_option.item_selected.connect(func(_i: int) -> void: _request_table_list())
	_filter_hide_full_check.toggled.connect(func(_b: bool) -> void: _request_table_list())
	_filter_hide_password_check.toggled.connect(func(_b: bool) -> void: _request_table_list())
	_filter_search_input.text_changed.connect(func(new_text: String) -> void:
		_filter_search_clear_button.visible = not new_text.is_empty()
		if _search_debounce_timer != null:
			_search_debounce_timer.start()
	)
	_filter_search_input.text_submitted.connect(func(_t: String) -> void:
		if _search_debounce_timer != null:
			_search_debounce_timer.stop()
		_request_table_list()
	)
	_filter_search_clear_button.pressed.connect(func() -> void:
		AudioManager.play_tile_select()
		_filter_search_input.text = ""
		_filter_search_clear_button.visible = false
		if _search_debounce_timer != null:
			_search_debounce_timer.stop()
		_request_table_list()
	)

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

	_password_cancel_button.pressed.connect(_close_password_overlay)
	_password_overlay.gui_input.connect(_on_password_overlay_gui_input)
	_password_confirm_button.pressed.connect(_on_password_join_confirmed)
	_password_modal_input.text_submitted.connect(func(_t: String) -> void: _on_password_join_confirmed())

	I18nManager.locale_changed.connect(func(_loc: String) -> void:
		_rebuild_filter_options()
		_refresh_all_texts()
		_refresh_profile_header()
		_render_training_tier()
		_render_account_ratings()
		_render_ranked_queue_status()
		_render_leaderboard()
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
	OnlineClient.ranked_eligibility_received.connect(_on_ranked_eligibility_received)
	OnlineClient.ranked_ratings_received.connect(_on_ranked_ratings_received)
	OnlineClient.ranked_leaderboard_received.connect(_on_ranked_leaderboard_received)
	OnlineClient.ranked_queue_state_changed.connect(_on_ranked_queue_state_changed)
	OnlineClient.ranked_error.connect(_on_ranked_error)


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

	# Navigation tabs
	_lobby_tab_ranked_button.text = tr("LOBBY_TAB_RANKED")
	_lobby_tab_leaderboards_button.text = tr("LOBBY_TAB_LEADERBOARDS")
	_lobby_tab_tables_button.text = tr("LOBBY_TAB_TABLES")

	# Ranked Queue & Ratings
	_ranked_queue_title_label.text = tr("RANKED_QUEUE_TITLE")
	_training_tier_title_label.text = tr("RANKED_TRAINING_TIER_TITLE")
	_same_network_notice_label.text = tr("RANKED_SAME_NETWORK_NOTICE")
	_ranked_ladder_heading_label.text = tr("RANKED_LADDER_HEADING")
	_ladder_classic_solo_button.text = tr("RANKED_LADDER_CLASSIC_SOLO")
	_ladder_classic_part_button.text = tr("RANKED_LADDER_CLASSIC_PARTNERSHIP")
	_ladder_101_solo_button.text = tr("RANKED_LADDER_101_SOLO")
	_ladder_101_part_button.text = tr("RANKED_LADDER_101_PARTNERSHIP")
	_duo_mode_heading_label.text = tr("RANKED_DUO_MODE_HEADING")
	_queue_mode_solo_button.text = tr("RANKED_QUEUE_MODE_SOLO")
	_queue_mode_duo_button.text = tr("RANKED_QUEUE_MODE_DUO")
	_duo_partner_uuid_input.placeholder_text = tr("RANKED_DUO_PARTNER_UUID_PH")
	_own_account_id_label.text = tr("RANKED_OWN_ACCOUNT_ID_FMT") % OnlineClient.get_account_id()
	_copy_account_id_button.text = tr("ONLINE_COPIED_BTN") if _account_id_copied else tr("RANKED_COPY_ID_BTN")
	_queue_status_title_label.text = tr("RANKED_QUEUE_STATUS_TITLE")
	_join_ranked_queue_button.text = "%s →" % tr("RANKED_JOIN_QUEUE_BTN")
	_leave_ranked_queue_button.text = tr("RANKED_LEAVE_QUEUE_BTN")
	_account_ratings_title_label.text = tr("RANKED_RATINGS_TITLE")
	_refresh_ranked_button.text = tr("ONLINE_REFRESH_BTN")

	# Leaderboards
	_leaderboards_title_label.text = tr("LB_TITLE")
	_refresh_leaderboard_button.text = tr("ONLINE_REFRESH_BTN")
	_lb_ladder_classic_solo_btn.text = tr("RANKED_LADDER_SHORT_CLASSIC_SOLO")
	_lb_ladder_classic_part_btn.text = tr("RANKED_LADDER_SHORT_CLASSIC_PARTNERSHIP")
	_lb_ladder_101_solo_btn.text = tr("RANKED_LADDER_SHORT_101_SOLO")
	_lb_ladder_101_part_btn.text = tr("RANKED_LADDER_SHORT_101_PARTNERSHIP")
	_lb_window_7d_btn.text = tr("LB_WINDOW_7D")
	_lb_window_30d_btn.text = tr("LB_WINDOW_30D")
	_lb_window_365d_btn.text = tr("LB_WINDOW_365D")

	# Tables Browser & Create
	_browser_title_label.text = tr("ONLINE_BROWSER_TITLE")
	_refresh_tables_button.text = tr("ONLINE_REFRESH_BTN")
	_filter_search_input.placeholder_text = tr("ONLINE_SEARCH_PH")
	_filter_search_clear_button.tooltip_text = tr("ONLINE_SEARCH_CLEAR_TIP")
	_filter_search_clear_button.visible = not _filter_search_input.text.is_empty()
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


# -----------------------------------------------------------------------------
# Lobby Navigation Tabs (Ranked / Leaderboards / Public & Friend Tables)
# -----------------------------------------------------------------------------

func _set_lobby_tab(tab_id: String) -> void:
	_active_lobby_tab = tab_id
	_waiting_room_panel.visible = false
	_lobby_mode_tabs_hbox.visible = true

	_lobby_tab_ranked_button.button_pressed = tab_id == "ranked"
	_lobby_tab_leaderboards_button.button_pressed = tab_id == "leaderboards"
	_lobby_tab_tables_button.button_pressed = tab_id == "tables"

	_ranked_view_hbox.visible = tab_id == "ranked"
	_leaderboards_view_panel.visible = tab_id == "leaderboards"
	_lobby_columns_hbox.visible = tab_id == "tables"

	if tab_id == "ranked":
		_request_ranked_data()
	elif tab_id == "leaderboards":
		if not _leaderboard_loaded:
			_request_leaderboard()
	elif tab_id == "tables":
		_request_table_list()


func _show_lobby_tabs_view() -> void:
	_set_lobby_tab(_active_lobby_tab)


# -----------------------------------------------------------------------------
# Ranked Queue (4 Ladders + Duo Support), 10-Match Training Tier & Ratings
# -----------------------------------------------------------------------------

func _request_ranked_data() -> void:
	OnlineClient.fetch_ranked_eligibility()
	OnlineClient.fetch_ranked_ratings()
	OnlineClient.poll_ranked_queue_status()


func _is_partnership_ladder(ladder_id: String) -> bool:
	return ladder_id == "classic_partnership" or ladder_id == "okey101_partnership"


func _ladder_display_name(ladder_id: String) -> String:
	match ladder_id:
		"classic_solo":
			return tr("RANKED_LADDER_CLASSIC_SOLO")
		"classic_partnership":
			return tr("RANKED_LADDER_CLASSIC_PARTNERSHIP")
		"okey101_solo":
			return tr("RANKED_LADDER_101_SOLO")
		"okey101_partnership":
			return tr("RANKED_LADDER_101_PARTNERSHIP")
		_:
			return ladder_id


func _select_ranked_ladder(ladder_id: String) -> void:
	AudioManager.play_tile_select()
	_selected_ranked_ladder = ladder_id
	if not _is_partnership_ladder(ladder_id):
		_selected_queue_duo = false
	_refresh_ranked_controls()


func _refresh_ranked_controls() -> void:
	var queue_status := String(_ranked_queue_state.get("status", "idle"))
	var busy := queue_status == "queued" or queue_status == "matched"
	var supports_duo := _is_partnership_ladder(_selected_ranked_ladder)
	if not supports_duo:
		_selected_queue_duo = false

	_ladder_classic_solo_button.button_pressed = _selected_ranked_ladder == "classic_solo"
	_ladder_classic_part_button.button_pressed = _selected_ranked_ladder == "classic_partnership"
	_ladder_101_solo_button.button_pressed = _selected_ranked_ladder == "okey101_solo"
	_ladder_101_part_button.button_pressed = _selected_ranked_ladder == "okey101_partnership"

	_ladder_classic_solo_button.disabled = busy
	_ladder_classic_part_button.disabled = busy
	_ladder_101_solo_button.disabled = busy
	_ladder_101_part_button.disabled = busy

	# Solo ladders strictly hide/disable duo partner input; partnership ladders allow Solo or Pre-Made Duo.
	_duo_queue_section.visible = supports_duo
	_queue_mode_solo_button.button_pressed = not _selected_queue_duo
	_queue_mode_duo_button.button_pressed = _selected_queue_duo
	_queue_mode_solo_button.disabled = busy
	_queue_mode_duo_button.disabled = busy
	_duo_partner_row.visible = supports_duo and _selected_queue_duo
	_duo_partner_uuid_input.editable = not busy

	var eligible := _is_ranked_eligible()
	_join_ranked_queue_button.disabled = busy or not eligible
	_leave_ranked_queue_button.visible = queue_status == "queued"
	_leave_ranked_queue_button.disabled = queue_status != "queued"


func _is_ranked_eligible() -> bool:
	if _ranked_eligibility.is_empty():
		return false
	return bool(_ranked_eligibility.get("is_ranked_eligible", false))


func _render_training_tier() -> void:
	if _ranked_eligibility.is_empty():
		_training_tier_count_label.text = "— / 10"
		_training_progress_bar.max_value = 10.0
		_training_progress_bar.value = 0.0
		_training_status_label.text = tr("RANKED_TRAINING_LOADING")
		_training_status_label.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_MUTED)
		_same_network_notice_panel.visible = false
		_refresh_ranked_controls()
		return

	var completed := int(_ranked_eligibility.get("clean_training_matches", 0))
	var required := maxi(1, int(_ranked_eligibility.get("training_matches_required", 10)))
	var remaining := maxi(0, int(_ranked_eligibility.get("remaining_matches", maxi(0, required - completed))))
	var eligible := bool(_ranked_eligibility.get("is_ranked_eligible", false))
	var enforce_same_net := bool(_ranked_eligibility.get("enforce_same_network_ranked_block", false))

	_training_tier_count_label.text = "%d / %d" % [completed, required]
	_training_progress_bar.max_value = float(required)
	_training_progress_bar.value = float(clampi(completed, 0, required))

	var border_color := ThemeManager.COLOR_STATUS_OK if eligible else ThemeManager.COLOR_STATUS_WARN
	_training_tier_panel.add_theme_stylebox_override(
		"panel",
		ThemeManager.create_badge_stylebox(ThemeManager.COLOR_UI_BASE, border_color)
	)
	_training_tier_count_label.add_theme_color_override("font_color", border_color)

	if eligible:
		_training_status_label.text = tr("RANKED_TRAINING_ELIGIBLE")
		_training_status_label.add_theme_color_override("font_color", ThemeManager.COLOR_STATUS_OK)
	else:
		_training_status_label.text = tr("RANKED_TRAINING_LOCKED_HINT") % [remaining, required]
		_training_status_label.add_theme_color_override("font_color", ThemeManager.COLOR_STATUS_WARN)

	_same_network_notice_panel.visible = enforce_same_net
	_refresh_ranked_controls()


func _render_ranked_queue_status() -> void:
	var status := String(_ranked_queue_state.get("status", "idle"))
	if status == "queued":
		var ladder := String(_ranked_queue_state.get("ladder", _selected_ranked_ladder))
		var pos := int(_ranked_queue_state.get("position", 1))
		var q_size := int(_ranked_queue_state.get("queue_size", pos))
		var wait_secs := int(_ranked_queue_state.get("wait_secs", 0))
		var is_duo := bool(_ranked_queue_state.get("is_duo", false))
		var mode_tag := tr("RANKED_QUEUE_MODE_DUO") if is_duo else tr("RANKED_QUEUE_MODE_SOLO")
		_queue_status_panel.add_theme_stylebox_override(
			"panel",
			ThemeManager.create_badge_stylebox(ThemeManager.COLOR_UI_BASE, ThemeManager.COLOR_STATUS_WARN)
		)
		_queue_status_title_label.add_theme_color_override("font_color", ThemeManager.COLOR_STATUS_WARN)
		_queue_status_detail_label.text = tr("RANKED_QUEUE_STATUS_QUEUED") % [
			_ladder_display_name(ladder),
			mode_tag,
			pos,
			q_size,
			wait_secs,
		]
		_queue_status_detail_label.add_theme_color_override("font_color", ThemeManager.COLOR_TILE_IVORY)
	elif status == "matched":
		var ladder := String(_ranked_queue_state.get("ladder", _selected_ranked_ladder))
		_queue_status_panel.add_theme_stylebox_override(
			"panel",
			ThemeManager.create_badge_stylebox(ThemeManager.COLOR_UI_BASE, ThemeManager.COLOR_STATUS_OK)
		)
		_queue_status_title_label.add_theme_color_override("font_color", ThemeManager.COLOR_STATUS_OK)
		_queue_status_detail_label.text = tr("RANKED_QUEUE_STATUS_MATCHED") % _ladder_display_name(ladder)
		_queue_status_detail_label.add_theme_color_override("font_color", ThemeManager.COLOR_STATUS_OK)
	else:
		_queue_status_panel.add_theme_stylebox_override(
			"panel",
			ThemeManager.create_badge_stylebox(ThemeManager.COLOR_UI_BASE, ThemeManager.COLOR_UI_BORDER)
		)
		_queue_status_title_label.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_PRIMARY)
		if _ranked_eligibility.is_empty() or _is_ranked_eligible():
			_queue_status_detail_label.text = tr("RANKED_QUEUE_STATUS_IDLE")
			_queue_status_detail_label.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_MUTED)
		else:
			var remaining := maxi(0, int(_ranked_eligibility.get("remaining_matches", 10)))
			_queue_status_detail_label.text = tr("RANKED_QUEUE_STATUS_LOCKED") % remaining
			_queue_status_detail_label.add_theme_color_override("font_color", ThemeManager.COLOR_STATUS_WARN)

	_refresh_ranked_controls()


func _render_account_ratings() -> void:
	for child in _ratings_cards_vbox.get_children():
		child.queue_free()

	var ratings_by_ladder: Dictionary = {}
	var raw_list: Variant = _ranked_ratings.get("ratings", [])
	if raw_list is Array:
		for item in raw_list:
			if item is Dictionary:
				var lid := String(item.get("ladder", "")).to_lower()
				if not lid.is_empty():
					ratings_by_ladder[lid] = item

	for ladder_id in RANKED_LADDERS_ORDER:
		var entry: Dictionary = ratings_by_ladder.get(ladder_id, {})
		var matches_played := int(entry.get("matches_played", 0))
		var display_mmr := int(entry.get("display_mmr", 1500))

		var card := PanelContainer.new()
		var border := ThemeManager.COLOR_STATUS_OK if matches_played > 0 else ThemeManager.COLOR_UI_BORDER
		card.add_theme_stylebox_override(
			"panel",
			ThemeManager.create_badge_stylebox(ThemeManager.COLOR_UI_BASE, border)
		)

		var hbox := HBoxContainer.new()
		hbox.add_theme_constant_override("separation", 10)
		card.add_child(hbox)

		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_constant_override("separation", 3)
		hbox.add_child(info)

		var name_lbl := Label.new()
		name_lbl.text = _ladder_display_name(ladder_id)
		name_lbl.add_theme_font_size_override("font_size", 14)
		info.add_child(name_lbl)

		var detail_lbl := Label.new()
		detail_lbl.add_theme_font_size_override("font_size", 12)
		if matches_played > 0:
			detail_lbl.text = "%s • %s" % [
				tr("RANKED_RATING_MMR_FMT") % display_mmr,
				tr("RANKED_RATING_MATCHES_FMT") % matches_played,
			]
			detail_lbl.add_theme_color_override("font_color", ThemeManager.COLOR_TILE_IVORY)
		else:
			detail_lbl.text = tr("RANKED_RATING_UNRANKED")
			detail_lbl.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_MUTED)
		info.add_child(detail_lbl)

		var lb_btn := Button.new()
		lb_btn.text = tr("RANKED_VIEW_LEADERBOARD_BTN")
		lb_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var target_ladder := ladder_id
		lb_btn.pressed.connect(func() -> void:
			AudioManager.play_tile_select()
			_selected_lb_ladder = target_ladder
			_refresh_leaderboard_controls()
			_set_lobby_tab("leaderboards")
			_request_leaderboard()
		)
		hbox.add_child(lb_btn)

		_ratings_cards_vbox.add_child(card)


func _on_copy_account_id_pressed() -> void:
	var acc_id := OnlineClient.get_account_id()
	if acc_id.is_empty():
		return
	DisplayServer.clipboard_set(acc_id)
	_account_id_copied = true
	_account_id_copy_token += 1
	var token := _account_id_copy_token
	_copy_account_id_button.text = tr("ONLINE_COPIED_BTN")
	AudioManager.play_tile_select()
	get_tree().create_timer(2.0).timeout.connect(func() -> void:
		if not is_instance_valid(self) or _account_id_copy_token != token:
			return
		_account_id_copied = false
		_copy_account_id_button.text = tr("RANKED_COPY_ID_BTN")
	)


func _on_join_ranked_queue_pressed() -> void:
	AudioManager.play_tile_select()
	_clear_feedback()
	if not _is_ranked_eligible():
		var remaining := maxi(0, int(_ranked_eligibility.get("remaining_matches", 10)))
		var required := maxi(1, int(_ranked_eligibility.get("training_matches_required", 10)))
		_show_feedback(tr("RANKED_TRAINING_LOCKED_HINT") % [remaining, required], true)
		return

	var partner_uuid := ""
	if _is_partnership_ladder(_selected_ranked_ladder) and _selected_queue_duo:
		partner_uuid = _duo_partner_uuid_input.text.strip_edges()
		if partner_uuid.is_empty():
			_show_feedback(tr("RANKED_ERR_PARTNER_UUID_REQUIRED"), true)
			return
		if not OnlineClient.validate_partner_uuid(partner_uuid):
			_show_feedback(tr("RANKED_ERR_INVALID_PARTNER_UUID"), true)
			return

	OnlineClient.join_ranked_queue(_selected_ranked_ladder, partner_uuid)


func _on_leave_ranked_queue_pressed() -> void:
	AudioManager.play_tile_select()
	_clear_feedback()
	OnlineClient.leave_ranked_queue()


func _on_ranked_eligibility_received(eligibility: Dictionary) -> void:
	_ranked_eligibility = eligibility.duplicate(true)
	_render_training_tier()
	_render_ranked_queue_status()


func _on_ranked_ratings_received(ratings: Dictionary) -> void:
	if String(ratings.get("account_id", "")) == OnlineClient.get_account_id() or _ranked_ratings.is_empty():
		_ranked_ratings = ratings.duplicate(true)
		_render_account_ratings()


func _on_ranked_queue_state_changed(state: Dictionary) -> void:
	_ranked_queue_state = state.duplicate(true)
	var status := String(_ranked_queue_state.get("status", "idle"))
	if status == "queued":
		var queued_ladder := String(_ranked_queue_state.get("ladder", ""))
		if not queued_ladder.is_empty():
			_selected_ranked_ladder = queued_ladder
		_selected_queue_duo = bool(_ranked_queue_state.get("is_duo", false))
	_render_ranked_queue_status()


func _on_ranked_error(payload: Dictionary) -> void:
	AudioManager.play_guard_warn()
	_show_feedback(OnlineClient.format_error_message(payload), true)


# -----------------------------------------------------------------------------
# Rolling 7 / 30 / 365-Day Leaderboards
# -----------------------------------------------------------------------------

func _select_leaderboard(ladder_id: String, window_id: String) -> void:
	AudioManager.play_tile_select()
	_selected_lb_ladder = ladder_id
	_selected_lb_window = window_id
	_refresh_leaderboard_controls()
	_request_leaderboard()


func _refresh_leaderboard_controls() -> void:
	_lb_ladder_classic_solo_btn.button_pressed = _selected_lb_ladder == "classic_solo"
	_lb_ladder_classic_part_btn.button_pressed = _selected_lb_ladder == "classic_partnership"
	_lb_ladder_101_solo_btn.button_pressed = _selected_lb_ladder == "okey101_solo"
	_lb_ladder_101_part_btn.button_pressed = _selected_lb_ladder == "okey101_partnership"

	_lb_window_7d_btn.button_pressed = _selected_lb_window == "7d"
	_lb_window_30d_btn.button_pressed = _selected_lb_window == "30d"
	_lb_window_365d_btn.button_pressed = _selected_lb_window == "365d"


func _request_leaderboard() -> void:
	_leaderboard_meta_label.text = tr("LB_LOADING")
	OnlineClient.fetch_leaderboard(_selected_lb_ladder, _selected_lb_window, 50, 0)


func _on_ranked_leaderboard_received(board: Dictionary) -> void:
	var board_ladder := String(board.get("ladder", _selected_lb_ladder))
	var board_window := String(board.get("window", _selected_lb_window))
	if board_ladder != _selected_lb_ladder or board_window != _selected_lb_window:
		return
	_cached_leaderboard = board.duplicate(true)
	_leaderboard_loaded = true
	_render_leaderboard()


func _render_leaderboard() -> void:
	for child in _leaderboard_list_vbox.get_children():
		child.queue_free()

	if _cached_leaderboard.is_empty():
		_leaderboard_meta_label.text = tr("LB_LOADING")
		return

	var ladder := String(_cached_leaderboard.get("ladder", _selected_lb_ladder))
	var window_days := int(_cached_leaderboard.get("window_days", _default_window_days(_selected_lb_window)))
	var min_matches := int(_cached_leaderboard.get("min_matches_required", _default_min_matches(_selected_lb_window)))
	var total_eligible := int(_cached_leaderboard.get("total_eligible", 0))
	var entries: Array = _cached_leaderboard.get("entries", [])

	_leaderboard_meta_label.text = tr("LB_META_FORMAT") % [
		_ladder_display_name(ladder),
		window_days,
		min_matches,
		total_eligible,
	]

	if entries.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = tr("LB_EMPTY_STATE") % min_matches
		empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty_lbl.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_MUTED)
		_leaderboard_list_vbox.add_child(empty_lbl)
		return

	var my_account_id := OnlineClient.get_account_id()
	for entry in entries:
		if not (entry is Dictionary):
			continue
		var rank := int(entry.get("rank", 0))
		var account_id := String(entry.get("account_id", ""))
		var username := String(entry.get("username", ""))
		var matches_played := int(entry.get("matches_played", 0))
		var wins := int(entry.get("wins", 0))
		var net_pts := int(entry.get("net_game_points", 0))
		var display_mmr := int(entry.get("display_mmr", 1500))
		var is_me := account_id == my_account_id

		var card := PanelContainer.new()
		var border := ThemeManager.COLOR_STATUS_OK if is_me else ThemeManager.COLOR_UI_BORDER
		card.add_theme_stylebox_override(
			"panel",
			ThemeManager.create_badge_stylebox(ThemeManager.COLOR_UI_BASE, border)
		)

		var hbox := HBoxContainer.new()
		hbox.add_theme_constant_override("separation", 10)
		card.add_child(hbox)

		var rank_lbl := Label.new()
		rank_lbl.custom_minimum_size = Vector2(46, 0)
		rank_lbl.text = "#%d" % rank
		rank_lbl.add_theme_font_size_override("font_size", 16)
		var rank_color := ThemeManager.COLOR_STATUS_WARN if rank <= 3 else ThemeManager.COLOR_TILE_IVORY
		rank_lbl.add_theme_color_override("font_color", rank_color)
		hbox.add_child(rank_lbl)

		var player_vbox := VBoxContainer.new()
		player_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		player_vbox.add_theme_constant_override("separation", 3)
		hbox.add_child(player_vbox)

		var name_row := HBoxContainer.new()
		name_row.add_theme_constant_override("separation", 8)
		player_vbox.add_child(name_row)

		var name_lbl := Label.new()
		name_lbl.text = "%s (%s)" % [username, tr("ONLINE_YOU_TAG")] if is_me else username
		name_lbl.add_theme_font_size_override("font_size", 15)
		if is_me:
			name_lbl.add_theme_color_override("font_color", ThemeManager.COLOR_STATUS_OK)
		name_row.add_child(name_lbl)

		var badge_val: Variant = entry.get("rarest_badge", null)
		if badge_val is Dictionary and not badge_val.is_empty():
			var pill := PanelContainer.new()
			pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			var pill_lbl := Label.new()
			pill_lbl.add_theme_font_size_override("font_size", 11)
			pill.add_child(pill_lbl)
			_apply_rarest_badge_to_pill(pill, pill_lbl, badge_val)
			name_row.add_child(pill)

		var stats_lbl := Label.new()
		stats_lbl.text = tr("LB_ROW_STATS_FMT") % [wins, matches_played]
		stats_lbl.add_theme_font_size_override("font_size", 12)
		stats_lbl.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_MUTED)
		player_vbox.add_child(stats_lbl)

		var right_vbox := VBoxContainer.new()
		right_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
		right_vbox.add_theme_constant_override("separation", 2)
		hbox.add_child(right_vbox)

		var mmr_lbl := Label.new()
		mmr_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		mmr_lbl.text = "%s: %d" % [tr("LB_MMR_LABEL"), display_mmr]
		mmr_lbl.add_theme_font_size_override("font_size", 14)
		mmr_lbl.add_theme_color_override("font_color", ThemeManager.COLOR_TILE_IVORY)
		right_vbox.add_child(mmr_lbl)

		var net_prefix := "+" if net_pts > 0 else ""
		var net_lbl := Label.new()
		net_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		net_lbl.text = "%s: %s%d" % [tr("LB_NET_POINTS_LABEL"), net_prefix, net_pts]
		net_lbl.add_theme_font_size_override("font_size", 12)
		var net_color := ThemeManager.COLOR_STATUS_OK if net_pts > 0 else (ThemeManager.COLOR_STATUS_DANGER if net_pts < 0 else ThemeManager.COLOR_TEXT_MUTED)
		net_lbl.add_theme_color_override("font_color", net_color)
		right_vbox.add_child(net_lbl)

		_leaderboard_list_vbox.add_child(card)


func _default_window_days(window_id: String) -> int:
	match window_id:
		"30d":
			return 30
		"365d":
			return 365
		_:
			return 7


func _default_min_matches(window_id: String) -> int:
	match window_id:
		"30d":
			return 10
		"365d":
			return 30
		_:
			return 3


# -----------------------------------------------------------------------------
# Public & Friend Tables Browser, Room Code Join & Table Creation
# -----------------------------------------------------------------------------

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


func _show_waiting_room(table_snap: Dictionary) -> void:
	_lobby_mode_tabs_hbox.visible = false
	_ranked_view_hbox.visible = false
	_leaderboards_view_panel.visible = false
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

	var player_pid := PortraitCatalog.get_player_portrait_id()
	var your_seat := OnlineClient.get_your_seat().to_lower()
	var table_id := String(table_snap.get("table_id", table_snap.get("room_code", "")))
	var seed_val := table_id.hash()
	var seat_overrides: Dictionary = {}
	if not your_seat.is_empty():
		seat_overrides[your_seat] = player_pid
	var preferred_south := (
		player_pid
		if (your_seat.is_empty() or your_seat == "south")
		else PortraitCatalog.get_next_portrait_id(player_pid, 1 + (abs(seed_val) % 7))
	)
	var seat_portraits := PortraitCatalog.assign_seat_portraits(preferred_south, seat_overrides, seed_val)

	var seats: Array = table_snap.get("seats", [])
	for seat_entry in seats:
		if not (seat_entry is Dictionary):
			continue
		_waiting_seats_grid.add_child(_build_waiting_seat_card(seat_entry, host_id, seat_portraits))


func _build_waiting_seat_card(
	seat_entry: Dictionary,
	host_account_id: String,
	seat_portraits: Dictionary
) -> Control:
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
	var pid := PortraitCatalog.normalize_portrait_id(
		PortraitCatalog.get_player_portrait_id()
		if is_me
		else String(seat_portraits.get(seat_id, PortraitCatalog.DEFAULT_PORTRAIT_ID))
	)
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
	_room_code_copy_token += 1
	var token := _room_code_copy_token
	_copy_room_code_button.text = tr("ONLINE_COPIED_BTN")
	AudioManager.play_tile_select()
	get_tree().create_timer(2.0).timeout.connect(func() -> void:
		if not is_instance_valid(self) or _room_code_copy_token != token:
			return
		_room_code_copied = false
		_copy_room_code_button.text = tr("ONLINE_COPY_BTN")
	)


func _open_achievements_drawer() -> void:
	AudioManager.play_tile_select()
	_achievements_overlay.visible = true
	_rebuild_achievements_list()


func _close_achievements_overlay() -> void:
	AudioManager.play_tile_select()
	_achievements_overlay.visible = false


func _close_password_overlay() -> void:
	AudioManager.play_tile_select()
	_pending_password_table_id = ""
	_password_overlay.visible = false


func _on_achievements_overlay_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_close_achievements_overlay()


func _on_password_overlay_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_close_password_overlay()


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
	_show_lobby_tabs_view()
	_request_ranked_data()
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
