extends Control
## Online Server Selector & Email-less Account Authentication Scene (`online_auth.tscn`).
## Supports Official (`wss://play.libreokey.org/ws`) and custom self-hosted servers,
## registration PoW progress, one-click alternative username suggestions, one-time
## recovery code confirmation modal, sign-in, session resume, and account recovery.

const MAIN_SCENE_PATH := "res://scenes/main.tscn"
const ONLINE_LOBBY_SCENE_PATH := "res://scenes/online_lobby.tscn"

const TAB_SIGN_IN := "sign_in"
const TAB_REGISTER := "register"
const TAB_RECOVER := "recover"

@onready var _back_button: Button = %BackButton
@onready var _page_title_label: Label = %PageTitleLabel
@onready var _page_subtitle_label: Label = %PageSubtitleLabel
@onready var _connection_pill: PanelContainer = %ConnectionPill
@onready var _connection_pill_label: Label = %ConnectionPillLabel
@onready var _lang_tr_button: Button = %LangTrButton
@onready var _lang_en_button: Button = %LangEnButton

@onready var _server_section_title: Label = %ServerSectionTitle
@onready var _server_preset_label: Label = %ServerPresetLabel
@onready var _server_preset_option: OptionButton = %ServerPresetOption
@onready var _remove_bookmark_button: Button = %RemoveBookmarkButton
@onready var _custom_server_name_input: LineEdit = %CustomServerNameInput
@onready var _custom_server_url_input: LineEdit = %CustomServerUrlInput
@onready var _save_bookmark_button: Button = %SaveBookmarkButton
@onready var _connect_server_button: Button = %ConnectServerButton
@onready var _server_hello_label: Label = %ServerHelloLabel

@onready var _sign_in_tab_button: Button = %SignInTabButton
@onready var _register_tab_button: Button = %RegisterTabButton
@onready var _recover_tab_button: Button = %RecoverTabButton
@onready var _resume_session_button: Button = %ResumeSessionButton

@onready var _feedback_banner: PanelContainer = %FeedbackBanner
@onready var _feedback_label: Label = %FeedbackLabel

@onready var _sign_in_form: VBoxContainer = %SignInForm
@onready var _sign_in_username_label: Label = %SignInUsernameLabel
@onready var _sign_in_username_input: LineEdit = %SignInUsernameInput
@onready var _sign_in_password_label: Label = %SignInPasswordLabel
@onready var _sign_in_password_input: LineEdit = %SignInPasswordInput
@onready var _sign_in_password_toggle_button: Button = %SignInPasswordToggleButton
@onready var _sign_in_submit_button: Button = %SignInSubmitButton

@onready var _register_form: VBoxContainer = %RegisterForm
@onready var _register_privacy_hint: Label = %RegisterPrivacyHint
@onready var _register_username_label: Label = %RegisterUsernameLabel
@onready var _register_username_input: LineEdit = %RegisterUsernameInput
@onready var _suggestions_box: VBoxContainer = %SuggestionsBox
@onready var _suggestions_label: Label = %SuggestionsLabel
@onready var _suggestions_flow: HFlowContainer = %SuggestionsFlow
@onready var _register_password_label: Label = %RegisterPasswordLabel
@onready var _register_password_input: LineEdit = %RegisterPasswordInput
@onready var _register_password_toggle_button: Button = %RegisterPasswordToggleButton
@onready var _register_confirm_label: Label = %RegisterConfirmLabel
@onready var _register_confirm_input: LineEdit = %RegisterConfirmInput
@onready var _register_confirm_toggle_button: Button = %RegisterConfirmToggleButton
@onready var _pow_status_row: HBoxContainer = %PowStatusRow
@onready var _pow_progress_bar: ProgressBar = %PowProgressBar
@onready var _pow_status_label: Label = %PowStatusLabel
@onready var _register_submit_button: Button = %RegisterSubmitButton

@onready var _recover_form: VBoxContainer = %RecoverForm
@onready var _recover_username_label: Label = %RecoverUsernameLabel
@onready var _recover_username_input: LineEdit = %RecoverUsernameInput
@onready var _recover_code_label: Label = %RecoverCodeLabel
@onready var _recover_code_input: LineEdit = %RecoverCodeInput
@onready var _recover_new_password_label: Label = %RecoverNewPasswordLabel
@onready var _recover_new_password_input: LineEdit = %RecoverNewPasswordInput
@onready var _recover_new_password_toggle_button: Button = %RecoverNewPasswordToggleButton
@onready var _recover_submit_button: Button = %RecoverSubmitButton

