extends RefCounted
## Disk transactions use a per-project lock, a durable backup, validated
## same-directory stages and compensating writes if a later rename fails.
const Patch = preload("res://tools/balance/model/resource_patch.gd")
var base := ""
var lock_path := ""
var error := ""
var last_backup := ""

func _init(level: String) -> void:
	var project := ProjectSettings.globalize_path("res://")
	var project_dir := "user://balance/" + project.sha256_text().left(24)
	lock_path = project_dir.path_join("writing")
	base = project_dir.path_join(level.sha256_text().left(24))

func _path(folder: String, name: String) -> String:
	if name.is_empty() or name != name.strip_edges() or not name.is_valid_filename() or name.length() > 80 or name.begins_with("."):
		error = "Choose a valid filename of 1–80 characters, without paths or a leading dot."
		return ""
	return base.path_join(folder).path_join(name + ".json")

func names(folder: String) -> PackedStringArray:
	var result := PackedStringArray()
	var path := base.path_join(folder)
	if DirAccess.dir_exists_absolute(path):
		for file in DirAccess.get_files_at(path):
			if file.ends_with(".json"):
				result.append(file.get_basename())
	result.sort()
	return result

func _write(path: String, bytes: PackedByteArray) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		error = "Cannot write %s (%s)." % [path, error_string(FileAccess.get_open_error())]
		return false
	var stored := file.store_buffer(bytes)
	file.flush()
	var status := file.get_error()
	file.close()
	if not stored or status != OK or FileAccess.get_file_as_bytes(path) != bytes:
		error = "Could not verify the write to " + path
		return false
	return true

func save(folder: String, name: String, content: Dictionary) -> bool:
	error = ""
	var path := _path(folder, name)
	if path.is_empty():
		return false
	if DirAccess.make_dir_recursive_absolute(path.get_base_dir()) != OK:
		error = "Cannot create snapshot folder " + path.get_base_dir()
		return false
	if FileAccess.file_exists(path):
		error = "Name already exists. Choose another name."
		return false
	var temp := path + "." + str(Time.get_ticks_usec()) + ".tmp"
	var raw := JSON.stringify(content, "\t", true, true).to_utf8_buffer()
	if not _write(temp, raw):
		_cleanup([temp])
		return false
	if FileAccess.file_exists(path) or DirAccess.rename_absolute(temp, path) != OK:
		error = "Could not finish saving " + name
		_cleanup([temp])
		return false
	return true

func read(folder: String, name: String) -> Dictionary:
	error = ""
	var path := _path(folder, name)
	if path.is_empty():
		return {}
	var parser := JSON.new()
	if not FileAccess.file_exists(path) or parser.parse(FileAccess.get_file_as_string(path)) != OK or not parser.data is Dictionary:
		error = "Missing or unreadable balance file: " + name
		return {}
	return parser.data

func stale(hashes: Dictionary) -> String:
	for path in hashes:
		if not FileAccess.file_exists(path) or FileAccess.get_sha256(path) != hashes[path]:
			return "Changed on disk: %s. Save a draft snapshot and reopen the model." % path
	return ""

func _cleanup(files: Array) -> void:
	for path in files:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)

func _local_resources(item: Resource, found: Dictionary) -> void:
	var key := item.resource_scene_unique_id if item.is_built_in() else "@root"
	if found.has(key):
		return
	found[key] = item
	for info in item.get_property_list():
		if not info.usage & PROPERTY_USAGE_SCRIPT_VARIABLE or not info.usage & PROPERTY_USAGE_STORAGE:
			continue
		var value: Variant = item.get(info.name)
		for child in (value if value is Array else [value]):
			if child is Resource and child.is_built_in():
				_local_resources(child, found)

func _verify(stage: String, updates: Dictionary) -> bool:
	var resource := ResourceLoader.load(stage, "", ResourceLoader.CACHE_MODE_IGNORE)
	if resource == null:
		error = "Godot could not read the staged resource " + stage
		return false
	var found := {}
	_local_resources(resource, found)
	for id in updates:
		if not found.has(id):
			error = "Missing staged subresource " + id
			return false
		for key in updates[id]:
			var actual: Variant = found[id].get(key)
			var expected: Variant = updates[id][key]
			if actual != expected:
				error = "Round-trip mismatch in %s, %s.%s (%s versus %s)." % [stage, id, key, actual, expected]
				return false
	return true

