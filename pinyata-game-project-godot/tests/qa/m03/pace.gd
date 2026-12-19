extends SceneTree
## Real assembly clocks, deterministic policy and a natural belt for each version.
func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	if change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")) != OK:
		quit(1)
		return
	await scene_changed
	var breaches := 0
	var observed := []
	var timed := "--timed" in OS.get_cmdline_user_args()
	for variant in 3:
		var main = current_scene
		var game = main.assembly
		var s = game.survival
		var opening: float = main.settings.spawn_interval
		var marks := []
		var state := {"hits": 0, "duplicate": false, "prior": -1, "holds": 0}
		game.population.swing_resolved.connect(func(row):
			state.duplicate = state.duplicate or row.swing_id <= state.prior
			state.prior = row.swing_id
			if row.animal_hit:
				state.hits += 1)
		var choice_count := 0
		var peak := 0
		var odds := [0.0,0.0]
		var next := 10
		for frame in 20000:
			await physics_frame
			if s.waiting_for_choice():
				main.get_node("Review").picker.selected.emit(s.progression.choices[0].id)
				choice_count += 1
				continue
			if s.game_over or s.elapsed_s >= 120:
				break
			if game.effects.is_holding():
				state.holds += 1
			peak = maxi(peak,game.population.active.size())
			if frame % 4 == 0:
				var animal = oldest(game.population.active)
				if animal != null:
					var aim := InputEventMouseMotion.new()
					var point: Vector2 = animal.point() + Vector2(0, main.settings.belt_speed * game.bat.snapshot().next_impact_s)
					aim.position = game.environment.stable_camera().unproject_position(Vector3(point.x,0,point.y))
					root.push_input(aim,true)
			if timed and not game.effects.is_holding() and not game.bat.armed and not game.bat.late_open and game.bat.snapshot().next_impact_s < 0.09:
				var click := InputEventMouseButton.new()
				click.button_index = MOUSE_BUTTON_LEFT
				click.position = game.environment.stable_camera().unproject_position(Vector3(game.bat.target.x,0,game.bat.target.y))
				click.pressed = true
				root.push_input(click,true)
				click.pressed = false
				root.push_input(click,true)
			if s.elapsed_s >= next:
				odds = [game.population.combat.positive_start,game.population.combat.negative_start]
				marks.append([next,main.settings.spawn_interval,s.hud().drain_per_s,main.spawned_count,s.score,s.progression.level,odds])
				next += 10
		var summary: Dictionary = s.hud()
		print("trial=",variant," opening=",opening," marks time/interval/drain/arrivals/score/level/prop shares=",marks)
		print("end=",summary.elapsed_s," over=",summary.game_over," score=",summary.score," spawn=",main.spawned_count," peak=",peak," choices=",choice_count," settlement=",state," nodes=",get_node_count())
		observed.append([main.spawned_count,summary.score,summary.elapsed_s])
		if state.duplicate or summary.score != summary.xp or marks.is_empty() or peak > 90:
			breaches += 1
		if variant < 2:
			main.select_trial(variant+1)
			await scene_changed
			if is_instance_valid(game):
				breaches += 1
	print("equivalent Smash outcomes=",observed," breaches=",breaches)
	quit(0 if breaches == 0 and observed[0] == observed[1] and observed[1] == observed[2] else 1)

func oldest(active: Array):
	var best = null
	for animal in active:
		if animal.kind in [&"negative",&"positive"] or animal.spoiled:
			continue
		if best == null or animal.position.z > best.position.z:
			best = animal
	return best


