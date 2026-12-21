extends RefCounted
## The level is instantiated off-tree. Only the saved resource bindings are read.
const Progression = preload("res://scripts/systems/progression.gd")
const STATS := ["damage", "radius", "speed", "effect", "points"]
const UNITS := {
	"belt_width":"m", "belt_length":"m", "belt_speed":"m/s", "spawn_interval":"s",
	"cluster_chance":"fraction", "swing_interval":"s", "tracking_response":"s",
	"impact_radius":"m", "max_damage":"HP", "edge_fraction":"fraction", "power":"×",
	"shake_limit_m":"m", "shake_m_per_excess":"m/HP", "shake_duration":"s",
	"at_risk_fraction":"fraction", "base_hp":"HP", "collision_radius":"m", "reward":"candy",
	"theft":"candy", "buffer_seconds":"s", "post_seconds":"s", "boosted_damage":"×",
	"boosted_radius":"×", "capacity":"candy", "start_fraction":"fraction", "initial_drain":"candy/s",
	"drain_growth":"candy/s²", "drain_acceleration":"candy/s³", "belt_reward_chance":"fraction",
	"overflow_burn":"candy/s", "burn_growth":"candy/s²", "escalation_seconds":"s",
	"extra_animal_rate":"fraction", "refill_fraction":"fraction", "speed_multiplier":"×",
	"radius_multiplier":"×", "effect_multiplier":"×", "animal_multiplier":"×",
	"opening_interval_multiplier":"×", "final_interval_multiplier":"×", "first_arrival_delay_s":"s",
	"opening_hold_s":"s", "ramp_seconds":"s", "density_doubling_s":"s", "bonus_onset_s":"s",
	"bonus_share":"fraction", "first_cost":"XP", "max_cost":"XP", "cost_growth":"XP",
	"early_steps":"levels", "middle_steps":"levels", "early_growth":"×", "middle_growth":"×",
	"late_growth":"×", "repeat_factor":"×", "limit":"ranks", "weight":"weight", "every":"hits",
	"jumps":"targets", "reach_m":"m", "damage":"HP", "candy_per_extra":"candy"
}
const HELP := {
	"run_seed":"Zero randomizes the run.",
	"belt_reward_chance":"Chance per destroyed parcel of an additional choice from the same pool.",
	"repeat_factor":"Each owned rank multiplies the draw weight by this factor.",
	"every":"Zero is passive. Otherwise triggers on every Nth successful animal contact.",
	"tags":"Comma-separated. The first tag sets draw weight. Every tag consumes its rank budget.",
	"extra_animal_rate":"Capped at 90% of the extra attack rate.",
	"weak":"Every valid hit destroys this actor.",
	"on_trigger":"Requires a trigger from at least one member of the pair.",
	"scope":"Modifiers apply in player, bat, then smash order.",
	"description":"Update this card text when its modifiers change.",
	"initial_drain":"Normal demand = initial + growth × seconds + acceleration × seconds²."
}

var rows := {}
var bindings := {}
var sources := {}
var hashes := {}
var catalogue := {}
var error := ""
var level_path := ""
var _level: Node

func read(path: String) -> bool:
	level_path = path
	if not ResourceLoader.exists(path, "PackedScene"):
		error = "Gameplay scene missing: " + path
		return false
	var packed := ResourceLoader.load(path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE_DEEP) as PackedScene
	if packed == null or not packed.can_instantiate():
		error = "Cannot open " + path
		return false
	_level = packed.instantiate()
	_read_level()
	_level.free()
	_level = null
	if not error.is_empty():
		return false
	# Include inherited scene bindings, not just the files being edited.
	_watch_scene(path)
	for resource in sources.values():
		_watch(resource.resource_path.get_slice("::", 0))
		_watch(resource.get_script().resource_path)
	return error.is_empty()

func _watch(path: String) -> void:
	if path.is_empty() or hashes.has(path):
		return
	var digest := FileAccess.get_sha256(path)
	if digest.is_empty():
		error = "Cannot fingerprint " + path
	hashes[path] = digest

func _watch_scene(path: String) -> void:
	if hashes.has(path):
		return
	_watch(path)
	for dependency in ResourceLoader.get_dependencies(path):
		var file := dependency.get_slice("::", dependency.get_slice_count("::") - 1)
		if file.ends_with(".tscn"):
			_watch_scene(file)
		elif file.ends_with(".gd") or file.ends_with(".tres"):
			_watch(file)

