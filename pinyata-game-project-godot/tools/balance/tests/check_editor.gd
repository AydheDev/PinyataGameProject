extends SceneTree

const Editor = preload("res://tools/balance/BalanceStudio.tscn")
const Model = preload("res://tools/balance/model/balance_model.gd")
const BASELINE := "res://docs/diagnostics/baseline/runs.zip"
var studio
var checks := 0
var failures := 0
var folder := ""
var phase := ""
var capture := false

func _initialize() -> void:
	run.call_deferred()

func verify(ok: bool, title: String) -> bool:
	checks += 1
	if not ok:
		push_error(title)
		failures += 1
	return ok

func frames(n := 3) -> void:
	for i in n:
		await process_frame

func preview(name: String) -> void:
	await frames(5)
	if capture and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		verify(image.save_png("user://" + name + ".png") == OK, "capture " + name)

func write(path: String, data: String) -> void:
	var file := FileAccess.open(folder + path, FileAccess.WRITE)
	file.store_string(data)
	file.close()

func make_level() -> bool:
	if DirAccess.dir_exists_absolute(folder) or DirAccess.make_dir_recursive_absolute(folder) != OK:
		return false
	var resources := ["configuration/defaults", "configuration/combat", "configuration/survival",
		"configuration/progression", "configuration/encounter_schedule", "catalogue/default",
		"catalogue/bird", "catalogue/donkey", "catalogue/turtle", "catalogue/positive"]
	for resource in resources:
		var data := FileAccess.get_file_as_string("res://resources/" + resource + ".tres")
		if data.get_slice("\n", 0).contains(" uid="):
			data = data.left(data.find(" uid=")) + data.substr(data.find("]"))
		for dep in resources:
			data = data.replace("res://resources/" + dep + ".tres", folder + dep.get_file() + ".tres")
		write(resource.get_file() + ".tres", data)
	var scene := '[gd_scene format=3]\n[ext_resource type="PackedScene" path="res://scenes/main/Main.tscn" id="level"]\n'
	var resources_by_key := {"survival_rules":"survival","encounters":"encounter_schedule","catalogue":"default","defaults":"defaults","combat":"combat"}
	for key in resources_by_key:
		scene += '[ext_resource type="Resource" path="%s%s.tres" id="%s"]\n' % [folder,resources_by_key[key],key]
	scene += '[node name="Main" instance=ExtResource("level")]\n'
	for key in resources_by_key:
		scene += '%s = ExtResource("%s")\n' % [key,key]
	write("Main.tscn", scene)
	return true

func ui(key: String) -> Node:
	return studio.get_node("%" + key)

func press(key: String) -> void:
	var button := ui(key) as Button
	if verify(not button.disabled and button.is_visible_in_tree(), "available " + key):
		button.pressed.emit()

func enter(field: LineEdit, value: String) -> void:
	field.text = value
	field.text_changed.emit(value)

func run() -> void:
	var args := OS.get_cmdline_user_args()
	phase = args[0] if args.size() else "preview"
	capture = "--capture" in args
	var live := Model.new()
	if not verify(live.open(), live.last_error):
		quit(1)
		return
	var hashes := live._schema.hashes.duplicate()
	studio = Editor.instantiate()
	if phase != "preview":
		if args.size() < 2 or not args[1].is_valid_identifier():
			quit(1)
			return
		folder = "user://balance-fixture-" + args[1] + "/"
		if phase == "edit" and not verify(make_level(), "fresh isolated folder required"):
			quit(1)
			return
		studio.level_path = folder + "Main.tscn"
	# Previous test runs and local journals may have singleton comparison
	# groups. Only the preserved archive belongs in this deterministic test.
	ui("History").history_root = "user://balance-browser-" + str(Time.get_ticks_usec())
	ui("History").archives = PackedStringArray([BASELINE])
	root.add_child(studio)
	await frames()
	if not verify(studio.loaded, "editor bindings " + studio.model.last_error):
		quit(1)
		return
	if phase != "preview":
		for row in studio.rows.values():
			if row.editable and not row.source.begins_with(folder):
				push_error("Blocked write outside fixture " + row.key)
				quit(1)
				return
	verify(studio.rows.size() == live.fields().size() and studio.calculation.ok, "all fields loaded")
	match phase:
		"preview": await inspect_gui()
		"edit": await edit()
		"restore", "verify": await check_saved(phase == "restore")
		_: verify(false, "invalid phase")
	verify(live._store.stale(hashes).is_empty(), "production sources preserved")
	studio.queue_free()
	await frames(2)
	print("Balance Studio ", phase, " checks=", checks, " failures=", failures)
	quit(1 if failures else 0)

