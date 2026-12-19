extends Resource

@export_group("Timed primary strike")
@export_range(0.02, 0.25) var buffer_seconds := 0.12
@export_range(1, 4) var boosted_damage := 1.65
@export_range(1, 2) var boosted_radius := 1.35

@export_group("Obstacle durability")
@export_range(0.1, 20) var positive_hp := 3.0
@export_range(0.1, 20) var negative_hp := 4.0
@export_range(0.1, 2) var direct_radius := 0.75
@export_range(0, 0.25) var graze_fraction := 0.08

@export_group("Fraction of all arrivals")
@export_range(0, 1) var positive_start := 0.04
@export_range(0, 1) var positive_end := 0.10
@export_range(0, 1) var negative_start := 0.0
@export_range(0, 1) var negative_end := 0.10
@export_range(1, 600) var ramp_seconds := 90.0

func obstacle_kind(roll: float, elapsed_s: float) -> StringName:
	var t := clampf(elapsed_s / ramp_seconds, 0, 1)
	var positive := lerpf(positive_start, positive_end, t)
	if roll < positive:
		return &"positive"
	if roll < positive + lerpf(negative_start, negative_end, t):
		return &"negative"
	return &""
