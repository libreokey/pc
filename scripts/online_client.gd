extends Node
## Autoload singleton (`OnlineClient`) managing WebSocket connections and REST API calls
## to LibreOkey official and self-hosted servers via `libreokey_protocol` JSON envelopes,
## ranked matchmaking/leaderboard REST endpoints, and strictly online-only telemetry upload.
##
## Offline modes remain 100% independent of this manager; no network connection is
## opened until the player explicitly enters the online flow.

const BRIDGE_CLASS_NAME := &"LibreOkeyBridge"
const SETTINGS_PATH := "user://online_settings.cfg"
const OFFICIAL_SERVER_URL := "wss://play.libreokey.org/ws"
const OFFICIAL_SERVER_LABEL := "LibreOkey Official"
const CLIENT_VERSION := "0.1.0"
const HEARTBEAT_INTERVAL_SEC := 15.0
const QUEUE_POLL_INTERVAL_SEC := 2.0
const DEFAULT_CHAT_COOLDOWN_MS := 3000
const RECONNECT_BACKOFF_SECS: Array[float] = [1.0, 2.0, 4.0, 8.0, 15.0]

const CONN_DISCONNECTED := "disconnected"
const CONN_CONNECTING := "connecting"
const CONN_HANDSHAKING := "handshaking"
const CONN_CONNECTED := "connected"
const CONN_RECONNECTING := "reconnecting"

signal connection_state_changed(state: String, detail: String)
signal server_hello_received(hello: Dictionary)
signal pow_solving_started(username: String, difficulty: int)
signal pow_solving_finished(ok: bool, nonce: int, elapsed_ms: int, error_message: String)
signal registration_succeeded(payload: Dictionary)
signal authenticated(payload: Dictionary)
signal signed_out()
signal username_suggestions_received(suggestions: PackedStringArray, message: String)
signal table_list_received(tables: Array)
signal table_joined(table_snapshot: Dictionary, your_seat: String)
signal table_updated(table_snapshot: Dictionary)
signal table_left(table_id: String)
signal match_state_synced(table_id: String, turn_seq: int, view: Dictionary, deadline_ms: int)
signal match_events_received(table_id: String, turn_seq: int, events: Array)
signal reconnected(table_snapshot: Dictionary, your_seat: String, turn_seq: int, view: Dictionary, deadline_ms: int)
signal player_connection_changed(table_id: String, seat: String, status: Dictionary)
signal quick_chat_received(payload: Dictionary)
signal chat_cooldown_updated(remaining_ms: int, total_ms: int)
signal mute_state_updated(table_id: String, muted_seats: PackedStringArray)
signal achievements_unlocked(unlocks: Array, updated_rarest_badge: Dictionary)
signal protocol_error(error_payload: Dictionary)
signal server_bookmarks_changed()
signal ranked_eligibility_received(eligibility: Dictionary)
signal ranked_ratings_received(ratings_data: Dictionary)
signal ranked_leaderboard_received(leaderboard: Dictionary)
signal ranked_queue_state_changed(state: Dictionary)
signal ranked_error(error_payload: Dictionary)

var _bridge: RefCounted = null
var _socket: WebSocketPeer = null
var _connection_state: String = CONN_DISCONNECTED
var _auto_reconnect_enabled: bool = false
var _auto_resume_on_hello: bool = true
var _reconnect_attempt: int = 0
var _reconnect_timer_sec: float = 0.0
var _heartbeat_timer_sec: float = 0.0
var _next_request_id: int = 1
var _last_rtt_ms: int = -1

var _device_fingerprint: String = ""
var _selected_server_url: String = OFFICIAL_SERVER_URL
var _server_bookmarks: Array[Dictionary] = []
var _saved_sessions: Dictionary = {}
var _unlocked_online_achievements: Dictionary = {}

var _server_hello: Dictionary = {}
var _account_id: String = ""
var _username: String = ""
var _session_token: String = ""
var _rarest_badge: Dictionary = {}

var _active_table_id: String = ""
var _reconnect_token: String = ""
var _your_seat: String = ""
var _current_table: Dictionary = {}
var _last_turn_seq: int = 0
var _last_player_view: Dictionary = {}
var _last_turn_deadline_ms: int = 0
var _seat_connection_statuses: Dictionary = {}
var _muted_seats: PackedStringArray = []

var _ranked_eligibility: Dictionary = {}
var _ranked_ratings: Dictionary = {}
var _ranked_queue_state: Dictionary = {"status": "idle"}
var _queue_poll_timer_sec: float = 0.0
var _queue_poll_in_flight: bool = false
var _attaching_ranked_table_id: String = ""

var _chat_cooldown_remaining_ms: int = 0
var _chat_cooldown_total_ms: int = DEFAULT_CHAT_COOLDOWN_MS

var _pow_pending_username: String = ""
var _pow_pending_password: String = ""
var _pow_in_progress: bool = false

var _cached_quick_chat: Array = []
var _cached_achievements: Array = []


func _ready() -> void:
	_init_bridge()
	_load_settings()
	_refresh_static_catalogs()


func _exit_tree() -> void:
	_cancel_pow_job()
	if _socket != null:
		_socket.close(1000, "client_shutdown")
		_socket = null


func _process(delta: float) -> void:
	if _pow_in_progress:
		_poll_pow_job()

	if _chat_cooldown_remaining_ms > 0:
		_chat_cooldown_remaining_ms = maxi(0, _chat_cooldown_remaining_ms - int(round(delta * 1000.0)))
		chat_cooldown_updated.emit(_chat_cooldown_remaining_ms, _chat_cooldown_total_ms)

	if String(_ranked_queue_state.get("status", "idle")) == "queued" and is_authenticated():
		_queue_poll_timer_sec += delta
		if _queue_poll_timer_sec >= QUEUE_POLL_INTERVAL_SEC and not _queue_poll_in_flight:
			_queue_poll_timer_sec = 0.0
			poll_ranked_queue_status()

	if _connection_state == CONN_RECONNECTING:
		_reconnect_timer_sec -= delta
		if _reconnect_timer_sec <= 0.0:
			_open_socket(_selected_server_url)
		return

	if _socket == null:
		return

	_socket.poll()
	var ready_state := _socket.get_ready_state()

	match ready_state:
		WebSocketPeer.STATE_OPEN:
			if _connection_state == CONN_CONNECTING:
				_reconnect_attempt = 0
				_heartbeat_timer_sec = 0.0
				_set_connection_state(CONN_HANDSHAKING, _selected_server_url)
				_send_hello()
			while _socket != null and _socket.get_available_packet_count() > 0:
				var raw_packet: PackedByteArray = _socket.get_packet()
				if _socket.was_string_packet():
					_handle_server_frame(raw_packet.get_string_from_utf8())
			if _connection_state == CONN_CONNECTED:
				_heartbeat_timer_sec += delta
				if _heartbeat_timer_sec >= HEARTBEAT_INTERVAL_SEC:
					_heartbeat_timer_sec = 0.0
					send_heartbeat_ping()
		WebSocketPeer.STATE_CLOSED:
			var close_code := _socket.get_close_code()
			var close_reason := _socket.get_close_reason()
			_socket = null
			var detail := close_reason if not close_reason.is_empty() else str(close_code)
			if _auto_reconnect_enabled:
				_schedule_reconnect(detail)
			else:
				_set_connection_state(CONN_DISCONNECTED, detail)


