extends SceneTree
## Run with --headless --path . --script tests/Soak.gd (300 real seconds).
## Add --fixed-fps 60 for a fast deterministic pass.

var game
var swings := 0
var peak_population := 0
var peak_nodes := 0
var peak_orphans := 0
var bad := false


func _initialize() -> void:
	call_deferred("run")


func _impact(center: Vector3) -> void:
	swings += 1
	if not center.is_finite() or center.distance_to(game._bat.position + Vector3.UP * game._bat.HEIGHT) > 0.001:
		bad = true


func run() -> void:
	seed(20261218)
	game = load("res://Smashing.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	game._bat.impact.connect(_impact)
	var ticks := Engine.physics_ticks_per_second
	var started := Time.get_ticks_msec()
	var previous := 0
	await physics_frame
	for frame in 300 * ticks:
		if frame == 120 * ticks:
			game.spawn_interval = 0.24
		if frame == 220 * ticks:
			game.spawn_interval = 0.60
		if frame % 15 == 0:
			game._bat.target = Vector3(4.3 * sin(frame * 0.013), 0, 5 * cos(frame * 0.006))
		await physics_frame
		if frame % ticks == 0:
			peak_population = maxi(peak_population, game._toys.size())
			peak_nodes = maxi(peak_nodes, get_node_count())
			peak_orphans = maxi(peak_orphans, int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)))
			for toy in game._toys:
				if not toy.position.is_finite() or toy.remaining_hp() <= 0 or absf(toy.position.x) > game.half_width:
					bad = true
		if (frame + 1) % (ticks * 60) == 0:
			var removed: int = game.smashed + game.missed
			if removed <= previous:
				bad = true
			previous = removed
			print("time=%d swings=%d destroyed=%d escaped=%d live=%d nodes=%d" % [
				(frame + 1) / ticks, swings, game.smashed, game.missed, game._toys.size(), get_node_count()])
	var expected := floori(300.0 / game._bat.period)
	bad = bad or absi(swings - expected) > 1 or game.smashed < 1 or game.missed < 1
	bad = bad or peak_population > 60 or peak_nodes > 2200 or peak_orphans > 5
	print("Soak %s, wall %.2fs, peaks %d active, %d nodes, %d orphans" % [
		"FAIL" if bad else "PASS", (Time.get_ticks_msec() - started) / 1000.0,
		peak_population, peak_nodes, peak_orphans])
	quit(1 if bad else 0)
