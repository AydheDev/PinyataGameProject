extends SceneTree

const MAP := "res://scenes/levels/CandyFactory.tscn"
const DIR := "res://docs/qa/fresh_overrides/"
const COPY := DIR + "variant.tscn"
const CAM_DELTA := Vector3(0.4,0.33,-0.61)
const GRIP_DELTA := Vector3(0.24,0.11,-0.42)
const ANCHOR_DELTA := Vector3(0.14,0.17,-0.19)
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

func done() -> void:
	print("Fresh override QA checks=",checks," failures=",fails)
	quit(1 if fails else 0)

func ticks(n: int) -> void:
	for i in n:
		await physics_frame

func frames(n := 5) -> void:
	for i in n:
		await process_frame

func packed(node: Node, name: String) -> PackedScene:
	var out := PackedScene.new()
	check(out.pack(node) == OK and ResourceSaver.save(out,DIR+name) == OK,"save "+name)
	node.free()
	return load(DIR+name)

func author() -> void:
	var original = load(MAP).instantiate()
	var cat = original.catalogue.duplicate()
	cat.actors = original.catalogue.actors.duplicate()
	var bird = cat.find_actor(&"bird").duplicate()
	cat.actors[cat.actors.find(cat.find_actor(&"bird"))] = bird
	bird.base_hp = 7
	bird.weak = false
	bird.reward = 37
	bird.theft = 11
	bird.visual_scene = cat.find_actor(&"donkey").visual_scene
	var animal = bird.actor_scene.instantiate()
	animal.set_meta(&"qa_actor",true)
	bird.actor_scene = packed(animal,"actor.tscn")
	var bat = cat.bat_scene.instantiate()
	bat.grip.position += GRIP_DELTA
	cat.bat_scene = packed(bat,"bat.tscn")
	var visual = cat.bat_visual.instantiate()
	visual.get_node("ImpactAnchor").position += ANCHOR_DELTA
	cat.bat_visual = packed(visual,"bat_visual.tscn")
	var effects = cat.effects_scene.instantiate()
	effects.single_hold = 0.083
	cat.effects_scene = packed(effects,"effects.tscn")
	var burst = cat.burst_scene.instantiate()
	burst.palette = PackedColorArray([Color.DODGER_BLUE])
	burst.paper_count = 5
	cat.burst_scene = packed(burst,"burst.tscn")
	check(ResourceSaver.save(cat,DIR+"catalogue.tres") == OK,"save independent catalogue")
	original.catalogue = load(DIR+"catalogue.tres")
	var camera: Camera3D = original.world.environment.render
	camera.position += CAM_DELTA
	camera.rotate_object_local(Vector3.UP,0.012)
	camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	camera.fov = 11.7
	camera.size = 10.15
	camera.h_offset = -0.19
	camera.v_offset = 0.13
	packed(original,"variant.tscn")
	print("Saved ",COPY)

func tap(pixel: Vector2,touch: bool) -> void:
	var event: InputEvent
	if touch:
		event = InputEventScreenTouch.new()
		event.index = 5
	else:
		event = InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
	event.position = pixel
	event.pressed = true
	root.push_input(event,true)
	event.pressed = false
	root.push_input(event,true)

