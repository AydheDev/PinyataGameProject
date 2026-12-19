extends SceneTree

var main
var game
var ui
var results: Array[Dictionary] = []
var failures := 0
var checks := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func key(code: Key, down := true) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = down
	root.push_input(event, true)

func edge(point: Vector2, down: bool, finger := -1, button := MOUSE_BUTTON_LEFT) -> void:
	var event: InputEvent
	if finger < 0:
		event = InputEventMouseButton.new()
		event.button_index = button
	else:
		event = InputEventScreenTouch.new()
		event.index = finger
	event.position = point
	event.pressed = down
	root.push_input(event, true)

func pixel(point: Vector2) -> Vector2:
	return game.environment.stable_camera().unproject_position(Vector3(point.x, 0, point.y))

func ticks(count: int) -> void:
	for i in count:
		await physics_frame

func bind() -> void:
	main = current_scene
	game = main.assembly
	ui = main.get_node("Review")
	results.clear()
	game.population.swing_resolved.connect(func(result): results.append(result))
	game.population.spawn_delay = 1000

func reload_variant(variant: int) -> void:
	key([KEY_1, KEY_2, KEY_3][variant])
	await scene_changed
	bind()
	await process_frame

func enter_sweep(variant: int, touch: bool, origin: Vector2) -> void:
	if variant == 0:
		if touch:
			var pad: Vector2 = ui.move_button.get_global_rect().get_center()
			edge(pad, true, 1)
			edge(pad, false, 1)
		else:
			edge(origin, true, -1, MOUSE_BUTTON_RIGHT)
			edge(origin, false, -1, MOUSE_BUTTON_RIGHT)
	elif variant == 1:
		if touch:
			edge(ui.move_button.get_global_rect().get_center(), true, 1)
		else:
			edge(origin, true, -1, MOUSE_BUTTON_RIGHT)
	else:
		edge(origin, true, 1 if touch else -1)
		var drag: InputEvent
		if touch:
			drag = InputEventScreenDrag.new()
			drag.index = 1
		else:
			drag = InputEventMouseMotion.new()
			drag.button_mask = MOUSE_BUTTON_MASK_LEFT
		drag.position = origin + Vector2(60, 0)
		root.push_input(drag, true)
		edge(drag.position, false, 1 if touch else -1)

func place(kind: StringName, point: Vector2):
	var target = game.population.spawn_at(kind, point)
	target.side_speed = 0
	return target

func wait_contact() -> void:
	var id: int = game.bat.swing_id
	for i in 65:
		if game.bat.swing_id != id:
			break
		await physics_frame

func sweep_trial(variant: int, touch: bool) -> void:
	await reload_variant(variant)
	var bat = game.bat
	check(bat.mode == &"smash" and main.trial == variant and game.survival.reserve > 149.0 and game.survival.reserve <= 150.0, "fresh variant")
	enter_sweep(variant, touch, pixel(Vector2.ZERO))
	check(bat.mode == &"sweep", "enter sweep variant %d touch %s" % [variant, touch])
	if variant == 2:
		check(bat.direction.y > 0.95, "right swipe follows conveyor")
	# Fixture uses the same heading and landing layout for all bindings.
	var landing := Vector2(0, 7.2)
	bat.set_sweep_direction(Vector2.DOWN)
	bat.set_target(landing)
	bat.position = Vector3(0,0,landing.y)
	bat.elapsed = main.settings.swing_interval - 1.0/60.0
	place(&"negative", landing - Vector2(0, 0.1))
	place(&"bird", landing + Vector2(1.1, 0))
	await wait_contact()
	check(bat.late_open and game.effects.is_holding(), "sweep late window during hold")
	var age: float = bat.contact_age
	var reserve: float = game.survival.reserve
	key(KEY_SPACE)
	edge(pixel(landing), true)
	edge(pixel(landing), false)
	await ticks(4)
	check(paused and bat.late_open and bat.contact_age == age and game.survival.reserve == reserve and results.is_empty(), "manual pause freezes late window")
	key(KEY_SPACE)
	await ticks(2)
	var finger := 2 if touch else -1
	edge(pixel(landing), true, finger)
	edge(pixel(landing), true, finger)
	edge(Vector2(12, 12), false, finger)
	await ticks(14)
	var score: int = game.survival.score
	check(results.size() == 1 and results[0].mode == &"sweep" and results[0].late and results[0].cleared.size() == 1 and score == 10, "single late safe Sweep")
	check(game.survival.negative_breaks == 0 and bat.held.is_empty(), "no spoil or stuck strike")
	if variant == 1:
		if touch:
			edge(pixel(landing), false, 1)
		else:
			edge(pixel(landing), false, -1, MOUSE_BUTTON_RIGHT)
	check(bat.mode == (&"sweep" if variant == 0 else &"smash"), "mode persistence or release")
	print("trial=", variant, " touch=", touch, " mode_after=", bat.mode, " score=", score, " results=", results.size(), " cleared=", results[0].cleared.size() if not results.is_empty() else -1)

