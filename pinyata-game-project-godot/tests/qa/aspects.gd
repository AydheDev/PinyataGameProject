extends SceneTree
## Game-local Godot input events and native window coordinates.
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)

func click_button(button: Button) -> void:
	var pointer := InputEventMouseButton.new()
	pointer.position = button.get_global_rect().get_center()
	pointer.button_index = MOUSE_BUTTON_LEFT
	pointer.pressed = true
	root.push_input(pointer, true)
	pointer.pressed = false
	root.push_input(pointer, true)

func run() -> void:
	if change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")) != OK:
		quit(1)
		return
	await scene_changed
	var main = current_scene
	var game = main.assembly
	var review = main.get_node("Review")
	var toggle = review.panel.get_child(0).get_child(0)
	for size_px in [Vector2i(1152,720),Vector2i(390,844),Vector2i(844,390)]:
		root.size = size_px
		for i in 5:
			await process_frame
		var transform := root.get_final_transform()
		var rect: Rect2 = transform * toggle.get_global_rect()
		var camera: Camera3D = game.environment.stable_camera()
		print("native ",root.size," logical ",root.get_visible_rect()," closed toggle pixels ",rect)
		check(root.size == size_px,"requested window size")
		click_button(toggle)
		await process_frame
		check(review.drawer.is_visible_in_tree(),"drawer opened")
		var power_button: Button = review.drawer.get_child(-1).get_child(-1)
		var power: float = main.settings.power
		click_button(power_button)
		check(main.settings.power == power+0.25,"native drawer action")
		click_button(toggle)
		await process_frame
		await process_frame
		check(not review.drawer.visible,"drawer closed")
		var touch := InputEventScreenTouch.new()
		touch.index = 7
		touch.pressed = true
		touch.position = toggle.get_global_rect().get_center()
		root.push_input(touch,true)
		var drag := InputEventScreenDrag.new()
		drag.index = 7
		drag.position = camera.unproject_position(Vector3(-2,0,3))
		var previous: Vector2 = game.bat.target
		root.push_input(drag,true)
		check(main.aiming_finger == -1 and game.bat.target == previous,"UI touch cannot steer")
		touch.pressed = false
		root.push_input(touch,true)
		for point in [Vector2(-5,-8),Vector2(5,-8),Vector2(-5,8),Vector2(5,8)]:
			var logical := camera.unproject_position(Vector3(point.x,0,point.y))
			var native := transform * logical
			check(Rect2(Vector2.ZERO,Vector2(root.size)).has_point(native),"belt on screen")
			touch.position = logical
			touch.pressed = true
			root.push_input(touch,true)
			if game.bat.target.distance_to(point) >= 0.001:
				print("touch ", logical, " world ", main.project_to_belt(camera, logical), " actual ", game.bat.target, " finger ", main.aiming_finger, " panel ", review.panel.get_global_rect())
			check(game.bat.target.distance_to(point) < 0.001,"touch aims at "+str(point))
			touch.pressed = false
			root.push_input(touch,true)
	print("Aspect/input failures ",failures)
	quit(1 if failures else 0)
