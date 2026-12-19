extends Resource

@export_group("Points")
@export_range(0, 1000) var bird_points := 10
@export_range(0, 1000) var donkey_points := 20
@export_range(0, 1000) var turtle_points := 30
@export_range(0, 1000) var bonus_points := 50

@export_group("Shared mistake meter")
@export_range(1, 100) var mistake_limit := 12
@export_range(0, 100) var animal_escape_weight := 1
@export_range(0, 100) var negative_break_weight := 3

@export_group("Arrival schedule")
@export_range(1, 4) var opening_interval_multiplier := 1.75
@export_range(1, 4) var final_interval_multiplier := 1.0
@export_range(0, 60) var first_arrival_delay_s := 1.5
@export_range(0, 120) var opening_hold_s := 18.0
@export_range(1, 600) var ramp_seconds := 72.0
@export_range(0, 300) var bonus_onset_s := 12.0
@export_range(0, 300) var negative_onset_s := 30.0
@export_range(0, 0.5) var bonus_share := 0.10
@export_range(0, 0.5) var negative_share := 0.08

func ramp(elapsed: float, onset: float) -> float:
	return smoothstep(0, 1, clampf((elapsed - onset) / ramp_seconds, 0, 1))

func interval_multiplier(elapsed: float) -> float:
	return lerpf(opening_interval_multiplier, final_interval_multiplier, ramp(elapsed, opening_hold_s))
