extends SceneTree

const Main = preload("res://scripts/core/main.gd")
const Factory = preload("res://scenes/environment/Environment.tscn")
const Animal = preload("res://scenes/effects/AnimalVisual.tscn")
const Bat = preload("res://scenes/effects/BatVisual.tscn")
const Effects = preload("res://scenes/effects/Effects.tscn")
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool,detail: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL ",detail)

func run() -> void:
	var main := Main.new()
	main.settings = preload("res://resources/configuration/defaults.tres").duplicate()
	var vp := SubViewport.new()
	vp.size = Vector2i(960,600)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var env := Factory.instantiate()
	vp.add_child(env)
	env.setup(main)
	for size_px in [Vector2i(1280,720),Vector2i(600,900),Vector2i(1200,500),Vector2i(960,600)]:
		vp.size = size_px
		await process_frame
		var camera: Camera3D = env.stable_camera()
		check(vp.get_camera_3d()==env.render,"current camera")
		var start := camera.unproject_position(Vector3(0,0,-9))
		var end := camera.unproject_position(Vector3(0,0,9))
		check(end.x > start.x and absf(end.y - start.y) < 0.001, "belt moves left to right")
		var error := 0.0
		for x in [-6,0,6]:
			for z in [-9,0,9]:
				var pixel := camera.unproject_position(Vector3(x,0,z))
				check(Rect2(Vector2.ZERO,size_px).has_point(pixel),"framing %s %s" % [size_px,pixel])
				for i in 12:
					env.shake(100)
					env.advance(1.0/60)
					check(Vector2(env.render.h_offset,env.render.v_offset).length()<=0.15001,"shake cap")
					error = maxf(error,Vector2(x,z).distance_to(main.project_to_belt(camera,pixel)))
		print("projection ",size_px," worst error m ",error)
		check(error<0.001,"stable projection")
	env.advance(0.20)
	check(is_zero_approx(env.render.h_offset) and is_zero_approx(env.render.v_offset),"shake cleanup")
	env.shake(maxf(0,3.0-4.0))
	check(is_zero_approx(env.envelope()),"surviving hit")
	env.shake(maxf(0,3.0-0.5))
	check(is_equal_approx(env.envelope(),2.5*main.settings.shake_m_per_excess),"overkill response")
	env.advance(0.03)
	check(Vector2(env.render.h_offset,env.render.v_offset).length()>0,"visible camera responds")
	env.advance(main.settings.shake_duration)
	var travel: float = env.travel
	main.settings.belt_speed = 4
	env.advance(0.1)
	check(is_equal_approx(env.travel,fposmod(travel+0.4,1.25)),"surface travel")
	var untouched
	for row in 3:
		for column in 3:
			var animal := Animal.instantiate()
			vp.add_child(animal)
			animal.configure([&"bird",&"donkey",&"turtle"][column])
			animal.position = Vector3((column-1)*3.1,0,(row-1)*4.1)
			animal.rotation.y = -0.35
			animal.set_damage(row*0.48)
			if row == 0 and column == 0:
				untouched = animal
			else:
				check(untouched.paper != animal.paper and float(untouched.paper.get_shader_parameter("damage"))==0,"instance isolation")
	untouched.configure(&"turtle")
	untouched.set_damage(0.32, true)
	check(untouched.filling.visible and untouched.paper.get_shader_parameter("fall") == 0.0, "paper released")
	untouched.peeling.custom_step(0.19)
	var drop: float = untouched.paper.get_shader_parameter("fall")
	check(drop > 0 and drop < 1, "panels in flight")
	untouched.set_damage(0.85, true)
	untouched.peeling.custom_step(0.50)
	check(untouched.paper.get_shader_parameter("fall") == 1.0 and is_equal_approx(untouched.cardboard.get_shader_parameter("damage"), 0.85), "second hit and cleanup")
	untouched.configure(&"bird")
	var bat := Bat.instantiate()
	vp.add_child(bat)
	bat.position = Vector3(-4,0.2,6)
	bat.rotation.z = -0.9
	check(bat.get_node("ImpactAnchor").position==Vector3(0,2.15,0),"barrel contact")
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var picture := vp.get_texture().get_image()
		check(picture.save_png("res://build/m1-art-fixture.png")==OK,"fixture render")
	var effects := Effects.instantiate()
	vp.add_child(effects)
	effects.setup(main)
	for i in 25:
		main.destroyed.emit(i,&"bird",Vector2.ZERO,9)
		main.impact.emit(i,Vector2.ZERO)
	check(effects.bursts.get_child_count()==effects.max_bursts and effects.flashes.get_child_count()==4,"group cap")
	var first = effects.bursts.get_child(0)
	for b in effects.bursts.get_children():
		check(b.candy>=15 and b.candy<=30 and b.lifetime.size()==b.candy+8,"fragment count")
		for t in b.lifetime:
			check(t>=1 and t<=2,"lifetime")
	for i in 57:
		await physics_frame
	check(first.bounce_count>0,"fragments bounce")
	for i in 76:
		await physics_frame
	check(effects.bursts.get_child_count()==0 and effects.flashes.get_child_count()==0,"cleanup")
	main.free()
	vp.queue_free()
	await process_frame
	print("Art contract failures: ",failures)
	quit(1 if failures else 0)
