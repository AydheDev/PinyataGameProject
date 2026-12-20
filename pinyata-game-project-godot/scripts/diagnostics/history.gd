extends SceneTree
## Local command-line reader. Only completed runs with valid reconciliation enter reports.
const Journal = preload("res://scripts/diagnostics/journal.gd")
const Summary = preload("res://scripts/diagnostics/summary.gd")
var args := {}
var runs := []
var groups := {}
var snapshots := {}
var seen := {}
var incomplete := 0
var rejected := 0
var width := 30
var source := "manual"

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		args[arg.get_slice("=", 0)] = arg.get_slice("=", 1)
	width = clampi(int(args.get("--bucket", 30)), 1, 3600)
	source = args.get("--source", "manual")
	if source not in ["manual", "scripted"]:
		quit(1)
		return
	if args.has("--archive"):
		var archive := ZIPReader.new()
		if archive.open(args["--archive"]) != OK:
			push_error("Unable to open archive")
			quit(1)
			return
		for path in archive.get_files():
			if path.ends_with(".jsonl"):
				var summary := Summary.new(width)
				for line in archive.read_file(path).get_string_from_utf8().split("\n", false):
					summary.consume(line)
				accept(summary, path)
		archive.close()
	else:
		var directory := Journal.ROOT.path_join(source)
		if args.has("--batch"):
			var batch: String = args["--batch"]
			if source != "scripted" or not batch.is_valid_filename() or batch.contains(".."):
				push_error("Use --source=scripted with a single valid --batch folder name")
				quit(1)
				return
			directory = directory.path_join(batch)
			if not DirAccess.dir_exists_absolute(directory):
				push_error("Batch not found")
				quit(1)
				return
		read_directory(directory)
	print("History ", source, " matched=", runs.size(), " incomplete=", incomplete, " rejected=", rejected)
	var comparisons := []
	for group in groups.values():
		group.mean_observed_s = group.active_s / group.n
		group.mean_xp = group.xp / group.n
		group.mean_first_level_s = Summary.ratio(group.first_level_s, group.leveled)
		group.timed_rate = Summary.ratio(group.timed, group.swings)
		group.useful_dps = Summary.ratio(group.useful, group.active_s)
		group.od_uptime = Summary.ratio(group.od_s, group.active_s)
		group.accuracy = Summary.ratio(group.animal_hits, group.swings)
		comparisons.append(group)
		print("GROUP %s/%s %s %s adjusted=%s limit=%d n=%d mean=%.2fs deaths=%d cutoff=%d 300s=%d/%d 600s=%d/%d" % [
			group.policy, group.perks, group.build, group.tuning_id, group.adjusted, group.limit_s, group.n,
			group.mean_observed_s, group.deaths, group.cutoffs, group.reached_300, group.known_300,
			group.reached_600, group.known_600])
	if args.has("--export"):
		var name: String = args["--export"]
		var root_path := Journal.ROOT.path_join("exports")
		var path := root_path.path_join(name)
		if not name.is_valid_filename() or not name.ends_with(".json") or FileAccess.file_exists(path) or DirAccess.make_dir_recursive_absolute(root_path) != OK:
			push_error("Supply a fresh .json file name for --export")
			quit(1)
			return
		var file := FileAccess.open(path, FileAccess.WRITE)
		var data := {"schema": Journal.VERSION, "source": source, "bucket_s": width, "runs": runs,
			"comparisons": comparisons, "tuning": snapshots, "incomplete": incomplete, "rejected": rejected}
		if file == null or not file.store_string(JSON.stringify(data, "\t", true, true)):
			push_error("Could not export history")
			quit(1)
			return
		file.flush()
		if file.get_error() != OK:
			quit(1)
			return
		file.close()
		print("Exported ", path)
	quit(1 if rejected else 0)

