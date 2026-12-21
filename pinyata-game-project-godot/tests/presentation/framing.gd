extends SceneTree
## Geometry and input regression on the configured scene.
var failed := 0
var checks := 0

func _initialize() -> void:
	run.call_deferred()

func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failed += 1
		push_error(label)

func mesh_bounds(camera: Camera3D, item: MeshInstance3D) -> Rect2:
	var box := item.get_aabb()
	var bounds := Rect2()
	for i in 8:
		var p := camera.unproject_position(item.to_global(box.get_endpoint(i)))
		bounds = Rect2(p, Vector2.ZERO) if i == 0 else bounds.expand(p)
	return bounds

func measure(game: Node) -> Dictionary:
	var factory = game.environment
	var camera: Camera3D = factory.stable_camera()
	var deck: Rect2 = factory.projected_belt_rect()
	var rails := deck
	var frame := deck
	var whole := deck
	for part in factory.get_children():
		if not part is MeshInstance3D:
			continue
		# Omit the tiled floor and intake vats, including their moving paddles.
		if absf(part.position.x) > game.main.settings.belt_width / 2 + 1 or part.get_aabb().size.x > game.main.settings.belt_width + 2:
			continue
		var extent := mesh_bounds(camera, part)
		whole = whole.merge(extent)
		if part.mesh is BoxMesh and part.get_aabb().size.z < 1.0:
			continue
		frame = frame.merge(extent)
		if part.position.y > -0.4:
			rails = rails.merge(extent)
	return {"deck": deck, "rails": rails, "frame": frame, "with_feet": whole}

func settle() -> void:
	for i in 6:
		await process_frame

func check_aim(game: Node, deck: Rect2) -> void:
	var factory = game.environment
	var camera: Camera3D = factory.stable_camera()
	check(camera.transform.is_equal_approx(factory.render.transform) and camera.size == factory.render.size, "matching cameras")
	check(camera.unproject_position(Vector3.BACK).x > deck.get_center().x, "left to right")
	for x in [-6, 0, 6]:
		for z in [-6.75, 0, 6.75]:
			var point := camera.unproject_position(Vector3(x, 0, z))
			game.main._move_pointer(point)
			check(game.bat.target.distance_to(Vector2(x,z)) < 0.001, "pointer to bat at %s" % point)
	var radius: Node3D = game.bat.get_node("Radius")
	check(radius.visible and radius.scale.x == radius.scale.z and is_equal_approx(radius.scale.x, 2.15), "circular radius")
	for r in [radius.scale.x, radius.scale.x * game.bat.combat.boosted_radius]:
		for i in 16:
			var pos := Vector2.from_angle(TAU*i/16.0) * float(r)
			var pixel := camera.unproject_position(Vector3(pos.x, 0, pos.y))
			var mapped: Vector2 = game.main.project_to_belt(camera, pixel)
			check(deck.has_point(pixel) and mapped.distance_to(pos) < 0.001, "ring projection")
	factory.contact_shake(100, 10, 10)
	check(factory.render.h_offset != 0 and factory.projected_belt_rect().is_equal_approx(deck), "shake independent of aiming")
	factory.reset_shake()

func check_edge_input(game: Node, deck: Rect2) -> void:
	var camera: Camera3D = game.environment.stable_camera()
	var points := [Vector2(0.5, deck.get_center().y), Vector2(deck.end.x - 0.5, deck.get_center().y)]
	if game.review.scroll.visible and not game.review.drawer.visible:
		var scroll_rect: Rect2 = game.review.scroll.get_global_rect()
		var overlap := deck.intersection(scroll_rect)
		if overlap.has_area():
			points.append(overlap.get_center())
	for pixel in points:
		var expected: Vector2 = game.main.project_to_belt(camera, pixel)
		var motion := InputEventMouseMotion.new()
		motion.position = pixel
		game.bat.set_target(Vector2(1, 0))
		root.push_input(motion, true)
		check(game.bat.target.distance_to(expected) < 0.001, "mouse at viewport edge")
		var touch := InputEventScreenTouch.new()
		touch.position = pixel
		touch.pressed = true
		game.bat.set_target(Vector2(1, 0))
		root.push_input(touch, true)
		check(game.bat.target.distance_to(expected) < 0.001, "touch at viewport edge")
		touch.pressed = false
		root.push_input(touch, true)

