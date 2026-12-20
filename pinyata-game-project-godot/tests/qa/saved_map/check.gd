extends SceneTree

const LEVEL := "res://scenes/levels/CandyFactory.tscn"
const COPY := "user://edited-copy.tscn"
const VAT := preload("res://scenes/environment/components/scenery/MixerVat.tscn")
const MAP := "World/CandyFactory"
const SHIFT := Vector3(1.15,0.22,-0.7)
const YAW := 0.23
const PAINT := Color("#4d86ec")
const DUPE := Vector3(-7.4,-1.6,1.2)
const ADDED := Vector3(9.928,-1.53,-0.496)
var game
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func done() -> void:
	print("Map QA checks=",checks," failures=",failures)
	quit(1 if failures else 0)

func ticks(n: int) -> void:
	for i in n:
		await physics_frame

func frames(n := 5) -> void:
	for i in n:
		await process_frame

func pointer(pixel: Vector2, pressed: bool, touch: bool) -> void:
	var event: InputEvent
	if touch:
		event = InputEventScreenTouch.new()
		event.index = 4
	else:
		event = InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
	event.position = pixel
	event.pressed = pressed
	root.push_input(event,true)

func tap(pixel: Vector2,touch: bool) -> void:
	pointer(pixel,true,touch)
	pointer(pixel,false,touch)

