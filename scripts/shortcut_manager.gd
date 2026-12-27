extends Node
## Manages visible keyboard shortcut hint preferences, 101 move-guard mode persistence,
## shortcut metadata for the help overlay, and pending table / hotseat / tutorial / online launch state.

signal shortcut_hints_changed(visible: bool)
signal guard_mode_changed(mode: String)

const SETTINGS_PATH := "user://settings.cfg"
const SECTION_UX := "ux"
const KEY_SHOW_SHORTCUT_HINTS := "show_shortcut_hints"
const SECTION_GAMEPLAY := "gameplay"
const KEY_GUARD_MODE := "okey101_guard_mode"
const KEY_AI_DIFFICULTY := "ai_difficulty"

const GUARD_MODE_WARN := "warn"
const GUARD_MODE_BLOCK := "block"
const GUARD_MODE_OFF := "off"
const VALID_GUARD_MODES: PackedStringArray = [GUARD_MODE_WARN, GUARD_MODE_BLOCK, GUARD_MODE_OFF]

const AI_DIFFICULTY_EASY := "easy"
const AI_DIFFICULTY_MEDIUM := "medium"
const AI_DIFFICULTY_HARD := "hard"
const VALID_AI_DIFFICULTIES: PackedStringArray = [AI_DIFFICULTY_EASY, AI_DIFFICULTY_MEDIUM, AI_DIFFICULTY_HARD]

const SESSION_KIND_SINGLE_PLAYER := "single_player"
const SESSION_KIND_HOTSEAT := "hotseat"
const SESSION_KIND_ONLINE := "online"

## Canonical shortcut table rendered in the `?` Shortcuts Help Overlay.
const SHORTCUT_ENTRIES: Array[Dictionary] = [
	{"keys": "← / →", "desc_key": "SHORTCUT_DESC_MOVE_FOCUS"},
	{"keys": "↑ / ↓", "desc_key": "SHORTCUT_DESC_SWITCH_ROW"},
	{"keys": "Shift + ← / →", "desc_key": "SHORTCUT_DESC_SHIFT_TILE"},
	{"keys": "D", "desc_key": "SHORTCUT_DESC_DRAW_STOCK"},
	{"keys": "Shift + D", "desc_key": "SHORTCUT_DESC_DRAW_DISCARD"},
	{"keys": "Space / Enter", "desc_key": "SHORTCUT_DESC_DISCARD"},
	{"keys": "G", "desc_key": "SHORTCUT_DESC_DECLARE_INDICATOR"},
	{"keys": "F", "desc_key": "SHORTCUT_DESC_FINISH_ROUND"},
	{"keys": "O", "desc_key": "SHORTCUT_DESC_OPEN_SERIES"},
	{"keys": "P", "desc_key": "SHORTCUT_DESC_OPEN_PAIRS"},
	{"keys": "L", "desc_key": "SHORTCUT_DESC_LAY_OFF"},
	{"keys": "T", "desc_key": "SHORTCUT_DESC_QUICK_CHAT"},
	{"keys": "S", "desc_key": "SHORTCUT_DESC_SORT_RUNS"},
	{"keys": "C", "desc_key": "SHORTCUT_DESC_SORT_SETS"},
	{"keys": "H", "desc_key": "SHORTCUT_DESC_HINT"},
	{"keys": "?", "desc_key": "SHORTCUT_DESC_HELP"},
	{"keys": "Esc", "desc_key": "SHORTCUT_DESC_CLOSE_MODAL"},
]

var _show_shortcut_hints: bool = true
var _okey101_guard_mode: String = GUARD_MODE_WARN

## Launch configuration passed from main menu / setup scenes into Game Table or Tutorial Player.
var pending_session_kind: String = SESSION_KIND_SINGLE_PLAYER
var pending_variant_id: String = "classic"
var pending_play_mode: String = "solo"
var pending_folding_mode: String = "non_folding"
var pending_ai_difficulty: String = AI_DIFFICULTY_MEDIUM
var pending_seed: int = 2026
var pending_hotseat_config: Dictionary = {}
var pending_tutorial_id: String = "classic_basics"


func _ready() -> void:
	_load_preferences()


func is_shortcut_hints_enabled() -> bool:
	return _show_shortcut_hints


func set_shortcut_hints_enabled(enabled: bool) -> void:
	if _show_shortcut_hints == enabled:
		return
	_show_shortcut_hints = enabled
	_save_preferences()
	shortcut_hints_changed.emit(_show_shortcut_hints)


func toggle_shortcut_hints() -> void:
	set_shortcut_hints_enabled(not _show_shortcut_hints)


