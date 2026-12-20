extends "res://tests/diagnostics/baseline.gd"
## Real-time scene, fixed input policy, separate records from the comparison.
func run() -> void:
	Engine.max_fps = 60
	get_root().size = Vector2i(1152, 720)
	if change_scene_to_file("res://scenes/main/Main.tscn") != OK:
		quit(1)
		return
	await scene_changed
	var seconds := int(args.get("--qa-seconds", "300"))
	var start := Time.get_ticks_msec()
	var mark := 0
	var reloads := 0
	var errors := 0
	var last_time := 0.0
	while Time.get_ticks_msec() - start < seconds * 1000:
		await process_frame
		var scene := current_scene
		var game = scene.assembly
		var s = game.survival
		var ms := Time.get_ticks_msec() - start
		if ms >= mark:
			print("ms=",ms," fps=",Engine.get_frames_per_second()," nodes=",get_node_count()," active_s=",s.elapsed_s," swings=",game.bat.swing_id," history=",game.monitor.logbook.status," reloads=",reloads)
			mark += 30000
		if s.game_over or (reloads == 1 and ms > seconds * 500):
			var old = game.monitor.logbook
			scene.review_action(&"review_restart")
			await scene_changed
			if is_instance_valid(game) or paused or old.status != "Saved" or current_scene.assembly.survival.score != 0:
				errors += 1
			reloads += 1
			tap_for = -1
			aim_at = 0
		elif s.waiting_for_choice():
			game.review.picker.selected.emit(pick_card(s.progression.choices,"first"))
		elif reloads > 0:
			drive(game,"competent",723)
		last_time = current_scene.assembly.survival.elapsed_s
	current_scene.assembly.monitor.finish("quit")
	print("wall_ms=",Time.get_ticks_msec()-start," reloads=",reloads," last_active=",last_time," errors=",errors)
	quit(0 if reloads >= 2 and errors == 0 else 1)

