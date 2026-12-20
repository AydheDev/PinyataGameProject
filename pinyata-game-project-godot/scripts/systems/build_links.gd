extends RefCounted
## Pure deck queries. Recipes consume no rolls and never change eligibility.
const MAX_JUMPS := 4
const MAX_EXTRAS := 3
const MAX_CANDY := 10

static func names(config: Resource, ranks: Dictionary) -> PackedStringArray:
	var result := PackedStringArray()
	for pair in config.synergies:
		if pair != null and pair.active(ranks):
			result.append(pair.title)
	return result

static func hint(config: Resource, ranks: Dictionary, id: StringName) -> Dictionary:
	if ranks.get(id, 0) > 0:
		return {}
	var fallback := {}
	for pair in config.synergies:
		if pair == null:
			continue
		var other: StringName = pair.partner(id)
		if other == &"" or other == id:
			continue
		if ranks.get(other, 0) > 0:
			return {"link": pair.title, "hint": pair.benefit(), "unlocks": true}
		for perk in config.perks:
			if perk.id == other:
				fallback = {"link": pair.title, "hint": "Pair with " + perk.title, "unlocks": false}
	return fallback

static func profile(config: Resource, ranks: Dictionary, triggers: Array) -> Dictionary:
	var result := {"jumps": 0, "reach_m": 0.0, "damage": 0.0, "candy": 0}
	for pair in config.synergies:
		if pair == null or not pair.active(ranks):
			continue
		if pair.on_trigger and pair.first not in triggers and pair.second not in triggers:
			continue
		if pair.jumps > 0 and is_finite(pair.reach_m) and is_finite(pair.damage) and pair.reach_m > 0 and pair.damage > 0:
			result.jumps = mini(MAX_JUMPS, result.jumps + clampi(pair.jumps, 0, MAX_JUMPS))
			result.reach_m = maxf(result.reach_m, minf(pair.reach_m, 8.0))
			result.damage = maxf(result.damage, minf(pair.damage, 10.0))
		result.candy = mini(MAX_CANDY, result.candy + clampi(pair.candy_per_extra, 0, MAX_CANDY))
	return result
