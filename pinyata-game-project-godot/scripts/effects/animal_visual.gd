extends Node3D

const Shapes = preload("res://ToyShapes.gd")
static var shapes := Shapes.new()
static var sheets := {}
var paper := ShaderMaterial.new()
@export var kind: StringName
@export var torso: MeshInstance3D
var cardboard := ShaderMaterial.new()
var damage := 0.0
var peeling: Tween
var filling: Node3D
var body_pos: Vector3
var body_size: Vector3

func binding_errors() -> PackedStringArray:
	if torso == null:
		return PackedStringArray(["Assign the actor's damage Torso mesh."])
	return PackedStringArray()

func _init() -> void:
	paper.shader = preload("res://shaders/fringe.gdshader")
	cardboard.shader = preload("res://shaders/cardboard.gdshader")

func _ready() -> void:
	if torso != null:
		if torso.material_override is ShaderMaterial:
			paper = torso.material_override
		body_pos = torso.position
		body_size = torso.scale

func configure(species: StringName) -> void:
	if kind == species:
		return
	for child in get_children():
		remove_child(child)
		child.queue_free()
	filling = null
	kind = species
	set_damage(0)
	match species:
		&"bird": bird()
		&"turtle": turtle()
		&"donkey": donkey()

func set_damage(value: float, animate := false) -> void:
	if peeling and peeling.is_valid():
		peeling.kill()
	var previous := damage
	damage = clampf(value, 0, 1)
	paper.set_shader_parameter("previous_damage", previous)
	paper.set_shader_parameter("damage", damage)
	cardboard.set_shader_parameter("damage", damage)
	if damage > 0 and damage < 1 and not filling:
		_add_filling()
	if filling:
		filling.visible = damage > 0
	if animate and damage > previous and damage < 1:
		_set_fall(0.0)
		peeling = create_tween()
		peeling.tween_method(_set_fall, 0.0, 1.0, 0.39)
	else:
		_set_fall(1.0)

func _set_fall(t: float) -> void:
	paper.set_shader_parameter("fall", t)

func _add_filling() -> void:
	filling = Node3D.new()
	add_child(filling)
	filling.position = body_pos
	filling.scale = body_size
	shapes.oval(filling, Vector3.ZERO, Vector3.ONE * 0.91, "b57842").material_override = cardboard
	shapes.oval(filling, Vector3.ZERO, Vector3.ONE * 0.61, "672449")
	var colors := ["ff3385", "21eee4", "ffde36", "ad67ff", "ff6e22"]
	for i in 10:
		var angle := TAU * i / 10.0
		var pos := Vector3(cos(angle)*0.282, 0.18, sin(angle)*0.282)
		var sweet := shapes.oval(filling, pos, Vector3(0.21,0.19,0.15), colors[i%5])
		sweet.rotation.y = -angle + 0.45
	for i in 3:
		var angle := TAU * i / 3.0
		var pos := Vector3(cos(angle)*0.11, 0.31, sin(angle)*0.11)
		shapes.oval(filling, pos, Vector3(0.21,0.2,0.17), colors[i]).rotation.y = -angle

# Independent flared paper skirts overlap on an ellipsoid. Sixteen broad
# panels per skirt have staggered notches, folded edges and stepped colours.
func layered(pos: Vector3, dims: Vector3, palette: PackedStringArray, body := true) -> MeshInstance3D:
	# Only the torso sheds paper. Keep the face identifiable at low HP.
	if body:
		body_pos = pos
		body_size = dims
	var key := str(body) + ",".join(palette)
	if not sheets.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		const ROWS := 5
		const PANELS := 16
		for row in ROWS:
			for panel in PANELS:
				var angle := TAU * (panel + 0.5 + 0.27 * (row % 2)) / PANELS
				var threshold := 0.02 + 0.045 * ((panel * 7 + row * 3) % 9) + row * 0.115
				if row == 4 or not body:
					threshold = 2.0
				for half in 2:
					for corner in [0,2,1,2,3,1]:
						var lower: bool = corner >= 2
						var side: int = int(corner)%2
						var u := (panel+(half+side)*0.5+0.27*(row%2))/PANELS
						var fringe := 0.12 if (half+side)==1 else 0.025
						var v := clampf((row+(1.0+fringe if lower else -0.09))/ROWS,0,1)
						var lat := PI*v
						var flare := 1.065 if lower else 0.97
						var n := Vector3(cos(TAU*u)*sin(lat),cos(lat),sin(TAU*u)*sin(lat))
						var tint := Color(palette[row%palette.size()])
						st.set_color(tint.darkened(0.07*((panel+row)%3)))
						st.set_normal(n)
						st.set_uv(Vector2(u,v))
						st.set_uv2(Vector2(threshold, angle))
						st.add_vertex(Vector3(n.x*flare,n.y,n.z*flare)*0.5)
		sheets[key] = st.commit()
	return shapes.part(self,sheets[key],pos,dims,paper)

