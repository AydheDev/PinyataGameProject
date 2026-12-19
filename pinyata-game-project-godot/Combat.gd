extends Resource
## Shared by live impacts and the playtest estimate. Only the latter uses
## projected motion, and never changes the scene or the random stream.

@export_range(0.1, 20.0) var base_damage := 3.0
@export_range(0.1, 5.0) var power := 1.0
@export_range(0.01, 1.0) var edge_fraction := 0.2
@export_range(0.1, 4.0) var falloff_exponent := 1.0
@export_range(0.0, 1.0) var risk_limit := 0.1
@export_range(0.0, 0.4) var max_shake := 0.15


func strength(distance: float, radius: float) -> float:
	if distance > radius + 0.000001:
		return 0.0
	var ratio := clampf(distance / radius, 0.0, 1.0)
	return lerpf(1.0, edge_fraction, pow(ratio, falloff_exponent))


func _useful(toy, hp: float, distance: float, radius: float) -> float:
	var weight := strength(distance, radius)
	if weight <= 0.0:
		return 0.0
	return hp if toy.weak else minf(hp, weight * base_damage * power)


# Consider only today's live targets. Model the reachable rectangle on
# the next beat, then allow a full traverse on each subsequent beat.
func estimate(toys: Array, bat, speed: float, exit_z: float, limit: Vector2, step: float) -> Dictionary:
	var hp: Array[float] = []
	var points: Array[Vector2] = []
	var total := 0.0
	var last_exit := 0.0
	for toy in toys:
		hp.append(toy.remaining_hp())
		total += toy.remaining_hp()
		points.append(Vector2(toy.position.x, toy.position.z))
		last_exit = maxf(last_exit, (exit_z - toy.position.z) / speed)

	var first: float = bat.until_impact()
	var first_tick := ceilf((first - 0.000001) / step) * step
	var low: Vector2 = bat.projected_center(-limit, first_tick)
	var high: Vector2 = bat.projected_center(limit, first_tick)
	var radius: float = bat.radius
	for beat in range(1 + floori(last_exit / bat.period)):
		var travel := speed * ceilf((first + beat * bat.period - 0.000001) / step) * step
		var live: Array[int] = []
		for i in range(points.size()):
			if hp[i] > 0.0 and points[i].y + travel <= exit_z:
				live.append(i)
		if live.is_empty():
			break

		# Greedy search over single targets and close pair midpoints.
		var shift := Vector2(0, travel)
		var best := Vector2.ZERO
		var best_score := 0.0
		for i in live:
			for j in live:
				if j < i or points[i].distance_to(points[j]) > radius * 2.0:
					continue
				var aim := (points[i].lerp(points[j], 0.5) + shift).clamp(low, high)
				var score := 0.0
				for k in live:
					var hit := _useful(toys[k], hp[k], aim.distance_to(points[k] + shift), radius)
					var urgent: bool = points[k].y + travel + speed * bat.period > exit_z
					score += hit * (1.5 if urgent else 1.0)
				if score > best_score:
					best_score = score
					best = aim
		if best_score > 0.0:
			for k in live:
				hp[k] -= _useful(toys[k], hp[k], best.distance_to(points[k] + shift), radius)
		low = -limit
		high = limit

	var escaped := 0.0
	for amount in hp:
		escaped += amount
	var fraction := escaped / total if total > 0.0 else 0.0
	var status := "Manageable"
	if fraction > risk_limit:
		status = "Overloaded"
	elif fraction > 0.0:
		status = "At risk"
	return {"total": total, "damage": total - escaped, "escaped": escaped, "fraction": fraction, "status": status}
