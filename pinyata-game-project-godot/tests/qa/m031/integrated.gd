extends SceneTree
## Integrated Main only. Events stay in this Godot viewport.
var checks := 0
var failures := 0
var game
var ui
var pop
var bat
var run_state
var exits := []
var results := []
var device := false

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func frames(count: int) -> void:
	for i in count:
		await process_frame

func bind_main() -> void:
	game = current_scene.assembly
	ui = current_scene.get_node("Review")
	pop = game.population
	pop.spawn_delay = 1000.0
	bat = game.bat
	run_state = game.survival
	exits.clear()
	results.clear()
	run_state.candy_stolen.connect(func(event): exits.append(event))
	pop.swing_resolved.connect(func(hit): results.append(hit))

func key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	root.push_input(event, true)
	event.pressed = false
	root.push_input(event, true)

func pointer(at: Vector2, down: bool, touch := false, index := 0) -> void:
	var event: InputEvent
	if touch:
		event = InputEventScreenTouch.new()
		event.index = index
	else:
		event = InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
	event.position = at
	event.pressed = down
	root.push_input(event, true)

func move(at: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = at
	root.push_input(motion, true)

func tap(at: Vector2, touch := false) -> void:
	pointer(at, true, touch)
	pointer(at, false, touch)

func project(point: Vector2) -> Vector2:
	return game.environment.stable_camera().unproject_position(Vector3(point.x, 0, point.y))

func frozen() -> Array:
	return [bat.snapshot(), pop.run_seconds, run_state.elapsed_s, run_state.reserve,
		game.effects.hold_left, game.environment.drive_mix, game.effects.audio.last_step]

func restart() -> void:
	key(KEY_R)
	await scene_changed
	check(not is_instance_valid(game) and not paused, "old scene released and clock resumed")
	bind_main()
	check(not run_state.game_over and run_state.score == 0 and run_state.progression.xp == 0
		and run_state.belt_stats().kills == 0 and bat.held.is_empty() and pop.pending.is_empty()
		and ui.flow.theft_layer.get_child_count() == 0 and game.environment.drive_mix == 0,
		"fresh balances, input, effects and diagnostics")

func await_window() -> void:
	for i in 90:
		if not game.input_locked() and bat.snapshot().next_impact_s <= 0.09:
			return
		await physics_frame
	check(false, "early window reached")

func strike(kind: StringName, touch := false) -> void:
	await await_window()
	var location := Vector2(0, -bat.snapshot().next_impact_s * current_scene.settings.belt_speed)
	pop.spawn_at(kind, location).side_speed = 0
	tap(project(Vector2.ZERO), touch)
	check(bat.armed, "fresh input armed")
	var before: int = bat.swing_id
	for i in 12:
		await physics_frame
		if bat.swing_id > before:
			break
	check(bat.swing_id == before + 1 and results.back().boosted, "timed contact through Main")

func movement_and_hold() -> void:
	await frames(4)
	for code in [KEY_1, KEY_2, KEY_3, KEY_SHIFT]:
		key(code)
	check(current_scene != null and current_scene.assembly == game and bat.mode == &"smash", "old bindings inactive")
	move(project(Vector2(-3, 1)))
	check(bat.target.distance_to(Vector2(-3, 1)) < 0.001, "mouse projection")
	pointer(project(Vector2(1, 1)), true, true)
	var drag := InputEventScreenDrag.new()
	drag.position = project(Vector2(2, -2))
	root.push_input(drag, true)
	check(bat.target.distance_to(Vector2(2, -2)) < 0.001, "touch drag")
	pointer(ui.pause_button.get_global_rect().get_center(), false, true)
	check(current_scene.aiming_finger == -1 and bat.held.is_empty(), "release over controls")
	move(project(Vector2.ZERO))
	var z: float = -bat.snapshot().next_impact_s * current_scene.settings.belt_speed
	for x in [-1.25, 0, 1.25, 2.65]:
		pop.spawn_at(&"bird", Vector2(x, z)).side_speed = 0
	for i in 50:
		await physics_frame
		if game.effects.is_holding():
			break
	check(bat.late_open and run_state.score == 30 and results.is_empty(), "contact credit during pending window")
	key(KEY_SPACE)
	var state := frozen()
	tap(project(Vector2(2, 3)), true)
	await frames(10)
	check(paused and frozen() == state and results.is_empty(), "manual pause blocks input and drain")
	key(KEY_SPACE)
	await physics_frame
	tap(project(Vector2.ZERO), true)
	check(results.size() == 1 and results[0].late and results[0].kills.size() == 4
		and run_state.score == 40 and run_state.progression.xp == 40, "late fourth kill pays once")
	check(game.effects.last_upgrade == 1 and game.effects.audio.last_swing == bat.swing_id, "late feedback and beat")
	await frames(24)
	key(KEY_F1)
	await frames(4)
	check(ui.debug.is_visible_in_tree() and ui.scroll.visible and ui.debug.text.contains("Kills 4")
		and ui.debug.text.contains("0-30s") and ui.debug.text.contains("Entry"), "F1 animal report")
	key(KEY_F1)

func escapes_and_terminal() -> void:
	var reserve: float = run_state.reserve
	var elapsed: float = run_state.elapsed_s
	for item in [[&"bird", -3], [&"donkey", 0], [&"turtle", 3], [&"positive", 5]]:
		pop.spawn_at(item[0], Vector2(item[1], 9.1))
	await physics_frame
	await physics_frame
	check(exits.size() == 3 and run_state.score == 10 and run_state.progression.xp == 40,
		"simultaneous exits deduct 30 score, parcel exempt, earned XP retained")
	var drain: float = run_state.rules.cost(elapsed, run_state.elapsed_s - elapsed)
	check(absf(reserve - run_state.reserve - drain - 30) < 0.001, "meter deduction plus normal drain")
	check(ui.flow.theft_layer.get_child_count() == 3, "one visible trail per theft")
	for i in mini(exits.size(), 3):
		var amount: int = [5, 10, 15][i]
		var loss: Label = ui.flow.theft_layer.get_child(i).get_child(-1)
		print("Exit ", exits[i], " label ", loss.text)
		check(exits[i].score_loss == amount and exits[i].quota_loss == amount
			and loss.text.contains("-%d score" % amount) and loss.text.contains("-%.1f candy" % amount),
			"event and theft label match")
	check(not device or game.effects.audio.voices.theft.stream == game.effects.audio.bank.theft, "theft sound routed")
	var meter_loss: float = reserve - run_state.reserve - drain
	await frames(4)
	check(ui.flow.stats.text.contains("Score 10") and ui.flow.stats.text.contains("Earned XP 40"), "distinct HUD values")
	print("Three exits: score ", run_state.score, " XP ", run_state.progression.xp, " reserve loss excluding drain ", meter_loss)
	await frames(52)
	check(ui.flow.theft_layer.get_child_count() == 0, "theft feedback retired")
	# Put a theft and a strike on the same tick. The exit has priority.
	bat.elapsed = current_scene.settings.swing_interval - 0.005
	run_state.reserve = 6.0
	pop.spawn_at(&"turtle", Vector2(0, 9.1))
	var swings: int = bat.swing_id
	await frames(4)
	check(paused and run_state.game_over and bat.swing_id == swings and ui.terminal.visible,
		"terminal theft prevents a same-tick swing")
	var final: Dictionary = run_state.summary()
	check(exits.back().score_loss == 10 and exits.back().quota_loss < 6.0 and final.score == 0 and final.xp == 40
		and final.belt_stats.kills == 4 and final.belt_stats.escapes == 4, "terminal capped loss, XP and belt summary")
	check(ui.summary.text.contains("Score 0") and ui.summary.text.contains("XP 40")
		and ui.summary.text.contains("Escapes 4"), "terminal report visible")
	for size_px in [Vector2i(390,844), Vector2i(844,390)]:
		root.size = size_px
		await frames(4)
		print("Summary ", size_px, " bounds ", ui.terminal.get_global_rect())
		check(root.get_visible_rect().encloses(ui.terminal.get_global_rect()), "terminal fit " + str(size_px))
	ui.play_again.pressed.emit()
	await scene_changed
	bind_main()
	check(not paused and run_state.score == 0 and run_state.reserve == 150 and not ui.terminal.visible, "Play again")

func card_point(index: int) -> Vector2:
	return ui.picker.cards.get_child(index).get_global_rect().get_center()

func offers() -> void:
	# Exercise both a real parcel payout and a guaranteed bonus alongside two levels.
	run_state.rules.belt_reward_chance = 0
	await strike(&"positive")
	check(run_state.score == 50 and run_state.progression.xp == 50 and run_state.belt_stats().kills == 0,
		"parcel pays 50 and excludes animal stats")
	run_state.rules.belt_reward_chance = 1
	var curve = run_state.rules.progression
	run_state.rules.bonus_points = curve.cost(1) + curve.cost(2) - run_state.progression.xp
	await strike(&"positive", true)
	await frames(4)
	check(paused and ui.picker.visible and ui.picker.title.text.contains("Rare") and
		run_state.progression.pending == 3 and ui.picker.cards.get_child_count() == 3, "two levels and one belt pick")
	var state := frozen()
	for size_px in [Vector2i(390,844), Vector2i(844,390), Vector2i(1152,720)]:
		root.size = size_px
		await frames(5)
		var rect: Rect2 = game.environment.projected_belt_rect()
		rect = rect.intersection(Rect2(Vector2(6, 6), Vector2(size_px) - Vector2(12, 12)))
		var cards: Rect2 = ui.picker.cards.get_global_rect()
		print("Belt ", rect, " cards ", cards)
		check(rect.position.distance_to(cards.position) < 2 and rect.size.distance_to(cards.size) < 2,
			"cards cover stable projected belt " + str(size_px))
		check(rect.has_point(card_point(0)) and rect.has_point(card_point(2)), "outer cards over deck")
		for tile in ui.picker.cards.get_children():
			var description = tile.get_child(0).get_child(2)
			check(description.text == ui.picker.offer[tile.get_index()].description and tile.get_global_rect().grow(1).encloses(description.get_global_rect()), "inline description fits")
	var first := card_point(0)
	key(KEY_SPACE)
	check(frozen() == state and paused and bat.held.is_empty(), "no modal, aim, pause or beat leak")
	tap(first, true)
	await frames(4)
	check(run_state.progression.pending == 2 and paused,
		"one touch advances only one offer")
	move(card_point(1))
	check(run_state.progression.pending == 2, "hover leaves offer intact")
	tap(card_point(1))
	await frames(4)
	check(run_state.progression.pending == 1 and paused and run_state.reserve == state[3], "queued mouse selection")
	tap(card_point(2), true)
	await frames(3)
	check(not paused and not ui.picker.visible and run_state.progression.pending == 0 and
		bat.held.is_empty() and not bat.armed and bat.target == state[0].target, "last touch stays out of gameplay")
	print("Parcel score ", run_state.score, ", three picks committed, ranks ", run_state.progression.ranks)

func overdrive() -> void:
	var initial: float = current_scene.settings.swing_interval
	run_state.rules.belt_reward_chance = 0
	run_state.progression.earn(95)
	run_state.reserve = 290
	await strike(&"positive")
	var audio = game.effects.audio
	check(run_state.overdrive and run_state.reserve == 300 and audio.overdrive
		and is_equal_approx(current_scene.settings.swing_interval, initial / 1.4), "activation on real contact")
	var finish_without_refill: float = run_state.elapsed_s + run_state.rules.time_to_normal(
		run_state.elapsed_s, run_state.reserve - 150, run_state.overdrive_s)
	await frames(18)
	check(game.environment.drive_mix > 0.7 and ui.flow.was_overdrive and
		is_equal_approx(run_state.hud().animal_rate_multiplier, 1.15), "world and arrivals boosted")
	key(KEY_SPACE)
	var state := frozen()
	await frames(10)
	check(paused and state == frozen() and not audio.voices.kick.playing, "Overdrive pause silences music and holds lighting")
	key(KEY_SPACE)
	# Force one bonus-stream arrival while regular arrivals remain disabled.
	pop._bonus_phase = 0.99999
	await frames(3)
	check(pop.active.size() == 1 and pop.active[0].kind in [&"bird", &"donkey", &"turtle"],
		"bonus stream delivers an animal")
	var bonus_age: float = run_state.overdrive_s
	await strike(&"bird", true)
	check(run_state.overdrive_s > bonus_age and run_state.progression.xp == 160, "Overdrive animal credit")
	check(paused and ui.picker.visible, "level stops burn")
	await frames(3)
	tap(card_point(0))
	await frames(4)
	var extended: float = run_state.elapsed_s + run_state.rules.time_to_normal(
		run_state.elapsed_s, run_state.reserve - 150, run_state.overdrive_s)
	check(extended > finish_without_refill and not paused, "active refill extends burn")
	var synced := true
	var live_kick := false
	var seen := 0
	for i in 320:
		await physics_frame
		if not run_state.overdrive:
			break
		synced = synced and audio.last_swing == bat.swing_id and audio.overdrive
		live_kick = live_kick or audio.voices.kick.playing
		seen += 1
	check(synced and seen > 60 and (not device or live_kick), "music follows bat through swings")
	check(not run_state.overdrive and run_state.elapsed_s >= extended - 0.001 and
		run_state.overdrive_s == 0 and run_state.hud().animal_rate_multiplier == 1, "burn expires and spawn boost ends")
	await frames(24)
	check(game.environment.drive_mix == 0 and not audio.overdrive and not audio.voices.kick.playing and
		not audio.voices.bass.playing and not ui.flow.was_overdrive and
		is_equal_approx(current_scene.settings.swing_interval, run_state.effective_stats().interval_s),
		"world, music and inherited cadence restored")
	print("Overdrive projected end %.3f, extended %.3f; beat samples %d, kick playing %s" % [
		finish_without_refill, extended, seen, live_kick])

func diagnostic_phases() -> void:
	# Exercise actual belt contacts at controlled run times without waiting for
	# an unattended run to survive long enough to reach every phase.
	var edge: float = current_scene.settings.belt_length * 0.42
	var positions := [-edge, 0.0, edge]
	var times := [2.0, 40.0, 95.0]
	for i in 3:
		while game.effects.is_holding():
			await physics_frame
		run_state.elapsed_s = times[i]
		var point := Vector2(0, positions[i])
		move(project(point))
		await await_window()
		var travel: float = bat.snapshot().next_impact_s * current_scene.settings.belt_speed
		pop.spawn_at(&"bird", point - Vector2(0, travel)).side_speed = 0
		tap(project(point))
		await frames(10)
		check(run_state.belt_stats().kills == i + 1, "animal contact in phase %d" % i)
	key(KEY_F1)
	await frames(4)
	var report: Dictionary = run_state.belt_stats()
	check(ui.debug.text.contains("1 / 1 / 1") and ui.debug.text.contains("mean %.1f%%" % report.phases.middle.mean_pct) and absf(report.phases.middle.mean_pct - 50.0) < 1.0
		and report.sections == [1, 0, 1, 0, 1], "diagnostic location counts")
	for label in ["0-30s", "30-90s", "90s+"]:
		check(ui.debug.text.contains(label + "   Kills 1"), "diagnostic " + label)
	print("Placed birds, belt sections ", report.sections, " phase means ",
		report.phases.opening.mean_pct, " / ", report.phases.middle.mean_pct, " / ", report.phases.late.mean_pct)

func run() -> void:
	root.size = Vector2i(1152,720)
	device = AudioServer.get_driver_name() != "Dummy"
	print("M03.1 integrated, driver ", AudioServer.get_driver_name())
	if change_scene_to_file("res://scenes/main/Main.tscn") != OK:
		quit(1)
		return
	await scene_changed
	bind_main()
	for i in 6:
		await restart()
	print("Six immediate restarts completed")
	await movement_and_hold()
	await escapes_and_terminal()
	await offers()
	await restart()
	await overdrive()
	await restart()
	await diagnostic_phases()
	await restart()
	print("M03.1 Main checks ", checks, " failures ", failures)
	quit(1 if failures else 0)
