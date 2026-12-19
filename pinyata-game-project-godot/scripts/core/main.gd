extends Node3D

const Settings = preload("res://scripts/core/settings.gd")
const Assembly = preload("res://scripts/integration/assembly.gd")

signal tuning_changed
signal aim_requested(pixel: Vector2)
signal radius_changed(visible: bool)
signal spawned(id: int)
signal impact(swing_id: int, center: Vector2)
signal damaged(id: int, normalized_damage: float)
signal destroyed(id: int, kind: StringName, center: Vector2, excess: float)
signal escaped(id: int, remaining_hp: float)

@export var defaults: Settings
var settings: Settings
var radius_visible := false
var spawned_count := 0
var destroyed_count := 0
var escaped_count := 0
var assembly: Assembly
var aiming_finger := -1
var mouse_blocked := false

func clear_pointers() -> void:
	aiming_finger = -1
	mouse_blocked = false

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		clear_pointers()

# Observe releases over the review UI as well as over the belt.
func pointer_edge(event: InputEvent) -> void:
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	var touch := event is InputEventScreenTouch
	if not touch and event.button_index != MOUSE_BUTTON_LEFT:
		return
	var down := event.is_pressed() and not event.is_canceled()
	if not touch:
		mouse_blocked = down and (get_tree().paused or $Review.covers(event.position))
	if not down:
		assembly.forward_primary(event, true)
		if touch and event.index == aiming_finger:
			aiming_finger = -1

func _unhandled_input(event: InputEvent) -> void:
	if event.device == InputEvent.DEVICE_ID_EMULATION or get_tree().paused:
		return
	if event is InputEventScreenTouch or event is InputEventMouseButton:
		if not event.pressed or event.is_canceled() or $Review.covers(event.position):
			return
		if event is InputEventMouseButton and event.button_index != MOUSE_BUTTON_LEFT:
			return
		if aiming_finger != -1:
			return
		assembly.forward_primary(event, false)
		if assembly.input_locked():
			return
		if event is InputEventScreenTouch:
			aiming_finger = event.index
		aim_requested.emit(event.position)
	elif event is InputEventScreenDrag and event.index == aiming_finger:
		_move_pointer(event.position)
	elif event is InputEventMouseMotion and aiming_finger == -1 and not mouse_blocked:
		_move_pointer(event.position)

func _move_pointer(pixel: Vector2) -> void:
	if assembly.input_locked() or $Review.covers(pixel):
		return
	aim_requested.emit(pixel)

func _ready() -> void:
	settings = defaults.duplicate()
	spawned.connect(func(_id): spawned_count += 1)
	destroyed.connect(func(_id, _kind, _center, _excess): destroyed_count += 1)
	escaped.connect(func(_id, _hp): escaped_count += 1)
	assembly = Assembly.new()
	$World.add_child(assembly)
	assembly.setup(self)

func project_to_belt(stable_camera: Camera3D, pixel: Vector2) -> Variant:
	# Use the same projection matrix as unproject_position. Ray origins based on
	# rounded logical viewport widths can drift on fractional display scales.
	var origin := stable_camera.project_position(pixel, stable_camera.near)
	var hit = Plane(Vector3.UP, 0).intersects_ray(origin, stable_camera.project_ray_normal(pixel))
	if hit == null:
		return null
	var half_size := Vector2(settings.belt_width, settings.belt_length) * 0.5
	return Vector2(hit.x, hit.z).clamp(-half_size, half_size)

func review_action(action: StringName) -> void:
	match action:
		&"review_pause":
			if not assembly.survival.game_over and not assembly.survival.waiting_for_choice():
				clear_pointers()
				get_tree().paused = not get_tree().paused
		&"review_restart":
			get_tree().paused = false
			get_tree().reload_current_scene()
		&"review_radius":
			radius_visible = not radius_visible
			radius_changed.emit(radius_visible)
		&"review_speed_up", &"review_speed_down":
			settings.belt_speed = clampf(settings.belt_speed + (0.25 if action == &"review_speed_up" else -0.25), 0.25, 12)
			tuning_changed.emit()
		&"review_density_up", &"review_density_down":
			settings.spawn_interval = clampf(settings.spawn_interval * (0.8 if action == &"review_density_up" else 1.25), 0.1, 4)
			tuning_changed.emit()
		&"review_power_up", &"review_power_down":
			settings.power = clampf(settings.power + (0.25 if action == &"review_power_up" else -0.25), 0.25, 10)
			tuning_changed.emit()
