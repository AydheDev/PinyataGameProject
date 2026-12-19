extends Node3D

const Shapes = preload("res://ToyShapes.gd")
const PAPER = preload("res://Paper.gdshader")
enum Animal { BIRD, DONKEY, TURTLE }
const COATS := [
	["ffda30", "ff7637", "40efd0"],
	["ff4780", "a556ff", "70ffcc"],
	["14bc86", "9ef436", "ffd036"],
]
const HEALTH := [0.5, 4.0, 6.0]
var weak := false
var animal: int
var radius: float
var velocity := Vector2.ZERO
var _health: float
var _maximum: float
var _paper := ShaderMaterial.new()
var _body := Node3D.new()
var _phase := 0.0
var _flinch := 0.0
var _size: float


static func spawn_radius(kind: int) -> float:
	return 0.81 * (0.87 + kind * 0.1)


func setup(art: Shapes, kind: int, facing: float, power: float = 1.0) -> void:
	animal = kind
	weak = animal == Animal.BIRD
	_maximum = HEALTH[kind] * sqrt(power)
	_health = _maximum
	_size = 0.87 + kind * 0.1
	radius = spawn_radius(kind)
	_phase = randf_range(0.0, TAU)
	var colors: Array = COATS[kind]
	_paper.shader = PAPER
	_paper.set_shader_parameter("primary", Color(colors[0]))
	_paper.set_shader_parameter("secondary", Color(colors[1]))
	_paper.set_shader_parameter("trim", Color(colors[2]))
	add_child(_body)
	_body.scale = Vector3.ONE * _size
	_body.rotation.y = -facing * 0.33

	if weak:
		_bird(art)
		return
	if animal == Animal.TURTLE:
		_turtle(art)
		return

	# A paper donkey with a striped back, tassel tail and oversized ears.
	art.oval(_body, Vector3(-0.11 * facing, 0.61, 0), Vector3(1.28, 0.93, 0.96), _paper)
	art.oval(_body, Vector3(-0.76 * facing, 0.63, -0.12), Vector3(0.22, 0.6, 0.25), colors[2]).rotation.z = -facing * 0.64
	for x in [-0.47, 0.24]:
		for z in [-0.25, 0.25]:
			art.box(_body, Vector3(x * facing, 0.24, z), Vector3(0.21, 0.41, 0.21), colors[1])
			art.box(_body, Vector3(x * facing, 0.09, z), Vector3(0.23, 0.15, 0.23), "392652")
	var head := Vector3(0.39 * facing, 1.0, 0.04)
	art.oval(_body, head, Vector3(0.8, 0.89, 0.8), _paper)
	art.oval(_body, head + Vector3(0, -0.05, 0.34), Vector3(0.65, 0.42, 0.46), "fff1c5")
	for side in [-1.0, 1.0]:
		var ear := head + Vector3(side * 0.28, 0.43, -0.30)
		art.oval(_body, ear, Vector3(0.25, 0.74, 0.3), colors[0]).rotation.z = -side * 0.26
		art.oval(_body, ear + Vector3(0, 0.05, 0.055), Vector3(0.14, 0.53, 0.22), colors[2]).rotation.z = -side * 0.26
		var eye := head + Vector3(side * 0.19, 0.26, 0.28)
		art.oval(_body, eye, Vector3(0.22, 0.26, 0.19), "fffcec")
		art.oval(_body, eye + Vector3(0, 0.034, 0.06), Vector3(0.137, 0.18, 0.15), "20163c")
		art.oval(_body, head + Vector3(side * 0.115, 0.018, 0.54), Vector3(0.063, 0.08, 0.05), "8c496a")


func _eyes(art: Shapes, center: Vector3) -> void:
	for side in [-1.0, 1.0]:
		var eye := center + Vector3(side * 0.17, 0, 0)
		art.oval(_body, eye, Vector3.ONE * 0.26, "fffcec")
		art.oval(_body, eye + Vector3(0, 0.065, 0.06), Vector3.ONE * 0.18, "24153f")
		art.oval(_body, eye + Vector3(0.03, 0.14, 0.09), Vector3.ONE * 0.06, "ffffff")


func _bird(art: Shapes) -> void:
	art.oval(_body, Vector3(0, 0.62, 0), Vector3(1.15, 1.1, 1.15), _paper)
	for side in [-1.0, 1.0]:
		var wing := art.oval(_body, Vector3(side * 0.56, 0.68, -0.1), Vector3(0.45, 0.33, 0.88), "25dedb")
		wing.rotation.z = side * 0.65
		wing.rotation.y = -side * 0.38
		art.oval(_body, Vector3(side * 0.21, 0.13, 0.31), Vector3(0.3, 0.19, 0.4), "ff9126")
		art.oval(_body, Vector3(side * 0.10, 1.11, -0.23), Vector3(0.17, 0.46, 0.28), "ff5454").rotation.z = -side * 0.5
	art.tube(_body, Vector3(0, 0.78, 0.67), 0.45, 0.23, 0.02, "ff8324").rotation.x = 1.24
	_eyes(art, Vector3(0, 0.97, 0.36))


func _turtle(art: Shapes) -> void:
	art.oval(_body, Vector3(0, 0.33, -0.12), Vector3(1.48, 0.36, 1.37), "ffdc3c")
	art.oval(_body, Vector3(0, 0.45, -0.12), Vector3(1.38, 0.97, 1.28), _paper)
	for side in [-1.0, 1.0]:
		for end_z in [-0.56, 0.35]:
			art.oval(_body, Vector3(side * 0.6, 0.23, end_z), Vector3(0.48, 0.35, 0.48), "5dda95")
	art.oval(_body, Vector3(0, 0.46, 0.65), Vector3(0.76, 0.71, 0.71), "5dda95")
	_eyes(art, Vector3(0, 0.70, 0.83))


func remaining_hp() -> float:
	return _health


func advance(delta: float, distance: float) -> void:
	_phase += delta * 7.0
	position += Vector3(velocity.x * delta, 0, distance + velocity.y * delta)
	velocity *= exp(-4.3 * delta)
	_flinch = maxf(0, _flinch - delta * 6.0)
	_body.position.y = 0.12 * absf(sin(_phase)) + 0.2 * _flinch
	_body.rotation.z = 0.095 * cos(_phase) + 0.25 * _flinch
	_body.scale.y = _size * (1.0 - 0.3 * _flinch)
	_paper.set_shader_parameter("flash", _flinch * _flinch)


func take_hit(amount: float, impulse: Vector2) -> bool:
	if amount <= 0.0 or _health <= 0.0:
		return false
	_health = 0.0 if weak else maxf(0, _health - amount)
	_paper.set_shader_parameter("damage", 1.0 - _health / _maximum)
	_flinch = 1.0
	velocity += impulse
	return _health <= 0.0
