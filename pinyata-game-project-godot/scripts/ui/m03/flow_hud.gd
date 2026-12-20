extends Control

const MINT := Color("#62f5c9")
const GOLD := Color("#ffcc61")
const PINK := Color("#ff83d0")
var flow := Label.new()
var stats := Label.new()
var timing := Label.new()
var reserve := HBoxContainer.new()
var base := ProgressBar.new()
var overflow := ProgressBar.new()
var xp := ProgressBar.new()
var trigger := Label.new()
var overflow_build := style(GOLD, 4)
var overflow_burn := style(PINK, 4)
var was_overdrive := false
var trigger_tween: Tween
var theft_layer := Node2D.new()
var panel := PanelContainer.new()
var groups := BoxContainer.new()
var feedback := VBoxContainer.new()
var compact := false
var tight := false
@onready var elapsed_time: Label = %ElapsedTime
const MAX_THEFTS := 5

func _ready() -> void:
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var background := style(Color("#222539"), 8)
	background.content_margin_top = 4
	background.content_margin_bottom = 4
	panel.add_theme_stylebox_override("panel", background)
	add_child(panel)
	add_child(theft_layer)
	theft_layer.process_mode = Node.PROCESS_MODE_PAUSABLE
	groups.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(groups)
	var candy := VBoxContainer.new()
	var progress := VBoxContainer.new()
	for group in [candy, progress, feedback]:
		group.mouse_filter = Control.MOUSE_FILTER_IGNORE
		group.alignment = BoxContainer.ALIGNMENT_CENTER
		group.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		group.add_theme_constant_override("separation", 2)
		groups.add_child(group)
	progress.size_flags_stretch_ratio = 1.3
	candy.add_child(flow)
	candy.add_child(trigger)
	candy.add_child(reserve)
	progress.add_child(stats)
	stats.add_theme_constant_override("line_spacing", 0)
	progress.add_child(xp)
	feedback.add_child(timing)
	for child in [flow, reserve, stats, xp, timing, trigger]:
		child.mouse_filter = Control.MOUSE_FILTER_IGNORE
	reserve.add_child(base)
	reserve.add_child(overflow)
	for bar in [base, overflow, xp]:
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.max_value = 1
		bar.step = 0
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0, 6 if bar == xp else 9)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.add_theme_stylebox_override("background", style(Color("#45475f"), 4))
	base.add_theme_stylebox_override("fill", style(MINT, 4))
	xp.add_theme_stylebox_override("fill", style(Color("#b9a1ff"), 4))
	for label in [flow, stats, timing, trigger]:
		label.clip_text = true
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	trigger.text = "OVERDRIVE!"
	trigger.modulate = Color(PINK, 0)
	trigger.hide()

func fit(rect: Rect2, stacked: bool, result: Label) -> void:
	groups.vertical = stacked
	var gap := 6 if stacked else 12
	if groups.get_theme_constant("separation") != gap:
		groups.add_theme_constant_override("separation", gap)
	compact = rect.size.x < (240 if stacked else 775)
	var font := 13 if compact else 14
	tight = rect.size.x < 555 and not stacked
	if tight:
		font = 12
	for label in [flow, stats, timing, trigger, result]:
		if label.get_theme_font_size("font_size") != font:
			label.add_theme_font_size_override("font_size", font)
	panel.position = rect.position
	panel.size = rect.size

static func style(color: Color, margin: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(8)
	if margin > 4:
		for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
			box.set_content_margin(side, margin)
	return box

func show_elapsed(seconds: float) -> void:
	var whole_seconds := floori(maxf(seconds, 0.0))
	var formatted := "%02d:%02d" % [floori(whole_seconds / 60.0), whole_seconds % 60]
	if elapsed_time.text != formatted:
		elapsed_time.text = formatted

func show_state(data: Dictionary, beat: Dictionary = {}) -> void:
	show_elapsed(data.get("elapsed_s", 0.0))
	var fraction := clampf(data.fraction, 0, 2)
	var active: bool = data.overdrive
	base.value = minf(fraction, 1)
	overflow.value = maxf(0, fraction - 1)
	overflow.add_theme_stylebox_override("fill", overflow_burn if active else overflow_build)
	var stage := "Overdrive" if active else ("Overflow" if fraction > 1 else "Candy")
	if compact:
		stage = "OD" if active else "Candy"
	flow.text = "%s %d%% −%.0f/s" % [stage, roundi(fraction * 100), data.drain_per_s]
	if active and not was_overdrive:
		if trigger_tween and trigger_tween.is_valid():
			trigger_tween.kill()
		flow.hide()
		trigger.show()
		trigger.modulate.a = 1
		trigger_tween = create_tween()
		trigger_tween.tween_property(trigger, "modulate:a", 0.0, 0.25).set_delay(0.65)
		trigger_tween.tween_callback(trigger.hide)
		trigger_tween.tween_callback(flow.show)
	was_overdrive = active
	var earned: int = data.xp - data.level_floor
	var needed := maxi(1, data.next_level_xp - data.level_floor)
	stats.text = "Score %d   ·   Lv %d\nEarned XP %d   ·   %d/%d" % [data.score, data.level, data.xp, earned, needed]
	if compact:
		stats.text = "Score %d   Lv %d\nXP %d   %d/%d" % [data.score, data.level, data.xp, earned, needed]
	if tight:
		stats.text = "Score %d · Lv %d\nXP %d" % [data.score, data.level, data.xp]
	xp.value = float(earned) / needed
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
	timing.text = phase if compact else "SMASH  ·  %s" % phase
	timing.add_theme_color_override("font_color", tint)

func show_theft(exit_pixel: Vector2, kind: StringName, score_loss: int, reserve_loss: float) -> void:
	if theft_layer.get_child_count() >= MAX_THEFTS:
		var oldest := theft_layer.get_child(0)
		theft_layer.remove_child(oldest)
		oldest.queue_free()
	var root := Node2D.new()
	theft_layer.add_child(root)
	var inverse := get_global_transform_with_canvas().affine_inverse()
	var source := inverse * (reserve.get_global_transform_with_canvas() * (reserve.size * 0.5))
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
