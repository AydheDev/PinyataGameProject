extends SceneTree
## Main with its real physics, pause, hold, perks, forecasting, audio and FX.
const Main = preload("res://scenes/main/Main.tscn")
const Journal = preload("res://scripts/diagnostics/journal.gd")
const SEEDS := [723, 2026, 5014, 119]
const POLICIES := ["casual", "competent", "expert"]
const PATHS := ["first", "power"]
const PRIORITY := ["smash_core", "quake", "frenzy", "batter", "reach", "rhythm", "yield", "jackpot"]
const PROTOCOL := "main-60-v1"
var args := {}
var failed := false
var folder := ""
var trace := PackedInt64Array()
var auditing := false
var tap_for := -1
var aim_at := 0.0
var policy_step := 0

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		args[arg.get_slice("=", 0)] = arg.get_slice("=", 1)
	run.call_deferred()

func run() -> void:
	if args.get("--preset", "candidate") not in ["candidate", "reference", "systems", "encounters"]:
		push_error("Unknown comparison preset")
		quit(1)
		return
	if Engine.physics_ticks_per_second != 60 or DisplayServer.get_name() != "headless":
		push_error("Use headless Godot with 60 physics ticks/s")
		quit(1)
		return
	var batch: String = args.get("--batch", "batch-" + str(Time.get_unix_time_from_system()).replace(".", "-"))
	if not batch.is_valid_filename() or batch.contains(".."):
		quit(1)
		return
	folder = Journal.ROOT.path_join("scripted").path_join(batch)
	if DirAccess.dir_exists_absolute(folder):
		push_error("Batch already exists. Supply a new --batch name.")
		quit(1)
		return
	print("Batch ", folder, " protocol ", PROTOCOL)
	auditing = args.has("--verify")
	if auditing:
		await verify()
	else:
		var limit := clampi(int(args.get("--seconds", 600)), 1, 600)
		var n := 0
		for policy in POLICIES:
			if args.has("--policy") and args["--policy"] != policy:
				continue
			for path in PATHS:
				if args.has("--perks") and args["--perks"] != path:
					continue
				for seed_value in SEEDS:
					if args.has("--pilot") and seed_value != SEEDS[POLICIES.find(policy)]:
						continue
					if args.has("--seed") and int(args["--seed"]) != seed_value:
						continue
					await trial(policy, path, seed_value, limit, true)
					n += 1
					if failed:
						quit(1)
						return
		failed = n == 0
		print("Runs completed ", n)
	quit(1 if failed else 0)

func verify() -> void:
	var on := 0
	var off := 0
	var ticks := 0
	for i in 6:
		var policy: String = POLICIES[i % 3]
		var path: String = PATHS[i % 2]
		var seed_value: int = SEEDS[i % 4]
		var a := await trial(policy, path, seed_value, 90, i % 2 == 0)
		var b := await trial(policy, path, seed_value, 90, i % 2 != 0)
		var matched: bool = a.trace == b.trace and a.final == b.final and a.ticks == b.ticks
		if not matched:
			failed = true
		on += a.us if i % 2 == 0 else b.us
		off += b.us if i % 2 == 0 else a.us
		ticks += a.ticks
		print("PAIR ", i, " same=", matched, " observations=", a.trace.size(), " ticks=", a.ticks)
	print("OVERHEAD on_us=%d off_us=%d ticks=%d delta_us_per_tick=%.3f delta_pct=%.2f" % [
		on, off, ticks, float(on - off) / maxi(1, ticks), 100.0 * (on - off) / maxi(1, off)])

func _sample_rng(game: Node) -> Array:
	var p = game.population
	var s = game.survival
	return [p.rng.state, p._bonus_rng.state, s._rng.state, s.progression._rng.state]

func _trace_swing(hit: Dictionary, game: Node) -> void:
	var s = game.survival
	var values := [hit.swing_id, hit.contact_s, hit.center, hit.boosted, hit.late,
		hit.useful_damage, hit.excess, s.score, s.progression.xp, s.reserve, s.overdrive, _sample_rng(game)]
	for row in hit.hits:
		values.append([row.id, row.kind, row.position, row.before, row.remaining_hp])
	trace.append(hash(values))

