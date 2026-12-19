extends SceneTree
## M03 assembly smoke. Uses production scene signals and local input handlers.
var checks := 0
var failures := 0
var settled := []
var main
var game
var ui

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func ticks(count: int) -> void:
	for i in count:
		await physics_frame

func bind_scene() -> void:
	main = current_scene
	game = main.assembly
	ui = main.get_node("Review")
	settled.clear()
	game.population.swing_resolved.connect(func(hit): settled.append(hit))

func touch(index: int, at: Vector2, pressed: bool) -> void:
	var edge := InputEventScreenTouch.new()
	edge.index = index
	edge.position = at
	edge.pressed = pressed
	main.pointer_edge(edge)
	if pressed and not ui.covers(at):
		main._unhandled_input(edge)

func click(at: Vector2, pressed: bool, button := MOUSE_BUTTON_LEFT) -> void:
	var edge := InputEventMouseButton.new()
	edge.button_index = button
	edge.position = at
	edge.pressed = pressed
	main.pointer_edge(edge)
	if pressed:
		main._unhandled_input(edge)

func clock_state() -> Array:
	return [game.bat.snapshot(), game.population.run_seconds, game.survival.reserve,
		game.survival.elapsed_s, game.effects.hold_left, game.population.deferred_seconds]

func run() -> void:
	root.size = Vector2i(1152, 720)
	if change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")) != OK:
		quit(1)
		return
	await scene_changed
	bind_scene()
	var initial := [game.population.rng.state, game.population.spawn_delay, game.survival.reserve]
	var center: Vector2 = game.environment.stable_camera().unproject_position(Vector3.ZERO)
	for index in 3:
		if index > 0:
			ui.trials.get_child(index).pressed.emit()
			await scene_changed
			bind_scene()
		check(main.trial == index and ui.trials.get_child(index).button_pressed, "version persists")
		check(initial == [game.population.rng.state, game.population.spawn_delay, game.survival.reserve],
			"same starts")
		await ticks(4)
		match index:
			0:
				click(center, true, MOUSE_BUTTON_RIGHT)
				click(center, false, MOUSE_BUTTON_RIGHT)
				check(game.bat.mode == &"sweep", "toggle persists")
			1:
				var pad: Vector2 = ui.move_button.get_global_rect().get_center()
				touch(1, pad, true)
				touch(2, center, true)
				check(game.bat.mode == &"sweep" and main.aiming_finger == 2, "held touch with independent aim")
				touch(2, center, false)
				touch(1, pad, false)
				check(game.bat.mode == &"smash", "release restores Smash")
				click(center, true, MOUSE_BUTTON_RIGHT)
			2:
				touch(0, center, true)
				var drag := InputEventScreenDrag.new()
				drag.position = center + Vector2(70, 0)
				main._unhandled_input(drag)
				touch(0, drag.position, false)
				check(game.bat.mode == &"sweep" and game.bat.direction.y > 0.9, "swipe follows screen right")
		await ticks(42)
		check(settled.size() == 1 and settled[0].mode == &"sweep", "one sweep settlement")
		if index == 2:
			check(game.bat.mode == &"smash", "gesture expires after one contact")
		check(game.survival.reserve < initial[2] and game.metrics().has("achievable"), "production and forecast")
		print("Trial ", index, " first swing ", game.bat.last_contact.mode, " final results ", settled.size())
	main.select_trial(0)
	await scene_changed
	bind_scene()
	game.population.spawn_delay = 100.0
	var z: float = -main.settings.swing_interval * main.settings.belt_speed
	for x in [-1.4, 0, 1.4, 2.65]:
		game.population.spawn_at(&"bird", Vector2(x, z)).side_speed = 0
	for i in 45:
		if game.effects.is_holding():
			break
		await physics_frame
	check(game.bat.late_open and settled.is_empty() and game.effects.waiting.get_child_count() == 3,
		"initial three kills await post window")
	ui.dispatch(&"review_pause")
	var frozen := clock_state()
	touch(2, center, true)
	touch(2, center, false)
	await ticks(10)
	check(paused and clock_state() == frozen and game.bat.late_open and settled.is_empty(),
		"pause preserves pending strike")
	ui.dispatch(&"review_pause")
	await ticks(2)
	check(game.effects.hold_left < frozen[4] and game.survival.reserve == frozen[2], "hold advances presentation only")
	click(center, true)
	click(center, false)
	check(settled.size() == 1 and settled[0].late and settled[0].kills.size() == 4
		and game.effects.last_upgrade == 1 and game.survival.score == 40, "one late upgrade and one award")
	await ticks(20)
	check(game.population.counters.swings == 1 and game.survival.reserve > initial[2], "production refilled once")
	# Force only the reward probability for an integrated real parcel strike.
	game.survival.rules.belt_reward_chance = 1.0
	game.survival.rules.bonus_points = 160
	var lead: float = game.bat.snapshot().next_impact_s
	game.population.spawn_at(&"positive", Vector2(0, -lead * main.settings.belt_speed)).side_speed = 0
	for i in 45:
		if game.bat.snapshot().next_impact_s < 0.09:
			break
		await physics_frame
	touch(3, center, true)
	touch(3, center, false)
	await ticks(10)
	check(paused and ui.picker.visible and ui.picker.title.text.contains("Rare belt bonus") and game.survival.overdrive,
		"Q21 belt offer and overflow")
	check(game.survival.progression.pending == 3 and game.survival.score == 200, "two levels plus one parcel reward")
	frozen = clock_state()
	for size_px in [Vector2i(390, 844), Vector2i(844, 390)]:
		root.size = size_px
		await ticks(6)
		var bounds := root.get_visible_rect()
		check(bounds.encloses(ui.picker.title.get_global_rect()) and bounds.encloses(ui.picker.confirm.get_global_rect()),
			"rare title and confirmation fit " + str(size_px))
	click(center, true)
	click(center, false)
	main.change_move(true)
	main.review_action(&"review_pause")
	await ticks(15)
	check(paused and clock_state() == frozen, "modal blocks steering, strike, pause and drain")
	for i in 3:
		if not ui.picker.visible:
			break
		var card = ui.picker.cards.get_child(0)
		card.pressed.emit()
		ui.picker.confirm.pressed.emit()
		check(game.survival.progression.pending == 2 - i and paused == (i < 2), "choice queue")
	check(not paused and not ui.picker.visible and not game.survival.progression.ranks.is_empty(), "resume with perks")
	var stats: Dictionary = game.survival.effective_stats(game.bat.mode)
	check(is_equal_approx(main.settings.swing_interval, stats.interval_s), "inherited beat is live")
	await ticks(20)
	check(game.survival.reserve < 300 and game.survival.overdrive, "Overdrive burns after queue")
	for size_px in [Vector2i(390,844), Vector2i(844,390), Vector2i(1152,720)]:
		root.size = size_px
		await ticks(5)
		var bounds := root.get_visible_rect()
		var flow: Rect2 = ui.flow.get_child(0).get_global_rect()
		check(bounds.encloses(ui.trials.get_global_rect()) and bounds.encloses(ui.controls.get_global_rect())
			and not flow.intersects(ui.controls.get_global_rect()) and bounds.encloses(flow), "HUD fits " + str(size_px))
		var camera: Camera3D = game.environment.stable_camera()
		for point in [Vector2(-6,-9), Vector2(6,-9), Vector2(-6,9), Vector2(6,9)]:
			var pixel := camera.unproject_position(Vector3(point.x, 0, point.y))
			check(bounds.has_point(pixel) and not ui.covers(pixel) and not flow.has_point(pixel)
				and not ui.result.get_global_rect().has_point(pixel)
				and main.project_to_belt(camera, pixel).distance_to(point) < 0.001, "clear, aimable belt corner")
		print("HUD ", size_px, " flow ", flow, " selector ", ui.trials.get_global_rect())
	game.survival.reserve = 0.01
	game.survival.overdrive = false
	await ticks(20)
	check(paused and ui.terminal.visible and game.survival.summary().score == 200
		and game.survival.score == 0, "empty reserve ends with detached summary")
	ui.play_again.pressed.emit()
	await scene_changed
	bind_scene()
	check(not paused and game.survival.score == 0 and game.survival.reserve == initial[2] and
		game.survival.progression.ranks.is_empty() and game.population.pending.is_empty()
		and game.effects.waiting.get_child_count() == 0 and game.bat.held.is_empty(), "reset")
	ui.dispatch(&"review_debug")
	await ticks(120)
	check(main.spawned_count > 0 and game.survival.reserve < initial[2] and
		ui.debug.text.contains("Useful") and game.metrics().window_s > 0, "natural arrivals, demand and F1")
	main.review_action(&"review_restart")
	await scene_changed
	bind_scene()
	check(not ui.debug.visible and game.metrics().window_s == 0 and not game.survival.waiting_for_choice(),
		"clean forecast and modal reset")
	game.population.spawn_delay = 100.0
	await ticks(1000)
	check(game.survival.game_over and ui.terminal.visible and game.survival.summary().reserve == 0,
		"natural depletion without targets")
	print("M03 assembly ", checks, " checks, ", failures, " failures")
	quit(1 if failures else 0)
