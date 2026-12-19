extends Node3D

signal impact(center: Vector3)

const Shapes = preload("res://ToyShapes.gd")
@export_range(0.25, 2.0) var period := 0.65
@export_range(0.5, 4.0) var radius := 2.15
@export_range(5.0, 35.0) var response := 15.0
const REACH := 2.15
const HEIGHT := 0.72
var _guide: MeshInstance3D

var target := Vector3.ZERO
var _velocity := Vector3.ZERO
var _elapsed := 0.0
var _pivot := Node3D.new()
var _contact := Marker3D.new()
var _timing: MeshInstance3D


func build(art: Shapes) -> void:
	# The marker at the thickest part of the barrel defines the hit position.
	rotation.y = -0.55
	add_child(_pivot)
	_pivot.position = Vector3(REACH, HEIGHT, 0)
	_pivot.add_child(_contact)
	_contact.position.x = -REACH
	var wood := Node3D.new()
	_pivot.add_child(wood)
	wood.rotation.z = PI * 0.5
	art.tube(wood, Vector3(0, -0.18, 0), 0.14, 0.18, 0.18, "ff4752")
	art.tube(wood, Vector3(0, 0.25, 0), 0.78, 0.105, 0.115, "222251")
	for i in range(4):
		art.tube(wood, Vector3(0, 0.02 + i * 0.155, 0), 0.04, 0.12, 0.12, "27dace")
	art.tube(wood, Vector3(0, 1.17, 0), 1.1, 0.115, 0.275, "ffb647")
	art.tube(wood, Vector3(0, 2.12, 0), 0.83, 0.275, 0.29, "ffd573")
	art.oval(wood, Vector3(0, 2.53, 0), Vector3(0.58, 0.31, 0.58), "ffd573")
	for y in [1.78, 2.31]:
		art.tube(wood, Vector3(0, y, 0), 0.11, 0.298, 0.298, "fa3954")

	_guide = art.ring(self, radius, 0.03, "fffbd9")
	_guide.position.y = 0.075
	_guide.visible = false
	_timing = art.ring(self, 1.0, 0.041, "ffca29")
	_timing.position.y = 0.105
	_pose(0.0)


func set_radius_visible(enabled: bool) -> void:
	_guide.visible = enabled


func until_impact() -> float:
	return period - _elapsed


# Exact solution of the critically damped spring for a held pointer.
func _project(aim: Vector3, seconds: float) -> Vector3:
	var offset := position - aim
	return aim + (offset + (_velocity + offset * response) * seconds) * exp(-response * seconds)


func projected_center(aim: Vector2, seconds: float) -> Vector2:
	var point := _project(Vector3(aim.x, 0, aim.y), seconds)
	return Vector2(point.x, point.z)


func advance(delta: float) -> void:
	var next := _project(target, delta)
	var slope := _velocity + response * (position - target)
	_velocity = (_velocity - response * slope * delta) * exp(-response * delta)
	position = next
	_elapsed += delta
	if _elapsed + 0.000001 >= period:
		_elapsed = maxf(0, _elapsed - period)
		_pose(1.0)
		impact.emit(_contact.global_position)
	else:
		_pose(_elapsed / period)


func _pose(phase: float) -> void:
	# The barrel rebounds, draws back, then accelerates down to the marker.
	var lift := smoothstep(0.04, 0.85, phase)
	var drop := pow(clampf((phase - 0.85) / 0.15, 0.0, 1.0), 2)
	_pivot.rotation.z = -1.31 * (lift - drop)
	var guide := lerpf(0.24, radius, phase)
	_timing.scale = Vector3(guide, 1.0, guide)
