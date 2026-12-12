extends Control
## Smooth, eye-friendly 2D Win & Tutorial Celebration overlay with procedural confetti
## & warm gold/ivory shimmer, CPUParticles2D sparkles, tweened banner card, winner portrait,
## finish-kind badges (`Çifte 2x`, `Okey Atarak 2x`, `Elden Bitme`, `4x`), and score deltas.
## Respects reduced-motion accessibility settings and dismisses cleanly on Esc / Space / click.

signal play_again_requested()
signal main_menu_requested()
signal next_tutorial_requested()
signal tutorial_menu_requested()
signal dismissed()

const SEAT_ORDER: PackedStringArray = ["south", "east", "north", "west"]
const SEAT_LABEL_KEYS: Dictionary = {
	"south": "SEAT_SOUTH",
	"east": "SEAT_EAST",
	"north": "SEAT_NORTH",
	"west": "SEAT_WEST",
}

const CONFETTI_COLORS: Array[Color] = [
	Color("#D4A148"), # Warm Gold
	Color("#F4EFE6"), # Warm Ivory
	Color("#4CAF7D"), # Felt Emerald
	Color("#C94A4A"), # Softened Crimson
	Color("#5FA8D3"), # Aegean Sky
]

@onready var _backdrop_shade: ColorRect = %BackdropShade
@onready var _confetti_layer: Control = %ConfettiLayer
@onready var _sparkle_particles: CPUParticles2D = %SparkleParticles
@onready var _banner_card: PanelContainer = %BannerCard
@onready var _winner_portrait_frame: PanelContainer = %WinnerPortraitFrame
@onready var _winner_portrait_texture: TextureRect = %WinnerPortraitTexture
@onready var _title_label: Label = %CelebTitleLabel
@onready var _subtitle_label: Label = %CelebSubtitleLabel
@onready var _finish_badges_flow: HFlowContainer = %FinishBadgesFlow
@onready var _score_section_panel: PanelContainer = %ScoreSectionPanel
@onready var _score_header_label: Label = %ScoreHeaderLabel
@onready var _score_rows_vbox: VBoxContainer = %ScoreRowsVBox
@onready var _tutorial_summary_label: Label = %TutorialSummaryLabel
@onready var _primary_button: Button = %PrimaryActionButton
@onready var _secondary_button: Button = %SecondaryActionButton
@onready var _tertiary_button: Button = %TertiaryActionButton
@onready var _dismiss_hint_label: Label = %DismissHintLabel

var _mode: String = "round" # "round" or "tutorial"
var _is_online_round: bool = false
var _last_round_payload: Dictionary = {}
var _last_tutorial_payload: Dictionary = {}
var _confetti_items: Array[Dictionary] = []
var _anim_time: float = 0.0
var _anim_active: bool = false
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	_apply_static_styles()
	_confetti_layer.draw.connect(_on_confetti_draw)
	_backdrop_shade.gui_input.connect(_on_backdrop_gui_input)
	_primary_button.pressed.connect(_on_primary_pressed)
	_secondary_button.pressed.connect(_on_secondary_pressed)
	_tertiary_button.pressed.connect(_on_tertiary_pressed)

	I18nManager.locale_changed.connect(func(_locale: String) -> void:
		if visible:
			_refresh_current_view()
	)
	ThemeManager.reduced_motion_changed.connect(func(enabled: bool) -> void:
		if enabled:
			_stop_particles()
	)
	set_process(false)


func _apply_static_styles() -> void:
	_apply_banner_card_border(ThemeManager.COLOR_UI_BORDER)

	_score_section_panel.add_theme_stylebox_override(
		"panel",
		ThemeManager.create_badge_stylebox(ThemeManager.COLOR_UI_BASE, ThemeManager.COLOR_UI_BORDER)
	)
	_title_label.add_theme_color_override("font_color", ThemeManager.COLOR_TILE_IVORY)
	_subtitle_label.add_theme_color_override("font_color", ThemeManager.COLOR_STATUS_OK)
	_score_header_label.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_MUTED)
	_tutorial_summary_label.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_PRIMARY)
	_dismiss_hint_label.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_MUTED)