func inspect_gui() -> void:
	var tabs := ui("Pages") as TabContainer
	var editable := 0
	for row in studio.rows.values():
		editable += int(row.editable)
	print("Fields ",studio.rows.size()," editable ",editable," fixed ",studio.rows.size() - editable)
	verify(ui("CardList").get_root().get_child_count() == 8, "eight cards")
	await preview("cards")
	for index in [1,2,0]:
		ui("Columns").select(index)
		ui("Columns").item_selected.emit(index)
		await frames()
		verify(ui("CardList").get_root().get_child_count() == 8, "column modes retain all cards")
	var shortcut := InputEventKey.new()
	shortcut.pressed = true
	shortcut.ctrl_pressed = true
	shortcut.keycode = KEY_F
	root.push_input(shortcut)
	await frames()
	verify(ui("Search").has_focus(), "keyboard search")
	shortcut.keycode = KEY_3
	root.push_input(shortcut)
	await frames()
	verify(tabs.current_tab == 2, "keyboard settings tab")
	tabs.current_tab = 0
	var covered := {}
	for id in ui("Cards").ids:
		enter(ui("Search"), id)
		await frames(1)
		for key in ui("Cards").form.editors:
			covered[key] = true
	enter(ui("Search"), "quake")
	await frames()
	verify(ui("Cards").selected == "quake", "search by ID")
	ui("InspectorTabs").current_tab = 1
	await preview("ranks")
	press("Pick")
	tabs.current_tab = 1
	ui("Hits").value = 2
	ui("Drive").button_pressed = true
	ui("Build").controls.frenzy.rank.value = 1
	ui("OfferSize").select(2)
	ui("OfferSize").item_selected.emit(2)
	await preview("build")
	verify(studio.calculation.links.has("Thunderclap") and studio.calculation.stats.damage >= 2, "pair and trigger")
	verify(ui("NextNote").text.contains("Preview 2"), "offer-size preview")
	press("ResetBuild")
	verify(studio.ranks.is_empty() and not studio.drive and studio.hits == 0, "simulation reset")
	ui("Build").controls.reach.rank.value = 3
	ui("Build").controls.quake.rank.value = 1
	verify(not studio.calculation.ok and not ui("Output").text.is_empty(), "invalid build visible")
	press("ResetBuild")
	tabs.current_tab = 2
	var settings = ui("Settings")
	for i in settings.visible_groups.size():
		settings.select_group(i)
		for key in settings.form.editors:
			var control: Control = settings.form.editors[key]
			if studio.rows[key].editable == (control is Label):
				verify(false, "incorrect field protection " + key)
			covered[key] = true
	verify(covered.size() == studio.rows.size(), "control coverage %d / %d" % [covered.size(), studio.rows.size()])
	enter(ui("FindSetting"), "Experience")
	await preview("experience")
	enter(ui("FindSetting"), "Encounter mix")
	await preview("encounters")
	tabs.current_tab = 3
	root.size = Vector2i(1450,900)
	var browser = ui("History")
	var deadline := Time.get_ticks_msec() + 15000
	while browser._thread != null and Time.get_ticks_msec() < deadline:
		OS.delay_msec(12)
		await process_frame
	browser._source.select(1)
	browser._source.item_selected.emit(1)
	await frames()
	if verify(browser._filtered.size() >= 24, "preserved scripted runs"):
		var first: TreeItem = browser._runs_tree.get_root().get_first_child()
		first.select(0)
		browser._selection.select(0)
		browser._selection.item_selected.emit(0)
		verify(browser._compared.size() == 1, "inspect one")
		browser._selection.select(1)
		browser._selection.item_selected.emit(1)
		verify(browser._compared.size() > 1, "inspect compatible group")
		print("Archive runs ", browser._filtered.size(), " compared ", browser._compared.size())
		browser._details.current_tab = browser._details.get_node("Timeline").get_index()
		await preview("history")
		browser._details.current_tab = browser.get_node("%Cards").get_index()
		verify(browser.get_node("%Cards").get_root().get_child_count() > 0, "observed offers")
	tabs.current_tab = 4
	await preview("presets")
	enter(ui("Search"), "")
	for dimensions in [Vector2i(960,660), Vector2i(1280,720), Vector2i(1550,900)]:
		root.size = dimensions
		for i in 5:
			tabs.current_tab = i
			await frames(5)
			var page := tabs.get_child(i)
			var rect: Rect2 = page.get_global_rect()
			if i == 3:
				var actual: Rect2 = browser.get_node("Margin").get_global_rect()
				verify(browser.get_global_rect().grow(1).encloses(actual) and page.clip_contents, "run browser scrolls inside tab")
				if dimensions.x == 960:
					await preview("compact")
			verify(root.get_visible_rect().grow(2).encloses(rect) and root.get_visible_rect().grow(2).encloses(ui("Footer").get_global_rect()), "fits %s tab %d %s" % [dimensions, i, rect])

