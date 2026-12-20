extends Node3D

static var shapes := preload("res://ToyShapes.gd").new()
@export var lid: Node3D
@export var cover: MeshInstance3D
var rest_height: float
var rest_basis: Basis
var shell := ShaderMaterial.new()

func binding_errors() -> PackedStringArray:
	if lid == null or cover == null:
		return PackedStringArray(["Assign the parcel Lid and Cover nodes."])
	return PackedStringArray()

func _ready() -> void:
	if lid != null:
		rest_basis = lid.basis
		rest_height = lid.position.y
		if cover != null and cover.material_override is ShaderMaterial:
			shell = cover.material_override

func configure(_kind: StringName) -> void:
	if lid != null:
		return
	lid = Node3D.new()
	add_child(lid)
	rest_basis = lid.basis
	lid.position.y = 0.82
	rest_height = lid.position.y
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
	lid.basis = rest_basis * Basis(Vector3.BACK, -0.35 * wear)
	lid.position.y = rest_height + 0.12 * wear
	shell.set_shader_parameter("damage", wear)
