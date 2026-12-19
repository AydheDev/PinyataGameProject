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

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_PAUSED:
		aiming_finger = -1

func _unhandled_input(event: InputEvent) -> void:
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		assembly.forward_primary(event, $Review.covers(event.position))
		if not $Review.covers(event.position) and aiming_finger == -1:
			aim_requested.emit(event.position)
	if event is InputEventScreenTouch and not event.pressed:
		if event.index == aiming_finger:
			aiming_finger = -1
		return
	if event is InputEventScreenTouch and event.pressed:
		assembly.forward_primary(event, $Review.covers(event.position))
		if aiming_finger == -1 and not $Review.covers(event.position):
			aiming_finger = event.index
			aim_requested.emit(event.position)
	elif event is InputEventScreenDrag and event.index == aiming_finger:
		if not $Review.covers(event.position):
			aim_requested.emit(event.position)
	elif event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION:
		if aiming_finger == -1 and not $Review.ui_mouse_drag and not $Review.covers(event.position):
			aim_requested.emit(event.position)

func _ready() -> void:
	settings = defaults.duplicate()
	spawned.connect(func(_id): spawned_count += 1)
	destroyed.connect(func(_id, _kind, _center, _excess): destroyed_count += 1)
	escaped.connect(func(_id, _hp): escaped_count += 1)
	assembly = Assembly.new()
	$World.add_child(assembly)
	assembly.call("setup", self)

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
			if not assembly.survival.game_over:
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
