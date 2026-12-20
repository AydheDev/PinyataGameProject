extends SceneTree

var game
var checks := 0
var fails := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		fails += 1
		push_error(label)

func frames(n := 5) -> void:
	for i in n:
		await process_frame

func ticks(n: int) -> void:
	for i in n:
		await physics_frame

func key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	root.push_input(event,true)
	event.pressed = false
	root.push_input(event,true)

func px(x: float, z: float, y := 0.0, shaken := false) -> Vector2:
	var camera: Camera3D = game.environment.render if shaken else game.environment.stable_camera()
	return camera.unproject_position(Vector3(x,y,z))

func pointer(p: Vector2, down: bool, touch: bool) -> void:
	var event: InputEvent
	if touch:
		event = InputEventScreenTouch.new()
		event.index = 2
	else:
		event = InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
	event.position = p
	event.pressed = down
	root.push_input(event,true)

func move_to(p: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = p
	root.push_input(event,true)

func capture(name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	check(frame.get_size() == root.size,"game canvas image size")
	check(frame.save_png("res://docs/qa/edge_to_edge/"+name+".png") == OK,"game canvas image saved")

func flat(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	return mat

func tag(pixel: Color, row: int) -> bool:
	if row < 5:
		return pixel.r > 0.95 and pixel.g < 0.05 and pixel.b > 0.95
	if row == 5:
		return pixel.r > 0.95 and pixel.g < 0.05 and pixel.b < 0.05
	return pixel.r < 0.05 and pixel.g < 0.05 and pixel.b > 0.95

func scan(label: String) -> void:
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	var rows := []
	for x in [-5.5,-3.0,0.0,3.0,5.5,-6.18,6.18]:
		rows.append(roundi(px(x,0,0.08 if absf(x) > 6 else 0.0,true).y))
	var gutters := []
	for index in rows.size():
		var y: int = rows[index]
		if y < 0 or y >= frame.get_height():
			check(false,"scan row outside viewport")
			continue
		var left := 0
		var right := 0
		while left < frame.get_width() and not tag(frame.get_pixel(left,y),index):
			left += 1
		while right < frame.get_width() and not tag(frame.get_pixel(frame.get_width()-1-right,y),index):
			right += 1
		check(left == 0 and right == 0,"rendered side gutters "+str([index,left,right]))
		gutters.append([left,right])
	print("pixel scan ",label," y=",rows," left/right uncovered=",gutters)

func coverage(label: String, size_px: Vector2i) -> void:
	await frames()
	var deck: Rect2 = game.environment.projected_belt_rect()
	var view := root.get_visible_rect()
	check(root.size == size_px and view.size == Vector2(size_px) and root.get_final_transform().get_scale().is_equal_approx(Vector2.ONE),"native size " + label)
	check(absf(deck.position.x) < 0.01 and absf(deck.end.x-view.size.x)<0.01,"logical entry and exit at screen edges")
	check(deck.position.y >= 0 and deck.end.y <= view.size.y and deck.size.y > 0,"full active depth")
	for widget in [game.review.flow.panel,game.review.controls,game.review.result]:
		check(not widget.get_global_rect().intersects(deck),"HUD clear of deck")
	print(label," window=",root.size," viewport=",view.size," deck=",deck," pitch=",-game.environment.stable_camera().rotation_degrees.x)
	var before: float = game.environment.travel
	game.environment.advance(0.15)
	check(game.environment.travel != before,"surface scrolls")
	await capture("belt-%dx%d" % [size_px.x,size_px.y])
	var meshes := []
	var caps := 0
	for child in game.environment.find_children("*", "MeshInstance3D", true, false):
		if not child is MeshInstance3D:
			continue
		if child.mesh is CylinderMesh and is_equal_approx(absf(child.position.z),6.75):
			caps += 1
		if child.get_active_material(0) == game.environment.surface or (child.mesh is BoxMesh and is_equal_approx(child.global_position.y,-0.11)):
			meshes.append(child)
	check(caps == 0 and meshes.size() == 3,"deck and two rails, no end cap meshes")
	if DisplayServer.get_name() == "headless":
		print("Headless: skipping pixel and image checks")
		return
	var original := []
	for mesh in meshes:
		original.append(mesh.material_override)
		var color := Color.MAGENTA
		if mesh.position.x < -6:
			color = Color.RED
		elif mesh.position.x > 6:
			color = Color.BLUE
		mesh.material_override = flat(color)
	await scan("still")
	for phase in [0.016,0.05]:
		game.environment.contact_shake(100,10,10)
		game.environment.phase = phase
		game.environment.advance_shake(0)
		await scan("shake offsets "+str(Vector2(game.environment.render.h_offset,game.environment.render.v_offset)))
	game.environment.reset_shake()
	for i in meshes.size():
		meshes[i].material_override = original[i]
	await frames(2)

func aim_test() -> void:
	var deck: Rect2 = game.environment.projected_belt_rect()
	var origin: Transform3D = game.environment.stable_camera().global_transform
	key(KEY_F1)
	await frames()
	check(game.review.debug.visible and game.environment.projected_belt_rect().is_equal_approx(deck) and game.environment.stable_camera().global_transform == origin,"F1 no layout shift")
	var p: Vector2 = game.review.debug.get_global_rect().intersection(deck).get_center()
	check(deck.has_point(p) and game.review.debug.get_global_rect().has_point(p),"test through F1 text")
	move_to(p)
	var want: Vector2 = current_scene.project_to_belt(game.environment.stable_camera(),p)
	check(game.bat.target.distance_to(want) < 0.001,"mouse through F1")
	pointer(p,true,true)
	check(current_scene.aiming_finger == 2 and game.bat.target.distance_to(want) < 0.001,"touch through F1")
	pointer(p,false,true)
	key(KEY_F1)
	await frames(2)
	check(not game.review.debug.visible and game.environment.projected_belt_rect().is_equal_approx(deck),"F1 closes without shift")
	game.environment.contact_shake(100,10,10)
	for point in [Vector2(-5.9,-6.63),Vector2(5.9,-6.63),Vector2(-5.9,6.63),Vector2(5.9,6.63),Vector2.ZERO]:
		var coords := px(point.x,point.y)
		move_to(coords)
		check(game.bat.target.distance_to(point) < 0.001,"mouse during shake "+str(point))
		pointer(coords,true,true)
		check(game.bat.target.distance_to(point) < 0.001 and current_scene.aiming_finger == 2,"touch during shake "+str(point))
		pointer(coords,false,true)
	game.environment.reset_shake()

func travel() -> void:
	move_to(px(5,0))
	var times := []
	var start: float = game.population.run_seconds
	game.population.target_escaped.connect(func(_id,_kind,_hp):
		times.append(game.population.run_seconds-start))
	var bird = game.population.spawn_at(&"bird",Vector2(-4,-6.75))
	bird.side_speed = 0
	check(absf(px(bird.position.x,bird.position.z).x) < 0.01 and current_scene.spawned_count == 1,"bird enters at left edge")
	await capture("travel-entry")
	game.set_physics_process(true)
	await ticks(100)
	var before: Vector3 = bird.position
	var clock: float = game.population.run_seconds
	key(KEY_SPACE)
	await ticks(8)
	check(paused and bird.position == before and game.population.run_seconds == clock,"pause freezes travel")
	key(KEY_SPACE)
	for i in 180:
		if not is_instance_valid(bird) or bird.position.z > 6.55:
			break
		await physics_frame
	check(is_instance_valid(bird) and bird.position.z > 6.55 and px(bird.position.x,bird.position.z).x > root.size.x-20,"bird approaches right edge alive")
	await capture("travel-exit")
	await ticks(12)
	check(times.size() == 1 and absf(times[0]-4.5)<0.018 and not is_instance_valid(bird),"one exit, live crossing within one tick")
	check(current_scene.escaped_count == 1 and game.survival.animal_escapes == 1,"exit counted once by run")
	print("active transit=",times," escapes=",current_scene.escaped_count)

func hits() -> void:
	for spec in [[Vector2(0,-6.55),false],[Vector2.ZERO,false],[Vector2(0,6.55),false],
			[Vector2(0,-6.55),true],[Vector2.ZERO,true],[Vector2(0,6.55),true]]:
		var target: Vector2 = spec[0]
		var touch: bool = spec[1]
		var pixel := px(target.x,target.y)
		if touch:
			pointer(pixel,true,true)
			pointer(pixel,false,true)
		else:
			move_to(pixel)
		await ticks(45)
		check(game.bat.target.distance_to(target)<0.001,"bat target before live hit")
		if touch and target.y > 6:
			await capture("aim-exit")
		for i in 10:
			if not game.bat.late_open:
				break
			await physics_frame
		game.bat.elapsed = current_scene.settings.swing_interval-0.012
		var bird = game.population.spawn_at(&"bird",target-Vector2(0,0.05))
		bird.side_speed = 0
		var id: int = bird.id
		var credits: Array[int] = []
		var observed := []
		var collector := func(result):
			for row in result.kills:
				if row.id == id:
					credits.append(id)
					observed.append(result.center)
		game.population.swing_resolved.connect(collector)
		pointer(pixel,true,touch)
		pointer(pixel,false,touch)
		await ticks(21)
		game.population.swing_resolved.disconnect(collector)
		check(credits.size() == 1 and Vector2(observed[0]).distance_to(target)<0.01,"live aligned strike "+str(target))
		print("hit target=",target," touch=",touch," centres=",observed," awards=",credits)

func run() -> void:
	if DisplayServer.get_name() == "headless":
		root.size = Vector2i(1280,720)
	if change_scene_to_file("res://scenes/levels/CandyFactory.tscn") != OK:
		quit(1)
		return
	await scene_changed
	game = current_scene.assembly
	game.set_physics_process(false)
	game.population.spawn_delay = 1000
	await coverage("default",Vector2i(1280,720))
	for size_px in [Vector2i(1278,719),Vector2i(1920,1080),Vector2i(992,620),Vector2i(1280,720)]:
		root.size = size_px
		await coverage("resized",size_px)
		await aim_test()
	check(game.monitor.logbook.tuning_id == "1eb1d1ab576ca775","tuning unchanged")
	await travel()
	await hits()
	game.survival.progression.earn(160)
	await ticks(20)
	check(paused and game.review.picker.visible,"live picker blocks play")
	root.size = Vector2i(992,620)
	await frames()
	var bounds: Rect2 = game.review.picker.cards.get_global_rect()
	var deck: Rect2 = game.environment.projected_belt_rect()
	check(absf(bounds.position.x-6)<1 and absf(bounds.end.x-(root.size.x-6))<1 and absf(bounds.position.y-deck.position.y)<2,"resized picker tracks deck")
	var tile: Rect2 = game.review.picker.cards.get_child(1).get_global_rect()
	var rank_count: int = game.survival.progression.ranks.size()
	pointer(tile.get_center(),true,true)
	pointer(tile.get_center(),false,true)
	await frames()
	# Fixture can queue more than one choice when award thresholds overlap.
	check(game.survival.progression.ranks.size() == rank_count+1 and not paused,"touch selects resized perk")
	key(KEY_R)
	await scene_changed
	game = current_scene.assembly
	var born := []
	current_scene.spawned.connect(func(_id):
		var actor = game.population.active.back()
		born.append([actor.kind, actor.position.z,px(actor.position.x,actor.position.z).x]))
	await ticks(150)
	check(not born.is_empty() and absf(born[0][1]+6.75)<0.0001 and absf(born[0][2])<0.01,"natural spawn event originates at viewport edge")
	print("natural spawn rows kind/Z/px=",born)
	print("tuning=",game.monitor.logbook.tuning_id," checks=",checks," failures=",fails)
	quit(0 if fails == 0 else 1)


