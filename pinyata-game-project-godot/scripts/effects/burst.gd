extends Node3D

## Optional meshes share the per-piece tint material. Empty slots use the original shapes.
@export var candy_mesh: Mesh
@export var paper_mesh: Mesh
@export var palette := PackedColorArray([Color("ff4e7a"), Color("29c6c4"), Color("ffd24e"), Color("aa80ee"), Color("ff843f")])
@export_range(0, 32) var paper_count := 8
var rng := RandomNumberGenerator.new()
var velocity := PackedVector3Array()
var positions := PackedVector3Array()
var rotations := PackedVector3Array()
var spin := PackedVector3Array()
var lifetime := PackedFloat32Array()
var batches: Array[MultiMesh] = []
var candy := 0
var age := 0.0
var last_death := 0.0
var bounce_count := 0

func batch(mesh: Mesh,count: int) -> void:
	var data := MultiMesh.new()
	data.transform_format = MultiMesh.TRANSFORM_3D
	data.use_colors = true
	data.mesh = mesh
	data.instance_count = count
	var node := MultiMeshInstance3D.new()
	node.multimesh = data
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.68
	node.material_override = mat
	add_child(node)
	batches.append(data)

func start(counts: Vector2i,times: Vector2, power := 1.0) -> void:
	candy = rng.randi_range(clampi(counts.x,15,30),clampi(maxi(counts.x,counts.y),15,30))
	var energy := clampf(power, 0.7, 2.0)
	if energy > 1:
		candy = mini(42, roundi(candy * energy))
	if candy_mesh == null:
		var sweet := CylinderMesh.new()
		sweet.radial_segments = 8
		sweet.top_radius = 0.105
		sweet.bottom_radius = 0.105
		sweet.height = 0.13
		candy_mesh = sweet
	batch(candy_mesh, candy)
	if paper_count > 0:
		if paper_mesh == null:
			var confetti := BoxMesh.new()
			confetti.size = Vector3(0.19,0.024,0.31)
			paper_mesh = confetti
		batch(paper_mesh, paper_count)
	for data in batches:
		for i in data.instance_count:
			var heading := rng.randf_range(0,TAU)
			var v := Vector3(cos(heading),0,sin(heading))*rng.randf_range(0.8,3.4)*energy
			v.y = rng.randf_range(2.3,5.0)*sqrt(energy)
			positions.append(Vector3.UP*rng.randf_range(0.35,0.62))
			velocity.append(v)
			rotations.append(Vector3(heading,0,heading))
			spin.append(Vector3(5,7,3)*rng.randf_range(-1.3,1.3))
			var life := rng.randf_range(clampf(times.x,1,2),clampf(maxf(times.x,times.y),1,2))
			lifetime.append(life)
			last_death = maxf(last_death,life)
			data.set_instance_color(i, Color.WHITE if palette.is_empty() else palette[rng.randi_range(0, palette.size() - 1)])
			data.set_instance_transform(i,Transform3D(Basis.IDENTITY,positions[-1]))

func _physics_process(delta: float) -> void:
	age += delta
	if age >= last_death:
		queue_free()
		return
	var index := 0
	for data in batches:
		for i in data.instance_count:
			var p := positions[index]
			var v := velocity[index]
			v.y -= 11.5*delta
			p += v*delta
			if p.y < 0.11:
				p.y = 0.11
				v.y = absf(v.y)*0.38
				v.x *= 0.73
				v.z *= 0.73
				bounce_count += 1
			positions[index] = p
			velocity[index] = v
			rotations[index] += spin[index]*delta
			var shrink := clampf((lifetime[index]-age)/0.25,0,1)
			var basis := Basis.from_euler(rotations[index]).scaled(Vector3.ONE*shrink)
			data.set_instance_transform(i,Transform3D(basis,p))
			index += 1
