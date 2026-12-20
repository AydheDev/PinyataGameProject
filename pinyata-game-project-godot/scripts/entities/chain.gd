extends RefCounted
## One path per timed swing. This function owns no nodes, clocks or random streams.
const Links = preload("res://scripts/systems/build_links.gd")
const Hit = preload("res://scripts/entities/hit.gd")

static func trace(build: Dictionary, start: Vector2, pool: Array) -> Array[Dictionary]:
	var arcs: Array[Dictionary] = []
	var visited := {}
	var origin := start
	for i in clampi(build.get("jumps", 0), 0, Links.MAX_JUMPS):
		var best := {}
		var nearest: float = Vector2(build.reach_m, 0).x
		for candidate in pool:
			if visited.has(candidate.id):
				continue
			var distance := origin.distance_to(candidate.position)
			if distance < nearest or (distance == nearest and (best.is_empty() or candidate.id < best.id)):
				best = candidate
				nearest = distance
		if best.is_empty():
			break
		visited[best.id] = true
		var useful := Hit.useful_damage(best.hp, build.damage, best.weak)
		arcs.append({"id": best.id, "from": origin, "distance": nearest, "useful": useful})
		if useful < best.hp:
			break
		origin = best.position
	return arcs
