extends SceneTree

const Capacity = preload("res://scripts/systems/capacity.gd")
const Settings = preload("res://scripts/core/settings.gd")
const Bat = preload("res://scripts/player/bat.gd")
var s := Settings.new()
var failures := 0
var checks := 0

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func row(id: int, x: float, hp: float, deadline := 0.4, weak := false) -> Dictionary:
	return {"id": id, "position": Vector2(x, 0), "velocity": Vector2.ZERO,
		"remaining_hp": hp, "max_hp": hp, "exit_s": deadline, "weak": weak}

func state(x := 0.0, due := 0.0) -> Dictionary:
	return {"position": Vector2(x, 0), "velocity": Vector2.ZERO, "target": Vector2(x, 0),
		"limits": Vector2(6, 9), "interval_s": s.swing_interval, "tracking_s": s.tracking_response,
		"next_impact_s": due, "swing_id": 12}

func _initialize() -> void:
	var empty := Capacity.forecast(s, state(), [])
	check(empty.swings == 0 and empty.achievable == 0 and empty.fraction == 0
		and empty.pressure == "Manageable", "empty")
	check(empty.load_ratio == 0, "empty belt load")
	check(is_inf(Capacity.forecast(s, state(0, 1), [row(1, 0, 4)]).load_ratio), "no reachable hit")
	var fixed := state(-4)
	var targets := [row(1, -4, 6), row(2, -1.85, 0.5, 0.4, true), row(3, 4, 4)]
	var before := targets.duplicate(true)
	var prior := fixed.duplicate(true)
	var result := Capacity.forecast(s, fixed, targets, true)
	check(result.load_ratio == 3.0, "active HP / expected useful damage")
	print("Fixed impact ", result)
	check(result.remaining_hp == 10.5 and result.max_hp == 10.5 and result.achievable == 3.5
		and result.escaping == 7 and result.hp_by_id == {1: 3.0, 2: 0.0, 3: 4.0}
		and result.swings == 1 and result.contacts[0].center == Vector2(-4, 0), "fixed impact")
	check(result == Capacity.forecast(s, fixed, targets, true), "repeatable trace")
	check(fixed == prior and before == targets, "snapshot isolation")
	check(is_equal_approx(s.damage_at(2.15), 0.6), "edge damage")
	var weak := row(1, 2.15, 12, 2.0, true)
	var bird := Capacity.forecast(s, state(), [weak])
	check(bird.achievable == 12 and bird.swings == 1, "explicit weak rule and removal")
	weak.position.x = 2.151
	weak.exit_s = 0.4
	check(Capacity.forecast(s, state(), [weak]).achievable == 0, "outside edge")
	var group := [row(1, 0, 0.25), row(2, 0, 6), row(3, 1.075, 4)]
	group[0].max_hp = 4.0
	var overlap := Capacity.forecast(s, state(), group)
	check(is_equal_approx(overlap.achievable, 5.05) and overlap.max_hp == 14
		and overlap.remaining_hp == 10.25, "overlap, overkill, falloff and max HP")
	var separate := [row(1, -5, 4, 0.6), row(2, 5, 4, 0.6)]
	var split := Capacity.forecast(s, state(0, 0.6), separate, true)
	check(split.swings == 1 and split.achievable > 2.9 and split.achievable <= 3
		and split.hp_by_id.values().has(4.0), "one reachable group")
	var pair := [row(1, -1.9, 1, 0.6, true), row(2, 1.9, 1, 0.6, true)]
	var midpoint := Capacity.forecast(s, state(5, 0.6), pair, true)
	check(midpoint.swings == 1 and midpoint.escaping == 0
		and absf(midpoint.contacts[0].center.x) < 0.01, "two grazes at one midpoint")
	var expiring := [row(1, 0, 1, 0.19), row(2, 0, 4, 0.2), row(3, 0, 6, 0.2 + s.swing_interval)]
	var times := Capacity.forecast(s, state(0, 0.2), expiring, true)
	check(times.swings == 2 and times.hp_by_id == {1: 1.0, 2: 1.0, 3: 0.0},
		"different deadlines with contact at equality")
	check(Capacity.forecast(s, state(0, 0.41), targets).swings == 0, "expire before next")
	var moving := row(1, 0, 6, 1.0)
	moving.position.y = -2.0
	moving.velocity.y = 4.0
	var slow := Capacity.forecast(s, state(0, 0.5), [moving])
	moving.velocity.y = 8.0
	moving.exit_s = 0.5
	var fast := Capacity.forecast(s, state(0, 0.5), [moving], true)
	check(slow.achievable == 3 and fast.achievable > 2.9
		and fast.contacts[0].center.y > 1.9, "lead moving target")
	moving.exit_s = 0.49
	check(Capacity.forecast(s, state(0, 0.5), [moving]).escaping == 6, "faster departure")
	var stuck := state(-5, 0.01)
	stuck.tracking_s = 1.0
	stuck.velocity.x = -1.0
	stuck.interval_s = 0.1
	var restricted := Capacity.forecast(s, stuck, [row(1, 5, 6, 0.29)], true)
	check(restricted.achievable == 0 and restricted.swings == 3, "restricted movement")
	var motion := stuck.duplicate()
	var time := 0.0
	for contact in restricted.contacts:
		motion = Bat.predict(motion, contact.aim, contact.time - time)
		check(motion.position == contact.center and motion.velocity == contact.velocity,
			"carry inertia across misses")
		time = contact.time
	check(motion.position.x > -5.0, "advance towards future target after miss")
	s.power = 2.0
	check(Capacity.forecast(s, state(), [row(1, 0, 8)]).achievable == 6, "power")
	s.power = 1.0
	check(Capacity.classify(0.00001, 0.1) == "At risk" and Capacity.classify(0.1, 0.1) == "At risk"
		and Capacity.classify(0.10001, 0.1) == "Overloaded", "pressure boundaries")
	s.at_risk_fraction = 0.25
	check(Capacity.forecast(s, state(), [row(1, 0, 4)]).pressure == "At risk", "custom limit")
	s.at_risk_fraction = 0.1
	var capped := Capacity.forecast(s, state(), [row(1, 0, 1000, 1000.0)])
	check(capped.limited and capped.swings == Capacity.MAX_SWINGS
		and capped.achievable == capped.swings * 3, "swing budget")
	for n in [12, 100, 400]:
		profile(n, s.belt_speed)
	profile(400, 0.25)
	print("Capacity checks ", checks, " failures ", failures)
	quit(1 if failures else 0)

