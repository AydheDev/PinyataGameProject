extends Node3D

const Settings = preload("res://scripts/core/settings.gd")
const Assembly = preload("res://scripts/integration/assembly.gd")
const Catalogue = preload("res://scripts/entities/asset_catalogue.gd")
const Review = preload("res://scripts/core/review.gd")

const Combat = preload("res://scripts/entities/combat_tuning.gd")
const Encounters = preload("res://scripts/entities/encounter_schedule.gd")
const Rules = preload("res://scripts/systems/survival_settings.gd")

signal tuning_changed
signal aim_requested(pixel: Vector2)
signal radius_changed(visible: bool)
signal spawned(id: int)
signal impact(swing_id: int, center: Vector2)
signal damaged(id: int, normalized_damage: float)
signal destroyed(id: int, kind: StringName, center: Vector2, excess: float)
signal escaped(id: int, remaining_hp: float)

@export_group("Scene bindings")
@export var world: Assembly
@export var review: Review
## Shared definitions. Make the catalogue and the edited row unique for a map override.
@export var catalogue: Catalogue
@export_group("Level balance")
## Movement, base damage, health scaling and effects. The map supplies the playing dimensions.
@export var defaults: Settings
## Shared by the bat and the targets, including early and late timing windows.
@export var combat: Combat
## Spawn weights for each phase. Each row must total 100.
@export var encounters: Encounters
## Includes the nested Progression resource for XP and perks.
@export var survival_rules: Rules
## Opt in only for fixtures that override the saved deck dimensions.
@export var dimensions_from_balance := false
var settings: Settings
var radius_visible := false
var spawned_count := 0
var destroyed_count := 0
var escaped_count := 0
var assembly: Assembly
var playtest := {} # Set before entering the tree by the scripted runner only.
var aiming_finger := -1
var mouse_blocked := false

func clear_pointers() -> void:
	aiming_finger = -1
	mouse_blocked = false

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		clear_pointers()
	if what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT] and assembly != null:
		assembly.monitor.logbook.flush()

# Observe releases over the review UI as well as over the belt.
func pointer_edge(event: InputEvent) -> void:
	if assembly == null or event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	var touch := event is InputEventScreenTouch
	if not touch and event.button_index != MOUSE_BUTTON_LEFT:
		return
	var down := event.is_pressed() and not event.is_canceled()
	if not touch:
		mouse_blocked = down and (get_tree().paused or review.covers(event.position))
	if not down:
		assembly.forward_primary(event, true)
		if touch and event.index == aiming_finger:
			aiming_finger = -1

func _unhandled_input(event: InputEvent) -> void:
	if assembly == null or event.device == InputEvent.DEVICE_ID_EMULATION or get_tree().paused:
		return
	if event is InputEventScreenTouch or event is InputEventMouseButton:
		if not event.pressed or event.is_canceled() or review.covers(event.position):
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
	if assembly.input_locked() or review.covers(pixel):
		return
	aim_requested.emit(pixel)

func _ready() -> void:
	if world == null or review == null or not review.bound:
		push_error("Level requires a World assembly and Review HUD. Assign both under Scene Bindings.")
		return
	if catalogue == null:
		push_error("Assign Main > Scene Bindings > Catalogue to a PinataAssetCatalogue resource.")
		return
	var errors := catalogue.validation_errors()
	if not errors.is_empty():
		push_error("Main > Catalogue: " + " ".join(errors))
		return
	if defaults == null or combat == null or encounters == null or survival_rules == null:
		push_error("Assign Defaults, Combat, Encounters and Survival Rules under Level Balance.")
		return
	# Reference uses the archived core defaults. Never edit cached resources.
	var historical: bool = playtest.get("preset", "") in ["reference", "systems"]
	settings = Settings.new() if historical else defaults.duplicate()
	if historical:
		# The archived encounter comparison used different base health.
		var original := catalogue
		catalogue = original.duplicate()
		catalogue.actors = original.actors.duplicate()
		for i in original.actors.size():
			catalogue.actors[i] = original.legacy_entry(original.actors[i].id, settings, combat)
	if playtest.has("seed"):
		settings.run_seed = playtest.seed
	spawned.connect(func(_id): spawned_count += 1)
	destroyed.connect(func(_id, _kind, _center, _excess): destroyed_count += 1)
	escaped.connect(func(_id, _hp): escaped_count += 1)
	review.bind_level(self)
	if world.setup(self):
		assembly = world

func return_to_menu() -> void:
	assembly.monitor.finish("quit")
	get_tree().paused = false
	get_tree().change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))

func _exit_tree() -> void:
	if assembly != null:
		assembly.monitor.finish("quit")

func project_to_belt(stable_camera: Camera3D, pixel: Vector2) -> Variant:
	# Invert the actual stable projection. The symmetric perspective ray
	# helper misses the optical centre of an off-axis frustum.
	var to_belt := Transform3D.IDENTITY
	if assembly != null:
		to_belt = assembly.environment.belt_transform.affine_inverse()
	var screen := stable_camera.get_viewport().get_visible_rect().size
	if screen.x <= 0 or screen.y <= 0:
		return null
	var ndc := pixel / screen * 2.0 - Vector2.ONE
	var local := stable_camera.get_camera_projection().inverse() * Vector4(ndc.x, -ndc.y, 0, 1)
	var camera_frame := to_belt * stable_camera.get_camera_transform()
	var direction := -camera_frame.basis.z
	var origin := camera_frame.origin
	if stable_camera.projection == Camera3D.PROJECTION_ORTHOGONAL:
		origin += camera_frame.basis * Vector3(local.x / local.w, local.y / local.w, -stable_camera.near)
	else:
		direction = camera_frame.basis * Vector3(local.x, local.y, local.z).normalized()
	var hit = Plane(Vector3.UP, 0).intersects_ray(origin, direction)
	if hit == null:
		return null
	var half_size := Vector2(settings.belt_width, settings.belt_length) * 0.5
	return Vector2(hit.x, hit.z).clamp(-half_size, half_size)

func review_action(action: StringName) -> void:
	if assembly == null:
		return
	match action:
		&"review_menu":
			return_to_menu()
		&"review_pause":
			if not assembly.survival.game_over and not assembly.survival.waiting_for_choice():
				clear_pointers()
				get_tree().paused = not get_tree().paused
				assembly.monitor.block("pause", get_tree().paused)
		&"review_restart":
			assembly.monitor.finish("restart")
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
