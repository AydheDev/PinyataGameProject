extends SceneTree
## Measure actual scene meshes and feed events only to the game viewport.
const Animal = preload("res://scenes/entities/Pinata.tscn")
var checks := 0
var failures := 0
var game

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func frames(n := 6) -> void:
	for i in n:
		await process_frame

func bounds_on_screen(camera: Camera3D, model: MeshInstance3D, top_only := false) -> Rect2:
	var vertices: Array[Vector2] = []
	var box := model.get_aabb()
	for x in [box.position.x, box.end.x]:
		for z in [box.position.z, box.end.z]:
			for y in ([box.end.y] if top_only else [box.position.y, box.end.y]):
				vertices.append(camera.unproject_position(model.to_global(Vector3(x,y,z))))
	var rect := Rect2(vertices[0],Vector2.ZERO)
	for point in vertices:
		rect = rect.expand(point)
	return rect

func dimensions(camera: Camera3D) -> Dictionary:
	var deck := Rect2()
	var rails := Rect2()
	for mesh in game.environment.get_children():
		if not mesh is MeshInstance3D:
			continue
		if mesh.material_override == game.environment.surface or mesh.get_active_material(0) == game.environment.surface:
			deck = bounds_on_screen(camera,mesh,true)
		elif (mesh.mesh is BoxMesh and mesh.position.y > -0.4 and mesh.get_aabb().size.z > 10 and absf(mesh.position.x) < 7) or (mesh.mesh is CylinderMesh and is_equal_approx(absf(mesh.position.z),6.75)):
			var area := bounds_on_screen(camera,mesh)
			rails = area if not rails.has_area() else rails.merge(area)
	return {"deck":deck,"rails":rails}

func pos(camera: Camera3D, point: Vector2) -> Vector2:
	return camera.unproject_position(Vector3(point.x,0,point.y))

func pointer(point: Vector2, down: bool, touch: bool) -> void:
	var event: InputEvent
	if touch:
		event = InputEventScreenTouch.new()
		event.index = 3
	else:
		event = InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
	event.position = point
	event.pressed = down
	root.push_input(event,true)

func key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	root.push_input(event,true)
	event.pressed = false
	root.push_input(event,true)

func aim_checks(camera: Camera3D) -> float:
	var max_error := 0.0
	for point in [Vector2(-6,-6.75),Vector2(-6,6.75),Vector2(6,-6.75),Vector2(6,6.75),Vector2.ZERO]:
		var p := pos(camera,point)
		check(not game.review.covers(p),"HUD bounds leave point free "+str(point))
		# Start on an unrelated point so an ignored event cannot pass.
		game.bat.set_target(Vector2(2,2))
		var motion := InputEventMouseMotion.new()
		motion.position = p
		root.push_input(motion,true)
		var err: float = game.bat.target.distance_to(point)
		max_error = maxf(max_error,err)
		check(err < 0.001,"mouse "+str(point))
		game.bat.set_target(Vector2(2,2))
		pointer(p,true,true)
		err = game.bat.target.distance_to(point)
		max_error = maxf(max_error,err)
		check(err < 0.001 and game.main.aiming_finger == 3,"touch "+str(point))
		var drag := InputEventScreenDrag.new()
		drag.index = 3
		drag.position = pos(camera,point.lerp(Vector2(2,-1),0.4))
		root.push_input(drag,true)
		check(game.bat.target.distance_to(point.lerp(Vector2(2,-1),0.4)) < 0.001,"touch drag")
		pointer(game.review.pause_button.get_global_rect().get_center(),false,true)
		check(game.main.aiming_finger == -1 and game.bat.held.is_empty(),"release over HUD")
	return max_error