func check_overscan(game: Node, screen: Rect2) -> void:
	var factory = game.environment
	var tested := 0
	for part in factory.get_children():
		if not part is MeshInstance3D or absf(part.position.x) > 7:
			continue
		check(not part.mesh is CylinderMesh, "no capped entry or exit")
		if part.get_aabb().size.z < 1.0 or part.position.y < -0.6:
			continue
		tested += 1
		for direction in [-1, 1]:
			factory.render.h_offset = direction * game.main.settings.shake_limit_m
			factory.render.v_offset = direction * game.main.settings.shake_limit_m
			var bounds := mesh_bounds(factory.render, part)
			check(bounds.position.x < screen.position.x and bounds.end.x > screen.end.x,
				"continuous mesh during shake")
			if part.position.y > -0.4:
				check(bounds.position.y >= 0 and bounds.end.y <= game.review.flow.panel.position.y,
					"clear rails during shake")
		factory.reset_shake()
	check(tested == 6, "deck, plinth and both two-part rails")

func check_picker(game: Node, deck: Rect2) -> void:
	var picker = game.review.picker
	var choices := []
	for perk in preload("res://resources/configuration/progression.tres").perks.slice(-3):
		choices.append({"title": perk.title, "description": perk.description, "rank": 1, "limit": perk.limit, "id": perk.id})
	picker.show_offer(choices)
	await settle()
	var tiles: Rect2 = picker.cards.get_global_rect()
	var inset := root.get_visible_rect().grow(-6)
	var visible := deck.intersection(inset)
	check(tiles.position.distance_to(visible.position) < 2 and tiles.size.distance_to(visible.size) < 2,
		"perk bounds %s vs %s" % [tiles, visible])
	for i in 3:
		var tile: Rect2 = picker.cards.get_child(i).get_global_rect()
		check(picker._tile_at(tile.get_center()) == i and tile.size.y >= 44, "perk target")
	picker.show_offer([])

func check_animals(game: Node, screen: Rect2) -> void:
	var camera: Camera3D = game.environment.stable_camera()
	for kind in [&"bird", &"donkey", &"turtle"]:
		var animal := preload("res://scenes/entities/Pinata.tscn").instantiate()
		game.add_child(animal)
		for phase in [-0.65, 0.0, 0.65]:
			animal.configure(0, kind, game.main.settings, Vector2.ZERO, phase)
			for side in [-1, 1]:
				animal.position = Vector3(side * (6 - animal.radius), 0, side * 6.75)
				var bounds := Rect2(camera.unproject_position(animal.position), Vector2.ZERO)
				for part in animal.find_children("*", "MeshInstance3D", true, false):
					if part.is_visible_in_tree():
						bounds = bounds.merge(mesh_bounds(camera, part))
				check(bounds.position.y >= screen.position.y and bounds.end.y <= screen.end.y
					and not game.review.flow.panel.get_global_rect().intersects(bounds),
					"%s corner %s" % [kind, bounds])
		animal.queue_free()

func check_footer(game: Node, m: Dictionary, screen: Rect2) -> void:
	var ui = game.review
	var hud: Rect2 = ui.flow.panel.get_global_rect()
	var controls: Rect2 = ui.controls.get_global_rect()
	check(screen.encloses(hud) and screen.encloses(controls) and not controls.intersects(hud), "footer within screen")
	check(not m.rails.intersects(hud) and not m.rails.intersects(controls), "clear rails")
	check(not ui.covers(hud.get_center()) and ui.covers(controls.get_center()), "only footer buttons intercept aim")
	check(ui.tools_button.size.y >= 44 and ui.pause_button.size.y >= 44, "touch target")
	check_labels(ui)
	var late_run: Dictionary = game.survival.hud()
	late_run.merge({"score": 100000, "level": 24, "xp": 105000, "level_floor": 94000,
		"next_level_xp": 106000, "fraction": 1.95, "drain_per_s": 99.0}, true)
	ui.flow.show_state(late_run, game.bat.snapshot())
	check_labels(ui)
	ui.flow.show_state(game.survival.hud(), game.bat.snapshot())

