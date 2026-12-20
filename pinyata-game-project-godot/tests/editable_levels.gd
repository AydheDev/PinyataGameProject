extends SceneTree

const LEVEL = preload("res://scenes/main/Main.tscn")
var failures := 0
var checks := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func run() -> void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	check(current_scene.name == "MainMenu", "Menu is the launch scene")
	var offline := LEVEL.instantiate()
	var reference: Camera3D = offline.world.environment.render
	# A saved lens and a live lens can agree while both inherit the wrong axis.
	# Repack the inherited scene as the editor does and check the resulting view.
	var editable := LEVEL.instantiate(PackedScene.GEN_EDIT_STATE_MAIN)
	var packed := PackedScene.new()
	var path := "user://camera-preview-%s.tscn" % Time.get_ticks_usec()
	check(packed.pack(editable) == OK and ResourceSaver.save(packed, path) == OK, "Save edited level")
	editable.free()
	var reopened: Node = ResourceLoader.load(path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE).instantiate()
	var saved: Camera3D = reopened.world.environment.render
	check(saved.keep_aspect == Camera3D.KEEP_HEIGHT and saved.size == reference.size, "Main retains vertical framing after save")
	reopened.free()
	var deck: MeshInstance3D = offline.world.environment.deck
	var length: float = deck.mesh.size.z * deck.scale.z - 2 * offline.world.environment.end_margin
	current_scene.get_node("%Play").pressed.emit()
	await scene_changed
	var level = current_scene
	check(level.scene_file_path == LEVEL.resource_path, "Menu plays the scene edited in Godot")
	var game = level.assembly
	check(game == level.get_node("World"), "Authored world drives the run")
	check(game.bat.has_node("Grip/BatVisual/Barrel"), "Editable bat")
	check(game.environment.render == root.get_camera_3d(), "Level camera is active")
	game.set_physics_process(false)
	for dimensions in [Vector2i(1280,720),Vector2i(992,620),Vector2i(1920,1080),Vector2i(844,390)]:
		root.size = dimensions
		await process_frame
		var bounds: Rect2 = game.environment.projected_belt_rect()
		print(dimensions, " deck ", bounds)
		if dimensions.x * 9 == dimensions.y * 16:
			check(root.get_visible_rect().encloses(bounds), "Full playable belt fits the design viewport")
		var live: Camera3D = game.environment.render
		check(live.transform.is_equal_approx(reference.transform), "Saved pose survives window changes")
		check(live.projection == reference.projection and live.keep_aspect == reference.keep_aspect and live.size == reference.size and live.fov == reference.fov, "Saved lens survives window changes")
		check(is_equal_approx(level.settings.belt_length, length), "Saved deck length")
		for corner in [Vector3.ZERO, Vector3(2,0,-3), Vector3(-2,0,3)]:
			var pixel := live.unproject_position(game.environment.belt_transform * corner)
			check(level.project_to_belt(game.environment.stable_camera(), pixel).distance_to(Vector2(corner.x,corner.z)) < 0.001, "Aim matches visible camera")
	print("Saved belt metres=",length," crossing seconds=",length / level.settings.belt_speed)
	level.review_action(&"review_pause")
	level.review_action(&"review_menu")
	await scene_changed
	check(not paused and current_scene.name == "MainMenu", "Paused exit")
	var custom = LEVEL.instantiate()
	custom.playtest = {"disabled": true}
	var camera: Camera3D = custom.get_node("GameplayCamera")
	camera.position.z += 0.7
	camera.rotation.x += 0.01
	camera.size = 10.0
	camera.h_offset = 0.25
	var original := camera.transform
	custom.defaults = custom.defaults.duplicate()
	custom.defaults.max_damage = 9.0
	custom.dimensions_from_balance = true
	custom.defaults.belt_length = 18.0
	custom.combat = custom.combat.duplicate()
	custom.combat.post_seconds = 0.17
	custom.survival_rules = custom.survival_rules.duplicate()
	custom.survival_rules.bird_points = 29
	custom.encounters = custom.encounters.duplicate()
	custom.encounters.middle_s = 40.0
	custom.get_node("World/CandyFactory/KeyLight").light_energy = 1.7
	root.add_child(custom)
	game = custom.assembly
	root.size = Vector2i(1280,720)
	await process_frame
	check(camera.transform.is_equal_approx(original) and camera.size == 10.0, "Manual framing persists")
	check(is_equal_approx(game.environment.deck.mesh.size.z * game.environment.deck.scale.z, 18.5), "Surface follows level length")
	check(game.bat.combat.post_seconds == 0.17 and game.population.combat.post_seconds == 0.17, "Timing shared")
	check(game.survival.rules.bird_points == 29 and custom.settings.max_damage == 9.0, "Level rules")
	check(game.population.encounter_schedule.middle_s == 40.0, "Level schedule")
	var stable: Camera3D = game.environment.stable_camera()
	var pixel := camera.unproject_position(Vector3(1,0,2))
	game.environment.contact_shake(12,2,5)
	game.environment.advance_shake(0.01)
	check(custom.project_to_belt(stable,pixel).distance_to(Vector2(1,2)) < 0.001, "Stable aim after camera edits")
	game.environment.reset_shake()
	game.environment.reset_beat()
	check(camera.h_offset == 0.25 and is_equal_approx(game.environment.factory_light.light_energy,1.7), "Authored offsets and energy restored")
	custom.queue_free()
	await process_frame
	current_scene.get_node("%Play").pressed.emit()
	await scene_changed
	check(current_scene.settings.max_damage == 3 and current_scene.assembly.environment.get_node("Conveyor").mesh.size.z == 14, "Fresh scene isolation")
	current_scene.review_action(&"review_restart")
	await scene_changed
	check(current_scene.assembly.survival.score == 0 and not paused, "Restart stays in gameplay")
	check(root.get_camera_3d().transform.is_equal_approx(reference.transform) and root.get_camera_3d().size == reference.size, "Restart uses saved camera")
	offline.free()
	print("Editable levels checks=", checks, " failures=", failures)
	quit(1 if failures else 0)
