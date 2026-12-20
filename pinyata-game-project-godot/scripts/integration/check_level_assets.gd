extends SceneTree
## Isolated integration exercise. Only user:// receives saved variants.
const LEVEL = preload("res://scenes/levels/CandyFactory.tscn")
var folder := "user://map-%d/" % Time.get_ticks_usec()
var failures := 0
var checks := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func saved(node: Node, file: String) -> PackedScene:
	var pack := PackedScene.new()
	check(pack.pack(node) == OK, "pack " + file)
	node.free()
	check(ResourceSaver.save(pack, folder + file) == OK, "write " + file)
	return ResourceLoader.load(folder + file, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE)

func variant() -> PackedScene:
	var level := LEVEL.instantiate()
	var original = level.catalogue
	var assets = original.duplicate()
	assets.actors = original.actors.duplicate()
	for i in assets.actors.size():
		assets.actors[i] = original.actors[i].duplicate()
	var bird = assets.find_actor(&"bird")
	bird.base_hp = 5.0
	bird.weak = false
	bird.reward = 23
	bird.theft = 9
	bird.visual_scene = assets.find_actor(&"turtle").visual_scene
	assets.find_actor(&"positive").reward = 31
	var bat = original.bat_scene.instantiate()
	bat.grip.position.z += 0.35
	assets.bat_scene = saved(bat, "custom_bat.tscn")
	var effects = original.effects_scene.instantiate()
	effects.single_hold = 0.09
	assets.effects_scene = saved(effects, "custom_effects.tscn")
	var burst = original.burst_scene.instantiate()
	burst.paper_count = 3
	burst.palette = PackedColorArray([Color.RED])
	assets.burst_scene = saved(burst, "custom_burst.tscn")
	check(ResourceSaver.save(assets, folder + "assets.tres") == OK, "write variant catalogue")
	level.catalogue = ResourceLoader.load(folder + "assets.tres", "", ResourceLoader.CACHE_MODE_IGNORE)
	var cam: Camera3D = level.world.environment.render
	cam.position += Vector3(0.5, 0.2, 0.7)
	cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	cam.fov = 9.5
	cam.h_offset = 0.23
	cam.v_offset = -0.14
	return saved(level, "level.tscn")

func camera_checks(level: Node) -> void:
	var map = level.world.environment
	var cam: Camera3D = map.render
	var shot := cam.transform
	var target := Vector2(1.0, -2.0)
	for size in [Vector2i(1280, 720), Vector2i(992, 620), Vector2i(844, 390)]:
		root.size = size
		await process_frame
		var pixel: Vector2 = map.project_belt_point(target)
		map.contact_shake(10, 1, 3)
		check(level.project_to_belt(map.stable, pixel).distance_to(target) < 0.002, "stable projected input %s" % size)
		map.reset_shake()
		check(cam.transform.is_equal_approx(shot) and is_equal_approx(cam.h_offset, 0.23)
			and is_equal_approx(cam.v_offset, -0.14), "manual shot restored %s" % size)
		check(cam.projection == map.stable.projection and cam.size == map.stable.size
			and cam.fov == map.stable.fov and cam.frustum_offset == map.stable.frustum_offset, "projection clone")

func authored_camera_checks() -> void:
	root.size = Vector2i(1280, 720)
	await process_frame
	var level := LEVEL.instantiate()
	var map = level.world.environment
	var cam: Camera3D = map.render
	cam.size *= 0.9
	cam.rotate_object_local(Vector3.RIGHT, -0.05)
	cam.position += Vector3(0.2, 0.3, 0.45)
	cam.h_offset = -0.16
	var saved_transform := cam.transform
	var zoom := cam.size
	root.add_child(level)
	level.assembly.set_physics_process(false)
	check(cam.transform.is_equal_approx(saved_transform) and is_equal_approx(cam.size, zoom), "level opens on the authored shot")
	map.contact_shake(15, 4, 3)
	for size in [Vector2i(844, 390), Vector2i(992, 620), Vector2i(1280, 720)]:
		root.size = size
		await process_frame
		check(cam.transform.is_equal_approx(saved_transform) and is_equal_approx(cam.size, zoom), "preserve authored zoom")
		var target := Vector2(-1.0, 2.0)
		var pixel: Vector2 = map.project_belt_point(target)
		check(level.project_to_belt(map.stable, pixel).distance_to(target) < 0.002, "aim while resizing during shake")
	map.reset_shake()
	check(cam.transform.is_equal_approx(saved_transform) and is_equal_approx(cam.h_offset, -0.16), "no pose drift on resize")
	level.queue_free()
	await process_frame