func mouse(pixel: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = pixel
	root.push_input(event,true)

func key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	root.push_input(event,true)
	event.pressed = false
	root.push_input(event,true)

func camera_edit(original: Transform3D) -> Transform3D:
	return Transform3D(Basis(Vector3.UP,YAW),SHIFT+Vector3(0,0.3,0.25))*original

func topology(level: Node) -> Array:
	var paths := []
	for mesh in level.find_children("*","MeshInstance3D",true,false):
		if level.get_node(MAP).is_ancestor_of(mesh) or level.get_node("Decorations").is_ancestor_of(mesh):
			paths.append(str(level.get_path_to(mesh)))
	paths.sort()
	return paths

func save_copy() -> void:
	var level = load(LEVEL).instantiate()
	var map = level.get_node(MAP)
	for path in ["Conveyor","Conveyor/NorthRail/Trim","Conveyor/SouthSupport4/Leg","Floor/TiledSlab","NorthVat/Hub"]:
		var mesh: MeshInstance3D = map.get_node(path)
		check(mesh.mesh != null and mesh.visible and mesh.owner != null,"authored before play "+path)
	check(map.render == level.get_node("GameplayCamera") and map.deck.owner == level,"authored references")
	map.deck.position += SHIFT
	map.deck.rotate_y(YAW)
	var floor_node = map.get_node("Floor")
	floor_node.position += Vector3(1,-0.2,-0.8)
	var slab: MeshInstance3D = floor_node.get_node("TiledSlab")
	slab.mesh = slab.mesh.duplicate()
	slab.mesh.size = Vector3(42,0.3,38)
	var trim: MeshInstance3D = map.deck.get_node("NorthRail/Trim")
	trim.material_override = trim.material_override.duplicate()
	trim.material_override.albedo_color = PAINT
	var duplicate = map.get_node("NorthVat").duplicate()
	duplicate.name = "QA_Duplicate"
	map.add_child(duplicate)
	duplicate.owner = level
	duplicate.position = DUPE
	duplicate.rotation_degrees.y = 41
	map.get_node("SouthVat").free()
	map.deck.get_node("NorthSupport2").name = "QA_RenamedLeg"
	map.deck.get_node("SouthSupport3").free()
	var extra := VAT.instantiate() as Node3D
	extra.name = "QA_New"
	level.get_node("Decorations").add_child(extra)
	extra.owner = level
	extra.position = ADDED
	map.render.transform = camera_edit(map.render.transform)
	map.render.size = 10.8
	map.render.h_offset = 0.12
	map.render.v_offset = -0.07
	var saved := PackedScene.new()
	check(saved.pack(level) == OK,"pack copy")
	check(ResourceSaver.save(saved,COPY) == OK,"save disposable copy")
	print("saved ",COPY," mesh paths=",topology(level).size())
	level.free()

func fit_default() -> void:
	game = current_scene.assembly
	var map = game.environment
	for size_px in [Vector2i(1280,720),Vector2i(1920,1080)]:
		root.size = size_px
		await frames()
		var deck: Rect2 = map.projected_belt_rect()
		check(root.size == size_px and root.get_visible_rect().size == Vector2(size_px),"native viewport")
		check(absf(deck.position.x)<0.01 and absf(deck.end.x-size_px.x)<0.01 and deck.position.y>0 and deck.end.y<size_px.y,"default edge to edge")
		print("default ",root.size," deck=",deck)
	check(game.monitor.logbook.tuning_id == "1eb1d1ab576ca775","canonical tuning")

func capture(name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png("res://docs/qa/saved_map/"+name+".png")==OK,"render "+name)

func crossing(side: float) -> void:
	var orig: float = game.population.run_seconds
	var stage := []
	var half: float = current_scene.settings.belt_length * 0.5
	var bird = game.population.spawn_at(&"bird",Vector2(side,-half))
	bird.side_speed = 0
	var uid: int = bird.id
	var map = game.environment
	check(absf(map.spawn_plane.distance_to(bird.global_position))<0.001,"spawn plane")
	var callback := func(rows):
		for row in rows:
			if row.id == uid:
				stage.append([game.population.run_seconds-orig,row.position])
	game.population.exits_resolved.connect(callback)
	await ticks(90)
	check(is_instance_valid(bird) and bird.global_position.distance_to(map.belt_transform*Vector3(side,0,-half+4.5))<0.06,"travel on transformed deck")
	for i in 200:
		if not stage.is_empty():
			break
		await physics_frame
	game.population.exits_resolved.disconnect(callback)
	check(stage.size()==1 and absf(stage[0][0]-4.5)<0.018,"one escape in 4.5 s")
	if not stage.is_empty():
		var end: Vector2 = stage[0][1]
		check(absf(map.exit_plane.distance_to(map.belt_transform*Vector3(end.x,0,end.y)))<0.001,"escape plane")
	print("crossing ",stage)

func saved_state(level: Node, canonical: Node) -> void:
	var map = level.get_node(MAP)
	var base = canonical.get_node(MAP)
	var deck = map.deck
	check(deck.position.is_equal_approx(base.deck.position+SHIFT) and is_equal_approx(deck.rotation.y,YAW),"belt placement")
	check(map.get_node("Floor").position.is_equal_approx(base.get_node("Floor").position+Vector3(1,-0.2,-0.8)),"floor placement")
	check(map.get_node("Floor/TiledSlab").mesh.size.is_equal_approx(Vector3(42,0.3,38)) and base.get_node("Floor/TiledSlab").mesh.size.x==500,"floor mesh edit isolated")
	check(deck.get_node("NorthRail/Trim").material_override.albedo_color.is_equal_approx(PAINT),"nested rail paint")
	check(deck.get_node("SouthRail/Trim").material_override.albedo_color.is_equal_approx(base.deck.get_node("SouthRail/Trim").material_override.albedo_color)
		and not base.deck.get_node("NorthRail/Trim").material_override.albedo_color.is_equal_approx(PAINT),"paint isolated")
	check(deck.get_node_or_null("QA_RenamedLeg/Leg") != null and not deck.has_node("NorthSupport2") and not deck.has_node("SouthSupport3")
		and not map.has_node("SouthVat"),"rename and removal persist")
	var duplicate = map.get_node_or_null("QA_Duplicate")
	var extra = level.get_node_or_null("Decorations/QA_New")
	check(duplicate != null and duplicate.position.is_equal_approx(DUPE) and is_equal_approx(duplicate.rotation_degrees.y,41),"duplicate persists")
	check(extra != null and extra.position.is_equal_approx(ADDED),"new instance persists")
	check(map.get_node("NorthVat").position.is_equal_approx(base.get_node("NorthVat").position),"original sibling stays put")
	check(map.render.transform.is_equal_approx(camera_edit(base.render.transform))
		and is_equal_approx(map.render.size,10.8) and is_equal_approx(map.render.h_offset,0.12),"manual camera")

func strike(target: Vector2, kind: StringName, touch: bool) -> void:
	var pixel: Vector2 = game.environment.project_belt_point(target)
	if touch:
		tap(pixel,true)
	else:
		mouse(pixel)
	await ticks(44)
	check(game.bat.target.distance_to(target)<0.001,"edited aim")
	for i in 10:
		if not game.bat.late_open:
			break
		await physics_frame
	game.bat.elapsed = current_scene.settings.swing_interval-0.01
	var victim = game.population.spawn_at(kind,target-Vector2(0,0.05))
	victim.side_speed = 0
	if kind == &"positive":
		victim.reward = 260
	var victim_id: int = victim.id
	var rows := []
	var callback := func(result):
		for hit in result.kills:
			if hit.id == victim_id:
				var barrel: Vector3 = game.bat.get_node("Grip/Contact").global_position
				var mat: Transform3D = game.environment.belt_transform
				var local := mat.affine_inverse()*barrel
				rows.append([result.center,Vector2(local.x,local.z)])
	game.population.swing_resolved.connect(callback)
	tap(pixel,touch)
	await ticks(18)
	game.population.swing_resolved.disconnect(callback)
	check(rows.size()==1 and Vector2(rows[0][0]).distance_to(target)<0.01 and Vector2(rows[0][1]).distance_to(target)<0.01,"live contact on edited deck")
	print("edited contact touch=",touch," target=",target," result and barrel=",rows)

func run() -> void:
	if DisplayServer.get_name() == "headless":
		root.size = Vector2i(1280,720)
	if "--save" in OS.get_cmdline_user_args():
		save_copy()
		done()
		return
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	await frames()
	check(current_scene.name=="MainMenu" and current_scene.gameplay_level.resource_path=="res://scenes/main/Main.tscn","default menu points to map")
	tap(current_scene.get_node("%Play").get_global_rect().get_center(),false)
	await scene_changed
	check(current_scene.scene_file_path=="res://scenes/main/Main.tscn","mouse Play opens map")
	change_scene_to_file(LEVEL)
	await scene_changed
	await fit_default()
	await capture("default")
	game.population.spawn_delay = 1000
	await crossing(-4.8)
	var canonical: Node = load(LEVEL).instantiate()
	save_copy()
	var packed := ResourceLoader.load(COPY,"PackedScene",ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	if packed == null:
		check(false,"reopen saved copy")
		done()
		return
	var offline := packed.instantiate()
	saved_state(offline,canonical)
	var authored := topology(offline)
	offline.free()
	change_scene_to_file(COPY)
	await scene_changed
	game = current_scene.assembly
	game.population.spawn_delay = 1000
	saved_state(current_scene,canonical)
	check(game.environment.mixers.size()==3 and topology(current_scene)==authored,"runtime only uses saved static meshes")
	check(game.monitor.logbook.tuning_id=="1eb1d1ab576ca775","rigid edit preserves tuning")
	root.size = Vector2i(1280,720)
	await frames()
	saved_state(current_scene,canonical)
	await capture("edited")
	await crossing(4.8)
	await strike(Vector2(-0.8,-1.7),&"bird",false)
	await strike(Vector2(1.2,2.1),&"bird",true)
	game.survival.rules.belt_reward_chance = 0
	await strike(Vector2.ZERO,&"positive",false)
	check(game.survival.overdrive and game.review.picker.visible,"parcel enters Overdrive and opens picker")
	if game.survival.waiting_for_choice():
		tap(game.review.picker.cards.get_child(0).get_global_rect().get_center(),true)
	await ticks(32)
	var map = game.environment
	check(map.drive_mix > 0.5 and map.factory_light.light_energy > map.base_energy and map.surface.get_shader_parameter("drive")>0,"live deck and lamp Overdrive")
	check(map.mixers.size()==3 and map.mixers.all(func(v): return absf(v.agitator.rotation.y)>0.01),"authored mixers animate")
	check(topology(current_scene)==authored,"static mesh paths stable after combat")
	check(map.floors[0].get_node("TiledSlab").material_override.get_shader_parameter("drive")>0,"saved floor Overdrive")
	await capture("edited-overdrive")
	var previous = current_scene
	key(KEY_R)
	await scene_changed
	check(not is_instance_valid(previous) and current_scene.scene_file_path==COPY,"restart retains copy")
	saved_state(current_scene,canonical)
	check(topology(current_scene)==authored and current_scene.assembly.environment.mixers.size()==3
		and current_scene.assembly.survival.score==0 and current_scene.assembly.environment.drive_mix==0,"restart clears play state")
	canonical.free()
	key(KEY_ESCAPE)
	await scene_changed
	check(current_scene.name=="MainMenu","Escape to menu")
	done()


