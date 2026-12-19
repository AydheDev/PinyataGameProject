extends CanvasLayer

const INK := Color("281b50")
const GOLD := Color("ffe56c")
const CREAM := Color("fff8dc")
const KEYS := {
	KEY_R: "restart", KEY_SPACE: "pause", KEY_P: "pause", KEY_F1: "debug",
	KEY_H: "radius", KEY_UP: "faster", KEY_DOWN: "slower",
	KEY_RIGHT: "more", KEY_LEFT: "less"
}

var _count := Label.new()
var _stats := Label.new()
var _hint := Label.new()
var _pause: Button
var _debug: Button
var _game: Node


func _box(color: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(18)
	box.set_content_margin_all(15)
	box.shadow_color = Color("30104966")
	box.shadow_offset = Vector2(0, 5)
	box.shadow_size = 2
	return box


func _button(parent: Control, title: String, action: String) -> Button:
	var button := Button.new()
	parent.add_child(button)
	button.focus_mode = Control.FOCUS_NONE
	button.text = title
	button.add_theme_font_size_override("font_size", 22)
	for state in ["normal", "hover", "pressed"]:
		button.add_theme_stylebox_override(state, _box(INK if state == "normal" else Color("503388")))
	button.pressed.connect(_action.bind(action))
	return button


func _label(label: Label, font_size: int, color: Color) -> void:
	add_child(label)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_stylebox_override("normal", _box(INK))
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)


func connect_controls(game: Node) -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_game = game
	_label(_count, 28, GOLD)
	_count.position = Vector2(24, 24)
	_label(_stats, 19, CREAM)
	_stats.position = Vector2(24, 110)
	_stats.visible = false
	_label(_hint, 22, CREAM)
	_hint.text = "Move or drag to aim   •   Auto swing"
	_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_hint.position.y -= 32
	var buttons := HBoxContainer.new()
	add_child(buttons)
	buttons.add_theme_constant_override("separation", 12)
	_debug = _button(buttons, "Stats", "debug")
	_pause = _button(buttons, "Pause", "pause")
	_button(buttons, "Restart", "restart")
	buttons.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	buttons.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	buttons.position += Vector2(-24, 24)


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and KEYS.has(event.keycode):
		get_viewport().set_input_as_handled()
		_action(KEYS[event.keycode])


func _action(action: String) -> void:
	if action == "debug":
		_stats.visible = not _stats.visible
		_debug.text = "Hide stats" if _stats.visible else "Stats"
	else:
		_game.review_action(action)


func refresh(game: Node, bat: Node, active: int) -> void:
	_count.text = "SMASHED   %02d" % game.smashed
	var paused := get_tree().paused
	_pause.text = "Resume" if paused else "Pause"
	_hint.visible = paused or game.smashed == 0
	_hint.text = "Paused" if paused else "Move or drag to aim   •   Auto swing"
	if game.forecast.is_empty():
		return
	var f: Dictionary = game.forecast
	_stats.text = "\n".join([
		"M01    /    %d FPS" % Engine.get_frames_per_second(),
		"%d active    %d escaped" % [active, game.missed],
		"",
		"%s" % f.status,
		"Belt HP         %.1f" % f.total,
		"Est. damage   %.1f" % f.damage,
		"Est. escape     %.1f%%" % (100 * f.fraction),
		"",
		"Belt      %.2f m/s" % game.belt_speed,
		"Spawn  ~%.2f s" % game.spawn_interval,
		"Bat       %.2f Hz" % (1.0 / bat.period),
		"Radius  %.2f m" % bat.radius,
		"",
		"↑ ↓    Belt speed",
		"← →   Density",
		"H       Hit radius",
		"F1      Stats",
		"Space   Pause",
		"R       Restart"
	])
