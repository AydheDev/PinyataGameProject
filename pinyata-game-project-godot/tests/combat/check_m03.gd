extends SceneTree

const Fixture = preload("res://tests/combat/check_gameplay.gd")
const Survival = preload("res://scripts/systems/survival.gd")
var host
var bat
var belt
var production
var contacts := []
var extras := []
var results := []
var rewards := []
var spoils := []
var hits := []
var failures := 0
var checks := 0

func _initialize() -> void:
	run.call_deferred()

func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(label)

func setup() -> void:
	if host:
		host.queue_free()
	for events in [contacts, extras, results, rewards, spoils, hits]:
		events.clear()
	host = Fixture.Host.new()
	root.add_child(host)
	bat = Fixture.Bat.instantiate()
	belt = Fixture.Population.instantiate()
	host.add_child(bat)
	host.add_child(belt)
	bat.setup(host)
	belt.spawn_seed = 1001
	belt.setup(host)
	production = Survival.new()
	production.setup(belt)
	belt.bind_combat(bat, production)
	belt.spawn_delay = 1000
	belt.contact_feedback.connect(func(row): contacts.append(row))
	belt.upgrade_feedback.connect(func(row): extras.append(row))
	belt.swing_resolved.connect(func(row): results.append(row))
	belt.belt_reward.connect(func(id, count): rewards.append([id, count]))
	belt.spoil_feedback.connect(func(id, _point): spoils.append(id))
	belt.hit_resolved.connect(func(id, swing, _before, _applied, _useful): hits.append([id, swing]))

func press(down := true, blocked := false) -> bool:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	return bat.forward_primary(event, blocked)

func land() -> void:
	bat.advance(bat.snapshot().next_impact_s)

func test_timing() -> void:
	setup()
	bat.advance(host.settings.swing_interval - 0.1201)
	check(not press(), "outside pre")
	bat.advance(0.0001)
	check(not press(), "early hold")
	press(false)
	check(press(), "pre inclusive")
	land()
	check(results.size() == 1 and results[0].boosted and not bat.late_open, "pre resolves immediately")
	land()
	check(not press(), "held through second contact")
	press(false)
	bat.advance_hold(0.1001)
	check(not press() and results.size() == 2 and not results[1].boosted, "outside post")
	press(false)
	bat.combat.buffer_seconds = 0.02
	bat.combat.post_seconds = 0.05
	bat.advance(bat.snapshot().next_impact_s - 0.025)
	check(not press(), "custom pre")
	press(false)
	land()
	bat.advance_hold(0.05001)
	check(not press() and not bat.armed, "custom post")
	press(false)
	land()
	check(not press(true, true), "UI edge blocked")
	press(false)
	bat.cancel_primary()
	check(not bat.late_open and results.size() == 4, "cancel settles once")

func test_hit_stop() -> void:
	setup()
	var factory = preload("res://scenes/environment/Environment.tscn").instantiate()
	var effects = preload("res://scenes/effects/Effects.tscn").instantiate()
	host.add_child(factory)
	host.add_child(effects)
	factory.setup(host)
	effects.setup(host)
	effects.bind_environment(factory)
	belt.contact_feedback.connect(effects.present_swing)
	for i in 3:
		belt.spawn_at(&"bird", Vector2(i * 0.4, 0))
	belt.spawn_at(&"bird", Vector2(2.6, 0))
	land()
	check(effects.is_holding() and contacts[0].kills.size() == 3, "contact starts real hit-stop")
	for tick in 5:
		if effects.advance_feedback(1.0/60):
			bat.advance_hold(1.0/60)
	var touch := InputEventScreenTouch.new()
	touch.pressed = true
	check(effects.is_holding() and bat.forward_primary(touch), "touch accepted during hit-stop")
	check(results.size() == 1 and results[0].kills.size() == 4 and extras[0].kills.size() == 1, "only extra visual on hold")
	check(bat.elapsed == 0 and production.score == 40, "beat frozen while resolving")