func profile(n: int, speed: float) -> void:
	var rows := []
	for i in n:
		var z := -9.0 + 18.0 * i / n
		var target := row(i, fmod(i * 3.79, 10) - 5, 6, (9.0 - z) / speed, i % 3 == 0)
		target.position.y = z
		target.velocity = Vector2(0.25, speed)
		rows.append(target)
	var original := rows.duplicate(true)
	var bat := state(0, 0.23)
	var baseline := Capacity.forecast(s, bat, rows)
	var samples: Array[int] = []
	for repeat in 40:
		var start := Time.get_ticks_usec()
		var result := Capacity.forecast(s, bat, rows)
		samples.append(Time.get_ticks_usec() - start)
		check(result == baseline, "dense determinism")
	samples.sort()
	check(rows == original and baseline.achievable > 0 and baseline.escaping >= 0
		and is_equal_approx(baseline.achievable + baseline.escaping, n * 6.0)
		and baseline.checks <= Capacity.MAX_CHECKS, "dense accounting")
	check(baseline.limited == (speed == 0.25), "dense budget signal")
	print("N=", n, " speed=", speed, " median_us=", samples[19], " p95_us=", samples[37],
		" max_us=", samples[-1], " swings=", baseline.swings,
		" checks=", baseline.checks, " limited=", baseline.limited)
