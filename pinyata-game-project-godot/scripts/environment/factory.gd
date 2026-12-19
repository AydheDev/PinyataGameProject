extends Node3D

const Settings = preload("res://scripts/core/settings.gd")
var settings: Settings
var surface := ShaderMaterial.new()
var render: Camera3D
var stable: Camera3D
var usable_bounds: Rect2
var spawn_plane: Plane
var exit_plane: Plane
var travel := 0.0
var remaining := 0.0
var amplitude := 0.0
@export_range(0, 0.1) var beat_m := 0.021
@export_range(0, 0.1) var useful_m := 0.009
@export_range(0, 0.1) var kill_m := 0.018
var external_feedback := false
var phase := 0.0
var drive_mix := 0.0
var factory_light: DirectionalLight3D
var factory_sky: Environment
var tile := ShaderMaterial.new()
var agitators: Array[MeshInstance3D] = []
var enamel: StandardMaterial3D

func setup(main: Node) -> void:
	settings = main.settings
	var w := settings.belt_width
	var l := settings.belt_length
	usable_bounds = Rect2(-w/2,-l/2,w,l)
	spawn_plane = Plane(Vector3.BACK,-l/2)
	exit_plane = Plane(Vector3.BACK,l/2)
	surface.shader = preload("res://shaders/conveyor.gdshader")
	box(Vector3(0,-0.25,0),Vector3(w,0.5,l),surface)
	var cream := paint("ffdf9b")
	enamel = paint("e94e69")
	var navy := paint("30546c")
	box(Vector3(0,-0.65,0),Vector3(w+0.64,0.65,l+0.15),navy)
	for side in [-1,1]:
		var x: float = side*(w/2+0.18)
		box(Vector3(x,-0.11,0),Vector3(0.36,0.38,l+0.5),cream)
		box(Vector3(x,-0.32,0),Vector3(0.41,0.15,l+0.45),enamel)
		for i in range(4):
			box(Vector3(x,-1.02,l*(i/3.0-0.5)),Vector3(0.40,1.48,0.44),navy)
		# Enamel candy vats flank the belt intake.
		for i in range(4):
			cylinder(Vector3(side*(w/2+2.4),-1.5+i*0.44,-l/2+1.8),1.12,0.46,[navy,enamel,cream,enamel][i])
		var drum := cylinder(Vector3(0,-0.25,side*l/2),0.25,w,enamel)
		drum.rotation.z = PI/2
		for i in range(1,ceili(w)):
			var band := cylinder(Vector3(i-w/2,-0.25,side*l/2),0.256,0.32,cream)
			band.rotation.z = PI/2
		# Lid and agitator on the mixing vat.
		var vat := Vector3(side*(w/2+2.4),0.12,-l/2+1.8)
		cylinder(vat,0.86,0.15,cream)
		cylinder(vat+Vector3.UP*0.18,0.22,0.3,navy)
		agitators.append(box(vat+Vector3.UP*0.34,Vector3(1.14,0.11,0.16),enamel))
	tile.shader = preload("res://shaders/tile.gdshader")
	box(Vector3(0,-1.9,0),Vector3(500,0.3,500),tile)
	var light := DirectionalLight3D.new()
	factory_light = light
	add_child(light)
	light.rotation_degrees = Vector3(-58,-32,0)
	light.light_color = Color("fff1de")
	light.shadow_enabled = true
	var world := WorldEnvironment.new()
	var env := Environment.new()
	factory_sky = env
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("83cabb")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("fff5ef")
	env.ambient_light_energy = 0.48
	world.environment = env
	add_child(world)
	render = Camera3D.new()
	stable = Camera3D.new()
	add_child(render)
	add_child(stable)
	render.make_current()
	get_viewport().size_changed.connect(refit)
	refit()

func paint(hex: String) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(hex)
	return m

func part(mesh: Mesh,pos: Vector3,m: Material) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	item.mesh = mesh
	item.material_override = m
	item.position = pos
	add_child(item)
	return item

