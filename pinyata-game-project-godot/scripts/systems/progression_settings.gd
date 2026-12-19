extends Resource

@export_range(1, 10000) var first_cost := 160
@export_range(1, 1000) var cost_growth := 85
@export_range(1, 3) var cost_exponent := 1.35
@export_range(1, 100000) var max_cost := 1200
@export_range(0.05, 0.95, 0.05) var repeat_factor := 0.55
@export var tag_weights := {"damage": 1.0, "area": 1.0, "speed": 1.0, "candy": 1.0}
@export var tag_limits := {"damage": 5, "area": 3, "speed": 2, "candy": 3}
@export var parents: Dictionary = {}
@export var perks: Array[Resource] = []

func cost(level: int) -> int:
	return mini(max_cost, first_cost + roundi(cost_growth * pow(maxi(0, level - 1), cost_exponent)))
