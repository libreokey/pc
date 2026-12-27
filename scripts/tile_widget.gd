class_name TileWidget
extends PanelContainer
## Visual 2D warm-ivory Okey tile supporting colorblind-safe symbols, real-Okey & false-Okey
## badges, 101 `işler taş` risk indicators, focus/selection state, and drag-and-drop.

signal tile_clicked(row: int, col: int, tile_id: int)
signal tile_double_clicked(row: int, col: int, tile_id: int)
signal tile_dropped_onto(from_row: int, from_col: int, to_row: int, to_col: int)

const COLOR_LABEL_KEYS: Dictionary = {
	"red": "TILE_COLOR_RED",
	"yellow": "TILE_COLOR_YELLOW",
	"blue": "TILE_COLOR_BLUE",
	"black": "TILE_COLOR_BLACK",
}

var tile_data: Dictionary = {}
var tile_id: int = -1
var rack_row: int = -1
var rack_col: int = -1
var draggable: bool = false
var compact: bool = false
var is_risky: bool = false
var is_focused: bool = false
var is_finish_candidate: bool = false
var is_recommended: bool = false
var is_newly_drawn: bool = false
var okey_face: Dictionary = {}
var is_in_meld_group: bool = false

var _is_hovered: bool = false

var _vbox: VBoxContainer
var _badge_row: HBoxContainer
var _okey_badge: Label
var _new_badge: Label
var _risk_badge: Label
var _number_label: Label
var _pip_label: Label
var _meld_group_bar: ColorRect


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)
	_build_ui()


func _build_ui() -> void:
	_vbox = VBoxContainer.new()
	_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vbox.add_theme_constant_override("separation", 1)
	add_child(_vbox)

	_badge_row = HBoxContainer.new()
	_badge_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_badge_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_badge_row.add_theme_constant_override("separation", 2)
	_vbox.add_child(_badge_row)

	_okey_badge = Label.new()
	_okey_badge.visible = false
	_okey_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_okey_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_okey_badge.add_theme_font_size_override("font_size", 9)
	_badge_row.add_child(_okey_badge)

	_new_badge = Label.new()
	_new_badge.visible = false
	_new_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_new_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_new_badge.add_theme_font_size_override("font_size", 8)
	var new_pill := StyleBoxFlat.new()
	new_pill.bg_color = ThemeManager.COLOR_FOCUS_RING
	new_pill.set_corner_radius_all(3)
	new_pill.content_margin_left = 3.0
	new_pill.content_margin_right = 3.0
	new_pill.content_margin_top = 0.0
	new_pill.content_margin_bottom = 0.0
	_new_badge.add_theme_stylebox_override("normal", new_pill)
	_new_badge.add_theme_color_override("font_color", ThemeManager.COLOR_UI_BASE)
	_badge_row.add_child(_new_badge)

	_risk_badge = Label.new()
	_risk_badge.visible = false
	_risk_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_risk_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_risk_badge.add_theme_font_size_override("font_size", 9)
	_badge_row.add_child(_risk_badge)

	_number_label = Label.new()
	_number_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_number_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_number_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vbox.add_child(_number_label)

	_pip_label = Label.new()
	_pip_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pip_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_pip_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vbox.add_child(_pip_label)

	_meld_group_bar = ColorRect.new()
	_meld_group_bar.visible = false
	_meld_group_bar.custom_minimum_size = Vector2(0, 2)
	_meld_group_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_meld_group_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_meld_group_bar.color = Color(ThemeManager.COLOR_STATUS_OK, 0.85)
	_vbox.add_child(_meld_group_bar)


