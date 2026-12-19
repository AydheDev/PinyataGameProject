extends Node3D

const Pinata = preload("res://scripts/entities/pinata.gd")
const Animal = preload("res://scenes/entities/Pinata.tscn")
const Hit = preload("res://scripts/entities/hit.gd")


const Obstacle = preload("res://scenes/entities/Obstacle.tscn")
@export var combat: Resource = preload("res://resources/configuration/combat.tres")
var run_seconds := 0.0
signal swing_resolved(result: Dictionary)
signal target_escaped(id: int, kind: StringName, remaining_hp: float)
signal hit_resolved(id: int, swing_id: int, before: float, applied: float, useful: float)
@export var spawn_seed: int = 0
var rng := RandomNumberGenerator.new()
var main: Node
var active: Array[Pinata] = []
var next_id := 1
var last_swing := -1
var spawn_delay := 0.0
var previous_x := 0.0
var can_cluster := false

func setup(owner_main: Node) -> void:
	main = owner_main
	combat = combat.duplicate()
	if spawn_seed != 0:
		rng.seed = spawn_seed
	spawn_delay = _interval()

func _species() -> StringName:
	var obstacle: StringName = combat.obstacle_kind(rng.randf(), run_seconds)
	if obstacle != &"":
		return obstacle
	var s = main.settings
	var total: int = s.bird_weight + s.donkey_weight + s.turtle_weight
	if total == 0:
		return &"bird"
	var roll := rng.randi_range(0, total - 1)
	if roll < s.bird_weight:
		return &"bird"
	return &"donkey" if roll < s.bird_weight + s.donkey_weight else &"turtle"

func _interval() -> float:
	return main.settings.spawn_interval * rng.randf_range(0.35, 1.65)

func spawn_at(kind: StringName, point: Vector2) -> Pinata:
	var scene := Obstacle if kind in [&"positive", &"negative"] else Animal
	var animal := scene.instantiate() as Pinata
	add_child(animal)
	animal.configure(next_id, kind, main.settings, point, rng.randf_range(-0.65, 0.65), combat)
	animal.side_speed = rng.randf_range(-0.35, 0.35)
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
	run_seconds += delta
	var exit_z: float = main.settings.belt_length * 0.5
	for animal in active:
		animal.advance(delta, main.settings.belt_speed)
		_confine(animal)
	_expire(exit_z)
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
	_separate(delta)
	_expire(exit_z)

func _expire(exit_z: float) -> void:
	for i in range(active.size()-1, -1, -1):
		var animal := active[i]
		if animal.position.z > exit_z:
			active.remove_at(i)
			animal.queue_free()
			target_escaped.emit(animal.id, animal.kind, animal.remaining_hp)
			main.escaped.emit(animal.id, animal.remaining_hp)

func _separate(delta: float) -> void:
	# Sweep by depth. Capped corrections dissipate overlap without storing energy.
	active.sort_custom(func(a: Pinata, b: Pinata): return a.position.z < b.position.z)
	for i in active.size():
		var a := active[i]
		for j in range(i+1, active.size()):
			var b := active[j]
			var offset := b.point() - a.point()
			if offset.y > 1.8:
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

func resolve_impact(swing_id: int, center: Vector2, profile := {}) -> void:
	if swing_id <= last_swing:
		return
	last_swing = swing_id
	var radius: float = profile.get("radius", main.settings.impact_radius)
	var multiplier: float = profile.get("damage_multiplier", 1.0)
	var result := {"swing_id": swing_id, "center": center, "radius": radius,
		"boosted": profile.get("boosted", false), "press_lead_s": profile.get("press_lead_s", -1.0),
		"max_damage": main.settings.damage_at(0.0) * multiplier, "useful_damage": 0.0, "excess": 0.0,
		"kills": [], "obstacles": []}
	var outcomes: Array[Dictionary] = []
	for i in range(active.size()-1, -1, -1):
		var animal := active[i]
		var point := animal.point()
		var distance := center.distance_to(point)
		var applied := Hit.strike_damage(main.settings, combat, animal.kind, distance, radius, multiplier)
		if applied <= 0:
			continue
		var before := animal.remaining_hp
		var pose: Transform3D = animal.get_node("Visual").global_transform
		var normalized := animal.hit(applied)
		var useful := before - animal.remaining_hp
		var excess := maxf(0, applied - before)
		var row := {"id": animal.id, "kind": animal.kind, "position": point, "visual_transform": pose,
			"before": before, "max_hp": animal.max_hp, "remaining_hp": animal.remaining_hp,
			"applied": applied, "useful": useful, "excess": excess, "damage": normalized,
			"distance": distance, "direct": distance <= Vector2(combat.direct_radius, 0).x,
			"destroyed": animal.remaining_hp == 0}
		result.useful_damage += useful
		result.excess += excess
		outcomes.append(row)
		if animal.remaining_hp == 0:
			active.remove_at(i)
			animal.queue_free()
		else:
			animal.side_speed = clampf(animal.side_speed + 0.5 * (point - center).normalized().x, -1, 1)
	# Commit every HP change and removal before any subscriber sees the swing.
	outcomes.sort_custom(func(a, b): return a.id < b.id if a.distance == b.distance else a.distance < b.distance)
	for row in outcomes:
		if row.destroyed:
			result.kills.append(row)
		if row.kind in [&"positive", &"negative"]:
			result.obstacles.append(row)
	for row in outcomes:
		hit_resolved.emit(row.id, swing_id, row.before, row.applied, row.useful)
		main.damaged.emit(row.id, row.damage)
		if row.destroyed:
			main.destroyed.emit(row.id, row.kind, row.position, row.excess)
	swing_resolved.emit(result)

func snapshot() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var speed: float = main.settings.belt_speed
	var exit_z: float = main.settings.belt_length * 0.5
	for animal in active:
		rows.append({"id": animal.id, "kind": animal.kind, "weak": animal.weak,
			"position": animal.point(), "velocity": Vector2(animal.side_speed, speed),
			"remaining_hp": animal.remaining_hp, "max_hp": animal.max_hp,
			"exit_s": maxf(0, (exit_z - animal.position.z) / speed)})
	return rows
