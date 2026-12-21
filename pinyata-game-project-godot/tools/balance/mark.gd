extends Control
const Design = preload("res://tools/balance/design.gd")

func _draw() -> void:
	draw_style_box(Design.box(Design.MINT, 0, 9), Rect2(Vector2.ZERO, size))
	for i in 3:
		var y := size.y * 0.5 + 7 * (i - 1)
		draw_line(Vector2(8, y), Vector2(size.x - 8, y), Design.NIGHT, 2, true)
		draw_circle(Vector2([14, 23, 17][i], y), 3.3, Design.NIGHT, true, -1, true)
