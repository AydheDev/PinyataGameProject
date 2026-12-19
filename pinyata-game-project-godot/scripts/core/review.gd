extends CanvasLayer

const KEYS := {
	&"review_pause": [KEY_SPACE], &"review_restart": [KEY_R],
	&"review_debug": [KEY_F1], &"review_radius": [KEY_H],
	&"review_speed_up": [KEY_UP], &"review_speed_down": [KEY_DOWN],
	&"review_density_up": [KEY_RIGHT], &"review_density_down": [KEY_LEFT],
	&"review_power_up": [KEY_PLUS, KEY_EQUAL, KEY_KP_ADD],
	&"review_power_down": [KEY_MINUS, KEY_KP_SUBTRACT]
}
var panel := PanelContainer.new()
var debug := Label.new()
var pause_button: Button
var drawer := VBoxContainer.new()
var ui_mouse_drag := false
var scroll := ScrollContainer.new()
var status_panel := PanelContainer.new()
var status := Label.new()
var result := Label.new()
var meter := ProgressBar.new()
var play_again: Button

func _enter_tree() -> void:
	for action in KEYS:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		for code in KEYS[action]:
			var key := InputEventKey.new()
			key.keycode = code
			InputMap.action_add_event(action, key)

func _ready() -> void:
	add_child(scroll)
	scroll.position = Vector2(8, 8)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.add_child(panel)
	panel.minimum_size_changed.connect(_fit_controls, CONNECT_DEFERRED)
	get_viewport().size_changed.connect(_fit_controls)
	var column := VBoxContainer.new()
	panel.add_child(column)
	var toggle := Button.new()
	toggle.text = "Review controls"
	toggle.custom_minimum_size.y = 44
	toggle.toggle_mode = true
	column.add_child(toggle)
	column.add_child(drawer)
	drawer.hide()
	toggle.toggled.connect(drawer.set_visible)
	pause_button = add_button(drawer, "Pause (Space)", &"review_pause")
	add_button(drawer, "Restart (R)", &"review_restart")
	add_button(drawer, "Debug metrics (F1)", &"review_debug")
	add_button(drawer, "Impact radius (H)", &"review_radius")
	for category in ["speed", "density", "power"]:
		var row := HBoxContainer.new()
		drawer.add_child(row)
		for direction in ["down", "up"]:
			var title: String = category.capitalize() + (" +" if direction == "up" else " -")
			add_button(row, title, StringName("review_%s_%s" % [category, direction]))
	column.add_child(debug)
	debug.hide()
	add_child(status_panel)
	status_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	status_panel.offset_right = -8
	status_panel.offset_bottom = -8
	status_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	status_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var readout := VBoxContainer.new()
	readout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_panel.add_child(readout)
	readout.add_child(status)
	status.add_theme_font_size_override("font_size", 19)
	meter.show_percentage = false
	meter.custom_minimum_size = Vector2(170, 10)
	meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	readout.add_child(meter)
	readout.add_child(result)
	result.text = "Ready"
	var legend := Label.new()
	legend.text = "Gold ring: click or tap to boost\n+ parcel: smash    × drum: avoid"
	readout.add_child(legend)
	play_again = add_button(readout, "Play again", &"review_restart")
	play_again.hide()
	status_panel.minimum_size_changed.connect(status_panel.reset_size, CONNECT_DEFERRED)
	_fit_controls.call_deferred()

func _fit_controls() -> void:
	var available := get_viewport().get_visible_rect().size - Vector2(16, 16)
	var needed := panel.get_combined_minimum_size()
	if needed.y > available.y:
		needed.x += scroll.get_v_scroll_bar().get_combined_minimum_size().x
	scroll.size = needed.min(available)

func show_survival(state: Dictionary) -> void:
	meter.max_value = state.mistake_limit
	meter.value = state.mistakes
	status.text = "%sScore %d   Mistakes %d/%d" % [
		"Game over\n" if state.game_over else "", state.score, state.mistakes, state.mistake_limit]
	play_again.visible = state.game_over
	pause_button.disabled = state.game_over