func commit(hashes: Dictionary, updates: Dictionary, snapshot: Dictionary) -> bool:
	error = stale(hashes)
	if not error.is_empty():
		return false
	if DirAccess.make_dir_recursive_absolute(base) != OK or DirAccess.make_dir_absolute(lock_path) != OK:
		error = "Balance writing is locked. Check for another writer or an interrupted transaction in " + lock_path
		return false
	var stages := {}
	var id := Time.get_datetime_string_from_system(true).replace(":", "-") + "-" + str(Time.get_ticks_usec())
	var owner := {"pid":OS.get_process_id(), "base":base, "backup":id}
	var marker := lock_path.path_join("owner.json")
	var ok := _write(marker, JSON.stringify(owner).to_utf8_buffer())
	if ok:
		ok = _commit_locked(hashes, updates, snapshot, stages, id)
	_cleanup(stages.values())
	_cleanup([marker])
	DirAccess.remove_absolute(lock_path)
	return ok

func interrupted() -> Dictionary:
	var marker := lock_path.path_join("owner.json")
	if not FileAccess.file_exists(marker):
		return {}
	var parser := JSON.new()
	if parser.parse(FileAccess.get_file_as_string(marker)) != OK or not parser.data is Dictionary:
		return {}
	var owner: Dictionary = parser.data
	if owner.get("base") != base or typeof(owner.get("pid")) not in [TYPE_FLOAT, TYPE_INT] or not owner.get("backup") is String:
		return {}
	if owner.pid <= 0 or OS.is_process_running(int(owner.pid)):
		return {}
	return owner

func release_interrupted(owner: Dictionary) -> bool:
	if owner.is_empty() or owner != interrupted():
		return false
	return DirAccess.remove_absolute(lock_path.path_join("owner.json")) == OK and DirAccess.remove_absolute(lock_path) == OK

func _commit_locked(hashes: Dictionary, updates: Dictionary, snapshot: Dictionary, stages: Dictionary, id: String) -> bool:
	var originals := {}
	var after := {}
	for path in updates:
		if not hashes.has(path) or not path.ends_with(".tres"):
			error = "Only resolved text resources can be edited: " + path
			return false
		var original := FileAccess.get_file_as_bytes(path)
		var text := original.get_string_from_utf8()
		if text.to_utf8_buffer() != original:
			error = "Cannot preserve the text encoding of " + path
			return false
		var patch := Patch.new()
		var staged := patch.rewrite(text, updates[path])
		if not patch.error.is_empty():
			error = path + " — " + patch.error
			return false
		var temp: String = path.get_basename() + ".balance-" + id + ".tres"
		if FileAccess.file_exists(temp):
			error = "Staging file already exists: " + temp
			return false
		stages[path] = temp
		if not _write(temp, staged.to_utf8_buffer()) or not _verify(temp, updates[path]):
			return false
		originals[path] = Marshalls.raw_to_base64(original)
		after[path] = FileAccess.get_sha256(temp)
	snapshot.originals = originals
	snapshot.after = after
	snapshot.before = {}
	for path in after:
		snapshot.before[path] = hashes[path]
	error = stale(hashes)
	if not error.is_empty() or not save("backups", id, snapshot):
		return false
	last_backup = id
	var changed := []
	var expected := hashes.duplicate()
	for path in updates:
		error = stale(expected)
		if error.is_empty():
			var status := _replace(stages[path], path)
			if status == OK:
				changed.append(path)
				expected[path] = after[path]
			else:
				error = "Could not replace %s (%s)." % [path, error_string(status)]
		if not error.is_empty():
			break
	if error.is_empty():
		error = stale(expected)
	if error.is_empty():
		return true
	var failure := error
	var conflicts := []
	for path in changed:
		# Never roll back over a concurrent edit by another tool.
		if FileAccess.get_sha256(path) != after[path] or not _write(stages[path], Marshalls.base64_to_raw(originals[path])) or DirAccess.rename_absolute(stages[path], path) != OK or FileAccess.get_sha256(path) != hashes[path]:
			conflicts.append(path)
	error = failure + " Backup: " + id
	if not conflicts.is_empty():
		error += ". Review these files before recovery: " + str(conflicts)
	return false

func _replace(stage: String, target: String) -> Error:
	return DirAccess.rename_absolute(stage, target)
