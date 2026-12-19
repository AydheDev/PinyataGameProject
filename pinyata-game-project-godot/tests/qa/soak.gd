extends SceneTree
## Run in real time, without --fixed-fps or time scaling.
func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	if change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")) != OK:
		quit(1)
		return
	await scene_changed
	var main = current_scene
	var game = main.assembly
	var started := Time.get_ticks_msec()
	var start_tick := Engine.get_physics_frames()
	var next_sample := 0
	var peak_active := 0
	var peak_bursts := 0
	var peak_flashes := 0
	var accounting_errors := 0
	print("elapsed_s fps nodes objects active bursts flashes spawned destroyed escaped swings")
	while true:
		await process_frame
		var active: int = game.population.active.size()
		peak_active = maxi(active, peak_active)
		peak_bursts = maxi(peak_bursts, game.effects.bursts.get_child_count())
		peak_flashes = maxi(peak_flashes, game.effects.flashes.get_child_count())
		if active != main.spawned_count - main.destroyed_count - main.escaped_count:
			accounting_errors += 1
		var elapsed := Time.get_ticks_msec() - started
		if elapsed >= next_sample:
			print("%.3f %d %d %d %d %d %d %d %d %d %d" % [elapsed/1000.0, Engine.get_frames_per_second(), get_node_count(), Performance.get_monitor(Performance.OBJECT_COUNT), active, game.effects.bursts.get_child_count(), game.effects.flashes.get_child_count(), main.spawned_count, main.destroyed_count, main.escaped_count, game.bat.swing_id])
			next_sample += 30000
		if elapsed >= 300000 and Engine.get_physics_frames() - start_tick >= 18000:
			break
	print("physics ticks=", Engine.get_physics_frames()-start_tick, " wall_ms=",Time.get_ticks_msec()-started, " peaks active/bursts/flashes=", [peak_active,peak_bursts,peak_flashes])
	game.population.spawn_delay = 1000
	for i in 650:
		await physics_frame
	var drained: bool = game.population.get_child_count() == 0 and game.effects.bursts.get_child_count() == 0
	print("drained=", drained, " accounting_errors=",accounting_errors," ongoing idle flashes=",game.effects.flashes.get_child_count())
	quit(0 if drained and accounting_errors == 0 and peak_bursts > 0 else 1)