func _apply_banner_card_border(border_color: Color) -> void:
	var card_style := StyleBoxFlat.new()
	card_style.bg_color = ThemeManager.COLOR_UI_PANEL
	card_style.border_color = border_color
	card_style.set_border_width_all(2)
	card_style.set_corner_radius_all(14)
	card_style.content_margin_left = 22.0
	card_style.content_margin_top = 20.0
	card_style.content_margin_right = 22.0
	card_style.content_margin_bottom = 18.0
	_banner_card.add_theme_stylebox_override("panel", card_style)


## Returns true if the local viewer (or their team in 2v2 Partnership, or a human in Hotseat) won the round.
func did_viewer_win(snapshot: Dictionary) -> bool:
	var outcome_root: Variant = snapshot.get("outcome", null)
	if not (outcome_root is Dictionary):
		return false
	var inner: Variant = outcome_root.get("outcome", null)
	if not (inner is Dictionary):
		return false
	var kind := String(inner.get("outcome", "")).to_lower()
	if kind != "won" and kind != "win":
		return false

	var winner_seat := String(inner.get("winner", "")).to_lower()
	if winner_seat.is_empty():
		return false

	var play_mode := String(snapshot.get("play_mode", "solo")).to_lower()
	var seats_list: Array = snapshot.get("seats", [])
	var seat_map: Dictionary = {}
	for entry in seats_list:
		if entry is Dictionary:
			seat_map[String(entry.get("seat", "")).to_lower()] = entry

	if bool(snapshot.get("is_hotseat", false)):
		var winner_entry: Dictionary = seat_map.get(winner_seat, {})
		if bool(winner_entry.get("is_human", false)):
			return true
		if play_mode == "partnership":
			var partner_seat := _partner_seat(winner_seat)
			var partner_entry: Dictionary = seat_map.get(partner_seat, {})
			return bool(partner_entry.get("is_human", false))
		return false

	var viewer_val: Variant = snapshot.get("viewer_seat", null)
	var viewer_seat := String(viewer_val).to_lower() if viewer_val != null else ""
	if viewer_seat.is_empty():
		viewer_seat = "south"

	if play_mode == "partnership":
		return winner_seat == viewer_seat or winner_seat == _partner_seat(viewer_seat)
	return winner_seat == viewer_seat


func _partner_seat(seat: String) -> String:
	match seat.to_lower():
		"south":
			return "north"
		"north":
			return "south"
		"east":
			return "west"
		"west":
			return "east"
		_:
			return ""


## Presents the outcome overlay for a completed Klasik or 101 Okey round.
func present_round_outcome(snapshot: Dictionary, seat_portraits: Dictionary, is_online: bool = false) -> void:
	_mode = "round"
	_is_online_round = is_online
	_last_round_payload = {
		"snapshot": snapshot.duplicate(true),
		"seat_portraits": seat_portraits.duplicate(true),
		"is_online": is_online,
	}
	_populate_round_view(snapshot, seat_portraits, is_online)
	_show_animated(did_viewer_win(snapshot))


## Presents the celebration overlay for a completed interactive tutorial scenario.
func present_tutorial_complete(
	title_tr: String,
	title_en: String,
	summary_tr: String,
	summary_en: String,
	mistakes: int,
	hints_used: int,
	has_next_tutorial: bool,
	portrait_id: String
) -> void:
	_mode = "tutorial"
	_is_online_round = false
	_last_tutorial_payload = {
		"title_tr": title_tr,
		"title_en": title_en,
		"summary_tr": summary_tr,
		"summary_en": summary_en,
		"mistakes": mistakes,
		"hints_used": hints_used,
		"has_next_tutorial": has_next_tutorial,
		"portrait_id": portrait_id,
	}
	_populate_tutorial_view(_last_tutorial_payload)
	_show_animated(true)


func dismiss_celebration() -> void:
	if not visible:
		return
	_stop_particles()
	visible = false
	dismissed.emit()