func move_aim(pixel: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = pixel
	root.push_input(event,true)

func shot_matches(cam: Camera3D, expected: Transform3D) -> bool:
	return cam.transform.is_equal_approx(expected) and cam.projection == Camera3D.PROJECTION_PERSPECTIVE and is_equal_approx(cam.fov,11.7) and is_equal_approx(cam.size,10.15) and is_equal_approx(cam.h_offset,-0.19) and is_equal_approx(cam.v_offset,0.13)

func capture(name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(DIR+name+".png") == OK,"render "+name)

func default_view() -> void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	await frames()
	check(current_scene.gameplay_level.resource_path == "res://scenes/main/Main.tscn","menu map")
	tap(current_scene.get_node("%Play").get_global_rect().get_center(),false)
	await scene_changed
	check(current_scene.scene_file_path == "res://scenes/main/Main.tscn","menu starts edited map")
	change_scene_to_file(MAP)
	await scene_changed
	game = current_scene.assembly
	game.population.spawn_delay = 100
	for dims in [Vector2i(1280,720),Vector2i(1920,1080)]:
		root.size = dims
		await frames()
		var deck: Rect2 = game.environment.projected_belt_rect()
		check(root.size == dims and absf(deck.position.x)<0.01 and absf(deck.end.x-dims.x)<0.01,"default full width")
		print("Default ",dims," deck=",deck)
	var start: float = game.population.run_seconds
	var arrivals := []
	var bird = game.population.spawn_at(&"bird",Vector2(-5,-6.75))
	bird.side_speed = 0
	var id: int = bird.id
	game.population.target_escaped.connect(func(actor,_kind,_hp):
		if actor == id:
			arrivals.append(game.population.run_seconds-start))
	for i in 280:
		if not arrivals.is_empty():
			break
		await physics_frame
	check(arrivals.size()==1 and absf(arrivals[0]-4.5)<0.018,"default live 4.5 s crossing")
	print("Transit ",arrivals)
	# Stage a weak bird on the rim and a parcel and donkey in the centre.
	var state = game.survival
	var before: int = state.score
	var weak = game.population.spawn_at(&"bird",Vector2(0,2.13))
	check(weak.weak and weak.max_hp==0.5,"default weak rule")
	game.population.spawn_at(&"positive",Vector2.ZERO)
	game.population.spawn_at(&"donkey",Vector2.ZERO)
	game.population.resolve_impact(game.bat.swing_id+1,Vector2.ZERO,{"damage_multiplier":2.0})
	check(state.score-before==80 and state.progression.xp==80 and game.population.active.is_empty(),"default group awards")
	print("Default group score=",state.score," XP=",state.progression.xp)

func aim_and_hit(point: Vector2, touch: bool, spawn: bool) -> void:
	var pixel: Vector2 = game.environment.project_belt_point(point)
	game.environment.contact_shake(20,3,5)
	var prior: Vector2 = game.bat.target
	if touch:
		tap(pixel,true)
	else:
		move_aim(pixel)
	check(game.bat.target.distance_to(point)<0.001 and not prior.is_equal_approx(game.bat.target),"fresh moved input")
	await ticks(40)
	for i in 15:
		if not game.bat.late_open and not game.effects.is_holding():
			break
		await physics_frame
	var actor
	if spawn:
		actor = game.population.spawn_at(&"bird",point-Vector2(0,0.05))
		actor.side_speed = 0
		check(actor.max_hp==7 and not actor.weak and actor.has_meta("qa_actor") and actor.visual.scene_file_path==current_scene.catalogue.find_actor(&"donkey").visual_scene.resource_path,"changed actor model and HP")
	else:
		actor = game.population.active.front()
		actor.position.z = point.y-0.05
		actor.position.x = point.x
		actor.side_speed = 0
	var marker := []
	var observer := func(_id, centre, _profile):
		var point_in_sim: Vector3 = game.simulation.to_local(game.bat.impact_anchor.global_position)
		marker.append([centre,Vector2(point_in_sim.x,point_in_sim.z)])
	game.bat.strike_contact.connect(observer)
	game.bat.elapsed = current_scene.settings.swing_interval-0.01
	tap(pixel,touch)
	await ticks(3)
	game.bat.strike_contact.disconnect(observer)
	check(marker.size()==1 and marker[0][0].distance_to(point)<0.006 and marker[0][0].distance_to(marker[0][1])<0.001,"actual animation and damage contact")
	print("Contact target=",point," touch=",touch," at=",marker)

func run() -> void:
	if DisplayServer.get_name() == "headless":
		root.size = Vector2i(1280,720)
	var args := OS.get_cmdline_user_args()
	if "--author" in args:
		author()
		done()
		return
	if "--bad" in args:
		var broken = load(COPY).instantiate()
		broken.catalogue = broken.catalogue.duplicate()
		broken.catalogue.bat_visual = null
		root.add_child(broken)
		await frames()
		check(broken.assembly == null and not broken.world.is_physics_processing(),"missing visual fails before play")
		broken.queue_free()
		await frames()
		done()
		return
	await default_view()
	var normal_tuning: String = game.monitor.logbook.tuning_id
	change_scene_to_file(COPY)
	await scene_changed
	game = current_scene.assembly
	game.population.spawn_delay = 100
	var untouched = load(MAP).instantiate()
	var expected: Transform3D = untouched.world.environment.render.transform
	expected.origin += CAM_DELTA
	expected.basis = expected.basis * Basis(Vector3.UP,0.012)
	var rest: Vector3 = untouched.world.bat.grip.position + GRIP_DELTA
	var visual = untouched.catalogue.bat_visual.instantiate()
	var anchor: Vector3 = visual.get_node("ImpactAnchor").position + ANCHOR_DELTA
	visual.free()
	check(game.bat._grip_rest.origin.is_equal_approx(rest) and game.bat.impact_anchor.position.is_equal_approx(anchor),"saved grip and anchor")
	check(game.effects.scene_file_path.ends_with("/effects.tscn") and is_equal_approx(game.effects.single_hold,0.083),"changed effect controller")
	var tuning: String = game.monitor.logbook.tuning_id
	var journal = game.monitor.logbook
	check(tuning != normal_tuning,"different catalogue fingerprint")
	for size in [Vector2i(992,620),Vector2i(1280,720)]:
		root.size = size
		await frames()
		var cam: Camera3D = game.environment.render
		game.environment.contact_shake(100,4,10)
		var target := Vector2(1,-3)
		var pixel: Vector2 = game.environment.project_belt_point(target)
		var recovered: Vector2 = current_scene.project_to_belt(game.environment.stable_camera(),pixel)
		check(recovered.distance_to(target)<0.001,"stable projection during resize and shake")
		game.environment.reset_shake()
		check(shot_matches(cam,expected),"manual shot preserved")
	await aim_and_hit(Vector2(1.1,-1.5),false,true)
	var bird = game.population.active.front()
	check(bird.remaining_hp>2 and bird.remaining_hp<3 and game.survival.score==0,"first hit leaves tough bird alive")
	bird.position = Vector3(-5,0,-4)
	await aim_and_hit(Vector2(-0.4,1.4),true,false)
	await ticks(14)
	check(game.survival.score==37 and game.survival.progression.xp==37,"custom reward")
	var burst = game.effects.bursts.get_child(0)
	check(burst.scene_file_path.ends_with("/burst.tscn") and burst.paper_count==5 and burst.palette[0]==Color.DODGER_BLUE,"actual swapped burst")
	var fleeing = game.population.spawn_at(&"bird",Vector2(-4,6.75))
	fleeing.side_speed = 0
	await ticks(3)
	check(game.survival.score==26 and game.survival.progression.xp==37 and game.survival.animal_escapes==1,"custom theft separate from XP")
	await capture("variant")
	# Place groups away from any pending window and use deterministic combat rolls.
	for i in 3:
		var id: int = game.population.last_swing+1
		game.population.spawn_at(&"positive",Vector2.ZERO)
		game.population.spawn_at(&"positive",Vector2(0,0.5))
		game.population.resolve_impact(id,Vector2.ZERO,{"damage_multiplier":2.0})
		if game.survival.waiting_for_choice():
			await ticks(2)
			var picker = game.review.picker
			tap(picker.cards.get_child(0).get_global_rect().get_center(),true)
			await frames(3)
	await ticks(25)
	check(game.survival.overdrive and game.environment.drive_mix>0.5 and game.effects.audio.overdrive,"Overdrive feedback")
	await capture("overdrive")
	current_scene.review_action(&"review_restart")
	await scene_changed
	game = current_scene.assembly
	check(current_scene.scene_file_path==COPY and shot_matches(game.environment.render,expected) and game.bat._grip_rest.origin.is_equal_approx(rest)
		and game.effects.scene_file_path.ends_with("/effects.tscn") and game.monitor.logbook.tuning_id==tuning and game.survival.score==0,"restart retains overrides")
	var header: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(journal.path+".jsonl").get_slice("\n",0))
	check(journal.status=="Saved" and header.tuning.catalogue.actors.bird.base_hp==7
		and header.tuning.catalogue.actors.bird.reward==37 and header.tuning.catalogue.actors.bird.theft==11,"reopened diagnostics")
	game.population.spawn_delay = 100
	game.review.dispatch(&"review_debug")
	await frames()
	check(game.review.debug.text.contains(tuning),"F1 reflects reopened catalogue")
	game.review.dispatch(&"review_debug")
	await aim_and_hit(Vector2(-1.3,0.7),false,true)
	check(game.population.active.size()==1 and game.survival.score==0,"restarted animation uses private actor HP")
	untouched.free()
	change_scene_to_file(MAP)
	await scene_changed
	var base = current_scene.catalogue.find_actor(&"bird")
	check(base.base_hp==0.5 and base.weak and base.theft==5 and base.reward==10
		and current_scene.assembly.monitor.logbook.tuning_id==normal_tuning
		and base.actor_scene.resource_path=="res://scenes/entities/Actor.tscn" and base.visual_scene.resource_path.ends_with("/BirdVisual.tscn"),"original map and catalogue isolated")
	print("Default tuning=",normal_tuning," variant tuning=",tuning)
	done()


