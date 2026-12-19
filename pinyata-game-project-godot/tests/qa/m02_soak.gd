extends SceneTree

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var path = ProjectSettings.get_setting("application/run/main_scene")
	assert(change_scene_to_file(path) == OK)
	await scene_changed
	var start := Time.get_ticks_msec()
	var next := 0
	var resets := 0
	var errors := 0
	var peak := 0
	var drain := 0
	while Time.get_ticks_msec() - start < 300000:
		await process_frame
		var main = current_scene
		var game = main.assembly
		var fx = game.effects
		var elapsed := Time.get_ticks_msec() - start
		var active: int = game.population.active.size()
		peak = maxi(peak, active)
		if elapsed >= next:
			print("ms=",elapsed," fps=",Engine.get_frames_per_second()," nodes=",get_node_count()," objects=",Performance.get_monitor(Performance.OBJECT_COUNT)," active=",active," bursts=",fx.bursts.get_child_count()," resets=",resets)
			next += 30000
		if game.survival.game_over:
			drain += 1
		else:
			drain = 0
		if drain >= 150:
			if fx.bursts.get_child_count() != 0 or fx.flashes.get_child_count() != 0 or fx.is_holding():
				errors += 1
			main.review_action(&"review_restart")
			await scene_changed
			resets += 1
			drain = 0
			var fresh = current_scene.assembly
			if is_instance_valid(game) or fresh.survival.score != 0 or fresh.survival.mistakes != 0 or not fresh.population.active.is_empty():
				errors += 1
	print("wall_ms=",Time.get_ticks_msec()-start," resets=",resets," peak_active=",peak," errors=",errors)
	quit(0 if errors == 0 and resets >= 2 else 1)
