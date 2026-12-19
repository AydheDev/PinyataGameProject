extends Node3D
## Removed automatically when the Systems assembly exists.
var camera := Camera3D.new()
var marker := MeshInstance3D.new()

func setup(main: Node) -> void:
	var belt := MeshInstance3D.new()
	var slab := BoxMesh.new()
	slab.size = Vector3(main.settings.belt_width, 0.4, main.settings.belt_length)
	var belt_paint := StandardMaterial3D.new()
	belt_paint.albedo_color = Color("267782")
	slab.material = belt_paint
	belt.mesh = slab
	belt.position.y = -0.2
	add_child(belt)
	var ring := TorusMesh.new()
	ring.outer_radius = main.settings.impact_radius
	ring.inner_radius = ring.outer_radius * 0.96
	marker.mesh = ring
	marker.position.y = 0.06
	add_child(marker)
	marker.hide()
	main.radius_changed.connect(marker.set_visible)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-60, -20, 0)
	add_child(light)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.position = Vector3(0, 19, 14)
	add_child(camera)
	camera.look_at(Vector3.ZERO)
	var fit := func():
		var size := get_viewport().get_visible_rect().size
		camera.size = maxf(main.settings.belt_length + 2, (main.settings.belt_width + 2) * size.y / maxf(size.x, 1))
	fit.call()
	get_viewport().size_changed.connect(fit)