func _init_bridge() -> void:
	if ClassDB.class_exists(BRIDGE_CLASS_NAME):
		var instance: Variant = ClassDB.instantiate(BRIDGE_CLASS_NAME)
		if instance is RefCounted:
			_bridge = instance


func _refresh_static_catalogs() -> void:
	if _bridge == null:
		return
	var chat_raw := String(_bridge.call("list_quick_chat_phrases_json"))
	var chat_parsed: Variant = JSON.parse_string(chat_raw)
	if chat_parsed is Dictionary and bool(chat_parsed.get("ok", false)):
		_cached_quick_chat = chat_parsed.get("phrases", [])

	var ach_raw := String(_bridge.call("list_achievements_catalog_json"))
	var ach_parsed: Variant = JSON.parse_string(ach_raw)
	if ach_parsed is Dictionary and bool(ach_parsed.get("ok", false)):
		_cached_achievements = ach_parsed.get("achievements", [])


# -----------------------------------------------------------------------------
# Public State & Server Selector / Bookmarks API
# -----------------------------------------------------------------------------

func get_connection_state() -> String:
	return _connection_state


func is_socket_connected() -> bool:
	return _connection_state == CONN_CONNECTED


func is_authenticated() -> bool:
	return not _session_token.is_empty() and not _account_id.is_empty() and _connection_state == CONN_CONNECTED


func has_saved_session_for_selected_server() -> bool:
	var entry: Dictionary = _saved_sessions.get(_selected_server_url, {})
	return not String(entry.get("session_token", "")).is_empty()


func is_pow_in_progress() -> bool:
	return _pow_in_progress


func get_selected_server_url() -> String:
	return _selected_server_url


func get_http_base_url() -> String:
	if _bridge != null:
		var derived := String(_bridge.call("derive_http_base_url", _selected_server_url)).strip_edges()
		if not derived.is_empty():
			return derived
	var fallback := _selected_server_url.strip_edges()
	if fallback.begins_with("wss://"):
		fallback = "https://" + fallback.substr(6)
	elif fallback.begins_with("ws://"):
		fallback = "http://" + fallback.substr(5)
	if fallback.ends_with("/ws"):
		fallback = fallback.substr(0, fallback.length() - 3)
	return fallback.trim_suffix("/")


func is_official_server_selected() -> bool:
	if not _server_hello.is_empty():
		return bool(_server_hello.get("is_official", _selected_server_url == OFFICIAL_SERVER_URL))
	return _selected_server_url == OFFICIAL_SERVER_URL


func get_server_hello() -> Dictionary:
	return _server_hello.duplicate(true)


func get_pow_difficulty() -> int:
	return int(_server_hello.get("pow_difficulty", 18))


func get_account_id() -> String:
	return _account_id


func get_username() -> String:
	return _username


func get_rarest_badge() -> Dictionary:
	return _rarest_badge.duplicate(true)


func get_active_table_id() -> String:
	return _active_table_id


func get_your_seat() -> String:
	return _your_seat


func get_current_table() -> Dictionary:
	return _current_table.duplicate(true)


func get_last_player_view() -> Dictionary:
	return _last_player_view.duplicate(true)


func get_last_turn_seq() -> int:
	return _last_turn_seq


func get_last_turn_deadline_ms() -> int:
	return _last_turn_deadline_ms


func get_last_rtt_ms() -> int:
	return _last_rtt_ms


func get_seat_connection_statuses() -> Dictionary:
	return _seat_connection_statuses.duplicate(true)


func get_muted_seats() -> PackedStringArray:
	return _muted_seats.duplicate()


func is_seat_muted(seat_id: String) -> bool:
	return _muted_seats.has(seat_id.to_lower())


func get_chat_cooldown_remaining_ms() -> int:
	return _chat_cooldown_remaining_ms


func get_chat_cooldown_total_ms() -> int:
	return _chat_cooldown_total_ms


func has_active_match() -> bool:
	return not _active_table_id.is_empty() and not _last_player_view.is_empty()


func get_ranked_eligibility() -> Dictionary:
	return _ranked_eligibility.duplicate(true)


func get_ranked_ratings() -> Dictionary:
	return _ranked_ratings.duplicate(true)


func get_ranked_queue_state() -> Dictionary:
	return _ranked_queue_state.duplicate(true)


func is_in_ranked_queue() -> bool:
	return String(_ranked_queue_state.get("status", "idle")) == "queued"


func get_ranked_metadata() -> Dictionary:
	if _bridge == null:
		return {}
	var raw := String(_bridge.call("list_ranked_metadata_json"))
	var parsed: Variant = JSON.parse_string(raw)
	return parsed if parsed is Dictionary else {}


func validate_partner_uuid(raw_uuid: String) -> bool:
	if _bridge != null:
		return bool(_bridge.call("validate_partner_uuid", raw_uuid))
	var trimmed := raw_uuid.strip_edges()
	return trimmed.length() == 36 and trimmed.count("-") == 4


func get_server_presets() -> Array[Dictionary]:
	var presets: Array[Dictionary] = [
		{
			"name": OFFICIAL_SERVER_LABEL,
			"url": OFFICIAL_SERVER_URL,
			"is_official": true,
		}
	]
	for item in _server_bookmarks:
		var url := String(item.get("url", "")).strip_edges()
		if url.is_empty() or url == OFFICIAL_SERVER_URL:
			continue
		presets.append({
			"name": String(item.get("name", url)),
			"url": url,
			"is_official": false,
		})
	return presets


func normalize_server_url(raw_url: String) -> String:
	var trimmed := raw_url.strip_edges()
	if trimmed.is_empty():
		return ""
	if trimmed.begins_with("https://"):
		trimmed = "wss://" + trimmed.substr(8)
	elif trimmed.begins_with("http://"):
		trimmed = "ws://" + trimmed.substr(7)
	elif not trimmed.begins_with("ws://") and not trimmed.begins_with("wss://"):
		if trimmed.begins_with("localhost") or trimmed.begins_with("127.0.0.1") or trimmed.begins_with("[::1]"):
			trimmed = "ws://" + trimmed
		else:
			trimmed = "wss://" + trimmed
	if trimmed.ends_with("/"):
		trimmed = trimmed.substr(0, trimmed.length() - 1)
	if not trimmed.ends_with("/ws"):
		var scheme_end := trimmed.find("://")
		var path_slash := trimmed.find("/", scheme_end + 3) if scheme_end >= 0 else -1
		if path_slash == -1:
			trimmed += "/ws"
	return trimmed


