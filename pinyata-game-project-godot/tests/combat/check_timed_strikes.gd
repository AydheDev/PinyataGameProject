extends SceneTree

const Fixture = preload("res://tests/combat/check_gameplay.gd")
var host := Fixture.Host.new()
var bat = Fixture.Bat.instantiate()
var belt = Fixture.Population.instantiate()
var failures := 0
var checks := 0
var results := []
var observed_live_counts := []

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func mouse(down: bool, device := 0) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.device = device
	e.pressed = down
	return e

func touch(down: bool, index := 0) -> InputEventScreenTouch:
	var e := InputEventScreenTouch.new()
	e.pressed = down
	e.index = index
	return e

func run() -> void:
	root.add_child(host)
	host.add_child(bat)
	host.add_child(belt)
	bat.setup(host)
	belt.spawn_seed = 232
	belt.setup(host)
	bat.strike_contact.connect(belt.resolve_impact)
	host.impact.connect(belt.resolve_impact) # Duplicate signal delivery is harmless.
	belt.swing_resolved.connect(func(row): results.append(row))
	host.damaged.connect(func(_id, _fraction): observed_live_counts.append(belt.active.size()))
	var period: float = host.settings.swing_interval
	bat.advance(period - bat.combat.buffer_seconds - 0.001)
	check(not bat.forward_primary(mouse(true)), "early press")
	bat.advance(0.002)
	check(not bat.forward_primary(mouse(true)), "early held button")
	bat.forward_primary(mouse(false))
	check(not bat.forward_primary(mouse(true), true), "UI press")
	bat.forward_primary(mouse(false))
	check(not bat.forward_primary(mouse(true, InputEvent.DEVICE_ID_EMULATION)), "emulated mouse")
	check(bat.forward_primary(touch(true)), "fresh touch buffers")
	check(not bat.forward_primary(mouse(true)) and not bat.forward_primary(touch(true, 1)), "concurrent sources")
	bat.forward_primary(mouse(false))
	bat.forward_primary(touch(false, 1))
	var radius: float = bat.snapshot().radius
	check(is_equal_approx(radius, host.settings.impact_radius * bat.combat.boosted_radius), "armed radius")
	var bonus = belt.spawn_at(&"positive", Vector2.ZERO)
	var danger = belt.spawn_at(&"negative", Vector2(0.75, 0))
	var graze = belt.spawn_at(&"negative", Vector2(0.7501, 0))
	var edge = belt.spawn_at(&"bird", Vector2(radius, 0))
	var miss = belt.spawn_at(&"bird", Vector2(radius+0.0001, 0))
	bat.advance(bat.snapshot().next_impact_s)
	var result: Dictionary = results[0]
	check(result.boosted and result.swing_id == 1 and result.center.is_zero_approx(), "contact confirmation")
	check(result.obstacles.size() == 3 and result.kills.size() == 2, "atomic mixed group")
	check(result.kills[0].id == bonus.id and result.kills[1].id == edge.id, "ordered snapshots")
	check(result.kills[0].visual_transform is Transform3D and result.kills[0].position == Vector2.ZERO, "detached death pose")
	check(observed_live_counts == [3,3,3,3], "all removals before callbacks")
	check(result.obstacles[1].direct and not result.obstacles[2].direct, "fixed direct-zone boundary")
	check(danger.remaining_hp > 0 and graze.remaining_hp > 3.75 and miss.remaining_hp == miss.max_hp, "graze and outside")
	var expected: float = bonus.max_hp + edge.max_hp + danger.max_hp-danger.remaining_hp + graze.max_hp-graze.remaining_hp
	check(is_equal_approx(result.useful_damage, expected) and is_equal_approx(result.excess, result.kills[0].excess + result.kills[1].excess), "useful and excess")
	check(not bat.snapshot().armed and bat.snapshot().radius < radius, "single beat boost")
	bat.advance(period-0.04)
	check(not bat.forward_primary(touch(true)), "held next beat")
	bat.advance(0.04)
	check(not results[1].boosted and results[1].obstacles[0].destroyed, "direct destruction on second beat")
	bat.forward_primary(touch(false))
	bat.set_target(Vector2(-5, -7))
	bat.advance(period - 0.04)
	check(bat.forward_primary(mouse(true)), "fresh mouse")
	bat.forward_primary(mouse(false))
	bat.advance(0.04)
	check(results.size() == 3 and results[2].boosted and results[2].kills.is_empty() and results[2].useful_damage == 0, "boosted miss")
	check(result.kills[0].before == 3 and result.kills[0].kind == &"positive", "stable result")
	bat.advance(3*period)
	check(results.size() == 6 and results[5].swing_id == 6 and not results[5].boosted, "idle catch-up")
	var s = belt.combat
	check(s.obstacle_kind(0.05, 0) == &"" and s.obstacle_kind(0.05, s.ramp_seconds) == &"positive", "positive gradual mix")
	check(s.obstacle_kind(0.09, s.ramp_seconds*0.5) == &"negative" and s.obstacle_kind(0.21, 999) == &"", "negative gradual mix")
	var kinds := {}
	belt.run_seconds = s.ramp_seconds
	for i in 512:
		kinds[belt._species()] = true
	check(kinds.size() == 5, "all kinds in seeded mix")
	host.queue_free()
	await process_frame
	print("M02 timed strikes: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
