extends Control

const MINT := Color("#62f5c9")
const GOLD := Color("#ffcc61")
const MAX_THEFTS := 5

var timing := Label.new()
var theft_layer := Node2D.new()
var panel := PanelContainer.new()
var feedback := VBoxContainer.new()
@onready var machine = $CandyMachine
@onready var elapsed_time: Label = machine.elapsed

func _ready() -> void:
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", style(Color("#17283d"), 6))
	add_child(panel)
	add_child(theft_layer)
	theft_layer.process_mode = Node.PROCESS_MODE_PAUSABLE
	feedback.mouse_filter = Control.MOUSE_FILTER_IGNORE
	feedback.alignment = BoxContainer.ALIGNMENT_CENTER
	feedback.add_theme_constant_override("separation", 1)
	panel.add_child(feedback)
	feedback.add_child(timing)
	timing.mouse_filter = Control.MOUSE_FILTER_IGNORE
	timing.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	timing.clip_text = true
	timing.add_theme_font_size_override("font_size", 13)

func fit(screen: Vector2, footer: float, narrow: bool, rect: Rect2) -> void:
	machine.fit(screen, footer, narrow)
	panel.position = rect.position
	panel.size = rect.size

static func style(color: Color, margin: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(8)
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		box.set_content_margin(side, margin)
	return box

func show_final(seconds: float) -> void:
	machine.show_time(seconds)
	machine.show_final()
	panel.hide()
	theft_layer.hide()

func show_state(data: Dictionary, beat: Dictionary = {}) -> void:
	machine.show_values(data)
	machine.show_time(data.get("elapsed_s", 0.0))
	if beat.is_empty():
		timing.hide()
		return
	timing.show()
	var phase := "NEXT HIT %.2fs" % beat.next_impact_s
	var tint := Color.WHITE
	if beat.get("armed", false):
		phase = "ARMED"
		tint = MINT
	elif beat.get("late_open", false):
		phase = "LATE TAP %.2fs" % beat.get("post_left_s", 0.0)
		tint = Color("#c6a0ff")
	elif beat.next_impact_s <= beat.window_s:
		phase = "TAP NOW"
		tint = GOLD
	timing.text = phase
	timing.add_theme_color_override("font_color", tint)

func show_theft(exit_pixel: Vector2, kind: StringName, score_loss: int, reserve_loss: float) -> void:
	if theft_layer.get_child_count() >= MAX_THEFTS:
		var oldest := theft_layer.get_child(0)
		theft_layer.remove_child(oldest)
		oldest.queue_free()
	var root := Node2D.new()
	theft_layer.add_child(root)
	var inverse := get_global_transform_with_canvas().affine_inverse()
	var source: Vector2 = inverse * (machine.reserve.get_global_transform_with_canvas() * (machine.reserve.size * 0.5))
	var endpoint := (inverse * exit_pixel).clamp(Vector2(60, 42), (size - Vector2(64, 45)).max(Vector2(60, 42)))
	var colors := [Color("#fbbb63"), Color("#ff84a7"), Color("#a6f4dc")]
	if reserve_loss > 0:
		for i in 6:
			var candy := Polygon2D.new()
			candy.polygon = PackedVector2Array([Vector2(-8, 0), Vector2(0, -5), Vector2(8, 0), Vector2(0, 5)])
			candy.color = colors[i % colors.size()]
			root.add_child(candy)
			candy.position = source
			var tween := candy.create_tween()
			var bend := source.lerp(endpoint, 0.52) + Vector2(0, -20 - i * 7)
			tween.tween_property(candy, "position", bend, 0.15).set_delay(i * 0.022)
			tween.tween_property(candy, "position", endpoint, 0.20).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			tween.tween_callback(candy.hide)
	var loss := Label.new()
	loss.mouse_filter = Control.MOUSE_FILTER_IGNORE
	loss.text = "%s\n-%d score  |  -%s candy" % [String(kind).capitalize(), score_loss, String.num(reserve_loss, 2)]
	loss.add_theme_color_override("font_color", Color("#ffc291"))
	loss.add_theme_color_override("font_outline_color", Color("#282136"))
	loss.add_theme_constant_override("outline_size", 8)
	loss.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(loss)
	loss.position = endpoint - Vector2(loss.get_minimum_size().x * 0.5, 10)
	loss.position.x = clampf(loss.position.x, 2, maxf(2, size.x - loss.get_minimum_size().x - 2))
	var outro := root.create_tween()
	outro.tween_property(loss, "position:y", loss.position.y - 20, 0.58)
	outro.tween_property(root, "modulate:a", 0.0, 0.20)
	outro.tween_callback(root.queue_free)

func reset_theft() -> void:
	for child in theft_layer.get_children():
		theft_layer.remove_child(child)
		child.queue_free()
