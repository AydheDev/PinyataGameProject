extends SceneTree
## Run with --script res://scripts/integration/check_level.gd. This saves only
## an isolated copy in user:// and reloads it from disk.

const LEVEL = preload("res://scenes/levels/CandyFactory.tscn")
const VAT = preload("res://scenes/environment/components/scenery/MixerVat.tscn")
var checks := 0
var failures := 0
var default_tuning: String

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func check_manual_view() -> void:
	var level := LEVEL.instantiate()
	var map = level.world.environment
	var camera: Camera3D = map.render
	camera.position += Vector3(1.5, 0.4, -0.2)
	camera.h_offset = 0.25
	camera.v_offset = -0.18
	camera.size = 10.0
	var saved := camera.transform
	map.deck.rotate_y(0.23)
	map.deck.position += Vector3(0.6, 0.2, -0.7)
	map.get_node("Floor").free()
	map.get_node("NorthVat").free()
	map.get_node("SouthVat").free()
	map.factory_light.free()
	map.sky_node.free()
	root.add_child(level)
	level.assembly.set_physics_process(false)
	root.size = Vector2i(1280, 720)
	await process_frame
	map.present_beat(1, 0.25, true)
	check(level.assembly.monitor.logbook.tuning_id == default_tuning, "rigid placement preserves tuning")
	check(map.floors.is_empty() and map.mixers.is_empty(), "prop-free map")
	check(camera.transform.is_equal_approx(saved) and camera.size == 10.0, "manual view survives resize")
	var point := Vector2(2.0, -1.0)
	var pixel: Vector2 = map.project_belt_point(point)
	map.contact_shake(20, 7, 5)
	check(level.project_to_belt(map.stable_camera(), pixel).distance_to(point) < 0.001, "manual aim on moved deck")
	map.reset_shake()
	check(camera.h_offset == 0.25 and is_equal_approx(camera.v_offset, -0.18), "restore custom camera offsets")
	level.queue_free()
	await process_frame

func check_missing_bindings() -> void:
	for field in ["deck", "render", "catalogue", "duplicate actor", "burst_scene", "audio"]:
		var level := LEVEL.instantiate()
		match field:
			"catalogue":
				level.catalogue = null
			"duplicate actor":
				level.catalogue = level.catalogue.duplicate()
				level.catalogue.actors = level.catalogue.actors.duplicate()
				level.catalogue.actors.append(level.catalogue.actors[0])
			"burst_scene":
				level.catalogue = level.catalogue.duplicate()
				level.catalogue.burst_scene = null
			"audio":
				level.world.effects.audio = null
			_:
				level.world.environment.set(field, null)
		root.add_child(level)
		await process_frame
		check(level.assembly == null and not level.world.is_physics_processing(), "reject missing " + field)
		level.queue_free()
		await process_frame

func edited_level() -> PackedScene:
	var level := LEVEL.instantiate()
	var map = level.get_node("World/CandyFactory")
	var deck: MeshInstance3D = map.deck
	check(level.world.environment == map and map.render == level.get_node("GameplayCamera"), "saved references")
	check(deck.get_node("NorthRail/Trim").mesh != null and deck.get_node("SouthSupport4/Leg").mesh != null,
			"visible before ready")
	check(map.get_node("Floor/TiledSlab").mesh != null and map.get_node("SouthVat/Hub").mesh != null,
			"scenery before ready")
	deck.position += Vector3(3, 1, -4)
	deck.rotation_degrees = Vector3(7, 30, 3)
	deck.scale = Vector3(0.75, 1, 1.25)
	deck.name = "LineA"
	map.get_node("NorthVat").free()
	deck.get_node("SouthSupport3").free()
	var vat := VAT.instantiate()
	vat.name = "MixerThree"
	level.get_node("Decorations").add_child(vat)
	vat.owner = level
	vat.position = Vector3(8, -1, 4)
	vat.rotate_y(0.3)
	vat.scale *= 0.8
	map.factory_light.light_energy = 1.6
	var rail: MeshInstance3D = deck.get_node("NorthRail")
	rail.material_override = rail.material_override.duplicate()
	rail.material_override.albedo_color = Color("6688ee")
	var packed := PackedScene.new()
	check(packed.pack(level) == OK, "pack edited level")
	level.free()
	var path := "user://edited-map-%s.tscn" % Time.get_ticks_usec()
	check(ResourceSaver.save(packed, path) == OK, "save edited level")
	return ResourceLoader.load(path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE)

