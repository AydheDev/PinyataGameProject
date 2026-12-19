extends CanvasLayer

const KEYS := {
	&"review_pause": [KEY_SPACE], &"review_restart": [KEY_R],
	&"review_debug": [KEY_F1], &"review_radius": [KEY_H],
	&"review_speed_up": [KEY_UP], &"review_speed_down": [KEY_DOWN],
	&"review_density_up": [KEY_RIGHT], &"review_density_down": [KEY_LEFT],
	&"review_power_up": [KEY_PLUS, KEY_EQUAL, KEY_KP_ADD],
	&"review_power_down": [KEY_MINUS, KEY_KP_SUBTRACT]
}
func _enter_tree() -> void:
	for action in KEYS:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		for code in KEYS[action]:
			var key := InputEventKey.new()
			key.keycode = code
			InputMap.action_add_event(action, key)

var flow := preload("res://scenes/ui/m03/FlowHUD.tscn").instantiate()
var picker := preload("res://scenes/ui/m03/PerkPicker.tscn").instantiate()
var controls := VBoxContainer.new()
var terminal := PanelContainer.new()
var summary := Label.new()
var result := Label.new()
var play_again: Button
var drawer := VBoxContainer.new()
var debug := Label.new()
var pause_button: Button
var scroll := ScrollContainer.new()
var panel := PanelContainer.new()
var tools_button := Button.new()

func _ready() -> void:
	add_child(flow)
	add_child(controls)
	controls.add_child(tools_button)
	tools_button.text = "Review"
	tools_button.toggle_mode = true
	tools_button.custom_minimum_size = Vector2(110, 44)
	tools_button.toggled.connect(drawer.set_visible)
	pause_button = add_button(controls, "Pause", &"review_pause")

	add_child(result)
	result.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	result.add_theme_stylebox_override("normal", flow.style(Color("#222539"), 6))
	result.text = "Tap on the gold beat"

	add_child(scroll)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.add_child(panel)
	var column := VBoxContainer.new()
	panel.add_child(column)
	column.add_child(drawer)
	drawer.hide()
	add_button(drawer, "Restart (R)", &"review_restart")
	add_button(drawer, "Run stats (F1)", &"review_debug")
	add_button(drawer, "Impact radius (H)", &"review_radius")
	for category in ["speed", "density", "power"]:
		var row := HBoxContainer.new()
		drawer.add_child(row)
		for direction in ["down", "up"]:
			var title: String = category.capitalize() + (" +" if direction == "up" else " -")
			add_button(row, title, StringName("review_%s_%s" % [category, direction]))
	column.add_child(debug)
	debug.add_theme_font_size_override("font_size", 14)
	debug.hide()

	add_child(terminal)
	var end_rows := VBoxContainer.new()
	terminal.add_child(end_rows)
	end_rows.add_child(summary)
	summary.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	terminal.add_theme_stylebox_override("panel", flow.style(Color("#222539"), 12))
	play_again = add_button(end_rows, "Play again", &"review_restart")
	terminal.hide()
	add_child(picker)
	for item in [panel, controls, terminal]:
		item.minimum_size_changed.connect(_layout, CONNECT_DEFERRED)
	get_viewport().size_changed.connect(_layout)
	_layout.call_deferred()

func play_area(screen: Vector2) -> Rect2:
	# Keep the belt between the two corner panels on wide screens and below
	# both panels on phones. Keep the bottom strip clear for feedback.
	if screen.x >= 760:
		return Rect2(254, 0, screen.x - 382, maxf(120, screen.y - 54))
	var top := minf(244, screen.y * 0.36)
	return Rect2(0, top, screen.x, maxf(120, screen.y - top - 54))

func _layout() -> void:
	if not is_inside_tree():
		return
	var screen := get_viewport().get_visible_rect().size
	var summary_size := 14 if screen.y < 440 else 17
	if summary.get_theme_font_size("font_size") != summary_size:
		summary.add_theme_font_size_override("font_size", summary_size)
	picker.title.add_theme_font_size_override("font_size", 16 if screen.x < 530 else 24)
	flow.scale = Vector2.ONE * clampf((screen.x - 130) / 248.0, 0.65, 1.0)
	controls.reset_size()
	controls.position = Vector2(screen.x - controls.size.x - 8, 8)
	result.size = Vector2(minf(290, screen.x - 16), 34)
	result.position = Vector2((screen.x - result.size.x) * 0.5, screen.y - 42)
	var available := Vector2(controls.position.x - 12, screen.y - 60)
	var needed := panel.get_combined_minimum_size()
	if needed.y > available.y:
		needed.x += scroll.get_v_scroll_bar().get_combined_minimum_size().x
	scroll.size = needed.min(available)
	scroll.position = Vector2(controls.position.x - scroll.size.x - 4, 8)
	terminal.reset_size()
	terminal.position = (screen - terminal.size) * 0.5

