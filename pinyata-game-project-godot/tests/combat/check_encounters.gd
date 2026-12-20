extends SceneTree

const Fixture = preload("res://tests/systems/run.gd")
const Schedule = preload("res://resources/configuration/encounter_schedule.tres")
const Assets = preload("res://resources/catalogue/default.tres")
const KINDS := [&"bird", &"donkey", &"turtle"]
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func fresh(seed_value: int) -> Fixture:
	var fixture := Fixture.new()
	fixture.belt.catalogue = Assets
	root.add_child(fixture)
	fixture.start(seed_value)
	return fixture

func run() -> void:
	boundaries()
	for seed_value in [723, 2026, 5014, 119]:
		distribution(seed_value)
	arrivals()
	identity_and_clock()
	print("M03.2 encounters: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func boundaries() -> void:
	check(Schedule.is_valid(), "shipped schedule valid")
	for row in [[0.0, [40, 47, 13]], [6.0, [40, 47, 13]], [18.0, [38, 47.5, 14.5]],
			[30.0, [36, 48, 16]], [82.5, [30.5, 46.5, 23]], [135.0, [25, 45, 30]],
			[300.0, [25, 45, 30]]]:
		var weights := Schedule.weights_at(row[0])
		check(weights == PackedFloat64Array(row[1]), "anchor or midpoint %s, got %s" % [row[0], weights])
	for edge in [6.0, 30.0, 135.0]:
		var at: PackedFloat64Array = Schedule.weights_at(edge)
		for side in [-1, 1]:
			var adjacent: PackedFloat64Array = Schedule.weights_at(edge + side / 60.0)
			check(absf(at[2] - adjacent[2]) < 0.001, "continuous at %s" % edge)
	var invalid = Schedule.duplicate()
	invalid.kinds = PackedStringArray(["bird", "donkey", "undefined"])
	check(not invalid.is_valid(), "undefined kind rejected")
	var tickets := {}
	for ticket in 100:
		var kind: StringName = Schedule.pick(Schedule.late_s, ticket)
		tickets[kind] = tickets.get(kind, 0) + 1
	check(tickets == {&"bird": 25, &"donkey": 45, &"turtle": 30}, "exact late ticket counts")

func distribution(seed_value: int) -> void:
	var base := fresh(seed_value)
	var staged := fresh(seed_value)
	base.belt.set_encounter_preset(&"reference")
	var same_opening := true
	for i in 256:
		if base.belt._animal_kind(base.belt.rng) != staged.belt._animal_kind(staged.belt.rng):
			same_opening = false
	check(same_opening, "opening reference replay")
	check(base.belt.rng.state == staged.belt.rng.state, "opening RNG parity")
	staged.run.elapsed_s = Schedule.late_s
	var counts := {}
	for i in 4096:
		var kind: StringName = staged.belt._animal_kind(staged.belt.rng)
		counts[kind] = counts.get(kind, 0) + 1
	for slot in KINDS.size():
		check(absf(counts.get(KINDS[slot], 0) / 4096.0 - Schedule.late[slot] / 100) < 0.025,
			"late mix seed %d kind %s" % [seed_value, KINDS[slot]])
	base.free()
	staged.free()

func arrivals() -> void:
	var base := fresh(723)
	var staged := fresh(723)
	base.belt.set_encounter_preset(&"reference")
	var reference_rows := []
	var staged_rows := []
	for f in [base, staged]:
		f.run.elapsed_s = 90
		f.settings.spawn_interval = 0.25
		f.settings.belt_speed = 2.45
		f.belt.combat.positive_start = 0.25
		f.belt.combat.positive_end = 0.25
		# Scope this fixture to the arrival clocks. Do not advance production.
		f.belt.exits_resolved.disconnect(f.run._exits)
	base.spawned.connect(func(_id): reference_rows.append([base.belt.run_seconds, base.belt.active.back().kind]))
	staged.spawned.connect(func(_id): staged_rows.append([staged.belt.run_seconds, staged.belt.active.back().kind]))
	staged.run.overdrive = true
	for tick in 1200:
		base.belt.advance(1.0/60)
		staged.belt.advance(1.0/60)
	var parcel := func(row): return row[1] == &"positive"
	check(reference_rows.filter(parcel) == staged_rows.filter(parcel) and not reference_rows.filter(parcel).is_empty(),
		"parcel timing across presets and Overdrive")
	check(staged_rows.size() - reference_rows.size() == 9, "Overdrive adds nine animals")
	check(base.belt.rng.state == staged.belt.rng.state, "independent Overdrive stream")
	staged.run.overdrive = false
	for tick in 360:
		base.belt.advance(1.0/60)
		staged.belt.advance(1.0/60)
	check(staged_rows.size() - reference_rows.size() == 9, "boost stops with Overdrive")
	check(base.belt.rng.state == staged.belt.rng.state, "normal stream continues")
	base.free()
	staged.free()

func identity_and_clock() -> void:
	var f := fresh(119)
	var stable: Dictionary = f.belt.encounter_snapshot()
	var late_s: float = Schedule.late_s
	f.run.elapsed_s = late_s
	check(f.belt.encounter_snapshot(true).weights == [25.0, 45.0, 30.0], "live snapshot uses Survival clock")
	check(f.belt.encounter_snapshot() == stable, "fingerprint independent of elapsed time")
	var detached: Dictionary = f.belt.encounter_snapshot()
	detached.schedule.opening[0] = -1
	check(f.belt.encounter_snapshot() == stable, "detached fingerprint")
	check(not f.belt.set_encounter_preset(&"unknown"), "unknown preset rejected")
	f.run.progression.earn(0, 1)
	var delay: float = f.belt.spawn_delay
	f.belt.advance_production(1.0)
	f.belt.advance(1.0)
	check(f.run.elapsed_s == late_s and f.belt.spawn_delay == delay, "perk selection freezes schedule and spawn clock")
	f.pick_first()
	paused = true
	f.belt.advance(1.0)
	paused = false
	check(f.belt.spawn_delay == delay and f.belt.encounter_snapshot(true).active_s == late_s,
		"manual pause freezes spawns")
	f.settings.power = 1
	var bird = f.belt.spawn_at(&"bird", Vector2(2.15, 0))
	var donkey = f.belt.spawn_at(&"donkey", Vector2(4, 0))
	f.settings.power = 0.25
	var turtle = f.belt.spawn_at(&"turtle", Vector2(-4, 0))
	check(donkey.max_hp == Assets.find_actor(&"donkey").base_hp
		and turtle.max_hp == 0.5 * Assets.find_actor(&"turtle").base_hp
		and bird.max_hp == Assets.find_actor(&"bird").base_hp, "birth-only scaling")
	var seeded_a := RandomNumberGenerator.new()
	var seeded_b := RandomNumberGenerator.new()
	seeded_a.seed = 119
	seeded_b.seed = 119
	f.settings.power = 10
	var kind: StringName = f.belt._animal_kind(seeded_a)
	f.settings.power = 0.25
	check(kind == f.belt._animal_kind(seeded_b), "power-independent selection")
	var rows: Array = f.belt.snapshot()
	check(rows.map(func(row): return row.kind) == KINDS
		and turtle.get_node("Visual").kind == &"turtle", "reported and visible identity")
	var kills := []
	f.belt.swing_resolved.connect(func(result): kills.append_array(result.kills))
	f.belt.resolve_impact(1, Vector2.ZERO)
	check(kills.size() == 1 and kills[0].kind == &"bird", "bird breaks at edge at low power")
	var exits := []
	f.belt.exits_resolved.connect(func(batch): exits.append_array(batch))
	var thief = f.belt.spawn_at(&"donkey", Vector2.ZERO)
	thief.position.z = f.settings.belt_length * 0.5
	f.belt.advance(0.01)
	check(exits.size() == 1 and exits[0].kind == &"donkey" and exits[0].id == thief.id,
		"exit telemetry retains encounter identity")
	f.free()
	f = fresh(119)
	check(f.belt.encounter_snapshot(true).active_s == 0 and f.belt.encounter_snapshot() == stable,
		"new run resets encounter clock")
	f.free()