func run() -> void:
	if "--missing" in OS.get_cmdline_user_args():
		await check_missing_bindings()
		print("Expected missing-binding errors, failed checks=", failures)
		quit(1 if failures else 0)
		return
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	var active: PackedScene = current_scene.gameplay_level
	check(active.resource_path == "res://scenes/main/Main.tscn", "menu references active map")
	current_scene.get_node("%Play").pressed.emit()
	await scene_changed
	check(current_scene.scene_file_path == active.resource_path, "Play opens the edited map")
	# The original full-width template has a separate framing and crossing contract.
	change_scene_to_packed(LEVEL)
	await scene_changed
	var normal = current_scene
	var world = normal.assembly
	world.set_physics_process(false)
	check(normal.scene_file_path == LEVEL.resource_path, "template loads independently")
	check(world.environment.mixers.size() == 2 and world.environment.floors.size() == 1, "artist bindings")
	check(world.environment.trim_colors.size() == 2, "trim material bindings")
	default_tuning = world.monitor.logbook.tuning_id
	var actors: Dictionary = world.monitor.initial_settings(world).catalogue.actors
	check(default_tuning.length() == 16 and actors.bird.weak and actors.donkey.base_hp == 3.25
		and actors.turtle.base_hp == 8.0 and actors.positive.reward == 50, "catalogue tuning")
	for dimensions in [Vector2i(992, 620), Vector2i(1280, 720), Vector2i(1920, 1080)]:
		root.size = dimensions
		await process_frame
		var box: Rect2 = world.environment.projected_belt_rect()
		print(dimensions, " active deck ", box)
		check(absf(box.position.x) < 0.01 and absf(box.end.x - dimensions.x) < 0.01, "edge to edge")
		check(box.position.y >= 0 and box.end.y < dimensions.y - 68, "depth and footer")
		var deck_mesh: MeshInstance3D = world.environment.deck
		for part in [deck_mesh, deck_mesh.get_node("NorthRail"), deck_mesh.get_node("SouthRail")]:
			var extent: float = part.mesh.size.z * 0.5
			for sign_z in [-1, 1]:
				var end: Vector3 = part.to_global(Vector3(0, 0, sign_z * extent))
				var x: float = world.environment.stable_camera().unproject_position(end).x
				var padding: float = normal.settings.shake_limit_m * dimensions.x / normal.settings.belt_length
				check(x < -padding if sign_z < 0 else x > dimensions.x + padding, "deck and rail overscan")
	check(normal.settings.belt_length / normal.settings.belt_speed == 4.5, "crossing")
	var copy := edited_level()
	if copy == null:
		quit(1)
		return
	change_scene_to_packed(copy)
	await scene_changed
	var level = current_scene
	world = level.assembly
	world.set_physics_process(false)
	var map = world.environment
	var deck: MeshInstance3D = map.deck
	check(deck.name == "LineA" and deck.position.is_equal_approx(Vector3(3,0.75,-4)), "persisted deck edits")
	check(not map.has_node("NorthVat") and not deck.has_node("SouthSupport3"), "deleted props stay absent")
	var vat = level.get_node("Decorations/MixerThree")
	check(vat in map.mixers and vat.position == Vector3(8,-1,4) and is_equal_approx(vat.rotation.y, 0.3)
		and is_equal_approx(vat.scale.x, 0.8), "saved added mixer")
	check(deck.get_node("NorthRail").material_override.albedo_color.is_equal_approx(Color("6688ee"))
		and not deck.get_node("SouthRail").material_override.albedo_color.is_equal_approx(Color("6688ee")), "one rail override")
	check(is_equal_approx(level.settings.belt_width, 9.0) and is_equal_approx(level.settings.belt_length, 17.0), "scaled metres")
	check(world.monitor.logbook.tuning_id != default_tuning, "diagnostics observe new dimensions")
	check(world.simulation.global_transform.is_equal_approx(map.belt_transform), "common actor frame")
	check(world.simulation.global_basis.get_scale().is_equal_approx(Vector3.ONE), "unscaled actors")
	map.advance(0.1)
	check(map.surface.get_shader_parameter("metres_per_unit").is_equal_approx(Vector2(0.75, 1.25))
		and is_equal_approx(map.surface.get_shader_parameter("travel"), 0.3), "surface motion in metres")
	var aim := Vector2(1.5, 2.0)
	var pixel: Vector2 = map.project_belt_point(aim)
	map.contact_shake(20, 3, 7)
	level._move_pointer(pixel)
	check(world.bat.target.distance_to(aim) < 0.001, "transformed stable pointer")
	check(world.review.picker.belt_rect.is_equal_approx(map.projected_belt_rect()), "picker follows projection")
	var half_length: float = level.settings.belt_length / 2
	var bird = world.population.spawn_at(&"bird", Vector2(0, -half_length))
	check(absf(map.spawn_plane.distance_to(bird.global_position)) < 0.001, "transformed spawn")
	world.population.spawn_delay = 100
	world.population.advance(1.0)
	check(bird.global_position.distance_to(map.belt_transform * Vector3(bird.position.x,0,3-half_length)) < 0.001, "travel along deck")
	world.population.advance(level.settings.belt_length / 3.0 - 1.001)
	check(absf(map.exit_plane.distance_to(bird.global_position)) < 0.005, "transformed exit")
	world.population.advance(0.002)
	check(level.escaped_count == 1, "escape at end")
	world.bat.position = Vector3(aim.x,0,aim.y)
	world.population.spawn_at(&"bird", aim)
	world.bat.advance(level.settings.swing_interval)
	world.bat.advance_hold(world.bat.combat.post_seconds + 0.01)
	check(world.bat.last_contact.center.distance_to(aim) < 0.001 and level.destroyed_count == 1, "bat hits in local space")
	check(is_equal_approx(world.survival.belt_stats().mean_pct, 50.0 + aim.y * 100.0 / level.settings.belt_length),
		"kill distribution in local metres")
	check(world.effects.flashes.get_child(0).global_position.distance_to(
			map.belt_transform * Vector3(aim.x, 0.055, aim.y)) < 0.001, "flash follows hit")
	map.present_beat(1, 0.25, true)
	check(is_equal_approx(vat.agitator.rotation.y, 0.8) and map.factory_light.light_energy > 1.6, "mixer and light drive")
	check(map.floors[0].get_node("TiledSlab").material_override.get_shader_parameter("drive") > 0.0, "floor drive")
	map.reset_beat()
	check(is_equal_approx(vat.agitator.rotation.y, 0.0) and is_equal_approx(map.factory_light.light_energy,1.6), "reset authored state")
	level.review_action(&"review_restart")
	await scene_changed
	check(current_scene.assembly.environment.deck.name == "LineA", "restart saved copy")
	current_scene.return_to_menu()
	await scene_changed
	check(current_scene.name == "MainMenu" and not paused, "return to menu")
	await check_manual_view()
	print("Level smoke checks=", checks, " failures=", failures)
	quit(1 if failures else 0)
