extends Node3D

static var shapes := preload("res://ToyShapes.gd").new()
var lid := Node3D.new()
var shell := ShaderMaterial.new()

func configure(_kind: StringName) -> void:
	add_child(lid)
	lid.position.y = 0.82
	shell.shader = preload("res://shaders/prop.gdshader")
	# Ribbon-wrapped mint parcel with a raised ivory plus.
	shapes.box(self, Vector3.UP * 0.4, Vector3(0.94, 0.78, 0.94), "1a9996")
	for angle in [0.0, PI / 2]:
		shapes.box(self, Vector3.UP * 0.4, Vector3(0.21, 0.79, 0.96), "ffc14b").rotation.y = angle
	shapes.box(lid, Vector3.ZERO, Vector3(1.05, 0.18, 1.05), shell)
	for angle in [0.0, PI / 2]:
		shapes.box(lid, Vector3.UP * 0.115, Vector3(0.23, 0.07, 0.74), "fff9cc").rotation.y = angle

func set_damage(value: float, _animate := false) -> void:
	var wear := clampf(value, 0, 1)
	lid.rotation.z = -0.35 * wear
	lid.position.y = 0.82 + 0.12 * wear
	shell.set_shader_parameter("damage", wear)
