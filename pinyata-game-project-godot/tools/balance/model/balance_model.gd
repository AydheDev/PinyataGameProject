extends RefCounted
## Headless model for the balance editor. See README.md for the public contract.
const Schema = preload("res://tools/balance/model/balance_schema.gd")
const Store = preload("res://tools/balance/model/balance_store.gd")
const Odds = preload("res://tools/balance/model/offer_odds.gd")
const MAIN := "res://scenes/main/Main.tscn"
var last_error := ""
var last_backup := ""
var _schema: Schema
var _store: Store

func open(level_path: String = MAIN) -> bool:
	var schema := Schema.new()
	if not schema.read(level_path):
		return _fail(schema.error)
	_schema = schema
	_store = Store.new(level_path)
	last_backup = ""
	last_error = ""
	return true

func _fail(message: String) -> bool:
	last_error = message
	return false

func fields() -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	if _schema != null:
		for row in _schema.rows.values():
			list.append(row.duplicate(true))
	return list

func bindings() -> Dictionary:
	if _schema == null:
		return {}
	var paths := {}
	for key in _schema.sources:
		paths[key] = _schema.sources[key].resource_path
	return {"level":_schema.level_path, "resources":paths,
		"catalogue":_schema.catalogue.duplicate(true), "storage":_store.base}

func changes() -> Array[Dictionary]:
	return fields().filter(func(row): return row.draft != row.current)

func revert() -> void:
	last_error = ""
	if _schema != null:
		for row in _schema.rows.values():
			row.draft = row.current

func set_value(key: String, value: Variant) -> bool:
	last_error = ""
	if _schema == null or not _schema.rows.has(key):
		return _fail("Unknown balance field: " + key)
	var row: Dictionary = _schema.rows[key]
	if not row.editable:
		return _fail(key + " is controlled by the level or game rules.")
	match row.type:
		"int", "float":
			if typeof(value) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(value):
				return _fail(key + " requires a finite number.")
			if value < row.min or value > row.max or (row.type == "int" and floor(value) != value):
				return _fail("%s requires %s in [%s, %s]." % [key, row.type, row.min, row.max])
			if row.type == "int":
				value = int(value)
			else:
				value = float(value)
		"bool":
			if not value is bool:
				return _fail(key + " requires true or false.")
		"enum", "string", "tags":
			if typeof(value) not in [TYPE_STRING, TYPE_STRING_NAME]:
				return _fail(key + " requires text.")
			value = String(value)
			if row.type == "enum" and not value in row.options:
				return _fail(key + " must be one of " + str(row.options))
			if key.ends_with(".title") and value.strip_edges().is_empty():
				return _fail(key + " needs a title.")
			if row.type == "tags":
				var normalized := PackedStringArray()
				for part in value.split(",", false):
					var tag: String = part.strip_edges()
					if tag.is_empty() or tag in normalized or (not tag in _schema.sources.progression.tag_limits and not tag in _schema.sources.progression.tag_weights):
						return _fail(key + " contains a duplicate or unknown tag: " + tag)
					normalized.append(tag)
				value = ", ".join(normalized)
		_:
			return _fail("Unsupported field " + key)
	row.draft = value
	return true

func validate() -> PackedStringArray:
	var issues := PackedStringArray()
	if _schema == null:
		issues.append("Open a gameplay level first.")
		return issues
	var data := _schema.resolved()
	var deck: Resource = data.progression
	for row in _schema.rows.values():
		if row.editable and row.type in ["int", "float"] and (not is_finite(row.draft) or row.draft < row.min or row.draft > row.max):
			issues.append("%s requires a value between %s and %s." % [row.key, row.min, row.max])
	if data.defaults.belt_length <= 0 or data.defaults.belt_width <= 0:
		issues.append("The authored conveyor needs positive playable dimensions.")
	for scope in ["bat", "smash"]:
		var field: Dictionary = _schema.rows["progression.parents." + scope]
		if not field.draft in field.options:
			issues.append("Invalid parent for " + scope)
	if not data.encounters.is_valid():
		issues.append("Each encounter mix must total 100. Hold < middle < late in seconds.")
	for name in ["candy_count", "candy_lifetime"]:
		var interval: Variant = data.defaults.get(name)
		if interval.x > interval.y:
			issues.append(name + " minimum exceeds maximum.")
	if deck.first_cost > deck.max_cost:
		issues.append("The first XP cost exceeds the maximum.")
	for perk in deck.perks:
		for key in perk.add.keys() + perk.multiply.keys():
			if key not in Schema.STATS:
				issues.append("Unsupported modifier on %s: %s" % [perk.title, key])
		for key in perk.multiply:
			var cap: int = perk.limit
			for tag in perk.tags:
				cap = mini(cap, deck.tag_limits.get(tag, cap))
			if pow(perk.multiply[key], cap) > 1e9 or pow(perk.multiply[key], cap) < 1e-9:
				issues.append("Unsafe stacked %s multiplier on %s." % [key, perk.title])
	for pair in deck.synergies:
		var a: Resource = data.get("perk." + String(pair.first))
		var b: Resource = data.get("perk." + String(pair.second))
		if a == null or b == null or a == b:
			issues.append(pair.title + " requires two different cards in this deck.")
		elif pair.on_trigger and a.every == 0 and b.every == 0:
			issues.append(pair.title + " needs at least one Nth-hit card.")
	return issues

