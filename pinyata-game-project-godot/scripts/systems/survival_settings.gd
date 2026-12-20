extends Resource

enum Preset { CANDIDATE, REFERENCE }
## Reference restores the archived drain, XP curve and two original hit perks.
@export var preset: Preset = Preset.CANDIDATE

@export_group("Candy")
# Standalone, pre-catalogue fixtures only. Levels settle the supplied rows.
@export_storage var bird_points := 10
@export_storage var donkey_points := 20
@export_storage var turtle_points := 30
@export_storage var bonus_points := 50
@export_range(1, 10000) var capacity := 150.0
@export_range(0.01, 1) var start_fraction := 1.0
@export_range(0.1, 100) var initial_drain := 9.0
@export_range(0.001, 1) var drain_growth := 0.09
## Normal demand in candy/s is initial + growth * t + acceleration * t².
@export_range(0, 0.01, 0.00001) var drain_acceleration := 0.00034
@export_range(0, 1) var belt_reward_chance := 0.04
@export_storage var bird_theft := 5
@export_storage var donkey_theft := 10
@export_storage var turtle_theft := 15
const spoil_radius := 0.0 # Interim legacy assembly reads this property.
@export_group("Level rewards")
## Open this resource for level costs, perk definitions, weights and rank limits.
@export var progression: Resource = preload("res://resources/configuration/progression.tres")

@export_group("Overdrive")
@export_range(1, 200) var overflow_burn := 42.0
@export_range(0, 1) var burn_growth := 0.17
@export_range(0.1, 120) var escalation_seconds := 15.0
@export_range(0, 0.5) var extra_animal_rate := 0.15
@export_range(0, 1) var refill_fraction := 0.22
@export_range(1, 4) var speed_multiplier := 1.4
@export_range(1, 4) var radius_multiplier := 1.35
@export_range(1, 4) var effect_multiplier := 1.6
@export_range(1, 5) var animal_multiplier := 1.5

@export_group("Arrival schedule")
@export_range(1, 4) var opening_interval_multiplier := 1.45
@export_range(0.1, 4) var final_interval_multiplier := 0.9
@export_range(0, 60) var first_arrival_delay_s := 1.0
@export_range(0, 120) var opening_hold_s := 6.0
@export_range(1, 600) var ramp_seconds := 48.0
@export_range(1, 600) var density_doubling_s := 180.0
@export_range(0, 300) var bonus_onset_s := 8.0
@export_range(0, 0.5) var bonus_share := 0.10

func for_run() -> Resource:
	var result := duplicate()
	var catalogue := progression
	if preset == Preset.REFERENCE:
		result.drain_acceleration = 0.0014
		if progression.reference_catalogue != null:
			catalogue = progression.reference_catalogue
	# Isolate nested perk resources, tag budgets and modifiers as well as rules.
	result.progression = catalogue.duplicate_deep(Resource.DEEP_DUPLICATE_ALL)
	result.progression.reference_catalogue = null
	return result

func ramp(elapsed: float, onset: float) -> float:
	return smoothstep(0, 1, clampf((elapsed - onset) / ramp_seconds, 0, 1))

func interval_multiplier(elapsed: float) -> float:
	var early := lerpf(opening_interval_multiplier, final_interval_multiplier, ramp(elapsed, opening_hold_s))
	var late := maxf(0, elapsed - opening_hold_s - ramp_seconds)
	return early / (1.0 + late / density_doubling_s)

func drain(elapsed: float) -> float:
	return initial_drain + elapsed * (drain_growth + elapsed * drain_acceleration)

func arrival_boost() -> float:
	return minf(extra_animal_rate, 0.9 * maxf(0, speed_multiplier - 1.0))

func burn(elapsed: float, active_s := 0.0) -> float:
	return (overflow_burn + elapsed * burn_growth) * (1.0 + pow(active_s / escalation_seconds, 2))

func burn_cost(elapsed: float, active_s: float, dt: float) -> float:
	# The product is cubic, so Simpson's rule integrates a tick exactly.
	return dt / 6.0 * (burn(elapsed, active_s)
		+ 4.0 * burn(elapsed + dt * 0.5, active_s + dt * 0.5)
		+ burn(elapsed + dt, active_s + dt))

func time_to_normal(elapsed: float, surplus: float, active_s := 0.0) -> float:
	var low := 0.0
	var high := maxf(0, surplus) / burn(elapsed, active_s)
	for i in 40:
		var mid := (low + high) * 0.5
		if burn_cost(elapsed, active_s, mid) < surplus:
			low = mid
		else:
			high = mid
	return high

func cost(start: float, seconds: float) -> float:
	var slope := drain_growth + 2 * start * drain_acceleration
	return seconds * (drain(start) + seconds * (0.5 * slope + seconds * drain_acceleration / 3))

func time_to_empty(start: float, amount: float) -> float:
	var low := 0.0
	var high := amount / drain(start)
	for i in 40:
		var middle := (low + high) / 2
		if cost(start, middle) < amount:
			low = middle
		else:
			high = middle
	return high
