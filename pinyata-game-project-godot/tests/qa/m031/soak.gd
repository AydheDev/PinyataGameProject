extends SceneTree
## Wall-clock stability run against the configured scene. Select the first offered perk.
var settlements := 0
var thefts := 0
var choices := 0
var drive_entries := 0
var sampled_music := false
var sampled_theft := false
var errors := 0

func _initialize() -> void:
	run.call_deferred()

func observe(game: Node) -> void:
	game.population.swing_resolved.connect(func(_hit): settlements += 1)
	game.survival.candy_stolen.connect(func(_event):
		thefts += 1
		sampled_theft = sampled_theft or game.effects.audio.voices.theft.playing)

func run() -> void:
	Engine.max_fps = 60
	if change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")) != OK:
		quit(1)
		return
	await scene_changed
	var game = current_scene.assembly
	observe(game)
	var started := Time.get_ticks_msec()
	var mark := 0
	var retries := 0
	var peak_nodes := 0
	var peak_fx := 0
	var peak_live := 0
	var next_aim := 0.0
	var tapped := -1
	var was_active := false
	var seconds := 300
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seconds="):
			seconds = maxi(1, arg.get_slice("=", 1).to_int())
	print("M03.1 stability, audio driver ", AudioServer.get_driver_name(), ", seconds ", seconds)
	while Time.get_ticks_msec() - started < seconds * 1000:
		await process_frame
		var run_state = game.survival
		var elapsed := Time.get_ticks_msec() - started
		peak_nodes = maxi(peak_nodes, get_node_count())
		peak_live = maxi(peak_live, game.population.active.size())
		var fx = game.effects
		peak_fx = maxi(peak_fx, fx.bursts.get_child_count())
		sampled_music = sampled_music or fx.audio.voices.kick.playing
		if fx.audio.voices.size() != 8 or fx.bursts.get_child_count() > fx.max_bursts:
			errors += 1
		if elapsed >= mark:
			print("ms=", elapsed, " fps=", Engine.get_frames_per_second(), " nodes=", get_node_count(),
				" objects=", Performance.get_monitor(Performance.OBJECT_COUNT), " swings=", settlements,
				" levels/bonuses=", choices, " OD entries=", drive_entries, " thefts=", thefts, " retries=", retries)
			mark += 30000
		if run_state.game_over:
			var ending: Dictionary = run_state.summary()
			print("End t=%.2f score=%d xp=%d kills=%d escapes=%d" % [
				ending.elapsed_s, ending.score, ending.xp, ending.animal_kills, ending.animal_escapes])
			current_scene.review_action(&"review_restart")
			await scene_changed
			if is_instance_valid(game) or paused:
				errors += 1
			game = current_scene.assembly
			observe(game)
			retries += 1
			was_active = false
			tapped = -1
			next_aim = 0.0
			continue
		if run_state.waiting_for_choice():
			game.review.picker.selected.emit(run_state.progression.choices[0].id)
			choices += 1
			continue
		if run_state.overdrive and not was_active:
			drive_entries += 1
		was_active = run_state.overdrive
		if game.input_locked():
			continue
		# Alternate active runs and unattended runs to exercise theft, exhaustion and retry.
		if retries % 2 == 0 or run_state.elapsed_s >= 120.0:
			continue
		if run_state.elapsed_s >= next_aim and not game.population.active.is_empty():
			var animal = game.population.active.back()
			var pixel: Vector2 = game.environment.stable_camera().unproject_position(animal.position)
			current_scene.aim_requested.emit(pixel)
			next_aim = run_state.elapsed_s + 0.28
		if game.bat.swing_id != tapped and game.bat.snapshot().next_impact_s <= 0.09:
			tapped = game.bat.swing_id
			var press := InputEventMouseButton.new()
			press.button_index = MOUSE_BUTTON_LEFT
			press.pressed = true
			game.forward_primary(press, false)
			press.pressed = false
			game.forward_primary(press, false)
	print("wall_ms=", Time.get_ticks_msec() - started, " swings=", settlements, " OD=", drive_entries,
		" perks=", choices, " thefts=", thefts, " retries=", retries, " peak nodes=", peak_nodes,
		" peak live=", peak_live, " peak bursts=", peak_fx, " kick playing=", sampled_music,
		" theft playing=", sampled_theft, " errors=", errors)
	quit(1 if errors > 0 or settlements == 0 else 0)