func configure(
	p_tile_data: Dictionary,
	p_compact: bool = false,
	p_draggable: bool = false,
	p_row: int = -1,
	p_col: int = -1,
	p_risky: bool = false,
	p_focused: bool = false,
	p_finish_candidate: bool = false,
	p_recommended: bool = false,
	p_newly_drawn: bool = false,
	p_okey_face: Dictionary = {},
	p_in_meld_group: bool = false
) -> void:
	tile_data = p_tile_data
	tile_id = int(p_tile_data.get("id", -1))
	compact = p_compact
	draggable = p_draggable
	rack_row = p_row
	rack_col = p_col
	is_risky = p_risky
	is_focused = p_focused
	is_finish_candidate = p_finish_candidate
	is_recommended = p_recommended
	is_newly_drawn = p_newly_drawn
	okey_face = p_okey_face.duplicate(true) if not p_okey_face.is_empty() else {}
	is_in_meld_group = p_in_meld_group
	_is_hovered = false

	custom_minimum_size = Vector2(44, 62) if compact else Vector2(56, 82)
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if draggable else Control.CURSOR_ARROW
	refresh_visuals()


func set_focused_state(focused: bool) -> void:
	is_focused = focused
	refresh_visuals()


func _on_mouse_entered() -> void:
	if not draggable:
		return
	if not _is_hovered:
		_is_hovered = true
		refresh_visuals()


func _on_mouse_exited() -> void:
	if _is_hovered:
		_is_hovered = false
		refresh_visuals()


func refresh_visuals() -> void:
	var colorblind := ThemeManager.is_colorblind_mode()
	var is_false := bool(tile_data.get("is_false_okey", false))
	var is_real_okey := bool(tile_data.get("is_real_okey", false))
	var has_status := is_finish_candidate or is_risky or is_recommended or is_real_okey or is_newly_drawn

	var border_color := ThemeManager.COLOR_TILE_BORDER
	var border_width := 2
	if is_finish_candidate:
		border_color = ThemeManager.COLOR_STATUS_OK
		border_width = 3
	elif is_risky:
		border_color = ThemeManager.COLOR_STATUS_WARN
		border_width = 3
	elif is_recommended:
		border_color = ThemeManager.COLOR_STATUS_OK
		border_width = 2
	elif is_real_okey:
		border_color = ThemeManager.COLOR_STATUS_WARN
		border_width = 2
	elif is_newly_drawn:
		border_color = ThemeManager.COLOR_FOCUS_RING
		border_width = 2
	elif is_focused:
		border_color = ThemeManager.COLOR_FOCUS_RING
		border_width = 3
	elif _is_hovered and draggable:
		border_color = Color("#BFA98B")
		border_width = 2

	var style := ThemeManager.create_tile_stylebox(border_color, border_width)
	if is_focused and has_status:
		style.bg_color = Color("#FFFDF7")
		style.border_width_top = maxi(border_width, 3)
		style.border_width_bottom = border_width + 3
	elif is_focused:
		style.bg_color = Color("#FCF9F2")
	elif _is_hovered and draggable:
		style.bg_color = Color("#FCF9F2")
		style.border_width_bottom = border_width + 3

	add_theme_stylebox_override("panel", style)

	_okey_badge.visible = is_real_okey or is_false
	if is_real_okey:
		_okey_badge.text = "OKEY"
		_okey_badge.add_theme_color_override("font_color", ThemeManager.COLOR_STATUS_OK)
		_okey_badge.add_theme_font_size_override("font_size", 8 if is_newly_drawn or compact else 9)
	elif is_false:
		_okey_badge.text = "SO"
		_okey_badge.add_theme_color_override("font_color", ThemeManager.COLOR_STATUS_WARN)
		_okey_badge.add_theme_font_size_override("font_size", 8 if is_newly_drawn or compact else 9)

	_new_badge.visible = is_newly_drawn
	if is_newly_drawn:
		_new_badge.text = tr("TILE_NEW_BADGE")
		_new_badge.add_theme_font_size_override("font_size", 7 if compact or is_real_okey or is_false else 8)

	_risk_badge.visible = is_risky
	if is_risky:
		_risk_badge.text = "!"
		_risk_badge.add_theme_color_override("font_color", ThemeManager.COLOR_STATUS_DANGER)

	_meld_group_bar.visible = is_in_meld_group
	if is_in_meld_group:
		_meld_group_bar.color = Color(ThemeManager.COLOR_STATUS_OK, 0.85)

	var num_font := 17 if compact else 24
	var pip_font := (13 if colorblind else 10) if compact else (16 if colorblind else 12)
	_number_label.add_theme_font_size_override("font_size", num_font)
	_pip_label.add_theme_font_size_override("font_size", pip_font)

	if is_false:
		_number_label.text = "★"
		_number_label.add_theme_color_override("font_color", ThemeManager.COLOR_STATUS_WARN)
		_pip_label.text = "✦"
		_pip_label.add_theme_color_override("font_color", ThemeManager.COLOR_STATUS_WARN)
	else:
		var color_key := String(tile_data.get("color", "black"))
		var number := int(tile_data.get("number", 0))
		var ink := ThemeManager.get_tile_color(color_key)
		var symbol := ThemeManager.get_tile_symbol(color_key)
		_number_label.text = str(number)
		_number_label.add_theme_color_override("font_color", ink)
		_pip_label.text = symbol if colorblind else "•"
		_pip_label.add_theme_color_override("font_color", ink)

	tooltip_text = _build_tooltip(is_false, is_real_okey)


