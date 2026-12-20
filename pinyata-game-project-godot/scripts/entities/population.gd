extends Node3D

const Pinata = preload("res://scripts/entities/pinata.gd")
const Catalogue = preload("res://scripts/entities/asset_catalogue.gd")
const Strike = preload("res://scripts/entities/strike.gd")
const EncounterSchedule = preload("res://scripts/entities/encounter_schedule.gd")

signal contact_feedback(result: Dictionary)
signal upgrade_feedback(extra: Dictionary)
signal exits_resolved(rows: Array)
signal belt_reward(swing_id: int, choices: int)

var bat: Node
var survival
var pending := {}
var upgrade := {}
var protected_ids := {}
var _bonus_rng := RandomNumberGenerator.new()
var _bonus_phase := 0.0
var _offers_before := 0
var _level_before := 0
var counters := {"swings": 0, "contacts": 0, "hits": 0, "kills": 0}


@export var catalogue: Catalogue
@export_storage var standalone_catalogue: Catalogue
var _ready_to_spawn := false
var combat: Resource = preload("res://resources/configuration/combat.tres")
var encounter_schedule: EncounterSchedule = preload("res://resources/configuration/encounter_schedule.tres")
var encounter_preset: StringName = &"staged"
var run_seconds := 0.0
signal swing_resolved(result: Dictionary)
signal target_escaped(id: int, kind: StringName, remaining_hp: float)
signal hit_resolved(id: int, swing_id: int, before: float, applied: float, useful: float)
var spawn_seed: int = 0
var rng := RandomNumberGenerator.new()
var main: Node
var active: Array[Pinata] = []
var next_id := 1
var last_swing := -1
var spawn_delay := 0.0
var previous_x := 0.0
var can_cluster := false

func setup(owner_main: Node) -> bool:
	_ready_to_spawn = false
	main = owner_main
	var assets := catalogue if catalogue != null else standalone_catalogue
	if assets == null:
		push_error("Population requires an asset catalogue.")
		return false
	var errors := assets.validation_errors()
	if not errors.is_empty():
		push_error("Population catalogue: " + "; ".join(errors))
		return false
	combat = combat.duplicate()
	if encounter_schedule != null:
		encounter_schedule = encounter_schedule.duplicate()
	if not set_encounter_preset(encounter_preset):
		push_warning("Invalid encounter schedule. Using reference weights.")
		set_encounter_preset(&"reference")
	if spawn_seed != 0:
		rng.seed = spawn_seed
	_bonus_rng.seed = rng.seed ^ 0x31B17
	_bonus_phase = _bonus_rng.randf()
	spawn_delay = _interval()
	_ready_to_spawn = true
	return true

func _species() -> StringName:
	var obstacle: StringName = combat.obstacle_kind(rng.randf(), run_seconds)
	if obstacle != &"":
		return obstacle
	return _animal_kind(rng)

func _animal_kind(source: RandomNumberGenerator) -> StringName:
	if encounter_preset == &"staged":
		return encounter_schedule.pick(_encounter_time(), source.randi_range(0, 99))
	var s = main.settings
	var total: int = s.bird_weight + s.donkey_weight + s.turtle_weight
	if total == 0:
		return &"bird"
	var roll := source.randi_range(0, total - 1)
	if roll < s.bird_weight:
		return &"bird"
	return &"donkey" if roll < s.bird_weight + s.donkey_weight else &"turtle"

func set_encounter_preset(preset: StringName) -> bool:
	match preset:
		&"staged":
			if encounter_schedule == null or not encounter_schedule.is_valid():
				return false
		&"reference":
			pass
		_:
			return false
	encounter_preset = preset
	return true

func _encounter_time() -> float:
	return survival.elapsed_s if survival != null else run_seconds

# Omit live values by default so the tuning fingerprint stays constant across a run.
func encounter_snapshot(include_live := false) -> Dictionary:
	var s = main.settings
	var reference := [s.bird_weight, s.donkey_weight, s.turtle_weight]
	var result := {"preset": String(encounter_preset), "kinds": ["bird", "donkey", "turtle"],
		"reference": reference}
	if encounter_preset == &"staged":
		result.schedule = encounter_schedule.fingerprint()
	if include_live:
		var seconds := _encounter_time()
		result.active_s = seconds
		result.weights = Array(encounter_schedule.weights_at(seconds)) if encounter_preset == &"staged" else reference.duplicate()
		if encounter_preset == &"staged":
			result.kinds = Array(encounter_schedule.kinds)
	return result

func _interval() -> float:
	return main.settings.spawn_interval * rng.randf_range(0.35, 1.65)

