extends RefCounted
## Read-only access to local journals and previously exported reports.
const Journal = preload("res://scripts/diagnostics/journal.gd")
const Summary = preload("res://scripts/diagnostics/summary.gd")
const DEFAULT_ROOT := Journal.ROOT
const BUCKET_SECONDS := 30
const MAX_FILE_BYTES := 64 * 1024 * 1024
const REQUIRED_END := ["t", "wall", "quota", "score", "xp", "level", "swings", "escapes", "kills"]
const NUMERIC_ROWS := {
	"sample": ["dt", "min_quota", "peak_burn", "active", "hp", "density", "drain", "burn",
		"od_s", "quota_area", "quota", "score", "xp"],
	"theft": ["quota_loss", "score_loss"], "credit": ["points", "bonus", "pending", "refill"],
	"resumed": ["duration_wall_s"], "swing": ["id"]
}
var _runs := {}
var _conflicts := {}
var _duplicates := 0
var _issues := []

func scan(root: String = DEFAULT_ROOT, archives: PackedStringArray = []) -> Dictionary:
	_runs.clear()
	_conflicts.clear()
	_issues.clear()
	_duplicates = 0
	for source in ["manual", "scripted"]:
		_scan_folder(root.path_join(source), source == "scripted")
	_scan_folder(root.path_join("exports"), true, true)
	for path in archives:
		_read_zip(path)
	var records := _runs.values()
	records.sort_custom(func(a, b): return a.date > b.date if a.date != b.date else a.id > b.id)
	return {"runs": records, "issues": _issues.duplicate(), "duplicates": _duplicates}

func _scan_folder(folder: String, nested: bool, exports := false) -> void:
	var directory := DirAccess.open(folder)
	if directory == null:
		if DirAccess.dir_exists_absolute(folder):
			_issue(folder, "Unreadable folder")
		return
	var files := directory.get_files()
	files.sort()
	for name in files:
		if directory.is_link(name):
			continue
		var path := folder.path_join(name)
		match name.get_extension().to_lower():
			"partial": _issue(path, "Incomplete recording")
			"jsonl": _read_journal(path)
			"json":
				if exports:
					_read_export(path)
			"zip":
				if exports:
					_read_zip(path)
	if nested:
		for name in directory.get_directories():
			if not directory.is_link(name):
				_scan_folder(folder.path_join(name), true, exports)

func _issue(path: String, status: String) -> void:
	_issues.append({"path": path, "status": status})

func _read_journal(path: String) -> void:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > MAX_FILE_BYTES:
		_issue(path, "Unreadable or oversized journal")
		return
	_reduce(path, func(): return file.get_line(), func(): return file.get_position() < file.get_length())

func _read_zip(path: String) -> void:
	var archive := ZIPReader.new()
	if archive.open(path) != OK:
		_issue(path, "Unreadable ZIP")
		return
	for name in archive.get_files():
		if not name.ends_with(".jsonl"):
			continue
		var bytes := archive.read_file(name)
		var origin := path + " / " + name
		if bytes.size() > MAX_FILE_BYTES:
			_issue(origin, "Oversized archive member")
			continue
		var lines := bytes.get_string_from_utf8().split("\n")
		var cursor := [0]
		var next := func():
			var line := lines[cursor[0]]
			cursor[0] += 1
			return line
		_reduce(origin, next, func(): return cursor[0] < lines.size())
	archive.close()

