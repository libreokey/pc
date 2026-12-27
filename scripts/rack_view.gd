class_name RackView
extends PanelContainer
## Interactive 2-row wooden/matte Istaka (2x14 in Klasik, 2x15 in 101) with drag-and-drop
## reordering/swapping, keyboard cursor navigation (`←/→`, `↑/↓`, `Shift+←/→`), 101 risk badges,
## tactile AudioManager selection clicks, and tutorial spotlight lookup helpers.

signal tile_move_requested(from_row: int, from_col: int, to_row: int, to_col: int)
signal tile_activated(tile_id: int)
signal focus_changed(row: int, col: int, tile_id: int)

@export var compact_slots: bool = false

var _rows: int = 2
var _cols: int = 14
var _slots_data: Array = []
var _risky_ids: Dictionary = {}
var _finish_ids: Dictionary = {}
var _spotlight_ids: Dictionary = {}
var _recommended_tile_id: int = -1
var _newly_drawn_tile_id: int = -1
var _okey_face: Dictionary = {}
var _highlight_101_groups: bool = false

var _focus_row: int = 0
var _focus_col: int = 0

var _rows_vbox: VBoxContainer
var _slot_cells: Array = [] # Array[Array[RackSlotCell]]


class RackSlotCell extends PanelContainer:
	signal cell_clicked(row: int, col: int)
	signal cell_drop_received(from_row: int, from_col: int, to_row: int, to_col: int)

	var row_idx: int = 0
	var col_idx: int = 0
	var is_focused: bool = false
	var is_spotlight: bool = false
	var _drop_hover: bool = false
	var _mouse_hover: bool = false

	func _init(p_row: int, p_col: int, p_compact: bool = false) -> void:
		row_idx = p_row
		col_idx = p_col
		custom_minimum_size = Vector2(52, 70) if p_compact else Vector2(62, 88)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_entered.connect(_on_mouse_entered)
		mouse_exited.connect(_on_mouse_exited)
		_apply_style()

	func set_focused(focused: bool) -> void:
		is_focused = focused
		_apply_style()

	func set_spotlight(active: bool) -> void:
		is_spotlight = active
		_apply_style()

	func _on_mouse_entered() -> void:
		if not _mouse_hover:
			_mouse_hover = true
			_apply_style()

	func _on_mouse_exited() -> void:
		var changed := false
		if _mouse_hover:
			_mouse_hover = false
			changed = true
		if _drop_hover:
			_drop_hover = false
			changed = true
		if changed:
			_apply_style()

	func _apply_style() -> void:
		var style := ThemeManager.create_rack_slot_stylebox(is_focused, _drop_hover)
		if _mouse_hover and not _drop_hover:
			style.bg_color = ThemeManager.COLOR_RACK_SLOT_HOVER
		if is_spotlight and not _drop_hover:
			style.border_color = ThemeManager.COLOR_STATUS_WARN
			style.set_border_width_all(3)
		add_theme_stylebox_override("panel", style)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			cell_clicked.emit(row_idx, col_idx)

	func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
		var ok := data is Dictionary and String(data.get("type", "")) == "okey_tile"
		if _drop_hover != ok:
			_drop_hover = ok
			_apply_style()
		return ok

	func _drop_data(_at_position: Vector2, data: Variant) -> void:
		_drop_hover = false
		_apply_style()
		if not (data is Dictionary):
			return
		var from_row := int(data.get("row", -1))
		var from_col := int(data.get("col", -1))
		if from_row >= 0 and from_col >= 0 and (from_row != row_idx or from_col != col_idx):
			cell_drop_received.emit(from_row, from_col, row_idx, col_idx)

	func _notification(what: int) -> void:
		if what == NOTIFICATION_DRAG_END and _drop_hover:
			_drop_hover = false
			_apply_style()


func _ready() -> void:
	_apply_rack_style()
	_rows_vbox = VBoxContainer.new()
	_rows_vbox.add_theme_constant_override("separation", 4 if compact_slots else 6)
	add_child(_rows_vbox)


func _apply_rack_style() -> void:
	var style := ThemeManager.create_rack_stylebox()
	if compact_slots:
		style.content_margin_top = 5.0
		style.content_margin_bottom = 5.0
		style.content_margin_left = 8.0
		style.content_margin_right = 8.0
	add_theme_stylebox_override("panel", style)