func _read_level() -> void:
	for key in ["defaults", "combat", "encounters", "survival_rules", "catalogue", "world"]:
		if not key in _level or _level.get(key) == null:
			error = "Missing Main binding: " + key
			return
	var assets = _level.catalogue
	var issues: PackedStringArray = assets.validation_errors()
	if not issues.is_empty():
		error = "\n".join(issues)
		return
	catalogue = assets.fingerprint()
	catalogue.source = assets.resource_path
	sources = {"defaults": _level.defaults, "combat": _level.combat,
		"survival": _level.survival_rules, "encounters": _level.encounters}
	var deck: Resource = sources.survival.progression
	if deck == null:
		error = "Survival rules need a progression resource."
		return
	if sources.survival.preset == 1 and deck.reference_catalogue != null:
		deck = deck.reference_catalogue
	sources.progression = deck
	_watch(assets.resource_path.get_slice("::", 0))
	_watch(assets.get_script().resource_path)
	for actor in assets.actors:
		sources["actor." + String(actor.id)] = actor
	for family in ["perk", "synergy"]:
		for item in (deck.perks if family == "perk" else deck.synergies):
			if item == null or String(item.id).strip_edges().is_empty() or sources.has(family + "." + String(item.id)):
				error = "Missing or duplicate %s ID." % family
				return
			sources[family + "." + String(item.id)] = item
	_gameplay()
	if not error.is_empty():
		return
	_cards(deck)

func _gameplay() -> void:
	var env = _level.world.environment
	if env == null or env.deck == null or not env.deck.mesh is BoxMesh:
		error = "The level needs a bound conveyor deck with a BoxMesh."
		return
	var basis: Basis = env.deck.transform.basis
	var parent: Node = env.deck.get_parent()
	while parent is Node3D:
		basis = parent.transform.basis * basis
		parent = parent.get_parent()
	var size: Vector3 = env.deck.mesh.size * basis.get_scale()
	if _level.dimensions_from_balance:
		_props("defaults", "Conveyor", ["belt_width", "belt_length"])
	else:
		_constant("defaults.belt_width", "Conveyor", "Usable width", snappedf(size.x, 0.00001), "m")
		_constant("defaults.belt_length", "Conveyor", "Usable length", snappedf(size.z - 2 * env.end_margin, 0.00001), "m")
		_constant("conveyor.end_margin", "Conveyor", "End margin", env.end_margin, "m")
	_props("defaults", "Conveyor", ["run_seed", "belt_speed", "spawn_interval", "cluster_chance"])
	_props("defaults", "Smash", ["swing_interval", "tracking_response", "impact_radius",
		"max_damage", "edge_fraction", "power", "spawn_health_exponent"])
	_props("combat", "Timed strikes", ["buffer_seconds", "post_seconds", "boosted_damage", "boosted_radius"])
	_props("defaults", "Feedback", ["shake_limit_m", "shake_m_per_excess", "shake_duration", "at_risk_fraction"])
	for name in ["beat_m", "useful_m", "kill_m"]:
		if name in env:
			_constant("effects." + name, "Feedback", name.capitalize(), env.get(name), "m")
	for name in ["candy_count", "candy_lifetime"]:
		var count: bool = name == "candy_count"
		for i in 2:
			_part("defaults", "Feedback", name, i, ["min", "max"][i],
				"int" if count else "float", 0 if count else 0.01, 10000 if count else 600,
				"pieces" if count else "s")
	var fx = _level.world.effects
	var selected: PackedScene = _level.catalogue.effects_scene
	var replace: bool = fx == null or fx.scene_file_path != selected.resource_path
	if replace:
		fx = selected.instantiate()
	for name in ["single_hold", "max_hold", "max_bursts"]:
		if name in fx:
			_constant("effects." + name, "Feedback", name.capitalize(), fx.get(name),
				"bursts" if name == "max_bursts" else "s")
	if replace:
		fx.free()
	for actor in _level.catalogue.actors:
		var names := ["base_hp", "weak", "collision_radius", "reward"]
		if not actor.is_parcel:
			names.append("theft")
		var prefix := "actor." + String(actor.id)
		_props(prefix, "Actors / " + String(actor.id).capitalize(), names)
		_constant(prefix + ".is_parcel", "Actors / " + String(actor.id).capitalize(), "Parcel", actor.is_parcel, "")
	var schedule = sources.encounters
	for band in ["opening", "middle", "late"]:
		if schedule.get(band).size() != schedule.kinds.size():
			error = "Encounter weights and actor count disagree in " + band
			return
		for i in schedule.kinds.size():
			_part("encounters", "Encounter mix", band, i, schedule.kinds[i], "float", 0, 100, "%")
	for name in ["opening_hold_s", "middle_s", "late_s"]:
		_add("encounters", "Encounter mix", name, "float", 0, 1000000, 0.1, "s")
	_props("survival", "Arrivals", ["opening_interval_multiplier", "final_interval_multiplier",
		"first_arrival_delay_s", "opening_hold_s", "ramp_seconds", "density_doubling_s",
		"bonus_onset_s", "bonus_share"])
	_constant("survival.preset", "Candy quota", "Active preset",
		"Reference" if sources.survival.preset == 1 else "Candidate", "")
	_props("survival", "Candy quota", ["capacity", "start_fraction", "initial_drain", "drain_growth"])
	if sources.survival.preset == 1:
		_constant("survival.drain_acceleration", "Candy quota", "Reference acceleration",
			sources.survival.for_run().drain_acceleration, "candy/s³")
	else:
		_props("survival", "Candy quota", ["drain_acceleration"])
	_props("survival", "Overdrive", ["overflow_burn", "burn_growth", "escalation_seconds",
		"extra_animal_rate", "refill_fraction", "speed_multiplier", "radius_multiplier",
		"effect_multiplier", "animal_multiplier"])