func check_labels(ui: CanvasLayer) -> void:
	var machine = ui.flow.machine
	for label in [machine.score, machine.mode, machine.production_percent, machine.experience,
			machine.level, machine.elapsed, ui.flow.timing, ui.result]:
		var font: Font = label.get_theme_font("font")
		for line in label.text.split("\n"):
			var width := font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x
			check(width <= label.size.x + 1, "clipped %s, %.0f available %.0f" % [line, width, label.size.x])

func check_travel(game: Node) -> void:
	var population = game.population
	var camera: Camera3D = game.environment.stable_camera()
	var width := root.get_visible_rect().size.x
	var settings = game.main.settings
	var crossing: float = settings.belt_length / settings.belt_speed
	population.spawn_delay = 0.0
	population.advance(0.0)
	check(population.active.size() == 1, "natural arrival")
	var animal: Node3D = population.active[0]
	check(absf(camera.unproject_position(animal.position).x) < 0.01, "live arrival at left edge")
	population.spawn_delay = 999.0
	population.advance(crossing * 0.5)
	check(absf(camera.unproject_position(animal.position).x - width * 0.5) < 0.01, "live actor crosses centre")
	population.advance(crossing * 0.5 - 0.001)
	check(animal in population.active and absf(camera.unproject_position(animal.position).x - width) < 0.3,
		"live actor reaches right edge before expiry")
	population.advance(0.002)
	check(population.active.is_empty() and game.main.escaped_count == 1, "expiry after 4.5 active seconds")

func run() -> void:
	change_scene_to_file("res://scenes/main/Main.tscn")
	await scene_changed
	var game = current_scene.assembly
	await physics_frame
	await physics_frame
	game.set_physics_process(false)
	game.review.dispatch(&"review_radius")
	game.review.show_result({"hits":[1], "kills":[1,2,3], "late":false, "boosted":true})
	var settings = game.main.settings
	check(settings.belt_length == 13.5 and settings.belt_width == 12 and settings.belt_speed == 3, "live dimensions and speed")
	print("Launch ", root.get_visible_rect().size, " tuning ", game.monitor.logbook.tuning_id)
	for size_px in [Vector2i(992,620), Vector2i(1278,719), Vector2i(1280,720), Vector2i(1920,1080), Vector2i(844,390),
			Vector2i(390,844), Vector2i(320,568), Vector2i(568,320), Vector2i(640,360), Vector2i(1152,648), Vector2i(992,620)]:
		root.size = size_px
		await settle()
		var screen := root.get_visible_rect()
		var m := measure(game)
		var deck: Rect2 = m.deck
		print(screen.size, " pitch=", -game.environment.stable_camera().rotation_degrees.x,
			" deck=", deck, " rails=", m.rails, " frame=", m.frame, " with_feet=", m.with_feet,
			" HUD=", game.review.flow.panel.get_global_rect(), " controls=", game.review.controls.get_global_rect())
		check(Vector2(size_px) == screen.size and root.get_final_transform().get_scale().is_equal_approx(Vector2.ONE), "native viewport")
		check(m.with_feet.position.y >= 0 and m.with_feet.end.y <= screen.end.y, "full conveyor depth")
		check(absf(deck.position.x) < 0.01 and absf(deck.end.x - screen.end.x) < 0.01, "active path fills width")
		check_overscan(game, screen)
		check_footer(game, m, screen)
		check_animals(game, screen)
		check_aim(game, deck)
		check_edge_input(game, deck)
		await check_picker(game, deck)
		game.review.dispatch(&"review_debug")
		await settle()
		check(game.review.scroll.visible and game.environment.projected_belt_rect().is_equal_approx(deck), "F1 camera invariant")
		check_edge_input(game, deck)
		game.review.dispatch(&"review_debug")
		await settle()
		check(game.environment.projected_belt_rect().is_equal_approx(deck), "restore after F1")
		game.review.tools_button.button_pressed = true
		await settle()
		check(game.review.scroll.visible and game.environment.projected_belt_rect().is_equal_approx(deck), "Review camera invariant")
		game.review.tools_button.button_pressed = false
		await settle()
		check(game.environment.projected_belt_rect().is_equal_approx(deck), "restore after Review")
	check_travel(game)
	print("Framing checks ", checks, " failures ", failed)
	quit(1 if failed else 0)
