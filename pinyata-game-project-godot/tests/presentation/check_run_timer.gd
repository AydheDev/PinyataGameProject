extends SceneTree

const MENU = preload("res://scenes/main/MainMenu.tscn")
const MACHINE = preload("res://scenes/ui/m03/CandyMachineHUD.tscn")
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)

func frames(count := 4) -> void:
	for i in count:
		await process_frame

func check_layout(game: Node) -> void:
	var review = game.review
	var timer: Label = review.flow.elapsed_time
	var panel := timer.get_parent() as Control
	var bounds := panel.get_global_rect()
	var screen := root.get_visible_rect()
	var label := str(root.size)
	check(timer.is_visible_in_tree() and screen.encloses(bounds)
		and bounds.get_center().x > screen.size.x * 0.75, "upper-right timer " + label)
	check(timer.size.x >= timer.get_minimum_size().x and timer.get_theme_font_size("font_size") >= 20,
		"readable timer " + label)
	check(not bounds.intersects(review.controls.get_global_rect())
		and not bounds.intersects(review.flow.panel.get_global_rect())
		and not bounds.intersects(review.scroll.get_global_rect()), "clear of HUD controls " + label)
	check(timer.mouse_filter == Control.MOUSE_FILTER_IGNORE
		and panel.mouse_filter == Control.MOUSE_FILTER_IGNORE and not review.covers(bounds.get_center()),
		"passes aiming input " + label)
	var deck: Rect2 = game.environment.projected_belt_rect()
	check(bounds.end.y <= deck.position.y, "clear of deck %s (timer %s, deck top %s)" % [label, bounds.end.y, deck.position.y])
	var machine = review.flow.machine
	var score_rect: Rect2 = machine.score_case.get_global_rect()
	var production_rect: Rect2 = machine.production_case.get_global_rect()
	var xp_rect: Rect2 = machine.experience_case.get_global_rect()
	check(screen.encloses(score_rect) and screen.encloses(production_rect) and screen.encloses(xp_rect),
		"all machine modules on screen " + label)
	check(score_rect.end.x < production_rect.position.x and production_rect.end.x < bounds.position.x
		and absf(production_rect.get_center().x - screen.get_center().x) < 1,
		"score, production and time in separate columns " + label)
	check(production_rect.end.y <= screen.size.y * 0.18 and xp_rect.position.y >= screen.size.y * 0.87
		and not score_rect.intersects(deck) and not production_rect.intersects(deck) and not xp_rect.intersects(deck),
		"top and bottom keep the belt clear " + label)
	check(not xp_rect.intersects(review.controls.get_global_rect()) and not xp_rect.intersects(review.flow.panel.get_global_rect())
		and absf(xp_rect.get_center().x - screen.get_center().x) < 1, "centred XP clears controls " + label)
	print("Layout ", label, " timer=", bounds, " deck top=", deck.position.y)

func check_targeting(game: Node) -> void:
	var mouse := InputEventMouseMotion.new()
	mouse.position = game.review.flow.machine.production_case.get_global_rect().get_center()
	root.push_input(mouse, true)
	var camera: Camera3D = game.environment.stable_camera()
	var expected: Vector2 = game.main.project_to_belt(camera, mouse.position)
	check(game.bat.target.is_equal_approx(expected), "mouse aims through production dial")
	var touch := InputEventScreenTouch.new()
	touch.index = 1
	touch.position = game.review.flow.machine.experience_case.get_global_rect().get_center()
	touch.pressed = true
	root.push_input(touch, true)
	expected = game.main.project_to_belt(camera, touch.position)
	check(game.bat.target.is_equal_approx(expected), "touch aims through XP dial")
	touch.pressed = false
	root.push_input(touch, true)

func check_values(game: Node) -> void:
	var hud = game.review.flow
	var machine = hud.machine
	check(machine.score.text == "0" and machine.level.text == "1", "fresh score and level")
	game.survival.score = 4152
	game.survival.progression.earn(21, 0)
	game.survival.reserve = game.survival.rules.capacity * 1.05
	hud.show_state(game.survival.hud())
	check(machine.score.text == "4,152" and machine.experience.text.begins_with("XP 21 / "), "score and XP use separate live values")
	check(machine.mode.text == "OVERFLOW" and machine.production_percent.text == "105%"
		and is_equal_approx(machine.reserve.value, 1.0) and is_equal_approx(machine.overflow.value, 0.05),
		"real overflow fraction and liquid fill")
	game.survival.overdrive = true
	hud.show_state(game.survival.hud())
	check(machine.mode.text == "OVERDRIVE" and machine.drain.text == "−%.1f/s" % game.survival.hud().drain_per_s,
		"Overdrive and drain follow game state")
	game.survival.overdrive = false
	game.survival.reserve = game.survival.rules.capacity * 0.62
	hud.show_state(game.survival.hud())
	check(machine.mode.text == "PRODUCTION" and machine.production_percent.text == "62%"
		and is_equal_approx(machine.reserve.value, 0.62) and machine.overflow.value == 0,
		"production gauge follows depleting reserve")

func check_authored_edit() -> void:
	var edited := MACHINE.instantiate()
	var caption := edited.get_node("Header/Score/ScoreCaption") as Label
	caption.text = "POINTS"
	var copy := PackedScene.new()
	var path := "user://candy_hud_fixture.tscn"
	if copy.pack(edited) != OK or ResourceSaver.save(copy, path) != OK:
		check(false, "save authored HUD override")
		edited.free()
		return
	edited.free()
	var restored := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	if restored == null:
		check(false, "reload authored HUD override")
		return
	var reloaded := restored.instantiate()
	var original := MACHINE.instantiate()
	root.add_child(reloaded)
	root.add_child(original)
	reloaded.show_time(90)
	check(reloaded.get_node("Header/Score/ScoreCaption").text == "POINTS" and reloaded.elapsed.text == "01:30",
		"saved caption survives reload and live update")
	check(original.get_node("Header/Score/ScoreCaption").text == "SCORE" and original.elapsed.text == "00:00",
		"original scene instance independent of edited HUD")
	reloaded.free()
	original.free()

