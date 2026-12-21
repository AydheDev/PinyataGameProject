extends CanvasLayer

const FOOTER := 80.0
const NARROW_BELOW := 570.0
const REVIEW_BUTTONS = preload("res://assets/ui/candy_machine/review_buttons.tres")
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

@export var flow_scene: PackedScene
@export var picker_scene: PackedScene
var flow: Control
var picker: Control
var bound := false
var level: Node

func bind_level(owner_level: Node) -> void:
	level = owner_level

@onready var controls := BoxContainer.new()
@onready var terminal := PanelContainer.new()
@onready var summary := Label.new()
@onready var result := Label.new()
var play_again: Button
@onready var drawer := VBoxContainer.new()
@onready var debug := Label.new()
var pause_button: Button
@onready var scroll := ScrollContainer.new()
@onready var panel := PanelContainer.new()
@onready var tools_button := Button.new()

func _ready() -> void:
	if flow_scene != null and picker_scene != null:
		flow = flow_scene.instantiate() as Control
		picker = picker_scene.instantiate() as Control
	if flow == null or picker == null or not flow.has_method("show_state") or not picker.has_method("show_offer"):
		push_error("Review requires Flow Scene and Picker Scene references to the HUD and perk picker controls.")
		for item in [flow, picker, controls, terminal, summary, result, drawer, debug, scroll, panel, tools_button]:
			if item != null:
				item.free()
		return
	bound = true
	add_child(flow)
	controls.theme = REVIEW_BUTTONS
	add_child(controls)
	controls.add_child(tools_button)
	tools_button.text = "Review"
	tools_button.toggle_mode = true
	tools_button.custom_minimum_size = Vector2(88, 44)
	tools_button.toggled.connect(drawer.set_visible)
	tools_button.toggled.connect(_set_drawer_input)
	pause_button = add_button(controls, "Pause", &"review_pause")
	pause_button.custom_minimum_size.x = 80

	flow.feedback.add_child(result)
	result.clip_text = true
	result.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	result.add_theme_color_override("font_color", flow.MINT)
	result.add_theme_font_size_override("font_size", 13)
	result.text = "Tap on gold"

	add_child(scroll)
	scroll.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.hide()
	scroll.visibility_changed.connect(_layout)
	scroll.add_child(panel)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var column := VBoxContainer.new()
	column.theme = REVIEW_BUTTONS
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(column)
	column.add_child(drawer)
	drawer.hide()
	add_button(drawer, "Restart (R)", &"review_restart")
	add_button(drawer, "End run / Menu", &"review_menu")
	add_button(drawer, "Run stats (F1)", &"review_debug")
	add_button(drawer, "Impact radius (H)", &"review_radius")
	for category in ["speed", "density", "power"]:
		var row := HBoxContainer.new()
		drawer.add_child(row)
		for direction in ["down", "up"]:
			var title: String = category.capitalize() + (" +" if direction == "up" else " -")
			add_button(row, title, StringName("review_%s_%s" % [category, direction]))
	column.add_child(debug)
	debug.mouse_filter = Control.MOUSE_FILTER_IGNORE
	debug.add_theme_font_size_override("font_size", 14)
	debug.hide()

	add_child(terminal)
	var end_rows := VBoxContainer.new()
	end_rows.theme = REVIEW_BUTTONS
	terminal.add_child(end_rows)
	end_rows.add_child(summary)
	summary.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	terminal.add_theme_stylebox_override("panel", flow.style(Color("#222539"), 12))
	var end_actions := HBoxContainer.new()
	end_rows.add_child(end_actions)
	play_again = add_button(end_actions, "Play again", &"review_restart")
	play_again.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_button(end_actions, "Main menu", &"review_menu").size_flags_horizontal = Control.SIZE_EXPAND_FILL
	terminal.hide()
	add_child(picker)
	for item in [panel, controls, terminal, flow.panel]:
		item.minimum_size_changed.connect(_layout, CONNECT_DEFERRED)
	get_viewport().size_changed.connect(_layout)
	_layout.call_deferred()

