extends RefCounted
## Exclusive, local, append-only stream. Incomplete files never enter history.
const ROOT := "user://playtests/v1"
const VERSION := 1
const MAX_ROWS := 48
const FLUSH_MS := 2000

var id := ""
var path := ""
var status := "Off"
var tuning_id := ""
var build := ""
var _file: FileAccess
var _rows := PackedStringArray()
var _last_flush := 0

static func snapshot(value: Variant) -> Variant:
	if value is Resource:
		var fields := {}
		for prop in value.get_property_list():
			if prop.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and prop.usage & PROPERTY_USAGE_STORAGE:
				fields[prop.name] = snapshot(value.get(prop.name))
		return fields
	if value is Array:
		return value.map(snapshot)
	if value is Vector2i:
		return [value.x, value.y]
	return value

static func build_id() -> String:
	# Fingerprint the local play rules, independent of the checkout location.
	var pieces := PackedStringArray()
	for script in ["core/main", "core/settings", "core/review", "integration/assembly", "entities/population",
			"entities/pinata", "entities/hit", "entities/strike", "entities/combat_tuning",
			"entities/asset_catalogue", "entities/actor_definition", "systems/capacity",
			"systems/synergy", "systems/build_links", "entities/chain",
			"entities/encounter_schedule", "systems/perk", "systems/belt_stats", "effects/effects",
			"player/bat", "systems/survival", "systems/survival_settings", "systems/progression",
			"systems/progression_settings", "diagnostics/recorder", "diagnostics/journal"]:
		var path_name: String = "res://scripts/" + script + ".gd"
		if FileAccess.file_exists(path_name):
			pieces.append(FileAccess.get_file_as_string(path_name).replace("\r\n", "\n"))
	return "M04-" + "\n".join(pieces).sha256_text().left(16)

func start(folder: String, header: Dictionary) -> void:
	tuning_id = header.get("tuning_id", "")
	build = header.get("build", "")
	# OS entropy is independent of the game's random streams.
	id = Time.get_datetime_string_from_system(true).replace(":", "") + "-" + Crypto.new().generate_random_bytes(8).hex_encode()
	path = folder.path_join(id)
	if DirAccess.make_dir_recursive_absolute(folder) != OK or FileAccess.file_exists(path + ".partial") or FileAccess.file_exists(path + ".jsonl"):
		_failed()
		return
	_file = FileAccess.open(path + ".partial", FileAccess.WRITE)
	if _file == null:
		_failed()
		return
	status = "Recording"
	header.merge({"event": "start", "schema": VERSION, "id": id})
	append(header)
	flush()

func append(row: Dictionary) -> void:
	if _file == null:
		return
	_rows.append(JSON.stringify(row, "", false, true))
	if _rows.size() >= MAX_ROWS:
		flush()

func poll() -> void:
	if _file != null and not _rows.is_empty() and Time.get_ticks_msec() - _last_flush >= FLUSH_MS:
		flush()

func flush() -> void:
	if _file == null or _rows.is_empty():
		return
	var bytes := ("\n".join(_rows) + "\n").to_utf8_buffer()
	_rows.clear()
	var ok := _file.store_buffer(bytes)
	_file.flush()
	_last_flush = Time.get_ticks_msec()
	if not ok or _file.get_error() != OK:
		_failed()

func finish(row: Dictionary) -> void:
	append(row)
	flush()
	if _file == null:
		return
	_file.close()
	_file = null
	if DirAccess.rename_absolute(path + ".partial", path + ".jsonl") == OK:
		status = "Saved"
	else:
		_failed()

func _failed() -> void:
	if _file != null:
		_file.close()
	_file = null
	_rows.clear()
	status = "Storage unavailable"