func hide_silent() -> void:
	_stop_particles()
	visible = false


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey:
		var key_event := event as InputEventKey
		if key_event.pressed and not key_event.echo:
			if key_event.keycode == KEY_ESCAPE or key_event.keycode == KEY_SPACE:
				dismiss_celebration()
				get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not _anim_active:
		return
	_anim_time += delta
	var view_size := _confetti_layer.size
	if view_size.x <= 1.0 or view_size.y <= 1.0:
		view_size = get_viewport_rect().size

	var alive_count := 0
	for item in _confetti_items:
		item["y"] = float(item["y"]) + float(item["vy"]) * delta
		item["x"] = float(item["x"]) + float(item["vx"]) * delta + sin(_anim_time * float(item["sway_freq"]) + float(item["phase"])) * float(item["sway_amp"]) * delta
		item["rot"] = float(item["rot"]) + float(item["vrot"]) * delta
		item["life"] = float(item["life"]) - delta
		if float(item["life"]) > 0.0 and float(item["y"]) < view_size.y + 40.0:
			alive_count += 1

	_confetti_layer.queue_redraw()
	if alive_count == 0 and _anim_time > 3.6:
		_anim_active = false
		set_process(false)


func _on_confetti_draw() -> void:
	if not visible or not _anim_active or ThemeManager.is_reduced_motion():
		return

	# Subtle warm gold shimmer halo behind the banner card
	var center := _confetti_layer.size * 0.5
	var shimmer := 0.5 + 0.5 * sin(_anim_time * 3.0)
	var halo_alpha := clampf((1.0 - _anim_time * 0.12) * (0.10 + 0.06 * shimmer), 0.03, 0.18)
	_confetti_layer.draw_circle(center, 270.0 + shimmer * 16.0, Color(0.831, 0.631, 0.282, halo_alpha))
	_confetti_layer.draw_circle(center, 195.0, Color(0.957, 0.937, 0.902, halo_alpha * 0.7))

	# Falling warm gold/ivory/emerald/crimson confetti ribbons
	for item in _confetti_items:
		var life := float(item["life"])
		if life <= 0.0:
			continue
		var alpha := clampf(life / 0.8, 0.0, 0.92)
		var col: Color = item["color"]
		col.a = alpha
		var pos := Vector2(float(item["x"]), float(item["y"]))
		var w := float(item["w"])
		var h := float(item["h"]) * maxf(0.25, absf(cos(float(item["rot"]))))
		var rect := Rect2(pos - Vector2(w * 0.5, h * 0.5), Vector2(w, h))
		_confetti_layer.draw_rect(rect, col, true)


func _show_animated(celebrate_particles: bool) -> void:
	visible = true
	var reduced := ThemeManager.is_reduced_motion()
	_banner_card.pivot_offset = _banner_card.size * 0.5

	if reduced:
		_stop_particles()
		_banner_card.scale = Vector2.ONE
		_banner_card.modulate = Color(1, 1, 1, 1)
	else:
		_banner_card.scale = Vector2(0.88, 0.88)
		_banner_card.modulate = Color(1, 1, 1, 0)
		var tween := create_tween()
		tween.set_parallel(true)
		tween.tween_property(_banner_card, "scale", Vector2.ONE, 0.34).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.tween_property(_banner_card, "modulate:a", 1.0, 0.24).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		if celebrate_particles:
			_spawn_confetti_burst()
		else:
			_stop_particles()

	_primary_button.grab_focus()


