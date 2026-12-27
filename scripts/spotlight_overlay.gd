class_name SpotlightOverlay
extends Control
## Non-blocking dimmed spotlight cutout overlay with pulsing glowing border and
## floating directional "Şimdi buna bas / Press this now" callout badge for interactive tutorials.

const DIM_COLOR := Color(0.035, 0.050, 0.068, 0.58)
const RING_BASE_COLOR := Color("#D4A148")
const RING_GLOW_COLOR := Color("#4CAF7D")
const CUTOUT_PADDING := 6.0

var _active: bool = false
var _target_global_rect: Rect2 = Rect2()
var _cta_text: String = ""
var _pulse_time: float = 0.0

var _callout_panel: PanelContainer
var _callout_label: Label


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(false)
	_build_callout_badge()
	ThemeManager.reduced_motion_changed.connect(_on_reduced_motion_changed)
	resized.connect(_on_resized)


func _build_callout_badge() -> void:
	_callout_panel = PanelContainer.new()
	_callout_panel.visible = false
	_callout_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#24303B")
	style.border_color = RING_BASE_COLOR
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	style.content_margin_left = 12.0
	style.content_margin_top = 6.0
	style.content_margin_right = 12.0
	style.content_margin_bottom = 6.0
	_callout_panel.add_theme_stylebox_override("panel", style)

	_callout_label = Label.new()
	_callout_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_callout_label.add_theme_font_size_override("font_size", 13)
	_callout_label.add_theme_color_override("font_color", Color("#F4EFE6"))
	_callout_panel.add_child(_callout_label)
	add_child(_callout_panel)


func set_spotlight(target_global_rect: Rect2, cta_text: String) -> void:
	if target_global_rect.size.x <= 1.0 or target_global_rect.size.y <= 1.0:
		clear_spotlight()
		return
	_active = true
	_target_global_rect = target_global_rect
	_cta_text = cta_text.strip_edges()
	visible = true
	set_process(not ThemeManager.is_reduced_motion())
	_update_callout_badge()
	queue_redraw()


func clear_spotlight() -> void:
	_active = false
	_target_global_rect = Rect2()
	_cta_text = ""
	if _callout_panel != null:
		_callout_panel.visible = false
	set_process(false)
	visible = false
	queue_redraw()


func _on_reduced_motion_changed(enabled: bool) -> void:
	if not _active:
		set_process(false)
		return
	set_process(not enabled)
	_update_callout_badge()
	queue_redraw()


func _on_resized() -> void:
	if _active:
		_update_callout_badge()
		queue_redraw()


func _process(delta: float) -> void:
	if not _active or ThemeManager.is_reduced_motion():
		set_process(false)
		return
	_pulse_time += delta * 3.8
	_update_callout_badge()
	queue_redraw()


func _get_local_cutout_rect() -> Rect2:
	var local_pos := _target_global_rect.position - global_position
	var rect := Rect2(local_pos, _target_global_rect.size).grow(CUTOUT_PADDING)
	var bounds := Rect2(Vector2.ZERO, size)
	return rect.intersection(bounds)


func _update_callout_badge() -> void:
	if _callout_panel == null or not _active:
		return
	var cutout := _get_local_cutout_rect()
	if cutout.size.x <= 1.0 or cutout.size.y <= 1.0:
		_callout_panel.visible = false
		return

	var place_above := cutout.position.y >= 48.0
	var arrow := "👇" if place_above else "👆"
	var label_body := _cta_text if not _cta_text.is_empty() else tr("TUTORIAL_PRESS_CTA_DEFAULT")
	_callout_label.text = "%s %s" % [arrow, label_body]
	_callout_panel.visible = true
	_callout_panel.reset_size()

	var badge_size := _callout_panel.get_combined_minimum_size()
	var bob := 0.0 if ThemeManager.is_reduced_motion() else sin(_pulse_time) * 3.0
	var target_x := cutout.position.x + (cutout.size.x - badge_size.x) * 0.5
	target_x = clampf(target_x, 8.0, maxf(size.x - badge_size.x - 8.0, 8.0))

	var target_y := 8.0
	if place_above:
		target_y = cutout.position.y - badge_size.y - 10.0 + bob
	else:
		target_y = cutout.end.y + 10.0 - bob
	target_y = clampf(target_y, 6.0, maxf(size.y - badge_size.y - 6.0, 6.0))

	_callout_panel.position = Vector2(target_x, target_y)


func _draw() -> void:
	if not _active:
		return
	var cutout := _get_local_cutout_rect()
	if cutout.size.x <= 1.0 or cutout.size.y <= 1.0:
		return

	var w := size.x
	var h := size.y

	# Draw 4 dimmed backdrop strips around the spotlight cutout so the target shines through.
	if cutout.position.y > 0.0:
		draw_rect(Rect2(0.0, 0.0, w, cutout.position.y), DIM_COLOR, true)
	if cutout.end.y < h:
		draw_rect(Rect2(0.0, cutout.end.y, w, h - cutout.end.y), DIM_COLOR, true)
	if cutout.position.x > 0.0:
		draw_rect(Rect2(0.0, cutout.position.y, cutout.position.x, cutout.size.y), DIM_COLOR, true)
	if cutout.end.x < w:
		draw_rect(Rect2(cutout.end.x, cutout.position.y, w - cutout.end.x, cutout.size.y), DIM_COLOR, true)

	if ThemeManager.is_reduced_motion():
		# Static, high-contrast crisp border ring without expanding/pulsing halo motion
		draw_rect(cutout.grow(2.0), ThemeManager.COLOR_TILE_IVORY, false, 1.5)
		draw_rect(cutout, RING_BASE_COLOR, false, 3.5)
		return

	# Animated pulsing halo + crisp ring around the target cutout
	var pulse := 0.5 + 0.5 * sin(_pulse_time)
	var halo_expand := 2.0 + pulse * 5.0
	var halo_color := Color(RING_BASE_COLOR.r, RING_BASE_COLOR.g, RING_BASE_COLOR.b, 0.28 + 0.25 * (1.0 - pulse))
	draw_rect(cutout.grow(halo_expand), halo_color, false, 4.0)

	var ring_color := RING_BASE_COLOR.lerp(RING_GLOW_COLOR, pulse * 0.45)
	draw_rect(cutout, ring_color, false, 3.0)
