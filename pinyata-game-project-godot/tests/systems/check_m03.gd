extends SceneTree

const Fixture = preload("res://tests/systems/run.gd")
const Progression = preload("res://scripts/systems/progression.gd")
const Rules = preload("res://scripts/systems/survival_settings.gd")
var checks := 0
var failures := 0
var finished := 0

func _initialize() -> void:
	test.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func fresh(rules = Rules.new()) -> Fixture:
	var fixture := Fixture.new()
	root.add_child(fixture)
	fixture.start(723, rules)
	return fixture

func test() -> void:
	flow()
	expiry()
	parcel()
	offers()
	limits()
	perks()
	print("M03 Systems checks ", checks, " failures ", failures)
	quit(1 if failures else 0)

func flow() -> void:
	var tuning := Rules.new()
	tuning.capacity = 30
	tuning.bonus_points = 115
	tuning.belt_reward_chance = 0
	var f := fresh(tuning)
	var s := f.run
	s.ended.connect(func(): finished += 1)
	var beat: float = f.settings.swing_interval
	check(s.reserve == 30 and not s.overdrive and s.score == 0, "playable start")
	f.belt.spawn_at(&"turtle", Vector2.ZERO)
	f.belt.resolve_impact(1, Vector2.ZERO)
	check(s.score == 0 and s.reserve == 30, "partial hit")
	f.belt.resolve_impact(2, Vector2.ZERO)
	check(s.score == 30 and s.overdrive and s.hud().fraction == 2.0, "exact overflow")
	var profile := s.strike_profile(&"smash", {"radius": 2.0, "damage_multiplier": 1.65})
	check(profile.effect_scale > 1 and profile.radius > 2 and f.settings.swing_interval < beat,
		"live Overdrive modifiers")
	s.advance(0.25)
	var before := s.reserve
	f.belt.spawn_at(&"bird", Vector2.ZERO)
	f.belt.resolve_impact(3, Vector2.ZERO)
	check(s.score == 45 and s.reserve > before and s.reserve < 60, "animal multiplier and extension")
	f.belt.spawn_at(&"positive", Vector2.ZERO)
	f.belt.resolve_impact(4, Vector2.ZERO)
	check(s.score == 160 and s.reserve == 60, "unmultiplied parcel and cap")
	f.belt.swing_resolved.emit({"swing_id": 4, "kills": []})
	check(s.score == 160 and s.progression.pending == 1, "one result")
	var snapshot := s.hud()
	s.advance(10)
	check(s.hud() == snapshot and not s.choose(&"missing"), "frozen choice")
	f.pick_first()
	check(s.score == 160 and not s.waiting_for_choice(), "XP never spent")
	var normal_speed: float = s.progression.stats(&"bat", s.progression.hits).speed
	s.advance(tuning.time_to_normal(s.elapsed_s, 30, s.overdrive_s))
	check(not s.overdrive and is_equal_approx(s.reserve, 30)
		and is_equal_approx(f.settings.swing_interval, beat / normal_speed), "exact exit restores perks")
	s.advance(20)
	check(s.game_over and s.score == 0 and s.reserve == 0 and s.progression.ranks.is_empty()
		and s.progression.hits.bat == 0 and not s.overdrive, "run reset")
	var report := s.summary()
	check(report.score == 160 and report.level == 2 and report.elapsed_s > 0 and report.game_over,
		"retained final values")
	report.hits.bat = -1
	s.advance(10)
	check(finished == 1 and s.hud().hits.bat == 3, "single end and detached summary")
	f.free()
	var a := fresh()
	var b := fresh()
	a.run.advance(100)
	for i in 1200:
		b.run.advance(1.0/60)
	check(is_equal_approx(a.run.summary().elapsed_s, b.run.summary().elapsed_s), "exact drain integration")
	a.free()
	b.free()

func expiry() -> void:
	var config := Rules.new()
	config.capacity = 10.0
	var f := fresh(config)
	var s := f.run
	var base: float = f.settings.swing_interval
	f.belt.spawn_at(&"bird", Vector2.ZERO)
	f.belt.resolve_impact(1, Vector2.ZERO)
	var actor = f.belt.spawn_at(&"turtle", Vector2.ZERO)
	var rows: Array = f.belt.snapshot()
	rows[0].velocity = Vector2.ZERO
	rows[0].exit_s = base - 0.01
	var predicted := s.forecast(f.bat.snapshot(), rows, &"smash", true)
	check(s.overdrive and predicted.swings == 0 and actor.remaining_hp == 6,
		"expiry during wind-up postpones contact")
	var state: Dictionary = f.bat.snapshot()
	state.next_impact_s = 0.1
	rows[0].exit_s = 0.7
	predicted = s.forecast(state, rows, &"smash", true)
	check(predicted.swings == 2 and is_equal_approx(predicted.contacts[1].time, 0.1 + base)
		and predicted.contacts[0].radius > predicted.contacts[1].radius,
		"expiry between forecast hits")
	var duration := config.time_to_normal(0, 10)
	s.advance(duration + 0.1)
	check(not s.overdrive and is_equal_approx(s.reserve, 10 - config.cost(duration, 0.1)),
		"split tick across burn boundary")
	f.free()

func parcel() -> void:
	var special := Rules.new()
	special.belt_reward_chance = 1.0
	var f := fresh(special)
	f.belt.spawn_at(&"positive", Vector2.ZERO)
	f.belt.resolve_impact(1, Vector2.ZERO)
	check(f.run.progression.pending == 1 and f.run.progression.level == 1
		and f.run.score == 50, "belt choice independent of XP")
	f.free()

