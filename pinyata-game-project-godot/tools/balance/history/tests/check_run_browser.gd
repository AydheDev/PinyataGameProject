extends SceneTree

const Adapter = preload("res://tools/balance/history/run_history_adapter.gd")
const Analysis = preload("res://tools/balance/history/run_analysis.gd")
const Browser = preload("res://tools/balance/history/RunBrowser.tscn")
var failures := 0
var checks := 0

func _initialize() -> void:
	run.call_deferred()

func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(label)

func put(path: String, data: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	check(FileAccess.open(path, FileAccess.WRITE).store_string(data), "write test fixture " + path.get_file())

func journal(id: String, source: String, end_reason: String, duration: float, points: int, build := "fixture-build") -> String:
	var rows := [{"event":"start", "schema":1, "id":id, "source":source, "build":build, "engine":"4.8",
		"seed":723, "limit_s":0, "policy":"fixture", "perks":"known", "protocol":"fixture",
		"tuning_id":"fixture-tuning", "tuning":{"survival":{"capacity":100, "start_fraction":1}}}]
	var final_quota := 0.0 if end_reason == "depletion" else 90.0
	rows.append({"event":"spawn", "kind":"bird", "t":1, "wall":1})
	rows.append({"event":"swing", "id":1, "timed":true, "late":false, "animal_hit":true, "t":2, "wall":2,
		"lead_s":0.02, "hits":[{"kind":"bird", "applied":5, "useful":3, "overkill":2, "kill":true, "chain":true, "belt_pct":25}]})
	rows.append({"event":"credit", "points":points, "bonus":0, "pending":1, "refill":0,
		"combo_candy":2, "t":2, "wall":2})
	rows.append({"event":"level", "t":3, "wall":3, "level":2})
	rows.append({"event":"offer", "cards":[{"id":"A", "rank":1}, {"id":"B", "rank":1}], "t":3, "wall":3})
	rows.append({"event":"choice", "id":"A", "links":["Fixture link"], "ranks":{"A":1}, "t":3, "wall":4})
	rows.append({"event":"offer", "cards":[{"id":"A", "rank":2}], "t":4, "wall":5})
	var elapsed := 0.0
	while elapsed < duration:
		var dt := minf(30, duration - elapsed)
		var quota := lerpf(100, final_quota, (elapsed + dt) / duration)
		rows.append({"event":"sample", "t":elapsed+dt, "wall":elapsed+dt+1, "dt":dt,
			"min_quota":quota, "quota":quota, "quota_area":quota*dt, "drain": dt * (100-final_quota) / duration,
			"burn":0, "od_s":0, "peak_burn":0, "score":points, "xp":points, "hp":3, "active":2, "density":0.01})
		elapsed += dt
	rows.append({"event":"end", "t":duration, "wall":duration+1, "reason":end_reason, "quota":final_quota,
		"score":points, "xp":points, "level":2, "ranks":{"A":1}, "kills":1, "escapes":0, "swings":1, "belt":{}})
	return "\n".join(PackedStringArray(rows.map(func(row): return JSON.stringify(row)))) + "\n"

func run() -> void:
	var base := "user://run-browser-fixtures-%d-%d" % [OS.get_process_id(), int(Time.get_unix_time_from_system() * 1000)]
	var a := "2026-12-19T100000-a"
	var b := "2026-12-20T100000-b"
	var first := journal(a, "manual", "depletion", 45, 20)
	var first_path := base.path_join("manual/a.jsonl")
	put(first_path, first)
	put(base.path_join("manual/b.jsonl"), journal(b, "manual", "cutoff", 10, 10))
	put(base.path_join("manual/quit.jsonl"), journal("2026-12-20T100001-q", "manual", "quit", 12, 5))
	put(base.path_join("scripted/batch/one.jsonl"), journal("2026-12-20T100002-s", "scripted", "cutoff", 10, 10))
	put(base.path_join("manual/build.jsonl"), journal("2026-12-20T100003-build", "manual", "cutoff", 10, 10, "other"))
	put(base.path_join("manual/duplicate.jsonl"), first)
	put(base.path_join("manual/partial.partial"), first)
	put(base.path_join("manual/empty.jsonl"), "")
	put(base.path_join("manual/corrupt.jsonl"), first.get_slice("\n", 0) + '\n{"event":"swing","t":0,"wall":0,"id":[]}')
	put(base.path_join("manual/old.jsonl"), '{"event":"start","schema":0}')
	var adapter := Adapter.new()
	var scan := adapter.scan(base)
	check(scan.runs.size() == 5 and scan.duplicates == 1 and scan.issues.size() == 4, "discovery, duplicate, incomplete and unusable logs")
	var manual := Adapter.filter_runs(scan.runs, {"source":"manual", "build":"fixture-build", "seed":"723"})
	check(manual.size() == 3, "source/build/seed filters")
	var dated := Adapter.filter_runs(scan.runs, {"source":"manual", "from":"2026-12-20", "to":"2026-12-20",
		"result":"quit", "tuning_id":"fixture-tuning"})
	check(dated.size() == 1 and dated[0].end.reason == "quit", "UTC date and exact result/tuning filters")
	check(not Adapter.valid_date("2026-02-29") and Adapter.valid_date("2024-02-29") and not Adapter.valid_date("2026-4-03"), "calendar validation")
	var default_groups := Analysis.cohorts(scan.runs, false)
	check(default_groups.size() == 3 and Analysis.cohorts(manual, false)[0].runs.size() == 2, "cohorts split builds and sources and omit early exits")
	check(Analysis.cohorts(manual, true)[0].runs.size() == 3, "can include observed quit")
	var comparable: Array = Analysis.cohorts(manual, false)[0].runs
	var metrics := Analysis.metrics(comparable)
	check(metrics.duration.value == 27.5 and metrics.xp.value == 15 and metrics.first_level.value == 3, "per-run means")
	check(metrics.lead.value == 20 and metrics.kill_pos.value == 25 and metrics.chain_hits.value == 1, "recorded timing, position and synergy")
	var time := Analysis.time_buckets(comparable, "last_xp")
	check(time.size() == 2 and time[0].n == 2 and time[0].value == 15 and time[1].n == 1
		and time[1].from_s == 30 and time[1].value == 20, "bucket averages and contributing counts")
	check(Analysis.time_buckets(comparable, "lead_ms")[0].value == 20
		and Analysis.time_buckets(comparable, "kill_position_pct")[0].value == 25
		and Analysis.time_buckets(comparable, "rank_total")[0].value == 1, "tap lead, kill position and ranks have time series")
	var cards := Analysis.cards(comparable)
	var card: Dictionary = cards.rows.filter(func(row): return row.id == "A")[0]
	check(cards.offers == 4 and card.offer_rate == 1.0 and card.picked == 2 and card.settled == 2
		and card.pick_rate == 1.0, "offer and settled pick rates use distinct denominators")
	var unpicked: Dictionary = cards.rows.filter(func(row): return row.id == "B")[0]
	check(unpicked.pick_rate == 0.0 and is_equal_approx(unpicked.offer_rate, 0.5), "recorded unpicked differs from absent")
	check(Analysis.links(comparable).links["Fixture link"] == 2 and Analysis.animals(comparable)[0].kills.value == 1, "recorded links and animal means")
	# CLI-shaped report without supplemental raw observations.
	var exported: Dictionary = comparable[0].duplicate(true)
	exported.id = "2026-12-18T100000-export"
	exported.erase("evidence")
	put(base.path_join("exports/cli.json"), JSON.stringify({"schema":1, "source":"manual", "bucket_s":30, "tuning":{}, "runs":[exported, comparable[0]]}))
	scan = adapter.scan(base)
	check(scan.runs.size() == 6 and scan.duplicates == 2, "existing CLI export loaded, journal takes precedence")
	var old := Adapter.filter_runs(scan.runs, {"from":"2026-12-18", "to":"2026-12-18"})
	check(Analysis.metrics(old).lead.value == null and Analysis.metrics(old).score.n == 1, "missing data remains unknown")
	var disagree := base.path_join("conflicts")
	put(disagree.path_join("manual/one.jsonl"), first)
	put(disagree.path_join("manual/two.jsonl"), journal(a, "manual", "depletion", 45, 40))
	var collision := Adapter.new().scan(disagree)
	check(collision.runs.is_empty() and collision.issues.size() == 1, "conflicting duplicate journals are excluded")
	await check_ui(base, first_path, first)
	if "--actual" in OS.get_cmdline_user_args():
		var actual := adapter.scan(Adapter.DEFAULT_ROOT, PackedStringArray(["res://docs/diagnostics/baseline/runs.zip"]))
		var local_manual: Array = Adapter.filter_runs(actual.runs, {"source":"manual"})
		print("Local read-only histories: ", local_manual.size(), " manual, ", actual.runs.size() - local_manual.size(),
			" scripted including the preserved archive; ", actual.issues.size(), " file issues; ", actual.duplicates, " duplicate copies")
		check(not actual.runs.is_empty(), "real local data or preserved baseline archive readable")
	print("Run browser checks ", checks, " failures ", failures)
	quit(1 if failures else 0)

func wait_for_scan(browser: Node) -> void:
	# The file thread uses wall time, while fixed-FPS tests advance simulated
	# time faster than the reader can run. Yield both CPU and scene frames.
	var deadline := Time.get_ticks_msec() + 10000
	while browser._thread != null and Time.get_ticks_msec() < deadline:
		OS.delay_msec(8)
		await process_frame

func check_ui(base: String, first_path: String, first: String) -> void:
	var host := Control.new()
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var theme := Theme.new()
	theme.default_font_size = 15
	host.theme = theme
	root.add_child(host)
	var browser := Browser.instantiate()
	browser.history_root = base
	host.add_child(browser)
	await wait_for_scan(browser)
	check(browser._thread == null and browser._filtered.size() == 5,
		"embedded load defaults to manual histories: " + browser._status.text)
	check(browser.get_theme_font_size("font_size") == 15, "parent theme inherited")
	for dimensions in [Vector2i(640, 540), Vector2i(800, 580), Vector2i(1280, 768)]:
		root.size = dimensions
		for i in 4:
			await process_frame
		var tabs: Control = browser.get_node("%Details")
		check(root.get_visible_rect().encloses(tabs.get_global_rect()) and tabs.size.y >= 245, "detail layout fits " + str(dimensions))
	browser._source.select(1)
	browser._apply_filters()
	check(browser._filtered.size() == 1 and browser._filtered[0].source == "scripted", "scripted filter excludes manual records")
	browser._source.select(0)
	browser.get_node("%FromDate").text = "2026-12-19"
	browser._apply_filters()
	check(browser._filtered.size() == 4 and browser._cohorts.size() == 2, "UI filters and all-filtered grouping")
	browser._sort(browser._runs_tree, 4, MOUSE_BUTTON_LEFT)
	var top: TreeItem = browser._runs_tree.get_root().get_first_child()
	if top == null:
		check(false, "expected visible run records")
		host.queue_free()
		return
	check(float(top.get_text(4)) == 5.0, "numeric sort by score")
	check(top.get_text(9) == "723", "displayed seed is a valid integer filter")
	browser.get_node("%Seed").text = top.get_text(9)
	browser._apply_filters()
	check(browser._filtered.size() == 4, "displayed seed filters the run table")
	top = browser._runs_tree.get_root().get_first_child()
	browser._selection.select(0)
	top.select(0)
	browser._compare()
	check(browser._compared.size() == 1 and browser._compared[0].end.reason == "quit", "quit is inspectable by selecting one run")
	browser._export_results()
	var after := Adapter.new().scan(base)
	check(after.runs.size() == 6 and after.duplicates == 3 and FileAccess.get_file_as_string(first_path) == first,
		"export reopens without duplicating or rewriting original journals")
	browser.refresh()
	await wait_for_scan(browser)
	check(browser._thread == null and browser._compared.size() == 1, "refresh retains run selection")
	host.queue_free()
	await process_frame
