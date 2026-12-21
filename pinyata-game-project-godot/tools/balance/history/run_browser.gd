extends Control

const Adapter = preload("res://tools/balance/history/run_history_adapter.gd")
const Analysis = preload("res://tools/balance/history/run_analysis.gd")

@export_dir var history_root := Adapter.DEFAULT_ROOT
## Optional preserved archives. Normal refresh also discovers ZIPs in exports/.
@export var archives: PackedStringArray
@onready var _runs_tree: Tree = %Runs
@onready var _status: Label = %Status
@onready var _source: OptionButton = %Source
@onready var _selection: OptionButton = %Selection
@onready var _cohort: OptionButton = %Cohort
@onready var _details: TabContainer = %Details
@onready var _metric: OptionButton = %Metric
@onready var _filters: Array[LineEdit] = [%Result, %FromDate, %ToDate, %Build, %Tuning, %Seed]

var _adapter := Adapter.new()
var _thread: Thread
var _discovered := []
var _filtered := []
var _issues := []
var _duplicates := 0
var _cohorts := []
var _compared := []
var _sorts := {}
var _rebuilding := false
var _filter_error := ""
var _status_message := ""

func _ready() -> void:
	set_process(false)
	for label in ["Manual runs", "Scripted runs", "Both sources (separate groups)"]:
		_source.add_item(label)
	_source.select(0)
	_details.set_tab_title(%FileIssues.get_index(), "File issues")
	_source.accessibility_name = "Run source"
	_selection.add_item("Selected runs")
	_selection.add_item("All filtered runs")
	_selection.select(1)
	_selection.accessibility_name = "Comparison scope"
	_cohort.accessibility_name = "Compatible comparison group"
	_metric.accessibility_name = "Timeline or duration metric"
	for key in Analysis.BUCKET_METRICS:
		_metric.add_item(Analysis.BUCKET_METRICS[key])
		_metric.set_item_metadata(_metric.item_count - 1, key)
	_metric.add_item("Observed duration by run")
	_metric.set_item_metadata(_metric.item_count - 1, "duration")
	_metric.select(0)
	_source.item_selected.connect(func(_index): _apply_filters())
	for field in _filters:
		field.text_changed.connect(func(_text): _apply_filters())
	_selection.item_selected.connect(func(_index): _compare())
	%IncludeExits.toggled.connect(func(_on): _compare())
	_cohort.item_selected.connect(func(_index): _show_group())
	_metric.item_selected.connect(func(_index): _show_chart())
	_runs_tree.multi_selected.connect(func(_item, _column, _selected):
		if not _rebuilding:
			_compare())
	%Refresh.pressed.connect(refresh)
	%Export.pressed.connect(_export_results)
	for tree in [_runs_tree, %Summary, %Cards, %Animals, %Progression, %Buckets, %FileIssues, %Synergies]:
		_sorts[tree] = {"column": 0, "descending": tree == _runs_tree, "rows": [], "titles": []}
		tree.column_title_clicked.connect(func(column, button): _sort(tree, column, button))
	_refresh_status()
	refresh()

func refresh() -> void:
	if _thread != null:
		return
	_status_message = ""
	_status.text = "Loading local run history…"
	%Refresh.disabled = true
	%Export.disabled = true
	_thread = Thread.new()
	if _thread.start(_adapter.scan.bind(history_root, archives.duplicate())) != OK:
		_thread = null
		_status_message = "Could not start the local history scan."
		%Refresh.disabled = false
		_compare()
		return
	set_process(true)

func _process(_delta: float) -> void:
	if _thread == null or _thread.is_alive():
		return
	var result: Dictionary = _thread.wait_to_finish()
	_thread = null
	set_process(false)
	_discovered = result.runs
	_issues = result.issues
	_duplicates = result.duplicates
	%Refresh.disabled = false
	var rows := []
	for issue in _issues:
		rows.append({"cells": [issue.status, issue.path]})
	_table(%FileIssues, ["Status", "Local file"], rows)
	_apply_filters()

func _exit_tree() -> void:
	if _thread != null and _thread.is_started():
		_thread.wait_to_finish()
		_thread = null