func update_from_snapshot(
	dimensions: Dictionary,
	slots_rows: Array,
	risky_tile_ids: Array,
	legal_finish_ids: Array,
	recommended_tile_id: int = -1
) -> void:
	var new_rows := int(dimensions.get("rows", 2))
	var new_cols := int(dimensions.get("cols", 14))
	_slots_data = slots_rows
	_recommended_tile_id = recommended_tile_id

	_risky_ids.clear()
	for id_val in risky_tile_ids:
		_risky_ids[int(id_val)] = true

	_finish_ids.clear()
	for id_val in legal_finish_ids:
		_finish_ids[int(id_val)] = true

	if new_rows != _rows or new_cols != _cols or _slot_cells.is_empty():
		_rows = new_rows
		_cols = new_cols
		_rebuild_grid()

	_focus_row = clampi(_focus_row, 0, maxi(_rows - 1, 0))
	_focus_col = clampi(_focus_col, 0, maxi(_cols - 1, 0))

	if _newly_drawn_tile_id >= 0 and not _contains_tile_id(_newly_drawn_tile_id):
		_newly_drawn_tile_id = -1

	_populate_cells()
	_ensure_focus_prefers_tile_if_empty_initial()
	_emit_focus()


func clear_rack_display() -> void:
	_slots_data = []
	_risky_ids.clear()
	_finish_ids.clear()
	_spotlight_ids.clear()
	_recommended_tile_id = -1
	_newly_drawn_tile_id = -1
	_populate_cells()
	_emit_focus()


func set_recommended_tile(tile_id: int) -> void:
	_recommended_tile_id = tile_id
	_populate_cells()


func set_newly_drawn_tile(tile_id: int) -> void:
	_newly_drawn_tile_id = tile_id
	if not _slot_cells.is_empty():
		_populate_cells()


func clear_newly_drawn_tile() -> void:
	if _newly_drawn_tile_id < 0:
		return
	_newly_drawn_tile_id = -1
	if not _slot_cells.is_empty():
		_populate_cells()


func set_okey_face(face: Dictionary) -> void:
	if _okey_face == face:
		return
	_okey_face = face.duplicate(true)
	if not _slot_cells.is_empty():
		_populate_cells()


func set_highlight_101_groups(enabled: bool) -> void:
	if _highlight_101_groups == enabled:
		return
	_highlight_101_groups = enabled
	if not _slot_cells.is_empty():
		_populate_cells()


func set_spotlight_tiles(tile_ids: Array) -> void:
	_spotlight_ids.clear()
	for id_val in tile_ids:
		_spotlight_ids[int(id_val)] = true
	_populate_cells()


func get_tile_global_rect(tile_id: int) -> Rect2:
	for r in range(_slots_data.size()):
		var row_arr: Array = _slots_data[r]
		for c in range(row_arr.size()):
			var entry: Variant = row_arr[c]
			if entry is Dictionary and int(entry.get("id", -1)) == tile_id:
				if r < _slot_cells.size():
					var cell_row: Array = _slot_cells[r]
					if c < cell_row.size():
						var cell: RackSlotCell = cell_row[c]
						return cell.get_global_rect()
	return Rect2()


func get_tiles_union_global_rect(tile_ids: Array) -> Rect2:
	var has_rect := false
	var union_rect := Rect2()
	for id_val in tile_ids:
		var rect := get_tile_global_rect(int(id_val))
		if rect.size.x > 0.0 and rect.size.y > 0.0:
			if not has_rect:
				union_rect = rect
				has_rect = true
			else:
				union_rect = union_rect.merge(rect)
	return union_rect


func focus_tile_by_id(tile_id: int) -> bool:
	for r in range(_slots_data.size()):
		var row_arr: Array = _slots_data[r]
		for c in range(row_arr.size()):
			var entry: Variant = row_arr[c]
			if entry is Dictionary and int(entry.get("id", -1)) == tile_id:
				set_focus_slot(r, c)
				return true
	return false


func set_focus_slot(row: int, col: int) -> void:
	_focus_row = clampi(row, 0, maxi(_rows - 1, 0))
	_focus_col = clampi(col, 0, maxi(_cols - 1, 0))
	_refresh_focus_styles()
	_emit_focus()


func move_focus(delta: int) -> void:
	var total := _rows * _cols
	if total <= 0:
		return
	var flat := _focus_row * _cols + _focus_col
	flat = posmod(flat + delta, total)
	_focus_row = flat / _cols
	_focus_col = flat % _cols
	AudioManager.play_tile_select()
	_refresh_focus_styles()
	_emit_focus()


func toggle_focus_row() -> void:
	if _rows <= 1:
		return
	_focus_row = (_focus_row + 1) % _rows
	AudioManager.play_tile_select()
	_refresh_focus_styles()
	_emit_focus()