func measure(label: String, expected: Vector2i) -> void:
	await frames()
	var stable: Camera3D = game.environment.stable_camera()
	var screen := root.get_visible_rect()
	var m := dimensions(stable)
	var deck: Rect2 = m.deck
	var rails: Rect2 = m.rails
	var hud := [game.review.flow.panel,game.review.controls,game.review.result]
	check(root.size == expected and screen.size == Vector2(expected) and root.get_final_transform().get_scale().is_equal_approx(Vector2.ONE),"native window pixels "+label)
	check(deck.has_area() and rails.has_area() and screen.encloses(rails),"rails and belt visible "+label)
	check(stable.unproject_position(Vector3.BACK).x > deck.get_center().x,"entry to exit runs right")
	for widget in hud:
		check(not rails.intersects(widget.get_global_rect()),"normal footer clear "+str(widget.name))
	var error := aim_checks(stable)
	game.environment.contact_shake(100,4,10)
	var shaken := dimensions(game.environment.render)
	var shift: float = shaken.deck.position.distance_to(deck.position)
	check(shift > 0 and screen.encloses(shaken.rails),"shake moves render only, rails stay inside")
	error = maxf(error,aim_checks(stable))
	game.environment.reset_shake()
	var radius: Node3D = game.bat.get_node("Radius")
	check(radius.visible and is_equal_approx(radius.scale.x,2.15) and is_equal_approx(radius.scale.x,radius.scale.z),"H shows circular world radius")
	var center := pos(stable, Vector2.ZERO)
	var edge := pos(stable, Vector2(6,6.75))
	var outer := pos(stable,Vector2(6,6.75+radius.scale.z))
	var center_roundtrip: Vector2 = game.main.project_to_belt(stable,center)
	check(center_roundtrip.length() < 0.001 and edge.x < screen.end.x,"centre and edge projection")
	var boosted := pos(stable,Vector2(6,6.75+radius.scale.z*game.bat.combat.boosted_radius))
	print("  H guide outward extent beyond right edge px=",maxf(0.0,outer.x-screen.end.x)," boosted=",maxf(0.0,boosted.x-screen.end.x))
	var aspect := deck.size.aspect()
	if expected.x >= 992:
		check(deck.size.x/screen.size.x >= 0.8 and deck.size.x/screen.size.x <= 0.9,"80-90 percent width")
		check(aspect >= 1.9,"horizontal belt")
	print(label," window=",root.size," viewport=",screen.size," deck=",deck," rails=",rails,
		" width_pct=",100*deck.size.x/screen.size.x," area_pct=",100*deck.get_area()/screen.get_area(),
		" sides=",Vector2(deck.position.x,screen.size.x-deck.end.x),
		" rail_sides=",Vector2(rails.position.x,screen.size.x-rails.end.x)," shake_px=",shift," error_m=",error)

func render_lineup() -> void:
	var actors := []
	var x := -2.3
	for kind in [&"bird",&"donkey",&"turtle"]:
		var animal = Animal.instantiate()
		game.add_child(animal)
		animal.configure(0,kind,game.main.settings,Vector2(-0.7,x),0.3)
		actors.append(animal)
		x += 2.3
		var rect := Rect2()
		for mesh in animal.find_children("*","MeshInstance3D",true,false):
			if mesh.is_visible_in_tree():
				var part := bounds_on_screen(game.environment.render,mesh)
				rect = part if not rect.has_area() else rect.merge(part)
		print("  model ",kind," projected=",rect.size)
		check(root.get_visible_rect().encloses(rect),"model unclipped "+str(kind))
	await RenderingServer.frame_post_draw
	var pic := root.get_texture().get_image()
	check(pic.get_size() == root.size,"game-only pixel size")
	check(pic.save_png("res://docs/qa/widescreen/game-%dx%d.png" % [root.size.x,root.size.y]) == OK,"save viewport")
	for actor in actors:
		actor.queue_free()