func _layout() -> void:
	if not is_inside_tree():
		return
	var screen := get_viewport().get_visible_rect().size
	var summary_size := 14 if screen.y < 440 else 17
	if summary.get_theme_font_size("font_size") != summary_size:
		summary.add_theme_font_size_override("font_size", summary_size)
	picker.title.add_theme_font_size_override("font_size", 16 if screen.x < 530 else 24)
	var narrow := screen.x < NARROW_BELOW
	var footer := 56.0 if narrow else maxf(FOOTER, screen.y * 0.12)
	var inset := clampf(screen.x * 0.024, 6, 42)
	var feedback_width := 120.0 if narrow else 154.0
	controls.reset_size()
	controls.position = Vector2(screen.x - inset - controls.size.x, screen.y - (footer + controls.size.y) * 0.5)
	flow.fit(screen, footer, narrow, Rect2(inset, screen.y - (footer + 48) * 0.5, feedback_width, 48))
	var drawer_top: float = flow.machine.header_bottom() + 6
	var available := Vector2(screen.x - 12, maxf(44, screen.y - drawer_top - footer - 6))
	var needed := panel.get_combined_minimum_size()
	if needed.y > available.y:
		needed.x += scroll.get_v_scroll_bar().get_combined_minimum_size().x
	scroll.size = needed.min(available)
	scroll.position = Vector2(screen.x - scroll.size.x - 6, drawer_top)
	terminal.reset_size()
	terminal.position = (screen - terminal.size) * 0.5

func sync_offer() -> void:
	var game = level.assembly
	var run = game.survival
	var state: Dictionary = run.hud()
	picker.show_offer(state.choices)
	if state.pending > 1:
		var source := "Rare belt bonus" if picker.rare_pending > 0 else "Level up"
		picker.title.text = "%s  /  %d picks left" % [source, state.pending]
	terminal.visible = state.game_over
	if state.game_over:
		flow.show_final(state.elapsed_s)
		summary.text = "Out of candy    /    %.1f s\nScore %d    XP %d    Lv %d\n%s" % [
			state.elapsed_s, state.score, state.xp, state.level, _belt_report(state.belt_stats)]
		if state.chain_hits > 0 or state.combo_candy > 0:
			summary.text += "\nArc kills %d   Combo +%d" % [state.chain_kills, state.combo_candy]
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
	result.text = "%s · %s" % [timing, outcome]
	if hit.get("chain_hits", 0) > 0:
		result.text = "Arc ×%d · %s" % [hit.chain_hits, outcome]
	if hit.get("combo_candy", 0) > 0:
		result.text += " +%d" % hit.combo_candy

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
	var main := level
	if main == null or main.assembly == null:
		return
	if event is InputEventMouseButton or event is InputEventScreenTouch:
		main.pointer_edge(event)
	if not event is InputEventKey or event.echo:
		return
	if event.pressed and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		main.return_to_menu()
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
	var overlay: Control = scroll if drawer.visible else scroll.get_v_scroll_bar()
	for control in [overlay, controls]:
		if control.is_visible_in_tree() and control.get_global_rect().has_point(pixel):
			return true
	return false

func _set_drawer_input(open: bool) -> void:
	scroll.mouse_filter = Control.MOUSE_FILTER_STOP if open else Control.MOUSE_FILTER_IGNORE

func dispatch(action: StringName) -> void:
	if action == &"review_debug":
		debug.visible = not debug.visible
	elif level != null:
		level.review_action(action)

func _process(_delta: float) -> void:
	var main := level
	if main == null:
		return
	var game = main.assembly
	if game == null:
		return
	game.monitor.logbook.poll()
	var state: Dictionary = game.survival.hud()
	var beat: Dictionary = game.bat.snapshot()
	flow.show_state(state, beat)
	if picker.visible or terminal.visible:
		return
	pause_button.text = "Resume" if get_tree().paused else "Pause"
	scroll.visible = drawer.visible or debug.visible
	flow.visible = true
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
	var links: PackedStringArray = game.survival.progression.active_links()
	debug.text = "\n".join([
		"History: %s  %s" % [game.monitor.logbook.status, game.monitor.source],
		"Tuning  %s" % game.monitor.logbook.tuning_id,
		"Synergies  —" if links.is_empty() else "Synergies\n" + "\n".join(links),
		"Arc hits %d   Kills %d   Combo +%d" % [state.chain_hits, state.chain_kills, state.combo_candy],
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
