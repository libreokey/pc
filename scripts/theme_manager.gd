extends Node
## Manages LibreOkey's eye-friendly matte palette, optional colorblind-safe mode,
## and reduced-motion accessibility preference.

signal theme_changed(colorblind_enabled: bool)
signal reduced_motion_changed(reduced_motion_enabled: bool)

const SETTINGS_PATH := "user://settings.cfg"
const SETTINGS_SECTION := "display"
const SETTINGS_KEY_COLORBLIND := "colorblind_mode"
const SETTINGS_KEY_REDUCED_MOTION := "reduced_motion"

# Deep matte slate UI surfaces
const COLOR_UI_BASE := Color("#1E242B")
const COLOR_UI_PANEL := Color("#27303A")
const COLOR_UI_BORDER := Color("#35414F")
const COLOR_TEXT_PRIMARY := Color("#E6ECF2")
const COLOR_TEXT_MUTED := Color("#9BA9B8")

# Matte felt green table surfaces
const COLOR_TABLE_FELT := Color("#1F4A38")
const COLOR_TABLE_FELT_HIGHLIGHT := Color("#265943")
const COLOR_TABLE_FELT_DEEP := Color("#173A2B")

# Warm matte wood rack (ıstaka) surfaces
const COLOR_RACK_WOOD := Color("#3B2E24")
const COLOR_RACK_WOOD_BORDER := Color("#5A4636")
const COLOR_RACK_SLOT := Color("#2A2018")
const COLOR_RACK_SLOT_HOVER := Color("#3E3125")

# Warm ivory tile surfaces
const COLOR_TILE_IVORY := Color("#F4EFE6")
const COLOR_TILE_BORDER := Color("#D8CEBE")

# Status & highlight accent tones
const COLOR_STATUS_OK := Color("#4CAF7D")
const COLOR_STATUS_WARN := Color("#D4A148")
const COLOR_STATUS_DANGER := Color("#C94A4A")
const COLOR_FOCUS_RING := Color("#5FA8D3")
const COLOR_PARTNER_BADGE := Color("#2E6F56")

# Semantic button & modal surface tokens
const COLOR_PRIMARY_NORMAL := Color("#1F5B42")
const COLOR_PRIMARY_HOVER := Color("#277253")
const COLOR_PRIMARY_PRESSED := Color("#194734")
const COLOR_DANGER_NORMAL := Color("#5C2326")
const COLOR_DANGER_HOVER := Color("#782C30")
const COLOR_DANGER_PRESSED := Color("#45191B")
const COLOR_MODAL_BACKDROP := Color(0.05, 0.07, 0.09, 0.80)

# Standard softened tile ink palette
const STANDARD_TILE_COLORS: Dictionary = {
	"red": Color("#C94A4A"),
	"yellow": Color("#C68B2C"),
	"blue": Color("#2F6FA8"),
	"black": Color("#2B3036"),
}

# Okabe-Ito-inspired colorblind-safe softened palette
const COLORBLIND_TILE_COLORS: Dictionary = {
	"red": Color("#D55E00"),
	"yellow": Color("#B8860B"),
	"blue": Color("#0072B2"),
	"black": Color("#22262B"),
}

# Distinct geometric markers paired with each color in colorblind-safe mode
const TILE_COLOR_SYMBOLS: Dictionary = {
	"red": "●",
	"yellow": "▲",
	"blue": "◆",
	"black": "■",
}

const TILE_COLOR_ORDER: PackedStringArray = ["red", "yellow", "blue", "black"]

const MIN_WINDOW_SIZE := Vector2i(960, 600)

var _colorblind_mode: bool = false
var _reduced_motion: bool = false


func _ready() -> void:
	_load_preferences()
	_configure_initial_window()


