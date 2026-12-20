extends Node3D
## Binds a saved map once at launch. Simulation coordinates are metres on
## the deck's top face, with +Z pointing from the entrance to the exit.

const AimProjection = preload("res://scripts/environment/aim_projection.gd")
const Settings = preload("res://scripts/core/settings.gd")
const Mixer = preload("res://scenes/environment/components/scenery/mixer_vat.gd")
const Floor = preload("res://scenes/environment/components/scenery/factory_floor.gd")

@export_group("Map")
@export var deck: MeshInstance3D
## Fixed distance from either end of the physical mesh to the play boundary.
@export_range(0, 2, 0.01, "suffix:m") var end_margin := 0.25
@export var render: Camera3D
@export var factory_light: DirectionalLight3D
@export var sky_node: WorldEnvironment

@export_group("Shake")
@export_range(0, 0.1) var beat_m := 0.021
@export_range(0, 0.1) var useful_m := 0.009
@export_range(0, 0.1) var kill_m := 0.018

var settings: Settings
var surface: ShaderMaterial
var stable: AimProjection
var belt_transform := Transform3D.IDENTITY
var usable_bounds: Rect2
var spawn_plane: Plane
var exit_plane: Plane
var travel := 0.0
var remaining := 0.0
var amplitude := 0.0
var external_feedback := false
var phase := 0.0
var drive_mix := 0.0
var factory_sky: Environment
var mixers: Array[Mixer] = []
var floors: Array[Floor] = []
var trim_colors: Dictionary[StandardMaterial3D, Color] = {}

func setup(main: Node, use_balance_size := false) -> bool:
	if deck == null or not deck.mesh is BoxMesh:
		push_error("Map requires a Deck reference with a BoxMesh. Assign the moving surface on the map node.")
		return false
	if render == null:
		push_error("Map requires a Render camera. Assign the level's Camera3D on the map node.")
		return false
	settings = main.settings
	var axes := deck.global_basis
	var scale_m := axes.get_scale()
	if axes.determinant() <= 0 or not axes.orthonormalized().scaled_local(scale_m).is_equal_approx(axes):
		push_error("The deck needs positive scale and perpendicular axes. Remove mirroring or parent shear.")
		return false
	if use_balance_size:
		_use_balance_size(scale_m)
	var size: Vector3 = deck.mesh.size * scale_m
	if size.z <= 2.0 * end_margin or size.x <= 0:
		push_error("Deck length must exceed both end margins and the deck width must be positive.")
		return false
	# Rotation introduces float noise in basis lengths. A rigid move must
	# preserve the run's timing and diagnostic tuning identity.
	settings.belt_width = roundf(size.x * 100000.0) / 100000.0
	settings.belt_length = roundf((size.z - 2.0 * end_margin) * 100000.0) / 100000.0
	var dimensions := Vector2(settings.belt_width, settings.belt_length)
	usable_bounds = Rect2(-dimensions * 0.5, dimensions)
	belt_transform = Transform3D(axes.orthonormalized(), deck.to_global(Vector3.UP * deck.mesh.size.y * 0.5))
	spawn_plane = belt_transform * Plane(Vector3.BACK, usable_bounds.position.y)
	exit_plane = belt_transform * Plane(Vector3.BACK, usable_bounds.end.y)

	var paint := deck.get_active_material(0) as ShaderMaterial
	if paint != null and paint.shader != null:
		surface = paint.duplicate()
		deck.material_override = surface
		surface.set_shader_parameter("metres_per_unit", Vector2(scale_m.x, scale_m.z))
	else:
		push_warning("Deck has no scrolling shader. Assign conveyor.gdshader to animate the surface.")
	_bind_scenery(main if main.is_ancestor_of(self) else self)
	if factory_light != null:
		base_energy = factory_light.light_energy
		base_light = factory_light.light_color
	if sky_node != null and sky_node.environment != null:
		factory_sky = sky_node.environment.duplicate()
		sky_node.environment = factory_sky
		base_sky = factory_sky.background_color

	stable = AimProjection.new()
	stable.bind(render)
	return true

func _bind_scenery(map_root: Node) -> void:
	# Scope discovery to this level, including newly placed and duplicated props.
	for item in map_root.find_children("*", "Node3D", true, false):
		if item is Mixer:
			mixers.append(item)
		elif item is Floor:
			floors.append(item)
		elif item is MeshInstance3D and item.is_in_group("conveyor_trim") and item.mesh != null:
			var paint := item.get_active_material(0) as StandardMaterial3D
			if paint != null:
				var local := paint.duplicate() as StandardMaterial3D
				item.material_override = local
				trim_colors[local] = local.albedo_color

# Optional balance override for test fixtures and archived comparisons.
# Authored maps leave this disabled. Only private runtime resources are resized.
func _use_balance_size(scale_m: Vector3) -> void:
	var original: Vector3 = deck.mesh.size
	var target := Vector3(settings.belt_width / scale_m.x, original.y,
		(settings.belt_length + 2.0 * end_margin) / scale_m.z)
	if original.is_equal_approx(target):
		return
	deck.mesh = deck.mesh.duplicate()
	deck.mesh.size = target
	var ratio := target / original
	for piece in deck.get_children():
		if piece is Node3D:
			piece.position *= ratio
			piece.scale *= ratio

var base_energy: float
var base_light: Color
var base_sky: Color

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
	if surface != null:
		surface.set_shader_parameter("travel",travel)
	if not external_feedback:
		advance_shake(delta)

func advance_shake(delta: float) -> void:
	remaining = maxf(0,remaining-delta)
	phase = fmod(phase+delta,TAU)
	var offset := Vector2(sin(phase*95),sin(phase*126)).limit_length(1)*envelope()
	stable.apply_shake(offset)

func present_beat(delta: float, beat_phase: float, active: bool) -> void:
	drive_mix = move_toward(drive_mix, 1.0 if active else 0.0, maxf(0, delta) * 3.5)
	var pulse := (1.0 + cos(beat_phase * TAU)) * 0.5
	var glow := drive_mix * (0.68 + pulse * 0.32)
	if surface != null:
		surface.set_shader_parameter("drive", glow)
	if is_instance_valid(factory_light):
		factory_light.light_energy = base_energy * (1.0 + glow * 0.24)
		factory_light.light_color = base_light.lerp(Color("ffbaf1"), glow * 0.6)
	if factory_sky != null:
		factory_sky.background_color = base_sky.lerp(Color("754fa5"), drive_mix)
	for paint in trim_colors:
		paint.albedo_color = trim_colors[paint].lerp(Color("ff89e5"), glow)
	for floor_prop in floors:
		if is_instance_valid(floor_prop):
			floor_prop.present_overdrive(glow)
	for mixer in mixers:
		if is_instance_valid(mixer):
			mixer.present_overdrive(beat_phase, drive_mix, glow)

func reset_beat() -> void:
	drive_mix = 0
	present_beat(0, 0, false)

func project_belt_point(point: Vector2, height := 0.0) -> Vector2:
	return stable.unproject_position(belt_transform * Vector3(point.x, height, point.y))

func projected_belt_rect() -> Rect2:
	var first := true
	var bounds := Rect2()
	for x in [usable_bounds.position.x, usable_bounds.end.x]:
		for z in [usable_bounds.position.y, usable_bounds.end.y]:
			var pixel := project_belt_point(Vector2(x, z))
			bounds = Rect2(pixel, Vector2.ZERO) if first else bounds.expand(pixel)
			first = false
	return bounds
