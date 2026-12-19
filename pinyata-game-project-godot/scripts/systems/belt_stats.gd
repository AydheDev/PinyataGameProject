extends RefCounted

# The factory camera projects increasing world Z from left to right.
const PHASES := ["opening", "middle", "late"]
var total := _empty()
var phases := {"opening": _empty(), "middle": _empty(), "late": _empty()}

static func _empty() -> Dictionary:
	return {"kills": 0, "escapes": 0, "sections": [0, 0, 0, 0, 0], "sum_pct": 0.0}

func _phase(seconds: float) -> Dictionary:
	# A 60 Hz clock can land just short of an exact 30 or 90 second boundary.
	seconds = snappedf(seconds, 1e-9)
	if seconds < 30:
		return phases.opening
	return phases.middle if seconds < 90 else phases.late

func kill(point: Vector2, length_m: float, seconds: float) -> void:
	var pct := clampf(50.0 + 100.0 * point.y / length_m, 0, 100)
	# Compare edges in the same float32 coordinates as the contact snapshot.
	var section := 0
	while section < 4 and point.y >= Vector2(0, length_m * ((section + 1) / 5.0 - 0.5)).y:
		section += 1
	for bucket in [total, _phase(seconds)]:
		bucket.kills += 1
		bucket.sections[section] += 1
		bucket.sum_pct += pct

func escape(seconds: float) -> void:
	total.escapes += 1
	_phase(seconds).escapes += 1

func _read(bucket: Dictionary) -> Dictionary:
	return {"kills": bucket.kills, "escapes": bucket.escapes,
		"mean_pct": bucket.sum_pct / bucket.kills if bucket.kills else null,
		"sections": bucket.sections.duplicate()}

func snapshot() -> Dictionary:
	var result := _read(total)
	result.phases = {}
	for name in PHASES:
		result.phases[name] = _read(phases[name])
	return result
