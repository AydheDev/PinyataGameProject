extends SceneTree

func _initialize() -> void:
	run.call_deferred()

func save_frame(filename: String) -> void:
	await RenderingServer.frame_post_draw
	var target := ProjectSettings.globalize_path("res://").path_join("../art/candy_works/" + filename)
	var result := root.get_texture().get_image().save_png(target)
	print("Viewport ", root.size, " -> ", target, " ", error_string(result))
	quit(result)

func run() -> void:
	if DisplayServer.get_name() == "headless":
		root.size = Vector2i(1920,1080)
		await process_frame
	var game = load("res://scenes/main/Main.tscn").instantiate()
	game.playtest = {"seed": 4722 if "--live" in OS.get_cmdline_user_args() else 28401}
	root.add_child(game)
	current_scene = game
	var world = game.assembly
	if world == null:
		quit(2)
		return
	if "--live" in OS.get_cmdline_user_args():
		for i in 315:
			await physics_frame
		await save_frame("Live.png")
		return

	# Only the cast and starting damage are staged. Use real belt motion, bat, damage and HUD.
	var pop = world.population
	pop.spawn_delay = 90
	var settings = game.settings
	print("Deck m ", settings.belt_width, " x ", settings.belt_length, ", camera ", world.environment.render.global_transform)
	var lineup := [
		[&"donkey", 3.0, -8.1], [&"bird", 3.02, -4.88], [&"turtle", 2.68, -2.5],
		[&"turtle", -3.83, -9.28], [&"bird", -2.74, -5.8], [&"positive", -.05, -6.48],
		[&"bird", 2.67, 5.72], [&"donkey", 3.1, 9.06], [&"turtle", .42, 8.75],
		[&"donkey", -3.43, 5.26], [&"bird", -3.68, 9.14], [&"turtle", -3.71, -2.65],
		[&"bird", 0.0, 0.0]]
	for row in lineup:
		var actor = pop.spawn_at(row[0], Vector2(row[1],row[2] - settings.swing_interval * settings.belt_speed))
		if actor.kind == &"turtle" and row[2] < -8:
			actor.apply_remaining(actor.max_hp * 0.61)
	for tick in 100:
		if world.bat.swing_id >= 1:
			break
		await physics_frame
	for i in 16:
		await physics_frame
	if world.effects.flashes.get_child_count() == 0 or world.effects.bursts.get_child_count() == 0:
		push_error("No live impact and candy burst in the sample frame.")
		quit(3)
		return
	if "--verify" in OS.get_cmdline_user_args():
		await verify_play(game)
	else:
		await save_frame("Play.png")

func verify_play(game: Node) -> void:
	var world = game.assembly
	var factory = world.environment
	var bounds: Rect2 = factory.usable_bounds
	var aim: Camera3D = factory.stable_camera()
	factory.shake(100)
	factory.advance_shake(0.03)
	var shake := Vector2(factory.render.h_offset - aim.h_offset, factory.render.v_offset - aim.v_offset)
	print("Verification viewport ", root.get_visible_rect(), ", shake ", shake)
	if shake.is_zero_approx():
		push_error("No shake during aim verification")
		quit(6)
		return
	var worst := 0.0
	for x in [bounds.position.x, 0.0, bounds.end.x]:
		for z in [bounds.position.y, 0.0, bounds.end.y]:
			var projected := aim.unproject_position(factory.belt_transform * Vector3(x,0,z))
			var recovered: Vector2 = game.project_to_belt(aim, projected)
			if not root.get_visible_rect().has_point(projected):
				push_error("Play boundary outside viewport at " + str(projected))
				quit(4)
				return
			worst = maxf(worst, recovered.distance_to(Vector2(x,z)))
	var flash = world.effects.flashes.get_child(0)
	var burst = world.effects.bursts.get_child(0)
	var glasses = game.get_node("Decorations/SweetWorks")
	var first = glasses.get_node("FrontGlobe/Form Float glass")
	var other = glasses.get_node("RearGlobe/Form Float glass")
	var isolated: bool = first.material_override != other.material_override
	var anchor: Vector3 = world.bat.impact_anchor.position
	for tick in 135:
		await physics_frame
	var cleared := not is_instance_valid(flash) and not is_instance_valid(burst)
	print("Play 9 samples, worst aim error in m ", worst, ", isolated glass ", isolated,
		", anchor ", anchor, ", impact cleanup ", cleared)
	quit(0 if worst < 0.001 and isolated and cleared and anchor.is_equal_approx(Vector3(0,2.15,0)) else 5)
