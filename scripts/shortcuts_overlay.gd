extends Control
## Modal keyboard shortcuts reference toggled via `?` or the shortcuts toolbar button.

signal closed()

@onready var _backdrop: ColorRect = %Backdrop
@onready var _title_label: Label = %ShortcutsTitleLabel
@onready var _subtitle_label: Label = %ShortcutsSubtitleLabel
@onready var _close_button: Button = %CloseShortcutsButton
@onready var _list_vbox: VBoxContainer = %ShortcutsListVBox
@onready var _hints_toggle: CheckButton = %OverlayShowHintsToggle


func _ready() -> void:
	_subtitle_label.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_MUTED)
	_backdrop.gui_input.connect(_on_backdrop_gui_input)
	_close_button.pressed.connect(close_overlay)
	_hints_toggle.toggled.connect(func(enabled: bool) -> void:
		ShortcutManager.set_shortcut_hints_enabled(enabled)
	)
	I18nManager.locale_changed.connect(func(_locale: String) -> void: refresh_ui())
	ShortcutManager.shortcut_hints_changed.connect(func(_enabled: bool) -> void: refresh_ui())
	refresh_ui()


func open_overlay() -> void:
	refresh_ui()
	visible = true
	_close_button.grab_focus()


func close_overlay() -> void:
	if not visible:
		return
	visible = false
	closed.emit()


func toggle_overlay() -> void:
	if visible:
		close_overlay()
	else:
		open_overlay()


func refresh_ui() -> void:
	_title_label.text = tr("SHORTCUTS_OVERLAY_TITLE")
	_subtitle_label.text = tr("SHORTCUTS_OVERLAY_SUBTITLE")
	ShortcutManager.apply_shortcut_badge(_close_button, tr("ACTION_CLOSE"), "Esc")
	_hints_toggle.text = tr("SETTING_SHOW_SHORTCUT_HINTS")
	_hints_toggle.set_pressed_no_signal(ShortcutManager.is_shortcut_hints_enabled())

	for child in _list_vbox.get_children():
		_list_vbox.remove_child(child)
		child.queue_free()

	for entry in ShortcutManager.SHORTCUT_ENTRIES:
		_list_vbox.add_child(_build_shortcut_row(String(entry["keys"]), tr(String(entry["desc_key"]))))


func _on_backdrop_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		close_overlay()


func _build_shortcut_row(key_text: String, desc_text: String) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)

	var badge := PanelContainer.new()
	badge.custom_minimum_size = Vector2(132, 0)
	badge.add_theme_stylebox_override(
		"panel",
		ThemeManager.create_badge_stylebox(ThemeManager.COLOR_UI_BASE, ThemeManager.COLOR_FOCUS_RING)
	)

	var key_label := Label.new()
	key_label.text = key_text
	key_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	key_label.add_theme_font_size_override("font_size", 13)
	key_label.add_theme_color_override("font_color", ThemeManager.COLOR_TILE_IVORY)
	badge.add_child(key_label)
	row.add_child(badge)

	var desc_label := Label.new()
	desc_label.text = desc_text
	desc_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_label.add_theme_font_size_override("font_size", 13)
	desc_label.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_PRIMARY)
	row.add_child(desc_label)

	return row
