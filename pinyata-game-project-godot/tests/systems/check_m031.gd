extends SceneTree

const Fixture = preload("res://tests/systems/run.gd")
const Rules = preload("res://scripts/systems/survival_settings.gd")
var checks := 0
var failures := 0
var endings := 0

func _initialize() -> void:
	test.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func fresh(tuning = Rules.new()) -> Fixture:
	var f := Fixture.new()
	root.add_child(f)
	f.start(723, tuning)
	return f

func test() -> void:
	theft()
	simultaneous()
	bins()
	timing()
	burn()
	arrivals()
	print("M03.1 simulation checks ", checks, " failures ", failures)
	quit(1 if failures else 0)

func escape(f: Fixture, kind: StringName, partial := false) -> void:
	var actor = f.belt.spawn_at(kind, Vector2(1, f.settings.belt_length * 0.5))
	actor.side_speed = 0
	if partial:
		actor.apply_remaining(actor.max_hp * 0.1)
	f.belt.advance(0.01)

func theft() -> void:
	var f := fresh()
	var s := f.run
	var events := []
	s.candy_stolen.connect(func(event): events.append(event))
	for i in 6:
		f.belt.spawn_at(&"turtle", Vector2.ZERO)
	f.belt.resolve_impact(1, Vector2.ZERO, {"damage_multiplier": 2.0})
	f.pick_first()
	var before := s.hud()
	check(before.xp == 180 and before.level == 2 and before.ranks.size() == 1, "earned level")
	f.settings.power = 4
	var expected := 0
	for kind in [&"bird", &"donkey", &"turtle"]:
		var amount: int = {&"bird": 5, &"donkey": 10, &"turtle": 15}[kind]
		for partial in [false, true]:
			escape(f, kind, partial)
			expected += amount
			var e: Dictionary = events.back()
			check(e.score_loss == amount and e.quota_loss == amount and e.kind == kind
				and e.position == Vector2(1, 9), "fixed theft %s partial=%s" % [kind, partial])
	escape(f, &"positive")
	f.belt.advance(0.01)
	var after := s.hud()
	check(events.size() == 6 and s.score == before.score - expected
		and s.reserve == before.reserve - expected, "each animal once and parcel free")
	check(after.xp == before.xp and after.level == before.level and after.ranks == before.ranks
		and after.next_level_xp == before.next_level_xp, "theft preserves progression")
	s.advance(1)
	check(s.score == after.score and s.reserve < after.reserve, "drain separate")
	s.rules.turtle_theft = 7
	escape(f, &"turtle")
	check(events.back().score_loss == 7 and s.hud().xp == 180, "custom fixed loss")
	f.free()

func simultaneous() -> void:
	var f := fresh()
	var s := f.run
	var events := []
	s.candy_stolen.connect(func(e): events.append(e))
	s.ended.connect(func(): endings += 1)
	f.belt.spawn_at(&"bird", Vector2.ZERO)
	f.bat.advance(f.settings.swing_interval)
	check(f.bat.late_open and s.score == 10, "base kill paid before late window closes")
	s.reserve = 17.25
	f.belt.spawn_at(&"turtle", Vector2(-3, 9))
	f.belt.spawn_at(&"donkey", Vector2(0, 9))
	f.belt.spawn_at(&"bird", Vector2(3, 9))
	f.belt.advance(0.01)
	var summary := s.summary()
	check(s.game_over and endings == 1 and summary.reserve == 0 and summary.score == 0
		and summary.xp == 10 and summary.animal_escapes == 3, "same-tick terminal batch")
	check(events.size() == 3 and events[0].score_loss == 10 and events[0].quota_loss == 15
		and events[1].score_loss == 0 and events[1].quota_loss == 2.25
		and events[2].quota_loss == 0, "independent clamping and stable ID order")
	check(summary.belt_stats.kills == 1 and summary.belt_stats.escapes == 3
		and summary.hits.smash == 1 and not f.bat.late_open, "terminal pending contact settled")
	f.bat.advance(1)
	f.belt.advance(1)
	s.advance(1)
	check(f.bat.swing_id == 1 and endings == 1 and s.summary() == summary, "terminal lock")
	f.free()
	f = fresh()
	check(f.run.belt_stats().kills == 0 and f.run.belt_stats().escapes == 0
		and f.run.belt_stats().mean_pct == null and f.run.summary().is_empty(), "fresh reset")
	f.free()