func spawn_at(kind: StringName, point: Vector2, source: RandomNumberGenerator = rng) -> Pinata:
	if not _ready_to_spawn:
		push_error("Population.setup must succeed before spawning.")
		return null
	var entry := catalogue.find_actor(kind) if catalogue != null else standalone_catalogue.legacy_entry(kind, main.settings, combat)
	if entry == null:
		return null
	var instance := entry.actor_scene.instantiate()
	if not instance is Pinata:
		push_error("Actor '%s' needs a scene rooted in pinata.gd." % kind)
		if instance != null:
			instance.free()
		return null
	var animal := instance as Pinata
	add_child(animal)
	if not animal.configure_actor(next_id, entry, main.settings, point, source.randf_range(-0.65, 0.65)):
		animal.queue_free()
		return null
	animal.side_speed = source.randf_range(-0.35, 0.35)
	_confine(animal)
	next_id += 1
	active.append(animal)
	main.spawned.emit(animal.id)
	return animal

func _confine(animal: Pinata) -> void:
	var edge := maxf(0.0, main.settings.belt_width * 0.5 - animal.radius)
	if absf(animal.position.x) > edge:
		animal.position.x = clampf(animal.position.x, -edge, edge)
		animal.side_speed *= -0.35

func advance(delta: float) -> void:
	if not _ready_to_spawn or get_tree().paused:
		return
	if survival != null and (survival.game_over or survival.waiting_for_choice()):
		return
	var exits := []
	run_seconds += delta
	var exit_z: float = main.settings.belt_length * 0.5
	for animal in active:
		animal.advance(delta, main.settings.belt_speed)
		_confine(animal)
	_expire(exit_z, exits)
	spawn_delay -= delta
	while spawn_delay <= 0:
		var kind := _species()
		var extent: float = main.settings.belt_width * 0.5
		# Split a single uniform draw so clustering never changes the seeded
		# species or arrival times. Reflect pairs at the rails.
		var chance: float = main.settings.cluster_chance if can_cluster else 0.0
		var roll := rng.randf()
		var paired := roll < chance or chance == 1.0
		var x: float
		if paired:
			var spread := minf(extent, main.settings.impact_radius * 0.6)
			x = previous_x + lerpf(-spread, spread, roll / chance)
			if absf(x) > extent:
				x = signf(x) * (2.0 * extent - absf(x))
		else:
			x = remap(roll, chance, 1.0, -extent, extent)
		spawn_at(kind, Vector2(x, -exit_z))
		previous_x = x
		can_cluster = not paired
		spawn_delay += _interval()
	_extra_animals(delta, exit_z)
	_separate(delta)
	_expire(exit_z, exits)
	if not exits.is_empty():
		exits.sort_custom(func(a, b): return a.id < b.id)
		exits_resolved.emit(exits)
		for row in exits:
			target_escaped.emit(row.id, row.kind, row.remaining_hp)
			main.escaped.emit(row.id, row.remaining_hp)

# Independent phase and random stream keep baseline spawn times and parcels intact.
func _extra_animals(delta: float, exit_z: float) -> void:
	if survival == null or not survival.overdrive:
		return
	var width: float = main.settings.belt_width
	var share: float = combat.parcel_share(run_seconds)
	_bonus_phase += delta * survival.rules.arrival_boost() * (1.0 - share) / main.settings.spawn_interval
	while _bonus_phase >= 1.0:
		_bonus_phase -= 1.0
		var x := _bonus_rng.randf_range(-width * 0.5, width * 0.5)
		spawn_at(_animal_kind(_bonus_rng), Vector2(x, -exit_z), _bonus_rng)

func _expire(exit_z: float, exits: Array) -> void:
	for i in range(active.size()-1, -1, -1):
		var animal := active[i]
		if animal.position.z > exit_z and not protected_ids.has(animal.id):
			active.remove_at(i)
			exits.append({"id": animal.id, "kind": animal.kind, "remaining_hp": animal.remaining_hp,
				"is_parcel": animal.is_parcel, "theft": animal.theft,
				"position": Vector2(animal.position.x, exit_z)})
			animal.queue_free()

func _separate(delta: float) -> void:
	# Sweep by depth. Capped corrections dissipate overlap without storing energy.
	active.sort_custom(func(a: Pinata, b: Pinata): return a.position.z < b.position.z)
	var max_radius := 0.0
	for animal in active:
		max_radius = maxf(max_radius, animal.radius)
	for i in active.size():
		var a := active[i]
		for j in range(i+1, active.size()):
			var b := active[j]
			var offset := b.point() - a.point()
			if offset.y > maxf(1.8, a.radius + max_radius):
				break
			var gap := offset.length()
			var overlap := a.radius + b.radius - gap
			if overlap <= 0:
				continue
			var normal := offset / gap if gap > 0.0001 else Vector2.RIGHT
			var push := normal * minf(1.8 * delta, overlap * 0.45)
			var shift := Vector3(push.x, 0, push.y)
			a.position -= shift
			b.position += shift
			_confine(a)
			_confine(b)

