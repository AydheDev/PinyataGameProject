extends SceneTree

const Bat = preload("res://scenes/player/Bat.tscn")
const Population = preload("res://scenes/entities/Population.tscn")
const Hit = preload("res://scripts/entities/hit.gd")

class Host extends Node3D:
	signal impact(id: int, center: Vector2)
	signal spawned(id: int)
	signal damaged(id: int, amount: float)
	signal destroyed(id: int, kind: StringName, center: Vector2, excess: float)
	signal escaped(id: int, hp: float)
	# This isolated fixture exercises the original 18 m belt and base HP values.
	var settings = preload("res://scripts/core/settings.gd").new()
	var radius_visible := false

var host := Host.new()
var bat = Bat.instantiate()
var population = Population.instantiate()
var failures := 0
var contacts: Array[Vector2] = []
var hits := []
var destroyed := []
var escaped := []
var births := []

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)

func run() -> void:
	root.size = Vector2i(1280,720)
	root.add_child(host)
	host.add_child(bat)
	host.add_child(population)
	population.spawn_seed = 417
	bat.setup(host)
	population.setup(host)
	host.impact.connect(on_contact)
	population.hit_resolved.connect(func(id, swing, before, applied, useful): hits.append([id, swing, before, applied, useful]))
	host.spawned.connect(func(id): births.append(id))
	host.destroyed.connect(func(id, _kind, _center, excess): destroyed.append([id, excess]))
	host.escaped.connect(func(id, hp): escaped.append([id, hp]))
	await check_input_contract()
	check_bat()
	check_hits()
	await check_density()
	await check_normal_run()
	print("Combat checks: %d failures" % failures)
	host.queue_free()
	await process_frame
	quit(1 if failures else 0)

func check_input_contract() -> void:
	var foundation = preload("res://scenes/main/Main.tscn").instantiate()
	root.add_child(foundation)
	var environment = preload("res://scenes/environment/Environment.tscn").instantiate()
	foundation.add_child(environment)
	environment.setup(foundation)
	# Stand in for the assembly's two input connections.
	foundation.aim_requested.connect(func(pixel): bat.set_target(foundation.project_to_belt(environment.stable_camera(), pixel)))
	foundation.radius_changed.connect(bat.set_radius_visible)
	var cursor := Vector2(2, 2)
	var mouse := InputEventMouseMotion.new()
	mouse.position = environment.stable_camera().unproject_position(Vector3(cursor.x, 0, cursor.y))
	root.push_input(mouse, true)
	check(bat.target.distance_to(cursor) < 0.001, "projected mouse")
	var touch := InputEventScreenTouch.new()
	touch.position = mouse.position
	touch.pressed = true
	root.push_input(touch, true)
	var drag := InputEventScreenDrag.new()
	drag.position = environment.stable_camera().unproject_position(Vector3(-2, 0, 1))
	root.push_input(drag, true)
	check(bat.target.distance_to(Vector2(-2, 1)) < 0.001, "projected touch drag")
	touch.pressed = false
	root.push_input(touch, true)
	var key := InputEventKey.new()
	key.keycode = KEY_H
	key.pressed = true
	root.push_input(key, true)
	check(bat.get_node("Radius").visible, "H through Review")
	key.pressed = false
	root.push_input(key, true)
	bat.set_target(Vector2.ZERO)
	foundation.queue_free()
	await process_frame

func on_contact(id: int, center: Vector2) -> void:
	var marker: Vector3 = bat.get_node("Grip/Contact").global_position
	check(center == Vector2(marker.x, marker.z) and id == contacts.size()+1, "contact marker/id")
	contacts.append(center)

func check_bat() -> void:
	var interval: float = host.settings.swing_interval
	check(is_equal_approx(0.65 / interval, 1.15), "base attack frequency")
	var marker: Node3D = bat.get_node("Grip/Contact")
	var heights := []
	for phase in [0.0, 0.04, 0.12, 0.73, 0.82, 0.91, 1.0]:
		bat._pose(phase)
		heights.append(marker.global_position.y)
	check(heights[0] == heights[1] and heights[2] > heights[0] and heights[2] < heights[0] + 0.25, "hold and short rebound")
	check(heights[3] > heights[4] and heights[4] > heights[5] and heights[5] > heights[6]
		and heights[5] - heights[6] > heights[3] - heights[4] and is_equal_approx(heights[6], heights[0]), "accelerating smash")
	for tick in 390:
		bat.advance(1.0/60)
		check(contacts.size() == floori((tick+1)/60.0/interval), "idle contact tick")
	check(is_equal_approx(bat.snapshot().next_impact_s, 12 * interval - 6.5), "clock remainder")
	bat.set_target(Vector2(100, -100))
	var state: Dictionary = bat.snapshot()
	var prediction: Dictionary = bat.predict(state, state.target, 0.12)
	check(state.position == Vector2.ZERO and state.target == Vector2(6,-9), "snapshot and bounds")
	bat.advance(1.0/60)
	var first: Vector2 = bat.snapshot().position
	check(first.length() > 0 and first.length() < 0.5, "no teleport")
	bat.advance(0.12 - 1.0/60)
	check(bat.snapshot().position.is_equal_approx(prediction.position), "forecast motion")
	bat.set_target(-state.target)
	var velocity: Vector2 = bat.velocity
	bat.advance(0.001)
	check(bat.velocity.dot(velocity) > 0, "inertia on reversal")
	bat.advance(2.0)
	check(contacts.size() == 15, "multi-period advance")
	bat.set_radius_visible(true)
	check(bat.get_node("Radius").visible and is_equal_approx(bat.get_node("Radius").scale.x, 2.15), "radius guide")