func bins() -> void:
	var f := fresh()
	f.settings.belt_length = 20
	var s := f.run
	var times := [0.0, 29.9, 30.0, 89.9, 90.0, 120.0]
	for i in times.size():
		s.elapsed_s = times[i]
		var point := Vector2(4, -10 + 4 * i)
		f.belt.spawn_at(&"bird", point)
		f.belt.resolve_impact(i, point - Vector2(0, 0.5))
		f.belt.resolve_impact(i, point)
	f.belt.spawn_at(&"positive", Vector2.ZERO)
	f.belt.resolve_impact(6, Vector2.ZERO)
	f.pick_first()
	escape(f, &"bird")
	var data := s.belt_stats()
	check(data.kills == 6 and data.sections == [1,1,1,1,2] and data.mean_pct == 50,
		"animal position bins, inclusive exit and no parcels")
	check(data.phases.opening.sections == [1,1,0,0,0] and data.phases.middle.sections == [0,0,1,1,0]
		and data.phases.late.sections == [0,0,0,0,2] and data.phases.late.escapes == 1,
		"phase boundaries and escapes")
	data.sections[0] = 99
	check(s.belt_stats().sections[0] == 1 and f.belt.counters.kills == 7, "copy and separate prop accounting")
	f.free()

func tap(bat: Node) -> bool:
	var event := InputEventScreenTouch.new()
	event.pressed = true
	var ok: bool = bat.forward_primary(event)
	event.pressed = false
	bat.forward_primary(event)
	return ok

func timing() -> void:
	var f := fresh()
	var s := f.run
	var results := []
	var extra := []
	f.belt.swing_resolved.connect(func(row): results.append(row))
	f.belt.upgrade_feedback.connect(func(row): extra.append(row))
	check(not f.bat.set_mode(&"sweep") and f.bat.mode == &"smash"
		and f.belt.spawn_at(&"negative", Vector2.ZERO) == null, "Smash only")
	s.elapsed_s = 29.99
	f.belt.spawn_at(&"bird", Vector2(1, 0))
	var donkey = f.belt.spawn_at(&"donkey", Vector2.ZERO)
	f.belt.spawn_at(&"bird", Vector2(0, 2.5))
	f.bat.advance(f.settings.swing_interval)
	check(f.bat.late_open and s.belt_stats().kills == 1 and donkey.remaining_hp == 1, "ordinary group")
	s.advance(0.1)
	donkey.position.z = 7
	f.bat.advance_hold(0.1)
	check(tap(f.bat) and not tap(f.bat), "100 ms inclusive and one upgrade")
	check(results.size() == 1 and results[0].late and results[0].kills.size() == 3
		and extra.size() == 1 and extra[0].kills.size() == 2, "late delta only")
	check(s.score == 40 and s.progression.xp == 40 and s.belt_stats().phases.opening.kills == 3
		and s.belt_stats().sections == [0,0,2,1,0] and f.belt.counters.hits == 3,
		"original time and position credited once")
	f.belt.swing_resolved.emit(results[0])
	check(s.score == 40 and s.belt_stats().kills == 3, "replay ignored")
	f.bat.advance(f.settings.swing_interval - 0.121)
	check(not tap(f.bat), "outside early window")
	f.bat.advance(0.001)
	check(tap(f.bat), "120 ms inclusive")
	f.bat.advance(0.12)
	check(results.back().boosted and not f.bat.late_open, "one pre-timed contact")
	f.bat.advance(f.settings.swing_interval)
	f.bat.advance_hold(0.101)
	check(not tap(f.bat), "outside late window")
	f.free()