func get_guard_mode() -> String:
	return _okey101_guard_mode


func set_guard_mode(mode: String) -> void:
	var normalized := mode.strip_edges().to_lower()
	if not VALID_GUARD_MODES.has(normalized):
		normalized = GUARD_MODE_WARN
	if _okey101_guard_mode == normalized:
		return
	_okey101_guard_mode = normalized
	_save_preferences()
	guard_mode_changed.emit(_okey101_guard_mode)


func guard_mode_index(mode: String = "") -> int:
	var target := _okey101_guard_mode if mode.is_empty() else mode
	var idx := VALID_GUARD_MODES.find(target)
	return idx if idx >= 0 else 0


func guard_mode_from_index(idx: int) -> String:
	if idx >= 0 and idx < VALID_GUARD_MODES.size():
		return VALID_GUARD_MODES[idx]
	return GUARD_MODE_WARN


func normalize_ai_difficulty(difficulty: String) -> String:
	var normalized := difficulty.strip_edges().to_lower()
	if VALID_AI_DIFFICULTIES.has(normalized):
		return normalized
	return AI_DIFFICULTY_MEDIUM


func format_button_label(base_label: String, keycap: String) -> String:
	if _show_shortcut_hints and not keycap.is_empty():
		return "%s [%s]" % [base_label, keycap]
	return base_label


func apply_shortcut_badge(button: Button, base_label: String, keycap: String) -> void:
	if button == null:
		return
	button.text = format_button_label(base_label, keycap)
	if not keycap.is_empty():
		button.tooltip_text = "%s (%s)" % [base_label, keycap]


func set_pending_session(
	variant_id: String,
	play_mode: String,
	folding_mode: String,
	seed: int
) -> void:
	set_pending_single_player(variant_id, play_mode, folding_mode, pending_ai_difficulty, seed)


func set_pending_single_player(
	variant_id: String,
	play_mode: String,
	folding_mode: String,
	ai_difficulty: String,
	seed: int
) -> void:
	pending_session_kind = SESSION_KIND_SINGLE_PLAYER
	pending_variant_id = variant_id
	pending_play_mode = play_mode
	pending_folding_mode = folding_mode
	pending_ai_difficulty = normalize_ai_difficulty(ai_difficulty)
	pending_seed = seed
	pending_hotseat_config = {}
	_save_preferences()


func set_pending_hotseat(config: Dictionary) -> void:
	pending_session_kind = SESSION_KIND_HOTSEAT
	pending_variant_id = String(config.get("variant_id", "classic"))
	pending_play_mode = String(config.get("play_mode", "solo"))
	pending_folding_mode = String(config.get("folding_mode", "non_folding"))
	pending_seed = int(config.get("seed", pending_seed))
	pending_hotseat_config = config.duplicate(true)


func set_pending_online(variant_id: String = "classic", play_mode: String = "solo", folding_mode: String = "non_folding") -> void:
	pending_session_kind = SESSION_KIND_ONLINE
	pending_variant_id = variant_id
	pending_play_mode = play_mode
	pending_folding_mode = folding_mode
	pending_hotseat_config = {}


func set_pending_tutorial(tutorial_id: String) -> void:
	if not tutorial_id.strip_edges().is_empty():
		pending_tutorial_id = tutorial_id.strip_edges()


func _load_preferences() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		_show_shortcut_hints = bool(cfg.get_value(SECTION_UX, KEY_SHOW_SHORTCUT_HINTS, true))
		var saved_guard := String(cfg.get_value(SECTION_GAMEPLAY, KEY_GUARD_MODE, GUARD_MODE_WARN)).to_lower()
		if VALID_GUARD_MODES.has(saved_guard):
			_okey101_guard_mode = saved_guard
		else:
			_okey101_guard_mode = GUARD_MODE_WARN
		var saved_diff := String(cfg.get_value(SECTION_GAMEPLAY, KEY_AI_DIFFICULTY, AI_DIFFICULTY_MEDIUM)).to_lower()
		pending_ai_difficulty = normalize_ai_difficulty(saved_diff)


func _save_preferences() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	cfg.set_value(SECTION_UX, KEY_SHOW_SHORTCUT_HINTS, _show_shortcut_hints)
	cfg.set_value(SECTION_GAMEPLAY, KEY_GUARD_MODE, _okey101_guard_mode)
	cfg.set_value(SECTION_GAMEPLAY, KEY_AI_DIFFICULTY, pending_ai_difficulty)
	cfg.save(SETTINGS_PATH)
