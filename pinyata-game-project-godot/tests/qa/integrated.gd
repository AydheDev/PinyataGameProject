extends SceneTree
## Test events are local to the game viewport. No OS input is generated.
const Capacity = preload("res://scripts/systems/capacity.gd")
var main
var game
var review
var failures := 0
var checks := 0

func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(label)

func _initialize() -> void:
	run.call_deferred()

func key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	root.push_input(event, true)
	event.pressed = false
	root.push_input(event, true)

func mouse(point: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = point
	root.push_input(event, true)

func click(control: Button) -> void:
	var pointer := InputEventMouseButton.new()
	pointer.position = control.get_global_rect().get_center()
	pointer.button_index = MOUSE_BUTTON_LEFT
	pointer.pressed = true
	root.push_input(pointer,true)
	pointer.pressed = false
	root.push_input(pointer,true)

func open_drawer() -> void:
	click(review.panel.get_child(0).get_child(0))
	await process_frame
	await process_frame
	check(review.drawer.is_visible_in_tree(),"drawer visible")

func button(label: String) -> void:
	for control in review.panel.find_children("*", "Button", true, false):
		if control.text == label:
			check(control.is_visible_in_tree(),"visible "+label)
			click(control)
			return
	check(false, "missing button " + label)

func run() -> void:
	if change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")) != OK:
		quit(1)
		return
	await scene_changed
	main = current_scene
	game = main.assembly
	review = main.get_node("Review")
	await process_frame
	check(game.get_script().resource_path == "res://scripts/integration/assembly.gd","integrated assembly")
	var camera: Camera3D = game.environment.stable_camera()
	var a := camera.unproject_position(Vector3(4,0,2))
	var b := camera.unproject_position(Vector3(-4,0,2))
	mouse(a)
	check(game.bat.target.distance_to(Vector2(4,2)) < 0.001, "mouse acquisition")
	await physics_frame
	await physics_frame
	var previous: Vector2 = game.bat.snapshot().position
	mouse(b)
	check(game.bat.target.distance_to(Vector2(-4,2)) < 0.001 and previous == game.bat.snapshot().position and previous.length() > 0 and previous.length() < 3, "weighted reversal")
	var touch := InputEventScreenTouch.new()
	touch.pressed = true
	touch.index = 2
	touch.position = a
	root.push_input(touch,true)
	var drag := InputEventScreenDrag.new()
	drag.index = 2
	drag.position = b
	root.push_input(drag,true)
	check(game.bat.target.distance_to(Vector2(-4,2)) < 0.001 and main.aiming_finger == 2, "drag")
	touch.pressed = false
	root.push_input(touch,true)
	check(main.aiming_finger == -1, "release")
	key(KEY_F1)
	await process_frame
	await process_frame
	print("HUD ",review.debug.text)
	for word in ["FPS","Active","Destroyed","Escaped","Belt","Spawn","Hz","Radius","Power","HP","Useful","HP / forecast damage","Escape","%"]:
		check(review.debug.visible and review.debug.text.contains(word),"HUD "+word)
	key(KEY_H)
	check(game.bat.get_node("Radius").visible,"H")
	key(KEY_UP)
	key(KEY_RIGHT)
	key(KEY_PLUS)
	check(is_equal_approx(main.settings.belt_speed,2.7) and is_equal_approx(main.settings.spawn_interval,0.576) and main.settings.power == 1.25,"increase keys")
	key(KEY_DOWN)
	key(KEY_LEFT)
	key(KEY_MINUS)
	check(is_equal_approx(main.settings.belt_speed,2.45) and is_equal_approx(main.settings.spawn_interval,0.72) and main.settings.power == 1,"decrease keys")
	key(KEY_SPACE)
	check(paused,"space pause")
	await open_drawer()
	button("Power +")
	button("Density +")
	button("Speed +")
	check(main.settings.power == 1.25 and is_equal_approx(main.settings.belt_speed,2.7) and is_equal_approx(main.settings.spawn_interval,0.576),"drawer increases")
	button("Power -")
	button("Density -")
	button("Speed -")
	button("Impact radius (H)")
	button("Debug metrics (F1)")
	check(main.settings.power == 1 and is_equal_approx(main.settings.belt_speed,2.45) and is_equal_approx(main.settings.spawn_interval,0.72) and not game.bat.get_node("Radius").visible and not review.debug.visible,"drawer decreases and toggles")
	await process_frame
	await process_frame
	button("Resume (Space)")
	check(not paused,"resume button")
	key(KEY_R)
	await scene_changed
	check(not is_instance_valid(game) and current_scene.spawned_count == 0,"R reload")
	main = current_scene
	game = main.assembly
	review = main.get_node("Review")
	check_damage()
	await open_drawer()
	button("Restart (R)")
	await scene_changed
	check(not is_instance_valid(game) and current_scene.destroyed_count == 0,"restart button")
	print("QA integrated ",checks," checks, ",failures," failures")
	quit(1 if failures else 0)

func check_damage() -> void:
	var pop = game.population
	var s = main.settings
	# No physics tick between fixture creation, impact, and assertions.
	for step in range(1,41):
		s.power = step * 0.25
		var bird = pop.spawn_at(&"bird",Vector2.ZERO)
		var graze = pop.spawn_at(&"bird",Vector2(2.15,0))
		var outside = pop.spawn_at(&"bird",Vector2(2.151,0))
		main.impact.emit(step,Vector2.ZERO)
		check(bird.remaining_hp == 0 and graze.remaining_hp == 0 and outside.remaining_hp == outside.max_hp,"power step %d" % step)
	s.power = 1
	var turtle = pop.spawn_at(&"turtle",Vector2(-4,4))
	var bird = pop.spawn_at(&"bird",Vector2(-1.85,4))
	var donkey = pop.spawn_at(&"donkey",Vector2(4,4))
	var rows := []
	for animal in [turtle,bird,donkey]:
		rows.append({"id":animal.id,"position":animal.point(),"velocity":Vector2.ZERO,"exit_s":0.3,"weak":animal.weak,"remaining_hp":animal.remaining_hp,"max_hp":animal.max_hp})
	var state: Dictionary = game.bat.snapshot()
	state.position = turtle.point()
	state.target = turtle.point()
	state.next_impact_s = 0
	var original := rows.duplicate(true)
	var projection := Capacity.forecast(s,state,rows,true)
	check(projection.contacts.size()==1 and projection.contacts[0].center == turtle.point() and rows == original,"fixed centre and immutable rows")
	main.impact.emit(41,turtle.point())
	for animal in [turtle,bird,donkey]:
		check(projection.hp_by_id[animal.id] == animal.remaining_hp,"forecast versus live fixed hit")
	check(projection.remaining_hp == 10.5 and projection.achievable == 3.5 and projection.escaping == 7 and donkey.remaining_hp == 4,"fixed forecast")
	print("live HP ",[turtle.remaining_hp,bird.remaining_hp,donkey.remaining_hp]," forecast ",projection)
	var damaged = turtle.get_node("Visual").paper
	var intact = donkey.get_node("Visual").paper
	s.power = 0.25
	main.impact.emit(42,turtle.point())
	check(is_equal_approx(damaged.get_shader_parameter("damage"),0.625) and is_zero_approx(intact.get_shader_parameter("damage")), "progressive per-instance damage")
	main.impact.emit(43,donkey.point())
	check(donkey.max_hp == 4 and donkey.remaining_hp == 3.25 and turtle.max_hp == 6 and turtle.remaining_hp == 2.25,"old HP retained and donkey durability")
	var fresh = pop.spawn_at(&"donkey",Vector2(3,6))
	check(fresh.max_hp == 2,"new HP scaled")