func save_server_bookmark(label: String, raw_url: String) -> String:
	var url := normalize_server_url(raw_url)
	if url.is_empty() or url == OFFICIAL_SERVER_URL:
		return url
	var clean_name := label.strip_edges()
	if clean_name.is_empty():
		clean_name = url.replace("wss://", "").replace("ws://", "").replace("/ws", "")
	var updated := false
	for idx in range(_server_bookmarks.size()):
		if String(_server_bookmarks[idx].get("url", "")) == url:
			_server_bookmarks[idx]["name"] = clean_name
			updated = true
			break
	if not updated:
		_server_bookmarks.append({"name": clean_name, "url": url})
	_save_settings()
	server_bookmarks_changed.emit()
	return url


func remove_server_bookmark(raw_url: String) -> void:
	var url := normalize_server_url(raw_url)
	if url == OFFICIAL_SERVER_URL:
		return
	var next_list: Array[Dictionary] = []
	for item in _server_bookmarks:
		if String(item.get("url", "")) != url:
			next_list.append(item)
	_server_bookmarks = next_list
	if _selected_server_url == url:
		_selected_server_url = OFFICIAL_SERVER_URL
	_save_settings()
	server_bookmarks_changed.emit()


func get_quick_chat_phrases() -> Array:
	if _cached_quick_chat.is_empty():
		_refresh_static_catalogs()
	return _cached_quick_chat.duplicate(true)


func get_achievements_catalog() -> Array:
	if _cached_achievements.is_empty():
		_refresh_static_catalogs()
	return _cached_achievements.duplicate(true)


func get_unlocked_online_achievement_ids() -> PackedStringArray:
	var raw_list: Array = _unlocked_online_achievements.get(_selected_server_url, [])
	var ids := PackedStringArray()
	for entry in raw_list:
		var id_str := String(entry)
		if not id_str.is_empty() and not ids.has(id_str):
			ids.append(id_str)
	if not _rarest_badge.is_empty():
		var rarest_id := String(_rarest_badge.get("achievement_id", ""))
		if not rarest_id.is_empty() and not ids.has(rarest_id):
			ids.append(rarest_id)
	return ids


func validate_room_code(raw_code: String) -> Dictionary:
	if _bridge == null:
		return {"ok": false, "normalized": "", "error": "bridge_unavailable"}
	var normalized := String(_bridge.call("validate_room_code", raw_code)).strip_edges()
	if normalized.is_empty():
		return {"ok": false, "normalized": "", "error": "invalid_room_code"}
	return {"ok": true, "normalized": normalized, "error": ""}


func format_rarest_badge(badge: Dictionary) -> Dictionary:
	if badge.is_empty() or _bridge == null:
		return {"ok": false}
	var raw := String(_bridge.call("format_rarest_badge_json", JSON.stringify(badge)))
	var parsed: Variant = JSON.parse_string(raw)
	if parsed is Dictionary:
		return parsed
	return {"ok": false}


func get_phrase_text(phrase_id: String) -> String:
	var is_en := I18nManager.get_locale() == "en"
	for entry in get_quick_chat_phrases():
		if entry is Dictionary and String(entry.get("id", "")) == phrase_id:
			return String(entry.get("en", "") if is_en else entry.get("tr", ""))
	return phrase_id


func get_achievement_title(achievement_id: String) -> String:
	var key := "ACH_" + achievement_id.to_upper() + "_TITLE"
	var translated := tr(key)
	if translated != key:
		return translated
	return achievement_id.replace("_", " ").capitalize()


func get_achievement_description(achievement_id: String) -> String:
	var key := "ACH_" + achievement_id.to_upper() + "_DESC"
	var translated := tr(key)
	if translated != key:
		return translated
	return ""


func get_rarity_label(rarity: String) -> String:
	match rarity:
		"ultra_rare":
			return tr("RARITY_ULTRA_RARE")
		"rare":
			return tr("RARITY_RARE")
		"uncommon":
			return tr("RARITY_UNCOMMON")
		_:
			return tr("RARITY_COMMON")


func get_rarity_color(rarity: String) -> Color:
	match rarity:
		"ultra_rare":
			return Color(0.95, 0.72, 0.22, 1.0)
		"rare":
			return Color(0.68, 0.46, 0.96, 1.0)
		"uncommon":
			return Color(0.28, 0.76, 0.62, 1.0)
		_:
			return Color(0.56, 0.64, 0.72, 1.0)


func get_tier_color(tier: String) -> Color:
	match tier:
		"platinum":
			return Color(0.70, 0.88, 0.98, 1.0)
		"gold":
			return Color(0.94, 0.76, 0.24, 1.0)
		"silver":
			return Color(0.76, 0.80, 0.86, 1.0)
		_:
			return Color(0.80, 0.54, 0.34, 1.0)


# -----------------------------------------------------------------------------
# Connection & Authentication API
# -----------------------------------------------------------------------------

func connect_to_server(raw_url: String = "", auto_resume: bool = true) -> bool:
	var target_url := _selected_server_url if raw_url.strip_edges().is_empty() else normalize_server_url(raw_url)
	if target_url.is_empty():
		_emit_local_error("invalid_server_url", tr("ONLINE_ERR_INVALID_URL"))
		return false

	var switching_server := target_url != _selected_server_url
	_selected_server_url = target_url
	_auto_resume_on_hello = auto_resume
	_auto_reconnect_enabled = true
	_reconnect_attempt = 0

	if switching_server:
		_clear_runtime_session(false)
		_load_saved_session_for_server(target_url)
		_save_settings()
	elif _session_token.is_empty():
		_load_saved_session_for_server(target_url)

	return _open_socket(target_url)


func disconnect_from_server(clear_match: bool = false) -> void:
	if _pow_in_progress:
		_cancel_pow_job()
	_auto_reconnect_enabled = false
	_reconnect_attempt = 0
	if _socket != null:
		_socket.close(1000, "user_disconnect")
		_socket = null
	_server_hello = {}
	if clear_match:
		_clear_active_table_state()
	_set_connection_state(CONN_DISCONNECTED, "")


func sign_out() -> void:
	_saved_sessions.erase(_selected_server_url)
	_save_settings()
	_clear_runtime_session(true)
	signed_out.emit()


func register_account(username: String, password: String) -> void:
	var clean_user := username.strip_edges()
	if clean_user.is_empty() or password.is_empty():
		_emit_local_error("invalid_credentials", tr("ONLINE_ERR_FILL_FIELDS"))
		return
	if _connection_state != CONN_CONNECTED:
		_emit_local_error("not_connected", tr("ONLINE_ERR_NOT_CONNECTED"))
		return
	if _pow_in_progress:
		return

	var difficulty := get_pow_difficulty()
	_pow_pending_username = clean_user
	_pow_pending_password = password
	_pow_in_progress = true
	pow_solving_started.emit(clean_user, difficulty)

	if _bridge != null:
		var start_raw := String(_bridge.call("start_registration_pow_async", clean_user, difficulty))
		var start_parsed: Variant = JSON.parse_string(start_raw)
		if start_parsed is Dictionary and bool(start_parsed.get("ok", false)):
			return
	_solve_pow_synchronously(clean_user, difficulty)


