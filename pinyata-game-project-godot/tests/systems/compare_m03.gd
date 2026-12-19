extends SceneTree

const Fixture = preload("res://tests/systems/run.gd")
const Rules = preload("res://scripts/systems/survival_settings.gd")
const SEEDS := [723, 2026, 5014, 119]
const DT := 1.0 / 60.0
const MARKS := [30, 90, 180, 300]
var failed := false

func _initialize() -> void:
	compare.call_deferred()

func compare() -> void:
	var results := {}
	for variant in ["M02 arrivals", "M03", "M03 no refill"]:
		var totals := {}
		for mark in MARKS:
			totals[mark] = {"samples": 0, "hp": 0.0, "miss": 0.0, "spawned": 0, "escaped": 0,
				"od": 0.0, "alive": 0, "levels": 0}
		print(variant)
		for seed_value in SEEDS:
			await trial(variant, seed_value, totals)
		for mark in MARKS:
			var row: Dictionary = totals[mark]
			print("%ds samples=%d HP=%.2f loss=%.2f%% arrivals=%d escapes=%d OD_s=%.2f alive=%d levels=%.2f" %
				[mark, row.samples, row.hp/maxi(1,row.samples), 100*row.miss/maxf(0.01,row.hp),
				row.spawned, row.escaped, row.od/SEEDS.size(), row.alive, row.levels/float(SEEDS.size())])
		if variant == "M03" and (totals[30].levels < 8 or totals[30].alive < 3):
			failed = true
		results[variant] = totals
	var live: Dictionary = results["M03"]
	if live[90].spawned <= results["M02 arrivals"][90].spawned:
		push_error("M03 arrival rate failed to exceed the M02 schedule")
		failed = true
	if live[180].od <= results["M03 no refill"][180].od or live[180].od >= 180 * SEEDS.size():
		push_error("Expected earned extension and finite Overdrive uptime")
		failed = true
	if failed:
		push_error("M03 balance checks failed")
	else:
		print("M03 balance checks passed")
	quit(1 if failed else 0)

func aim(f: Fixture) -> void:
	var oldest = null
	for actor in f.belt.active:
		if actor.kind == &"positive":
			continue
		if oldest == null or actor.position.z > oldest.position.z:
			oldest = actor
	if oldest != null:
		f.bat.set_target(oldest.point() + Vector2(0.4, 0))

func trial(variant: String, seed_value: int, totals: Dictionary) -> void:
	var rules := Rules.new()
	if variant == "M02 arrivals":
		rules.opening_interval_multiplier = 1.75
		rules.final_interval_multiplier = 1.0
		rules.first_arrival_delay_s = 1.5
		rules.opening_hold_s = 18
		rules.ramp_seconds = 72
		rules.bonus_onset_s = 12
		rules.density_doubling_s = INF
	elif variant == "M03 no refill":
		rules.refill_fraction = 0
	var f := Fixture.new()
	root.add_child(f)
	f.start(seed_value, rules)
	var s := f.run
	var start := 0
	var levels := []
	var od_seconds := 0.0
	for mark in MARKS:
		var row: Dictionary = totals[mark]
		for tick in range(start * 60, mark * 60):
			if s.game_over:
				break
			if tick % 24 == 0:
				aim(f)
			if s.overdrive:
				od_seconds += DT
			s.advance(DT)
			if s.game_over:
				break
			f.belt.advance(DT)
			f.bat.advance(DT)
			while levels.size() < s.progression.level - 1:
				levels.append(snappedf(s.elapsed_s, 0.1))
			f.pick_first()
			if tick % 30 == 29:
				var reading := s.forecast(f.bat.snapshot(), f.belt.snapshot())
				row.samples += 1
				row.hp += reading.remaining_hp
				row.miss += reading.escaping
				await process_frame
		var status := s.hud()
		row.alive += int(not s.game_over)
		row.spawned += f.belt.next_id - 1
		row.escaped += status.animal_escapes
		row.od += od_seconds
		row.levels += status.level - 1
		start = mark
	var final := s.hud()
	print("seed=%d end=%.2f XP=%d OD=%.2f level times=" % [seed_value, final.elapsed_s, final.xp, od_seconds], levels)
	if final.xp < final.score or final.fraction > 2 or final.fraction < 0:
		failed = true
	print("Belt ", s.belt_stats())
	f.queue_free()
	await process_frame