@onready var _recovery_modal_overlay: ColorRect = %RecoveryModalOverlay
@onready var _recovery_modal_title: Label = %RecoveryModalTitle
@onready var _recovery_modal_warning: Label = %RecoveryModalWarning
@onready var _recovery_code_value: LineEdit = %RecoveryCodeValue
@onready var _copy_recovery_code_button: Button = %CopyRecoveryCodeButton
@onready var _recovery_confirm_check: CheckBox = %RecoveryConfirmCheck
@onready var _recovery_continue_button: Button = %RecoveryContinueButton

var _active_tab: String = TAB_SIGN_IN
var _preset_urls: PackedStringArray = []
var _awaiting_recovery_ack: bool = false
var _pow_pulse_phase: float = 0.0
var _recovery_copied: bool = false
var _recovery_copy_token: int = 0


func _ready() -> void:
	_apply_static_styles()
	_connect_ui_signals()
	_connect_online_signals()
	_rebuild_server_presets()
	_custom_server_url_input.text = OnlineClient.get_selected_server_url()
	if not OnlineClient.get_username().is_empty():
		_sign_in_username_input.text = OnlineClient.get_username()
	_refresh_all_texts()
	_update_tab_visibility()
	_update_connection_ui()

	if OnlineClient.is_authenticated():
		call_deferred("_go_to_lobby")
	elif OnlineClient.get_connection_state() == OnlineClient.CONN_DISCONNECTED:
		OnlineClient.connect_to_server(OnlineClient.get_selected_server_url(), true)


func _process(delta: float) -> void:
	if OnlineClient.is_pow_in_progress():
		if ThemeManager.is_reduced_motion():
			_pow_progress_bar.value = 50.0
		else:
			_pow_pulse_phase += delta * 2.4
			_pow_progress_bar.value = 20.0 + 70.0 * (0.5 + 0.5 * sin(_pow_pulse_phase))


func _apply_static_styles() -> void:
	_page_subtitle_label.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_MUTED)
	_server_hello_label.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_MUTED)
	_register_privacy_hint.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_MUTED)
	_suggestions_label.add_theme_color_override("font_color", ThemeManager.COLOR_STATUS_WARN)
	_pow_status_label.add_theme_color_override("font_color", ThemeManager.COLOR_TILE_IVORY)
	_recovery_modal_warning.add_theme_color_override("font_color", ThemeManager.COLOR_STATUS_WARN)


func _connect_ui_signals() -> void:
	_back_button.pressed.connect(func() -> void:
		AudioManager.play_tile_select()
		get_tree().change_scene_to_file(MAIN_SCENE_PATH)
	)
	_lang_tr_button.pressed.connect(func() -> void: I18nManager.set_locale("tr"))
	_lang_en_button.pressed.connect(func() -> void: I18nManager.set_locale("en"))

	_server_preset_option.item_selected.connect(_on_server_preset_selected)
	_save_bookmark_button.pressed.connect(_on_save_bookmark_pressed)
	_remove_bookmark_button.pressed.connect(_on_remove_bookmark_pressed)
	_connect_server_button.pressed.connect(_on_connect_server_pressed)
	_custom_server_url_input.text_submitted.connect(func(_t: String) -> void: _on_connect_server_pressed())

	_sign_in_tab_button.pressed.connect(func() -> void: _select_tab(TAB_SIGN_IN))
	_register_tab_button.pressed.connect(func() -> void: _select_tab(TAB_REGISTER))
	_recover_tab_button.pressed.connect(func() -> void: _select_tab(TAB_RECOVER))
	_resume_session_button.pressed.connect(func() -> void:
		AudioManager.play_tile_select()
		_clear_feedback()
		OnlineClient.resume_session()
	)

	_bind_password_toggle(_sign_in_password_input, _sign_in_password_toggle_button)
	_bind_password_toggle(_register_password_input, _register_password_toggle_button)
	_bind_password_toggle(_register_confirm_input, _register_confirm_toggle_button)
	_bind_password_toggle(_recover_new_password_input, _recover_new_password_toggle_button)

	_sign_in_submit_button.pressed.connect(_on_sign_in_submitted)
	_sign_in_password_input.text_submitted.connect(func(_t: String) -> void: _on_sign_in_submitted())

	_register_submit_button.pressed.connect(_on_register_submitted)
	_register_confirm_input.text_submitted.connect(func(_t: String) -> void: _on_register_submitted())

	_recover_submit_button.pressed.connect(_on_recover_submitted)
	_recover_new_password_input.text_submitted.connect(func(_t: String) -> void: _on_recover_submitted())

	_copy_recovery_code_button.pressed.connect(_on_copy_recovery_code)
	_recovery_confirm_check.toggled.connect(func(checked: bool) -> void:
		_recovery_continue_button.disabled = not checked
	)
	_recovery_continue_button.pressed.connect(_on_recovery_continue_pressed)

	I18nManager.locale_changed.connect(func(_loc: String) -> void:
		_refresh_all_texts()
		_rebuild_server_presets()
		_update_connection_ui()
	)