func shift_focused_tile(delta: int) -> void:
	var focused_id := get_focused_tile_id()
	if focused_id < 0:
		move_focus(delta)
		return
	if focused_id == _newly_drawn_tile_id:
		_newly_drawn_tile_id = -1
	var total := _rows * _cols
	if total <= 0:
		return
	var from_row := _focus_row
	var from_col := _focus_col
	var next_flat := posmod(from_row * _cols + from_col + delta, total)
	var to_row := next_flat / _cols
	var to_col := next_flat % _cols
	_focus_row = to_row
	_focus_col = to_col
	AudioManager.play_tile_select()
	tile_move_requested.emit(from_row, from_col, to_row, to_col)


func get_focused_tile_data() -> Dictionary:
	if _focus_row < 0 or _focus_row >= _slots_data.size():
		return {}
	var row_arr: Array = _slots_data[_focus_row]
	if _focus_col < 0 or _focus_col >= row_arr.size():
		return {}
	var entry: Variant = row_arr[_focus_col]
	return entry if entry is Dictionary else {}


func get_focused_tile_id() -> int:
	var data := get_focused_tile_data()
	return int(data.get("id", -1)) if not data.is_empty() else -1


func get_focus_coords() -> Vector2i:
	return Vector2i(_focus_col, _focus_row)


## Collects contiguous groups of `min_len` or more tiles across both rows (for 101 Series opening).
func collect_contiguous_groups(min_len: int = 3) -> Array:
	var groups: Array = []
	for r in range(_slots_data.size()):
		var row_arr: Array = _slots_data[r]
		var current: Array = []
		for c in range(row_arr.size()):
			var entry: Variant = row_arr[c]
			if entry is Dictionary:
				current.append(int(entry.get("id", -1)))
			else:
				if current.size() >= min_len:
					groups.append(current)
				current = []
		if current.size() >= min_len:
			groups.append(current)
	return groups


## Collects contiguous 2-tile groups across both rows (for 101 Pairs opening).
func collect_contiguous_pairs() -> Array:
	var pairs: Array = []
	for r in range(_slots_data.size()):
		var row_arr: Array = _slots_data[r]
		var current: Array = []
		for c in range(row_arr.size()):
			var entry: Variant = row_arr[c]
			if entry is Dictionary:
				current.append(int(entry.get("id", -1)))
			else:
				if current.size() == 2:
					pairs.append(current)
				current = []
		if current.size() == 2:
			pairs.append(current)
	return pairs


## Scans the rack for 101 candidate contiguous series (len >= 3) and pairs (len == 2),
## returning point totals, valid pair count, and grouped tile IDs for live previewing.
func compute_101_opening_preview() -> Dictionary:
	var series_group_count: int = 0
	var series_points: int = 0
	var series_tile_ids: Dictionary = {}
	var valid_pairs_count: int = 0
	var raw_pair_groups_count: int = 0
	var grouped_ids_dict: Dictionary = {}

	for r in range(_slots_data.size()):
		var row_arr: Array = _slots_data[r]
		var current_entries: Array = []
		for c in range(row_arr.size()):
			var entry: Variant = row_arr[c]
			if entry is Dictionary:
				current_entries.append(entry)
			else:
				var res := _accumulate_preview_run(
					current_entries,
					series_tile_ids,
					grouped_ids_dict
				)
				series_group_count += int(res["series_groups"])
				series_points += int(res["series_points"])
				valid_pairs_count += int(res["valid_pairs"])
				raw_pair_groups_count += int(res["raw_pairs"])
				current_entries = []
		if not current_entries.is_empty():
			var tail_res := _accumulate_preview_run(
				current_entries,
				series_tile_ids,
				grouped_ids_dict
			)
			series_group_count += int(tail_res["series_groups"])
			series_points += int(tail_res["series_points"])
			valid_pairs_count += int(tail_res["valid_pairs"])
			raw_pair_groups_count += int(tail_res["raw_pairs"])

	return {
		"series_group_count": series_group_count,
		"series_points": series_points,
		"pairs_count": valid_pairs_count,
		"raw_pair_groups": raw_pair_groups_count,
		"grouped_tile_ids": grouped_ids_dict,
		"series_tile_ids": series_tile_ids,
	}


func _accumulate_preview_run(
	entries: Array,
	series_tile_ids: Dictionary,
	grouped_ids_dict: Dictionary
) -> Dictionary:
	var out := {
		"series_groups": 0,
		"series_points": 0,
		"valid_pairs": 0,
		"raw_pairs": 0,
	}
	if entries.size() >= 3:
		out["series_groups"] = 1
		out["series_points"] = _estimate_group_points(entries)
		for entry in entries:
			var tid := int(entry.get("id", -1))
			if tid >= 0:
				series_tile_ids[tid] = true
				grouped_ids_dict[tid] = true
	elif entries.size() == 2:
		out["raw_pairs"] = 1
		if _is_valid_pair(entries[0], entries[1]):
			out["valid_pairs"] = 1
			for entry in entries:
				var tid := int(entry.get("id", -1))
				if tid >= 0:
					grouped_ids_dict[tid] = true
	return out


