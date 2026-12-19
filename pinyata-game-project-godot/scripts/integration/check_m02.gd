extends SceneTree
## Production Main, deterministic placements, real SceneTree input and physics.
var failures := 0
var checks := 0
var results: Array[Dictionary] = []

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func press(at: Vector2, down: bool, finger := false) -> void:
	var edge: InputEvent
	if finger:
		edge = InputEventScreenTouch.new()
	else:
		edge = InputEventMouseButton.new()
		edge.button_index = MOUSE_BUTTON_LEFT
	edge.position = at
	edge.pressed = down
	root.push_input(edge, true)

func clocks(game: Node) -> Array:
	return [game.survival.elapsed_s, game.population.run_seconds, game.population.spawn_delay,
		game.environment.travel, game.bat.snapshot(), game.metrics().window_s]

func run() -> void:
	root.size = Vector2i(390, 844)
	if change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")) != OK:
		quit(1)
		return
	await scene_changed
	var main = current_scene
	var game = main.assembly
	var review = main.get_node("Review")
	var pop = game.population
	var fx = game.effects
	var bat = game.bat
	game.population.swing_resolved.connect(func(hit): results.append(hit))
	check(is_equal_approx(main.settings.spawn_interval, 1.26), "opening pace")
	pop.spawn_delay = 1000.0
	var center: Vector2 = game.environment.stable_camera().unproject_position(Vector3.ZERO)
	for i in 40:
		if results.size() == 1:
			break
		await physics_frame
	check(results.size() == 1 and results[0].useful_damage == 0 and fx.flashes.get_child_count() == 1,
		"one result and flash on unattended miss")
	check(is_equal_approx(game.environment.envelope(), game.environment.beat_m), "single beat shake on miss")
	for i in 40:
		if bat.snapshot().next_impact_s <= 0.10:
			break
		await physics_frame
	press(Vector2(20, 20), true)
	check(not bat.armed, "review press isolated")
	press(center, false)
	press(center, true, true)
	press(Vector2(20, 20), false, true)
	check(bat.armed and bat.held.is_empty() and fx.cue.get_child(2).visible, "touch arms cue, UI release clears pointer")
	var z: float = -bat.snapshot().next_impact_s * main.settings.belt_speed
	for x in [-1.0, 0.0, 2.5]:
		pop.spawn_at(&"bird", Vector2(x, z)).side_speed = 0.0
	for i in 10:
		if fx.is_holding():
			break
		await physics_frame
	check(results.size() == 2 and results.back().boosted and results.back().kills.size() == 3,
		"single boosted resolution reaches outside normal radius")
	check(is_equal_approx(results.back().radius, main.settings.impact_radius * bat.combat.boosted_radius)
		and game.survival.score == 30 and main.destroyed_count == 3, "contact radius and group score")
	var frozen := clocks(game)
	var hold: float = fx.hold_left
	main.review_action(&"review_pause")
	for i in 5:
		await physics_frame
	check(paused and hold == fx.hold_left and frozen == clocks(game), "manual pause inside hit-stop")
	main.review_action(&"review_pause")
	press(center, true)
	press(center, false)
	var pop_ticks := []
	var count := 0
	for i in 25:
		if not fx.is_holding():
			break
		await physics_frame
		check(frozen == clocks(game) and not bat.armed, "only presentation advances on hold tick")
		if count != fx.bursts.get_child_count():
			count = fx.bursts.get_child_count()
			pop_ticks.append(i + 1)
	check(pop_ticks == [4, 8, 12], "three staggered pops")
	await physics_frame
	check(clocks(game) != frozen and not paused, "simulation resumed")
	# Leave three mistake slots, then finish the run with a direct boosted hazard.
	for i in 9:
		pop.spawn_at(&"bird", Vector2(4, main.settings.belt_length))
	await physics_frame
	check(game.survival.mistakes == 9, "animal escape penalties")
	for i in 40:
		if bat.snapshot().next_impact_s <= 0.08:
			break
		await physics_frame
	press(center, true)
	press(center, false)
	z = -bat.snapshot().next_impact_s * main.settings.belt_speed
	pop.spawn_at(&"negative", Vector2(0, z)).side_speed = 0
	pop.spawn_at(&"positive", Vector2(0.85, z)).side_speed = 0
	for i in 10:
		if game.survival.game_over:
			break
		await physics_frame
	check(game.survival.game_over and game.survival.mistakes == 12 and game.survival.score == 80,
		"terminal swing includes bonus and hazard together")
	check(review.play_again.visible and review.status.text.contains("Game over") and review.meter.value == 12,
		"terminal HUD")
	frozen = clocks(game)
	press(center, true)
	for i in 45:
		await physics_frame
	check(frozen == clocks(game) and not fx.is_holding() and not bat.armed, "terminal feedback drains with simulation stopped")
	var viewport_rect := root.get_visible_rect()
	check(viewport_rect.encloses(review.status_panel.get_global_rect())
		and review.play_again.size.y >= 44, "phone terminal HUD and restart fit")
	press(center, false)
	var restart_point: Vector2 = review.play_again.get_global_rect().get_center()
	press(restart_point, true)
	press(restart_point, false)
	if current_scene == main:
		check(false, "terminal restart button")
		main.review_action(&"review_restart")
	await scene_changed
	game = current_scene.assembly
	check(not paused and game.survival.hud().score == 0 and game.survival.mistakes == 0
		and game.bat.held.is_empty() and not game.bat.armed and game.effects.last_swing == -1
		and game.effects.bursts.get_child_count() == 0, "restart clears pending input, effects and run")
	game.population.rng.seed = 723
	for i in 7200:
		if game.survival.game_over:
			break
		await physics_frame
	check(game.survival.game_over and game.survival.animal_escapes > 0, "unattended natural spawns reach terminal state")
	check(absf(game.survival.elapsed_s - game.bat.swing_id * current_scene.settings.swing_interval
		- game.bat.elapsed) <= 1.0 / Engine.physics_ticks_per_second + 0.00001, "swing and survival clocks agree within final tick")
	print("Unattended run: %.2f simulation seconds, %d swings, %d escapes" % [
		game.survival.elapsed_s, game.bat.swing_id, game.survival.animal_escapes])
	current_scene.review_action(&"review_restart")
	await scene_changed
	game = current_scene.assembly
	game.population.spawn_at(&"bird", Vector2.ZERO)
	for i in 40:
		if game.effects.is_holding():
			break
		await physics_frame
	press(center, true)
	check(game.effects.is_holding() and not game.bat.held.is_empty(), "pending hold and pointer before restart")
	current_scene.review_action(&"review_pause")
	current_scene.review_action(&"review_restart")
	await scene_changed
	game = current_scene.assembly
	check(not paused and not game.effects.is_holding() and game.effects.waiting.get_child_count() == 0
		and game.bat.held.is_empty() and game.bat.swing_id == 0, "restart inside paused feedback clears hold and pointer")
	print("M02 Main: %d checks, %d failures; pop ticks %s" % [checks, failures, pop_ticks])
	quit(1 if failures else 0)