func _connect_online_signals() -> void:
	OnlineClient.connection_state_changed.connect(_on_connection_state_changed)
	OnlineClient.server_hello_received.connect(_on_server_hello_received)
	OnlineClient.pow_solving_started.connect(_on_pow_solving_started)
	OnlineClient.pow_solving_finished.connect(_on_pow_solving_finished)
	OnlineClient.registration_succeeded.connect(_on_registration_succeeded)
	OnlineClient.authenticated.connect(_on_authenticated)
	OnlineClient.username_suggestions_received.connect(_on_username_suggestions_received)
	OnlineClient.protocol_error.connect(_on_protocol_error)
	OnlineClient.server_bookmarks_changed.connect(_rebuild_server_presets)


func _refresh_all_texts() -> void:
	var locale := I18nManager.get_locale()
	_lang_tr_button.button_pressed = locale == "tr"
	_lang_en_button.button_pressed = locale == "en"

	_back_button.text = "← %s" % tr("ACTION_BACK_MAIN")
	_page_title_label.text = tr("ONLINE_AUTH_TITLE")
	_page_subtitle_label.text = tr("ONLINE_AUTH_SUBTITLE")

	_server_section_title.text = tr("ONLINE_SERVER_SECTION")
	_server_preset_label.text = tr("ONLINE_SERVER_SAVED")
	_remove_bookmark_button.text = tr("ONLINE_SERVER_REMOVE")
	_custom_server_name_input.placeholder_text = tr("ONLINE_SERVER_NAME_PH")
	_custom_server_url_input.placeholder_text = tr("ONLINE_SERVER_URL_PH")
	_save_bookmark_button.text = tr("ONLINE_SERVER_SAVE")
	_connect_server_button.text = tr("ONLINE_SERVER_CONNECT")

	_sign_in_tab_button.text = tr("ONLINE_TAB_SIGN_IN")
	_register_tab_button.text = tr("ONLINE_TAB_REGISTER")
	_recover_tab_button.text = tr("ONLINE_TAB_RECOVER")
	_resume_session_button.text = tr("ONLINE_RESUME_SESSION")

	_sign_in_username_label.text = tr("ONLINE_USERNAME_LABEL")
	_sign_in_password_label.text = tr("ONLINE_PASSWORD_LABEL")
	_sign_in_submit_button.text = "%s →" % tr("ONLINE_TAB_SIGN_IN")

	_register_privacy_hint.text = tr("ONLINE_REGISTER_PRIVACY_HINT")
	_register_username_label.text = tr("ONLINE_USERNAME_LABEL")
	_suggestions_label.text = tr("ONLINE_USERNAME_SUGGESTIONS_HINT")
	_register_password_label.text = tr("ONLINE_PASSWORD_MIN_LABEL")
	_register_confirm_label.text = tr("ONLINE_PASSWORD_CONFIRM_LABEL")
	_register_submit_button.text = "%s →" % tr("ONLINE_TAB_REGISTER")

	_recover_username_label.text = tr("ONLINE_USERNAME_LABEL")
	_recover_code_label.text = tr("ONLINE_RECOVERY_CODE_LABEL")
	_recover_new_password_label.text = tr("ONLINE_NEW_PASSWORD_LABEL")
	_recover_submit_button.text = "%s →" % tr("ONLINE_RECOVER_SUBMIT")

	_recovery_modal_title.text = tr("ONLINE_RECOVERY_MODAL_TITLE")
	_recovery_modal_warning.text = tr("ONLINE_RECOVERY_MODAL_WARNING")
	_copy_recovery_code_button.text = tr("ONLINE_COPIED_BTN") if _recovery_copied else tr("ONLINE_COPY_BTN")
	_recovery_confirm_check.text = tr("ONLINE_RECOVERY_CONFIRM_CHECK")
	_recovery_continue_button.text = "%s →" % tr("ONLINE_CONTINUE_LOBBY")
	_refresh_password_toggle_texts()