func cylinder(pos: Vector3,r: float,h: float,m: Material) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = r
	mesh.bottom_radius = r
	mesh.height = h
	return part(mesh,pos,m)

func box(pos: Vector3,dims: Vector3,m: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = dims
	return part(mesh,pos,m)

func refit() -> void:
	var size_px := get_viewport().get_visible_rect().size
	var tilt := deg_to_rad(54)
	# Look from -X so the belt's +Z travel projects to screen right.
	var height := (settings.belt_width+2)*sin(tilt)+3.2*cos(tilt)
	for cam: Camera3D in [render,stable]:
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		cam.keep_aspect = Camera3D.KEEP_HEIGHT
		cam.size = maxf(height,(settings.belt_length+2.2)*size_px.y/maxf(1,size_px.x))
		cam.position = Vector3(-cos(tilt),sin(tilt),0)*90+Vector3.UP*0.65
		cam.rotation = Vector3(-tilt,-PI/2,0)

func stable_camera() -> Camera3D:
	return stable

func envelope() -> float:
	return amplitude*smoothstep(0,settings.shake_duration,remaining)

func shake(excess: float) -> void:
	if excess > 0:
		amplitude = minf(settings.shake_limit_m,envelope()+excess*settings.shake_m_per_excess)
		remaining = settings.shake_duration

func contact_shake(useful: float, kills: int, excess: float) -> void:
	var kick := beat_m + useful_m * maxf(0, useful) + kill_m * maxi(0, kills)
	kick += settings.shake_m_per_excess * maxf(0, excess)
	amplitude = minf(settings.shake_limit_m, envelope() + kick)
	remaining = settings.shake_duration
	phase = 0.015
	advance_shake(0)

func reset_shake() -> void:
	amplitude = 0
	remaining = 0
	advance_shake(0)

func advance(delta: float) -> void:
	travel = fposmod(travel+delta*settings.belt_speed,1.25)
	surface.set_shader_parameter("travel",travel)
	if not external_feedback:
		advance_shake(delta)

func advance_shake(delta: float) -> void:
	remaining = maxf(0,remaining-delta)
	phase = fmod(phase+delta,TAU)
	var offset := Vector2(sin(phase*95),sin(phase*126)).limit_length(1)*envelope()
	render.h_offset = offset.x
	render.v_offset = offset.y

func present_beat(delta: float, beat_phase: float, active: bool) -> void:
	drive_mix = move_toward(drive_mix, 1.0 if active else 0.0, maxf(0, delta) * 3.5)
	var pulse := (1.0 + cos(beat_phase * TAU)) * 0.5
	var glow := drive_mix * (0.68 + pulse * 0.32)
	surface.set_shader_parameter("drive", glow)
	tile.set_shader_parameter("drive", glow)
	factory_light.light_energy = 1.0 + glow * 0.24
	factory_light.light_color = Color("fff1de").lerp(Color("ffbaf1"), glow * 0.6)
	factory_sky.background_color = Color("83cabb").lerp(Color("754fa5"), drive_mix)
	enamel.albedo_color = Color("e94e69").lerp(Color("ff89e5"), glow)
	for i in agitators.size():
		# A periodic rock follows the beat without accumulating drift on pause.
		agitators[i].rotation.y = sin(beat_phase * TAU + i * PI) * drive_mix * 0.8

func reset_beat() -> void:
	drive_mix = 0
	present_beat(0, 0, false)

func projected_belt_rect() -> Rect2:
	var first := true
	var bounds := Rect2()
	for x in [usable_bounds.position.x, usable_bounds.end.x]:
		for z in [usable_bounds.position.y, usable_bounds.end.y]:
			var pixel := stable.unproject_position(Vector3(x, 0, z))
			bounds = Rect2(pixel, Vector2.ZERO) if first else bounds.expand(pixel)
			first = false
	return bounds
