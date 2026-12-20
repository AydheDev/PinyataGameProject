extends SceneTree

var game
var main
var actual := []
var errors := 0

func _initialize() -> void:
	run.call_deferred()

func check(value: bool, label: String) -> void:
	print("PASS " if value else "FAIL ", label)
	if not value:
		errors += 1

func ticks(n: int) -> void:
	for i in n:
		await physics_frame

func tap() -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	game.forward_primary(e, false)
	e.pressed = false
	game.forward_primary(e, false)

func land(animals: Array, early: bool) -> void:
	var id: int = game.bat.swing_id
	game.bat.elapsed = main.settings.swing_interval - 0.01
	for row in animals:
		var actor = game.population.spawn_at(row[0], Vector2(row[1], -0.05))
		actor.side_speed = 0
		if row.size() > 2:
			actor.reward = row[2]
	if early:
		tap()
	for i in 4:
		if game.bat.swing_id > id:
			break
		await physics_frame

func run() -> void:
	if change_scene_to_file("res://scenes/main/Main.tscn") != OK:
		quit(1)
		return
	await scene_changed
	main = current_scene
	game = main.assembly
	var s = game.survival
	var journal = game.monitor.logbook
	print("Fixture ID ",journal.id)
	game.population.spawn_delay = 1000
	game.population.swing_resolved.connect(func(hit):
		actual.append(hit)
		print("Live swing ",hit.swing_id," late=",hit.late," timed=",hit.boosted," kills=",hit.kills.size()," score=",s.score," xp=",s.progression.xp))
	await land([],false)
	await ticks(8)
	check(actual.size() == 1 and actual[0].hits.is_empty(),"miss settled")
	await land([[&"bird",-0.7],[&"bird",0.7],[&"bird",2.5]],false)
	check(game.effects.is_holding() and game.bat.late_open and s.score == 20,"initial group, two kills")
	main.review_action(&"review_pause")
	var frozen: float = s.elapsed_s
	await ticks(8)
	check(s.elapsed_s == frozen and game.bat.late_open,"pause inside hit-stop")
	main.review_action(&"review_pause")
	tap()
	await ticks(12)
	check(actual.size() == 2 and actual[1].late and actual[1].kills.size() == 3 and s.score == 30,"late group credited once")
	await land([[&"bird",-1.0],[&"bird",1.0]],true)
	await ticks(12)
	check(actual.size() == 3 and actual[2].boosted and not actual[2].late and s.score == 50,"early group")
	for kind in [&"bird",&"donkey",&"turtle"]:
		game.population.spawn_at(kind,Vector2(0,game.main.settings.belt_length * 0.5))
	await ticks(2)
	check(s.score == 20 and s.progression.xp == 50 and s.animal_escapes == 3,"three thefts and retained XP")
	s.rules.belt_reward_chance = 0
	await land([[&"positive",0.0,270]],true)
	await ticks(2)
	check(s.score == 290 and s.progression.xp == 320 and s.waiting_for_choice() and s.overdrive,"level and OD")
	frozen = s.elapsed_s
	await ticks(12)
	check(s.elapsed_s == frozen and s.overdrive_s == 0,"picker stalls burn")
	game.review.picker.selected.emit(s.progression.choices[0].id)
	await ticks(32)
	check(s.overdrive and s.reserve < 300 and s.overdrive_s > 0,"OD burn after resume")
	var ranks: Dictionary = s.progression.ranks.duplicate()
	print("Live at restart t=",s.elapsed_s," quota=",s.reserve," score=",s.score," xp=",s.progression.xp," belt=",s.belt_stats()," ranks=",ranks)
	main.review_action(&"review_restart")
	await scene_changed
	check(not is_instance_valid(game) and journal.status == "Saved","restart saved and released old scene")
	check(current_scene.assembly.survival.score == 0 and current_scene.assembly.monitor.logbook.id != journal.id,"fresh state and identity")
	game = current_scene.assembly
	game.population.spawn_delay = 1000
	var terminal = game.monitor.logbook
	for i in 12:
		game.population.spawn_at(&"turtle",Vector2(0,game.main.settings.belt_length * 0.5))
	await ticks(3)
	check(game.survival.game_over and game.survival.summary().animal_escapes == 12 and terminal.status == "Saved","simultaneous theft terminal saved")
	print("Theft fixture ID ",terminal.id)
	current_scene.review_action(&"review_restart")
	await scene_changed
	current_scene.assembly.monitor.finish("quit")
	print("fixture_errors=", errors)
	quit(0 if errors == 0 else 1)