func _spawn_confetti_burst() -> void:
	_confetti_items.clear()
	_anim_time = 0.0
	var view_size := get_viewport_rect().size
	if view_size.x <= 1.0:
		view_size = Vector2(1280, 720)

	for _i in range(64):
		_confetti_items.append({
			"x": _rng.randf_range(view_size.x * 0.08, view_size.x * 0.92),
			"y": _rng.randf_range(-120.0, view_size.y * 0.22),
			"vx": _rng.randf_range(-42.0, 42.0),
			"vy": _rng.randf_range(85.0, 195.0),
			"sway_freq": _rng.randf_range(2.2, 5.2),
			"sway_amp": _rng.randf_range(24.0, 60.0),
			"phase": _rng.randf_range(0.0, TAU),
			"rot": _rng.randf_range(0.0, TAU),
			"vrot": _rng.randf_range(3.0, 8.0),
			"w": _rng.randf_range(7.0, 12.0),
			"h": _rng.randf_range(4.0, 8.0),
			"life": _rng.randf_range(2.6, 4.4),
			"color": CONFETTI_COLORS[_rng.randi_range(0, CONFETTI_COLORS.size() - 1)],
		})

	_sparkle_particles.position = Vector2(view_size.x * 0.5, view_size.y * 0.24)
	_sparkle_particles.emitting = false
	_sparkle_particles.restart()
	_sparkle_particles.emitting = true

	_anim_active = true
	set_process(true)
	_confetti_layer.queue_redraw()


func _stop_particles() -> void:
	_anim_active = false
	_confetti_items.clear()
	if _sparkle_particles != null:
		_sparkle_particles.emitting = false
	set_process(false)
	if _confetti_layer != null:
		_confetti_layer.queue_redraw()


func _refresh_current_view() -> void:
	if _mode == "tutorial" and not _last_tutorial_payload.is_empty():
		_populate_tutorial_view(_last_tutorial_payload)
	elif not _last_round_payload.is_empty():
		_populate_round_view(
			_last_round_payload.get("snapshot", {}),
			_last_round_payload.get("seat_portraits", {}),
			bool(_last_round_payload.get("is_online", false))
		)


func _populate_round_view(snapshot: Dictionary, seat_portraits: Dictionary, is_online: bool = false) -> void:
	_clear_children(_finish_badges_flow)
	_clear_children(_score_rows_vbox)
	_tutorial_summary_label.visible = false
	_score_section_panel.visible = true

	var variant_id := String(snapshot.get("variant_id", "classic"))
	var play_mode := String(snapshot.get("play_mode", "solo"))
	var outcome_root: Variant = snapshot.get("outcome", null)
	var seats_list: Array = snapshot.get("seats", [])
	var seat_map: Dictionary = {}
	for entry in seats_list:
		if entry is Dictionary:
			seat_map[String(entry.get("seat", ""))] = entry

	var is_win := false
	var winner_seat := "south"
	var inner: Dictionary = {}
	if outcome_root is Dictionary and outcome_root.get("outcome", null) is Dictionary:
		inner = outcome_root["outcome"]
		var kind := String(inner.get("outcome", ""))
		if kind == "won" or kind == "win":
			is_win = true
			winner_seat = String(inner.get("winner", "south"))

	var viewer_won := did_viewer_win(snapshot)
	var winner_portrait_id := String(seat_portraits.get(winner_seat, PortraitCatalog.get_player_portrait_id()))
	PortraitCatalog.style_portrait_frame(
		_winner_portrait_frame,
		_winner_portrait_texture,
		winner_portrait_id,
		68,
		viewer_won,
		ThemeManager.COLOR_STATUS_WARN if viewer_won else ThemeManager.COLOR_UI_BORDER
	)

	if is_win:
		var winner_entry: Dictionary = seat_map.get(winner_seat, {})
		var seat_label := tr(String(SEAT_LABEL_KEYS.get(winner_seat, winner_seat)))
		var display_name := String(winner_entry.get("display_name", "")).strip_edges()
		if display_name.is_empty():
			display_name = seat_label
		if viewer_won:
			_apply_banner_card_border(ThemeManager.COLOR_STATUS_WARN)
			_title_label.text = tr("WIN_CELEB_TITLE_WIN")
			_title_label.add_theme_color_override("font_color", ThemeManager.COLOR_STATUS_WARN)
			_subtitle_label.add_theme_color_override("font_color", ThemeManager.COLOR_STATUS_OK)
		else:
			_apply_banner_card_border(ThemeManager.COLOR_UI_BORDER)
			_title_label.text = tr("WIN_CELEB_TITLE_LOSS")
			_title_label.add_theme_color_override("font_color", ThemeManager.COLOR_STATUS_DANGER)
			_subtitle_label.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_MUTED)
		_subtitle_label.text = tr("WIN_CELEB_SUBTITLE_WIN") % [display_name, seat_label]
		_add_finish_badges(variant_id, outcome_root as Dictionary, inner)
	else:
		_apply_banner_card_border(ThemeManager.COLOR_UI_BORDER)
		_title_label.text = tr("WIN_CELEB_TITLE_DRAW")
		_title_label.add_theme_color_override("font_color", ThemeManager.COLOR_TILE_IVORY)
		_subtitle_label.text = tr("WIN_CELEB_SUBTITLE_DRAW")
		_subtitle_label.add_theme_color_override("font_color", ThemeManager.COLOR_TEXT_MUTED)

	_score_header_label.text = tr("WIN_CELEB_SCORE_HEADER")
	_populate_score_deltas(snapshot, seat_map, seat_portraits, play_mode, winner_seat if is_win else "")

	if is_online:
		_primary_button.visible = true
		_primary_button.text = tr("ONLINE_CONTINUE_LOBBY")
		_secondary_button.visible = false
	else:
		_primary_button.visible = true
		_primary_button.text = tr("WIN_CELEB_PLAY_AGAIN")
		_secondary_button.visible = true
		_secondary_button.text = tr("WIN_CELEB_MAIN_MENU")
	_tertiary_button.visible = true
	_tertiary_button.text = tr("WIN_CELEB_INSPECT_TABLE")
	_dismiss_hint_label.text = tr("WIN_CELEB_DISMISS_HINT")