# Call after survival.setup. The direct M02 resolver remains usable for fixtures.
func bind_combat(player: Node, production) -> void:
	bat = player
	survival = production
	bat.survival = survival
	if not bat.strike_contact.is_connected(resolve_impact):
		bat.strike_contact.connect(resolve_impact)
	bat.late_tap.connect(_upgrade)
	bat.window_closed.connect(_close)

func advance_production(delta: float) -> void:
	survival.advance(delta)

func resolve_impact(swing_id: int, center: Vector2, profile := {}) -> void:
	if swing_id <= last_swing or (survival != null and survival.game_over):
		return
	if not pending.is_empty():
		_close(last_swing)
	last_swing = swing_id
	var contact := profile.duplicate(true)
	contact.merge({"mode": &"smash", "radius": main.settings.impact_radius, "damage_multiplier": 1.0,
		"boosted": false, "late": false, "press_lead_s": -1.0,
		"effect_scale": 1.0, "overdrive": false, "triggers": []})
	contact.mode = &"smash"
	contact.swing_id = swing_id
	contact.center = center
	if survival != null:
		_offers_before = survival.progression.pending
		_level_before = survival.progression.level
		contact = survival.strike_profile(contact.mode, contact)
	var result := Strike.evaluate(active, main.settings, combat, contact)
	var can_upgrade: bool = bat != null and bat.late_open and not contact.boosted and bat.swing_id == swing_id
	if can_upgrade:
		var enhanced: Dictionary = bat.timed_profile(contact, 0.0)
		pending = result
		upgrade = Strike.evaluate(active, main.settings, combat, enhanced)
		for row in upgrade.hits:
			protected_ids[row.id] = true
	_apply(result, {})
	contact_feedback.emit(result.duplicate(true))
	if not can_upgrade:
		_settle(result)

func _upgrade(id: int, age: float) -> void:
	if pending.is_empty() or id != last_swing:
		return
	var previous := {}
	for row in pending.hits:
		previous[row.id] = row
	var final := upgrade
	final.press_lead_s = -age
	var extra := final.duplicate(true)
	extra.kills = []
	extra.cleared = []
	extra.hits = []
	extra.obstacles = []
	extra.useful_damage -= pending.useful_damage
	extra.excess -= pending.excess
	for row in final.hits:
		var prior: Dictionary = previous.get(row.id, {})
		if prior.get("destroyed", false):
			continue
		var change: Dictionary = row.duplicate()
		change.useful -= prior.get("useful", 0.0)
		change.before = prior.get("remaining_hp", row.before)
		change.applied -= prior.get("applied", 0.0)
		change.excess -= prior.get("excess", 0.0)
		extra.hits.append(change)
		if row.is_parcel:
			extra.obstacles.append(change)
		if row.destroyed:
			extra.kills.append(change)
	_apply(final, previous)
	upgrade_feedback.emit(extra)
	_settle(final)

func _close(id: int) -> void:
	if not pending.is_empty() and id == last_swing:
		_settle(pending)

func _apply(result: Dictionary, previous: Dictionary) -> void:
	var targets := {}
	for animal in active:
		targets[animal.id] = animal
	for row in result.hits:
		var animal: Pinata = targets.get(row.id)
		if animal == null:
			continue
		var prior: Dictionary = previous.get(row.id, {})
		if row.remaining_hp < animal.remaining_hp:
			animal.apply_remaining(row.remaining_hp)
		if row.destroyed:
			active.erase(animal)
			animal.hide()
			animal.queue_free()
		elif prior.is_empty():
			var offset: Vector2 = row.position - row.get("arc_from", result.center)
			animal.side_speed = clampf(animal.side_speed + 0.5 * offset.normalized().x, -1, 1)

func _settle(result: Dictionary) -> void:
	pending = {}
	upgrade = {}
	protected_ids.clear()
	counters.swings += 1
	if result.animal_hit:
		counters.contacts += 1
	for row in result.hits:
		if row.applied > 0:
			counters.hits += 1
			hit_resolved.emit(row.id, result.swing_id, row.before, row.applied, row.useful)
			main.damaged.emit(row.id, row.damage)
		if row.destroyed:
			counters.kills += 1
			main.destroyed.emit(row.id, row.kind, row.position, row.excess)
	result.counters = counters.duplicate()
	swing_resolved.emit(result)
	if survival != null:
		var earned: int = survival.progression.pending - _offers_before - (survival.progression.level - _level_before)
		if earned > 0:
			belt_reward.emit(result.swing_id, earned)

func snapshot() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var speed: float = main.settings.belt_speed
	var exit_z: float = main.settings.belt_length * 0.5
	for animal in active:
		rows.append({"id": animal.id, "kind": animal.kind, "weak": animal.weak,
			"is_parcel": animal.is_parcel,
			"position": animal.point(), "velocity": Vector2(animal.side_speed, speed),
			"remaining_hp": animal.remaining_hp, "max_hp": animal.max_hp,
			"exit_s": maxf(0, (exit_z - animal.position.z) / speed)})
	return rows
