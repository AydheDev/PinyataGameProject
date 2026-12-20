extends Node3D

const Catalogue = preload("res://scripts/entities/asset_catalogue.gd")
@export var catalogue: Catalogue
@export var grip: Node3D
@export var visual: Node3D
@export var radius_guide: Node3D
## Optional compatibility mirror. Move ImpactAnchor on the visual to edit contact.
@export var contact_probe: Marker3D
@export_storage var preview_scene: PackedScene
var impact_anchor: Marker3D
var _grip_rest: Transform3D
var _rest_saved := false
var _contact_offset := Vector3.ZERO

signal strike_contact(swing_id: int, center: Vector2, profile: Dictionary)
var combat: Resource = preload("res://resources/configuration/combat.tres")

signal late_tap(swing_id: int, age_s: float)
signal window_closed(swing_id: int)

const mode := &"smash"
var late_open := false
var contact_age := 0.0
var survival
var armed := false
var press_lead_s := 0.0
var held := {}
var last_contact := {}
var main: Node
var target := Vector2.ZERO
var velocity := Vector2.ZERO
var elapsed := 0.0
var swing_id := 0

func binding_errors() -> PackedStringArray:
	var errors := PackedStringArray()
	if grip == null or grip.get_parent() != self:
		errors.append("Bat needs a direct Grip child assigned.")
	if visual == null or visual.get_parent() != grip:
		errors.append("Bat needs a preview visual directly under its grip.")
	return errors

func setup(owner_main: Node) -> bool:
	impact_anchor = null
	var errors := binding_errors()
	if not errors.is_empty():
		push_error(" ".join(errors))
		return false
	if catalogue != null and catalogue.bat_visual != preview_scene:
		if catalogue.bat_visual == null or not catalogue.bat_visual.can_instantiate():
			push_error("Bat needs a bat_visual scene.")
			return false
		var replacement := catalogue.bat_visual.instantiate()
		if not replacement is Node3D or not replacement.get_node_or_null("ImpactAnchor") is Marker3D:
			push_error("Bat visual needs a Node3D root and an ImpactAnchor Marker3D.")
			if replacement != null:
				replacement.free()
			return false
		grip.remove_child(visual)
		visual.queue_free()
		visual = replacement
		visual.name = "BatVisual"
		grip.add_child(visual)
		preview_scene = catalogue.bat_visual
	impact_anchor = visual.get_node_or_null("ImpactAnchor") as Marker3D
	if impact_anchor == null:
		push_error("Bat visual needs an ImpactAnchor Marker3D.")
		return false
	if not _rest_saved:
		_grip_rest = grip.transform
		_rest_saved = true
	# Compatibility for older review probes. Only the visual defines the contact.
	if contact_probe != null:
		contact_probe.transform = visual.transform * impact_anchor.transform
	_contact_offset = _grip_rest * (visual.transform * impact_anchor.position)
	if radius_guide != null:
		radius_guide.position.x = _contact_offset.x
		radius_guide.position.z = _contact_offset.z
	main = owner_main
	combat = combat.duplicate()
	set_radius_visible(main.radius_visible)
	_pose(0.0)
	target = _rest_center()
	return true

# Temporary compatibility with the Lead's existing control trial callbacks.
func set_mode(value: StringName) -> bool:
	_update_radius()
	return value == mode

func set_sweep_direction(_heading: Vector2) -> void:
	pass

func forecast_combat() -> Resource:
	return combat

# Lead forwards button edges here after UI hit testing. Forward releases even
# over UI. A blocked press still owns its pointer until its matching release.
func forward_primary(event: InputEvent, ui_owned := false) -> bool:
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return false
	var pointer: int
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		pointer = -1
	elif event is InputEventScreenTouch:
		pointer = event.index
	else:
		return false
	if event.is_canceled() or not event.is_pressed():
		held.erase(pointer)
		return false
	if held.has(pointer):
		return false
	var fresh := held.is_empty()
	held[pointer] = true
	if not fresh or ui_owned or not can_process() or armed or main == null:
		return false
	if survival != null and (survival.game_over or survival.waiting_for_choice()):
		return false
	if late_open:
		late_open = false
		last_contact = timed_profile(last_contact, contact_age)
		late_tap.emit(swing_id, contact_age)
		return true
	if main.settings.swing_interval - elapsed > combat.buffer_seconds + 1e-9:
		return false
	press_lead_s = maxf(0, main.settings.swing_interval - elapsed)
	armed = true
	_update_radius()
	return true

func cancel_primary() -> void:
	_close_window()
	held.clear()
	armed = false
	if main != null:
		_update_radius()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_PAUSED:
		cancel_primary()

func _radius() -> float:
	return main.settings.impact_radius * (combat.boosted_radius if armed else 1.0)

func timed_profile(base: Dictionary, age_s: float) -> Dictionary:
	var profile := base.duplicate(true)
	profile.boosted = true
	profile.press_lead_s = -age_s
	profile.late = age_s >= 0.0
	profile.radius *= base.reach_bonus
	profile.damage_multiplier *= base.damage_bonus
	return profile

func _close_window() -> void:
	if late_open:
		late_open = false
		window_closed.emit(swing_id)

# Advance this clock instead of the swing clock during hit-stop.
func advance_hold(delta: float) -> void:
	if late_open:
		contact_age += delta
		if contact_age > combat.post_seconds + 1e-9:
			_close_window()

