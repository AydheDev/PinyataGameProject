extends SceneTree
## Run from the root with --headless --script docs/foundation/check_launch.gd.
var failures := 0
var aims := 0

func _initialize() -> void:
	run.call_deferred()

func check(condition: bool, description: String) -> void:
	if not condition:
		push_error(description)
		failures += 1

func key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	root.push_input(event, true)
	event.pressed = false
	root.push_input(event, true)

func move(pixel: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = pixel
	root.push_input(event, true)

func touch(pixel: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.position = pixel
	event.pressed = pressed
	root.push_input(event, true)

func drag(pixel: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.position = pixel
	root.push_input(event, true)

func run() -> void:
	check(change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")) == OK, "main scene")
	await scene_changed
	var main = current_scene
	var s = main.settings
	check(main.assembly != null and main.assembly.is_inside_tree(), "assembly loaded")
	check(is_equal_approx(s.damage_at(0), 3) and is_equal_approx(s.damage_at(2.15), 0.6) and s.damage_at(2.151) == 0, "damage bounds")
	if main.assembly.get_script() == preload("res://scripts/core/preview.gd"):
		var point = main.project_to_belt(main.assembly.camera, root.get_visible_rect().size * 0.5)
		check(point != null and point.length() < 0.01, "stable centre projection")
	main.aim_requested.connect(func(_pixel): aims += 1)
	move(Vector2(18, 18))
	check(aims == 0, "UI isolated")
	move(Vector2(600, 400))
	check(aims == 1, "world pointer delivered")
	touch(Vector2(18, 18), true)
	drag(Vector2(600, 400))
	touch(Vector2(600, 400), false)
	check(aims == 1, "touch starting on review stays isolated")
	touch(Vector2(600, 400), true)
	drag(Vector2(640, 410))
	touch(Vector2(640, 410), false)
	check(aims == 3, "world touch and drag delivered")
	key(KEY_SPACE)
	check(paused, "pause")
	key(KEY_SPACE)
	check(not paused, "resume")
	key(KEY_UP)
	key(KEY_RIGHT)
	key(KEY_PLUS)
	check(s.belt_speed > 2.45 and s.spawn_interval < 0.60 and s.power > 1, "increase tuning")
	key(KEY_DOWN)
	key(KEY_LEFT)
	key(KEY_MINUS)
	check(is_equal_approx(s.belt_speed, 2.45) and is_equal_approx(s.spawn_interval, 0.60) and s.power == 1, "restore tuning")
	key(KEY_H)
	key(KEY_F1)
	check(main.radius_visible and main.get_node("Review").debug.visible, "review toggles")
	key(KEY_UP)
	main.spawned.emit(7)
	main.destroyed.emit(7, &"bird", Vector2.ZERO, 0.1)
	main.spawned.emit(8)
	main.escaped.emit(8, 1.0)
	check(main.spawned_count == 2 and main.destroyed_count == 1 and main.escaped_count == 1, "lifecycle counters")
	key(KEY_SPACE)
	key(KEY_R)
	await scene_changed
	check(not paused and current_scene.spawned_count == 0 and not current_scene.radius_visible, "clean restart")
	check(current_scene.settings != s and is_equal_approx(current_scene.settings.belt_speed, 2.45), "fresh settings")
	print("M1-01 launch checks: %d failures" % failures)
	quit(1 if failures else 0)
