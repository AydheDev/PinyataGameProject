extends SceneTree
const Model = preload("res://tools/balance/model/balance_model.gd")
const Progression = preload("res://scripts/systems/progression.gd")
const Store = preload("res://tools/balance/model/balance_store.gd")
const Odds = preload("res://tools/balance/model/offer_odds.gd")
var checks := 0
var failures := 0
var folder := ""

class FailSecond extends Store:
	var writes := 0
	func _replace(stage: String, target: String) -> Error:
		writes += 1
		return ERR_FILE_CANT_WRITE if writes == 2 else super._replace(stage, target)

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)
	return ok

func run() -> void:
	var live := Model.new()
	if check(live.open(), "Main bindings " + live.last_error):
		var live_hashes := live._schema.hashes.duplicate()
		test_main(live)
		var path := fixture()
		if not path.is_empty():
			test_copy(path)
			test_draws(path)
			await runtime(path)
		check(live._store.stale(live_hashes).is_empty(), "live sources unchanged")
	print("Balance model checks ", checks, " failures ", failures)
	quit(1 if failures or checks < 45 else 0)

func test_main(m: Model) -> void:
	var rows := {}
	for row in m.fields():
		rows[row.key] = row
	print("Active fields ", rows.size(), " sources ", m._schema.hashes.size())
	check(m.validate().is_empty(), "valid authored deck " + str(m.validate()))
	check(rows.has("actor.positive.base_hp") and rows.has("synergy.live_wire.first")
		and rows.has("combat.post_seconds") and rows.has("survival.belt_reward_chance")
		and rows.has("progression.tag_limits.damage") and rows.has("perk.quake.multiply.radius"),
		"bound fields and script defaults")
	check(rows["actor.donkey.reward"].source.ends_with("donkey.tres"), "catalogue source")
	check(m.bindings().catalogue.actors.donkey.visual.ends_with(".tscn"), "actual visual binding")
	check(not rows["defaults.belt_length"].editable and rows["defaults.belt_length"].draft > 0,
		"scene-owned geometry")
	check(not m.set_value("defaults.belt_length", 42), "geometry protected")
	check(not m.set_value("perk.quake.id", "changed"), "IDs protected")
	check(not m.set_value("actor.bird.reward", 1.25) and not m.set_value("combat.post_seconds", INF), "numeric guard")
	check(m.set_value("encounters.middle.bird", 1.0) and not m.validate().is_empty(), "bad encounter sum")
	m.revert()
	check(m.changes().is_empty() and m.validate().is_empty(), "reverted " + str(m.validate()))
	check(m.set_value("perk.quake.tags", "area, damage") and not m.set_value("perk.quake.tags", "area, typo"), "tag editing")
	check(m.set_value("synergy.live_wire.second", "reach") and not m.validate().is_empty(), "duplicate synergy members")
	m.revert()
	var data := m.odds()
	if not check(data.ok and data.cards.size() == 8 and data.offer_size == 3, "current pool " + str(data.errors)):
		return
	var smaller := m.after_pick("quake")
	check(smaller.ok and smaller.ranks.quake == 1 and not m.after_pick("quake", smaller.ranks).ok, "queued extra recalculates rank caps")
	check(is_equal_approx(data.cards[0].parcel_chance, data.cards[0].chance * 0.04), "unconditional parcel odds")
	check(is_equal_approx(m.odds({"batter":1}).cards[0].weight / data.cards[0].weight, 0.55), "recurrence")
	check(m.set_value("progression.parents.smash", "player") and m.odds({"batter":1}).stats.damage == 1.0, "draft lineage")
	m.revert()
	var p := m.rank_previews("reach", {"quake":1})
	check(p.size() == 4 and p[2].ok and not p[3].ok and is_equal_approx(p[2].stats.radius, 1.24), "rank and area caps")
	var quake: Dictionary = m.rank_previews("quake")[1]
	check(quake.next_trigger_hit == 3 and quake.stats.damage == 1 and quake.trigger_stats.damage == 2, "trigger preview")
	check(m.odds({"reach":1,"rhythm":1}).stats.link_effect.jumps == 2, "link active")
	check(m.odds({"quake":1,"frenzy":1}, 11).stats.damage == 5, "twelfth contact")
	check(not m.odds({"quake":2}).ok and not m.odds({"reach":3,"quake":1}).ok, "illegal builds")
	check(m.odds({"quake":1}, 2, true).stats.radius > m.odds({"quake":1}, 2).stats.radius, "overdrive profile")
	check(m.xp_curve(4)[3].threshold == 1899 and m.set_value("progression.first_cost", 250)
		and m.xp_curve(2)[1].threshold == 700, "live XP rules and draft carry")
	m.revert()
	check(m.set_value("defaults.power", 4) and m.set_value("actor.donkey.base_hp", 3)
		and m.odds().stats.actors.donkey.hp == 6, "power scales actor previews")
	var paid: Dictionary = m.odds({"yield":1}, 0, true).stats.actors
	check(paid.donkey.reward == roundi(rows["actor.donkey.reward"].current * 1.1 * 1.5)
		and paid.positive.reward == rows["actor.positive.reward"].current, "parcel ignores point buffs")
	m.revert()
	check(m.set_value("perk.reach.limit", 100) and m.set_value("progression.tag_limits.area", 100)
		and m.set_value("progression.repeat_factor", 0.05) and not m.odds({"reach":80}).cards[1].eligible,
		"float32 underflow cannot offer a zero-weight card")
	m.revert()

