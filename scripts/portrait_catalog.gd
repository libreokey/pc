class_name PortraitCatalog
extends RefCounted
## Built-in CC0 SVG portrait catalog (8 avatars), player portrait persistence in
## `user://settings.cfg`, deterministic seat assignment for AI/Hotseat tables,
## and safe SVG texture loading for both editor and exported builds.

const SETTINGS_PATH := "user://settings.cfg"
const SECTION_PROFILE := "profile"
const KEY_PLAYER_PORTRAIT := "portrait_id"

const DEFAULT_PORTRAIT_ID := "portrait_01"
const SEATS_ORDER: PackedStringArray = ["south", "east", "north", "west"]

const PORTRAITS: Array[Dictionary] = [
	{
		"id": "portrait_01",
		"name_key": "PORTRAIT_01_NAME",
		"path": "res://assets/portraits/portrait_01.svg",
		"accent": Color("#2F6FA8"),
	},
	{
		"id": "portrait_02",
		"name_key": "PORTRAIT_02_NAME",
		"path": "res://assets/portraits/portrait_02.svg",
		"accent": Color("#C94A4A"),
	},
	{
		"id": "portrait_03",
		"name_key": "PORTRAIT_03_NAME",
		"path": "res://assets/portraits/portrait_03.svg",
		"accent": Color("#C68B2C"),
	},
	{
		"id": "portrait_04",
		"name_key": "PORTRAIT_04_NAME",
		"path": "res://assets/portraits/portrait_04.svg",
		"accent": Color("#4CAF7D"),
	},
	{
		"id": "portrait_05",
		"name_key": "PORTRAIT_05_NAME",
		"path": "res://assets/portraits/portrait_05.svg",
		"accent": Color("#5FA8D3"),
	},
	{
		"id": "portrait_06",
		"name_key": "PORTRAIT_06_NAME",
		"path": "res://assets/portraits/portrait_06.svg",
		"accent": Color("#D4845A"),
	},
	{
		"id": "portrait_07",
		"name_key": "PORTRAIT_07_NAME",
		"path": "res://assets/portraits/portrait_07.svg",
		"accent": Color("#9BA9B8"),
	},
	{
		"id": "portrait_08",
		"name_key": "PORTRAIT_08_NAME",
		"path": "res://assets/portraits/portrait_08.svg",
		"accent": Color("#D4A148"),
	},
]

static var _texture_cache: Dictionary = {}


static func get_all_portraits() -> Array[Dictionary]:
	return PORTRAITS


static func get_portrait_ids() -> PackedStringArray:
	var ids: PackedStringArray = []
	for entry in PORTRAITS:
		ids.append(String(entry["id"]))
	return ids


static func normalize_portrait_id(portrait_id: String) -> String:
	var clean := portrait_id.strip_edges().to_lower()
	for entry in PORTRAITS:
		if String(entry["id"]) == clean:
			return clean
	return DEFAULT_PORTRAIT_ID


static func get_portrait_entry(portrait_id: String) -> Dictionary:
	var clean := normalize_portrait_id(portrait_id)
	for entry in PORTRAITS:
		if String(entry["id"]) == clean:
			return entry
	return PORTRAITS[0]


static func get_portrait_name(portrait_id: String) -> String:
	var entry := get_portrait_entry(portrait_id)
	return TranslationServer.translate(String(entry["name_key"]))


static func get_portrait_accent(portrait_id: String) -> Color:
	var entry := get_portrait_entry(portrait_id)
	return entry.get("accent", ThemeManager.COLOR_FOCUS_RING) as Color


static func get_next_portrait_id(current_id: String, step: int = 1) -> String:
	var ids := get_portrait_ids()
	if ids.is_empty():
		return DEFAULT_PORTRAIT_ID
	var idx := ids.find(normalize_portrait_id(current_id))
	if idx < 0:
		idx = 0
	return ids[posmod(idx + step, ids.size())]


static func get_player_portrait_id() -> String:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		var saved := String(cfg.get_value(SECTION_PROFILE, KEY_PLAYER_PORTRAIT, DEFAULT_PORTRAIT_ID))
		return normalize_portrait_id(saved)
	return DEFAULT_PORTRAIT_ID


static func set_player_portrait_id(portrait_id: String) -> String:
	var clean := normalize_portrait_id(portrait_id)
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	cfg.set_value(SECTION_PROFILE, KEY_PLAYER_PORTRAIT, clean)
	cfg.save(SETTINGS_PATH)
	return clean


