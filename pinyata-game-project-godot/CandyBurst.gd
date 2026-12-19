extends Node3D

const Shapes = preload("res://ToyShapes.gd")
const COLORS := ["ff356a", "fe8b24", "fff451", "46ffc0", "47c7ff", "dd63ff"]
const DURATION := 1.05

var _pieces: Array[Node3D] = []
var _speeds: Array[Vector3] = []
var _age := 0.0


func scatter(art: Shapes) -> void:
	for i in range(18):
		var piece := Node3D.new()
		add_child(piece)
		piece.position.y = 0.85
		var color: String = COLORS[i % COLORS.size()]
		if i % 3 == 0:
			art.oval(piece, Vector3.ZERO, Vector3(0.31, 0.26, 0.26), color)
			for side in [-1.0, 1.0]:
				var twist := art.tube(piece, Vector3(side * 0.18, 0, 0), 0.15, 0.035, 0.12, color)
				twist.rotation.z = -side * PI * 0.5
		else:
			art.box(piece, Vector3.ZERO, Vector3(0.12, 0.055, 0.24), color)
		var angle := TAU * float(i) / 18.0 + randf_range(-0.15, 0.15)
		var speed := randf_range(1.5, 4.8)
		var launch := Vector3(cos(angle) * speed, randf_range(3, 7), sin(angle) * speed)
		_pieces.append(piece)
		_speeds.append(launch)


func _process(delta: float) -> void:
	_age += delta
	if _age >= DURATION:
		queue_free()
		return
	var size := 1.0 - smoothstep(0.55, DURATION, _age)
	for i in range(_pieces.size()):
		var piece := _pieces[i]
		var speed := _speeds[i]
		speed.y -= 21.0 * delta
		piece.position += speed * delta
		if piece.position.y < 0.11:
			piece.position.y = 0.11
			speed.y = absf(speed.y) * 0.43
		_speeds[i] = speed
		piece.rotation += Vector3(7, 4, 9 + i) * delta
		piece.scale = Vector3.ONE * maxf(0.001, size)