func _update_radius() -> void:
	var radius := _radius()
	if survival != null:
		radius *= survival.effective_stats(mode).radius
	if radius_guide != null:
		radius_guide.scale = Vector3(radius, 1, radius)

func set_radius_visible(enabled: bool) -> void:
	if radius_guide != null:
		radius_guide.visible = enabled

func set_target(point: Vector2) -> void:
	target = point.clamp(-_limits(), _limits())

func _limits() -> Vector2:
	return Vector2(main.settings.belt_width, main.settings.belt_length) * 0.5

func _rest_center() -> Vector2:
	var point := transform * _contact_offset
	return Vector2(point.x, point.z)

func snapshot() -> Dictionary:
	return {"position": _rest_center(), "velocity": velocity, "target": target,
		"limits": _limits(), "next_impact_s": maxf(0, main.settings.swing_interval - elapsed),
		"interval_s": main.settings.swing_interval, "tracking_s": main.settings.tracking_response,
		"phase": clampf(elapsed / main.settings.swing_interval, 0, 1),
		"swing_id": swing_id, "armed": armed, "radius": _radius(), "window_s": combat.buffer_seconds,
		"mode": mode, "move_radius": main.settings.impact_radius,
		"move_damage_multiplier": 1.0, "post_s": combat.post_seconds,
		"late_open": late_open, "post_left_s": maxf(0, combat.post_seconds - contact_age) if late_open else 0.0}

# Closed-form critically damped motion, about 60% of a step in one response time.
static func predict(state: Dictionary, aim: Vector2, seconds: float) -> Dictionary:
	var result := state.duplicate()
	var limits: Vector2 = state.limits
	aim = aim.clamp(-limits, limits)
	var offset: Vector2 = state.position - aim
	var omega: float = 2.0 / state.tracking_s
	var slope: Vector2 = state.velocity + omega * offset
	var dt := maxf(0.0, seconds)
	var decay := exp(-omega * dt)
	var point := aim + (offset + slope * dt) * decay
	var speed: Vector2 = (state.velocity - omega * slope * dt) * decay
	result.position = point.clamp(-limits, limits)
	if point.x != result.position.x:
		speed.x = 0
	if point.y != result.position.y:
		speed.y = 0
	result.velocity = speed
	result.target = aim
	return result

func _move(dt: float) -> void:
	var state := predict(snapshot(), target, dt)
	var offset := basis * _contact_offset
	position = Vector3(state.position.x - offset.x, position.y, state.position.y - offset.z)
	velocity = state.velocity

# Time of a future contact relative to this snapshot; index zero is the next swing.
static func contact_time(state: Dictionary, index: int) -> float:
	return state.next_impact_s + index * state.interval_s

func advance(delta: float) -> void:
	if impact_anchor == null:
		return
	if survival != null and (survival.game_over or survival.waiting_for_choice()):
		return
	var state := snapshot()
	var interval: float = state.interval_s
	var previous := 0.0
	var index := 0
	var due := contact_time(state, index)
	while due <= delta + 1e-9:
		_close_window()
		if survival != null and (survival.game_over or survival.waiting_for_choice()):
			return
		_move(maxf(0, minf(delta, due) - previous))
		previous = minf(delta, due)
		_pose(0.0)
		swing_id += 1
		# Evaluate contact in the same local space as movement and the targets.
		var barrel := transform * (grip.transform * (visual.transform * impact_anchor.position))
		elapsed = 0.0
		var center := Vector2(barrel.x, barrel.z)
		last_contact = {"swing_id": swing_id, "center": center, "mode": mode,
			"radius": main.settings.impact_radius, "damage_multiplier": 1.0, "boosted": false,
			"late": false, "press_lead_s": -1.0, "damage_bonus": combat.boosted_damage,
			"reach_bonus": combat.boosted_radius}
		contact_age = 0.0
		late_open = survival != null and not armed and combat.post_seconds > 0.0
		if armed:
			last_contact = timed_profile(last_contact, -press_lead_s)
			last_contact.late = false
		armed = false
		strike_contact.emit(swing_id, center, last_contact.duplicate())
		main.impact.emit(swing_id, center)
		index += 1
		due = contact_time(state, index)
		if survival != null and (survival.game_over or survival.waiting_for_choice()):
			return
	var remainder := delta - previous
	advance_hold(remainder)
	if survival != null and (survival.game_over or survival.waiting_for_choice()):
		return
	if remainder > 0:
		_move(remainder)
	elapsed = elapsed + delta if index == 0 else remainder
	_pose(elapsed / interval)
	_update_radius()

func _pose(phase: float) -> void:
	# Stop at contact for ~28 ms, then a small elastic kick into the recovery.
	var lift := smoothstep(0.12, 0.67, phase)
	if phase < 0.21:
		lift += 0.065 * smoothstep(0.05, 0.12, phase) * (1.0 - smoothstep(0.12, 0.21, phase))
	elif phase >= 0.73:
		# Mirrored log curve keeps accelerating right up to the hard stop.
		var t := (phase - 0.73) / 0.27
		lift = log(1.0 + 2.5 * (1.0 - t)) / log(3.5)
	grip.transform = _grip_rest * Transform3D(Basis(Vector3.BACK, -1.34 * lift), Vector3.ZERO)
