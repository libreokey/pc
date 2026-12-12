extends Node
## Manages TR (default) and EN runtime localization backed by assets/i18n/translations.csv
## (in development) or Godot's compiled .translation resources (in exported builds).

signal locale_changed(new_locale: String)

const TRANSLATIONS_DIR := "res://assets/i18n/"
const TRANSLATIONS_CSV_PATH := "res://assets/i18n/translations.csv"
const SETTINGS_PATH := "user://settings.cfg"
const SETTINGS_SECTION := "i18n"
const SETTINGS_KEY_LOCALE := "locale"

const DEFAULT_LOCALE := "tr"
const SUPPORTED_LOCALES: PackedStringArray = ["tr", "en"]

var _locale: String = DEFAULT_LOCALE


func _ready() -> void:
	_load_translations()
	_load_preferences()
	TranslationServer.set_locale(_locale)


func get_locale() -> String:
	return _locale


func set_locale(locale: String) -> void:
	var normalized := locale.strip_edges().to_lower()
	if not SUPPORTED_LOCALES.has(normalized):
		normalized = DEFAULT_LOCALE
	if _locale == normalized and TranslationServer.get_locale() == normalized:
		return
	_locale = normalized
	TranslationServer.set_locale(_locale)
	_save_preferences()
	locale_changed.emit(_locale)


func toggle_locale() -> void:
	var next_locale := "en" if _locale == "tr" else "tr"
	set_locale(next_locale)


func translate_key(key: String) -> String:
	return TranslationServer.translate(key)


func _load_translations() -> void:
	# In local editor/dev runs, prefer the raw CSV so edits take effect immediately.
	if FileAccess.file_exists(TRANSLATIONS_CSV_PATH):
		if _load_csv_translations():
			return
	# In exported builds (AppImage, Windows installer, macOS DMG), Godot replaces
	# imported .csv sources with compiled .translation resources inside the PCK.
	if _load_compiled_translations():
		return
	push_warning("LibreOkey I18nManager: failed to load translations from CSV or compiled .translation resources")


func _load_compiled_translations() -> bool:
	var loaded_count := 0
	for locale_code in SUPPORTED_LOCALES:
		var res_path := "%stranslations.%s.translation" % [TRANSLATIONS_DIR, locale_code]
		if not ResourceLoader.exists(res_path):
			continue
		var loaded := ResourceLoader.load(res_path)
		if loaded is Translation:
			TranslationServer.add_translation(loaded)
			loaded_count += 1
	return loaded_count > 0


func _load_csv_translations() -> bool:
	var file := FileAccess.open(TRANSLATIONS_CSV_PATH, FileAccess.READ)
	if file == null:
		push_warning("LibreOkey I18nManager: could not open %s" % TRANSLATIONS_CSV_PATH)
		return false

	var header: PackedStringArray = file.get_csv_line()
	if header.size() < 2:
		file.close()
		return false

	var translations_by_col: Array[Translation] = []
	for col_index in range(1, header.size()):
		var locale_code := header[col_index].strip_edges().to_lower()
		var translation := Translation.new()
		translation.locale = locale_code
		translations_by_col.append(translation)

	while not file.eof_reached():
		var row: PackedStringArray = file.get_csv_line()
		if row.size() < 2:
			continue
		var key := row[0].strip_edges()
		if key.is_empty():
			continue
		for col_index in range(1, mini(row.size(), header.size())):
			translations_by_col[col_index - 1].add_message(key, row[col_index])

	file.close()

	for translation in translations_by_col:
		TranslationServer.add_translation(translation)
	return not translations_by_col.is_empty()


func _load_preferences() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		var saved := String(cfg.get_value(SETTINGS_SECTION, SETTINGS_KEY_LOCALE, DEFAULT_LOCALE)).to_lower()
		if SUPPORTED_LOCALES.has(saved):
			_locale = saved
		else:
			_locale = DEFAULT_LOCALE


func _save_preferences() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	cfg.set_value(SETTINGS_SECTION, SETTINGS_KEY_LOCALE, _locale)
	cfg.save(SETTINGS_PATH)