func _cards(deck: Resource) -> void:
	_props("progression", "Experience", ["first_cost", "max_cost", "early_steps", "middle_steps",
		"early_growth", "middle_growth", "late_growth", "legacy_curve", "cost_growth", "cost_exponent"])
	_props("progression", "Offers", ["repeat_factor"])
	_props("survival", "Offers", ["belt_reward_chance"])
	_constant("progression.offer_size", "Offers", "Cards per offer", Progression.OFFER_SIZE, "cards")
	for scope in ["bat", "smash"]:
		var options := ["player"] if scope == "bat" else ["player", "bat"]
		_add("progression", "Card inheritance", "parents", "enum", 0, 0, 0, "", options,
			scope, scope, "")
	for tag in deck.tag_limits:
		_part("progression", "Offers", "tag_limits", tag, tag, "int", 0, 10000, "ranks")
	for tag in deck.tag_weights:
		_part("progression", "Offers", "tag_weights", tag, tag, "float", 0, 10000, "weight")
	var ids := []
	for card in deck.perks:
		ids.append(String(card.id))
		var prefix := "perk." + String(card.id)
		var group: String = "Cards / " + card.title
		_props(prefix, group, ["title", "description", "scope", "limit", "weight", "tags", "every"])
		for stat in STATS:
			_part(prefix, group, "add", stat, stat, "float", 0, 100, "base", 0.0)
			_part(prefix, group, "multiply", stat, stat, "float", 0.001, 100, "×", 1.0)
	for pair in deck.synergies:
		var prefix := "synergy." + String(pair.id)
		var group: String = "Synergies / " + pair.title
		_props(prefix, group, ["title", "first", "second", "on_trigger", "jumps", "reach_m", "damage", "candy_per_extra"])
		for name in ["first", "second"]:
			var row: Dictionary = rows[prefix + "." + name]
			row.type = "enum"
			row.options = ids

