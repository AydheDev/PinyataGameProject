extends SceneTree

var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL ", label)

func run() -> void:
	var main := preload("res://scripts/core/main.gd").new()
	main.settings = preload("res://resources/configuration/defaults.tres").duplicate()
	var env := preload("res://scenes/environment/Environment.tscn").instantiate()
	var fx := preload("res://scenes/effects/Effects.tscn").instantiate()
	var population := preload("res://scenes/entities/Population.tscn").instantiate()
	for component in [env, fx, population]:
		root.add_child(component)
		component.setup(main)
	fx.bind_environment(env)
	population.swing_resolved.connect(fx.present_swing)
	var pixel: Vector2 = env.stable_camera().unproject_position(Vector3(2,0,1))
	population.resolve_impact(1, Vector2.ZERO)
	var miss: float = env.envelope()
	check(miss > 0 and not fx.is_holding(), "miss")
	env.reset_shake()
	env.contact_shake(2, 0, 0)
	var hit: float = env.envelope()
	env.reset_shake()
	env.contact_shake(2, 1, 0)
	var kill: float = env.envelope()
	env.reset_shake()
	env.contact_shake(2, 1, 1)
	print("miss, hit, kill, excess ", [miss, hit, kill, env.envelope()])
	check(miss < hit and hit < kill and kill < env.envelope(), "shake scaling")
	fx.reset_feedback()
	var state := {"position":Vector2.ZERO, "next_impact_s":0.1, "window_s":0.12, "interval_s":0.56, "armed":false}
	fx.update_cue(state)
	check(fx.cue.visible and fx.cue.get_child(1).visible, "timing cue")
	state.armed = true
	fx.update_cue(state)
	check(fx.cue.get_child(2).visible, "armed")
	for i in 3:
		population.spawn_at([&"bird", &"donkey", &"turtle"][i], Vector2(0, i))
	population.resolve_impact(2, Vector2.ZERO, {"boosted":true,"radius":3.0,"damage_multiplier":10.0})
	check(fx.flashes.get_child_count()==1 and fx.flashes.get_child(0).get_child_count()==9, "boost flash")
	check(fx.waiting.get_child_count()==3 and fx.bursts.get_child_count()==0, "pending")
	check(is_equal_approx(env.envelope(), main.settings.shake_limit_m), "cap")
	check(main.project_to_belt(env.stable_camera(), pixel).distance_to(Vector2(2,1)) < 0.001, "stable aim")
	paused = true
	var hold: float = fx.hold_left
	fx.advance_feedback(1)
	await process_frame
	check(fx.hold_left == hold, "pause")
	paused = false
	var pops := []
	var ticks := 0
	while fx.is_holding() and ticks < 30:
		ticks += 1
		check(fx.advance_feedback(1.0/60), "simulation hold")
		if fx.bursts.get_child_count() > pops.size():
			check(fx.bursts.get_child(-1).position.z == pops.size(), "pop order")
			pops.append(ticks)
		await physics_frame
	print("pop ticks ", pops)
	check(pops == [4,8,12] and not fx.advance_feedback(1.0/60), "timeline")
	check(env.envelope()>0 and env.travel==0, "pop impulse during freeze")
	fx.advance_feedback(0.2)
	check(env.envelope()==0, "recovery")
	var rows := []
	for i in 50:
		rows.append({"kind":&"positive", "position":Vector2.ZERO})
	var result := {"swing_id":3, "center":Vector2.ZERO, "boosted":false, "useful_damage":100, "excess":20, "kills":rows}
	fx.present_swing(result)
	fx.present_swing(result)
	check(fx.waiting.get_child_count() == fx.MAX_POSES and fx.hold_left <= fx.max_hold, "overload")
	for i in 16:
		fx.advance_feedback(1.0/60)
	check(not fx.is_holding() and fx.bursts.get_child_count()==fx.max_bursts, "burst cap")
	for i in 130:
		await physics_frame
	check(fx.bursts.get_child_count()==0 and fx.flashes.get_child_count()==0, "cleanup")
	result.swing_id = 4
	fx.present_swing(result)
	fx.reset_feedback()
	check(fx.waiting.get_child_count()==0 and not fx.is_holding() and env.envelope()==0, "reset")
	for i in 4:
		var prop := preload("res://scripts/entities/obstacle_visual.gd").new()
		root.add_child(prop)
		prop.configure(&"positive" if i%2==0 else &"negative")
		prop.position.z = (i-1.5)*2.0
		prop.set_damage(0.8 if i>=2 else 0.0)
		check(is_equal_approx(prop.shell.get_shader_parameter("damage"), 0.8 if i>=2 else 0.0), "prop wear")
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://../build/m02-props.png")
	main.free()
	print("smash failures ", failures)
	quit(1 if failures else 0)
