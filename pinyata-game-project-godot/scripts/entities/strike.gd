extends RefCounted

const Hit = preload("res://scripts/entities/hit.gd")

# Compute both possible outcomes at contact, before movement, perks, power,
# spawns or exits can change the targets. Rows contain only copied values.
static func evaluate(active: Array, settings: Resource, combat: Resource, profile: Dictionary) -> Dictionary:
	var result := profile.duplicate(true)
	result.merge({"kills": [], "obstacles": [], "hits": [], "cleared": [],
		"useful_damage": 0.0, "excess": 0.0, "animal_hit": false,
		"max_damage": settings.damage_at(0.0) * profile.damage_multiplier})
	var center: Vector2 = profile.center
	for animal in active:
		var position: Vector2 = animal.point()
		var distance := center.distance_to(position)
		if distance > Vector2(profile.radius, 0).x:
			continue
		var applied := Hit.strike_damage(settings, combat, animal.kind, distance, profile.radius, profile.damage_multiplier)
		if applied <= 0:
			continue
		var before: float = animal.remaining_hp
		var useful := Hit.useful_damage(before, applied, animal.weak)
		var remaining := maxf(0, before - useful)
		var row := {"id": animal.id, "kind": animal.kind, "position": position,
			"visual_transform": animal.get_node("Visual").global_transform,
			"before": before, "max_hp": animal.max_hp,
			"applied": applied, "useful": useful, "excess": maxf(0, applied - before),
			"remaining_hp": remaining, "damage": clampf(1.0 - remaining / animal.max_hp, 0, 1),
			"distance": distance, "destroyed": remaining == 0}
		result.hits.append(row)
	result.hits.sort_custom(func(a, b): return a.id < b.id if a.distance == b.distance else a.distance < b.distance)
	for row in result.hits:
		result.useful_damage += row.useful
		result.excess += row.excess
		if row.destroyed:
			result.kills.append(row)
		if row.kind == &"positive":
			result.obstacles.append(row)
		else:
			result.animal_hit = true
	return result