func _poll_pow_job() -> void:
	if not _pow_in_progress:
		return
	if _bridge == null:
		_on_pow_worker_finished("", 0)
		return
	var raw := String(_bridge.call("poll_registration_pow_json"))
	var parsed: Variant = JSON.parse_string(raw)
	if not (parsed is Dictionary):
		return
	var status := String(parsed.get("status", "idle"))
	if status == "running":
		return
	if status == "done":
		var nonce_str := String(parsed.get("nonce", "")).strip_edges() if bool(parsed.get("ok", false)) else ""
		var elapsed_ms := int(parsed.get("elapsed_ms", 0))
		_on_pow_worker_finished(nonce_str, elapsed_ms)
	else:
		_pow_in_progress = false
		_pow_pending_password = ""


func _solve_pow_synchronously(username: String, difficulty: int) -> void:
	var started_ms := Time.get_ticks_msec()
	var nonce_str := ""
	if _bridge != null:
		nonce_str = String(_bridge.call("solve_registration_pow", username, difficulty)).strip_edges()
	var elapsed_ms := maxi(0, Time.get_ticks_msec() - started_ms)
	_on_pow_worker_finished(nonce_str, elapsed_ms)


func _on_pow_worker_finished(nonce_str: String, elapsed_ms: int) -> void:
	_pow_in_progress = false
	if nonce_str.is_empty() or not nonce_str.is_valid_int():
		_pow_pending_password = ""
		var err_msg := "pow_failed"
		pow_solving_finished.emit(false, 0, elapsed_ms, err_msg)
		_emit_local_error("pow_failed", err_msg)
		return

	var nonce := int(nonce_str)
	pow_solving_finished.emit(true, nonce, elapsed_ms, "")

	_send_client_message({
		"type": "register_account",
		"payload": {
			"username": _pow_pending_username,
			"password": _pow_pending_password,
			"pow_nonce": nonce,
			"device_fingerprint": _device_fingerprint,
		},
	})
	_pow_pending_password = ""


func _cancel_pow_job() -> void:
	_pow_in_progress = false
	_pow_pending_password = ""
	if _bridge != null:
		_bridge.call("cancel_registration_pow")


func login_account(username: String, password: String) -> void:
	var clean_user := username.strip_edges()
	if clean_user.is_empty() or password.is_empty():
		_emit_local_error("invalid_credentials", tr("ONLINE_ERR_FILL_FIELDS"))
		return
	_send_client_message({
		"type": "login_account",
		"payload": {
			"username": clean_user,
			"password": password,
			"device_fingerprint": _device_fingerprint,
		},
	})


func recover_account(username: String, recovery_code: String, new_password: String) -> void:
	var clean_user := username.strip_edges()
	var clean_code := recovery_code.strip_edges()
	if clean_user.is_empty() or clean_code.is_empty() or new_password.is_empty():
		_emit_local_error("invalid_credentials", tr("ONLINE_ERR_FILL_FIELDS"))
		return
	_send_client_message({
		"type": "recover_account",
		"payload": {
			"username": clean_user,
			"recovery_code": clean_code,
			"new_password": new_password,
			"device_fingerprint": _device_fingerprint,
		},
	})


func resume_session(token: String = "") -> void:
	var target_token := _session_token if token.is_empty() else token
	if target_token.is_empty():
		return
	_send_client_message({
		"type": "resume_session",
		"payload": {
			"session_token": target_token,
			"device_fingerprint": _device_fingerprint,
		},
	})


# -----------------------------------------------------------------------------
# Lobby, Friend Table & Gameplay Actions API (WebSocket)
# -----------------------------------------------------------------------------

func list_tables(filter: Dictionary = {}) -> void:
	var payload_filter := {}
	if filter.has("variant_id") and not String(filter["variant_id"]).is_empty():
		payload_filter["variant_id"] = String(filter["variant_id"])
	if filter.has("play_mode") and not String(filter["play_mode"]).is_empty():
		payload_filter["play_mode"] = String(filter["play_mode"])
	if filter.has("kind") and not String(filter["kind"]).is_empty():
		payload_filter["kind"] = String(filter["kind"])
	payload_filter["hide_full"] = bool(filter.get("hide_full", false))
	payload_filter["hide_in_progress"] = bool(filter.get("hide_in_progress", false))
	payload_filter["hide_password_protected"] = bool(filter.get("hide_password_protected", false))
	var query := String(filter.get("search_query", "")).strip_edges()
	if not query.is_empty():
		payload_filter["search_query"] = query

	_send_client_message({
		"type": "list_tables",
		"payload": {
			"filter": payload_filter,
		},
	})


func create_table(
	table_name: String,
	kind: String,
	variant_id: String,
	play_mode: String,
	folding_mode: String = "non_folding",
	classic_starting_score: int = 20,
	password: String = "",
	fill_empty_with_ai: bool = true,
	ai_difficulty: String = "medium",
	turn_timeout_secs: int = 30
) -> void:
	var rules: Dictionary = {
		"variant_id": variant_id,
		"play_mode": play_mode,
		"fill_empty_with_ai": fill_empty_with_ai,
		"turn_timeout_secs": clampi(turn_timeout_secs, 10, 120),
	}
	if fill_empty_with_ai and not ai_difficulty.is_empty():
		rules["ai_difficulty"] = ai_difficulty

	if variant_id == "okey101":
		rules["okey101_config"] = {
			"play_mode": play_mode,
			"folding": folding_mode,
			"min_series_open": 101,
			"min_pairs_open": 5,
			"foul_penalty": 101,
			"unopened_penalty": 202,
			"win_bonus": -101,
		}
	else:
		rules["classic_config"] = {
			"play_mode": play_mode,
			"starting_score": clampi(classic_starting_score, 5, 100),
			"allow_indicator_declaration": true,
		}

	var payload: Dictionary = {
		"name": table_name.strip_edges(),
		"kind": kind,
		"rules": rules,
	}
	var clean_password := password.strip_edges()
	if not clean_password.is_empty():
		payload["password"] = clean_password

	_send_client_message({
		"type": "create_table",
		"payload": payload,
	})


func join_table(table_id: String, password: String = "") -> void:
	var payload: Dictionary = {
		"table_id": table_id,
	}
	var clean_password := password.strip_edges()
	if not clean_password.is_empty():
		payload["password"] = clean_password
	_send_client_message({
		"type": "join_table",
		"payload": payload,
	})


