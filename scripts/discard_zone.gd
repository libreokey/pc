class_name DiscardZone
extends PanelContainer
## Renders a seat's discard pile and optionally accepts drag-and-drop discards (for South)
## or click-to-draw (for West's top discard when South is in `must_draw`).

signal tile_dropped(tile_id: int)
signal discard_draw_clicked()

@export var accept_drops: bool = false
@export var clickable_for_draw: bool = false

var _title_label: Label
var _tile_holder: CenterContainer
var _empty_label: Label
var _count_label: Label
var _top_tile_data: Dictionary = {}
var _pile_count: int = 0
var _draw_available: bool = false
var _drop_active: bool = false


func _init() -> void:
	custom_minimum_size = Vector2(92, 114)
	_build_ui()


func _build_ui() -> void:
	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 4)
	add_child(vbox)

	_title_label = Label.new()
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_label.add_theme_font_size_override("font_size", 11)
	_title_label.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_MUTED)
	vbox.add_child(_title_label)

	_tile_holder = CenterContainer.new()
	_tile_holder.custom_minimum_size = Vector2(54, 68)
	_tile_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_tile_holder)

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
	vbox.add_child(_count_label)


func set_zone_state(
	title_text: String,
	top_tile: Variant,
	pile_count: int,
	empty_hint: String,
	can_draw: bool = false,
	can_drop_now: bool = false
) -> void:
	_title_label.text = title_text
	_pile_count = pile_count
	_draw_available = can_draw and clickable_for_draw
	_drop_active = can_drop_now and accept_drops
	_top_tile_data = top_tile if top_tile is Dictionary else {}
	_empty_label.text = empty_hint
	_count_label.text = "%d %s" % [pile_count, tr("CORE_TILES_UNIT")] if pile_count > 0 else "—"
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if _draw_available else Control.CURSOR_ARROW

	_render_tile()
	_update_stylebox()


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
	if _draw_available:
		add_theme_stylebox_override("panel", ThemeManager.create_discard_zone_stylebox(true, ThemeManager.COLOR_FOCUS_RING))
	elif _drop_active:
		add_theme_stylebox_override("panel", ThemeManager.create_discard_zone_stylebox(true, ThemeManager.COLOR_STATUS_OK))
	else:
		add_theme_stylebox_override("panel", ThemeManager.create_discard_zone_stylebox(false))


func _gui_input(event: InputEvent) -> void:
	if _draw_available and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		discard_draw_clicked.emit()


func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	if not accept_drops:
		return false
	return data is Dictionary and String(data.get("type", "")) == "okey_tile"


func _drop_data(_at_position: Vector2, data: Variant) -> void:
	if not accept_drops or not (data is Dictionary):
		return
	var dropped_id := int(data.get("tile_id", -1))
	if dropped_id >= 0:
		tile_dropped.emit(dropped_id)