func run() -> void:
	root.size = Vector2i(1152,720)
	if change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")) != OK:
		quit(1)
		return
	await scene_changed
	bind()
	if "--settled" in OS.get_cmdline_user_args():
		await ticks(4)
	for variant in 3:
		for touch in [false,true]:
			await sweep_trial(variant,touch)
	await progression_trial()
	print("M03 QA checks=", checks, " failures=", failures)
	quit(0 if failures == 0 else 1)

func land(point: Vector2) -> void:
	var bat = game.bat
	bat.set_target(point)
	bat.velocity = Vector2.ZERO
	bat.position = Vector3(point.x,0,point.y)
	bat.elapsed = main.settings.swing_interval - 1.0/60.0
	var p := pixel(point)
	edge(p, true)
	edge(p, false)
	await wait_contact()
	await ticks(2)

func progression_trial() -> void:
	await reload_variant(0)
	var s = game.survival
	var refill := [0.0, 0.0]
	game.population.contact_feedback.connect(func(result):
		if result.overdrive and not result.kills.is_empty():
			refill[0] = s.reserve)
	game.population.swing_resolved.connect(func(result):
		if result.overdrive and not result.kills.is_empty():
			refill[1] = s.reserve)
	var normal_interval: float = main.settings.swing_interval
	var start_interval: float = main.settings.spawn_interval
	main.settings.power = 2
	place(&"negative", Vector2.ZERO)
	var spoiled = place(&"turtle", Vector2(2.65,0))
	await land(Vector2.ZERO)
	check(s.negative_breaks == 1 and spoiled.spoiled and s.score == 0, "Smash explodes and spoils survivor")
	await ticks(17)
	var position: Vector2 = spoiled.point()
	await land(position)
	check(s.score == 0 and results.back().kills.size() == 1 and results.back().kills[0].spoiled, "spoiled kill loses award")
	await ticks(17)
	for i in 13:
		place(&"bird", Vector2(0,9.1))
	await ticks(3)
	check(not s.game_over and s.animal_escapes == 13 and s.score == 0, "old mistake loss removed")
	# Make the rare branch and multiple level thresholds deterministic.
	s.rules.belt_reward_chance = 1.0
	s.rules.bonus_points = 1300
	place(&"positive", Vector2.ZERO)
	await land(Vector2.ZERO)
	var offer: int = s.progression.pending
	check(offer == s.progression.level and offer > 2 and s.score == 1300 and s.score == s.hud().xp and s.overdrive and paused, "rare plus multiple levels and overflow")
	var frozen: float = s.elapsed_s
	await ticks(10)
	check(s.elapsed_s == frozen and s.reserve == 300 and ui.picker.visible, "picker freezes clocks")
	var selected_unique := {}
	for i in offer:
		var choice: Dictionary = s.progression.choices[0]
		for option in s.progression.choices:
			check(not selected_unique.has(option.id), "unique excluded in later offer")
			if option.id == &"batter" or (option.id == &"smash_core" and not selected_unique.has(&"smash_core")):
				choice = option
				if choice.id == &"smash_core":
					break
		if choice.limit == 1:
			selected_unique[choice.id] = true
		ui.picker.selected.emit(choice.id)
	check(not paused and not s.waiting_for_choice(), "all offers resolved")
	var ranks: Dictionary = s.progression.ranks
	var smash: Dictionary = s.effective_stats(&"smash")
	var sweep: Dictionary = s.effective_stats(&"sweep")
	check(ranks.get(&"batter",0) >= 2 and ranks.get(&"smash_core",0) == 1 and is_equal_approx(smash.damage, 2 * sweep.damage), "stacked bat damage and unique Smash damage")
	print("offers=",offer," ranks=",ranks," smash=",smash.damage," sweep=",sweep.damage)
	check(main.settings.swing_interval < normal_interval and s.overdrive, "live Overdrive cadence")
	await ticks(48)
	var reserve: float = s.reserve
	place(&"bird", Vector2.ZERO)
	await land(Vector2.ZERO)
	var points: int = s.score - 1300
	check(points >= 15 and s.score == s.hud().xp and is_equal_approx(refill[1] - refill[0], points * 0.22) and s.overdrive, "scoring refills active Overdrive")
	await ticks(250)
	check(not s.overdrive and not s.game_over and s.reserve < 150, "Overdrive exits at normal reserve")
	var before: float = s.elapsed_s
	key(KEY_SPACE)
	await ticks(10)
	check(paused and before == s.elapsed_s, "manual pause")
	key(KEY_SPACE)
	var ended_at := 0.0
	for i in 1400:
		if s.game_over:
			ended_at = s.summary().elapsed_s
			break
		await physics_frame
	check(s.game_over and paused and ui.terminal.visible and s.summary().score >= 1315 and s.score == 0, "zero reserve leaves detached summary")
	check(main.settings.spawn_interval < start_interval and ended_at > 6, "live spawn interval ramps before loss")
	print("overdrive points=",points," reserve sample=",reserve," contact before/after=",refill," end time=",ended_at," interval start/end=", [start_interval,main.settings.spawn_interval])
	key(KEY_R)
	await scene_changed
	bind()
	check(not paused and game.survival.score == 0 and game.bat.held.is_empty() and game.survival.progression.ranks.is_empty(), "terminal restart")