func _add_finish_badges(variant_id: String, outcome_root: Dictionary, inner: Dictionary) -> void:
	if variant_id == "okey101":
		var fk := String(inner.get("finish_kind", "normal"))
		match fk:
			"elden_okey_discard":
				_add_badge(tr("WIN_BADGE_ELDEN_OKEY_4X"), ThemeManager.COLOR_STATUS_WARN)
			"elden":
				_add_badge(tr("WIN_BADGE_ELDEN_2X"), ThemeManager.COLOR_STATUS_WARN)
			"okey_discard":
				_add_badge(tr("WIN_BADGE_OKEY_DISCARD_2X"), ThemeManager.COLOR_STATUS_WARN)
			_:
				_add_badge(tr("WIN_BADGE_STANDARD"), ThemeManager.COLOR_STATUS_OK)
		if bool(inner.get("winner_opened_with_pairs", false)):
			_add_badge(tr("WIN_BADGE_PAIRS_OPEN"), ThemeManager.COLOR_FOCUS_RING)
	else:
		var fk := String(inner.get("finish_kind", "standard"))
		var discarded_okey := bool(inner.get("discarded_okey", false))
		if fk == "pairs" and discarded_okey:
			_add_badge(tr("WIN_BADGE_CIFTE_OKEY_4X"), ThemeManager.COLOR_STATUS_WARN)
		elif fk == "pairs":
			_add_badge(tr("WIN_BADGE_CIFTE_2X"), ThemeManager.COLOR_STATUS_WARN)
		elif discarded_okey:
			_add_badge(tr("WIN_BADGE_OKEY_DISCARD_2X"), ThemeManager.COLOR_STATUS_WARN)
		else:
			_add_badge(tr("WIN_BADGE_STANDARD"), ThemeManager.COLOR_STATUS_OK)

		if outcome_root.get("indicator_declared_by", null) != null:
			_add_badge(tr("WIN_BADGE_INDICATOR_BONUS"), ThemeManager.COLOR_FOCUS_RING)