func burn() -> void:
	var r := Rules.new()
	check(r.burn(100, 0) == 59 and r.burn(100, 15) == 118 and r.burn(100, 30) == 295,
		"per-activation escalation on existing base")
	r.escalation_seconds = 10
	check(r.burn(0, 10) == 84, "tunable curve")
	r.escalation_seconds = 15
	r.capacity = 3000
	r.bird_points = 3000
	var f := fresh(r)
	var s := f.run
	f.belt.spawn_at(&"bird", Vector2.ZERO)
	f.belt.resolve_impact(1, Vector2.ZERO)
	s.advance(10)
	check(s.waiting_for_choice() and s.overdrive_s == 0, "choice freeze")
	f.pick_first()
	s.advance(16)
	check(s.overdrive and s.overdrive_s == 16 and is_equal_approx(s.reserve, 6000-r.burn_cost(0,0,16)),
		"integrated escalating burn without timeout")
	var held := s.hud()
	f.bat.advance_hold(0.15)
	check(held == s.hud(), "hit-stop freeze")
	f.belt.spawn_at(&"bird", Vector2.ZERO)
	f.belt.resolve_impact(2, Vector2.ZERO)
	check(s.reserve > held.reserve and s.reserve <= 6000 and s.overdrive_s == 16, "refill preserves timer")
	f.pick_first()
	var before := s.reserve
	escape(f, &"donkey")
	check(s.reserve == before - 10 and s.overdrive_s == 16, "theft ignores Overdrive")
	# The accelerated surplus will end before the next contact. The same
	# surplus at activation age zero would last beyond this deadline.
	var old_reserve := s.reserve
	var state: Dictionary = f.bat.snapshot()
	var beat: float = state.interval_s
	s.reserve = r.capacity + r.burn(s.elapsed_s, 0) * beat * 1.2
	var target := {"id": 900, "position": Vector2.ZERO, "velocity": Vector2.ZERO,
		"remaining_hp": 6.0, "max_hp": 6.0, "weak": false, "exit_s": beat * 1.1}
	var frozen := s.hud()
	var predicted := s.forecast(state, [target], &"smash", true)
	check(predicted.swings == 0 and s.hud() == frozen, "forecast uses activation age and leaves state intact")
	s.reserve = old_reserve
	var eta := r.time_to_normal(s.elapsed_s, s.reserve-r.capacity, s.overdrive_s)
	s.advance(eta)
	check(not s.overdrive and s.overdrive_s == 0 and is_equal_approx(s.reserve, 3000), "exact exhaustion")
	f.belt.spawn_at(&"bird", Vector2.ZERO)
	f.belt.resolve_impact(3, Vector2.ZERO)
	f.pick_first()
	check(s.overdrive and s.overdrive_s == 0, "new activation resets clock")
	s.reserve = 3005
	escape(f, &"turtle")
	check(not s.overdrive and s.reserve == 2990 and s.hud().animal_rate_multiplier == 1, "theft ends overflow")
	r.extra_animal_rate = 0.5
	r.speed_multiplier = 1.1
	check(1.0 + r.arrival_boost() < r.speed_multiplier, "arrival multiplier stays below attack multiplier")
	f.free()

func arrivals() -> void:
	var a := fresh()
	var b := fresh()
	var base := []
	var boosted := []
	a.spawned.connect(func(_id): base.append([a.belt.run_seconds, a.belt.active.back().kind]))
	b.spawned.connect(func(_id): boosted.append([b.belt.run_seconds, b.belt.active.back().kind]))
	for f in [a,b]:
		f.settings.spawn_interval = 0.25
		f.settings.belt_speed = 0.25
		f.belt.combat.positive_start = 0.25
		f.belt.combat.positive_end = 0.25
	b.run.overdrive = true
	b.run.reserve = 300
	for tick in 1200:
		a.belt.advance(1.0/60)
		b.belt.advance(1.0/60)
	var parcel := func(row): return row[1] == &"positive"
	check(base.filter(parcel) == boosted.filter(parcel) and not base.filter(parcel).is_empty(),
		"identical parcel timestamps")
	check(boosted.size() - base.size() == 9 and b.run.hud().animal_rate_multiplier < b.run.rules.speed_multiplier,
		"15 percent extra animal clock")
	b.run.overdrive = false
	for tick in 360:
		a.belt.advance(1.0/60)
		b.belt.advance(1.0/60)
	check(boosted.size() - base.size() == 9 and base.back() == boosted.back(), "restore baseline stream")
	a.free()
	b.free()
