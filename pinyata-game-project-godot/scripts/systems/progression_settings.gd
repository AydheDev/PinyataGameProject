extends Resource

const COST_LIMIT := 100000
const Synergy = preload("res://scripts/systems/synergy.gd")

@export_group("Experience")
@export_range(1, 10000) var first_cost := 160
@export_range(1, 100000) var max_cost := 12000
## Number of cost increases after the first award, then in the middle phase.
@export_range(0, 50) var early_steps := 3
@export_range(0, 50) var middle_steps := 4
## Per-step factors. Round only the final cost to avoid cumulative drift.
@export_range(1.01, 3.0, 0.01) var early_growth := 1.80
@export_range(1.01, 3.0, 0.01) var middle_growth := 1.55
@export_range(1.01, 3.0, 0.01) var late_growth := 1.32

@export_group("Archived curve")
@export var legacy_curve := false
@export_range(1, 1000) var cost_growth := 85
@export_range(1, 3) var cost_exponent := 1.35
## Alternative catalogue and curve selected by the survival preset.
@export var reference_catalogue: Resource

@export_group("Cards")
@export_range(0.05, 0.95, 0.05) var repeat_factor := 0.55
@export var tag_weights := {"damage": 1.0, "area": 1.0, "speed": 1.0, "candy": 1.0}
@export var tag_limits := {"damage": 5, "area": 3, "speed": 2, "candy": 3}
@export var parents: Dictionary = {}
@export var perks: Array[Resource] = []
## Pair existing cards without adding weight to the draw pool.
@export var synergies: Array[Synergy] = []

func ceiling() -> int:
	return clampi(max_cost, 1, COST_LIMIT)

func cost(level: int) -> int:
	var steps := maxi(1, level) - 1
	var cap := ceiling()
	var base := clampi(first_cost, 1, cap)
	if legacy_curve:
		return base + roundi(minf(cap - base, cost_growth * pow(steps, cost_exponent)))
	var early := mini(steps, clampi(early_steps, 0, 50))
	var middle := mini(steps - early, clampi(middle_steps, 0, 50))
	var late := steps - early - middle
	# Weight each log growth rate by the number of steps in its phase.
	# Clamp before exponentiation so even an extreme level stays finite.
	var growth := early * log(maxf(1.01, early_growth)) + middle * log(maxf(1.01, middle_growth))
	growth += late * log(maxf(1.01, late_growth))
	return roundi(base * exp(minf(growth, log(float(cap) / base))))
