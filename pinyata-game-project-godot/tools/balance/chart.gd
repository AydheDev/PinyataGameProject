extends Control
## Values are expressed in the units shown in the caption and hover text.
const UI = preload("res://tools/balance/design.gd")
var labels: Array = []
var values: Array = []
var heading := ""
var cap := 0.0
var hover := -1

func _ready() -> void:
	mouse_exited.connect(func():
		hover = -1
		queue_redraw())

func show_data(title: String, categories: Array, numbers: Array, maximum := 0.0) -> void:
	heading = title
	labels = categories
	values = numbers
	cap = maximum
	for value in values:
		cap = maxf(cap, value)
	hover = -1
	queue_redraw()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and not values.is_empty():
		hover = clampi(int((event.position.x - 8) / (size.x - 16) * values.size()), 0, values.size() - 1)
		tooltip_text = "%s   •   %s   %s" % [heading, labels[hover], UI.num(values[hover])]
		queue_redraw()

func _draw() -> void:
	var font := get_theme_default_font()
	draw_style_box(UI.box(UI.NIGHT, 0, 6), Rect2(Vector2.ZERO, size))
	draw_string(font, Vector2(10,18), heading, HORIZONTAL_ALIGNMENT_LEFT, size.x - 20, 13, UI.MUTED)
	if values.is_empty():
		return
	var cell := (size.x - 16) / values.size()
	var label_stride := maxi(1, ceili(26.0 / cell))
	for i in values.size():
		var x := 8 + cell * i
		var height: float = (size.y - 49) * values[i] / maxf(0.00001, cap)
		var color := UI.GOLD if hover == i else UI.MINT.lerp(UI.LILAC, i / float(values.size()))
		var width := minf(64, cell * 0.75)
		draw_rect(Rect2(x + (cell - width) / 2, size.y - 23 - height, width, height), color)
		if i % label_stride == 0:
			var space := cell * label_stride
			draw_string(font, Vector2(clampf(x + (cell - space) / 2, 0, size.x - space), size.y - 6), str(labels[i]), HORIZONTAL_ALIGNMENT_CENTER, space, 12, UI.INK)