func write(path: String, content: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(content)
	file.close()

func fixture() -> String:
	folder = "user://fixtures/" + str(Time.get_unix_time_from_system()) + "/"
	if not check(DirAccess.make_dir_recursive_absolute(folder) == OK, "fixture directory"):
		return ""
	var paths := ["configuration/defaults", "configuration/survival", "configuration/combat",
		"configuration/encounter_schedule", "configuration/progression", "catalogue/default",
		"catalogue/bird", "catalogue/donkey", "catalogue/turtle", "catalogue/positive"]
	for name in paths:
		var text := FileAccess.get_file_as_string("res://resources/" + name + ".tres")
		# New resources must not register the shipped file's UID.
		if text.get_slice("\n", 0).contains(" uid="):
			text = text.substr(0, text.find(" uid=")) + text.substr(text.find("]"))
		for other in paths:
			text = text.replace("res://resources/" + other + ".tres", folder + other.get_file() + ".tres")
		if name == "configuration/defaults":
			text += "\n; preserve owner notes\nmax_damage = 3.0 ; base power\n"
		write(folder + name.get_file() + ".tres", text)
	var scene := "[gd_scene format=3]\n[ext_resource type=\"PackedScene\" path=\"res://scenes/main/Main.tscn\" id=\"level\"]\n"
	var bindings := {"defaults":"defaults", "combat":"combat", "encounters":"encounter_schedule", "survival_rules":"survival", "catalogue":"default"}
	for key in bindings:
		scene += '[ext_resource type="Resource" path="%s%s.tres" id="%s"]\n' % [folder, bindings[key], key]
	scene += '[node name="Main" instance=ExtResource("level")]\n'
	for key in bindings:
		scene += '%s = ExtResource("%s")\n' % [key, key]
	write(folder + "Main.tscn", scene)
	return folder + "Main.tscn"

func hashes() -> Dictionary:
	var result := {}
	for file in DirAccess.get_files_at(folder):
		result[file] = FileAccess.get_sha256(folder + file)
	return result

func test_copy(path: String) -> void:
	var m := Model.new()
	var sibling := Model.new()
	if not check(m.open(path) and sibling.open(path), "open fixture " + m.last_error):
		return
	for row in m.fields():
		if row.editable and not row.source.begins_with(folder):
			check(false, "isolated write protection " + row.source)
			return
	var before := hashes()
	var original := m.odds()
	check(m.set_value("encounters.middle.bird", 1.0) and not m.apply() and hashes() == before,
		"invalid draft cannot apply")
	m.revert()
	var edits := {"defaults.max_damage":4.125, "combat.buffer_seconds":0.14,
		"survival.belt_reward_chance":1.0, "actor.donkey.reward":55, "actor.bird.theft":7,
		"progression.first_cost":200, "perk.quake.multiply.damage":2.75,
		"perk.batter.title":"Metal \"Hitter\"", "perk.batter.add.radius":0.05,
		"synergy.live_wire.jumps":3, "synergy.live_wire.first":"batter",
		"perk.rhythm.tags":"speed, candy", "perk.reach.description":"A line\n[resource]\nAn escaped \"quote\"",
		"progression.tag_weights.area":1.25, "progression.tag_limits.candy":4,
		"encounters.late.bird":26, "encounters.late.turtle":29,
		"defaults.candy_count.min":12, "defaults.candy_lifetime.max":2.25}
	for key in edits:
		check(m.set_value(key, edits[key]), key + " " + m.last_error)
	check(m.changes().size() == edits.size() and hashes() == before, "draft isolation")
	check(sibling.odds() == original, "sibling stays live")
	check(m.save_snapshot("Workshop") and "Workshop" in m.snapshots(), "save named draft " + m.last_error)
	check(not m.save_snapshot("Workshop") and not m.save_snapshot("../outside"), "collision and path rejection")
	var broken := m._store.read("snapshots", "Workshop")
	broken.values["actor.bird.theft"] = -1
	var edits_before := m.changes()
	check(m._store.save("snapshots", "Broken", broken) and not m.load_snapshot("Broken")
		and m.changes() == edits_before, "bad snapshot rejected without partial load")
	m.revert()
	check(m.load_snapshot("Workshop") and m.changes().size() == edits.size(), "snapshot reload " + m.last_error)
	m._store = FailSecond.new(path)
	check(not m.apply() and m._store.writes == 2 and hashes() == before, "mid-write rollback " + m.last_error)
	m._store = Store.new(path)
	if not check(m.apply(), "safe apply " + m.last_error):
		return
	check(m.changes().is_empty() and m.last_backup in m.backups(), "backup saved")
	var backup := m.last_backup
	var info := m._store.read("backups", backup)
	for target in info.originals:
		var context := HashingContext.new()
		context.start(HashingContext.HASH_SHA256)
		context.update(Marshalls.base64_to_raw(info.originals[target]))
		check(context.finish().hex_encode() == before[target.get_file()], "original backup " + target)
	for row in m.fields():
		if edits.has(row.key):
			check(row.current == edits[row.key], "persisted " + row.key)
	check(sibling.set_value("actor.donkey.reward", 67) and not sibling.apply()
		and sibling.last_error.contains("Changed on disk"), "stale editor rejected")
	var after := hashes()
	var updated := FileAccess.get_file_as_string(folder + "defaults.tres")
	check(updated.contains("; preserve owner notes") and updated.contains("4.125 ; base power"),
		"authored resource comment preserved")
	check(before["Main.tscn"] == after["Main.tscn"] and before["default.tres"] == after["default.tres"], "scene and catalogue preserved")
	check(m.restore(backup) and m.changes().size() == edits.size() and hashes() == after, "restore preview " + m.last_error)
	check(m.apply() and m.odds() == original, "restored effective rules " + m.last_error)
	check(m.load_snapshot("Workshop") and m.apply(), "reapply for runtime " + m.last_error)
	var marker := m._store.lock_path.path_join("owner.json")
	DirAccess.make_dir_recursive_absolute(m._store.lock_path)
	write(marker, JSON.stringify({"pid":OS.get_process_id(), "base":m._store.base, "backup":m.last_backup}))
	check(not m.recover_interrupted(), "active writer protected")
	write(marker, JSON.stringify({"pid":2147483646, "base":m._store.base, "backup":m.last_backup}))
	var current := hashes()
	check(m.recover_interrupted() and not m.changes().is_empty() and current == hashes(), "interrupted transaction recovered to draft " + m.last_error)
	m.revert()
	write(folder + "combat.tres", FileAccess.get_file_as_string(folder + "combat.tres") + "\n; newer editor change\n")
	check(m.set_value("actor.bird.theft", 8) and not m.apply() and m.last_error.contains("Changed on disk"), "external edit to a dependency")

func test_draws(path: String) -> void:
	var m := Model.new()
	if not check(m.open(path), m.last_error):
		return
	var ranks := {"batter":1, "reach":1}
	var calc := m.odds(ranks)
	var p := Progression.new(m._schema.resolved().progression, 1527)
	p.ranks = ranks.duplicate()
	var counts := [{}, {}]
	var trials := 16000
	for i in trials:
		p.choices.clear()
		p.pending = 0
		var extra := i % 2
		p.earn(0 if extra else p.next_level_xp - p.xp, extra)
		for card in p.choices:
			counts[extra][card.id] = counts[extra].get(card.id, 0) + 1
	var total := 0.0
	var worst := 0.0
	for card in calc.cards:
		total += card.chance
		for sample in counts:
			worst = maxf(worst, absf(card.chance - 2.0 * sample.get(card.id, 0) / trials))
		check(card.extra_chance == card.chance and is_equal_approx(card.parcel_chance, card.chance * calc.bonus_chance), "bonus odds")
	print("Draw verification n=", trials, " max error ", worst)
	check(worst < 0.02 and is_equal_approx(total, 3), "full-offer enumeration")
	for tag in ["speed", "damage", "candy"]:
		m.set_value("progression.tag_weights." + tag, 0)
	var small := m.odds()
	check(small.offer_size == 2 and is_equal_approx(small.cards[1].chance, 1), "two cards both guaranteed")
	var last := m.odds({"quake":1})
	check(last.offer_size == 1 and last.cards[1].chance == 1 and not last.cards[6].eligible, "single legal rank")
	m.set_value("progression.tag_weights.area", 0)
	var empty := m.odds()
	check(empty.offer_size == 0 and empty.bonus_offer_chance == 0 and empty.cards[1].reason != "", "exhausted pool")

func runtime(path: String) -> void:
	var packed := ResourceLoader.load(path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE_DEEP) as PackedScene
	var level = packed.instantiate()
	level.playtest = {"disabled":true, "seed":723}
	root.add_child(level)
	var run = level.assembly.survival
	check(level.settings.max_damage == 4.125 and level.assembly.bat.combat.buffer_seconds == 0.14, "runtime combat")
	check(run.progression.next_level_xp == 200 and run.rules.belt_reward_chance == 1, "runtime rewards")
	run.progression.ranks = {"quake":1}
	run.progression.hits.smash = 2
	check(run.effective_stats().damage == 2.75, "runtime Nth hit")
	check(level.catalogue.find_actor(&"donkey").reward == 55 and level.catalogue.find_actor(&"bird").theft == 7, "runtime actors")
	check(level.assembly.population.encounter_snapshot().schedule.late[0] == 26, "runtime encounters")
	run.progression.ranks = {"batter":1, "rhythm":1}
	check(run.effective_stats().radius == 1.05 and run.progression.active_links().has("Live Wire"), "runtime additive modifier and rewired link")
	level.assembly.population.spawn_at(&"positive", Vector2.ZERO)
	level.assembly.population.resolve_impact(1, Vector2.ZERO)
	check(run.progression.pending == 1 and run.progression.choices.size() == 3, "runtime bonus offer on parcel")
	level.queue_free()
	await process_frame