func _bind_password_toggle(input: LineEdit, toggle_btn: Button) -> void:
	toggle_btn.toggled.connect(func(shown: bool) -> void:
		AudioManager.play_tile_select()
		input.secret = not shown
		toggle_btn.text = tr("ONLINE_PASSWORD_HIDE") if shown else tr("ONLINE_PASSWORD_SHOW")
	)


func _refresh_password_toggle_texts() -> void:
	_sign_in_password_toggle_button.text = (
		tr("ONLINE_PASSWORD_HIDE") if _sign_in_password_toggle_button.button_pressed else tr("ONLINE_PASSWORD_SHOW")
	)
	_register_password_toggle_button.text = (
		tr("ONLINE_PASSWORD_HIDE") if _register_password_toggle_button.button_pressed else tr("ONLINE_PASSWORD_SHOW")
	)
	_register_confirm_toggle_button.text = (
		tr("ONLINE_PASSWORD_HIDE") if _register_confirm_toggle_button.button_pressed else tr("ONLINE_PASSWORD_SHOW")
	)
	_recover_new_password_toggle_button.text = (
		tr("ONLINE_PASSWORD_HIDE") if _recover_new_password_toggle_button.button_pressed else tr("ONLINE_PASSWORD_SHOW")
	)


func _rebuild_server_presets() -> void:
	_server_preset_option.clear()
	_preset_urls.clear()
	var presets := OnlineClient.get_server_presets()
	var selected_url := OnlineClient.get_selected_server_url()
	var selected_idx := 0

	for idx in range(presets.size()):
		var entry: Dictionary = presets[idx]
		var url := String(entry.get("url", ""))
		var display_name := String(entry.get("name", url))
		var is_official := bool(entry.get("is_official", false))
		var tag := tr("ONLINE_BADGE_OFFICIAL") if is_official else tr("ONLINE_BADGE_SELF_HOSTED")
		_server_preset_option.add_item("[%s] %s — %s" % [tag, display_name, url], idx)
		_preset_urls.append(url)
		if url == selected_url:
			selected_idx = idx

	if _server_preset_option.item_count > 0:
		_server_preset_option.select(selected_idx)
	_remove_bookmark_button.disabled = selected_url == OnlineClient.OFFICIAL_SERVER_URL


func _on_server_preset_selected(index: int) -> void:
	if index < 0 or index >= _preset_urls.size():
		return
	var url := _preset_urls[index]
	_custom_server_url_input.text = url
	_remove_bookmark_button.disabled = url == OnlineClient.OFFICIAL_SERVER_URL
	_clear_feedback()
	OnlineClient.connect_to_server(url, true)


func _on_save_bookmark_pressed() -> void:
	var url := OnlineClient.save_server_bookmark(_custom_server_name_input.text, _custom_server_url_input.text)
	if url.is_empty():
		_show_feedback(tr("ONLINE_ERR_INVALID_URL"), true)
		return
	AudioManager.play_tile_select()
	_custom_server_url_input.text = url
	_show_feedback(tr("ONLINE_SERVER_SAVED_OK") % url, false)


func _on_remove_bookmark_pressed() -> void:
	var url := _custom_server_url_input.text.strip_edges()
	if url.is_empty() or url == OnlineClient.OFFICIAL_SERVER_URL:
		return
	AudioManager.play_tile_select()
	OnlineClient.remove_server_bookmark(url)
	_custom_server_url_input.text = OnlineClient.get_selected_server_url()


func _on_connect_server_pressed() -> void:
	AudioManager.play_tile_select()
	_clear_feedback()
	var normalized := OnlineClient.normalize_server_url(_custom_server_url_input.text)
	if normalized.is_empty():
		_show_feedback(tr("ONLINE_ERR_INVALID_URL"), true)
		return
	_custom_server_url_input.text = normalized
	OnlineClient.connect_to_server(normalized, true)