func run() -> void:
	if change_scene_to_file("res://scenes/main/Main.tscn") != OK:
		quit(1)
		return
	await scene_changed
	game = current_scene.assembly
	await frames(2)
	game.set_physics_process(false)
	game.population.spawn_delay = 1000.0
	key(KEY_H)
	await measure("default",Vector2i(1280,720))
	var settings = current_scene.settings
	var crossing: float = settings.belt_length/settings.belt_speed
	check(is_equal_approx(crossing,4.5) and settings.belt_width == 12 and game.monitor.logbook.tuning_id == "86084ccebde94f15","M03.2 tuning and crossing")
	print("tuning=",game.monitor.logbook.tuning_id," crossing_s=",crossing)
	for sz in [Vector2i(992,620),Vector2i(1280,720),Vector2i(1920,1080),Vector2i(390,844)]:
		root.size = sz
		await measure("resize",sz)
		if sz.x >= 992:
			await render_lineup()
	# Arm the real picker and resize while the modal is already open.
	game.survival.progression.earn(160)
	game.set_physics_process(true)
	await frames()
	check(paused and game.review.picker.visible,"real offer blocks play")
	root.size = Vector2i(1920,1080)
	await frames()
	var tiles: Rect2 = game.review.picker.cards.get_global_rect()
	var deck: Rect2 = dimensions(game.environment.stable_camera()).deck
	check(tiles.position.distance_to(deck.position) < 2 and tiles.size.distance_to(deck.size) < 2,"live resized perk tiles overlap deck")
	var tile: Rect2 = game.review.picker.cards.get_child(1).get_global_rect()
	var froze: float = game.survival.elapsed_s
	pointer(tile.get_center(),true,true)
	pointer(tile.get_center(),false,true)
	await frames(2)
	check(game.survival.progression.ranks.size() == 1 and not paused and game.survival.elapsed_s >= froze,"one touch selects one perk")
	key(KEY_R)
	await scene_changed
	check(not is_instance_valid(game) and not paused,"restart frees previous scene")
	game = current_scene.assembly
	game.population.spawn_delay = 100.0
	key(KEY_F1)
	await frames()
	check(game.review.debug.visible and not game.review.scroll.get_global_rect().intersects(dimensions(game.environment.render).rails),"F1 refits unclipped rails")
	key(KEY_F1)
	await frames()
	var original: Rect2 = dimensions(game.environment.stable_camera()).deck
	var review_point: Vector2 = game.review.tools_button.get_global_rect().get_center()
	pointer(review_point,true,false)
	pointer(review_point,false,false)
	await frames()
	check(game.review.drawer.visible and not game.review.scroll.get_global_rect().intersects(dimensions(game.environment.render).rails),"Review opens and refits")
	pointer(review_point,true,false)
	pointer(review_point,false,false)
	await frames()
	check(not game.review.drawer.visible and dimensions(game.environment.stable_camera()).deck.is_equal_approx(original),"Review restores fit")
	var seen := []
	game.bat.strike_contact.connect(func(_id,center,_profile):
		var barrel: Vector3 = game.bat.get_node("Grip/Contact").global_position
		seen.append(Vector2(barrel.x,barrel.z).distance_to(center)))
	await frames()
	check(root.size == Vector2i(1920,1080) and game.monitor.logbook.tuning_id == "86084ccebde94f15","restart retains canvas and tuning")
	var motion := InputEventMouseMotion.new()
	var aim := Vector2(2,3)
	motion.position = pos(game.environment.stable_camera(),aim)
	root.push_input(motion,true)
	for i in 90:
		await physics_frame
	check(seen.size() >= 2 and seen.max() < 0.001 and game.bat.target.distance_to(aim) < 0.001,"live contact aligned after resize and restart")
	check(game.bat.last_contact.center.distance_to(aim) < 0.001,"barrel reaches requested aim")
	print("contact_marker_error_m=",seen," bat_target=",game.bat.target," impact=",game.bat.last_contact.center)
	var bird = game.population.spawn_at(&"bird",Vector2(-5,-6.75))
	bird.side_speed = 0
	var exit: Array[float] = []
	var start: float = game.population.run_seconds
	var bird_id: int = bird.id
	game.population.target_escaped.connect(func(id,_kind,_hp):
		if id == bird_id:
			exit.append(game.population.run_seconds-start))
	var moving_clips := 0
	for i in 280:
		if not exit.is_empty():
			break
		for mesh in bird.find_children("*","MeshInstance3D",true,false):
			if mesh.is_visible_in_tree() and not root.get_visible_rect().encloses(bounds_on_screen(game.environment.render,mesh)):
				moving_clips += 1
		await physics_frame
	check(exit.size() == 1 and absf(exit[0] - 4.5) < 0.018,"measured transit within one physics tick")
	print("live_transit=",exit," moving bird clipped meshes=",moving_clips)
	check(moving_clips == 0,"moving bird stays in frame")
	# Report whether the raised bat can itself leave the canvas when held at a corner.
	for corner in [Vector2(-6,-6.75),Vector2(6,6.75)]:
		motion.position = pos(game.environment.stable_camera(),corner)
		root.push_input(motion,true)
		for i in 36:
			await physics_frame
		var clipped := 0
		for i in 40:
			await physics_frame
			var outside := false
			for mesh in game.bat.get_node("Grip").find_children("*","MeshInstance3D",true,false):
				if not root.get_visible_rect().encloses(bounds_on_screen(game.environment.render,mesh)):
					outside = true
			clipped += int(outside)
		print("bat lifted at ",corner," conservative out-of-canvas bounds ticks=",clipped,"/40")
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png("res://docs/qa/widescreen/game-exit-corner.png") == OK,"save exit-corner viewport")
	print("checks=",checks," failures=",failures)
	quit(0 if failures == 0 else 1)




