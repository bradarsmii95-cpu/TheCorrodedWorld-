extends RefCounted
## Small persistence boundary for region-owned state.
## Systems save only their region payload; this service owns file paths and JSON encoding.

const SAVE_ROOT := "user://world/regions/"

static func save_region(region_id: String, payload: Dictionary) -> bool:
	if region_id.is_empty() or region_id.contains("/") or region_id.contains("\\"):
		push_error("RegionStateStore: invalid region ID.")
		return false
	var absolute_dir := ProjectSettings.globalize_path(SAVE_ROOT)
	var directory := DirAccess.open("user://")
	if directory == null:
		return false
	var error := directory.make_dir_recursive("world/regions")
	if error != OK and error != ERR_ALREADY_EXISTS:
		return false
	var file := FileAccess.open(SAVE_ROOT + region_id + ".json", FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(payload))
	return file.get_error() == OK

static func load_region(region_id: String) -> Dictionary:
	if region_id.is_empty() or region_id.contains("/") or region_id.contains("\\"):
		return {}
	var path := SAVE_ROOT + region_id + ".json"
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var parsed = JSON.parse_string(file.get_as_text())
	return parsed if parsed is Dictionary else {}