func _configure_initial_window() -> void:
	if DisplayServer.get_name() == "headless":
		return
	DisplayServer.window_set_min_size(MIN_WINDOW_SIZE)
	var screen_idx := DisplayServer.window_get_current_screen()
	var usable := DisplayServer.screen_get_usable_rect(screen_idx)
	if usable.size.x <= 0 or usable.size.y <= 0:
		return
	var win_size := DisplayServer.window_get_size()
	var max_w := int(floor(float(usable.size.x) * 0.94))
	var max_h := int(floor(float(usable.size.y) * 0.92))
	var target := win_size
	if target.x > max_w or target.y > max_h:
		var scale := minf(
			float(max_w) / float(maxi(target.x, 1)),
			float(max_h) / float(maxi(target.y, 1))
		)
		target = Vector2i(
			maxi(MIN_WINDOW_SIZE.x, int(round(float(target.x) * scale))),
			maxi(MIN_WINDOW_SIZE.y, int(round(float(target.y) * scale)))
		)
		target.x = mini(target.x, max_w)
		target.y = mini(target.y, max_h)
		DisplayServer.window_set_size(target)
	var centered := usable.position + (usable.size - target) / 2
	DisplayServer.window_set_position(centered)


func is_colorblind_mode() -> bool:
	return _colorblind_mode


func set_colorblind_mode(enabled: bool) -> void:
	if _colorblind_mode == enabled:
		return
	_colorblind_mode = enabled
	_save_preferences()
	theme_changed.emit(_colorblind_mode)


func toggle_colorblind_mode() -> void:
	set_colorblind_mode(not _colorblind_mode)


func is_reduced_motion() -> bool:
	return _reduced_motion


func set_reduced_motion(enabled: bool) -> void:
	if _reduced_motion == enabled:
		return
	_reduced_motion = enabled
	_save_preferences()
	reduced_motion_changed.emit(_reduced_motion)


func get_active_tile_palette() -> Dictionary:
	return COLORBLIND_TILE_COLORS if _colorblind_mode else STANDARD_TILE_COLORS


func get_tile_color(color_key: String) -> Color:
	var palette := get_active_tile_palette()
	return palette.get(color_key.to_lower(), COLOR_TEXT_PRIMARY)


func get_tile_color_hex(color_key: String) -> String:
	return "#" + get_tile_color(color_key).to_html(false).to_upper()


func get_tile_symbol(color_key: String) -> String:
	return String(TILE_COLOR_SYMBOLS.get(color_key.to_lower(), ""))


func create_table_stylebox() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = COLOR_TABLE_FELT
	style.border_color = COLOR_TABLE_FELT_HIGHLIGHT
	style.set_border_width_all(2)
	style.set_corner_radius_all(14)
	style.content_margin_left = 18.0
	style.content_margin_top = 14.0
	style.content_margin_right = 18.0
	style.content_margin_bottom = 14.0
	return style


func create_tile_stylebox(border_color: Color = COLOR_TILE_BORDER, border_width: int = 2) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = COLOR_TILE_IVORY
	style.border_color = border_color
	style.set_border_width_all(border_width)
	style.border_width_bottom = border_width + 2
	style.set_corner_radius_all(7)
	style.content_margin_left = 4.0
	style.content_margin_top = 4.0
	style.content_margin_right = 4.0
	style.content_margin_bottom = 4.0
	return style


func create_rack_stylebox() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = COLOR_RACK_WOOD
	style.border_color = COLOR_RACK_WOOD_BORDER
	style.set_border_width_all(2)
	style.border_width_bottom = 4
	style.set_corner_radius_all(10)
	style.content_margin_left = 10.0
	style.content_margin_top = 8.0
	style.content_margin_right = 10.0
	style.content_margin_bottom = 8.0
	return style


func create_rack_slot_stylebox(focused: bool = false, drop_hover: bool = false) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = COLOR_RACK_SLOT_HOVER if drop_hover else COLOR_RACK_SLOT
	if focused:
		style.border_color = COLOR_FOCUS_RING
		style.set_border_width_all(2)
	elif drop_hover:
		style.border_color = COLOR_STATUS_OK
		style.set_border_width_all(2)
	else:
		style.border_color = COLOR_RACK_WOOD_BORDER
		style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	style.content_margin_left = 2.0
	style.content_margin_top = 2.0
	style.content_margin_right = 2.0
	style.content_margin_bottom = 2.0
	return style