func check_scaled_fixture() -> void:
	# Main has an authored non-unit Z scale. World length, including
	# both margins, is the invariant when a balance preset overrides length.
	var level := preload("res://scenes/main/Main.tscn").instantiate()
	level.defaults = level.defaults.duplicate()
	level.dimensions_from_balance = true
	level.defaults.belt_length = 18.0
	level.playtest = {"disabled": true}
	root.add_child(level)
	var deck: MeshInstance3D = level.world.environment.deck
	var physical: float = deck.mesh.size.z * deck.global_basis.z.length()
	print("Legacy deck mesh=", deck.mesh.size.z, " scale=", deck.global_basis.z.length(), " world=", physical)
	check(is_equal_approx(physical, 18.5) and is_equal_approx(level.settings.belt_length, 18), "scaled physical length and active travel")
	level.queue_free()
	await process_frame

func check_default_economy(level: Node) -> void:
	var game = level.assembly
	var pop = game.population
	var run_state = game.survival
	pop.spawn_delay = 1000.0
	var base_hp := [0.5, 3.25, 8.0, 3.0]
	var kinds := [&"bird", &"donkey", &"turtle", &"positive"]
	for i in kinds.size():
		var actor = pop.spawn_at(kinds[i], Vector2.ZERO)
		check(actor.max_hp == base_hp[i], "default HP " + kinds[i])
	pop.resolve_impact(1, Vector2.ZERO)
	check(run_state.score == 60 and pop.active.size() == 2, "one bird and one parcel")
	pop.resolve_impact(2, Vector2.ZERO, {"damage_multiplier": 2.0})
	check(run_state.score == 110 and run_state.progression.xp == 110 and run_state.belt_stats().kills == 3, "group credit")
	var quota: float = run_state.reserve
	var lost := [5, 15, 30, 30]
	for i in kinds.size():
		var actor = pop.spawn_at(kinds[i], Vector2(0, level.settings.belt_length * 0.5))
		actor.apply_remaining(actor.max_hp * 0.1)
		pop.advance(0.01)
		check(run_state.score == 110 - lost[i] and run_state.progression.xp == 110
			and is_equal_approx(run_state.reserve, quota - lost[i]), "partial escape " + kinds[i])
	check(run_state.animal_escapes == 3, "only animal escapes count")
	pop.spawn_at(&"positive", Vector2.ZERO)
	pop.spawn_at(&"donkey", Vector2.ZERO)
	pop.resolve_impact(3, Vector2.ZERO, {"damage_multiplier": 2.0})
	check(run_state.overdrive and run_state.score == 150, "mixed strike enters Overdrive")
	pop.spawn_at(&"bird", Vector2.ZERO)
	pop.spawn_at(&"positive", Vector2.ZERO)
	pop.resolve_impact(4, Vector2.ZERO)
	check(run_state.score == 215 and run_state.progression.xp == 245, "only animal credit multiplied")

