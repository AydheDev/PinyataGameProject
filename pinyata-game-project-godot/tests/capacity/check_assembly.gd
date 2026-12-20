extends SceneTree

const Capacity = preload("res://scripts/systems/capacity.gd")
var failures := 0
var checks := 0
var contacts := []
var hits := []
var removed := []

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func _initialize() -> void:
	run.call_deferred()

func tick(count: int) -> void:
	for i in count:
		await physics_frame

func run() -> void:
	root.size = Vector2i(1280,720)
	var path: String = "res://scenes/main/Main.tscn"
	if change_scene_to_file(path) != OK:
		quit(1)
		return
	await scene_changed
	var main := current_scene
	var game: Node = main.assembly
	check(game.get_script().resource_path == "res://scripts/integration/assembly.gd", "real assembly")
	var review := main.get_node("Review")
	var pop: Node = game.population
	var bat: Node = game.bat
	var fx: Node = game.effects
	var factory: Node = game.environment
	var damage: Label = review.debug
	check(root.get_camera_3d() == factory.render and not factory.stable_camera().current, "camera")
	check(not review.debug.visible, "clean HUD")
	review.dispatch(&"review_debug")
	review.dispatch(&"review_radius")
	check(bat.get_node("Radius").visible and damage.visible, "review wiring")
	var aim := Vector3(3, 0, 2)
	main.aim_requested.emit(factory.stable_camera().unproject_position(aim))
	check(bat.target.distance_to(Vector2(3, 2)) < 0.0001, "projected aim")
	main.aim_requested.emit(factory.stable_camera().unproject_position(Vector3.ZERO))
	main.impact.connect(func(id, point):
		var barrel: Vector3 = bat.get_node("Grip/Contact").global_position
		check(point == Vector2(barrel.x, barrel.z), "contact marker")
		contacts.append(id))
	pop.hit_resolved.connect(func(id, swing, _before, _applied, useful):
		hits.append([id, swing, useful]))
	main.destroyed.connect(func(id, _kind, _point, _excess): removed.append(id))
	main.escaped.connect(func(id, _hp): removed.append(id))

	pop.spawn_delay = 4.0
	var z: float = -bat.snapshot().next_impact_s * main.settings.belt_speed
	var bird = pop.spawn_at(&"bird", Vector2(0, z))
	var bird_id: int = bird.id
	var donkey = pop.spawn_at(&"donkey", Vector2(1.5, z))
	var turtle = pop.spawn_at(&"turtle", Vector2(4, main.settings.belt_length * 0.5 - 0.01))
	var turtle_id: int = turtle.id
	bird.side_speed = 0.0
	donkey.side_speed = 0.0
	var state: Dictionary = bat.snapshot()
	var rows: Array = pop.snapshot()
	var rng_state: int = pop.rng.state
	var first := Capacity.forecast(main.settings, state, rows)
	check(first == Capacity.forecast(main.settings, bat.snapshot(), pop.snapshot())
		and rows == pop.snapshot() and state == bat.snapshot() and pop.rng.state == rng_state
		and contacts.is_empty() and hits.is_empty(), "live isolation")
	await tick(20)
	check(game.metrics().remaining_hp == main.settings.donkey_hp + main.settings.bird_hp and game.metrics().max_hp == main.settings.donkey_hp + main.settings.bird_hp
		and main.escaped_count == 1 and removed == [turtle_id], "expiry before contact")
	check(review.debug.text.contains("Useful") and review.debug.text.contains("FPS")
		and damage.text.contains("3.00"), "F1 metrics")
	await tick(24)
	check(contacts == [1] and hits.size() == 2 and removed == [turtle_id, bird_id]
		and main.destroyed_count == 1 and pop.active.size() == 1, "one contact and both outcomes")
	check(donkey.remaining_hp < 4 and donkey.remaining_hp > 0
		and donkey.get_node("Visual").get_child_count() > 0, "survivor and art")
	check(fx.bursts.get_child_count() == 1 and fx.flashes.get_child_count() == 1
		and factory.envelope() > 0, "candy flash and shake")
	pop.resolve_impact(1, Vector2.ZERO)
	check(hits.size() == 2, "duplicate ignored")
	review.dispatch(&"review_pause")
	var history: Dictionary = game.metrics()
	check(history.mean_hp > 0 and history.window_s > 0 and history.mean_load >= 1, "rolling pressure")
	var frozen: Array = [bat.snapshot(), pop.snapshot(), factory.travel, fx.bursts.get_child(0).age]
	await tick(55)
	check(paused and frozen == [bat.snapshot(), pop.snapshot(), factory.travel, fx.bursts.get_child(0).age]
		and contacts == [1] and game.metrics().remaining_hp == donkey.remaining_hp, "pause")
	review.dispatch(&"review_power_up")
	await tick(2)
	check(damage.text.contains("3.75") and main.settings.power == 1.25, "paused tuning")
	check(game.metrics().window_s == history.window_s and game.metrics().mean_hp == history.mean_hp, "pause does not sample")
	review.dispatch(&"review_pause")
	await tick(154)
	check(not paused and contacts == [1, 2, 3, 4, 5] and factory.travel != frozen[2], "resume")
	check(fx.bursts.get_child_count() == 0 and factory.envelope() == 0, "feedback retired")
	print("Before reset contacts=", contacts, " hits=", hits, " terminal IDs=", removed)
	review.dispatch(&"review_pause")
	review.dispatch(&"review_restart")
	await scene_changed
	check(not is_instance_valid(game) and not paused and current_scene.settings.power == 1.0
		and current_scene.spawned_count == 0 and current_scene.destroyed_count == 0
		and current_scene.escaped_count == 0 and not current_scene.radius_visible
		and current_scene.assembly.metrics().remaining_hp == 0, "reset while paused")
	await tick(600)
	check(current_scene.assembly.metrics().window_s == 10.0, "reset history")
	var game_time: float = current_scene.assembly.survival.elapsed_s
	var active: int = current_scene.assembly.population.snapshot().size()
	check(current_scene.assembly.bat.swing_id == floori(game_time / current_scene.settings.swing_interval) and current_scene.spawned_count > 0
		and active == current_scene.spawned_count - current_scene.destroyed_count - current_scene.escaped_count,
		"automatic swings and spawn accounting")
	print("Fresh run swings=", current_scene.assembly.bat.swing_id, " spawned=", current_scene.spawned_count,
		" active=", active, " destroyed=", current_scene.destroyed_count, " escaped=", current_scene.escaped_count)
	print("Assembly checks ", checks, " failures ", failures)
	quit(1 if failures else 0)
