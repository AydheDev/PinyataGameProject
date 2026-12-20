extends Resource

const SUPPORTED := [&"bird", &"donkey", &"turtle"]

# All arrays share the same slot order. Each band totals 100.
@export var kinds := PackedStringArray(["bird", "donkey", "turtle"])
@export var opening := PackedFloat64Array([40, 47, 13])
@export var middle := PackedFloat64Array([32, 48, 20])
@export var late := PackedFloat64Array([25, 45, 30])
@export var opening_hold_s := 6.0
@export var middle_s := 30.0
@export var late_s := 90.0

func is_valid() -> bool:
	if not (0.0 <= opening_hold_s and opening_hold_s < middle_s and middle_s < late_s and is_finite(late_s)):
		return false
	var seen := {}
	for kind in kinds:
		if StringName(kind) not in SUPPORTED or seen.has(kind):
			return false
		seen[kind] = true
	for band in [opening, middle, late]:
		if band.size() != kinds.size():
			return false
		var total := 0.0
		for weight in band:
			if not is_finite(weight) or weight < 0.0:
				return false
			total += weight
		if not is_equal_approx(total, 100.0):
			return false
	return true

func weights_at(seconds: float) -> PackedFloat64Array:
	var start := opening
	var finish := middle
	var blend := smoothstep(opening_hold_s, middle_s, seconds)
	if seconds >= middle_s:
		start = middle
		finish = late
		blend = smoothstep(middle_s, late_s, seconds)
	var weights := PackedFloat64Array()
	for slot in kinds.size():
		weights.append(lerpf(start[slot], finish[slot], blend))
	return weights

func pick(seconds: float, ticket: int) -> StringName:
	# One integer draw per animal matches the existing seeded 100-weight mix.
	# Round cumulative boundaries so small fractional shares become tickets smoothly.
	var threshold := 0.0
	var weights := weights_at(seconds)
	for slot in kinds.size():
		threshold += weights[slot]
		if ticket < roundi(threshold):
			return StringName(kinds[slot])
	return StringName(kinds[-1])

func fingerprint() -> Dictionary:
	return {"kinds": Array(kinds), "opening": Array(opening), "middle": Array(middle),
		"late": Array(late), "opening_hold_s": opening_hold_s, "middle_s": middle_s,
		"late_s": late_s, "interpolation": "smoothstep", "tickets": 100}