func test_cluster() -> void:
	setup()
	var turtle = belt.spawn_at(&"turtle", Vector2.ZERO)
	var donkey = belt.spawn_at(&"donkey", Vector2.ZERO)
	belt.spawn_at(&"bird", Vector2(1, 0))
	var edge: float = host.settings.impact_radius * bat.combat.boosted_radius
	var outer = belt.spawn_at(&"bird", Vector2(edge, 0))
	var outside = belt.spawn_at(&"bird", Vector2(edge + 0.00001, 0))
	land()
	check(contacts.size() == 1 and contacts[0].kills.size() == 1 and results.is_empty(), "instant base feedback")
	check(turtle.remaining_hp == 3 and donkey.remaining_hp == 1, "instant damage")
	outer.position.x = 5
	outside.position.x = 0
	var newborn = belt.spawn_at(&"bird", Vector2.ZERO)
	host.settings.power = 10
	bat.set_mode(&"sweep")
	bat.advance_hold(0.1)
	check(press(), "post inclusive in hit-stop")
	check(is_equal_approx(turtle.remaining_hp, 1.05) and turtle.max_hp == 6, "only damage difference, frozen power")
	check(outer.remaining_hp == 0 and outside.remaining_hp > 0 and newborn.remaining_hp > 0, "contact membership")
	check(extras.size() == 1 and extras[0].kills.size() == 2 and results[0].kills.size() == 3, "visual spillover")
	check(results[0].mode == &"smash" and results[0].late and results[0].press_lead_s == -0.1, "contact mode locked")
	check(hits.size() == 4 and belt.counters.kills == 3 and production.score == 40, "atomic hit kill award")
	check(production.progression.hits.smash == 1 and production.progression.hits.player == 1, "one connected swing")
	press(false)
	check(not press() and not bat.armed, "no late retrigger")
	belt.resolve_impact(1, Vector2.ZERO)
	bat.advance_hold(0.5)
	check(results.size() == 1 and hits.size() == 4 and production.score == 40, "old ID ignored")
	land()
	check(not contacts[1].boosted and contacts[1].mode == &"sweep", "next beat clean")

func test_exit() -> void:
	setup()
	bat.position.z = 6.3
	bat.set_target(Vector2(0, 6.3))
	var animal = belt.spawn_at(&"bird", Vector2(0, 9))
	land()
	check(contacts[0].hits.is_empty(), "miss at base reach")
	belt.advance_production(0.07)
	belt.advance(0.07)
	bat.advance(0.07)
	check(animal.position.z > 9 and production.animal_escapes == 0, "eligible departure held")
	check(press() and production.score == 10 and results[0].animal_hit, "late rescue")
	belt.advance_production(0.01)
	belt.advance(0.01)
	check(is_equal_approx(production.elapsed_s, 0.08) and production.animal_escapes == 0, "deferred time preserved")
	press(false)
	belt.spawn_at(&"bird", Vector2(0,9))
	land()
	belt.advance(0.08)
	bat.advance(0.101)
	belt.advance(0.01)
	check(production.animal_escapes == 1 and production.score == 10, "unrescued departure")

func test_sweep() -> void:
	setup()
	bat.set_mode(&"sweep")
	bat.set_sweep_direction(Vector2.RIGHT)
	bat.position.x = 3
	bat.set_target(Vector2(3, 0))
	var hazard = belt.spawn_at(&"negative", Vector2(3, 0))
	var first = belt.spawn_at(&"turtle", Vector2(3, -1.4))
	var second = belt.spawn_at(&"donkey", Vector2(3, 1.4))
	var extra = belt.spawn_at(&"negative", Vector2(3, 3))
	land()
	check(hazard.remaining_hp == hazard.max_hp and is_equal_approx(hazard.position.x, 4.8), "normal hazard push")
	check(first.point().distance_to(second.point()) < 2 and first.position.x > 4, "grouping")
	bat.set_sweep_direction(Vector2.LEFT)
	check(press() and results[0].cleared.size() == 2, "timed directional spillover")
	check(results[0].kills.is_empty() and production.negative_breaks == 0 and spoils.is_empty(), "safe clearing")
	check(hazard.is_queued_for_deletion() and extra.is_queued_for_deletion() and belt.active.size() == 2, "clear lifecycle")
	check(is_equal_approx(results[0].max_damage, 3.0 * bat.combat.sweep_damage), "timing changes push and reach only")
	check(results[0].center.distance_to(Vector2(3,0)) < 0.00001 and first.position.x <= 6-first.radius+0.00001, "marker and confinement")
	for i in 90:
		belt.advance(1.0/60)
	check(first.point().is_finite() and second.point().is_finite() and first.point().distance_to(second.point()) > 1.4, "cluster separation")
	setup()
	bat.set_mode(&"sweep")
	bat.set_sweep_direction(Vector2.LEFT)
	var left = belt.spawn_at(&"negative", Vector2.ZERO)
	bat.advance(host.settings.swing_interval - 0.05)
	press()
	var forecast: Dictionary = production.forecast(bat.snapshot(), belt.snapshot(), bat.mode, true, bat.forecast_combat())
	check(bat.forecast_combat().boosted_damage == 1.0 and forecast.remaining_hp == 0, "armed sweep forecast")
	land()
	check(is_equal_approx(left.position.x, -3.24) and results[0].boosted, "pre-timed reverse push")

