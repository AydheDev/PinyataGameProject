extends RefCounted

const Config = preload("res://scripts/systems/progression_settings.gd")
const Links = preload("res://scripts/systems/build_links.gd")
const OFFER_SIZE := 3
# Leave room for the next threshold and level even at the integer limit.
const MAX_XP := 9223372036854775807 - Config.COST_LIMIT
var config: Config
var xp := 0
var level := 1
var level_floor := 0
var next_level_xp: int
var pending := 0
var choices: Array[Dictionary] = []
var ranks := {}
var hits := {"player": 0, "bat": 0, "smash": 0}
var _rng := RandomNumberGenerator.new()

func _init(settings: Config, seed_value: int) -> void:
	config = settings
	next_level_xp = config.cost(level)
	_rng.seed = seed_value

func earn(points: int, extra_choices := 0) -> void:
	xp += clampi(points, 0, MAX_XP - xp)
	pending += clampi(extra_choices, 0, MAX_XP - pending)
	while xp >= next_level_xp:
		var cost := config.cost(level + 1)
		var awards := 1
		if cost == config.ceiling():
			# Past the plateau even a very large award takes a single step.
			@warning_ignore("integer_division")
			awards += (xp - next_level_xp) / cost
		level += awards
		next_level_xp += awards * cost
		level_floor = next_level_xp - cost
		pending += mini(awards, MAX_XP - pending)
	_offer()

func eligibility_reason(perk: Resource) -> String:
	if perk.scope not in ["player", "bat", "smash"]:
		return "Unsupported scope"
	if ranks.get(perk.id, 0) >= perk.limit:
		return "Rank limit reached"
	for tag in perk.tags:
		if not config.tag_limits.has(tag):
			continue
		var used := 0
		for other in config.perks:
			if other.tags.has(tag):
				used += int(ranks.get(other.id, 0))
		if used >= config.tag_limits[tag]:
			return "%s limit reached" % tag.capitalize()
	return ""

func _eligible(perk: Resource) -> bool:
	return eligibility_reason(perk).is_empty()

func draw_weight(perk: Resource) -> float:
	if not _eligible(perk):
		return 0.0
	var tag: String = perk.tags[0] if not perk.tags.is_empty() else ""
	# Normalize against the original group so adding variants doesn't make
	# that group more common, and even a lone perk loses weight with rank.
	var baseline := 0.0
	for other in config.perks:
		var group: String = other.tags[0] if not other.tags.is_empty() else ""
		if group == tag:
			baseline += other.weight
	if baseline <= 0:
		return 0.0
	return maxf(0, config.tag_weights.get(tag, 1.0)) * perk.weight / baseline * pow(config.repeat_factor, ranks.get(perk.id, 0))

func draw_pool() -> Dictionary:
	var pool: Array[Resource] = []
	var weights := PackedFloat32Array()
	for perk in config.perks:
		var weight := draw_weight(perk)
		if weight > 0:
			weights.append(weight)
			# rand_weighted consumes float32. Deep recurrence can round to zero.
			if weights[-1] == 0:
				weights.resize(weights.size() - 1)
			else:
				pool.append(perk)
	return {"perks": pool, "weights": weights}

func _offer() -> void:
	if pending <= 0 or not choices.is_empty():
		return
	var draw := draw_pool()
	var pool: Array[Resource] = draw.perks
	var weights: PackedFloat32Array = draw.weights
	# Offer the remaining legal cards, then let XP continue without a modal.
	if pool.is_empty():
		pending = 0
		return
	for i in mini(OFFER_SIZE, pool.size()):
		var index := _rng.rand_weighted(weights)
		weights.remove_at(index)
		var perk: Resource = pool.pop_at(index)
		choices.append({"id": perk.id, "title": perk.title, "description": perk.description,
			"scope": perk.scope, "rank": ranks.get(perk.id, 0) + 1, "limit": perk.limit})
		choices.back().merge(Links.hint(config, ranks, perk.id))

func active_links() -> PackedStringArray:
	return Links.names(config, ranks)

func choose(id: StringName) -> bool:
	for card in choices:
		if card.id == id:
			ranks[id] = card.rank
			pending -= 1
			choices.clear()
			_offer()
			return true
	return false

func lineage(mode: StringName) -> Array[String]:
	var chain: Array[String] = []
	var node := String(mode)
	while not node.is_empty() and not chain.has(node):
		chain.push_front(node)
		node = config.parents.get(node, "")
	return chain

func record_hit(mode: StringName, counters: Dictionary) -> void:
	for scope in lineage(mode):
		counters[scope] = counters.get(scope, 0) + 1

# Each child inherits the parent's result. Sum additions before multiplying
# within each scope, using catalogue order even when picks came in another order.
func stats(mode: StringName, counters: Dictionary, preview_id: StringName = &"") -> Dictionary:
	var values := {"damage": 1.0, "radius": 1.0, "speed": 1.0, "effect": 1.0, "points": 1.0}
	var found := preview_id == &""
	var triggers := []
	for scope in lineage(mode):
		var factors := {}
		for perk in config.perks:
			if perk.scope != scope:
				continue
			var count: int = ranks.get(perk.id, 0)
			if perk.id == preview_id and _eligible(perk):
				found = true
				count += 1
			if count <= 0:
				continue
			if perk.every > 0:
				if (counters.get(scope, 0) + 1) % perk.every != 0:
					continue
				triggers.append(perk.id)
			for key in perk.add:
				values[key] += perk.add[key] * count
			for key in perk.multiply:
				factors[key] = factors.get(key, 1.0) * pow(perk.multiply[key], count)
		for key in factors:
			values[key] *= factors[key]
	values.triggers = triggers
	return values if found else {}
