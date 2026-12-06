extends Node
## Autoload SFX Manager for LibreOkey desktop client.
## Manages pooled AudioStreamPlayers, safe Ogg Vorbis loading (editor + exported builds),
## subtle pitch variation, and master SFX volume / mute persistence in `user://settings.cfg`.

signal audio_settings_changed(volume: float, muted: bool)

const SETTINGS_PATH := "user://settings.cfg"
const SECTION_AUDIO := "audio"
const KEY_SFX_VOLUME := "sfx_volume"
const KEY_MUTED := "muted"

const POOL_SIZE := 6
const DEFAULT_VOLUME := 0.75

const SFX_PATHS: Dictionary = {
	"tile_select": "res://assets/audio/tile_select.ogg",
	"tile_draw": "res://assets/audio/tile_draw.ogg",
	"tile_discard": "res://assets/audio/tile_discard.ogg",
	"tile_sort": "res://assets/audio/tile_sort.ogg",
	"meld_open": "res://assets/audio/meld_open.ogg",
	"guard_warn": "res://assets/audio/guard_warn.ogg",
	"indicator_declare": "res://assets/audio/indicator_declare.ogg",
	"round_win": "res://assets/audio/round_win.ogg",
}

var _volume: float = DEFAULT_VOLUME
var _muted: bool = false
var _streams: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _next_player_idx: int = 0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	_load_preferences()
	_build_player_pool()
	_preload_streams()
	_apply_volume_to_pool()


func get_volume() -> float:
	return _volume


func set_volume(new_volume: float) -> void:
	var clamped := clampf(new_volume, 0.0, 1.0)
	if is_equal_approx(_volume, clamped):
		return
	_volume = clamped
	if _volume > 0.0 and _muted:
		_muted = false
	_apply_volume_to_pool()
	_save_preferences()
	audio_settings_changed.emit(_volume, _muted)


func is_muted() -> bool:
	return _muted


func set_muted(muted: bool) -> void:
	if _muted == muted:
		return
	_muted = muted
	_apply_volume_to_pool()
	_save_preferences()
	audio_settings_changed.emit(_volume, _muted)


func toggle_muted() -> void:
	set_muted(not _muted)


func has_sfx(sfx_id: String) -> bool:
	return SFX_PATHS.has(sfx_id)


func play_sfx(sfx_id: String, pitch_jitter: float = 0.025, volume_offset_db: float = 0.0) -> void:
	if _muted or _volume <= 0.001:
		return
	if not SFX_PATHS.has(sfx_id):
		return

	var stream: AudioStream = _streams.get(sfx_id, null) as AudioStream
	if stream == null:
		stream = _load_ogg_stream(String(SFX_PATHS[sfx_id]))
		if stream != null:
			_streams[sfx_id] = stream
	if stream == null or _players.is_empty():
		return

	var player := _acquire_player()
	player.stream = stream
	player.volume_db = _effective_volume_db() + volume_offset_db
	if pitch_jitter > 0.0:
		player.pitch_scale = _rng.randf_range(1.0 - pitch_jitter, 1.0 + pitch_jitter)
	else:
		player.pitch_scale = 1.0
	player.play()


func play_tile_select() -> void:
	play_sfx("tile_select", 0.04, -3.0)


func play_tile_draw() -> void:
	play_sfx("tile_draw", 0.03, -1.0)


func play_tile_discard() -> void:
	play_sfx("tile_discard", 0.03, 0.0)


func play_tile_sort() -> void:
	play_sfx("tile_sort", 0.02, -1.0)


func play_meld_open() -> void:
	play_sfx("meld_open", 0.015, 0.0)


func play_guard_warn() -> void:
	play_sfx("guard_warn", 0.0, -1.0)


func play_indicator_declare() -> void:
	play_sfx("indicator_declare", 0.0, 0.0)


func play_round_win() -> void:
	play_sfx("round_win", 0.0, 1.0)


func _build_player_pool() -> void:
	for i in range(POOL_SIZE):
		var player := AudioStreamPlayer.new()
		player.name = "SfxPlayer_%d" % i
		add_child(player)
		_players.append(player)


func _preload_streams() -> void:
	for sfx_id in SFX_PATHS.keys():
		var path := String(SFX_PATHS[sfx_id])
		var stream := _load_ogg_stream(path)
		if stream != null:
			_streams[sfx_id] = stream


func _load_ogg_stream(path: String) -> AudioStream:
	if ResourceLoader.exists(path):
		var loaded: Resource = ResourceLoader.load(path)
		if loaded is AudioStream:
			return loaded as AudioStream

	if FileAccess.file_exists(path):
		var direct := AudioStreamOggVorbis.load_from_file(path)
		if direct != null:
			return direct
		var raw_bytes := FileAccess.get_file_as_bytes(path)
		if not raw_bytes.is_empty():
			var from_buf := AudioStreamOggVorbis.load_from_buffer(raw_bytes)
			if from_buf != null:
				return from_buf

	return null


func _acquire_player() -> AudioStreamPlayer:
	for i in range(_players.size()):
		var idx := (_next_player_idx + i) % _players.size()
		if not _players[idx].playing:
			_next_player_idx = (idx + 1) % _players.size()
			return _players[idx]
	var fallback := _players[_next_player_idx]
	_next_player_idx = (_next_player_idx + 1) % _players.size()
	return fallback


func _effective_volume_db() -> float:
	if _muted or _volume <= 0.001:
		return -80.0
	return linear_to_db(_volume)


func _apply_volume_to_pool() -> void:
	var db := _effective_volume_db()
	for player in _players:
		player.volume_db = db
		if _muted and player.playing:
			player.stop()


func _load_preferences() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		_volume = clampf(float(cfg.get_value(SECTION_AUDIO, KEY_SFX_VOLUME, DEFAULT_VOLUME)), 0.0, 1.0)
		_muted = bool(cfg.get_value(SECTION_AUDIO, KEY_MUTED, false))


func _save_preferences() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	cfg.set_value(SECTION_AUDIO, KEY_SFX_VOLUME, _volume)
	cfg.set_value(SECTION_AUDIO, KEY_MUTED, _muted)
	cfg.save(SETTINGS_PATH)