func _select_tab(tab_id: String) -> void:
	AudioManager.play_tile_select()
	_active_tab = tab_id
	_clear_feedback()
	_update_tab_visibility()


func _update_tab_visibility() -> void:
	_sign_in_tab_button.button_pressed = _active_tab == TAB_SIGN_IN
	_register_tab_button.button_pressed = _active_tab == TAB_REGISTER
	_recover_tab_button.button_pressed = _active_tab == TAB_RECOVER

	_sign_in_form.visible = _active_tab == TAB_SIGN_IN
	_register_form.visible = _active_tab == TAB_REGISTER
	_recover_form.visible = _active_tab == TAB_RECOVER


func _update_connection_ui() -> void:
	var state := OnlineClient.get_connection_state()
	var connected := state == OnlineClient.CONN_CONNECTED
	var pill_border := ThemeManager.COLOR_UI_BORDER
	var pill_text := tr("ONLINE_CONN_DISCONNECTED")

	match state:
		OnlineClient.CONN_CONNECTED:
			pill_border = ThemeManager.COLOR_STATUS_OK
			var hello := OnlineClient.get_server_hello()
			var tag := tr("ONLINE_BADGE_OFFICIAL") if bool(hello.get("is_official", false)) else tr("ONLINE_BADGE_SELF_HOSTED")
			pill_text = "%s • %s" % [tr("ONLINE_CONN_CONNECTED"), tag]
		OnlineClient.CONN_CONNECTING, OnlineClient.CONN_HANDSHAKING:
			pill_border = ThemeManager.COLOR_STATUS_WARN
			pill_text = tr("ONLINE_CONN_CONNECTING")
		OnlineClient.CONN_RECONNECTING:
			pill_border = ThemeManager.COLOR_STATUS_WARN
			pill_text = tr("ONLINE_CONN_RECONNECTING")
		_:
			pill_border = ThemeManager.COLOR_STATUS_DANGER
			pill_text = tr("ONLINE_CONN_DISCONNECTED")

	_connection_pill.add_theme_stylebox_override(
		"panel",
		ThemeManager.create_badge_stylebox(ThemeManager.COLOR_UI_BASE, pill_border)
	)
	_connection_pill_label.text = pill_text

	var hello := OnlineClient.get_server_hello()
	if connected and not hello.is_empty():
		var srv_name := String(hello.get("server_name", OnlineClient.get_selected_server_url()))
		var srv_ver := String(hello.get("server_version", ""))
		var pow_diff := int(hello.get("pow_difficulty", 0))
		var ttl_days := int(hello.get("inactive_account_ttl_days", 90))
		_server_hello_label.text = tr("ONLINE_SERVER_HELLO_INFO") % [srv_name, srv_ver, pow_diff, ttl_days]
	else:
		_server_hello_label.text = tr("ONLINE_SERVER_HELLO_WAIT") % OnlineClient.get_selected_server_url()

	_resume_session_button.visible = connected and OnlineClient.has_saved_session_for_selected_server()
	_sign_in_submit_button.disabled = not connected
	_register_submit_button.disabled = (not connected) or OnlineClient.is_pow_in_progress()
	_recover_submit_button.disabled = not connected


func _on_sign_in_submitted() -> void:
	AudioManager.play_tile_select()
	_clear_feedback()
	OnlineClient.login_account(_sign_in_username_input.text, _sign_in_password_input.text)


func _on_register_submitted() -> void:
	AudioManager.play_tile_select()
	_clear_feedback()
	_suggestions_box.visible = false
	var username := _register_username_input.text.strip_edges()
	var password := _register_password_input.text
	var confirm := _register_confirm_input.text
	if username.is_empty() or password.is_empty():
		_show_feedback(tr("ONLINE_ERR_FILL_FIELDS"), true)
		return
	if password.length() < 8:
		_show_feedback(tr("ONLINE_ERR_PASSWORD_SHORT"), true)
		return
	if password != confirm:
		_show_feedback(tr("ONLINE_ERR_PASSWORD_MISMATCH"), true)
		return
	OnlineClient.register_account(username, password)


