extends Node3D

const Hit = preload("res://scripts/entities/hit.gd")
const Definition = preload("res://scripts/entities/actor_definition.gd")
const Catalogue = preload("res://scripts/entities/asset_catalogue.gd")
@export_storage var standalone_catalogue: Catalogue
var visual: Node3D
var _visual_rest: Transform3D
var is_parcel: bool
var reward: int
var theft: int

var id: int
var kind: StringName
var weak: bool
var max_hp: float
var remaining_hp: float
var radius: float
var side_speed := 0.0
var bounce_phase := 0.0
var heading := 0.0

func configure(number: int, species: StringName, settings: Resource, point: Vector2, phase: float, combat: Resource = null) -> void:
	if standalone_catalogue == null:
		push_error("Use configure_actor with an actor definition on this scene.")
		return
	var entry := standalone_catalogue.legacy_entry(species, settings, combat)
	if entry == null:
		push_error("Unknown actor ID '%s'." % species)
		return
	configure_actor(number, entry, settings, point, phase)

func configure_actor(number: int, entry: Definition, settings: Resource, point: Vector2, phase: float) -> bool:
	if entry == null or entry.visual_scene == null:
		push_error("Actor needs a definition with a visual scene.")
		return false
	var model := entry.visual_scene.instantiate()
	if not model is Node3D:
		push_error("Actor '%s' requires a Node3D visual." % entry.id)
		if model != null:
			model.free()
		return false
	if visual != null:
		remove_child(visual)
		visual.queue_free()
	visual = model
	visual.name = "Visual"
	add_child(visual)
	_visual_rest = visual.transform
	id = number
	kind = entry.id
	weak = entry.weak
	is_parcel = entry.is_parcel
	reward = entry.reward
	theft = entry.theft
	radius = entry.collision_radius
	max_hp = settings.spawn_health(entry.base_hp)
	remaining_hp = max_hp
	side_speed = 0.0
	position = Vector3(point.x, 0, point.y)
	bounce_phase = phase
	heading = -0.72 + phase * 0.65
	_pose()
	return true

func advance(delta: float, speed: float) -> void:
	position.z += speed * delta
	position.x += side_speed * delta
	side_speed *= exp(-3.5 * delta)
	bounce_phase = fmod(bounce_phase + delta * (4.0 + radius), TAU)
	_pose()

func _pose() -> void:
	var bounce := Vector3.UP * (0.07 * absf(sin(bounce_phase)))
	var rotation_offset := Vector3(0.025 * cos(bounce_phase), heading + 0.12 * sin(bounce_phase), 0.04 * sin(bounce_phase))
	visual.transform = Transform3D(Basis.from_euler(rotation_offset), bounce) * _visual_rest

func point() -> Vector2:
	return Vector2(position.x, position.z)

func hit(applied: float) -> float:
	return apply_remaining(remaining_hp - Hit.useful_damage(remaining_hp, applied, weak))

# A late revision replaces the same strike's HP endpoint without a second hit.
func apply_remaining(hp: float) -> float:
	remaining_hp = clampf(hp, 0, remaining_hp)
	var normalized := clampf(1.0 - remaining_hp / max_hp, 0, 1)
	if visual.has_method("set_damage"):
		visual.set_damage(normalized, true)
	return normalized
