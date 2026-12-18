extends Node3D

signal impact(center: Vector3)

const Shapes = preload("res://ToyShapes.gd")
const PERIOD := 0.82
const REACH := 2.15
const HEIGHT := 0.72
const FULL_RADIUS := 0.82
const RADIUS := 2.15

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

	art.ring(self, RADIUS, 0.038, "fffbd9").position.y = 0.075
	_timing = art.ring(self, 1.0, 0.041, "ffca29")
	_timing.position.y = 0.105
	_pose(0.0)


func advance(delta: float) -> void:
	# Damped spring keeps inertia even when the pointer jumps across the belt.
	_velocity += (target - position) * 195.0 * delta
	_velocity *= exp(-19.0 * delta)
	position += _velocity * delta
	_elapsed += delta
	if _elapsed >= PERIOD:
		_elapsed -= PERIOD
		_pose(1.0)
		impact.emit(_contact.global_position)
	else:
		_pose(_elapsed / PERIOD)


func _pose(phase: float) -> void:
	var lift := smoothstep(0.0, 0.33, phase)
	var drop := smoothstep(0.74, 1.0, phase)
	_pivot.rotation.z = -1.24 * (lift - drop)
	var guide := lerpf(FULL_RADIUS, RADIUS, phase)
	_timing.scale = Vector3(guide, 1.0, guide)