func _on_recover_submitted() -> void:
	AudioManager.play_tile_select()
	_clear_feedback()
	if _recover_new_password_input.text.length() < 8:
		_show_feedback(tr("ONLINE_ERR_PASSWORD_SHORT"), true)
		return
	OnlineClient.recover_account(
		_recover_username_input.text,
		_recover_code_input.text,
		_recover_new_password_input.text
	)


func _on_connection_state_changed(_state: String, _detail: String) -> void:
	_update_connection_ui()


func _on_server_hello_received(_hello: Dictionary) -> void:
	_update_connection_ui()


func _on_pow_solving_started(username: String, difficulty: int) -> void:
	_pow_status_row.visible = true
	_pow_status_label.text = tr("ONLINE_POW_SOLVING") % [username, difficulty]
	_register_submit_button.disabled = true


func _on_pow_solving_finished(ok: bool, _nonce: int, elapsed_ms: int, error_message: String) -> void:
	if ok:
		_pow_progress_bar.value = 100.0
		_pow_status_label.text = tr("ONLINE_POW_DONE") % elapsed_ms
	else:
		_pow_status_row.visible = false
		_show_feedback(error_message, true)
	_update_connection_ui()


func _on_registration_succeeded(payload: Dictionary) -> void:
	_awaiting_recovery_ack = true
	_pow_status_row.visible = false
	_suggestions_box.visible = false
	_recovery_copied = false
	_recovery_code_value.text = String(payload.get("recovery_code", ""))
	_recovery_confirm_check.button_pressed = false
	_recovery_continue_button.disabled = true
	_copy_recovery_code_button.text = tr("ONLINE_COPY_BTN")
	_recovery_modal_overlay.visible = true
	AudioManager.play_meld_open()


func _on_authenticated(_payload: Dictionary) -> void:
	if _awaiting_recovery_ack:
		return
	_go_to_lobby()


func _on_username_suggestions_received(suggestions: PackedStringArray, message: String) -> void:
	_active_tab = TAB_REGISTER
	_update_tab_visibility()
	_pow_status_row.visible = false
	_show_feedback(message, true)

	for child in _suggestions_flow.get_children():
		child.queue_free()

	if suggestions.is_empty():
		_suggestions_box.visible = false
		return

	_suggestions_box.visible = true
	for candidate in suggestions:
		var chip := Button.new()
		chip.text = candidate
		chip.pressed.connect(func() -> void:
			AudioManager.play_tile_select()
			_register_username_input.text = candidate
			_suggestions_box.visible = false
			_clear_feedback()
			OnlineClient.register_account(candidate, _register_password_input.text)
		)
		_suggestions_flow.add_child(chip)


func _on_protocol_error(payload: Dictionary) -> void:
	_pow_status_row.visible = false
	_update_connection_ui()
	_show_feedback(OnlineClient.format_error_message(payload), true)


func _on_copy_recovery_code() -> void:
	DisplayServer.clipboard_set(_recovery_code_value.text)
	_recovery_copied = true
	_recovery_copy_token += 1
	var token := _recovery_copy_token
	_copy_recovery_code_button.text = tr("ONLINE_COPIED_BTN")
	AudioManager.play_tile_select()
	get_tree().create_timer(2.0).timeout.connect(func() -> void:
		if not is_instance_valid(self) or _recovery_copy_token != token:
			return
		_recovery_copied = false
		_copy_recovery_code_button.text = tr("ONLINE_COPY_BTN")
	)


func _on_recovery_continue_pressed() -> void:
	AudioManager.play_tile_select()
	_awaiting_recovery_ack = false
	_recovery_modal_overlay.visible = false
	_go_to_lobby()


func _go_to_lobby() -> void:
	get_tree().change_scene_to_file(ONLINE_LOBBY_SCENE_PATH)


func _show_feedback(message: String, is_error: bool) -> void:
	var border := ThemeManager.COLOR_STATUS_DANGER if is_error else ThemeManager.COLOR_STATUS_OK
	_feedback_banner.add_theme_stylebox_override(
		"panel",
		ThemeManager.create_badge_stylebox(ThemeManager.COLOR_UI_BASE, border)
	)
	_feedback_label.add_theme_color_override("font_color", border if is_error else ThemeManager.COLOR_TILE_IVORY)
	_feedback_label.text = message
	_feedback_banner.visible = true


func _clear_feedback() -> void:
	_feedback_banner.visible = false
	_feedback_label.text = ""