func join_by_room_code(raw_code: String, password: String = "") -> bool:
	var check := validate_room_code(raw_code)
	if not bool(check.get("ok", false)):
		_emit_local_error("invalid_room_code", tr("ONLINE_ERR_INVALID_ROOM_CODE"))
		return false
	var payload: Dictionary = {
		"room_code": String(check.get("normalized", "")),
	}
	var clean_password := password.strip_edges()
	if not clean_password.is_empty():
		payload["password"] = clean_password
	_send_client_message({
		"type": "join_by_room_code",
		"payload": payload,
	})
	return true


func leave_table(table_id: String = "") -> void:
	var target := _active_table_id if table_id.is_empty() else table_id
	if target.is_empty():
		return
	_send_client_message({
		"type": "leave_table",
		"payload": {
			"table_id": target,
		},
	})


func start_table_match(table_id: String = "") -> void:
	var target := _active_table_id if table_id.is_empty() else table_id
	if target.is_empty():
		return
	_send_client_message({
		"type": "start_table_match",
		"payload": {
			"table_id": target,
		},
	})


func submit_game_action(variant_id: String, action_dict: Dictionary) -> void:
	if _active_table_id.is_empty():
		return
	_send_client_message({
		"type": "submit_action",
		"payload": {
			"table_id": _active_table_id,
			"turn_seq": _last_turn_seq,
			"action": {
				"variant": variant_id,
				"action": action_dict,
			},
		},
	})


func reconnect_active_table() -> void:
	if _active_table_id.is_empty() or _reconnect_token.is_empty():
		return
	_send_client_message({
		"type": "reconnect_table",
		"payload": {
			"table_id": _active_table_id,
			"reconnect_token": _reconnect_token,
		},
	})


func send_quick_chat(phrase_id: String) -> bool:
	if _active_table_id.is_empty():
		return false
	if _chat_cooldown_remaining_ms > 0:
		return false
	_chat_cooldown_total_ms = DEFAULT_CHAT_COOLDOWN_MS
	_chat_cooldown_remaining_ms = DEFAULT_CHAT_COOLDOWN_MS
	chat_cooldown_updated.emit(_chat_cooldown_remaining_ms, _chat_cooldown_total_ms)
	_send_client_message({
		"type": "send_quick_chat",
		"payload": {
			"table_id": _active_table_id,
			"phrase": phrase_id,
		},
	})
	return true


func set_seat_mute(target_seat: String, muted: bool) -> void:
	if _active_table_id.is_empty():
		return
	_send_client_message({
		"type": "set_seat_mute",
		"payload": {
			"table_id": _active_table_id,
			"target_seat": target_seat.to_lower(),
			"muted": muted,
		},
	})


func send_heartbeat_ping() -> void:
	_send_client_message({
		"type": "heartbeat_ping",
		"payload": {
			"client_time_ms": Time.get_ticks_msec(),
		},
	})


# -----------------------------------------------------------------------------
# Ranked Queue, Training Eligibility, Ratings & 7/30/365 Leaderboards (HTTP REST)
# -----------------------------------------------------------------------------

func fetch_ranked_eligibility() -> void:
	if not is_authenticated():
		return
	_http_json_request(
		HTTPClient.METHOD_GET,
		"/api/v1/ranked/eligibility",
		true,
		"",
		func(ok: bool, _status: int, data: Variant, err_payload: Dictionary) -> void:
			if ok and data is Dictionary:
				_ranked_eligibility = data.duplicate(true)
				ranked_eligibility_received.emit(_ranked_eligibility.duplicate(true))
			elif not err_payload.is_empty():
				ranked_error.emit(err_payload)
	)


func fetch_ranked_ratings(account_id: String = "") -> void:
	var target_id := _account_id if account_id.strip_edges().is_empty() else account_id.strip_edges()
	if target_id.is_empty():
		return
	_http_json_request(
		HTTPClient.METHOD_GET,
		"/api/v1/ranked/ratings/%s" % target_id.uri_encode(),
		false,
		"",
		func(ok: bool, _status: int, data: Variant, err_payload: Dictionary) -> void:
			if ok and data is Dictionary:
				if target_id == _account_id:
					_ranked_ratings = data.duplicate(true)
				ranked_ratings_received.emit(data.duplicate(true))
			elif not err_payload.is_empty():
				ranked_error.emit(err_payload)
	)


func fetch_leaderboard(ladder: String, window: String, limit: int = 50, offset: int = 0) -> void:
	var clean_ladder := ladder.strip_edges().to_lower()
	var clean_window := window.strip_edges().to_lower()
	var path := "/api/v1/ranked/leaderboards/%s/%s?limit=%d&offset=%d" % [
		clean_ladder.uri_encode(),
		clean_window.uri_encode(),
		clampi(limit, 1, 100),
		maxi(0, offset),
	]
	_http_json_request(
		HTTPClient.METHOD_GET,
		path,
		false,
		"",
		func(ok: bool, _status: int, data: Variant, err_payload: Dictionary) -> void:
			if ok and data is Dictionary:
				ranked_leaderboard_received.emit(data.duplicate(true))
			elif not err_payload.is_empty():
				ranked_error.emit(err_payload)
	)


func join_ranked_queue(ladder: String, partner_account_id: String = "") -> void:
	if not is_authenticated():
		_emit_ranked_local_error("unauthorized", tr("ONLINE_ERR_NOT_CONNECTED"))
		return
	var body: Dictionary = {
		"ladder": ladder.strip_edges().to_lower(),
	}
	var clean_partner := partner_account_id.strip_edges()
	if not clean_partner.is_empty():
		if not validate_partner_uuid(clean_partner):
			_emit_ranked_local_error("invalid_duo_partner_uuid", tr("RANKED_ERR_INVALID_PARTNER_UUID"))
			return
		body["partner_account_id"] = clean_partner

	_http_json_request(
		HTTPClient.METHOD_POST,
		"/api/v1/ranked/queue/join",
		true,
		JSON.stringify(body),
		func(ok: bool, _status: int, data: Variant, err_payload: Dictionary) -> void:
			if ok and data is Dictionary:
				_handle_ranked_queue_state(data)
			elif not err_payload.is_empty():
				ranked_error.emit(err_payload)
	)


func poll_ranked_queue_status() -> void:
	if not is_authenticated() or _queue_poll_in_flight:
		return
	_queue_poll_in_flight = true
	_http_json_request(
		HTTPClient.METHOD_GET,
		"/api/v1/ranked/queue/status",
		true,
		"",
		func(ok: bool, _status: int, data: Variant, err_payload: Dictionary) -> void:
			_queue_poll_in_flight = false
			if ok and data is Dictionary:
				_handle_ranked_queue_state(data)
			elif not err_payload.is_empty():
				# Stop silent polling spam if session expired or unauthorized
				var code := String(err_payload.get("error", err_payload.get("code", "")))
				if code == "unauthorized" or code == "session_expired":
					_ranked_queue_state = {"status": "idle"}
					ranked_queue_state_changed.emit(_ranked_queue_state.duplicate(true))
					ranked_error.emit(err_payload)
	)