func _reduce(path: String, next: Callable, more: Callable) -> void:
	var reader := Summary.new(BUCKET_SECONDS)
	var detail := {"lead_sum": 0.0, "lead_n": 0, "kill_position_sum": 0.0, "kill_position_n": 0,
		"synergy_recorded": false}
	var observations := {}
	while more.call():
		var line: String = next.call().strip_edges()
		if line.is_empty():
			continue
		var row = JSON.parse_string(line)
		if not row is Dictionary:
			_issue(path, "Corrupt JSON row")
			return
		if reader.header.is_empty() and row.get("event") == "start" and row.get("schema") != Journal.VERSION:
			_issue(path, "Unsupported schema %s" % str(row.get("schema", "missing")))
			return
		if not _safe_row(row, reader.header.is_empty()):
			_issue(path, "Invalid journal fields")
			return
		reader.consume(line)
		if reader.invalid:
			_issue(path, "Invalid journal sequence")
			return
		if row.event == "swing":
			var start := floori(snappedf(row.t, 0.000001) / BUCKET_SECONDS) * BUCKET_SECONDS
			if not observations.has(start):
				observations[start] = {"lead_sum": 0.0, "lead_n": 0, "kill_position_sum": 0.0, "kill_position_n": 0}
			var bucket: Dictionary = observations[start]
			if _number(row.get("lead_s")):
				detail.lead_sum += row.lead_s
				detail.lead_n += 1
				bucket.lead_sum += row.lead_s
				bucket.lead_n += 1
			for hit in row.hits:
				detail.synergy_recorded = detail.synergy_recorded or hit.has("chain")
				if hit.kill and not hit.get("is_parcel", hit.kind == "positive"):
					detail.kill_position_sum += hit.belt_pct
					detail.kill_position_n += 1
					bucket.kill_position_sum += hit.belt_pct
					bucket.kill_position_n += 1
		detail.synergy_recorded = detail.synergy_recorded or row.has("combo_candy") or row.has("links")
	var report := reader.report()
	if report.is_empty():
		_issue(path, "Empty or incomplete journal" if reader.end.is_empty() else "Totals do not reconcile")
		return
	var evidence := {"lead_ms": Summary.ratio(1000 * detail.lead_sum, detail.lead_n), "lead_n": detail.lead_n,
		"kill_position_pct": Summary.ratio(detail.kill_position_sum, detail.kill_position_n),
		"kill_position_n": detail.kill_position_n, "synergy_recorded": detail.synergy_recorded}
	for bucket in report.buckets:
		var recorded: Dictionary = observations.get(bucket.from_s, {})
		if not recorded.is_empty():
			bucket.lead_ms = Summary.ratio(1000 * recorded.lead_sum, recorded.lead_n)
			bucket.kill_position_pct = Summary.ratio(recorded.kill_position_sum, recorded.kill_position_n)
			bucket.lead_n = recorded.lead_n
			bucket.kill_position_n = recorded.kill_position_n
	_accept(report, reader.header.tuning, BUCKET_SECONDS, path, evidence, 2)

func _read_export(path: String) -> void:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > MAX_FILE_BYTES:
		_issue(path, "Unreadable or oversized export")
		return
	var data = JSON.parse_string(file.get_as_text())
	if not data is Dictionary or not data.get("runs") is Array or not data.get("tuning") is Dictionary:
		_issue(path, "Unrecognized history export")
		return
	if data.get("schema") != Journal.VERSION:
		_issue(path, "Unsupported export schema")
		return
	if not _number(data.get("bucket_s", 30)):
		_issue(path, "Invalid export bucket width")
		return
	for run in data.runs:
		if not run is Dictionary or not _safe_report(run) or not _export_consistent(run):
			_issue(path, "Invalid exported run")
			continue
		var tuning: Variant = run.get("settings", data.tuning.get(run.tuning_id))
		var evidence: Variant = run.get("evidence", {})
		_accept(run, tuning if tuning is Dictionary else {},
			clampi(int(run.get("bucket_s", data.get("bucket_s", 30))) if _number(run.get("bucket_s", data.get("bucket_s", 30))) else 30, 1, 3600),
			path, evidence if evidence is Dictionary else {}, 1)

func _accept(run: Dictionary, settings: Dictionary, width: int, path: String, evidence: Dictionary, priority: int) -> void:
	if not _safe_report(run):
		_issue(path, "Invalid run summary")
		return
	var id: String = run.id
	var previous: Dictionary = _runs.get(id, {})
	if not previous.is_empty():
		_duplicates += 1
		# The reconciled journal takes precedence over derived copies. Equally
		# authoritative copies that disagree on core facts are ambiguous.
		if previous.priority > priority:
			return
		if previous.priority == priority:
			if _signature(run) != _signature(previous):
				_conflicts[id] = priority
				_runs.erase(id)
				_issue(path, "Conflicting duplicate " + id)
			return
	if _conflicts.has(id) and _conflicts[id] >= priority:
		_duplicates += 1
		return
	run = run.duplicate(true)
	run.merge({"settings": settings, "bucket_s": width, "origin_path": path, "priority": priority,
		"schema": Journal.VERSION, "date": date_of(id), "evidence": evidence}, true)
	_runs[id] = run

