extends SceneTree
## Run real scene clocks and rendering. Keep equivalent seeded idle runs.
func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	if change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")) != OK:
		quit(1)
		return
	await scene_changed
	var start := Time.get_ticks_msec()
	var next_mark := 0
	var resets := 0
	var errors := 0
	var peak := 0
	var seen := [0, 0, 0]
	while Time.get_ticks_msec() - start < 300000:
		await process_frame
		var main = current_scene
		var game = main.assembly
		peak = maxi(peak, game.population.active.size())
		var elapsed := Time.get_ticks_msec() - start
		if elapsed >= next_mark:
			print("ms=", elapsed, " fps=", Engine.get_frames_per_second(), " nodes=", get_node_count(), " objects=", Performance.get_monitor(Performance.OBJECT_COUNT), " trial=", main.trial, " active=", game.population.active.size(), " resets=", resets)
			next_mark += 30000
		if game.survival.waiting_for_choice():
			main.get_node("Review").picker.selected.emit(game.survival.progression.choices[0].id)
		if not game.survival.game_over:
			continue
		seen[main.trial] += 1
		var end: Dictionary = game.survival.summary()
		print("terminal ", main.trial, " ", end)
		main.select_trial((main.trial + 1) % 3)
		await scene_changed
		resets += 1
		var fresh = current_scene.assembly
		if is_instance_valid(game) or paused or fresh.bat.mode != &"smash" or not fresh.bat.held.is_empty() or not fresh.effects.waiting.get_children().is_empty() or not fresh.population.pending.is_empty() or fresh.survival.score != 0:
			errors += 1
	print("wall_ms=", Time.get_ticks_msec() - start, " resets=", resets, " terminal_per_variant=", seen, " peak=", peak, " errors=", errors)
	quit(0 if errors == 0 and seen.min() > 0 else 1)
