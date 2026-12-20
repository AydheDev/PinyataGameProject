extends RefCounted

const Bat = preload("res://scripts/player/bat.gd")
const Hit = preload("res://scripts/entities/hit.gd")
const Chain = preload("res://scripts/entities/chain.gd")
const Settings = preload("res://scripts/core/settings.gd")
const DEFAULT_COMBAT = preload("res://resources/configuration/combat.tres")
const MAX_SWINGS := 128
const MAX_CHECKS := 32000
const SIDE_DRAG := 3.5

# Each row is read once. Keep expired HP for accounting, outside the aim pool.
class Target:
	var id: int
	var hp: float
	var weak: bool
	var origin: Vector2
	var velocity: Vector2
	var deadline: float
	var point: Vector2

	func _init(row: Dictionary) -> void:
		id = row.id
		hp = row.remaining_hp
		weak = row.weak
		origin = row.position
		velocity = row.velocity
		deadline = row.exit_s

	func useful(s: Settings, center: Vector2, radius: float, multiplier: float, combat: Resource) -> float:
		# Only animals enter the required-HP pool. They share the normal strike curve.
		var applied := Hit.strike_damage(s, combat, &"animal", center.distance_to(point), radius, multiplier)
		return Hit.useful_damage(hp, applied, weak)

static func load_ratio(total: float, useful: float) -> float:
	if total <= 0:
		return 0.0
	return total / useful if useful > 0 else INF

static func classify(fraction: float, limit: float) -> String:
	if fraction <= 0.0:
		return "Manageable"
	return "At risk" if fraction <= limit else "Overloaded"

# Sample across the depth-sorted population. For smaller groups also try
# midpoints, so two birds more than one radius apart can share a hit.
static func _aims(active: Array[Target], motion: Dictionary) -> Array[Vector2]:
	var aims: Array[Vector2] = [motion.target]
	var count := active.size()
	var budget := 12 if count <= 24 else (6 if count <= 100 else 3)
	var samples := mini(count, budget)
	for i in samples:
		var index := roundi(i * (count - 1.0) / maxi(1, samples - 1))
		var point := active[index].point
		aims.append(point)
		if count <= 24 and i > 0:
			aims.append((point + aims[-2]) * 0.5)
	return aims

# Evaluate alternative held pointers from the SAME state. Advance only
# the winning trajectory. Even a miss carries its velocity to the next hit.
static func _choose(active: Array[Target], motion: Dictionary, dt: float,
		aims: Array[Vector2], settings: Settings, radius: float, multiplier: float, combat: Resource) -> Dictionary:
	var best := {}
	var highest := -1.0
	var nearest := INF
	var radius_squared := Vector2(radius, 0).length_squared()
	for aim in aims:
		var trial := Bat.predict(motion, aim, dt)
		var center: Vector2 = trial.position
		var score := 0.0
		var gap := INF
		for target in active:
			var distance_squared := center.distance_squared_to(target.point)
			gap = minf(gap, distance_squared)
			# Leave borderline distances to the live float32 hit rule.
			if distance_squared <= radius_squared * 1.000001:
				score += target.useful(settings, center, radius, multiplier, combat)
		if score > highest or (score == highest and gap < nearest):
			best = trial
			highest = score
			nearest = gap
	return best

static func forecast(settings: Settings, bat: Dictionary, rows: Array,
		trace := false, combat: Resource = DEFAULT_COMBAT, predict := Callable()) -> Dictionary:
	var active: Array[Target] = []
	var total := 0.0
	var maximum := 0.0
	var bonus_hp := 0.0
	for row in rows:
		if row.get("is_parcel", row.get("kind", &"") == &"positive"):
			bonus_hp += row.remaining_hp
			continue
		total += row.remaining_hp
		maximum += row.max_hp
		if row.remaining_hp > 0:
			active.append(Target.new(row))
	var initial := active.duplicate()
	var motion := bat.duplicate()
	var previous := 0.0
	var swings := 0
	var checks := 0
	var limited := false
	var contacts: Array[Dictionary] = []
	var at := Bat.contact_time(bat, 0)
	while not active.is_empty():
		var drift := (1.0 - exp(-SIDE_DRAG * at)) / SIDE_DRAG
		var kept := 0
		for target in active:
			# Match Bat.advance's tolerance for fractional clock arithmetic.
			if target.hp <= 0 or at > target.deadline + 1e-9:
				continue
			target.point = target.origin + target.velocity * Vector2(drift, at)
			active[kept] = target
			kept += 1
		active.resize(kept)
		if kept == 0:
			break
		var aims := _aims(active, motion)
		var cost := (aims.size() + 1) * kept
		if swings >= MAX_SWINGS or checks + cost > MAX_CHECKS:
			limited = true
			break
		var boosted: bool = swings == 0 and bat.get("armed", false)
		var radius: float = bat.get("move_radius", settings.impact_radius)
		var multiplier: float = bat.get("move_damage_multiplier", 1.0)
		var links := {}
		if boosted:
			radius = bat.get("radius", radius * combat.boosted_radius)
			multiplier *= combat.boosted_damage
		if predict.is_valid():
			var stats: Dictionary = predict.call(at, false)
			if boosted:
				links = stats.get("links", {})
			radius *= stats.radius
			multiplier *= stats.damage
		motion = _choose(active, motion, at - previous, aims, settings, radius, multiplier, combat)
		var hit := false
		var source: Target
		var pool := []
		var by_id := {}
		for target in active:
			var amount := target.useful(settings, motion.position, radius, multiplier, combat)
			hit = hit or amount > 0
			target.hp -= amount
			if links.get("jumps", 0) > 0:
				if amount <= 0:
					pool.append({"id": target.id, "position": target.point, "hp": target.hp, "weak": target.weak})
					by_id[target.id] = target
				elif target.hp <= 0:
					var distance := target.point.distance_to(motion.position)
					if source == null or distance < source.point.distance_to(motion.position) or (
							distance == source.point.distance_to(motion.position) and target.id < source.id):
						source = target
		if source != null:
			for arc in Chain.trace(links, source.point, pool):
				by_id[arc.id].hp -= arc.useful
		if trace:
			contacts.append({"time": at, "center": motion.position, "aim": motion.target,
				"velocity": motion.velocity, "boosted": boosted, "radius": radius,
				"damage_multiplier": multiplier})
		previous = at
		swings += 1
		if predict.is_valid():
			var next: Dictionary = predict.call(at, hit)
			at += next.interval_s
		else:
			at = Bat.contact_time(bat, swings)
		checks += cost

	var escaped := 0.0
	var hp_by_id := {}
	for target in initial:
		escaped += target.hp
		if trace:
			hp_by_id[target.id] = target.hp
	var fraction := escaped / total if total > 0 else 0.0
	# Active HP divided by useful damage reachable before these targets exit.
	var useful := total - escaped
	var result := {"remaining_hp": total, "max_hp": maximum, "achievable": useful,
		"load_ratio": load_ratio(total, useful), "negative_hp": 0.0, "bonus_hp": bonus_hp,
		"escaping": escaped, "fraction": fraction, "spoiled_hp": 0.0,
		"pressure": classify(fraction, settings.at_risk_fraction),
		"swings": swings, "checks": checks, "limited": limited}
	if trace:
		result.contacts = contacts
		result.hp_by_id = hp_by_id
	return result