## Deterministically assigns 4 distinct portraits to `south`, `east`, `north`, and `west`.
## Respects any explicit per-seat overrides (e.g. chosen in Hotseat Setup) and keeps
## the player's saved portrait on `south` unless overridden.
static func assign_seat_portraits(
	preferred_south_id: String = "",
	seat_overrides: Dictionary = {},
	seed_offset: int = 0
) -> Dictionary:
	var ids := get_portrait_ids()
	var assigned: Dictionary = {}
	var used: Dictionary = {}

	# First apply explicit overrides cleanly (avoiding duplicates if possible).
	for seat_key in SEATS_ORDER:
		if seat_overrides.has(seat_key):
			var raw_override := String(seat_overrides[seat_key]).strip_edges()
			if not raw_override.is_empty():
				var clean := normalize_portrait_id(raw_override)
				assigned[seat_key] = clean
				used[clean] = true

	# Ensure South defaults to the player's chosen portrait if not overridden.
	if not assigned.has("south"):
		var south_id := normalize_portrait_id(
			preferred_south_id if not preferred_south_id.is_empty() else get_player_portrait_id()
		)
		assigned["south"] = south_id
		used[south_id] = true

	# Deterministically pick distinct portraits for remaining seats.
	var base_idx := ids.find(String(assigned["south"]))
	if base_idx < 0:
		base_idx = 0
	var cursor := posmod(base_idx + 1 + abs(seed_offset) % maxi(ids.size() - 1, 1), ids.size())

	for seat_key in SEATS_ORDER:
		if assigned.has(seat_key):
			continue
		var picked := DEFAULT_PORTRAIT_ID
		for tries in range(ids.size()):
			var candidate := ids[posmod(cursor + tries, ids.size())]
			if not used.has(candidate):
				picked = candidate
				cursor = posmod(cursor + tries + 1, ids.size())
				break
		assigned[seat_key] = picked
		used[picked] = true

	return assigned


## Loads a portrait SVG as a Texture2D with caching and runtime fallback for raw SVG files.
static func get_portrait_texture(portrait_id: String) -> Texture2D:
	var clean := normalize_portrait_id(portrait_id)
	if _texture_cache.has(clean):
		return _texture_cache[clean] as Texture2D

	var entry := get_portrait_entry(clean)
	var path := String(entry["path"])
	var tex: Texture2D = null

	if ResourceLoader.exists(path):
		var loaded: Resource = ResourceLoader.load(path)
		if loaded is Texture2D:
			tex = loaded

	if tex == null and FileAccess.file_exists(path):
		var raw_bytes := FileAccess.get_file_as_bytes(path)
		if not raw_bytes.is_empty():
			var img := Image.new()
			if img.load_svg_from_buffer(raw_bytes, 2.0) == OK:
				tex = ImageTexture.create_from_image(img)

	if tex != null:
		_texture_cache[clean] = tex
	return tex


## Configures an existing PanelContainer + TextureRect pair as a circular/framed seat portrait.
static func style_portrait_frame(
	frame_panel: PanelContainer,
	texture_rect: TextureRect,
	portrait_id: String,
	size_px: int = 44,
	is_active_turn: bool = false,
	ring_override: Color = Color(0, 0, 0, 0)
) -> void:
	if frame_panel == null or texture_rect == null:
		return
	var accent := ring_override if ring_override.a > 0.01 else get_portrait_accent(portrait_id)
	var border_color := ThemeManager.COLOR_STATUS_WARN if is_active_turn else accent
	var style := StyleBoxFlat.new()
	style.bg_color = ThemeManager.COLOR_UI_BASE
	style.border_color = border_color
	style.set_border_width_all(3 if is_active_turn else 2)
	var radius := int(ceil(float(size_px) * 0.5))
	style.set_corner_radius_all(radius)
	style.content_margin_left = 2.0
	style.content_margin_top = 2.0
	style.content_margin_right = 2.0
	style.content_margin_bottom = 2.0
	frame_panel.add_theme_stylebox_override("panel", style)
	frame_panel.custom_minimum_size = Vector2(size_px + 4, size_px + 4)

	texture_rect.texture = get_portrait_texture(portrait_id)
	texture_rect.custom_minimum_size = Vector2(size_px, size_px)
	texture_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	texture_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	frame_panel.tooltip_text = get_portrait_name(portrait_id)