func _props(prefix: String, group: String, names: Array) -> void:
	for info in sources[prefix].get_property_list():
		if not info.name in names:
			continue
		var kind: String = {TYPE_INT:"int", TYPE_FLOAT:"float", TYPE_BOOL:"bool", TYPE_STRING:"string",
			TYPE_STRING_NAME:"string", TYPE_PACKED_STRING_ARRAY:"tags"}[info.type]
		var limits := [0.0, 0.0, 1.0 if kind == "int" else 0.001]
		var options := []
		var hints: PackedStringArray = info.hint_string.split(",")
		if info.hint == PROPERTY_HINT_RANGE:
			limits[0] = float(hints[0])
			limits[1] = float(hints[1])
			if hints.size() > 2 and hints[2].is_valid_float():
				limits[2] = float(hints[2])
			if "or_greater" in hints:
				limits[1] = 2147483647
		elif info.hint == PROPERTY_HINT_ENUM:
			kind = "enum"
			options = Array(hints)
		_add(prefix, group, info.name, kind, limits[0], limits[1], limits[2],
			UNITS.get(info.name, ""), options)

func _constant(key: String, group: String, label: String, value: Variant, unit: String) -> void:
	rows[key] = {"key":key, "group":group, "label":label, "type":type_string(typeof(value)).to_lower(),
		"min":0, "max":0, "step":0, "unit":unit, "options":[], "current":value, "draft":value,
		"source":level_path, "editable":false, "help":"Resolved from the level or game rules."}

func _part(prefix: String, group: String, name: String, index: Variant, suffix: String,
		kind: String, low: float, high: float, unit: String, fallback: Variant = null) -> void:
	_add(prefix, group, name, kind, low, high, 1 if kind == "int" else 0.001,
		unit, [], index, suffix, fallback)

func _add(prefix: String, group: String, name: String, kind: String, low: float,
		high: float, step: float, unit: String, options := [], index: Variant = null,
		suffix := "", fallback: Variant = null) -> void:
	var resource: Resource = sources[prefix]
	var value: Variant = resource.get(name)
	if index != null:
		value = value.get(index, fallback) if value is Dictionary else value[index]
	if kind == "tags":
		value = ", ".join(value)
	elif kind in ["enum", "string"]:
		value = String(value)
	elif kind == "float":
		value = float(value)
	var key := prefix + "." + name + ("" if suffix.is_empty() else "." + suffix)
	var editable := resource.resource_path.get_slice("::", 0).ends_with(".tres")
	var help: String = HELP.get(name, "") if editable else "Embedded scene override. Edit in the level Inspector."
	if name == "parents" and editable:
		options = [""] + options
		help = "Blank starts a new chain. The selected parent supplies its modifiers and shares hit counts."
	rows[key] = {"key":key, "group":group, "label":(name + " " + suffix).strip_edges().capitalize(),
		"type":kind, "min":low, "max":high, "step":step, "unit":unit, "options":options,
		"source":resource.resource_path, "current":value, "draft":value, "editable":editable, "help":help}
	bindings[key] = {"prefix":prefix, "name":name, "index":index, "fallback":fallback}

func resolved() -> Dictionary:
	var data := {}
	for prefix in sources:
		data[prefix] = sources[prefix].duplicate()
	# Detach mutable values even if script defaults or archived decks share them.
	for key in bindings:
		var row: Dictionary = rows[key]
		if row.current == row.draft:
			continue
		var binding: Dictionary = bindings[key]
		var target: Resource = data[binding.prefix]
		var name: String = binding.name
		var value: Variant = row.draft
		if binding.index != null:
			var collection: Variant = target.get(name)
			if collection is Dictionary or collection is PackedFloat64Array:
				collection = collection.duplicate()
			if binding.fallback != null and value == binding.fallback:
				collection.erase(binding.index)
			else:
				collection[binding.index] = value
			target.set(name, collection)
		elif row.type == "tags":
			var tags := PackedStringArray()
			for tag in value.split(",", false):
				tags.append(tag.strip_edges())
			target.set(name, tags)
		elif target.get(name) is StringName:
			target.set(name, StringName(value))
		else:
			target.set(name, value)
	var config: Resource = data.progression
	config.perks = config.perks.duplicate()
	config.synergies = config.synergies.duplicate()
	for i in config.perks.size():
		config.perks[i] = data["perk." + String(config.perks[i].id)]
	for i in config.synergies.size():
		config.synergies[i] = data["synergy." + String(config.synergies[i].id)]
	config.reference_catalogue = null
	data.survival.progression = config
	data.survival.drain_acceleration = rows["survival.drain_acceleration"].draft
	data.defaults.belt_length = rows["defaults.belt_length"].draft
	data.defaults.belt_width = rows["defaults.belt_width"].draft
	return data