func trial(policy: String, path: String, seed_value: int, limit: int, enabled: bool) -> Dictionary:
	trace = PackedInt64Array()
	tap_for = -1
	aim_at = 0
	policy_step = 0
	paused = false
	var scene := Main.instantiate()
	scene.playtest = {"policy": policy, "perks": path, "seed": seed_value, "limit_s": limit,
		"preset": args.get("--preset", "candidate"),
		"protocol": PROTOCOL, "folder": folder, "disabled": not enabled}
	root.add_child(scene)
	current_scene = scene
	var game = scene.assembly
	if enabled:
		var book = game.monitor.logbook
		print("Identity ", book.id, " ", scene.playtest.preset, " ", book.build, " ", book.tuning_id)
		if args.get("--expect", book.tuning_id) != book.tuning_id or args.get("--expect-build", book.build) != book.build:
			push_error("Unexpected build or tuning. Aborting before simulation.")
			game.monitor.finish("interrupted")
			failed = true
			current_scene = null
			root.remove_child(scene)
			scene.queue_free()
			return {"trace": [], "ticks": 0, "us": 0, "final": {}}
	var s = game.survival
	if auditing:
		game.population.swing_resolved.connect(_trace_swing.bind(game))
		scene.spawned.connect(func(id):
			var item = game.population.active.back()
			trace.append(hash([id, item.kind, item.max_hp, item.point(), s.elapsed_s, _sample_rng(game)])))
	var ticks := 0
	await physics_frame
	var start := Time.get_ticks_usec()
	while not s.game_over and s.elapsed_s + 0.000001 < limit:
		if s.waiting_for_choice():
			var pick := pick_card(s.progression.choices, path)
			if auditing:
				trace.append(hash([s.progression.choices, pick, s.elapsed_s]))
			game.review.picker.selected.emit(pick)
		elif not paused:
			drive(game, policy, seed_value)
		ticks += 1
		if ticks > (limit + 10) * 180:
			push_error("Simulation stalled")
			failed = true
			break
		await physics_frame
	game.monitor.finish("interrupted" if failed else "cutoff")
	var us := Time.get_ticks_usec() - start
	var final: Dictionary = s.hud()
	if auditing:
		trace.append(hash([_sample_rng(game), game.population.snapshot(), game.bat.snapshot()]))
	var reason := "cutoff"
	if enabled:
		if game.monitor.logbook.status != "Saved":
			push_error("Recording failed")
			failed = true
		reason = "death" if final.game_over else "cutoff"
	else:
		reason = "off"
	print("RUN %s %s %d %s active=%.3f xp=%d score=%d level=%d kills=%d escaped=%d wall_ms=%.1f" % [
		policy, path, seed_value, reason, final.elapsed_s, final.xp, final.score,
		final.level, final.animal_kills, final.animal_escapes, us / 1000.0])
	current_scene = null
	root.remove_child(scene)
	scene.queue_free()
	paused = false
	await process_frame
	return {"final": final, "ticks": ticks, "us": us, "trace": trace}

func pick_card(cards: Array, path: String) -> StringName:
	if path == "power":
		for wanted in PRIORITY:
			for card in cards:
				if card.id == wanted:
					return card.id
	return cards[0].id

func drive(game: Node, policy: String, seed_value: int) -> void:
	var bat = game.bat
	var t: float = game.survival.elapsed_s
	var left: float = game.main.settings.swing_interval - bat.elapsed
	if not game.input_locked() and t + 1e-8 >= aim_at:
		var period: float = {"casual": 0.48, "competent": 0.20, "expert": 0.10}[policy]
		aim_at = t + period
		policy_step += 1
		var aim = aim_point(game, policy, left, seed_value)
		if aim != null:
			var pixel: Vector2 = game.environment.stable_camera().unproject_position(Vector3(aim.x, 0, aim.y))
			game.main.aim_requested.emit(pixel)
	var id: int = bat.swing_id + 1
	var pattern: int = (id + seed_value) % 10
	if policy == "competent" and bat.late_open and (bat.swing_id + seed_value) % 10 == 7 and tap_for != bat.swing_id:
		if bat.contact_age >= 0.045:
			tap(game, bat.swing_id)
		return
	if game.input_locked() or tap_for == id or bat.late_open:
		return
	if policy == "casual" and pattern in [0, 4, 8] and left <= (0.17 if pattern == 8 else 0.095):
		tap(game, id)
	elif policy == "competent" and pattern < 7 and left <= 0.085:
		tap(game, id)
	elif policy == "expert" and left <= 0.055:
		tap(game, id)

func tap(game: Node, id: int) -> void:
	tap_for = id
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	game.forward_primary(event, false)
	event.pressed = false
	game.forward_primary(event, false)

func aim_point(game: Node, policy: String, left: float, seed_value: int) -> Variant:
	var items: Array = game.population.active
	if items.is_empty():
		return null
	var speed: float = game.main.settings.belt_speed
	var oldest = items.front()
	for item in items:
		if item.position.z > oldest.position.z:
			oldest = item
	if policy == "casual":
		var phase := seed_value * 0.1 + policy_step * 2.4
		return oldest.point() + Vector2(1.15 * sin(phase), 0.8 * cos(phase))
	if policy == "competent":
		return oldest.point() + Vector2(0.45 * sin(seed_value + policy_step), speed * minf(0.32, left))
	var best := -INF
	var point := Vector2.ZERO
	var radius: float = game.main.settings.impact_radius * game.survival.effective_stats().radius * game.bat.combat.boosted_radius
	for item in items:
		var at: Vector2 = item.point()
		var weight: float = at.y * 0.15
		for other in items:
			var distance: float = at.distance_to(other.point())
			if distance <= radius:
				weight += (1.6 if other.kind == &"positive" else 1.0) * (1 - 0.55 * distance / radius)
		if weight > best:
			best = weight
			point = at
	return point + Vector2(0, speed * minf(0.3, left))