func render_play() -> void:
	root.size = Vector2i(1280, 720)
	var game = current_scene.assembly
	await frames()
	# Let the regular spawner and bat generate the cast, score and XP.
	for i in 360:
		await physics_frame
		if game.survival.waiting_for_choice():
			game._choose(game.survival.hud().choices[0].id)
		var lead: float = game.bat.snapshot().next_impact_s
		for target in game.population.active:
			var point: Vector2 = target.point() + Vector2(0, game.main.settings.belt_speed * lead)
			if absf(point.y) < 2.0:
				game.bat.set_target(point)
				break
	check(game.survival.score > 0 and game.survival.progression.xp > 0, "render contains earned score and XP")
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	check(image.save_png("res://docs/qa/candy_hud/gameplay.png") == OK, "save live gameplay render")

func run() -> void:
	check_authored_edit()
	root.size = Vector2i(992, 620)
	change_scene_to_packed(MENU)
	await scene_changed
	current_scene._play()
	await scene_changed
	var game = current_scene.assembly
	var timer: Label = game.review.flow.elapsed_time
	check(timer.text == "00:00", "starts at zero from menu")
	game.population.spawn_delay = 1000.0
	check_values(game)
	for dimensions in [Vector2i(992, 620), Vector2i(1280, 720), Vector2i(1920, 1080)]:
		root.size = dimensions
		await frames()
		check(root.size == dimensions, "applied requested size")
		check_layout(game)
		game.review.tools_button.button_pressed = true
		await frames()
		check(game.review.scroll.visible and not timer.get_parent().get_global_rect().intersects(
			game.review.scroll.get_global_rect()), "clear of open Review controls at %s" % dimensions)
		game.review.tools_button.button_pressed = false
		await frames()
		check_targeting(game)

	var key := InputEventKey.new()
	key.keycode = KEY_F1
	key.pressed = true
	root.push_input(key, true)
	await frames()
	check(game.review.debug.visible and "Synergies" in game.review.debug.text, "F1 still shows M04 diagnostics")
	game.review.dispatch(&"review_debug")

	game.survival.elapsed_s = 59.80
	await frames()
	check(timer.text == "00:59", "last second of first minute")
	game.main.review_action(&"review_pause")
	var stopped: float = game.survival.elapsed_s
	await create_timer(0.30).timeout
	check(paused and game.survival.elapsed_s == stopped and timer.text == "00:59", "pause freezes timer")
	game.main.review_action(&"review_pause")
	await create_timer(0.36).timeout
	check(not paused and timer.text == "01:00", "resume crosses minute")
	check(is_equal_approx(game.monitor._t, game.survival.elapsed_s), "timer uses recorded clock")

	game.survival.progression.earn(game.survival.progression.next_level_xp, 0)
	var picker = game.review.picker
	for i in 12:
		if paused and picker.visible:
			break
		await physics_frame
	await frames()
	if not paused or not picker.visible:
		check(false, "expected a paused perk offer")
		quit(1)
		return
	stopped = game.survival.elapsed_s
	var shown := timer.text
	for dimensions in [Vector2i(1920, 1080), Vector2i(1280, 720), Vector2i(992, 620)]:
		root.size = dimensions
		await frames()
		check(timer.is_visible_in_tree() and not timer.get_parent().get_global_rect().intersects(
			picker.title.get_global_rect()), "clear of perk title at %s" % dimensions)
	check(paused and picker.visible and game.survival.elapsed_s == stopped and timer.text == shown,
		"perk selection freezes the timer (paused=%s, visible=%s, time=%s/%s, text=%s/%s)" %
		[paused, picker.visible, game.survival.elapsed_s, stopped, timer.text, shown])
	picker._choose(0)
	await physics_frame
	await physics_frame
	await frames()
	check(not paused and game.survival.elapsed_s > stopped, "perk choice resumes clock")
	check(game.review.flow.machine.level.text == "2", "level medallion updates")

	game.survival.elapsed_s = 125.60
	game.survival.reserve = 0.001
	await physics_frame
	await physics_frame
	await frames()
	check(game.survival.game_over and game.review.terminal.visible and timer.is_visible_in_tree()
		and timer.text == "02:05", "game over displays final time")
	var log := FileAccess.get_file_as_string(game.monitor.logbook.path + ".jsonl")
	var last = JSON.parse_string(log.split("\n", false)[-1]) if not log.is_empty() else null
	check(last is Dictionary and last.event == "end" and
		is_equal_approx(last.t, game.survival.summary().elapsed_s), "final time matches saved diagnostic log")
	check(not timer.get_parent().get_global_rect().intersects(game.review.terminal.get_global_rect()),
		"clear of results and Play again")
	await frames()
	check(timer.text == "02:05", "final time stays frozen")
	game.review.play_again.pressed.emit()
	await scene_changed
	await frames()
	check(not paused and current_scene.assembly.review.flow.elapsed_time.text == "00:00", "Play again resets to zero")
	check(current_scene.assembly.review.flow.machine.score.text == "0", "Play again resets score")
	if "--render-hud" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless":
		await render_play()
	print("Candy HUD: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
