extends RefCounted
## Shared primitives for the factory, toys and candy. Mesh dimensions are
## applied to the instance so that identical shapes share one resource.

var _meshes := {}
var _paints := {}


func paint(hex: String) -> StandardMaterial3D:
	if not _paints.has(hex):
		var material := StandardMaterial3D.new()
		material.albedo_color = Color.from_string(hex, Color.WHITE)
		material.roughness = 0.72
		_paints[hex] = material
	return _paints[hex]


func part(parent: Node3D, mesh: Mesh, pos: Vector3, size: Vector3, finish: Variant) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	piece.mesh = mesh
	if finish is Material:
		piece.material_override = finish
	else:
		piece.material_override = paint(str(finish))
	parent.add_child(piece)
	piece.position = pos
	piece.scale = size
	return piece


func box(parent: Node3D, pos: Vector3, size: Vector3, finish: Variant) -> MeshInstance3D:
	if not _meshes.has("box"):
		_meshes["box"] = BoxMesh.new()
	return part(parent, _meshes["box"], pos, size, finish)


func oval(parent: Node3D, pos: Vector3, size: Vector3, finish: Variant) -> MeshInstance3D:
	if not _meshes.has("oval"):
		var sphere := SphereMesh.new()
		sphere.radial_segments = 12
		sphere.rings = 7
		_meshes["oval"] = sphere
	return part(parent, _meshes["oval"], pos, size, finish)


func tube(parent: Node3D, pos: Vector3, height: float, bottom: float, top: float, finish: Variant) -> MeshInstance3D:
	var key := Vector2(bottom, top)
	if not _meshes.has(key):
		var cylinder := CylinderMesh.new()
		cylinder.radial_segments = 14
		cylinder.bottom_radius = bottom
		cylinder.top_radius = top
		cylinder.height = 1.0
		_meshes[key] = cylinder
	return part(parent, _meshes[key], pos, Vector3(1, height, 1), finish)


func ring(parent: Node3D, radius: float, thickness: float, finish: Variant) -> MeshInstance3D:
	var key := "ring-%s-%s" % [radius, thickness]
	if not _meshes.has(key):
		var torus := TorusMesh.new()
		torus.inner_radius = radius - thickness
		torus.outer_radius = radius + thickness
		torus.rings = 64
		torus.ring_segments = 8
		_meshes[key] = torus
	var result := part(parent, _meshes[key], Vector3.ZERO, Vector3.ONE, finish)
	result.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return result