func _effective_tile_face(entry: Dictionary) -> Dictionary:
	if bool(entry.get("is_real_okey", false)):
		return {"is_wildcard": true, "color": "", "number": 0}
	if bool(entry.get("is_false_okey", false)):
		return {
			"is_wildcard": false,
			"color": String(_okey_face.get("color", "")),
			"number": int(_okey_face.get("number", 0)),
		}
	return {
		"is_wildcard": false,
		"color": String(entry.get("color", "")),
		"number": int(entry.get("number", 0)),
	}


func _estimate_group_points(entries: Array) -> int:
	var okey_fallback := int(_okey_face.get("number", 0))
	var faces: Array = []
	var known_indices: Array[int] = []
	for i in range(entries.size()):
		var f := _effective_tile_face(entries[i])
		faces.append(f)
		if not bool(f["is_wildcard"]) and int(f["number"]) > 0:
			known_indices.append(i)

	# Detect whether known tiles share the same number (a set) or form a run.
	var is_set := false
	var set_number := 0
	if known_indices.size() >= 1:
		set_number = int(faces[known_indices[0]]["number"])
		is_set = true
		for idx in known_indices:
			if int(faces[idx]["number"]) != set_number:
				is_set = false
				break

	var run_step := 0
	if not is_set and known_indices.size() >= 2:
		var i0 := known_indices[0]
		var i1 := known_indices[1]
		var n0 := int(faces[i0]["number"])
		var n1 := int(faces[i1]["number"])
		if n1 - n0 == i1 - i0:
			run_step = 1
		elif n0 - n1 == i1 - i0:
			run_step = -1

	var total := 0
	for i in range(faces.size()):
		var f: Dictionary = faces[i]
		if not bool(f["is_wildcard"]):
			total += int(f["number"])
			continue

		var est := 0
		if is_set and set_number > 0:
			est = set_number
		elif run_step != 0 and not known_indices.is_empty():
			var ref_idx := known_indices[0]
			var ref_num := int(faces[ref_idx]["number"])
			var candidate := ref_num + (i - ref_idx) * run_step
			if candidate >= 1 and candidate <= 13:
				est = candidate
		else:
			# Flanked check (e.g. [5, OKEY, 7]) or immediate neighbor estimate
			var left_num := int(faces[i - 1]["number"]) if i > 0 and not bool(faces[i - 1]["is_wildcard"]) else 0
			var right_num := int(faces[i + 1]["number"]) if i + 1 < faces.size() and not bool(faces[i + 1]["is_wildcard"]) else 0
			if left_num > 0 and right_num > 0 and absi(right_num - left_num) == 2:
				est = (left_num + right_num) / 2
			elif left_num > 0 and left_num < 13:
				est = left_num + 1
			elif right_num > 1:
				est = right_num - 1

		total += est if est > 0 else okey_fallback
	return total


func _is_valid_pair(a: Dictionary, b: Dictionary) -> bool:
	if bool(a.get("is_real_okey", false)) or bool(b.get("is_real_okey", false)):
		return true
	if bool(a.get("is_false_okey", false)) and bool(b.get("is_false_okey", false)):
		return true
	var fa := _effective_tile_face(a)
	var fb := _effective_tile_face(b)
	var num_a := int(fa["number"])
	var num_b := int(fb["number"])
	var col_a := String(fa["color"])
	var col_b := String(fb["color"])
	return num_a > 0 and num_a == num_b and not col_a.is_empty() and col_a == col_b


func _contains_tile_id(tile_id: int) -> bool:
	for r in range(_slots_data.size()):
		var row_arr: Array = _slots_data[r]
		for c in range(row_arr.size()):
			var entry: Variant = row_arr[c]
			if entry is Dictionary and int(entry.get("id", -1)) == tile_id:
				return true
	return false


func _tile_id_at(row: int, col: int) -> int:
	if row < 0 or row >= _slots_data.size():
		return -1
	var row_arr: Array = _slots_data[row]
	if col < 0 or col >= row_arr.size():
		return -1
	var entry: Variant = row_arr[col]
	return int(entry.get("id", -1)) if entry is Dictionary else -1


