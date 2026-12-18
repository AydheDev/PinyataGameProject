extends Node3D

const Shapes = preload("res://ToyShapes.gd")
const PAPER = preload("res://Paper.gdshader")
const COATS := [
	["ff5287", "ff9f20", "fff783"],
	["20e4bc", "347aff", "edff63"],
	["bf6aff", "ff4a7b", "ffcf34"],
]
const HEALTH := [2.0, 4.0, 6.0]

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


func setup(art: Shapes, kind: int, facing: float) -> void:
	_maximum = HEALTH[kind]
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
		var ear := head + Vector3(side * 0.24, 0.45, -0.1)
		art.oval(_body, ear, Vector3(0.21, 0.61, 0.21), colors[0]).rotation.z = -side * 0.26
		art.oval(_body, ear + Vector3(0, 0.05, 0.055), Vector3(0.12, 0.42, 0.14), colors[2]).rotation.z = -side * 0.26
		var eye := head + Vector3(side * 0.178, 0.19, 0.28)
		art.oval(_body, eye, Vector3(0.22, 0.26, 0.19), "fffcec")
		art.oval(_body, eye + Vector3(0, 0.034, 0.06), Vector3(0.137, 0.18, 0.15), "20163c")
		art.oval(_body, head + Vector3(side * 0.115, 0.018, 0.54), Vector3(0.063, 0.08, 0.05), "8c496a")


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
	_health = maxf(0, _health - amount)
	_paper.set_shader_parameter("damage", 1.0 - _health / _maximum)
	_flinch = 1.0
	velocity += impulse
	return _health <= 0.0