func _build_tooltip(is_false: bool, is_real_okey: bool) -> String:
	var parts: PackedStringArray = []
	if is_false:
		if not okey_face.is_empty() and okey_face.has("color") and okey_face.has("number"):
			var face_color_key := String(okey_face.get("color", "black"))
			var face_number := int(okey_face.get("number", 0))
			var face_color_label := tr(String(COLOR_LABEL_KEYS.get(face_color_key, face_color_key)))
			var face_str := "%s %d" % [face_color_label, face_number]
			parts.append(tr("TILE_FALSE_OKEY_AS") % face_str)
		else:
			parts.append(tr("TILE_FALSE_OKEY"))
	else:
		var color_key := String(tile_data.get("color", "black"))
		var number := int(tile_data.get("number", 0))
		var color_label := tr(String(COLOR_LABEL_KEYS.get(color_key, color_key)))
		parts.append("%s %d" % [color_label, number])
	if is_real_okey:
		parts.append(tr("TILE_REAL_OKEY"))
	if is_newly_drawn:
		parts.append(tr("TILE_NEW_BADGE"))
	if is_risky:
		parts.append(tr("TILE_RISKY_TOOLTIP"))
	return " • ".join(parts)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		if event.double_click:
			tile_double_clicked.emit(rack_row, rack_col, tile_id)
		else:
			tile_clicked.emit(rack_row, rack_col, tile_id)


func _get_drag_data(_at_position: Vector2) -> Variant:
	if not draggable or tile_id < 0:
		return null
	var preview := TileWidget.new()
	preview.configure(
		tile_data,
		compact,
		false,
		-1,
		-1,
		is_risky,
		true,
		is_finish_candidate,
		false,
		is_newly_drawn,
		okey_face,
		is_in_meld_group
	)
	preview.modulate = Color(1.0, 1.0, 1.0, 0.92)
	set_drag_preview(preview)
	return {
		"type": "okey_tile",
		"tile_id": tile_id,
		"row": rack_row,
		"col": rack_col,
		"tile_data": tile_data,
	}


func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	if rack_row < 0 or rack_col < 0:
		return false
	return data is Dictionary and String(data.get("type", "")) == "okey_tile"


func _drop_data(_at_position: Vector2, data: Variant) -> void:
	if not (data is Dictionary):
		return
	var from_row := int(data.get("row", -1))
	var from_col := int(data.get("col", -1))
	if from_row >= 0 and from_col >= 0 and (from_row != rack_row or from_col != rack_col):
		tile_dropped_onto.emit(from_row, from_col, rack_row, rack_col)