func _apply_filters() -> void:
	var query := {
		"source": ["manual", "scripted", ""][_source.selected],
		"result": %Result.text.strip_edges(), "from": %FromDate.text.strip_edges(), "to": %ToDate.text.strip_edges(),
		"build": %Build.text.strip_edges(), "tuning_id": %Tuning.text.strip_edges(), "seed": %Seed.text.strip_edges()
	}
	_filter_error = ""
	if (not query.from.is_empty() and not Adapter.valid_date(query.from)) or (not query.to.is_empty() and not Adapter.valid_date(query.to)):
		_filter_error = "Use YYYY-MM-DD for UTC dates."
	elif not query.from.is_empty() and not query.to.is_empty() and query.from > query.to:
		_filter_error = "The start date must be on or before the end date."
	elif not query.seed.is_empty() and not query.seed.is_valid_int():
		_filter_error = "Enter an integer seed."
	if not query.seed.is_empty() and query.seed.is_valid_int():
		query.seed = str(int(query.seed))
	var selected := _selected_ids()
	_filtered = Adapter.filter_runs(_discovered, query) if _filter_error.is_empty() else []
	var rows := []
	for run in _filtered:
		rows.append({"id": run.id, "cells": [run.date if not run.date.is_empty() else null, run.source,
			run.end.reason, run.end.t, run.end.score, run.end.xp, run.end.level, run.build, run.tuning_id, run.get("seed"), run.id]})
	_table(_runs_tree, ["UTC date", "Source", "Result", "Active s", "Score", "XP", "Lv", "Build", "Tuning", "Seed", "Run ID"], rows, selected)
	_compare()

func _selected_ids() -> Dictionary:
	var selected := {}
	var item := _runs_tree.get_next_selected(null)
	while item != null:
		selected[item.get_metadata(0)] = true
		item = _runs_tree.get_next_selected(item)
	return selected

func _scope() -> Array:
	if _selection.selected == 1:
		return _filtered
	var selected := _selected_ids()
	return _filtered.filter(func(run): return selected.has(run.id))

func _compare() -> void:
	var scope := _scope()
	# An explicitly selected single row remains inspectable even if it was a quit.
	var inspect_one := _selection.selected == 0 and scope.size() == 1
	_cohorts = Analysis.cohorts(scope, %IncludeExits.button_pressed or inspect_one)
	var prior: Variant = _cohort.get_item_metadata(_cohort.selected) if _cohort.selected >= 0 else ""
	_cohort.clear()
	var index := 0
	for group in _cohorts:
		var meta: Dictionary = group.meta
		var key := JSON.stringify(meta, "", true)
		_cohort.add_item("%d · %s · %s · %s · %s / %s · n=%d" % [
			_cohort.item_count + 1, meta.source, meta.build, meta.tuning_id, _display(meta.preset),
			_display(meta.policy), group.runs.size()])
		var position := _cohort.item_count - 1
		_cohort.set_item_metadata(position, key)
		_cohort.set_item_tooltip(position, JSON.stringify(meta, "  "))
		if key == prior:
			index = position
	if _cohort.item_count:
		_cohort.select(index)
	_cohort.disabled = _cohorts.size() <= 1
	_refresh_status()
	_show_group()

func _refresh_status() -> void:
	if _thread != null:
		_status.text = "Loading local run history…"
		return
	var matched := "%d filtered / %d runs · %d compatible groups · %d duplicates · %d file issues" % [
		_filtered.size(), _discovered.size(), _cohorts.size(), _duplicates, _issues.size()]
	if not _filter_error.is_empty():
		matched = _filter_error + " " + matched
	elif _discovered.is_empty():
		matched = "No readable completed runs. Refresh after recording or exporting a run. " + matched
	elif _filtered.is_empty():
		matched = "No runs match these filters. " + matched
	elif _scope().is_empty():
		matched = "Select runs with Ctrl or Shift, or choose All filtered runs. " + matched
	elif _cohorts.is_empty():
		matched = "Only quits and restarts matched. Enable their inclusion or inspect one run. " + matched
	else:
		matched += " · — means no usable observation"
	if not _status_message.is_empty():
		matched += "\n" + _status_message
	_status.text = matched

