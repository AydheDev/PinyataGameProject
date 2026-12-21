extends RefCounted

const Progression = preload("res://scripts/systems/progression.gd")
const Survival = preload("res://scripts/systems/survival.gd")
const Links = preload("res://scripts/systems/build_links.gd")

static func build_errors(config: Resource, ranks: Dictionary) -> PackedStringArray:
	var errors := PackedStringArray()
	var used := {}
	var known := {}
	for card in config.perks:
		known[String(card.id)] = true
		var count: Variant = ranks.get(card.id, 0)
		if typeof(count) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(count) or count != floor(count) or count < 0 or count > card.limit:
			errors.append("%s needs an integer rank from 0 to %d." % [card.title, card.limit])
			continue
		for tag in card.tags:
			used[tag] = used.get(tag, 0) + int(count)
	for key in ranks:
		if not known.has(key):
			errors.append("Unknown card ID: " + str(key))
	for tag in config.tag_limits:
		if used.get(tag, 0) > config.tag_limits[tag]:
			errors.append("%s uses %d ranks, limit %d." % [tag, used[tag], config.tag_limits[tag]])
	return errors

# Sum the conditional probability of each possible ordering. A selected card
# leaves the pool, so its probability is added exactly once along each path.
static func _visit(weights: PackedFloat32Array, positions: Array, slot: int, mass: float) -> void:
	if slot == Progression.OFFER_SIZE:
		return
	var total := 0.0
	for weight in weights:
		total += weight
	if total == 0:
		return
	for i in weights.size():
		var weight := weights[i]
		if weight <= 0:
			continue
		var probability := mass * weight / total
		positions[i][slot] += probability
		weights[i] = 0.0
		_visit(weights, positions, slot + 1, probability)
		weights[i] = weight

static func _state(data: Dictionary, ranks: Dictionary, hits: int, overdrive: bool) -> Survival:
	var state := Survival.new()
	state.rules = data.survival
	state.progression = Progression.new(data.progression, 1)
	for key in ranks:
		if ranks[key] > 0:
			state.progression.ranks[StringName(key)] = int(ranks[key])
	for scope in state.progression.lineage(&"smash"):
		state.progression.hits[scope] = hits
	state.overdrive = overdrive
	state._base_beat = data.defaults.swing_interval
	return state

static func _profile(data: Dictionary, state: Survival) -> Dictionary:
	var stats := state.effective_stats()
	var bat := state.effective_stats(&"bat")
	stats.interval_s = bat.interval_s
	stats.speed = bat.speed
	stats.center_damage = data.defaults.damage_at(0) * stats.damage
	stats.radius_m = data.defaults.impact_radius * stats.radius
	stats.timed_damage = stats.center_damage * data.combat.boosted_damage
	stats.timed_radius_m = stats.radius_m * data.combat.boosted_radius
	stats.links = state.progression.active_links()
	stats.link_effect = Links.profile(data.progression, state.progression.ranks, stats.triggers)
	stats.actors = {}
	for prefix in data:
		if not prefix.begins_with("actor."):
			continue
		var actor: Resource = data[prefix]
		stats.actors[String(actor.id)] = {
			"hp": data.defaults.spawn_health(actor.base_hp), "weak": actor.weak,
			"reward": actor.reward if actor.is_parcel else roundi(actor.reward * stats.points),
			"theft": 0 if actor.is_parcel else actor.theft}
	return stats

static func calculate(data: Dictionary, ranks: Dictionary, hits: int, overdrive: bool) -> Dictionary:
	var errors := build_errors(data.progression, ranks)
	if hits < 0 or hits > 2147483647:
		errors.append("Completed contacts must be between 0 and 2147483647.")
	if not errors.is_empty():
		return {"ok":false, "errors":errors, "cards":[]}
	var state := _state(data, ranks, hits, overdrive)
	var p := state.progression
	var pool := p.draw_pool()
	var positions := []
	for i in pool.perks.size():
		var row := []
		row.resize(Progression.OFFER_SIZE)
		row.fill(0.0)
		positions.append(row)
	_visit(pool.weights, positions, 0, 1.0)
	var bonus: float = data.survival.belt_reward_chance
	var cards := []
	for perk in data.progression.perks:
		var index: int = pool.perks.find(perk)
		var reason := p.eligibility_reason(perk)
		var chance := 0.0
		var slots := []
		slots.resize(Progression.OFFER_SIZE)
		slots.fill(0.0)
		var preview := {}
		var rank: int = p.ranks.get(perk.id, 0)
		if index >= 0:
			slots = positions[index]
			for probability in slots:
				chance += probability
			chance = clampf(chance, 0, 1)
			p.ranks[perk.id] = rank + 1
			preview = _profile(data, state)
			p.ranks[perk.id] = rank
		elif reason.is_empty():
			reason = "Card weight is zero" if perk.weight == 0 else "Effective draw weight is zero"
		cards.append({"id":String(perk.id), "title":perk.title, "rank":rank, "limit":perk.limit,
			"description":perk.description, "tags":Array(perk.tags), "every":perk.every,
			"eligible":index >= 0, "reason":reason, "weight":pool.weights[index] if index >= 0 else 0.0,
			"first_chance":slots[0], "slots":slots, "chance":chance, "extra_chance":chance,
			"parcel_chance":bonus * chance, "preview":preview, "hint":Links.hint(p.config, p.ranks, perk.id)})
	return {"ok":true, "errors":errors, "cards":cards, "stats":_profile(data, state),
		"links":p.active_links(), "method":"Exact weighted enumeration without replacement",
		"offer_size":mini(Progression.OFFER_SIZE, pool.perks.size()), "bonus_chance":bonus,
		"bonus_offer_chance":bonus if not pool.perks.is_empty() else 0.0}

static func previews(data: Dictionary, id: String, ranks: Dictionary, hits: int, overdrive: bool) -> Array:
	var rows := []
	var selected := ranks.duplicate()
	var perk: Resource = data["perk." + id]
	for rank in range(perk.limit + 1):
		selected[id] = rank
		var errors := build_errors(data.progression, selected)
		var stats := {}
		var triggered := {}
		var next_hit := 0
		if errors.is_empty():
			stats = _profile(data, _state(data, selected, hits, overdrive))
			if perk.every > 0 and rank > 0:
				next_hit = hits + perk.every - hits % perk.every
				triggered = _profile(data, _state(data, selected, next_hit - 1, overdrive))
				if id not in triggered.triggers:
					next_hit = 0
					triggered = {}
		rows.append({"rank":rank, "ok":errors.is_empty(), "errors":errors, "stats":stats,
			"next_trigger_hit":next_hit, "trigger_stats":triggered})
	return rows