func _populate_score_deltas(
	snapshot: Dictionary,
	seat_map: Dictionary,
	seat_portraits: Dictionary,
	play_mode: String,
	winner_seat: String
) -> void:
	var outcome_root: Dictionary = snapshot.get("outcome", {}) if snapshot.get("outcome", null) is Dictionary else {}
	var deltas_obj: Variant = outcome_root.get("score_deltas", outcome_root.get("deltas", null))
	var deltas_dict: Dictionary = deltas_obj if deltas_obj is Dictionary else {}
	var variant_id := String(snapshot.get("variant_id", "classic"))

	if play_mode == "partnership":
		var team_scores: Dictionary = snapshot.get("team_scores", {}) if snapshot.get("team_scores", null) is Dictionary else {}
		var team_a_delta := int(deltas_dict.get("team_a", 0))
		var team_b_delta := int(deltas_dict.get("team_b", 0))
		var winner_team_a := (winner_seat == "south" or winner_seat == "north")
		_score_rows_vbox.add_child(_build_score_row(
			tr("BADGE_TEAM_A"),
			String(seat_portraits.get("south", PortraitCatalog.DEFAULT_PORTRAIT_ID)),
			team_a_delta,
			int(team_scores.get("team_a", 0)),
			not winner_seat.is_empty() and winner_team_a,
			variant_id
		))
		_score_rows_vbox.add_child(_build_score_row(
			tr("BADGE_TEAM_B"),
			String(seat_portraits.get("east", PortraitCatalog.DEFAULT_PORTRAIT_ID)),
			team_b_delta,
			int(team_scores.get("team_b", 0)),
			not winner_seat.is_empty() and not winner_team_a,
			variant_id
		))
		return

	var seat_deltas: Array = []
	if deltas_dict.has("deltas") and deltas_dict["deltas"] is Array:
		seat_deltas = deltas_dict["deltas"]
	elif deltas_dict.has("seats") and deltas_dict["seats"] is Array:
		seat_deltas = deltas_dict["seats"]

	for idx in range(SEAT_ORDER.size()):
		var seat_key := SEAT_ORDER[idx]
		var entry: Dictionary = seat_map.get(seat_key, {})
		var seat_label := tr(String(SEAT_LABEL_KEYS.get(seat_key, seat_key)))
		var display_name := String(entry.get("display_name", "")).strip_edges()
		var row_name := ("%s (%s)" % [display_name, seat_label]) if (not display_name.is_empty() and display_name != seat_label) else seat_label
		var delta_val := int(seat_deltas[idx]) if idx < seat_deltas.size() else 0
		var total_score := int(entry.get("score", 0))
		var pid := String(seat_portraits.get(seat_key, PortraitCatalog.DEFAULT_PORTRAIT_ID))
		_score_rows_vbox.add_child(_build_score_row(
			row_name,
			pid,
			delta_val,
			total_score,
			seat_key == winner_seat,
			variant_id
		))


func _build_score_row(
	label_text: String,
	portrait_id: String,
	delta_val: int,
	total_score: int,
	is_winner: bool,
	variant_id: String
) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)

	var frame := PanelContainer.new()
	var tex := TextureRect.new()
	frame.add_child(tex)
	PortraitCatalog.style_portrait_frame(frame, tex, portrait_id, 28, is_winner)
	row.add_child(frame)

	var name_lbl := Label.new()
	name_lbl.text = ("★ " + label_text) if is_winner else label_text
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_lbl.add_theme_font_size_override("font_size", 14)
	name_lbl.add_theme_color_override(
		"font_color",
		ThemeManager.COLOR_STATUS_WARN if is_winner else ThemeManager.COLOR_TEXT_PRIMARY
	)
	row.add_child(name_lbl)

	var delta_lbl := Label.new()
	var sign_prefix := "+" if delta_val > 0 else ""
	delta_lbl.text = "%s%d" % [sign_prefix, delta_val]
	delta_lbl.add_theme_font_size_override("font_size", 14)
	# In 101 Okey negative delta is good (winning = -101/-202/-404); in Classic 0 is winner, negative is penalty.
	var delta_color := ThemeManager.COLOR_TEXT_MUTED
	if variant_id == "okey101":
		if delta_val < 0:
			delta_color = ThemeManager.COLOR_STATUS_OK
		elif delta_val > 0:
			delta_color = ThemeManager.COLOR_STATUS_DANGER
	else:
		if delta_val < 0:
			delta_color = ThemeManager.COLOR_STATUS_DANGER
		elif is_winner:
			delta_color = ThemeManager.COLOR_STATUS_OK
	delta_lbl.add_theme_color_override("font_color", delta_color)
	row.add_child(delta_lbl)

	var total_lbl := Label.new()
	total_lbl.text = "%s: %d" % [tr("SCORE_LABEL"), total_score]
	total_lbl.custom_minimum_size = Vector2(92, 0)
	total_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	total_lbl.add_theme_font_size_override("font_size", 13)
	total_lbl.add_theme_color_override("font_color", ThemeManager.COLOR_TILE_IVORY)
	row.add_child(total_lbl)

	return row


