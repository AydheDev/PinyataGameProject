extends RefCounted

const Hit = preload("res://scripts/entities/hit.gd")
const Chain = preload("res://scripts/entities/chain.gd")

static func _row(animal: Node3D, distance: float, applied: float) -> Dictionary:
	var before: float = animal.remaining_hp
	var useful := Hit.useful_damage(before, applied, animal.weak)
	var remaining := maxf(0, before - useful)
	return {"id": animal.id, "kind": animal.kind, "position": animal.point(),
		"visual_transform": animal.visual.global_transform,
		"is_parcel": animal.is_parcel, "reward": animal.reward,
		"before": before, "max_hp": animal.max_hp,
		"applied": applied, "useful": useful, "excess": maxf(0, applied - before),
		"remaining_hp": remaining, "damage": clampf(1.0 - remaining / animal.max_hp, 0, 1),
		"distance": distance, "destroyed": remaining == 0}

# Compute both possible outcomes at contact, before movement, perks, power,
# spawns or exits can change the targets. Rows contain only copied values.
static func evaluate(active: Array, settings: Resource, combat: Resource, profile: Dictionary) -> Dictionary:
	var result := profile.duplicate(true)
	result.merge({"kills": [], "obstacles": [], "hits": [], "cleared": [],
		"useful_damage": 0.0, "excess": 0.0, "animal_hit": false,
		"max_damage": settings.damage_at(0.0) * profile.damage_multiplier})
	var center: Vector2 = profile.center
	var build: Dictionary = profile.get("links", {})
	var can_chain: bool = profile.get("boosted", false) and build.get("jumps", 0) > 0
	var pool := []
	var by_id := {}
	result.chain_hits = 0
	result.chain_kills = 0
	for animal in active:
		var position: Vector2 = animal.point()
		var distance := center.distance_to(position)
		if distance > Vector2(profile.radius, 0).x:
			if can_chain and not animal.is_parcel:
				pool.append({"id": animal.id, "position": position, "hp": animal.remaining_hp, "weak": animal.weak})
				by_id[animal.id] = animal
			continue
		var applied := Hit.strike_damage(settings, combat, animal.kind, distance, profile.radius, profile.damage_multiplier)
		if applied <= 0:
			continue
		result.hits.append(_row(animal, distance, applied))
	result.hits.sort_custom(func(a, b): return a.id < b.id if a.distance == b.distance else a.distance < b.distance)
	# The closest direct animal kill seeds one bounded chain. Secondary hits
	# are part of this contact, including its frozen late-tap alternative.
	if not pool.is_empty():
		var seed_hit := {}
		for row in result.hits:
			if row.destroyed and not row.is_parcel:
				seed_hit = row
				break
		if not seed_hit.is_empty():
			for arc in Chain.trace(build, seed_hit.position, pool):
				var linked := _row(by_id[arc.id], arc.distance, build.damage)
				linked.arc_from = arc.from
				result.hits.append(linked)
				result.chain_hits += 1
				result.chain_kills += int(linked.destroyed)
	for row in result.hits:
		result.useful_damage += row.useful
		result.excess += row.excess
		if row.destroyed:
			result.kills.append(row)
		if row.is_parcel:
			result.obstacles.append(row)
		else:
			result.animal_hit = true
	return result