func leave_ranked_queue() -> void:
	if not is_authenticated():
		_ranked_queue_state = {"status": "idle"}
		ranked_queue_state_changed.emit(_ranked_queue_state.duplicate(true))
		return
	_http_json_request(
		HTTPClient.METHOD_POST,
		"/api/v1/ranked/queue/leave",
		true,
		"{}",
		func(ok: bool, _status: int, _data: Variant, err_payload: Dictionary) -> void:
			if ok:
				_queue_poll_timer_sec = 0.0
				_ranked_queue_state = {"status": "idle"}
				ranked_queue_state_changed.emit(_ranked_queue_state.duplicate(true))
			elif not err_payload.is_empty():
				ranked_error.emit(err_payload)
	)


## Sends a Rust-validated `OnlineMatchTelemetryBatch` JSON string asynchronously to
## `POST /api/v1/telemetry/match`. Strictly no-ops unless authenticated inside an eligible
## online match (`public_casual` or `ranked`); NEVER transmits for offline modes or `friend_table`.
func submit_online_telemetry_batch(batch_json: String) -> void:
	if not is_authenticated():
		return
	if batch_json.strip_edges().is_empty():
		return
	if _active_table_id.is_empty():
		return
	var table_kind := String(_current_table.get("kind", "")).to_lower()
	if table_kind != "public_casual" and table_kind != "ranked":
		return

	_http_json_request(
		HTTPClient.METHOD_POST,
		"/api/v1/telemetry/match",
		true,
		batch_json,
		func(_ok: bool, _status: int, _data: Variant, _err_payload: Dictionary) -> void:
			# Intentionally silent: server always responds 202 Accepted { "accepted": true }.
			pass
	)


func _handle_ranked_queue_state(state: Dictionary) -> void:
	_ranked_queue_state = state.duplicate(true)
	var status := String(_ranked_queue_state.get("status", "idle"))
	if status == "queued":
		_queue_poll_timer_sec = 0.0
	ranked_queue_state_changed.emit(_ranked_queue_state.duplicate(true))
	if status == "matched":
		_attach_matched_ranked_table(_ranked_queue_state)


func _attach_matched_ranked_table(matched_state: Dictionary) -> void:
	var table_id := String(matched_state.get("table_id", "")).strip_edges()
	var seat := String(matched_state.get("seat", "")).strip_edges().to_lower()
	var reconnect_token := String(matched_state.get("reconnect_token", "")).strip_edges()
	if table_id.is_empty() or reconnect_token.is_empty():
		return
	if _attaching_ranked_table_id == table_id:
		return
	_attaching_ranked_table_id = table_id
	_active_table_id = table_id
	_your_seat = seat
	_reconnect_token = reconnect_token
	reconnect_active_table()


func _http_json_request(
	method: int,
	path: String,
	require_auth: bool,
	body_json: String,
	on_done: Callable
) -> void:
	var base_url := get_http_base_url()
	if base_url.is_empty():
		on_done.call(false, 0, null, {
			"error": "invalid_server_url",
			"fallback_tr": tr("ONLINE_ERR_INVALID_URL"),
			"fallback_en": tr("ONLINE_ERR_INVALID_URL"),
		})
		return

	if require_auth and _session_token.is_empty():
		on_done.call(false, 401, null, {
			"error": "unauthorized",
			"i18n_key": "error.auth.unauthorized",
		})
		return

	var req := HTTPRequest.new()
	req.timeout = 15.0
	add_child(req)

	var headers := PackedStringArray(["Accept: application/json"])
	if require_auth:
		headers.append("Authorization: Bearer %s" % _session_token)
	if not body_json.is_empty():
		headers.append("Content-Type: application/json")

	var full_url := base_url + path
	req.request_completed.connect(func(result: int, response_code: int, _resp_headers: PackedStringArray, body: PackedByteArray) -> void:
		req.queue_free()
		var body_text := body.get_string_from_utf8()
		var parsed: Variant = JSON.parse_string(body_text) if not body_text.strip_edges().is_empty() else null

		if result != HTTPRequest.RESULT_SUCCESS:
			on_done.call(false, response_code, null, {
				"error": "network_request_failed",
				"fallback_tr": tr("ONLINE_ERR_CONNECT_FAILED"),
				"fallback_en": tr("ONLINE_ERR_CONNECT_FAILED"),
			})
			return

		if response_code >= 200 and response_code < 300:
			on_done.call(true, response_code, parsed, {})
			return

		var err_dict: Dictionary = parsed.duplicate(true) if parsed is Dictionary else {
			"error": "http_%d" % response_code,
			"message": body_text.strip_edges(),
		}
		on_done.call(false, response_code, null, err_dict)
	)

	var start_err := req.request(full_url, headers, method, body_json)
	if start_err != OK:
		req.queue_free()
		on_done.call(false, 0, null, {
			"error": "http_start_failed",
			"fallback_tr": tr("ONLINE_ERR_CONNECT_FAILED"),
			"fallback_en": tr("ONLINE_ERR_CONNECT_FAILED"),
		})


func _emit_ranked_local_error(code: String, message: String) -> void:
	ranked_error.emit({
		"error": code,
		"message": message,
		"i18n_key": "error." + code,
		"fallback_tr": message,
		"fallback_en": message,
		"details": {},
	})


# -----------------------------------------------------------------------------
# Internal WebSocket Transport & Protocol Dispatch
# -----------------------------------------------------------------------------

func _open_socket(url: String) -> bool:
	if _socket != null:
		_socket.close(1000, "reconnect")
		_socket = null

	_socket = WebSocketPeer.new()
	var err := _socket.connect_to_url(url)
	if err != OK:
		_socket = null
		_set_connection_state(CONN_DISCONNECTED, tr("ONLINE_ERR_CONNECT_FAILED"))
		_emit_local_error("connect_failed", tr("ONLINE_ERR_CONNECT_FAILED"))
		return false

	_set_connection_state(CONN_CONNECTING, url)
	return true


func _schedule_reconnect(reason: String) -> void:
	var idx := mini(_reconnect_attempt, RECONNECT_BACKOFF_SECS.size() - 1)
	_reconnect_timer_sec = RECONNECT_BACKOFF_SECS[idx]
	_reconnect_attempt += 1
	_set_connection_state(CONN_RECONNECTING, reason)


func _set_connection_state(next_state: String, detail: String) -> void:
	_connection_state = next_state
	connection_state_changed.emit(next_state, detail)


func _send_hello() -> void:
	var locale := "tr-TR" if I18nManager.get_locale() == "tr" else "en-US"
	_send_client_message({
		"type": "hello",
		"payload": {
			"client_platform": _detect_client_platform(),
			"client_version": CLIENT_VERSION,
			"locale": locale,
			"device_fingerprint": _device_fingerprint,
		},
	})