func _show_group() -> void:
	_compared = _cohorts[_cohort.selected].runs if _cohort.selected >= 0 and _cohort.selected < _cohorts.size() else []
	%Export.disabled = _cohorts.is_empty() or _thread != null
	var rows := []
	if not _compared.is_empty():
		var metrics := Analysis.metrics(_compared)
		for key in Analysis.METRICS:
			var value: Dictionary = metrics[key]
			rows.append({"cells": [Analysis.METRICS[key][0], value.value, value.n, _denominator(_compared, key)], "percent": [1] if key in Analysis.RATES else []})
		for outcome in ["depletion", "theft", "cutoff", "quit", "restart"]:
			var count := _compared.filter(func(run): return run.end.reason == outcome).size()
			rows.append({"cells": ["Ended by " + outcome, count, _compared.size(), null]})
	_table(%Summary, ["Metric", "Per-run mean / count", "Contributing runs", "Recorded denominator"], rows)
	var cards := Analysis.cards(_compared)
	rows = []
	for card in cards.rows:
		rows.append({"cells": [card.id, card.offered, cards.offers, card.offer_rate, card.picked,
			card.paired, card.settled, card.pick_rate, card.mean_rank, cards.ranks], "percent": [3, 7]})
	_table(%Cards, ["Card", "Offered", "Known offers", "Offer rate", "All picks", "Paired picks",
		"Settled appearances", "Pick rate", "Mean final rank", "Rank snapshots"], rows)
	rows = []
	for animal in Analysis.animals(_compared):
		rows.append({"cells": [animal.kind, animal.spawns.value, animal.kills.value, animal.escapes.value,
			animal.spawns.n, animal.kills.n, animal.escapes.n]})
	_table(%Animals, ["Recorded kind", "Mean spawns", "Mean kills", "Mean escapes", "Spawn n", "Kill n", "Escape n"], rows)
	var links := Analysis.links(_compared)
	rows = [{"cells": ["Any link observation", links.known, _compared.size()]}] if not _compared.is_empty() else []
	for link in links.links:
		rows.append({"cells": [link, links.links[link], links.known]})
	_table(%Synergies, ["Recorded active link", "Runs with observation", "Runs with link data"], rows)
	_show_events()
	_show_chart()

func _denominator(runs: Array, key: String) -> Variant:
	var field := ""
	match key:
		"timed_rate", "accuracy": field = "swings"
		"useful_dps", "od_rate": field = "seconds"
		"lead": field = "lead_n"
		"kill_pos": field = "kill_position_n"
	if field.is_empty():
		return null
	var count := 0.0
	for run in runs:
		var sample = run.get("evidence", {}).get(field) if key in ["lead", "kill_pos"] else run.total.get(field)
		if Analysis.numeric(sample):
			count += sample
	return count if count > 0 else null

func _show_events() -> void:
	var rows := []
	var settings: TextEdit = %Settings
	if _compared.is_empty():
		settings.text = "Select one or more runs to inspect recorded settings."
	else:
		var records := {}
		for run in _compared:
			var tuning: Dictionary = run.settings
			var key := JSON.stringify(tuning, "", true, true)
			if not records.has(key):
				records[key] = {"tuning_id": run.tuning_id, "runs": [], "settings": tuning if not tuning.is_empty() else "Not recorded"}
			records[key].runs.append(run.id)
		settings.text = JSON.stringify(records.values(), "  ", true, true)
	if _compared.size() == 1:
		var run: Dictionary = _compared[0]
		for key in ["levels", "offers", "choices", "drives", "bonuses"]:
			var events = run.get(key)
			if events is Array:
				for event in events:
					if event is Dictionary:
						rows.append({"cells": [event.get("t"), event.get("event", key), JSON.stringify(event, "", true)]})
		rows.append({"cells": [run.end.t, "End state", JSON.stringify(run.end, "", true)]})
		rows.append({"cells": [run.end.t, "Pauses and holds (wall seconds)", JSON.stringify(run.get("interruption_wall_s", {}), "", true)]})
	elif _compared.size() > 1:
		rows.append({"cells": [null, "Select one run to inspect offers, picks, links and ranks.", "Group means are in Summary and Cards."]})
	_table(%Progression, ["Active s", "Event", "Recorded values"], rows)

func _show_chart() -> void:
	if _metric.selected < 0:
		return
	var metric: String = _metric.get_selected_metadata()
	var points := []
	var rows := []
	var width := 30
	if not _compared.is_empty():
		width = _compared[0].bucket_s
		if metric == "duration":
			for i in _compared.size():
				var run: Dictionary = _compared[i]
				points.append({"from_s": i+1, "value": run.end.t, "n": 1})
				rows.append({"cells": [i+1, run.end.t, 1, run.end.reason + " · " + run.id]})
		else:
			points = Analysis.time_buckets(_compared, metric)
			for point in points:
				rows.append({"cells": [point.from_s, point.value, point.n, "%d–%d s" % [point.from_s, point.from_s + width]],
					"percent": [1] if metric in Analysis.RATES else []})
	var axis := "Run index · observed active seconds" if metric == "duration" else "Active time (s) · %ds buckets · %s" % [width, _metric.text]
	if metric in Analysis.RATES:
		axis += " (fraction)"
	%Plot.show_series(points, 1.0 if metric == "duration" else float(width), axis, metric != "duration")
	_table(%Buckets, ["Run index" if metric == "duration" else "From active s", _metric.text, "Contributing runs", "Coverage"], rows)

