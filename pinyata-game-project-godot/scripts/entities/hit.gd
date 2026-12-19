extends RefCounted

# Gameplay coordinates are Vector2 (float32). Compare using the radius in
# that same representation, then evaluate the foundation curve in float64.
static func applied_at(settings: Resource, distance_m: float) -> float:
	if distance_m > Vector2(settings.impact_radius, 0).x:
		return 0.0
	return settings.damage_at(minf(distance_m, settings.impact_radius))

static func strike_damage(settings: Resource, tuning: Resource, kind: StringName, distance_m: float, radius: float, multiplier: float) -> float:
	if distance_m > Vector2(radius, 0).x:
		return 0.0
	var fraction := clampf(distance_m / radius, 0, 1)
	var damage: float = settings.damage_at(fraction * settings.impact_radius)
	if kind == &"negative" and distance_m > Vector2(tuning.direct_radius, 0).x:
		# The area bonus increases reach. A graze never inherits the power strike multiplier.
		return damage * tuning.graze_fraction
	return damage * multiplier

static func useful_damage(before: float, applied: float, weak: bool) -> float:
	if applied <= 0:
		return 0.0
	return before if weak else minf(before, applied)
