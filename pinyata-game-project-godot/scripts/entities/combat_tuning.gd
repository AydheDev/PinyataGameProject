extends Resource

@export_group("Timed primary strike")
@export_range(0, 0.25, 0.001) var buffer_seconds := 0.12
@export_range(0, 0.25, 0.001) var post_seconds := 0.10
@export_range(1, 4) var boosted_damage := 1.65
@export_range(1, 2) var boosted_radius := 1.35

@export_group("Positive parcels")
@export_range(0.1, 20) var positive_hp := 3.0

@export_group("Fraction of all arrivals")
@export_range(0, 1) var positive_start := 0.04
@export_range(0, 1) var positive_end := 0.10
@export_range(1, 600) var ramp_seconds := 90.0

func parcel_share(elapsed_s: float) -> float:
	return lerpf(positive_start, positive_end, clampf(elapsed_s / ramp_seconds, 0, 1))

func obstacle_kind(roll: float, elapsed_s: float) -> StringName:
	return &"positive" if roll < parcel_share(elapsed_s) else &""