func _send_client_message(message_dict: Dictionary) -> bool:
	if _socket == null or _socket.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return false
	if _bridge == null:
		_emit_local_error("bridge_unavailable", tr("ONLINE_ERR_BRIDGE_MISSING"))
		return false

	var req_id := _next_request_id
	_next_request_id += 1
	var encoded_raw := String(_bridge.call("encode_client_envelope_json", req_id, JSON.stringify(message_dict)))
	var parsed: Variant = JSON.parse_string(encoded_raw)
	if not (parsed is Dictionary) or not bool(parsed.get("ok", false)):
		var err_msg := String(parsed.get("error", "encode_failed")) if parsed is Dictionary else "encode_failed"
		_emit_local_error("protocol_encode_error", err_msg)
		return false

	var wire_json := String(parsed.get("wire_json", ""))
	var send_err := _socket.send_text(wire_json)
	return send_err == OK


func _handle_server_frame(raw_text: String) -> void:
	if _bridge == null:
		return
	var decoded_raw := String(_bridge.call("decode_server_envelope_json", raw_text))
	var decoded: Variant = JSON.parse_string(decoded_raw)
	if not (decoded is Dictionary) or not bool(decoded.get("ok", false)):
		var err_msg := String(decoded.get("error", "decode_failed")) if decoded is Dictionary else "decode_failed"
		_emit_local_error("protocol_decode_error", err_msg)
		return

	var envelope: Dictionary = decoded.get("envelope", {})
	var msg: Dictionary = envelope.get("message", {})
	var msg_type := String(msg.get("type", ""))
	var payload: Dictionary = msg.get("payload", {})

	match msg_type:
		"server_hello":
			_server_hello = payload.duplicate(true)
			_set_connection_state(CONN_CONNECTED, String(payload.get("server_name", _selected_server_url)))
			server_hello_received.emit(_server_hello.duplicate(true))
			if _auto_resume_on_hello and not _session_token.is_empty():
				resume_session(_session_token)

		"registered_account":
			_account_id = String(payload.get("account_id", ""))
			_username = String(payload.get("username", ""))
			_session_token = String(payload.get("session_token", ""))
			_rarest_badge = {}
			_store_saved_session()
			registration_succeeded.emit(payload.duplicate(true))
			authenticated.emit({
				"account_id": _account_id,
				"username": _username,
				"session_token": _session_token,
				"rarest_badge": {},
			})

		"authenticated":
			_account_id = String(payload.get("account_id", ""))
			_username = String(payload.get("username", ""))
			_session_token = String(payload.get("session_token", ""))
			var badge_val: Variant = payload.get("rarest_badge", null)
			_rarest_badge = badge_val.duplicate(true) if badge_val is Dictionary else {}
			if not _rarest_badge.is_empty():
				_record_unlocked_achievement(String(_rarest_badge.get("achievement_id", "")))
			_store_saved_session()
			authenticated.emit(payload.duplicate(true))
			if not _active_table_id.is_empty() and not _reconnect_token.is_empty():
				reconnect_active_table()

		"table_list":
			var tables: Array = payload.get("tables", [])
			table_list_received.emit(tables)

		"table_joined":
			var table_snap: Dictionary = payload.get("table", {})
			_current_table = table_snap.duplicate(true)
			_active_table_id = String(table_snap.get("table_id", ""))
			_your_seat = String(payload.get("your_seat", ""))
			_reconnect_token = String(payload.get("reconnect_token", ""))
			_seat_connection_statuses = {}
			_muted_seats = []
			_last_player_view = {}
			_last_turn_seq = 0
			table_joined.emit(_current_table.duplicate(true), _your_seat)

		"table_updated":
			var updated_table: Dictionary = payload.get("table", {})
			_current_table = updated_table.duplicate(true)
			if not String(updated_table.get("table_id", "")).is_empty():
				_active_table_id = String(updated_table.get("table_id", ""))
			table_updated.emit(_current_table.duplicate(true))

		"table_left":
			var left_id := String(payload.get("table_id", _active_table_id))
			_clear_active_table_state()
			table_left.emit(left_id)

		"match_state_sync":
			var table_id := String(payload.get("table_id", _active_table_id))
			var turn_seq := int(payload.get("turn_seq", 0))
			var view: Dictionary = payload.get("view", {})
			var deadline_ms := int(payload.get("active_turn_deadline_ms", 0))
			_active_table_id = table_id
			_last_turn_seq = turn_seq
			_last_player_view = view.duplicate(true)
			_last_turn_deadline_ms = deadline_ms
			match_state_synced.emit(table_id, turn_seq, _last_player_view.duplicate(true), deadline_ms)

		"match_events_broadcast":
			var table_id := String(payload.get("table_id", _active_table_id))
			var turn_seq := int(payload.get("turn_seq", _last_turn_seq))
			var events: Array = payload.get("events", [])
			_last_turn_seq = maxi(_last_turn_seq, turn_seq)
			match_events_received.emit(table_id, turn_seq, events)

		"reconnected":
			var table_snap: Dictionary = payload.get("table", {})
			_current_table = table_snap.duplicate(true)
			_active_table_id = String(table_snap.get("table_id", _active_table_id))
			_attaching_ranked_table_id = ""
			_ranked_queue_state = {"status": "idle"}
			_your_seat = String(payload.get("your_seat", _your_seat))
			_last_turn_seq = int(payload.get("turn_seq", 0))
			var view: Dictionary = payload.get("view", {})
			_last_player_view = view.duplicate(true)
			_last_turn_deadline_ms = int(payload.get("active_turn_deadline_ms", 0))
			reconnected.emit(
				_current_table.duplicate(true),
				_your_seat,
				_last_turn_seq,
				_last_player_view.duplicate(true),
				_last_turn_deadline_ms
			)

		"player_connection_changed":
			var table_id := String(payload.get("table_id", _active_table_id))
			var seat := String(payload.get("seat", "")).to_lower()
			var status: Dictionary = payload.get("status", {})
			_seat_connection_statuses[seat] = status.duplicate(true)
			player_connection_changed.emit(table_id, seat, status.duplicate(true))

		"quick_chat_broadcast":
			quick_chat_received.emit(payload.duplicate(true))

		"mute_state_updated":
			var table_id := String(payload.get("table_id", _active_table_id))
			var raw_seats: Array = payload.get("muted_seats", [])
			var next_muted := PackedStringArray()
			for s in raw_seats:
				next_muted.append(String(s).to_lower())
			_muted_seats = next_muted
			mute_state_updated.emit(table_id, _muted_seats.duplicate())

		"achievements_unlocked":
			var unlocks: Array = payload.get("unlocks", [])
			for item in unlocks:
				if item is Dictionary:
					_record_unlocked_achievement(String(item.get("achievement_id", "")))
			var updated_badge_val: Variant = payload.get("updated_rarest_badge", null)
			var updated_badge: Dictionary = updated_badge_val.duplicate(true) if updated_badge_val is Dictionary else {}
			if not updated_badge.is_empty():
				_rarest_badge = updated_badge.duplicate(true)
				_record_unlocked_achievement(String(_rarest_badge.get("achievement_id", "")))
			_save_settings()
			achievements_unlocked.emit(unlocks, updated_badge)

		"heartbeat_pong":
			var client_ms := int(payload.get("client_time_ms", 0))
			if client_ms > 0:
				_last_rtt_ms = maxi(0, Time.get_ticks_msec() - client_ms)

		"error":
			_handle_protocol_error(payload)