func read_directory(folder: String) -> void:
	var directory := DirAccess.open(folder)
	if directory == null:
		return
	for name in directory.get_files():
		if name.ends_with(".partial"):
			incomplete += 1
		if not name.ends_with(".jsonl"):
			continue
		var file := FileAccess.open(folder.path_join(name), FileAccess.READ)
		if file == null:
			rejected += 1
			continue
		var summary := Summary.new(width)
		while file.get_position() < file.get_length() and not summary.invalid:
			summary.consume(file.get_line())
		file.close()
		accept(summary, name)
	if source == "scripted" and folder == Journal.ROOT.path_join("scripted"):
		for sub in directory.get_directories():
			if not directory.is_link(sub):
				read_directory(folder.path_join(sub))

func accept(summary: RefCounted, path: String) -> void:
	var h: Dictionary = summary.header
	if summary.invalid or h.is_empty():
		rejected += 1
		print("Rejected ", path)
		return
	if h.source != source or not String(h.id).begins_with(args.get("--run", "")):
		return
	for key in ["policy", "perks", "build", "tuning_id", "protocol", "preset"]:
		if args.has("--" + key) and args["--" + key] != h.get(key, "legacy"):
			return
	if args.has("--seed") and int(args["--seed"]) != int(h.seed):
		return
	var run: Dictionary = summary.report()
	if run.is_empty() or seen.has(h.id):
		print("Rejected inconsistent or duplicate run ", path)
		rejected += 1
		return
	var end: Dictionary = run.end
	if args.has("--reason") and args["--reason"] != end.reason:
		return
	seen[h.id] = true
	snapshots[h.tuning_id] = h.tuning
	runs.append(run)
	print("%s %s/%s seed=%d %s %.2fs score=%d xp=%d L%d kills=%d escaped=%d" % [
		h.id, h.policy, h.perks, h.seed, end.reason, end.t, end.score, end.xp, end.level, end.kills, end.escapes])
	if args.has("--detail"):
		print("  Totals ", JSON.stringify(run.total))
		for row in run.buckets:
			print("  t=", row.from_s, " ", JSON.stringify(row))
		print("  Levels ", JSON.stringify(run.levels), " Choices ", JSON.stringify(run.choices))
	var key := JSON.stringify([h.build, h.tuning_id, h.protocol, h.policy, h.perks, h.limit_s, run.adjusted])
	if not groups.has(key):
		groups[key] = {"build": h.build, "tuning_id": h.tuning_id, "protocol": h.protocol,
			"chain_hits": 0, "chain_kills": 0, "chain_useful": 0.0, "combo_candy": 0,
			"limit_s": h.limit_s, "first_level_s": 0.0, "leveled": 0, "timed": 0, "escapes": 0,
			"policy": h.policy, "perks": h.perks, "adjusted": run.adjusted, "n": 0, "deaths": 0,
			"cutoffs": 0, "other_ends": 0, "active_s": 0.0, "xp": 0, "useful": 0.0, "od_s": 0.0,
			"animal_hits": 0, "swings": 0, "reached_300": 0, "reached_600": 0, "known_300": 0, "known_600": 0}
	var group: Dictionary = groups[key]
	group.n += 1
	group.active_s += end.t
	group.xp += int(end.xp)
	if not run.levels.is_empty():
		group.first_level_s += run.levels[0].t
		group.leveled += 1
	var died: bool = end.reason in ["depletion", "theft"]
	group.deaths += int(died)
	group.cutoffs += int(end.reason == "cutoff")
	group.other_ends += int(not died and end.reason != "cutoff")
	for key_name in ["useful", "od_s", "animal_hits", "swings", "timed", "escapes",
			"chain_hits", "chain_kills", "chain_useful", "combo_candy"]:
		group[key_name] += run.total[key_name]
	for target in [300, 600]:
		var reached: bool = end.t + 0.000001 >= target
		group["reached_" + str(target)] += int(reached)
		group["known_" + str(target)] += int(reached or died)
