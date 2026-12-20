extends SceneTree

const MENU = preload("res://scenes/main/MainMenu.tscn")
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
		and absf(bounds.get_center().x - screen.get_center().x) < 1.0, "centred timer " + label)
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
	print("Layout ", label, " timer=", bounds, " deck top=", deck.position.y)

func run() -> void:
	root.size = Vector2i(992, 620)
	change_scene_to_packed(MENU)
	await scene_changed
	current_scene._play()
	await scene_changed
	var game = current_scene.assembly
	var timer: Label = game.review.flow.elapsed_time
	check(timer.text == "00:00", "starts at zero from menu")
	game.population.spawn_delay = 1000.0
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
	game._choose(game.survival.hud().choices[0].id)
	await physics_frame
	await physics_frame
	await frames()
	check(not paused and game.survival.elapsed_s > stopped, "perk choice resumes clock")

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
	print("Run timer: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