static func _signature(run: Dictionary) -> Array:
	return [run.source, run.build, run.tuning_id, run.seed, run.end, run.total,
		run.get("levels"), run.get("choices"), run.get("offers")]

static func date_of(id: String) -> String:
	var date := id.left(10)
	return date if valid_date(date) else ""

static func valid_date(value: String) -> bool:
	var parts := value.split("-")
	if value.length() != 10 or parts.size() != 3 or parts[0].length() != 4 or parts[1].length() != 2 or parts[2].length() != 2:
		return false
	for part in parts:
		if not part.is_valid_int() or part.begins_with("+"):
			return false
	var year := int(parts[0])
	var month := int(parts[1])
	var day := int(parts[2])
	if year < 1 or month < 1 or month > 12:
		return false
	var days := [31, 28 + int(year % 4 == 0 and (year % 100 != 0 or year % 400 == 0)), 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
	return day >= 1 and day <= days[month - 1]

static func filter_runs(runs: Array, filters: Dictionary) -> Array:
	return runs.filter(func(run):
		if not filters.get("source", "").is_empty() and run.source != filters.source:
			return false
		for key in ["build", "tuning_id", "seed", "result"]:
			var query: String = filters.get(key, "")
			var value: Variant = run.end.reason if key == "result" else run.get(key)
			var formatted := str(int(value)) if key == "seed" and _number(value) else str(value)
			if not query.is_empty() and formatted.to_lower() != query.to_lower():
				return false
		var after: String = filters.get("from", "")
		var before: String = filters.get("to", "")
		return (after.is_empty() or not run.date.is_empty() and run.date >= after) and (
			before.is_empty() or not run.date.is_empty() and run.date <= before))

static func _number(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(float(value))

static func _numbers(row: Dictionary, keys: Array) -> bool:
	for key in keys:
		if not _number(row.get(key)):
			return false
	return true

static func _safe_row(row: Dictionary, first: bool) -> bool:
	if not row.get("event") is String:
		return false
	if first:
		if not row.get("id") is String or row.id.is_empty() or row.get("source") not in ["manual", "scripted"]:
			return false
		if not row.get("tuning") is Dictionary or not row.tuning.get("survival") is Dictionary:
			return false
		return _numbers(row.tuning.survival, ["capacity", "start_fraction"])
	if not _numbers(row, ["t", "wall"]) or row.t < 0 or row.wall < 0 or not _numbers(row, NUMERIC_ROWS.get(row.event, [])):
		return false
	match row.event:
		"end": return _numbers(row, REQUIRED_END) and row.get("reason") is String
		"sample": return row.dt >= 0
		"spawn", "escape": return row.get("kind") is String
		"resumed": return row.get("reason") is String
		"credit": return _number(row.get("combo_candy", 0))
		"swing":
			if not row.get("hits") is Array or not row.get("timed") is bool or not row.get("late") is bool or not row.get("animal_hit") is bool:
				return false
			for hit in row.hits:
				if not hit is Dictionary or not hit.get("kind") is String or not hit.get("kill") is bool or not _numbers(hit, ["applied", "useful", "overkill", "belt_pct"]):
					return false
	return true

static func _safe_report(run: Dictionary) -> bool:
	return run.get("id") is String and not run.id.is_empty() and run.get("source") in ["manual", "scripted"] and (
		run.get("build") is String and run.get("tuning_id") is String and run.get("end") is Dictionary
		and _numbers(run.end, REQUIRED_END) and run.end.t >= 0 and run.end.get("reason") is String and run.get("total") is Dictionary)

static func _export_consistent(run: Dictionary) -> bool:
	for relation in [["seconds", "t"], ["swings", "swings"], ["kills", "kills"],
			["escapes", "escapes"], ["earned", "xp"]]:
		if run.total.has(relation[0]):
			var value: Variant = run.total[relation[0]]
			if not _number(value) or absf(value - run.end[relation[1]]) > 0.0001:
				return false
	if run.total.has_all(["earned", "score_loss"]):
		if not _number(run.total.score_loss) or run.total.earned - run.total.score_loss != run.end.score:
			return false
	return true