func oval(pos: Vector3,dims: Vector3,hex: String) -> MeshInstance3D:
	return shapes.oval(self,pos,dims,hex)

func eyes(center: Vector3,spread: float,r: float) -> void:
	for s in [-1,1]:
		var p := center+Vector3(s*spread,0,0)
		oval(p,Vector3.ONE*r,"fff3d7")
		oval(p+Vector3(0,r*0.24,r*0.30),Vector3.ONE*r*0.65,"292437")

func bird() -> void:
	layered(Vector3(0,0.52,0),Vector3(1.05,1.02,0.98),["ffd33c","ff9633","ff5963","ea397a","ff9834"])
	for s in [-1,1]:
		var wing := oval(Vector3(0.51*s,0.56,-0.04),Vector3(0.28,0.51,0.78),"22bbbe")
		wing.rotation.x = -0.34
	var beak := shapes.tube(self,Vector3(0,0.63,0.53),0.45,0.18,0.012,"ff9d20")
	beak.rotation.x = PI/2
	eyes(Vector3(0,0.80,0.35),0.22,0.23)

func donkey() -> void:
	layered(Vector3(0,0.71,-0.08),Vector3(0.94,1.0,1.45),["fc6686","ffbf41","27c5bf","5757b0","ea5586"])
	for s in [-1,1]:
		for z in [-0.5,0.33]:
			shapes.box(self,Vector3(s*0.29,0.23,z),Vector3(0.26,0.46,0.28),"6852a6")
		var ear := oval(Vector3(s*0.26,1.52,0.43),Vector3(0.25,0.83,0.26),"7547a0")
		ear.rotation.z = -s*0.25
		oval(ear.position+Vector3(0,0.04,0.09),Vector3(0.14,0.58,0.15),"ff9baa").rotation.z = ear.rotation.z
	layered(Vector3(0,1.03,0.49),Vector3(0.91,0.86,0.81),["a771dc","8861cd","7953ab"], false)
	oval(Vector3(0,0.89,0.90),Vector3(0.77,0.53,0.54),"ffcc94")
	for s in [-1,1]:
		oval(Vector3(s*0.14,1.07,1.03),Vector3(0.08,0.05,0.07),"98566a")
	eyes(Vector3(0,1.23,0.73),0.248,0.20)
	oval(Vector3(0,0.78,-0.94),Vector3(0.13,0.13,0.69),"554778").rotation.x = -0.38
	for i in range(-1,2):
		oval(Vector3(i*0.085,0.68,-1.23),Vector3(0.13,0.39,0.14),"f66595").rotation.z = i*0.24

func turtle() -> void:
	for s in [-1,1]:
		for z in [-0.46,0.43]:
			oval(Vector3(s*0.68,0.22,z),Vector3(0.59,0.26,0.42),"37ac94").rotation.y = s*0.48
	oval(Vector3(0,0.30,-0.09),Vector3(1.65,0.49,1.69),"ffc853")
	layered(Vector3(0,0.55,-0.11),Vector3(1.60,1.0,1.68),["ffe072","92c84c","37af83","268780","276b80"])
	oval(Vector3(0,0.44,0.86),Vector3(0.73,0.67,0.80),"69d79b")
	eyes(Vector3(0,0.65,1.02),0.22,0.22)

func show_spoiled() -> void:
	var mark := shapes.tube(self, Vector3.UP * (body_pos.y + body_size.y * 0.63), 0.07, 0.34, 0.34, "4b2358")
	for angle in [-PI / 4, PI / 4]:
		shapes.box(self, mark.position + Vector3.UP * 0.05, Vector3(0.50, 0.045, 0.11), "adf04d").rotation.y = angle
