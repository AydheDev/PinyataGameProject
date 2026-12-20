extends SceneTree
## Offline archive contract. No trial simulation and no writes to the archive.
const Runner = preload("res://tests/diagnostics/baseline.gd")
const Summary = preload("res://scripts/diagnostics/summary.gd")
const Journal = preload("res://scripts/diagnostics/journal.gd")
const BASE := "res://docs/diagnostics/baseline/"
const HASHES := {
	"runs.zip": "69154fbaac9c82ed3264a2d5d2bbb7b7be5c037b50b6e756576832e1cce30282",
	"runs.csv": "a28eb3a146f6d0dc378c8feb47921dde02ed430d7ebe340d1ff6c548f0d2133c",
	"tuning.json": "3553b7682d89911dd8a01ade018c0fcc34883901ddcf2c8d0772a42ef29c1c16",
	"equivalence.txt": "7153f8094bffd746d61b03f71b2ed233d646394086021eba2da05647099a5e8a"}
const ID := "1434aaeb2688b93e"
var errors := 0

func check(condition: bool, message: String) -> void:
	if not condition:
		errors += 1
		push_error(message)

func includes(expected: Variant, actual: Variant) -> bool:
	if expected is Dictionary:
		if not actual is Dictionary:
			return false
		for key in expected:
			if not actual.has(key) or not includes(expected[key], actual[key]):
				return false
		return true
	if expected is Array:
		if not actual is Array or expected.size() != actual.size():
			return false
		for i in expected.size():
			if not includes(expected[i], actual[i]):
				return false
		return true
	if expected is float or expected is int:
		return absf(expected - float(actual)) < 1e-9
	return expected == actual

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	for name in HASHES:
		check(FileAccess.get_sha256(BASE + name) == HASHES[name], "Reference file changed: " + name)
	if errors:
		quit(1)
		return
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(BASE + "tuning.json").trim_prefix("\ufeff"))[ID]
	var scene := Runner.Main.instantiate()
	scene.playtest = {"preset": "reference", "disabled": true}
	root.add_child(scene)
	var game = scene.assembly
	var settings: Dictionary = Journal.snapshot(scene.settings)
	settings.spawn_interval = game.survival._base_interval
	var restored := {"game": settings, "survival": Journal.snapshot(game.survival.rules),
		"combat": Journal.snapshot(game.bat.combat)}
	check(includes(saved, JSON.parse_string(JSON.stringify(restored, "", true, true))), "Archived tuning fields")
	check(game.population.encounter_preset == &"reference" and game.survival.rules.progression.legacy_curve, "Preset restoration")
	root.remove_child(scene)
	scene.queue_free()
	var csv := FileAccess.open(BASE + "runs.csv", FileAccess.READ)
	var by_id := {}
	csv.get_csv_line()
	while csv.get_position() < csv.get_length():
		var fields := csv.get_csv_line()
		if fields.size() > 1:
			by_id[fields[0]] = fields
	var zip := ZIPReader.new()
	check(zip.open(BASE + "runs.zip") == OK, "Archive open")
	var seen := {}
	var kills := 0
	var entry := 0
	var escapes := 0
	for path in zip.get_files():
		var summary := Summary.new()
		for line in zip.read_file(path).get_string_from_utf8().split("\n", false):
			summary.consume(line)
		var r := summary.report()
		if r.is_empty():
			check(false, path)
			continue
		var h: Dictionary = summary.header
		check(h.source == "scripted" and h.protocol == Runner.PROTOCOL and h.physics_hz == 60 and h.limit_s == 600, "Protocol " + path)
		check(h.tuning_id == ID and h.build == "M03.2-730f97b9b034a3d2" and includes(saved, h.tuning), "Snapshot " + path)
		var key := "%s/%s/%d" % [h.policy, h.perks, h.seed]
		check(not seen.has(key) and int(h.seed) in Runner.SEEDS and h.policy in Runner.POLICIES and h.perks in Runner.PATHS, key)
		seen[key] = true
		var c: PackedStringArray = by_id.get(h.id, PackedStringArray())
		check(c.size() == 37 and c[1] == h.build and c[2] == ID and int(c[3]) == h.seed and c[4] == h.policy and c[5] == h.perks
			and c[6] == r.end.reason and r.end.reason == "depletion" and absf(float(c[7]) - r.end.t) < 0.0001
			and int(c[9]) == r.end.xp and int(c[22]) == r.total.kills and int(c[24]) == r.total.belt[0], "CSV " + path)
		by_id.erase(h.id)
		kills += r.total.kills
		entry += r.total.belt[0]
		escapes += r.total.escapes
	zip.close()
	check(by_id.is_empty() and seen.size() == 24 and kills == 8611 and entry == 8392 and escapes == 0, "Full archive")
	print("Archive hashes=4 runs=", seen.size(), " entry=", entry, " kills=", kills, " escapes=", escapes, " failures=", errors)
	quit(1 if errors else 0)