func run() -> void:
	check(DirAccess.make_dir_recursive_absolute(folder) == OK, "new test folder")
	var copy := variant()
	change_scene_to_packed(copy)
	await scene_changed
	var level = current_scene
	var game = level.assembly
	game.set_physics_process(false)
	var cam: Camera3D = game.environment.render
	var saved_shot := cam.transform
	check(cam.projection == Camera3D.PROJECTION_PERSPECTIVE and cam.fov == 9.5, "saved perspective")
	await camera_checks(level)
	var pop = game.population
	pop.spawn_delay = 100
	var fx = game.effects
	var run_state = game.survival
	var original := LEVEL.instantiate()
	check(is_equal_approx(game.bat._grip_rest.origin.z, original.world.bat.grip.position.z + 0.35), "selected bat scene")
	check(is_equal_approx(fx.single_hold, 0.09) and fx.catalogue == level.catalogue and pop.catalogue == level.catalogue
		and game.bat.catalogue == level.catalogue, "single supplied catalogue")
	var bird = pop.spawn_at(&"bird", Vector2.ZERO)
	check(bird.max_hp == 5 and not bird.weak and bird.visual.kind == &"turtle", "spawn override")
	var parcel = pop.spawn_at(&"positive", Vector2(0, -4))
	var forecast: Dictionary = run_state.forecast(game.bat.snapshot(), pop.snapshot())
	check(forecast.remaining_hp == 5 and forecast.bonus_hp == parcel.max_hp, "forecast split")
	pop.resolve_impact(1, Vector2.ZERO)
	check(bird.remaining_hp == 2 and run_state.score == 0, "non-weak survives")
	pop.resolve_impact(2, Vector2.ZERO)
	check(run_state.score == 23 and run_state.progression.xp == 23, "custom payout")
	check(fx.waiting.get_child_count() == 1 and fx.waiting.get_child(0).kind == &"turtle", "frozen pose uses selected visual")
	fx.advance_feedback(0.2)
	var burst = fx.bursts.get_child(0)
	check(burst.paper_count == 3 and burst.batches[1].instance_count == 3 and burst.palette[0] == Color.RED, "burst override")
	pop.resolve_impact(3, parcel.point())
	check(run_state.score == 54 and run_state.bonus_breaks == 1 and run_state.belt_stats().kills == 1, "parcel credit separate")
	var reserve: float = run_state.reserve
	pop.spawn_at(&"bird", Vector2(0, level.settings.belt_length * 0.5))
	pop.advance(0.02)
	check(run_state.score == 45 and run_state.progression.xp == 54 and is_equal_approx(run_state.reserve, reserve - 9), "custom theft, XP retained")
	var tuning: String = game.monitor.logbook.tuning_id
	var log_path: String = game.monitor.logbook.path
	level.review_action(&"review_restart")
	await scene_changed
	var header: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(log_path + ".jsonl").get_slice("\n", 0))
	check(header.tuning.catalogue.actors.bird.reward == 23 and header.tuning.catalogue.actors.bird.theft == 9
		and header.tuning.catalogue.burst_scene.ends_with("custom_burst.tscn"), "saved tuning identity")
	game = current_scene.assembly
	check(game.environment.render.transform.is_equal_approx(saved_shot) and game.environment.render.fov == 9.5
		and game.survival.score == 0 and game.monitor.logbook.tuning_id == tuning, "restart reuses saved settings")
	root.add_child(original)
	original.assembly.set_physics_process(false)
	var standard = original.catalogue.find_actor(&"bird")
	check(standard.weak and standard.reward == 10 and standard.theft == 5 and standard.base_hp == 0.5
		and original.assembly.monitor.logbook.tuning_id != tuning, "independent original level")
	check_default_economy(original)
	original.queue_free()
	await process_frame
	var frustum := LEVEL.instantiate()
	cam = frustum.world.environment.render
	cam.set_frustum(0.01, Vector2(0.001, -0.0004), 0.05, 300)
	cam.h_offset = 0.23
	cam.v_offset = -0.14
	root.add_child(frustum)
	frustum.assembly.set_physics_process(false)
	await camera_checks(frustum)
	frustum.queue_free()
	await process_frame
	await authored_camera_checks()
	await check_scaled_fixture()
	print("Level assets checks=", checks, " failures=", failures)
	quit(1 if failures else 0)