func edit() -> void:
	var cards = ui("Cards")
	enter(ui("Search"), "batter")
	await frames()
	var weight: LineEdit = cards.form.editors["perk.batter.weight"]
	enter(weight,"bad")
	await frames()
	verify(ui("Review").disabled and not studio.invalid_text.is_empty(), "invalid numeric draft")
	enter(weight,"1.75")
	enter(cards.form.editors["perk.batter.add.damage"], "0.4")
	await frames()
	verify(studio.calculation.cards[0].weight > 0.5264 and is_equal_approx(studio.model.rank_previews("batter")[1].stats.damage,1.4), "normalized weight and rank")
	ui("Pages").current_tab = 2
	var form = ui("Settings").form
	enter(ui("FindSetting"), "Live Wire")
	var first: OptionButton = form.editors["synergy.live_wire.first"]
	var previous := first.selected
	var second: OptionButton = form.editors["synergy.live_wire.second"]
	first.select(second.selected)
	first.item_selected.emit(first.selected)
	await frames()
	verify(ui("Review").disabled and not studio.problems.is_empty(), "duplicate synergy pair blocked")
	first.select(previous)
	first.item_selected.emit(previous)
	enter(ui("FindSetting"), "Bird")
	var weak: CheckButton = form.editors["actor.bird.weak"]
	weak.button_pressed = false
	await frames()
	verify(not studio.calculation.stats.actors.bird.weak, "catalogue toggle")
	weak.button_pressed = true
	enter(ui("FindSetting"),"Encounter mix")
	enter(form.editors["encounters.middle.bird"],"37")
	await frames()
	verify(ui("Review").disabled and studio.problems.size() > 0,"encounter totals")
	enter(form.editors["encounters.middle.bird"],"36")
	enter(ui("FindSetting"),"First cost")
	enter(form.editors["progression.first_cost"],"214")
	enter(ui("FindSetting"),"Belt reward")
	enter(form.editors["survival.belt_reward_chance"],"12")
	enter(ui("FindSetting"),"Donkey")
	enter(form.editors["actor.donkey.reward"],"57")
	await frames()
	verify(studio.model.changes().size() == 5 and not ui("Review").disabled,"five valid changes")
	ui("Pages").current_tab = 4
	ui("PresetName").text = "Trial"
	press("SavePreset")
	press("Discard")
	ui("Confirmation").get_ok_button().pressed.emit()
	await frames()
	verify(studio.model.changes().is_empty(), "discard draft")
	press("PresetsLoad")
	await frames()
	verify(studio.model.changes().size() == 5, "preset loaded into draft")
	press("Review")
	await frames()
	await preview("review")
	verify(ui("Changes").get_root().get_child_count() == 5 and ui("ApplyDialog").visible, "diff review")
	verify(ui("ApplyDialog").get_visible_rect().grow(1).encloses(ui("Changes").get_global_rect()), "review table visible")
	var popup: Window = ui("ApplyDialog")
	print("Review geometry ", popup.position, " ", popup.size, " OK ",popup.get_ok_button().get_global_rect())
	if popup.is_embedded():
		verify(root.get_visible_rect().encloses(Rect2(popup.position,popup.size)), "review actions inside window")
	verify(popup.get_visible_rect().encloses(popup.get_ok_button().get_global_rect()),"apply accessible")
	ui("ApplyDialog").get_cancel_button().pressed.emit()
	await frames()
	verify(studio.model.backups().is_empty() and studio.model.changes().size() == 5, "cancel preserves draft")
	await apply_changes()

func apply_changes() -> void:
	press("Review")
	await frames()
	ui("ApplyDialog").get_ok_button().pressed.emit()
	await frames()
	verify(studio.model.changes().is_empty() and studio.model.last_backup != "", "committed to fixture " + studio.model.last_error)

func check_saved(modified: bool) -> void:
	var packed := ResourceLoader.load(studio.level_path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE_DEEP) as PackedScene
	var level = packed.instantiate()
	level.playtest = {"disabled":true, "seed":723}
	root.add_child(level)
	var live = level.assembly.survival
	var card = live.progression.config.perks[0]
	verify(is_equal_approx(card.weight,1.75 if modified else 1.0), "gameplay weight")
	live.progression.ranks[&"batter"] = 1
	verify(is_equal_approx(live.effective_stats().damage,1.4 if modified else 1.25), "runtime rank")
	verify(live.progression.next_level_xp == (214 if modified else 160), "gameplay first level")
	verify(is_equal_approx(live.rules.belt_reward_chance,0.12 if modified else 0.04), "gameplay parcel chance")
	var donkey = level.assembly.population.spawn_at(&"donkey",Vector2.ZERO)
	verify(donkey.reward == (57 if modified else 20), "spawned donkey reward")
	level.queue_free()
	await frames()
	if modified:
		ui("Pages").current_tab = 4
		press("BackupsLoad")
		await frames()
		verify(studio.model.changes().size() == 5, "restore prepares draft")
		await apply_changes()