func create_discard_zone_stylebox(highlight: bool = false, accent_color: Color = COLOR_STATUS_OK) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = COLOR_TABLE_FELT_DEEP
	style.border_color = accent_color if highlight else COLOR_TABLE_FELT_HIGHLIGHT
	style.set_border_width_all(2 if highlight else 1)
	style.set_corner_radius_all(10)
	style.content_margin_left = 8.0
	style.content_margin_top = 6.0
	style.content_margin_right = 8.0
	style.content_margin_bottom = 6.0
	return style


func create_meld_card_stylebox(highlighted: bool = false, accent_color: Color = COLOR_STATUS_OK) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = COLOR_TABLE_FELT_HIGHLIGHT if highlighted else COLOR_TABLE_FELT_DEEP
	style.border_color = accent_color if highlighted else COLOR_UI_BORDER
	style.set_border_width_all(2 if highlighted else 1)
	style.set_corner_radius_all(8)
	style.content_margin_left = 6.0
	style.content_margin_top = 5.0
	style.content_margin_right = 6.0
	style.content_margin_bottom = 5.0
	return style


func create_badge_stylebox(fill_color: Color, border_color: Color = COLOR_UI_BORDER) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill_color
	style.border_color = border_color
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	style.content_margin_left = 8.0
	style.content_margin_top = 3.0
	style.content_margin_right = 8.0
	style.content_margin_bottom = 3.0
	return style


func create_swatch_stylebox(fill_color: Color, border_color: Color = COLOR_UI_BORDER) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill_color
	style.border_color = border_color
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	return style


func create_modal_panel_stylebox() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = COLOR_UI_PANEL
	style.border_color = COLOR_UI_BORDER.lightened(0.14)
	style.set_border_width_all(1)
	style.set_corner_radius_all(14)
	style.content_margin_left = 20.0
	style.content_margin_top = 18.0
	style.content_margin_right = 20.0
	style.content_margin_bottom = 18.0
	style.shadow_color = Color(0.0, 0.0, 0.0, 0.45)
	style.shadow_size = 16
	return style


func create_portrait_button_stylebox(selected: bool, hovered: bool = false) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	if selected:
		style.bg_color = COLOR_TABLE_FELT_HIGHLIGHT if hovered else COLOR_TABLE_FELT_DEEP
		style.border_color = COLOR_STATUS_WARN
		style.set_border_width_all(2)
	else:
		style.bg_color = COLOR_UI_PANEL if hovered else COLOR_UI_BASE
		style.border_color = COLOR_UI_BORDER.lightened(0.18) if hovered else COLOR_UI_BORDER
		style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.content_margin_left = 6.0
	style.content_margin_top = 4.0
	style.content_margin_right = 10.0
	style.content_margin_bottom = 4.0
	return style


func create_focus_ring_stylebox(corner_radius: int = 8) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.draw_center = false
	style.border_color = COLOR_FOCUS_RING
	style.set_border_width_all(2)
	style.set_corner_radius_all(corner_radius)
	return style


func _load_preferences() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		_colorblind_mode = bool(cfg.get_value(SETTINGS_SECTION, SETTINGS_KEY_COLORBLIND, false))
		_reduced_motion = bool(cfg.get_value(SETTINGS_SECTION, SETTINGS_KEY_REDUCED_MOTION, false))


func _save_preferences() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	cfg.set_value(SETTINGS_SECTION, SETTINGS_KEY_COLORBLIND, _colorblind_mode)
	cfg.set_value(SETTINGS_SECTION, SETTINGS_KEY_REDUCED_MOTION, _reduced_motion)
	cfg.save(SETTINGS_PATH)
