class_name DiscardZone
extends PanelContainer
## Renders a seat's discard pile and optionally accepts drag-and-drop discards (for South)
## or click-to-draw (for West's top discard when South is in `must_draw`).

signal tile_dropped(tile_id: int)
signal discard_draw_clicked()

@export var accept_drops: bool = false
@export var clickable_for_draw: bool = false
@export var compact_layout: bool = false
@export var horizontal_layout: bool = false

var _content_root: BoxContainer
var _info_vbox: VBoxContainer
var _title_label: Label
var _tile_holder: CenterContainer
var _empty_label: Label
var _count_label: Label
var _title_base: String = ""
var _top_tile_data: Dictionary = {}
var _pile_count: int = 0
var _draw_available: bool = false
var _drop_active: bool = false
var _drop_hover: bool = false


func _init() -> void:
	custom_minimum_size = Vector2(92, 114)
	mouse_exited.connect(_on_mouse_exited)
	_build_ui()


func _ready() -> void:
	_apply_layout_mode()
	_refresh_labels()
	_update_stylebox()


func _build_ui() -> void:
	_content_root = VBoxContainer.new()
	_content_root.alignment = BoxContainer.ALIGNMENT_CENTER
	_content_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content_root.add_theme_constant_override("separation", 4)
	add_child(_content_root)

	_title_label = Label.new()
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_label.add_theme_font_size_override("font_size", 11)
	_title_label.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_MUTED)
	_content_root.add_child(_title_label)

	_tile_holder = CenterContainer.new()
	_tile_holder.custom_minimum_size = Vector2(54, 68)
	_tile_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content_root.add_child(_tile_holder)

	_empty_label = Label.new()
	_empty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_empty_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_empty_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_empty_label.custom_minimum_size = Vector2(72, 54)
	_empty_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_empty_label.add_theme_font_size_override("font_size", 10)
	_empty_label.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_MUTED)
	_tile_holder.add_child(_empty_label)

	_count_label = Label.new()
	_count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_count_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_count_label.add_theme_font_size_override("font_size", 10)
	_count_label.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_MUTED)
	_content_root.add_child(_count_label)


func _apply_layout_mode() -> void:
	if not compact_layout and not horizontal_layout:
		return

	# Reparent existing widgets cleanly into the requested layout orientation.
	for child in [_title_label, _tile_holder, _count_label]:
		if child.get_parent() != null:
			child.get_parent().remove_child(child)
	if _content_root != null and _content_root.get_parent() == self:
		remove_child(_content_root)
		_content_root.queue_free()
		_content_root = null
	_info_vbox = null

	if horizontal_layout:
		var hbox := HBoxContainer.new()
		hbox.alignment = BoxContainer.ALIGNMENT_CENTER
		hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hbox.add_theme_constant_override("separation", 6)
		add_child(hbox)
		_content_root = hbox

		_tile_holder.custom_minimum_size = Vector2(46, 62)
		_empty_label.custom_minimum_size = Vector2(44, 42)
		hbox.add_child(_tile_holder)

		_info_vbox = VBoxContainer.new()
		_info_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
		_info_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_info_vbox.add_theme_constant_override("separation", 2)
		hbox.add_child(_info_vbox)

		_title_label.add_theme_font_size_override("font_size", 10)
		_count_label.add_theme_font_size_override("font_size", 10)
		_count_label.visible = true
		_info_vbox.add_child(_title_label)
		_info_vbox.add_child(_count_label)

		custom_minimum_size = Vector2(118, 70)
	else:
		var vbox := VBoxContainer.new()
		vbox.alignment = BoxContainer.ALIGNMENT_CENTER
		vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_theme_constant_override("separation", 2)
		add_child(vbox)
		_content_root = vbox

		_title_label.add_theme_font_size_override("font_size", 10)
		_tile_holder.custom_minimum_size = Vector2(46, 62)
		_empty_label.custom_minimum_size = Vector2(68, 42)
		_count_label.visible = false
		vbox.add_child(_title_label)
		vbox.add_child(_tile_holder)
		vbox.add_child(_count_label)

		if custom_minimum_size.y > 88.0:
			custom_minimum_size = Vector2(maxf(custom_minimum_size.x, 86.0), 86.0)


func set_zone_state(
	title_text: String,
	top_tile: Variant,
	pile_count: int,
	empty_hint: String,
	can_draw: bool = false,
	can_drop_now: bool = false
) -> void:
	_title_base = title_text
	_pile_count = pile_count
	_draw_available = can_draw and clickable_for_draw
	_drop_active = can_drop_now and accept_drops
	_top_tile_data = top_tile if top_tile is Dictionary else {}
	_empty_label.text = empty_hint
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if _draw_available else Control.CURSOR_ARROW

	_refresh_labels()
	_render_tile()
	_update_stylebox()


func _refresh_labels() -> void:
	var count_str := "%d %s" % [_pile_count, tr("CORE_TILES_UNIT")] if _pile_count > 0 else "—"
	if compact_layout and not horizontal_layout:
		_title_label.text = "%s (%d)" % [_title_base, _pile_count] if _pile_count > 0 else _title_base
		_count_label.text = count_str
	else:
		_title_label.text = _title_base
		_count_label.text = count_str


func _render_tile() -> void:
	for child in _tile_holder.get_children():
		if child != _empty_label:
			_tile_holder.remove_child(child)
			child.queue_free()

	if _top_tile_data.is_empty():
		_empty_label.visible = true
	else:
		_empty_label.visible = false
		var widget := TileWidget.new()
		widget.configure(_top_tile_data, true, false)
		widget.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_tile_holder.add_child(widget)


func _update_stylebox() -> void:
	var style: StyleBoxFlat
	if _drop_hover:
		style = ThemeManager.create_discard_zone_stylebox(true, ThemeManager.COLOR_STATUS_OK)
		style.bg_color = ThemeManager.COLOR_TABLE_FELT_HIGHLIGHT
		style.border_color = ThemeManager.COLOR_STATUS_OK
		style.set_border_width_all(3)
	elif _draw_available:
		style = ThemeManager.create_discard_zone_stylebox(true, ThemeManager.COLOR_FOCUS_RING)
	elif _drop_active:
		style = ThemeManager.create_discard_zone_stylebox(true, ThemeManager.COLOR_STATUS_OK)
	else:
		style = ThemeManager.create_discard_zone_stylebox(false)
	if compact_layout or horizontal_layout:
		style.content_margin_left = 6.0
		style.content_margin_top = 4.0
		style.content_margin_right = 6.0
		style.content_margin_bottom = 4.0
	add_theme_stylebox_override("panel", style)


func _on_mouse_exited() -> void:
	if _drop_hover:
		_drop_hover = false
		_update_stylebox()


func _gui_input(event: InputEvent) -> void:
	if _draw_available and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		discard_draw_clicked.emit()


func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	var ok := accept_drops and data is Dictionary and String(data.get("type", "")) == "okey_tile"
	if _drop_hover != ok:
		_drop_hover = ok
		_update_stylebox()
	return ok


func _drop_data(_at_position: Vector2, data: Variant) -> void:
	if _drop_hover:
		_drop_hover = false
		_update_stylebox()
	if not accept_drops or not (data is Dictionary):
		return
	var dropped_id := int(data.get("tile_id", -1))
	if dropped_id >= 0:
		tile_dropped.emit(dropped_id)


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END and _drop_hover:
		_drop_hover = false
		_update_stylebox()