func sync_offer() -> void:
	var game = get_parent().assembly
	var run = game.survival
	var state: Dictionary = run.hud()
	picker.show_offer(state.choices)
	if state.pending > 1:
		var source := "Rare belt bonus" if picker.rare_pending > 0 else "Level up"
		picker.title.text = "%s  /  %d picks left" % [source, state.pending]
	terminal.visible = state.game_over
	if state.game_over:
		flow.hide()
		summary.text = "Out of candy    /    %.1f s\nScore %d    XP %d    Lv %d\n%s" % [
			state.elapsed_s, state.score, state.xp, state.level, _belt_report(state.belt_stats)]
		tools_button.button_pressed = false
		debug.hide()
		_layout()
	controls.visible = not state.game_over and not picker.visible
	result.visible = not state.game_over and not picker.visible
	scroll.visible = not picker.visible and not state.game_over and (drawer.visible or debug.visible)

func show_result(hit: Dictionary) -> void:
	var timing := "Late" if hit.late else ("Timed" if hit.boosted else "Beat")
	var outcome := "Miss" if hit.hits.is_empty() else "Hit"
	if not hit.kills.is_empty():
		outcome = "%d broken" % hit.kills.size()
	result.text = "%s Smash  /  %s" % [timing, outcome]

func _belt_report(stats: Dictionary) -> String:
	var lines := PackedStringArray(["Animal kills by belt position", "Entry  /  Middle  /  Exit"])
	for phase in ["all", "opening", "middle", "late"]:
		var bucket: Dictionary = stats if phase == "all" else stats.phases[phase]
		var label: String = {"all": "Run", "opening": "0-30s", "middle": "30-90s", "late": "90s+"}[phase]
		var mean := "--" if bucket.mean_pct == null else "%.1f%%" % bucket.mean_pct
		var bins: Array = bucket.sections
		lines.append("%s   Kills %d   Escapes %d" % [label, bucket.kills, bucket.escapes])
		lines.append("%d / %d / %d    mean %s" % [bins[0], bins[1] + bins[2] + bins[3], bins[4], mean])
	return "\n".join(lines)

func add_button(parent: Container, title: String, action: StringName) -> Button:
	var button := Button.new()
	button.custom_minimum_size.y = 44
	button.text = title
	parent.add_child(button)
	button.pressed.connect(dispatch.bind(action))
	return button

func _input(event: InputEvent) -> void:
	var main := get_parent()
	if main.assembly == null:
		return
	if event is InputEventMouseButton or event is InputEventScreenTouch:
		main.pointer_edge(event)
	if not event is InputEventKey or event.echo:
		return
	if picker.visible or terminal.visible:
		if event.pressed and event.keycode == KEY_R:
			dispatch(&"review_restart")
		return
	if event.pressed:
		for action in KEYS:
			if event.is_action_pressed(action):
				get_viewport().set_input_as_handled()
				dispatch(action)
				return

func covers(pixel: Vector2) -> bool:
	if picker.visible or terminal.visible:
		return true
	for control in [scroll, controls]:
		if control.visible and control.get_global_rect().has_point(pixel):
			return true
	return false

func dispatch(action: StringName) -> void:
	if action == &"review_debug":
		debug.visible = not debug.visible
	else:
		get_parent().review_action(action)

func _process(_delta: float) -> void:
	var main := get_parent()
	var game = main.assembly
	if game == null:
		return
	var state: Dictionary = game.survival.hud()
	var beat: Dictionary = game.bat.snapshot()
	flow.show_state(state, beat)
	if picker.visible or terminal.visible:
		return
	pause_button.text = "Resume" if get_tree().paused else "Pause"
	scroll.visible = drawer.visible or debug.visible
	flow.visible = not scroll.visible or get_viewport().get_visible_rect().size.x >= 720
	if debug.visible:
		_debug_metrics(main, game, beat, state)

func _debug_metrics(main: Node, game: Node, beat: Dictionary, state: Dictionary) -> void:
	var m: Dictionary = game.metrics()
	var stats: Dictionary = game.survival.effective_stats(&"smash")
	var damage: float = main.settings.damage_at(0) * stats.damage
	if beat.armed:
		damage *= game.bat.combat.boosted_damage
	var load_now := "No reach" if is_inf(m.load_ratio) else "%.2fx" % m.load_ratio
	var mean := "No reach" if is_inf(m.mean_load) else "%.2fx" % m.mean_load
	debug.text = "\n".join([
		"%d FPS   %.1fs   Seed %d" % [Engine.get_frames_per_second(), state.elapsed_s, main.settings.run_seed],
		_belt_report(game.survival.belt_stats()),
		"Live %d   Parcels broken %d" % [game.population.active.size(), state.bonus_breaks],
		"OD %.1fs  Animals %.2fx" % [state.overdrive_s, state.animal_rate_multiplier],
		"Belt %.2f m/s   Spawn %.2fs" % [main.settings.belt_speed, main.settings.spawn_interval],
		"Power %.2fx   Beat %.2f Hz" % [main.settings.power, 1.0 / beat.interval_s],
		"Damage %.2f   Radius %.2f m" % [damage, beat.radius * stats.radius],
		"HP %.1f / %.1f   Useful %.1f" % [m.remaining_hp, m.max_hp, m.achievable],
		"Escape %.1f (%.1f%%)" % [m.escaping, m.fraction * 100],
		"%s   %s%s" % [m.pressure, load_now, " capped" if m.limited else ""],
		"%.1fs avg HP %.1f   %s" % [m.window_s, m.mean_hp, mean],
		"Parcel HP %.1f" % m.bonus_hp,
	])
