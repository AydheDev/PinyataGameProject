extends Control
## Plot only recorded observations. The adjacent table exposes exact values and counts.
var _points: Array = []
var _step := 30.0
var _is_time := true
var _caption := ""

func show_series(points: Array, step: float, caption: String, is_time := true) -> void:
	_points = points
	_step = step
	_caption = caption
	_is_time = is_time
	queue_redraw()

func _notification(what: int) -> void:
	if what in [NOTIFICATION_RESIZED, NOTIFICATION_THEME_CHANGED]:
		queue_redraw()

func _draw() -> void:
	var font := get_theme_font("font", "Label")
	var font_size := get_theme_font_size("font_size", "Label")
	var text := get_theme_color("font_color", "Label")
	var ink := get_theme_color("font_pressed_color", "Button")
	var guide := Color(text, 0.28)
	if _points.is_empty():
		draw_string(font, Vector2(6, font_size + 4), "No recorded observations for this metric", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, text)
		return
	var plot := Rect2(60, 8, maxf(1, size.x - 78), maxf(1, size.y - font_size - 18))
	var peak := 0.0
	var bottom := 0.0
	for point in _points:
		peak = maxf(peak, point.value)
		bottom = minf(bottom, point.value)
	if is_equal_approx(peak, bottom):
		peak = bottom + 1.0
	var time_span := maxf(_step, float(_points.back().from_s) + (_step if _is_time else 0.0))
	var y_end := plot.end.y
	for factor in [0.0, 0.5, 1.0]:
		var y := lerpf(y_end, plot.position.y, factor)
		draw_line(Vector2(plot.position.x, y), Vector2(plot.end.x, y), guide)
		draw_string(font, Vector2(0, y + font_size * 0.34), String.num(lerpf(bottom, peak, factor), 2), HORIZONTAL_ALIGNMENT_RIGHT, 54, font_size, text)
	var previous := Vector2.ZERO
	var last := -2 * _step
	for point in _points:
		var pos := Vector2(plot.position.x + plot.size.x * point.from_s / time_span,
			y_end - plot.size.y * (point.value - bottom) / (peak - bottom))
		if _is_time and is_equal_approx(point.from_s - last, _step):
			draw_line(previous, pos, ink, 2.0, true)
		draw_circle(pos, 3.0, ink, true, -1, true)
		previous = pos
		last = point.from_s
	draw_string(font, Vector2(plot.position.x, size.y - 2), _caption,
		HORIZONTAL_ALIGNMENT_LEFT, plot.size.x, font_size, text)