func _handle_protocol_error(payload: Dictionary) -> void:
	var code := String(payload.get("code", "internal_error"))
	if code == "session_expired":
		_saved_sessions.erase(_selected_server_url)
		_save_settings()
		_session_token = ""
		_account_id = ""
	elif code == "reconnect_token_invalid":
		_clear_active_table_state()
	elif code == "chat_cooldown_active":
		var retry_ms := int(payload.get("retry_after_ms", DEFAULT_CHAT_COOLDOWN_MS))
		_chat_cooldown_total_ms = maxi(DEFAULT_CHAT_COOLDOWN_MS, retry_ms)
		_chat_cooldown_remaining_ms = maxi(0, retry_ms)
		chat_cooldown_updated.emit(_chat_cooldown_remaining_ms, _chat_cooldown_total_ms)
	elif code == "username_taken":
		var raw_suggestions: Array = payload.get("suggestions", [])
		var suggestions := PackedStringArray()
		for item in raw_suggestions:
			var s := String(item).strip_edges()
			if not s.is_empty():
				suggestions.append(s)
		username_suggestions_received.emit(suggestions, format_error_message(payload))

	protocol_error.emit(payload.duplicate(true))


func format_error_message(payload: Dictionary) -> String:
	if _bridge != null:
		var formatted_raw := String(_bridge.call(
			"format_online_error_json",
			JSON.stringify(payload),
			I18nManager.get_locale()
		))
		var formatted: Variant = JSON.parse_string(formatted_raw)
		if formatted is Dictionary and bool(formatted.get("ok", false)):
			var msg := String(formatted.get("message", "")).strip_edges()
			if not msg.is_empty():
				return msg

	var is_en := I18nManager.get_locale() == "en"
	var fallback := String(payload.get("fallback_en", "") if is_en else payload.get("fallback_tr", ""))
	if not fallback.is_empty():
		return fallback
	var raw_msg := String(payload.get("message", "")).strip_edges()
	if not raw_msg.is_empty():
		return raw_msg
	return String(payload.get("code", payload.get("error", tr("ONLINE_ERR_GENERIC"))))


func _emit_local_error(code: String, message: String) -> void:
	protocol_error.emit({
		"code": code,
		"i18n_key": "error." + code,
		"fallback_tr": message,
		"fallback_en": message,
		"suggestions": [],
		"details": {},
	})


func _clear_runtime_session(clear_match: bool) -> void:
	_account_id = ""
	_username = ""
	_session_token = ""
	_rarest_badge = {}
	_ranked_eligibility = {}
	_ranked_ratings = {}
	_ranked_queue_state = {"status": "idle"}
	_queue_poll_timer_sec = 0.0
	_queue_poll_in_flight = false
	_attaching_ranked_table_id = ""
	if clear_match:
		_clear_active_table_state()


func _clear_active_table_state() -> void:
	_active_table_id = ""
	_reconnect_token = ""
	_your_seat = ""
	_current_table = {}
	_last_turn_seq = 0
	_last_player_view = {}
	_last_turn_deadline_ms = 0
	_seat_connection_statuses = {}
	_muted_seats = []
	_attaching_ranked_table_id = ""


func _detect_client_platform() -> String:
	var os_name := OS.get_name().to_lower()
	if os_name.contains("linux") or os_name.contains("bsd"):
		return "linux"
	if os_name.contains("windows"):
		return "windows"
	if os_name.contains("macos") or os_name.contains("osx"):
		return "mac_os"
	if os_name.contains("android"):
		return "android"
	if os_name.contains("web"):
		return "web"
	return "other"


# -----------------------------------------------------------------------------
# Local Persistence (`user://online_settings.cfg`)
# -----------------------------------------------------------------------------

func _load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		_device_fingerprint = String(cfg.get_value("identity", "device_fingerprint", "")).strip_edges()
		_selected_server_url = String(cfg.get_value("servers", "selected_url", OFFICIAL_SERVER_URL)).strip_edges()
		if _selected_server_url.is_empty():
			_selected_server_url = OFFICIAL_SERVER_URL
		var raw_bookmarks: Variant = cfg.get_value("servers", "bookmarks", [])
		if raw_bookmarks is Array:
			_server_bookmarks = []
			for item in raw_bookmarks:
				if item is Dictionary and not String(item.get("url", "")).is_empty():
					_server_bookmarks.append({
						"name": String(item.get("name", item.get("url", ""))),
						"url": String(item.get("url", "")),
					})
		var raw_sessions: Variant = cfg.get_value("sessions", "by_server", {})
		if raw_sessions is Dictionary:
			_saved_sessions = raw_sessions.duplicate(true)
		var raw_ach: Variant = cfg.get_value("achievements", "unlocked_by_server", {})
		if raw_ach is Dictionary:
			_unlocked_online_achievements = raw_ach.duplicate(true)

	if _device_fingerprint.is_empty():
		_device_fingerprint = _generate_device_fingerprint()
		_save_settings()

	_load_saved_session_for_server(_selected_server_url)


func _load_saved_session_for_server(url: String) -> void:
	var entry: Variant = _saved_sessions.get(url, {})
	if entry is Dictionary:
		_session_token = String(entry.get("session_token", ""))
		_username = String(entry.get("username", ""))
		_account_id = String(entry.get("account_id", ""))
	else:
		_session_token = ""
		_username = ""
		_account_id = ""


func _store_saved_session() -> void:
	if _selected_server_url.is_empty() or _session_token.is_empty():
		return
	_saved_sessions[_selected_server_url] = {
		"session_token": _session_token,
		"username": _username,
		"account_id": _account_id,
	}
	_save_settings()


func _record_unlocked_achievement(achievement_id: String) -> void:
	if achievement_id.is_empty():
		return
	var current: Array = _unlocked_online_achievements.get(_selected_server_url, [])
	if not current.has(achievement_id):
		current.append(achievement_id)
		_unlocked_online_achievements[_selected_server_url] = current


func _save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("identity", "device_fingerprint", _device_fingerprint)
	cfg.set_value("servers", "selected_url", _selected_server_url)
	cfg.set_value("servers", "bookmarks", _server_bookmarks)
	cfg.set_value("sessions", "by_server", _saved_sessions)
	cfg.set_value("achievements", "unlocked_by_server", _unlocked_online_achievements)
	cfg.save(SETTINGS_PATH)


func _generate_device_fingerprint() -> String:
	var crypto := Crypto.new()
	var seed_bytes := crypto.generate_random_bytes(32)
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(("libreokey-pc-device-v1:" + OS.get_name() + ":").to_utf8_buffer())
	ctx.update(seed_bytes)
	return ctx.finish().hex_encode()
