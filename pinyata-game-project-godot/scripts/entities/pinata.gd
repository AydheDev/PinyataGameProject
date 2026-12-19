extends Node3D

const Hit = preload("res://scripts/entities/hit.gd")

var id: int
var kind: StringName
var weak: bool
var max_hp: float
var remaining_hp: float
var radius: float
var side_speed := 0.0
var bounce_phase := 0.0
var heading := 0.0

func configure(number: int, species: StringName, settings: Resource, point: Vector2, phase: float, combat: Resource = preload("res://resources/configuration/combat.tres")) -> void:
	id = number
	kind = species
	weak = kind == &"bird"
	var base_hp: float
	match kind:
		&"positive":
			base_hp = combat.positive_hp
			radius = 0.58
		&"bird":
			base_hp = settings.bird_hp
			radius = 0.49
		&"donkey":
			base_hp = settings.donkey_hp
			radius = 0.68
		&"turtle":
			base_hp = settings.turtle_hp
			radius = 0.79
	max_hp = settings.spawn_health(base_hp)
	remaining_hp = max_hp
	position = Vector3(point.x, 0, point.y)
	bounce_phase = phase
	heading = -0.72 + phase * 0.65
	$Visual.configure(kind)
	_pose()

func advance(delta: float, speed: float) -> void:
	position.z += speed * delta
	position.x += side_speed * delta
	side_speed *= exp(-3.5 * delta)
	bounce_phase = fmod(bounce_phase + delta * (4.0 + radius), TAU)
	_pose()

func _pose() -> void:
	$Visual.position = Vector3.UP * (0.07 * absf(sin(bounce_phase)))
	$Visual.rotation = Vector3(0.025 * cos(bounce_phase), heading + 0.12 * sin(bounce_phase), 0.04 * sin(bounce_phase))

func point() -> Vector2:
	return Vector2(position.x, position.z)

func hit(applied: float) -> float:
	return apply_remaining(remaining_hp - Hit.useful_damage(remaining_hp, applied, weak))

# A late revision replaces the same strike's HP endpoint without a second hit.
func apply_remaining(hp: float) -> float:
	remaining_hp = clampf(hp, 0, remaining_hp)
	var normalized := clampf(1.0 - remaining_hp / max_hp, 0, 1)
	$Visual.set_damage(normalized, true)
	return normalized
