extends SceneTree
## Isolated fixtures. These runs never enter the matched baseline.
const Journal = preload("res://scripts/diagnostics/journal.gd")
const Summary = preload("res://scripts/diagnostics/summary.gd")
var failures := 0
var checks := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	print("PASS " if ok else "FAIL ", label)
	if not ok:
		failures += 1

func read(logbook: RefCounted) -> Dictionary:
	var summary := Summary.new()
	var file := FileAccess.open(logbook.path + ".jsonl", FileAccess.READ)
	if file == null:
		return {}
	while file.get_position() < file.get_length():
		summary.consume(file.get_line())
	return summary.report()

func run() -> void:
	change_scene_to_file("res://scenes/main/Main.tscn")
	await scene_changed
	var game = current_scene.assembly
	var first = game.monitor.logbook
	check(first.status == "Recording" and game.monitor.source == "scripted", "scripted automatic recording")
	game.review.dispatch(&"review_debug")
	await process_frame
	await process_frame
	check(game.review.debug.text.contains("Recording"), "F1 status")
	current_scene.review_action(&"review_pause")
	var at: float = game.survival.elapsed_s
	for i in 4:
		await physics_frame
	check(paused and game.survival.elapsed_s == at, "pause excludes active time")
	current_scene.review_action(&"review_pause")
	current_scene.review_action(&"review_restart")
	await scene_changed
	var previous := read(first)
	check(previous.get("end", {}).get("reason") == "restart", "readable restart")
	check(previous.get("interruption_wall_s", {}).has("pause"), "pause interval")
	var header: Dictionary = JSON.parse_string(FileAccess.open(first.path + ".jsonl", FileAccess.READ).get_line())
	check(header.tuning.encounters.preset == "staged" and header.tuning.encounters.schedule.tickets == 100,
		"active encounter schedule is fingerprinted")
	check(header.tuning.game.spawn_interval == current_scene.defaults.spawn_interval and header.tuning.survival.preset == 0,
		"unpaced base interval and resolved rules")
	check(header.tuning.hit_stop.single_s == current_scene.assembly.effects.single_hold, "hold timing snapshot")
	check(previous.end.wall > 0 and previous.end.t < 0.2 and previous.interruption_wall_s.pause > 0, "separate clocks")
	game = current_scene.assembly
	var second = game.monitor.logbook
	check(first.id != second.id, "new run ID")
	# A pair killed at ordinary contact and a third target reached only on upgrade.
	var cfg = current_scene.settings
	for x in [-0.5, 0.5, cfg.impact_radius * 1.22]:
		game.population.spawn_at(&"bird", Vector2(x, -cfg.belt_speed * cfg.swing_interval))
	for i in 60:
		await physics_frame
		if game.bat.late_open:
			break
	check(game.bat.late_open, "late window available")
	var tap := InputEventMouseButton.new()
	tap.button_index = MOUSE_BUTTON_LEFT
	tap.pressed = true
	game.forward_primary(tap, false)
	tap.pressed = false
	game.forward_primary(tap, false)
	check(game.population.counters.swings == 1 and game.survival.score == 30, "one settled upgraded group")
	for i in 12:
		game.population.spawn_at(&"turtle", Vector2(0, 10))
	for i in 60:
		await physics_frame
		if game.survival.game_over:
			break
	var terminal := read(second)
	check(terminal.get("end", {}).get("reason") == "theft", "terminal simultaneous theft")
	if not terminal.is_empty():
		check(terminal.end.xp == 30 and terminal.end.score == 0 and terminal.total.score_loss == 30, "XP and score stay distinct")
		check(terminal.total.swings == 1 and terminal.total.late == 1 and terminal.total.kills == 3, "no double counting")
		check(terminal.total.theft > 150 and terminal.total.escapes == 12, "actual quota losses and all exits")
		check(terminal.interruption_wall_s.has("hit_stop"), "hit-stop interruption")
		check(terminal.total.belt == [0, 3, 0] and terminal.end.belt.phases.opening.kills == 3, "contact belt phase")
		check(terminal.total.refill == 30 and is_equal_approx(terminal.total.theft + terminal.total.drain, 180), "quota reconciliation")
	current_scene.review_action(&"review_restart")
	await scene_changed
	var last = current_scene.assembly.monitor.logbook
	for i in 8:
		await physics_frame
	current_scene.queue_free()
	await process_frame
	await process_frame
	check(read(last).get("end", {}).get("reason") == "quit", "quit finalization")
	# A regular file cannot also be a log directory. No permissions are changed.
	var denied := Journal.new()
	denied.start(first.path + ".jsonl", {})
	denied.append({"event": "test"})
	denied.finish({"event": "end"})
	check(denied.status == "Storage unavailable" and not read(first).is_empty(), "failed writes leave earlier history intact")
	var incomplete := Summary.new()
	incomplete.consume(FileAccess.open(last.path + ".jsonl", FileAccess.READ).get_line())
	check(incomplete.report().is_empty(), "unterminated history excluded")
	incomplete.consume('{"event":')
	check(incomplete.invalid, "truncated row rejected")
	var malformed := Summary.new()
	malformed.consume(JSON.stringify(header))
	malformed.consume('{"event":"sample","t":0,"wall":0}')
	check(malformed.invalid, "incomplete sample rejected")
	check_buckets(header)
	print("History checks ", checks, " failures ", failures)
	quit(1 if failures else 0)

func check_buckets(header: Dictionary) -> void:
	# Isolated report fixture with two simultaneous levels and a bonus.
	var s := Summary.new(30)
	s.consume(JSON.stringify(header))
	var row := {"event":"sample", "t":30, "wall":45, "dt":30, "min_quota":120,
		"drain":30,"burn":0,"od_s":0,"peak_burn":0,"quota_area":4050,"quota":120,
		"score":0,"xp":0,"hp":3,"active":1,"density":0.01}
	s.consume(JSON.stringify(row))
	for e in [{"event":"credit","points":500,"refill":180,"bonus":1,"pending":3},
			{"event":"level"},{"event":"level"},{"event":"offer"},{"event":"choice"},
			{"event":"offer"},{"event":"spawn","kind":"future_kind"},{"event":"od_start"}]:
		e.merge({"t":30,"wall":46})
		s.consume(JSON.stringify(e))
	row.merge({"t":31,"wall":48,"dt":1,"drain":0,"burn":45,"od_s":1,"peak_burn":45,
		"quota_area":277.5,"quota":255,"min_quota":255,"xp":500,"score":500}, true)
	s.consume(JSON.stringify(row))
	s.consume(JSON.stringify({"event":"end","t":31,"wall":48,"reason":"quit","quota":255,
		"score":500,"xp":500,"level":3,"ranks":{},"swings":0,"escapes":0,"kills":0,"belt":{}}))
	var data := s.report()
	check(data.buckets.size() == 2 and data.buckets[0].drain == 30 and data.buckets[1].burn == 45, "boundary intervals")
	check(data.total.od_s == 1 and data.total.od_uptime == 1.0 / 31 and data.total.peak_burn == 45, "Overdrive accounting")
	check(data.total.levels == 2 and data.total.offers == 2 and data.total.choices == 1 and data.total.bonus_picks == 1, "earns, visible offers and picks")
	check(data.total.by_kind.future_kind.spawns == 1, "new animal labels")
	check(is_equal_approx(data.total.avg_quota, 4327.5 / 31), "time-weighted reserve")