func show_result(hit: Dictionary) -> void:
	var timing := "Boost" if hit.boosted else "Beat"
	var outcome := "Miss" if hit.useful_damage == 0 else "Hit"
	if not hit.kills.is_empty():
		outcome = "%d smashed" % hit.kills.size()
	var hazard := false
	var bonus := false
	for prop in hit.obstacles:
		hazard = hazard or (prop.kind == &"negative" and prop.destroyed)
		bonus = bonus or (prop.kind == &"positive" and prop.destroyed)
	if bonus:
		outcome += " / Bonus"
	if hazard:
		outcome += " / Hazard broken"
	result.text = timing + "  ·  " + outcome

func add_button(parent: Container, title: String, action: StringName) -> Button:
	var button := Button.new()
	button.custom_minimum_size.y = 44
	button.text = title
	parent.add_child(button)
	button.pressed.connect(dispatch.bind(action))
	return button

func _input(event: InputEvent) -> void:
	var main := get_parent()
	if main.assembly != null and (event is InputEventMouseButton or event is InputEventScreenTouch):
		if not event.is_pressed() or covers(event.position) or main.assembly.input_locked():
			main.assembly.forward_primary(event, true)
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		ui_mouse_drag = event.pressed and covers(event.position)
	if event is InputEventScreenTouch and not event.pressed and event.index == get_parent().aiming_finger:
		get_parent().aiming_finger = -1
	if event is InputEventKey and event.pressed and not event.echo:
		for action in KEYS:
			if event.is_action_pressed(action):
				get_viewport().set_input_as_handled()
				dispatch(action)
				return

func covers(pixel: Vector2) -> bool:
	return scroll.get_global_rect().has_point(pixel) or (
		play_again.visible and play_again.get_global_rect().has_point(pixel))

func dispatch(action: StringName) -> void:
	if action == &"review_debug":
		debug.visible = not debug.visible
	else:
		get_parent().review_action(action)

func _process(_delta: float) -> void:
	pause_button.text = "Resume (Space)" if get_tree().paused else "Pause (Space)"
	if not debug.visible:
		return
	var main := get_parent()
	var s = main.settings
	var active: int = main.spawned_count - main.destroyed_count - main.escaped_count
	debug.text = "%d FPS   Active %d   Destroyed %d   Escaped %d\n" % [
		Engine.get_frames_per_second(), active, main.destroyed_count, main.escaped_count]
	debug.text += "Belt %.2f m/s   Spawn %.2f s\nBat %.2f Hz   Radius %.2f m   Power %.2fx" % [
		s.belt_speed, s.spawn_interval, 1.0 / s.swing_interval, main.assembly.bat.snapshot().radius, s.power]
	if main.assembly != null and main.assembly.has_method("metrics"):
		var m: Dictionary = main.assembly.metrics()
		if not m.is_empty():
			debug.text += "\nHP %.2f / %.2f   Useful %.2f\nEscape %.2f (%.1f%%)   %s" % [
				m.remaining_hp, m.max_hp, m.achievable, m.escaping, 100 * m.fraction, m.pressure]
			var ratio := "No reachable hit" if is_inf(m.load_ratio) else "%.2fx" % m.load_ratio
			debug.text += "\nHP / forecast damage: " + ratio
			var mean := "No reach" if is_inf(m.mean_load) else "%.2fx" % m.mean_load
			debug.text += "\nLast %.1fs   Avg HP %.1f   Load %s" % [m.window_s, m.mean_hp, mean]
			debug.text += "\nBonus HP %.1f   Hazard HP %.1f" % [m.bonus_hp, m.negative_hp]
			var run = main.assembly.survival
			debug.text += "\n%.1fs   Bonuses %d   Hazards broken %d" % [
				run.elapsed_s, run.bonus_breaks, run.negative_breaks]
	else:
		debug.text += "\nFoundation preview"