func check_hits() -> void:
	var s = host.settings
	for i in 5:
		check(is_equal_approx(Hit.applied_at(s, 2.15*i/4.0), 3*(1-i*0.2)), "falloff %d" % i)
	var turtle = population.spawn_at(&"turtle", Vector2(-4,0))
	population.spawn_at(&"bird", Vector2(-1.85,0))
	var donkey = population.spawn_at(&"donkey", Vector2(4,0))
	population.resolve_impact(1, Vector2(-4,0))
	population.resolve_impact(1, Vector2(-4,0))
	check(turtle.remaining_hp == 3 and donkey.remaining_hp == 4 and hits.size() == 2, "group, duplicate and miss")
	check(destroyed.size() == 1 and is_equal_approx(destroyed[0][1], 0.1), "bird excess")
	check(is_equal_approx(turtle.get_node("Visual").paper.get_shader_parameter("damage"), 0.5), "per-target damage")
	s.power = 4
	check(turtle.max_hp == 6 and turtle.remaining_hp == 3, "live HP preserved")
	var strong = population.spawn_at(&"turtle", Vector2(-4,0))
	check(strong.max_hp == 12, "birth scaling")
	for step in range(1, 41):
		s.power = step * 0.25
		var edge = population.spawn_at(&"bird", Vector2(2.15, -5))
		var miss = population.spawn_at(&"bird", Vector2(2.150001, -5))
		var count := hits.size()
		population.resolve_impact(1+step, Vector2(0, -5))
		check(edge.remaining_hp == 0 and miss.remaining_hp == miss.max_hp and hits.size() == count+1, "edge power %s" % s.power)
	s.power = 1
	population.spawn_delay = 1000
	var leaving = population.spawn_at(&"bird", Vector2(0,9))
	population.advance(0)
	check(not leaving.is_queued_for_deletion(), "exit equality")
	population.advance(0.01)
	check(leaving.is_queued_for_deletion() and escaped.size() == 1, "escape signal")
	population.advance(12)
	check(population.active.is_empty(), "drained population")

func check_density() -> void:
	await process_frame
	host.settings.spawn_interval = 0.1
	population.spawn_delay = 0
	var initial := births.size()
	var peak := 0
	var min_x := INF
	var max_x := -INF
	var clustered := false
	var previous := Vector2(100,100)
	var last_id := -1
	var bounded := true
	for tick in 1800:
		population.advance(1.0/60)
		peak = maxi(peak, population.active.size())
		for animal in population.active:
			var p: Vector2 = animal.point()
			bounded = bounded and p.is_finite() and absf(p.x) <= 6 and p.y <= 9
			if animal.id > last_id and p.y < -8:
				clustered = clustered or absf(p.x-previous.x) < 0.8
				previous = p
				min_x = minf(min_x,p.x)
				max_x = maxf(max_x,p.x)
				last_id = animal.id
		if tick % 60 == 0:
			await process_frame
	var rows: Array[Dictionary] = population.snapshot()
	rows[0].remaining_hp = -99
	check(population.snapshot()[0].remaining_hp > 0, "detached snapshot")
	check(bounded and clustered and min_x < -4 and max_x > 4, "finite clustered free-width transport")
	check(peak > 40 and peak < 110 and births.size()-initial > 250 and births.size()-initial < 350, "density and pacing")
	check(population.active.size() == births.size()-escaped.size()-destroyed.size(), "terminal accounting")
	population.spawn_delay = 1000
	for tick in 600:
		population.advance(1.0/60)
	await process_frame
	check(population.get_child_count() == 0, "scene cleanup")
	print("Density: %d births in 30 simulation seconds; peak %d; %d nodes after drain" % [births.size()-initial, peak, population.get_child_count()])

func check_normal_run() -> void:
	var player = Bat.instantiate()
	var belt = Population.instantiate()
	var run_host := Host.new()
	root.add_child(run_host)
	run_host.add_child(player)
	run_host.add_child(belt)
	player.setup(run_host)
	belt.spawn_seed = 2026
	belt.setup(run_host)
	run_host.impact.connect(belt.resolve_impact)
	var counts := {"born": 0, "broken": 0, "escaped": 0}
	run_host.spawned.connect(func(_id): counts.born += 1)
	run_host.destroyed.connect(func(_id, _kind, _pt, _excess): counts.broken += 1)
	run_host.escaped.connect(func(_id, _hp): counts.escaped += 1)
	var a = belt.spawn_at(&"bird", Vector2(-2, -4))
	var b = belt.spawn_at(&"turtle", Vector2(-2, -4))
	a.side_speed = 0
	b.side_speed = 0
	belt.advance(1.0/60)
	check(a.point().distance_to(b.point()) > 0.01, "coincident spawns separate")
	for tick in 18000:
		belt.advance(1.0/60)
		player.advance(1.0/60)
		if tick % 60 == 0:
			await process_frame
	check(player.swing_id == 530 and counts.broken > 0 and counts.escaped > 0, "five minute idle combat")
	check(counts.born - counts.broken - counts.escaped == belt.active.size(), "five minute lifecycle")
	check(absf(300.0/(counts.born-2) - run_host.settings.spawn_interval) < 0.05, "default mean interval")
	print("300 simulated seconds: %d swings; %d spawned (includes 2 fixtures), %d destroyed, %d escaped, %d active" % [player.swing_id, counts.born, counts.broken, counts.escaped, belt.active.size()])
	run_host.queue_free()
	await process_frame
