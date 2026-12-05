extends Control
## Opaque full-screen Hotseat Privacy Curtain overlay covering private tiles between
## human turns. Supports instant one-click reveal (when no PIN is set) or masked 4–6 digit
## PIN entry with friendly error feedback and gentle shake on wrong PIN.

signal unlock_requested(seat: String, pin: String)

const SEAT_LABEL_KEYS: Dictionary = {
	"south": "SEAT_SOUTH",
	"east": "SEAT_EAST",
	"north": "SEAT_NORTH",
	"west": "SEAT_WEST",
}

@onready var _curtain_card: PanelContainer = %CurtainCard
@onready var _shield_badge_panel: PanelContainer = %ShieldBadgePanel
@onready var _shield_badge_label: Label = %ShieldBadgeLabel
@onready var _pass_to_label: Label = %PassToLabel
@onready var _subtext_label: Label = %SubtextLabel
@onready var _pin_container: VBoxContainer = %PinContainer
@onready var _pin_input: LineEdit = %PinInput
@onready var _pin_error_label: Label = %PinErrorLabel
@onready var _unlock_button: Button = %UnlockButton

var _active_seat: String = "south"
var _player_name: String = ""
var _requires_pin: bool = false


func _ready() -> void:
	_apply_styles()
	_unlock_button.pressed.connect(_on_submit_unlock)
	_pin_input.text_submitted.connect(func(_text: String) -> void: _on_submit_unlock())
	_pin_input.text_changed.connect(func(_text: String) -> void:
		_pin_error_label.visible = false
	)
	I18nManager.locale_changed.connect(func(_locale: String) -> void:
		if visible:
			_refresh_texts()
	)


func _apply_styles() -> void:
	_shield_badge_panel.add_theme_stylebox_override(
		"panel",
		ThemeManager.create_badge_stylebox(ThemeManager.COLOR_PARTNER_BADGE, ThemeManager.COLOR_STATUS_OK)
	)
	_shield_badge_label.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_PRIMARY)
	_subtext_label.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_MUTED)
	_pin_error_label.add_theme_color_override("font_color", ThemeManager.COLOR_STATUS_DANGER)


func present_for_seat(seat: String, player_name: String, requires_pin: bool) -> void:
	var seat_changed := (seat != _active_seat or player_name != _player_name or requires_pin != _requires_pin or not visible)
	_active_seat = seat
	_player_name = player_name
	_requires_pin = requires_pin

	_refresh_texts()
	visible = true

	if seat_changed:
		_pin_input.text = ""
		_pin_error_label.visible = false
		_pin_error_label.text = ""
		if _requires_pin:
			_pin_input.grab_focus()
		else:
			_unlock_button.grab_focus()


func hide_curtain() -> void:
	visible = false
	_pin_input.text = ""
	_pin_error_label.visible = false
	_pin_error_label.text = ""


func show_pin_error(message: String) -> void:
	_pin_error_label.text = message
	_pin_error_label.visible = true
	_pin_input.select_all()
	_pin_input.grab_focus()
	_play_shake()


func _refresh_texts() -> void:
	var seat_label := tr(String(SEAT_LABEL_KEYS.get(_active_seat, _active_seat)))
	var shown_name := _player_name if not _player_name.is_empty() else seat_label
	_shield_badge_label.text = tr("HOTSEAT_CURTAIN_SHIELD")
	_pass_to_label.text = tr("HOTSEAT_CURTAIN_PASS_TO") % [shown_name, seat_label]
	_pin_container.visible = _requires_pin

	if _requires_pin:
		_subtext_label.text = tr("HOTSEAT_CURTAIN_SUBTEXT_PIN")
		_pin_input.placeholder_text = tr("HOTSEAT_CURTAIN_PIN_PLACEHOLDER")
		_unlock_button.text = tr("HOTSEAT_CURTAIN_UNLOCK_BTN")
	else:
		_subtext_label.text = tr("HOTSEAT_CURTAIN_SUBTEXT_READY")
		_unlock_button.text = tr("HOTSEAT_CURTAIN_READY_BTN")


func _on_submit_unlock() -> void:
	var pin_text := _pin_input.text.strip_edges() if _requires_pin else ""
	if _requires_pin and pin_text.is_empty():
		show_pin_error(tr("HOTSEAT_PIN_EMPTY"))
		return
	unlock_requested.emit(_active_seat, pin_text)


func _play_shake() -> void:
	var base_x := _curtain_card.position.x
	var tween := create_tween()
	tween.tween_property(_curtain_card, "position:x", base_x - 10.0, 0.04)
	tween.tween_property(_curtain_card, "position:x", base_x + 10.0, 0.04)
	tween.tween_property(_curtain_card, "position:x", base_x - 6.0, 0.04)
	tween.tween_property(_curtain_card, "position:x", base_x, 0.04)