func test_spoil() -> void:
	setup()
	belt.spawn_at(&"negative", Vector2.ZERO)
	belt.spawn_at(&"negative", Vector2.ZERO)
	belt.spawn_at(&"bird", Vector2.ZERO)
	var edge = belt.spawn_at(&"turtle", Vector2(2.8, 0))
	var far = belt.spawn_at(&"turtle", Vector2(2.8001, 0))
	var graze = belt.spawn_at(&"negative", Vector2(0.7501, 0))
	land()
	press()
	check(production.negative_breaks == 2 and production.score == 10, "same-hit bird pays")
	check(edge.spoiled and not far.spoiled and spoils == [edge.id], "spoil edge deduplicated")
	check(graze.remaining_hp > 3.76 and graze.remaining_hp < 4, "boosted graze")
	check(belt.snapshot()[0].spoiled, "spoiled snapshot")
	host.settings.power = 10
	belt.resolve_impact(2, edge.point(), {"radius": 0.00001})
	check(production.score == 10 and results[1].kills[0].spoiled, "spoiled kill yields zero")

func test_rewards_and_stats() -> void:
	setup()
	production.rules.belt_reward_chance = 1.0
	belt.spawn_at(&"positive", Vector2.ZERO)
	belt.spawn_at(&"positive", Vector2.ZERO)
	land()
	press()
	check(production.score == 100 and production.progression.pending == 3 and rewards == [[1,2]], "Q21 extra cards plus level")
	check(production.progression.hits.player == 0 and production.bonus_breaks == 2, "no animal proc")
	setup()
	production.progression.ranks = {&"cyclone": 1, &"jackpot": 1}
	production.progression.hits.sweep = 1
	production.progression.hits.player = 4
	production.overdrive = true
	production.reserve = 151
	bat.set_mode(&"sweep")
	belt.spawn_at(&"bird", Vector2(0, 8))
	land()
	belt.advance_production(0.08)
	bat.advance(0.08)
	press()
	var result: Dictionary = results[0]
	check(result.overdrive and is_equal_approx(result.effect_scale, 2.24) and result.triggers.size() == 2, "overdrive and triggers")
	check(is_equal_approx(result.radius, 2.15*1.15*1.4*2*1.35) and result.kills.size() == 1, "reach spillover")
	check(production.progression.hits.sweep == 2 and production.score == 45, "once-only proc")
	setup()
	check(belt.combat.negative_start == 0 and belt.combat.positive_start == 0, "opening ramp")
	production.rules.initial_drain = 0.01
	production.rules.drain_growth = 0.001
	production.rules.drain_acceleration = 0.0001
	belt.advance_production(70)
	check(is_equal_approx(belt.combat.negative_start, 0.08) and is_equal_approx(belt.combat.positive_start, 0.10), "ramped arrivals")

func run() -> void:
	test_timing()
	test_cluster()
	test_hit_stop()
	test_exit()
	test_sweep()
	test_spoil()
	test_rewards_and_stats()
	host.queue_free()
	await process_frame
	print("M03 combat: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
