extends SceneTree

func _initialize() -> void:
	run.call_deferred()

func primary(point: Vector2, touch: bool, down: bool) -> void:
	var event: InputEvent
	if touch:
		event = InputEventScreenTouch.new()
	else:
		event = InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
	event.position = point
	event.pressed = down
	root.push_input(event, true)

func run() -> void:
	if change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")) != OK:
		quit(1)
		return
	await scene_changed
	var main = current_scene
	var game = main.assembly
	var bat = game.bat
	var camera: Camera3D = game.environment.stable_camera()
	var point := camera.unproject_position(Vector3.ZERO)
	var period: float = main.settings.swing_interval
	var failures := 0
	for touch in [false, true]:
		for lead in [0.121, 0.120, 0.119, 0.001, period - 0.001]:
			bat.elapsed = period - lead
			primary(point, touch, true)
			var accepted: bool = bat.armed
			primary(point, touch, false)
			print("touch=",touch," lead_ms=",lead*1000," armed=",accepted)
			if accepted != (lead <= 0.120) or not bat.held.is_empty():
				failures += 1
			bat.cancel_primary()
	var a := InputEventMouseMotion.new()
	a.position = camera.unproject_position(Vector3(0,0,3))
	root.push_input(a,true)
	var origin: Vector2 = bat.snapshot().position
	var target: Vector2 = bat.target
	bat.advance(1.0 / 60)
	var moved: Vector2 = bat.snapshot().position
	a.position = camera.unproject_position(Vector3(0,0,-3))
	root.push_input(a,true)
	if moved.distance_to(origin) <= 0 or moved.distance_to(target) <= 0.1 or bat.snapshot().position != moved or bat.target.y > -2.99:
		failures += 1
	print("Aiming origin=",origin," first tick=",moved," reversed target=",bat.target," failures=",failures)
	if "--render" in OS.get_cmdline_user_args():
		root.size = Vector2i(390,844)
		var review = main.get_node("Review")
		review.drawer.show()
		review.dispatch(&"review_debug")
		for i in 5:
			await RenderingServer.frame_post_draw
		var belt_center := camera.unproject_position(Vector3.ZERO)
		var previous: Vector2 = bat.target
		a.position = belt_center
		root.push_input(a, true)
		print("portrait overlay covers belt centre=", review.covers(belt_center), " aim preserved=", previous == bat.target)
		if root.get_texture().get_image().save_png("res://docs/qa/m02/portrait.png") != OK:
			failures += 1
	quit(0 if failures == 0 else 1)