func odds(ranks: Dictionary = {}, hits := 0, overdrive := false) -> Dictionary:
	var issues := validate()
	if not issues.is_empty():
		return {"ok":false, "errors":issues, "cards":[]}
	return Odds.calculate(_schema.resolved(), ranks, hits, overdrive)

func after_pick(id: String, ranks: Dictionary = {}, hits := 0, overdrive := false) -> Dictionary:
	var current := odds(ranks, hits, overdrive)
	if not current.ok:
		return current
	for card in current.cards:
		if card.id != id:
			continue
		if not card.eligible:
			return {"ok":false, "errors":PackedStringArray([card.reason]), "cards":[]}
		var next := ranks.duplicate()
		next[id] = card.rank + 1
		var result := odds(next, hits, overdrive)
		result.ranks = next
		return result
	return {"ok":false, "errors":PackedStringArray(["Unknown card ID: " + id]), "cards":[]}

func rank_previews(id: String, ranks: Dictionary = {}, hits := 0, overdrive := false) -> Array:
	var issues := validate()
	if not issues.is_empty():
		_fail("\n".join(issues))
		return []
	if not _schema.sources.has("perk." + id) or hits < 0 or hits > 2147483647:
		_fail("Invalid card or completed contact count.")
		return []
	last_error = ""
	return Odds.previews(_schema.resolved(), id, ranks, hits, overdrive)

func xp_curve(count := 12) -> Array:
	var rows := []
	if _schema == null:
		return rows
	var config: Resource = _schema.resolved().progression
	var threshold := 0
	for level in range(1, clampi(count, 0, 1000) + 1):
		var cost: int = config.cost(level)
		threshold += cost
		rows.append({"level":level + 1, "cost":cost, "threshold":threshold})
	return rows

func _snapshot(current: bool) -> Dictionary:
	var values := {}
	var paths := {}
	for row in _schema.rows.values():
		if row.editable:
			values[row.key] = row.current if current else row.draft
			paths[row.key] = row.source
	return {"version":1, "level":_schema.level_path, "bindings":paths, "values":values}

func snapshots() -> PackedStringArray:
	return _store.names("snapshots") if _store != null else PackedStringArray()

func backups() -> PackedStringArray:
	return _store.names("backups") if _store != null else PackedStringArray()

func save_snapshot(name: String) -> bool:
	var issues := validate()
	if not issues.is_empty():
		return _fail("\n".join(issues))
	last_error = ""
	return _store.save("snapshots", name, _snapshot(false)) or _fail(_store.error)

func load_snapshot(name: String) -> bool:
	return _load("snapshots", name)

func restore(name: String) -> bool:
	return _load("backups", name)

func recover_interrupted() -> bool:
	if _store == null:
		return _fail("Open the affected level first.")
	var owner := _store.interrupted()
	if owner.is_empty():
		return _fail("No abandoned transaction for this level.")
	if owner.backup in backups():
		var saved := _store.read("backups", owner.backup)
		if not saved.get("before") is Dictionary or not saved.get("after") is Dictionary:
			return _fail("Recovery hashes missing. Inspect " + _store.base)
		for path in saved.before:
			if not path in _schema.hashes or _schema.hashes[path] not in [saved.before[path], saved.after.get(path)]:
				return _fail("Recovery conflict. Review " + str(path))
		if not restore(owner.backup):
			return false
	if not _store.release_interrupted(owner):
		return _fail("The transaction lock changed. Reopen the level.")
	last_error = ""
	return true

func _load(folder: String, name: String) -> bool:
	if _store == null:
		return _fail("Open a gameplay level first.")
	var saved := _store.read(folder, name)
	if saved.is_empty():
		return _fail(_store.error)
	var expected := _snapshot(false)
	if saved.get("version") != 1 or saved.get("level") != expected.level or saved.get("bindings") != expected.bindings or not saved.get("values") is Dictionary or saved.values.size() != expected.values.size():
		return _fail("This snapshot has different level, card or resource bindings.")
	if folder == "backups" and not saved.get("changed_keys") is Array:
		return _fail("The backup is missing its list of edits.")
	var previous := _schema.rows
	_schema.rows = previous.duplicate(true)
	if folder == "backups":
		revert()
	for key in expected.values:
		if folder == "backups" and key not in saved.changed_keys:
			continue
		if not saved.values.has(key):
			_schema.rows = previous
			return _fail("Snapshot is missing " + key)
		if not set_value(key, saved.values[key]):
			_schema.rows = previous
			return false
	var issues := validate()
	if not issues.is_empty():
		_schema.rows = previous
		return _fail("\n".join(issues))
	last_error = ""
	return true

func apply() -> bool:
	var issues := validate()
	if not issues.is_empty():
		return _fail("\n".join(issues))
	var updates := {}
	var data := _schema.resolved()
	for row in changes():
		var binding: Dictionary = _schema.bindings[row.key]
		var path: String = row.source.get_slice("::", 0)
		var id: String = row.source.get_slice("::", 1) if row.source.contains("::") else "@root"
		if not updates.has(path):
			updates[path] = {}
		if not updates[path].has(id):
			updates[path][id] = {}
		updates[path][id][binding.name] = data[binding.prefix].get(binding.name)
	if updates.is_empty():
		return _fail("There are no draft changes to apply.")
	var backup := _snapshot(true)
	backup.changed_keys = changes().map(func(row): return row.key)
	if not _store.commit(_schema.hashes, updates, backup):
		return _fail(_store.error)
	var saved_name := _store.last_backup
	var ok := open(_schema.level_path)
	last_backup = saved_name
	return ok