func refresh_theme() -> void:
	_apply_rack_style()
	_populate_cells()


func _rebuild_grid() -> void:
	for child in _rows_vbox.get_children():
		_rows_vbox.remove_child(child)
		child.queue_free()
	_slot_cells.clear()

	for r in range(_rows):
		var row_hbox := HBoxContainer.new()
		row_hbox.add_theme_constant_override("separation", 4)
		row_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
		_rows_vbox.add_child(row_hbox)

		var cell_row: Array = []
		for c in range(_cols):
			var cell := RackSlotCell.new(r, c, compact_slots)
			cell.cell_clicked.connect(_on_cell_clicked)
			cell.cell_drop_received.connect(_on_tile_drop)
			row_hbox.add_child(cell)
			cell_row.append(cell)
		_slot_cells.append(cell_row)


func _populate_cells() -> void:
	var grouped_ids: Dictionary = {}
	if _highlight_101_groups:
		var preview := compute_101_opening_preview()
		grouped_ids = preview.get("grouped_tile_ids", {})

	for r in range(_slot_cells.size()):
		var cell_row: Array = _slot_cells[r]
		var data_row: Array = _slots_data[r] if r < _slots_data.size() else []
		for c in range(cell_row.size()):
			var cell: RackSlotCell = cell_row[c]
			var focused := (r == _focus_row and c == _focus_col)
			cell.set_focused(focused)

			for child in cell.get_children():
				cell.remove_child(child)
				child.queue_free()

			var entry: Variant = data_row[c] if c < data_row.size() else null
			if entry is Dictionary:
				var tid := int(entry.get("id", -1))
				var is_spot := _spotlight_ids.has(tid)
				cell.set_spotlight(is_spot)
				var widget := TileWidget.new()
				widget.configure(
					entry,
					compact_slots,
					true,
					r,
					c,
					_risky_ids.has(tid),
					focused,
					_finish_ids.has(tid),
					tid == _recommended_tile_id or is_spot,
					tid >= 0 and tid == _newly_drawn_tile_id,
					_okey_face,
					_highlight_101_groups and grouped_ids.has(tid)
				)
				widget.tile_clicked.connect(_on_tile_clicked)
				widget.tile_double_clicked.connect(_on_tile_double_clicked)
				widget.tile_dropped_onto.connect(_on_tile_drop)
				cell.add_child(widget)
			else:
				cell.set_spotlight(false)


func _refresh_focus_styles() -> void:
	for r in range(_slot_cells.size()):
		var cell_row: Array = _slot_cells[r]
		for c in range(cell_row.size()):
			var cell: RackSlotCell = cell_row[c]
			var focused := (r == _focus_row and c == _focus_col)
			cell.set_focused(focused)
			for child in cell.get_children():
				if child is TileWidget:
					child.set_focused_state(focused)


func _ensure_focus_prefers_tile_if_empty_initial() -> void:
	if get_focused_tile_id() >= 0:
		return
	for r in range(_slots_data.size()):
		var row_arr: Array = _slots_data[r]
		for c in range(row_arr.size()):
			if row_arr[c] is Dictionary:
				_focus_row = r
				_focus_col = c
				_refresh_focus_styles()
				return


func _on_cell_clicked(row: int, col: int) -> void:
	AudioManager.play_tile_select()
	set_focus_slot(row, col)


func _on_tile_clicked(row: int, col: int, tile_id: int) -> void:
	AudioManager.play_tile_select()
	var cleared_new := false
	if tile_id >= 0 and tile_id == _newly_drawn_tile_id:
		_newly_drawn_tile_id = -1
		cleared_new = true
	set_focus_slot(row, col)
	if cleared_new:
		_populate_cells()


func _on_tile_double_clicked(row: int, col: int, tile_id: int) -> void:
	var cleared_new := false
	if tile_id >= 0 and tile_id == _newly_drawn_tile_id:
		_newly_drawn_tile_id = -1
		cleared_new = true
	set_focus_slot(row, col)
	if cleared_new:
		_populate_cells()
	if tile_id >= 0:
		tile_activated.emit(tile_id)


func _on_tile_drop(from_row: int, from_col: int, to_row: int, to_col: int) -> void:
	var moved_id := _tile_id_at(from_row, from_col)
	if moved_id >= 0 and moved_id == _newly_drawn_tile_id:
		_newly_drawn_tile_id = -1
	_focus_row = to_row
	_focus_col = to_col
	AudioManager.play_tile_select()
	tile_move_requested.emit(from_row, from_col, to_row, to_col)


func _emit_focus() -> void:
	focus_changed.emit(_focus_row, _focus_col, get_focused_tile_id())