func _populate_tutorial_view(payload: Dictionary) -> void:
	_clear_children(_finish_badges_flow)
	_clear_children(_score_rows_vbox)
	_score_section_panel.visible = false
	_tutorial_summary_label.visible = true

	var is_tr := I18nManager.get_locale() == "tr"
	var scenario_title := String(payload.get("title_tr", "")) if is_tr else String(payload.get("title_en", ""))
	var summary := String(payload.get("summary_tr", "")) if is_tr else String(payload.get("summary_en", ""))
	var mistakes := int(payload.get("mistakes", 0))
	var hints_used := int(payload.get("hints_used", 0))
	var has_next := bool(payload.get("has_next_tutorial", false))
	var portrait_id := String(payload.get("portrait_id", PortraitCatalog.get_player_portrait_id()))

	PortraitCatalog.style_portrait_frame(
		_winner_portrait_frame,
		_winner_portrait_texture,
		portrait_id,
		68,
		true,
		ThemeManager.COLOR_STATUS_OK
	)

	_apply_banner_card_border(ThemeManager.COLOR_STATUS_WARN)
	_title_label.text = tr("WIN_CELEB_TITLE_TUTORIAL")
	_title_label.add_theme_color_override("font_color", ThemeManager.COLOR_STATUS_OK)
	_subtitle_label.text = scenario_title
	_subtitle_label.add_theme_color_override("font_color", ThemeManager.COLOR_TILE_IVORY)

	_add_badge(tr("WIN_BADGE_TUTORIAL_DONE"), ThemeManager.COLOR_STATUS_WARN)
	_add_badge(tr("TUTORIAL_STATS_FORMAT") % [mistakes, hints_used], ThemeManager.COLOR_FOCUS_RING)

	_tutorial_summary_label.text = summary

	_primary_button.visible = has_next
	_primary_button.text = tr("TUTORIAL_COMPLETE_NEXT")
	_secondary_button.visible = true
	_secondary_button.text = tr("ACTION_REPLAY")
	_tertiary_button.visible = true
	_tertiary_button.text = tr("TUTORIAL_COMPLETE_MENU")
	_dismiss_hint_label.text = tr("WIN_CELEB_DISMISS_HINT")


func _add_badge(text: String, accent_color: Color) -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override(
		"panel",
		ThemeManager.create_badge_stylebox(ThemeManager.COLOR_UI_BASE, accent_color)
	)
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", accent_color)
	panel.add_child(lbl)
	_finish_badges_flow.add_child(panel)


func _on_backdrop_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		dismiss_celebration()


func _on_primary_pressed() -> void:
	AudioManager.play_tile_select()
	hide_silent()
	if _mode == "tutorial":
		next_tutorial_requested.emit()
	elif _is_online_round:
		main_menu_requested.emit()
	else:
		play_again_requested.emit()


func _on_secondary_pressed() -> void:
	AudioManager.play_tile_select()
	hide_silent()
	if _mode == "tutorial":
		play_again_requested.emit()
	else:
		main_menu_requested.emit()


func _on_tertiary_pressed() -> void:
	AudioManager.play_tile_select()
	if _mode == "tutorial":
		hide_silent()
		tutorial_menu_requested.emit()
	else:
		dismiss_celebration()


func _clear_children(container: Node) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()
