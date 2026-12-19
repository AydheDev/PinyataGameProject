extends Node3D

signal strike_contact(swing_id: int, center: Vector2, profile: Dictionary)
@export var combat: Resource = preload("res://resources/configuration/combat.tres")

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

func setup(owner_main: Node) -> void:
	main = owner_main
	combat = combat.duplicate()
	set_radius_visible(main.radius_visible)
	_pose(0.0)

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
	$Radius.scale = Vector3(radius, 1, radius)

func set_radius_visible(enabled: bool) -> void:
	$Radius.visible = enabled

func set_target(point: Vector2) -> void:
	target = point.clamp(-_limits(), _limits())

func _limits() -> Vector2:
	return Vector2(main.settings.belt_width, main.settings.belt_length) * 0.5

func snapshot() -> Dictionary:
	return {"position": Vector2(position.x, position.z), "velocity": velocity, "target": target,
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
	position = Vector3(state.position.x, 0, state.position.y)
	velocity = state.velocity

# Time of a future contact relative to this snapshot; index zero is the next swing.
static func contact_time(state: Dictionary, index: int) -> float:
	return state.next_impact_s + index * state.interval_s

func advance(delta: float) -> void:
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
		var barrel: Vector3 = $Grip/Contact.global_position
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
	$Grip.position = Vector3(0, 0.72, 2.15)
	$Grip.basis = Basis(Vector3.BACK, Vector3.UP, Vector3.LEFT) * Basis(Vector3.BACK, PI * 0.5 - 1.34 * lift)
