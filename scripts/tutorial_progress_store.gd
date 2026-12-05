class_name TutorialProgressStore
extends RefCounted
## Persists local interactive tutorial completion badges in `user://tutorial_progress.cfg`.

const PROGRESS_PATH := "user://tutorial_progress.cfg"
const SECTION_COMPLETED := "completed"
const SECTION_STATS := "stats"


static func is_completed(tutorial_id: String) -> bool:
	if tutorial_id.is_empty():
		return false
	var cfg := ConfigFile.new()
	if cfg.load(PROGRESS_PATH) != OK:
		return false
	return bool(cfg.get_value(SECTION_COMPLETED, tutorial_id, false))


static func mark_completed(tutorial_id: String, mistakes: int = 0, hints_used: int = 0) -> void:
	if tutorial_id.is_empty():
		return
	var cfg := ConfigFile.new()
	cfg.load(PROGRESS_PATH)
	cfg.set_value(SECTION_COMPLETED, tutorial_id, true)
	cfg.set_value(
		SECTION_STATS,
		tutorial_id,
		{
			"mistakes": maxi(mistakes, 0),
			"hints_used": maxi(hints_used, 0),
			"completed_at": Time.get_unix_time_from_system(),
		}
	)
	cfg.save(PROGRESS_PATH)


static func get_completed_ids() -> PackedStringArray:
	var result: PackedStringArray = []
	var cfg := ConfigFile.new()
	if cfg.load(PROGRESS_PATH) != OK:
		return result
	if not cfg.has_section(SECTION_COMPLETED):
		return result
	for key in cfg.get_section_keys(SECTION_COMPLETED):
		if bool(cfg.get_value(SECTION_COMPLETED, key, false)):
			result.append(String(key))
	return result


static func get_completed_count(known_ids: PackedStringArray = PackedStringArray()) -> int:
	if known_ids.is_empty():
		return get_completed_ids().size()
	var count := 0
	for tid in known_ids:
		if is_completed(tid):
			count += 1
	return count


static func reset_all() -> void:
	var cfg := ConfigFile.new()
	cfg.save(PROGRESS_PATH)
