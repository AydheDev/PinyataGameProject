extends SceneTree
## Isolated scripted session. No edits to the selected level or shared tuning.
const Rules = preload("res://resources/configuration/survival.tres")
const Progress = preload("res://scripts/systems/progression.gd")
const Links = preload("res://scripts/systems/build_links.gd")
const Chain = preload("res://scripts/entities/chain.gd")
const Summary = preload("res://scripts/diagnostics/summary.gd")
var checks := 0
var failures := 0
var results := []

func _initialize() -> void:
	run.call_deferred()

func check(condition: bool, detail: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(detail)

func unit() -> void:
	var deck = Rules.for_run().progression
	var plain = Rules.for_run().progression
	plain.synergies.clear()
	check(deck.synergies.size() == 4 and Rules.progression.synergies.size() == 4, "isolated decks")
	var linked := Progress.new(deck, 152)
	var control := Progress.new(plain, 152)
	linked.earn(0, 50)
	control.earn(0, 50)
	var spent := {}
	for round_index in 50:
		if linked.choices.is_empty():
			break
		var ids := linked.choices.map(func(c): return c.id)
		check(ids == control.choices.map(func(c): return c.id), "seeded choices unchanged")
		var id: StringName = ids[0]
		check(linked.choose(id) and control.choose(id), "legal mirrored pick")
		for perk in deck.perks:
			if perk.id == id:
				check(linked.ranks[id] <= perk.limit, "individual cap")
				for tag in perk.tags:
					spent[tag] = spent.get(tag, 0) + 1
					check(spent[tag] <= deck.tag_limits[tag], "shared tag budget")
	check(linked.pending == 0 and control.pending == 0 and linked._rng.state == control._rng.state, "exhausted, no extra RNG")
	var ranks := {&"reach": 1}
	check(Links.profile(deck, ranks, []).jumps == 0, "one half inactive")
	ranks[&"rhythm"] = 2
	var live := Links.profile(deck, ranks, [])
	check(live.jumps == 2 and live.damage == 2, "Live Wire once despite ranks")
	ranks.merge({&"smash_core": 1, &"batter": 1, &"quake": 1, &"frenzy": 1})
	var normal := Links.profile(deck, ranks, [])
	check(normal.jumps == 3 and normal.damage == 3.5 and is_equal_approx(normal.reach_m, 4.2), "stack best damage and reach")
	var full := Links.profile(deck, ranks, [&"quake", &"frenzy"])
	check(full.jumps == 4 and full.damage == 5 and is_equal_approx(full.reach_m, 4.8), "conditional pair and cap")
	var pool := []
	for i in range(50, 0, -1):
		pool.append({"id": i, "position": Vector2(2, 0), "weak": true, "hp": 50.0})
	full.jumps = 999
	var arcs := Chain.trace(full, Vector2.ZERO, pool)
	check(arcs.map(func(row): return row.id) == [1, 2, 3, 4], "stable ties, hard bound, no repeated targets")
	pool.back().weak = false
	check(Chain.trace(full, Vector2.ZERO, pool).size() == 1, "durable survivor stops chain")
	check(Chain.trace(live, Vector2(-2.21, 0), pool).is_empty(), "outside reach")
	check(Chain.trace(live, Vector2(-2.2, 0), pool).size() == 1, "inclusive edge")
	var copy_path := "user://private-deck-%s.tres" % Time.get_ticks_usec()
	deck.synergies[0].jumps = 1
	check(ResourceSaver.save(deck, copy_path) == OK, "save editable recipe")
	var reopened = ResourceLoader.load(copy_path, "", ResourceLoader.CACHE_MODE_IGNORE)
	check(reopened.synergies[0].jumps == 1 and Rules.progression.synergies[0].jumps == 2, "saved local edit, original preserved")

func choose_tile(picker: Control, wanted: StringName) -> void:
	await process_frame
	await process_frame
	var index := -1
	for i in picker.offer.size():
		if picker.offer[i].id == wanted:
			index = i
	check(index >= 0, "expected offer " + wanted)
	if index < 0:
		return
	var point: Vector2 = picker.cards.get_child(index).get_global_rect().get_center()
	picker.touch_edge(1, true, point)
	picker.touch_edge(1, false, point)
	await process_frame
	await process_frame

func tap(game: Node) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	game.forward_primary(event, false)
	event.pressed = false
	game.forward_primary(event, false)

func spawn_line(game: Node) -> void:
	var center: Vector2 = game.bat.snapshot().position
	for z in [0.0, 3.6, 7.2]:
		game.population.spawn_at(&"bird", center + Vector2(0, z))

func read_run(path: String) -> Dictionary:
	var reader := Summary.new()
	for line in FileAccess.get_file_as_string(path + ".jsonl").split("\n", false):
		reader.consume(line)
	return reader.report()

func run() -> void:
	unit()
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	check(current_scene.name == "MainMenu", "menu launched")
	current_scene.get_node("%Play").pressed.emit()
	await scene_changed
	var level = current_scene
	check(level.scene_file_path == "res://scenes/main/Main.tscn", "menu selection")
	var game = level.assembly
	game.set_physics_process(false)
	var pop = game.population
	var s = game.survival
	var bat = game.bat
	var picker = level.review.picker
	var path: String = game.monitor.logbook.path
	var shot: Transform3D = game.environment.render.transform
	check(is_equal_approx(level.settings.belt_length, 22.07575) and level.settings.belt_speed == 3, "authored path")
	check(is_equal_approx(pop.encounter_schedule.late_s, 135), "tuned schedule")
	pop.spawn_delay = 100
	pop.swing_resolved.connect(func(row): results.append(row))
	s.progression.earn(0, 2)
	game._check_run()
	check(paused and picker.visible and s.elapsed_s == 0, "two picks pause")
	await choose_tile(picker, &"reach")
	check(paused and s.progression.pending == 1, "queued pick stays paused")
	var hints: Array = picker.offer.filter(func(c): return c.id == &"rhythm" and c.get("unlocks", false))
	check(hints.size() == 1 and hints[0].link == "Live Wire", "unlock shown before pick")
	for dimensions in [Vector2i(992,620), Vector2i(1280,720), Vector2i(844,390), Vector2i(390,844)]:
		root.size = dimensions
		await process_frame
		await process_frame
		var bounds: Rect2 = picker.cards.get_global_rect()
		check(Rect2(Vector2(-1,-1), Vector2(dimensions) + Vector2(2,2)).encloses(bounds), "all tiles visible " + str(dimensions))
	root.size = Vector2i(1280,720)
	await choose_tile(picker, &"rhythm")
	check(not paused and not picker.visible and s.progression.active_links().has("Live Wire"), "touch unlock and resume")
	if paused:
		quit(1)
		return
	spawn_line(game)
	var parcel = pop.spawn_at(&"positive", bat.snapshot().position + Vector2(0, 3.2))
	bat.advance(level.settings.swing_interval)
	check(bat.late_open and s.score == 10 and pop.active.size() == 3 and s.chain_hits == 0, "no speculative credit")
	tap(game)
	check(results.size() == 1 and results[0].late and results[0].chain_hits == 2, "late chain settles once")
	check(pop.active.size() == 1 and pop.active[0] == parcel and s.score == 30 and s.progression.xp == 30, "parcel skipped, no duplicate payment")
	check(s.progression.hits.smash == 1 and game.effects.waiting.get_child_count() == 3, "one successful contact, shared freeze")
	check(game.effects.accents.get_child_count() >= 4 and level.review.result.text.contains("Arc"), "arc feedback")
	check(game.effects.is_holding() and game.effects.hold_duration <= game.effects.max_hold, "bounded hold")
	game.effects.advance_feedback(0.3)
	parcel.position.z = -8
	spawn_line(game)
	bat.advance(level.settings.swing_interval - 0.05)
	tap(game)
	var snap: Dictionary = bat.snapshot()
	snap.next_impact_s = 0.0
	var rows: Array = pop.snapshot()
	var expected := s.forecast(snap, rows, &"smash", true, bat.combat) as Dictionary
	check(snap.armed and expected.contacts.size() == 1 and expected.achievable == 1.5 and rows == pop.snapshot(), "armed forecast chains, pure")
	bat.advance(0.05)
	check(results.size() == 2 and not results.back().late and s.chain_kills == 4 and s.score == 60, "early chain")
	game.effects.advance_feedback(0.3)
	level.review.dispatch(&"review_debug")
	await process_frame
	check(level.review.debug.text.contains("Live Wire") and level.review.debug.text.contains("Arc hits 4"), "F1 diagnostics")
	# Force only the perk ranks here to cover high-level pairs without generating XP.
	s.progression.ranks[&"yield"] = 1
	s.progression.ranks[&"jackpot"] = 1
	for i in 5:
		pop.spawn_at(&"bird", Vector2.ZERO)
	pop.resolve_impact(3, Vector2.ZERO)
	check(s.combo_candy == 9 and s.score == 124 and s.chain_hits == 4, "ordinary group capped at three extra rewards")
	check(game.environment.render.transform.is_equal_approx(shot), "camera stays authored")
	game.effects.advance_feedback(0.3)
	level.review_action(&"review_restart")
	await scene_changed
	var report := read_run(path)
	check(not report.is_empty(), "readable restart history")
	if not report.is_empty():
		check(report.total.chain_hits == 4 and report.total.chain_kills == 4 and report.total.combo_candy == 9 and report.total.earned == 124, "history reconciles")
		check(report.choices.back().links == ["Live Wire"] and report.end.reason == "restart", "choice and restart recorded")
	game = current_scene.assembly
	game.set_physics_process(false)
	check(game.survival.progression.active_links().is_empty() and game.survival.chain_hits == 0 and game.survival.combo_candy == 0 and game.effects.accents.get_child_count() == 0, "restart clears build and FX")
	var retry = game.survival
	retry.progression.ranks = {&"yield": 1, &"jackpot": 1, &"reach": 1, &"rhythm": 1}
	var retry_path: String = game.monitor.logbook.path
	spawn_line(game)
	game.bat.advance(current_scene.settings.swing_interval)
	check(retry.score == 11 and retry.combo_candy == 0, "one direct kill before late tap")
	tap(game)
	check(retry.score == 39 and retry.combo_candy == 6 and retry.chain_hits == 2, "late pair pays only two additional kills")
	game.effects.advance_feedback(0.3)
	for frame in 22:
		await process_frame
	check(game.effects.accents.get_child_count() == 0, "arcs clean up without restart")
	retry.advance(100)
	game.monitor.production()
	game._check_run()
	check(paused and retry.game_over and retry.progression.active_links().is_empty(), "loss resets ranks")
	var terminal: Dictionary = retry.summary()
	check(terminal.get("chain_kills") == 2 and terminal.get("combo_candy") == 6 and terminal.links.size() == 2, "frozen final build")
	for dimensions in [Vector2i(844,390), Vector2i(390,844)]:
		root.size = dimensions
		await process_frame
		await process_frame
		var bounds: Rect2 = current_scene.review.terminal.get_global_rect()
		check(Rect2(Vector2(-1,-1), Vector2(dimensions) + Vector2(2,2)).encloses(bounds), "final totals fit " + str(dimensions) + str(bounds))
	root.size = Vector2i(1280,720)
	var loss := read_run(retry_path)
	check(not loss.is_empty() and loss.total.combo_candy == 6 and loss.total.chain_kills == 2 and loss.end.score == 39, "terminal history includes late bonus once")
	current_scene.review.play_again.pressed.emit()
	await scene_changed
	game = current_scene.assembly
	game.set_physics_process(false)
	var fresh = game.survival
	check(not paused and fresh.progression.ranks.is_empty() and fresh.elapsed_s == 0, "Play again resets build and clock")
	fresh.progression.ranks = {&"batter": 1, &"smash_core": 1, &"quake": 1, &"frenzy": 1}
	var builds: Dictionary = fresh.progression.ranks.duplicate()
	fresh.progression.ranks.merge({&"reach": 1, &"rhythm": 1, &"yield": 1, &"jackpot": 1})
	root.size = Vector2i(390,844)
	current_scene.review.dispatch(&"review_debug")
	for frame in 4:
		await process_frame
	var debug = current_scene.review.debug
	check(debug.text.contains("Thunderclap") and debug.text.contains("Candy Combo") and debug.size.x < 378, "all four names fit narrow F1")
	fresh.progression.ranks = builds
	root.size = Vector2i(1280,720)
	var impacts := []
	game.population.swing_resolved.connect(func(row): impacts.append(row))
	for number in range(1, 5):
		game.population.spawn_at(&"bird", Vector2.ZERO)
		game.population.spawn_at(&"bird", Vector2(0, 4.1 if number >= 3 else 3.1))
		game.population.resolve_impact(number, Vector2.ZERO, {"boosted": true, "radius": 2.9})
		var shot_result: Dictionary = impacts.back()
		check(shot_result.chain_kills == 1 and shot_result.links.damage == (5.0 if number >= 3 else 3.5), "Shatter then Thunderclap on contacts 3 and 4")
		check(fresh.progression.hits.smash == number and game.population.active.is_empty(), "jumps never increment trigger counters")
		game.effects.advance_feedback(0.3)
	current_scene.return_to_menu()
	await scene_changed
	check(current_scene.name == "MainMenu" and not paused, "back to menu")
	print("M04 checks=", checks, " failures=", failures)
	quit(1 if failures else 0)