func _table(tree: Tree, titles: Array, rows: Array, selected := {}) -> void:
	var state: Dictionary = _sorts[tree]
	state.rows = rows
	state.titles = titles
	tree.columns = titles.size()
	for i in titles.size():
		tree.set_column_title(i, titles[i])
		var width := maxi(68, get_theme_font("font", "Tree").get_string_size(titles[i], HORIZONTAL_ALIGNMENT_LEFT, -1,
			get_theme_font_size("font_size", "Tree")).x + 22)
		if tree == _runs_tree:
			# Reserve space for filterable values, even when the header is short.
			var sample: String = ["2000-00-00", "scripted", "depletion", "3600.00", "1000000",
				"1000000", "100", "M04-123456", "123456789", "1234567890", "2026-12-20T124500"][i]
			width = maxi(width, ceili(tree.get_theme_font("font").get_string_size(sample,
				HORIZONTAL_ALIGNMENT_LEFT, -1, tree.get_theme_font_size("font_size")).x) + 22)
		tree.set_column_custom_minimum_width(i, width)
		tree.set_column_expand(i, i == titles.size() - 1 or tree != _runs_tree)
	_render_table(tree, selected)

func _sort(tree: Tree, column: int, button: int) -> void:
	if button != MOUSE_BUTTON_LEFT:
		return
	var state: Dictionary = _sorts[tree]
	state.descending = not state.descending if state.column == column else false
	state.column = column
	_render_table(tree, _selected_ids() if tree == _runs_tree else {})

func _render_table(tree: Tree, selected: Dictionary) -> void:
	var state: Dictionary = _sorts[tree]
	var rows: Array = state.rows.duplicate()
	var column: int = state.column
	rows.sort_custom(func(a, b):
		var left = a.cells[column]
		var right = b.cells[column]
		if left == null or right == null:
			return right == null and left != null
		if left == right:
			return str(a.get("id", a.cells[0])) < str(b.get("id", b.cells[0]))
		var numeric := Analysis.numeric(left) and Analysis.numeric(right)
		if numeric:
			return left > right if state.descending else left < right
		return str(left).naturalnocasecmp_to(str(right)) * (-1 if state.descending else 1) < 0)
	_rebuilding = true
	tree.clear()
	for i in state.titles.size():
		tree.set_column_title(i, state.titles[i] + (" ↓" if state.descending else " ↑") if i == column else state.titles[i])
	var root := tree.create_item()
	for row in rows:
		var item := tree.create_item(root)
		item.set_metadata(0, row.get("id", ""))
		for i in row.cells.size():
			var value: Variant = row.cells[i]
			var message := _display(value, i in row.get("percent", []))
			item.set_text(i, message)
			item.set_tooltip_text(i, message)
			if selected.has(row.get("id")) and tree == _runs_tree:
				item.select(i)
	_rebuilding = false

static func _display(value: Variant, percentage := false) -> String:
	if value == null:
		return "—"
	if Analysis.numeric(value):
		if not percentage and value == floor(value):
			return str(int(value))
		return "%s%%" % String.num(100.0 * value, 1) if percentage else String.num(value, 2)
	return str(value)

func _export_results() -> void:
	if _cohorts.is_empty():
		return
	var folder := history_root.path_join("exports")
	if DirAccess.make_dir_recursive_absolute(folder) != OK:
		_status_message = "Could not create the export folder."
		_refresh_status()
		return
	var timestamp := Time.get_datetime_string_from_system(true).replace(":", "")
	var path := folder.path_join("run-browser-%s-%d.json" % [timestamp, Time.get_ticks_usec()])
	if FileAccess.file_exists(path):
		_status_message = "Export already exists. Try again for a fresh file name."
		_refresh_status()
		return
	var runs := []
	var groups := []
	var tuning := {}
	for group in _cohorts:
		var ids := []
		for run in group.runs:
			runs.append(run)
			ids.append(run.id)
			tuning[run.tuning_id] = run.settings
		groups.append({"criteria": group.meta, "run_ids": ids, "means": Analysis.metrics(group.runs),
			"cards": Analysis.cards(group.runs), "animals": Analysis.animals(group.runs)})
	var partial := path + ".partial"
	var file := FileAccess.open(partial, FileAccess.WRITE)
	if file != null and file.store_string(JSON.stringify({"schema": Adapter.Journal.VERSION,
		"kind": "run-browser", "bucket_s": Adapter.BUCKET_SECONDS, "runs": runs,
		"comparisons": groups, "tuning": tuning}, "\t", true, true)):
		file.flush()
		var saved := file.get_error() == OK
		file.close()
		_status_message = "Exported " + ProjectSettings.globalize_path(path) if saved and DirAccess.rename_absolute(partial, path) == OK else "Could not finish the export."
	else:
		_status_message = "Could not write the export."
	if file != null and file.is_open():
		file.close()
	_refresh_status()
