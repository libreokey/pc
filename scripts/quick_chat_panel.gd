extends PanelContainer
## Compact, non-intrusive Quick Chat (`Kalıp Sohbet`) preset picker with
## visual anti-spam cooldown bar and per-seat mute toggles (`quick_chat_panel.tscn`).

signal phrase_sent(phrase_id: String)
signal closed()

@onready var _chat_title_label: Label = %ChatTitleLabel
@onready var _cooldown_label: Label = %CooldownLabel
@onready var _toggle_expand_button: Button = %ToggleExpandButton
@onready var _cooldown_bar: ProgressBar = %CooldownBar
@onready var _body_vbox: VBoxContainer = %BodyVBox
@onready var _phrases_grid: GridContainer = %PhrasesGrid
@onready var _mute_heading_label: Label = %MuteHeadingLabel
@onready var _mute_buttons_row: HBoxContainer = %MuteButtonsRow

var _expanded: bool = false
var _phrase_buttons: Array[Button] = []
var _seat_names: Dictionary = {}
var _local_seat: String = "south"


func _ready() -> void:
	_cooldown_label.add_theme_color_override("font_color", ThemeManager.COLOR_STATUS_WARN)
	_mute_heading_label.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_MUTED)
	_toggle_expand_button.pressed.connect(_on_toggle_expand)

	OnlineClient.chat_cooldown_updated.connect(_on_chat_cooldown_updated)
	OnlineClient.mute_state_updated.connect(_on_mute_state_updated)
	I18nManager.locale_changed.connect(func(_loc: String) -> void:
		_refresh_texts()
		_rebuild_phrase_buttons()
		_rebuild_mute_buttons()
	)

	_expanded = visible
	_body_vbox.visible = true
	_refresh_texts()
	_rebuild_phrase_buttons()
	_rebuild_mute_buttons()
	_on_chat_cooldown_updated(
		OnlineClient.get_chat_cooldown_remaining_ms(),
		OnlineClient.get_chat_cooldown_total_ms()
	)


func configure_seats(local_seat: String, seat_display_names: Dictionary) -> void:
	_local_seat = local_seat.to_lower()
	_seat_names = seat_display_names.duplicate()
	_rebuild_mute_buttons()


func set_expanded(expanded: bool) -> void:
	var was_visible := visible
	_expanded = expanded
	_body_vbox.visible = true
	visible = expanded
	_refresh_texts()
	if was_visible and not expanded:
		closed.emit()


func toggle_panel() -> void:
	set_expanded(not visible)


func _on_toggle_expand() -> void:
	AudioManager.play_tile_select()
	set_expanded(false)


func _refresh_texts() -> void:
	_chat_title_label.text = tr("QUICK_CHAT_TITLE")
	_toggle_expand_button.text = tr("QUICK_CHAT_HIDE")
	_mute_heading_label.text = tr("QUICK_CHAT_MUTE_HEADING")


func _rebuild_phrase_buttons() -> void:
	for child in _phrases_grid.get_children():
		child.queue_free()
	_phrase_buttons.clear()

	var is_en := I18nManager.get_locale() == "en"
	var on_cooldown := OnlineClient.get_chat_cooldown_remaining_ms() > 0

	for entry in OnlineClient.get_quick_chat_phrases():
		if not (entry is Dictionary):
			continue
		var phrase_id := String(entry.get("id", ""))
		var label_text := String(entry.get("en", "") if is_en else entry.get("tr", ""))
		var btn := Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.text = label_text
		btn.disabled = on_cooldown
		btn.add_theme_font_size_override("font_size", 11)
		btn.pressed.connect(func() -> void:
			if OnlineClient.send_quick_chat(phrase_id):
				AudioManager.play_tile_select()
				phrase_sent.emit(phrase_id)
				set_expanded(false)
		)
		_phrases_grid.add_child(btn)
		_phrase_buttons.append(btn)


func _rebuild_mute_buttons() -> void:
	for child in _mute_buttons_row.get_children():
		child.queue_free()

	for seat_id in ["south", "east", "north", "west"]:
		if seat_id == _local_seat:
			continue
		var muted := OnlineClient.is_seat_muted(seat_id)
		var display_name := String(_seat_names.get(seat_id, seat_id.capitalize()))
		var btn := Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.toggle_mode = true
		btn.button_pressed = muted
		btn.add_theme_font_size_override("font_size", 11)
		btn.text = ("%s: %s" % [display_name, tr("QUICK_CHAT_MUTED_TAG")]) if muted else ("%s: %s" % [display_name, tr("QUICK_CHAT_MUTE_BTN")])
		btn.pressed.connect(func() -> void:
			AudioManager.play_tile_select()
			OnlineClient.set_seat_mute(seat_id, not OnlineClient.is_seat_muted(seat_id))
		)
		_mute_buttons_row.add_child(btn)


func _on_chat_cooldown_updated(remaining_ms: int, total_ms: int) -> void:
	var active := remaining_ms > 0
	_cooldown_bar.visible = active
	_cooldown_label.visible = active
	if active:
		_cooldown_bar.max_value = float(maxi(1, total_ms))
		_cooldown_bar.value = float(remaining_ms)
		_cooldown_label.text = "%.1fs" % (float(remaining_ms) / 1000.0)
	for btn in _phrase_buttons:
		if is_instance_valid(btn):
			btn.disabled = active


func _on_mute_state_updated(_table_id: String, _muted_seats: PackedStringArray) -> void:
	_rebuild_mute_buttons()