func offers() -> void:
	var config = Rules.new().progression
	var a := Progression.new(config, 99)
	var b := Progression.new(config, 99)
	a.earn(159)
	check(a.pending == 0, "below threshold")
	a.earn(1)
	check(a.level == 2 and a.pending == 1 and a.level_floor == 160, "exact level threshold")
	a.earn(10000)
	b.earn(10160)
	check(a.level > 5 and a.level == a.pending + 1 and a.level_floor <= a.xp
		and a.next_level_xp > a.xp, "multiple levels and carry")
	var valid := true
	while a.pending > 0:
		if a.choices.size() not in [1, 2, 3] or a.choices != b.choices:
			valid = false
			break
		var ids := {}
		for card in a.choices:
			ids[card.id] = true
			valid = valid and card.scope in ["player", "bat", "smash"] and (card.limit == 0 or card.limit >= card.rank)
		valid = valid and ids.size() == a.choices.size()
		var id: StringName = a.choices[0].id
		if not a.choose(id) or not b.choose(id):
			valid = false
			break
	check(valid and a.ranks == b.ranks and a.xp == 10160, "deterministic legal choices")

func perks() -> void:
	var f := fresh()
	var s := f.run
	s.progression.ranks = {&"batter": 2, &"smash_core": 1, &"quake": 1, &"jackpot": 1}
	check(s.effective_stats().damage == 3.0 and s.effective_stats(&"bat").damage == 1.5,
		"inherited additions before move multipliers")
	check(s.preview(&"smash_core").is_empty() and s.preview(&"batter").damage == 3.5, "stack preview")
	for i in 2:
		f.belt.swing_resolved.emit({"swing_id": i, "animal_hit": true, "kills": []})
	f.belt.swing_resolved.emit({"swing_id": 2, "animal_hit": false, "kills": []})
	check(s.effective_stats().damage == 6.0 and s.effective_stats().triggers.has(&"quake"), "Nth ready through miss")
	var frozen := s.hud()
	var preview := s.preview(&"reach", &"smash")
	check(preview.radius > s.effective_stats().radius and frozen == s.hud(),
		"preview preserves live counters and ranks")
	var bat: Dictionary = f.bat.snapshot()
	var rows := [{"id": 44, "weak": false, "position": Vector2.ZERO, "velocity": Vector2.ZERO,
		"remaining_hp": 100.0, "max_hp": 100.0, "exit_s": 1.2}]
	var forecast := s.forecast(bat, rows, &"smash", true)
	check(forecast.swings == 2 and forecast.achievable == 27.0
		and forecast.contacts[0].radius == 1.25 * f.settings.impact_radius, "one predicted trigger")
	check(forecast == s.forecast(bat, rows, &"smash", true) and frozen == s.hud()
		and rows[0].remaining_hp == 100 and bat == f.bat.snapshot(), "pure forecast and preview")
	var result := {"swing_id": 3, "mode": &"smash", "animal_hit": true, "kills": []}
	f.belt.swing_resolved.emit(result)
	f.belt.swing_resolved.emit(result)
	check(s.progression.hits.smash == 3 and s.effective_stats().damage == 3.0, "Nth consumed once")
	f.belt.swing_resolved.emit({"swing_id": 4, "mode": &"smash", "animal_hit": true, "kills": []})
	check(s.progression.hits.smash == 4 and s.progression.hits.bat == 4 and s.effective_stats().points == 3,
		"separate action and common counters")
	f.free()

func limits() -> void:
	var config = Rules.new().progression.duplicate(true)
	var p := Progression.new(config, 177)
	check(config.cost(1) == 160 and config.cost(2) == 288 and config.cost(3) > 288
		and config.cost(10) == 9385 and config.cost(500) == 12000, "rising XP with plateau")
	var reach = config.perks[1]
	var first := p.draw_weight(reach)
	p.ranks[reach.id] = 1
	check(first > 0 and is_equal_approx(p.draw_weight(reach), first * 0.55), "rank discount")
	p.ranks[reach.id] = 2
	check(is_equal_approx(p.draw_weight(reach), first * 0.55 * 0.55), "compounding rank discount")
	p.ranks[&"quake"] = 1
	check(p.draw_weight(reach) == 0, "Earthquake uses an area slot")
	p.ranks.clear()
	config.tag_weights.area = 0.0
	check(p.draw_weight(reach) == 0, "disabled tag")
	config.tag_weights.area = 1.0
	p.earn(0, 100)
	var taken := 0
	while p.pending > 0 and taken < 100:
		if p.choices.is_empty() or not p.choose(p.choices[0].id):
			break
		taken += 1
	check(taken >= 10 and taken <= 13 and p.pending == 0 and p.choices.is_empty(), "finite offers, no stuck selection")
	p.earn(50000)
	check(p.pending == 0 and p.xp == 50000, "XP continues when capped")
	for tag in config.tag_limits:
		var count := 0
		for perk in config.perks:
			if perk.tags.has(tag):
				count += int(p.ranks.get(perk.id, 0))
		check(count <= config.tag_limits[tag], "shared budget " + tag)
	print("XP 4025: ", progression_count(config, 4025), " picks before extra parcels")

func progression_count(config, points: int) -> int:
	var p := Progression.new(config, 5)
	p.earn(points)
	return p.level - 1
