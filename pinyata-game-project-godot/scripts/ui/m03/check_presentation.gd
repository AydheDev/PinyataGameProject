extends SceneTree

var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, description: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL ", description)

func run() -> void:
	var vp := SubViewport.new()
	root.add_child(vp)
	var main := preload("res://scripts/core/main.gd").new()
	main.settings = preload("res://resources/configuration/defaults.tres").duplicate()
	var factory := preload("res://scenes/environment/Environment.tscn").instantiate()
	var effects := preload("res://scenes/effects/Effects.tscn").instantiate()
	for component in [factory, effects]:
		vp.add_child(component)
		component.setup(main)
	effects.bind_environment(factory)
	var hud := preload("res://scenes/ui/m03/FlowHUD.tscn").instantiate()
	var picker := preload("res://scenes/ui/m03/PerkPicker.tscn").instantiate()
	vp.add_child(hud)
	vp.add_child(picker)
	effects.theft_view = hud.show_theft
	var offer := [
		{"id": &"a", "title": "Heavy Hitter", "description":"Every third Smash hit deals triple damage over twice the radius.", "rank":1, "limit":1},
		{"id": &"b", "title": "Quick Hands", "description":"Swing faster.", "rank":2, "limit":3},
		{"id": &"c", "title": "Sweet Tooth", "description":"Earn extra candy.", "rank":3, "limit":3}]
	var chosen := []
	picker.selected.connect(func(id): chosen.append(id))
	picker.show_offer(offer)
	for dimensions in [Vector2i(390,844), Vector2i(844,390), Vector2i(1280,800)]:
		vp.size = dimensions
		await process_frame
		picker.set_belt_rect(factory.projected_belt_rect())
		await process_frame
		await process_frame
		var box: Rect2 = picker.cards.get_rect()
		print(dimensions, " projected tiles ", box)
		check(factory.projected_belt_rect().grow(1).encloses(box) and Rect2(Vector2.ZERO, Vector2(dimensions)).encloses(box), "tiles inside deck %s" % dimensions)
		for tile in picker.cards.get_children():
			check(tile.size.x >= 48 and tile.size.y >= 48, "tap target")
			var description = tile.get_child(0).get_child(2)
			check(description.text == offer[tile.get_index()].description, "always visible description")
		var center: Vector2 = picker.cards.get_child(0).get_global_rect().get_center()
		picker.touch_edge(5, true, center)
		picker.touch_edge(5, false, center, true)
		check(chosen.is_empty(), "canceled touch")
		var emulated := InputEventMouseButton.new()
		emulated.device = InputEvent.DEVICE_ID_EMULATION
		emulated.button_index = MOUSE_BUTTON_LEFT
		emulated.position = center
		emulated.pressed = true
		picker._input(emulated)
		emulated.pressed = false
		picker._input(emulated)
		await process_frame
		check(chosen.is_empty(), "emulated click suppressed")
	var center: Vector2 = picker.cards.get_child(0).get_global_rect().get_center()
	picker.touch_edge(9, true, center)
	picker.touch_edge(9, false, center)
	await process_frame
	check(chosen == [&"a"], "short tap chooses once")
	picker.show_offer(offer)
	var motion := InputEventMouseMotion.new()
	motion.position = center
	picker._input(motion)
	check(chosen.size() == 1, "hover leaves choice open")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = center
	click.pressed = true
	picker._input(click)
	click.pressed = false
	picker._input(click)
	await process_frame
	check(chosen == [&"a", &"a"], "mouse click chooses once")
	picker.show_offer([])
	hud.show_state({"fraction": 1.5, "overdrive": true, "drain_per_s": 42.0, "score":18,
		"level":2, "xp":65, "level_floor":65, "next_level_xp":154})
	check(hud.stats.text.contains("Score 18") and hud.stats.text.contains("Earned XP 65"), "separate HUD totals")
	var audio: Node = effects.audio
	check(audio.bank.size() == 14 and audio.voices.size() == 8, "bounded sound bank and voices")
	var peak := 0
	for sample in audio.bank.values():
		var within_peak := 0
		for i in range(0, sample.data.size(), 2):
			within_peak = maxi(within_peak, absi(sample.data.decode_s16(i)))
		peak = maxi(peak, within_peak)
		check(within_peak > 100 and sample.get_length() <= 0.40 + 0.001, "valid finite PCM")
	print("PCM peak ", peak, " / 32767")
	check(peak <= 16000, "sample headroom")
	var camera: Camera3D = factory.stable_camera()
	var transform_before := camera.global_transform
	var state := {"swing_id":1, "interval_s":0.38, "phase":0.52, "next_impact_s":0.182}
	effects.sync_beat(0.24, state, true)
	check(factory.drive_mix > 0.70 and audio.last_swing == 1 and audio.last_step == 1, "live cadence and factory transition")
	state.swing_id = 2
	state.interval_s = 0.16
	effects.sync_beat(0.1, state, true)
	check(audio.last_swing == 2 and (AudioServer.get_driver_name() == "Dummy" or audio.voices.kick.pitch_scale > 2), "fast cadence")
	check(camera.global_transform == transform_before, "aim transform unchanged")
	var kills := [{"kind": &"bird", "position": Vector2(0, 1)}, {"kind": &"positive", "position": Vector2(0, 2)}]
	effects.present_swing({"swing_id": 2, "kills": kills, "useful_damage": 3.0, "excess": 7.0,
		"center": Vector2.ZERO, "boosted": true, "overdrive": true, "effect_scale": 1.6})
	for i in 4:
		effects.advance_feedback(1.0 / 60)
	check(effects.bursts.get_child_count() == 0 and effects.is_holding(), "one shared group freeze")
	for i in 4:
		effects.advance_feedback(1.0 / 60)
	check(effects.bursts.get_child_count() == 2 and effects.bursts.get_child(1).position.z == 2, "both pop together")
	check(factory.envelope() <= main.settings.shake_limit_m, "shake cap")
	var prior := 0.0
	for count in [1, 3, 9]:
		var group := []
		for i in count:
			group.append(kills[0])
		var event := {"swing_id": 3 + count, "kills": group, "useful_damage": 1.0,
			"excess": 0.0, "center": Vector2.ZERO, "boosted": false}
		effects.present_swing(event)
		check(effects.hold_left > prior and effects.hold_left <= 0.15, "scaling hold with ceiling")
		prior = effects.hold_left
		effects.advance_feedback(0.2)
		effects.present_upgrade(event)
		check(not effects.is_holding(), "late kill cannot restart stop")
	for i in 12:
		effects.present_theft(Vector2(0, 8), &"bird", 2, 2.5)
	check(hud.theft_layer.get_child_count() == hud.MAX_THEFTS, "theft pool cap")
	var last_label: Label = hud.theft_layer.get_child(-1).get_child(-1)
	check(last_label.text.contains("-2 score") and last_label.text.contains("-2.5 candy"), "actual losses")
	paused = true
	check(not audio.voices.kick.playing and not audio.voices.theft.playing, "pause silences")
	var mix: float = factory.drive_mix
	effects.sync_beat(1, state, false)
	check(factory.drive_mix == mix, "pause holds lighting")
	paused = false
	for i in 55:
		await process_frame
	check(hud.theft_layer.get_child_count() == 0, "theft cleanup")
	effects.reset_feedback()
	hud.reset_theft()
	check(audio.last_swing == -1 and factory.drive_mix == 0, "reset")
	vp.queue_free()
	await process_frame
	main.free()
	print("M03.1 presentation failures: ", failures)
	quit(1 if failures else 0)
