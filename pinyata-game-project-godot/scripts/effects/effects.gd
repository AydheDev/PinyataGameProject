extends Node3D

const Catalogue = preload("res://scripts/entities/asset_catalogue.gd")
var catalogue: Catalogue
# Only for pre-catalogue component fixtures. A PackedScene back-reference
# here would create a circular dependency with the catalogue.
@export_storage var standalone_catalogue_path: String
const Shapes = preload("res://ToyShapes.gd")
const Settings = preload("res://scripts/core/settings.gd")
const Factory = preload("res://scripts/environment/factory.gd")
const MAX_POSES := 24
@export_range(0.025, 0.1) var single_hold := 0.06
@export_range(0.05, 0.4) var max_hold := 0.15
var source: Node
var factory: Factory
var cue: Node3D
var waiting: Node3D
var last_swing := -1
var last_upgrade := -1
var accents: Node3D
const Audio = preload("res://scripts/audio/factory_audio.gd")
@export var audio: Audio
var theft_view: Callable
var last_window := -1
var hold_left := 0.0
var hold_duration := 0.0

var settings: Settings
var shapes := Shapes.new()
var bursts: Node3D
var flashes: Node3D
@export_range(1,32) var max_bursts := 12

func setup(main: Node) -> bool:
	if catalogue == null and not standalone_catalogue_path.is_empty():
		catalogue = load(standalone_catalogue_path)
	if catalogue == null or catalogue.burst_scene == null or audio == null:
		push_error("Assign Effects > Audio and a level Catalogue with Burst Scene.")
		return false
	source = main
	settings = main.settings
	bursts = Node3D.new()
	flashes = Node3D.new()
	add_child(bursts)
	add_child(flashes)
	main.impact.connect(impact)
	main.destroyed.connect(destroyed)
	return true

func make_room(group: Node3D,limit: int) -> void:
	if group.get_child_count() >= limit:
		var oldest := group.get_child(0)
		group.remove_child(oldest)
		oldest.queue_free()

func impact(_id: int,point: Vector2) -> void:
	_flash(point, settings.impact_radius, false)

func _flash(point: Vector2, radius: float, boosted: bool, late := false, popped := false) -> void:
	make_room(flashes,4)
	var flash := MeshInstance3D.new()
	var sheet := PlaneMesh.new()
	sheet.size = Vector2(2.5, 2.5)
	var gold := ShaderMaterial.new()
	gold.shader = preload("res://shaders/molten_ring.gdshader")
	gold.set_shader_parameter("popped", popped)
	flash.mesh = sheet
	flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flash.material_override = gold
	flashes.add_child(flash)
	if boosted:
		shapes.ring(flash, 0.8, 0.029, "c794ff" if late else "46fff2")
		for i in 8:
			var angle := i * TAU / 8
			var ray := shapes.box(flash, Vector3(cos(angle), 0, sin(angle)) * 1.15, Vector3(0.25, 0.04, 0.07), "fff5a1")
			ray.rotation.y = -angle
	flash.position = Vector3(point.x,0.055,point.y)
	flash.scale = Vector3.ONE*0.12
	var tween := flash.create_tween()
	tween.tween_property(flash,"scale",Vector3.ONE*radius,0.15).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	var fade := func(value: float) -> void: gold.set_shader_parameter("strength", value)
	tween.tween_method(fade, 1.0, 0.0, 0.24).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tween.tween_callback(flash.queue_free)

func destroyed(_id: int,_kind: StringName,point: Vector2,_excess: float) -> void:
	_spawn_burst(point, 1.0)

func _spawn_burst(point: Vector2, power: float) -> void:
	make_room(bursts,max_bursts)
	var burst: Node3D = catalogue.burst_scene.instantiate()
	bursts.add_child(burst)
	burst.position = Vector3(point.x,0,point.y)
	burst.start(settings.candy_count,settings.candy_lifetime, power)

func bind_environment(environment: Factory) -> void:
	if factory != null:
		return
	source.impact.disconnect(impact)
	source.destroyed.disconnect(destroyed)
	factory = environment
	factory.external_feedback = true
	waiting = Node3D.new()
	cue = Node3D.new()
	accents = Node3D.new()
	add_child(accents)
	add_child(waiting)
	add_child(cue)
	cue.hide()
	for color in ["fff2ae", "ffba33", "38fff0", "bd8fff"]:
		shapes.ring(cue, 1, 0.045, color)

func update_cue(state: Dictionary) -> void:
	if get_tree().paused:
		return
	var point: Vector2 = state.position
	var lead: float = state.next_impact_s
	var window: float = state.window_s
	var approach := minf(state.interval_s, window + 0.13)
	var late: bool = state.get("late_open", false)
	cue.visible = late or (not is_holding() and lead <= approach)
	cue.position = Vector3(point.x, 0.075, point.y)
	cue.scale = Vector3.ONE * lerpf(0.38, 0.98, clampf(lead / approach, 0, 1))
	var mode := 2 if state.armed else (1 if lead <= window else 0)
	if late:
		mode = 3
		cue.scale = Vector3.ONE * lerpf(0.4, 0.85, clampf(state.get("post_left_s", 0.0) / maxf(0.001, state.get("post_s", 0.1)), 0, 1))
	var window_id := mode if cue.visible else -1
	if window_id != last_window and window_id in [1, 3]:
		audio.play_cue(&"early" if window_id == 1 else &"late", &"timing")
	last_window = window_id
	for i in cue.get_child_count():
		cue.get_child(i).visible = i == mode

func present_swing(result: Dictionary) -> void:
	if get_tree().paused or result.swing_id <= last_swing:
		return
	last_swing = result.swing_id
	hold_duration = 0.0
	_present_contact(result)

func present_upgrade(result: Dictionary) -> void:
	if get_tree().paused or result.swing_id != last_swing or result.swing_id == last_upgrade:
		return
	last_upgrade = result.swing_id
	_present_contact(result)

func _present_contact(result: Dictionary) -> void:
	cue.hide()
	var kills: Array = result.kills
	factory.contact_shake(result.useful_damage, kills.size(), result.excess)
	var radius: float = result.get("radius", settings.impact_radius)
	_flash(result.center, radius, result.boosted, result.get("late", false), not kills.is_empty())
	for row in result.get("hits", []):
		if row.has("arc_from"):
			_link_flash(row.arc_from, row.position)
	audio.play_cue(&"boost" if result.boosted else &"hit", &"impact")
	if result.get("overdrive", false):
		_pulse(result.center, minf(radius, 5.0), "ff86cc")
	if kills.is_empty():
		return
	# Gameplay has already removed these targets. Freeze only their copied poses.
	var count := mini(kills.size(), MAX_POSES - waiting.get_child_count())
	for i in count:
		var row: Dictionary = kills[i]
		var entry := catalogue.find_actor(row.kind)
		if entry == null:
			push_error("Missing Catalogue visual for destroyed actor '%s'." % row.kind)
			continue
		var visual: Node3D = entry.visual_scene.instantiate()
		waiting.add_child(visual)
		var point: Vector2 = row.position
		if row.has("visual_transform"):
			visual.global_transform = row.visual_transform
		else:
			visual.position = Vector3(point.x, 0, point.y)
		if visual.has_method("set_damage"):
			visual.set_damage(1.0 - float(row.get("before", 1)) / maxf(0.001, row.get("max_hp", 1)), false)
		visual.set_meta("point", point)
		visual.set_meta("power", clampf(result.get("effect_scale", 1.0), 0.7, 2.0))
		visual.scale *= 1.18
	# A late upgrade can extend the existing freeze, never start a second one.
	if hold_duration > 0 and not is_holding():
		_pop()
		return
	var elapsed := hold_duration - hold_left
	hold_duration = minf(max_hold, single_hold * sqrt(float(waiting.get_child_count())))
	hold_left = maxf(0.0, hold_duration - elapsed)

func _pop() -> void:
	factory.contact_shake(0, 0, 0)
	for i in waiting.get_child_count():
		var pose := waiting.get_child(0)
		var point: Vector2 = pose.get_meta("point")
		waiting.remove_child(pose)
		pose.queue_free()
		_spawn_burst(point, pose.get_meta("power"))
	audio.play_cue(&"pop", &"pop")

func is_holding() -> bool:
	return hold_left > 0

# Call once per physics tick before deciding whether to advance simulation.
func advance_feedback(delta: float) -> bool:
	if get_tree().paused:
		return true
	factory.advance_shake(delta)
	if not is_holding():
		return false
	hold_left = maxf(0, hold_left - delta)
	if hold_left <= 0.000001:
		hold_left = 0
		_pop()
	return true

func reset_feedback() -> void:
	for group in [waiting, flashes, bursts, accents]:
		for child in group.get_children():
			group.remove_child(child)
			child.queue_free()
	cue.hide()
	hold_left = 0
	hold_duration = 0.0
	last_swing = -1
	last_upgrade = -1
	factory.reset_shake()
	factory.reset_beat()
	audio.reset()
	last_window = -1

@export_range(0.1, 8.0) var spoil_radius := 2.8
const ACCENT_LIMIT := 16

# A local-space bolt joins actual contact points. No timers deal damage.
func _link_flash(origin: Vector2, target: Vector2) -> void:
	make_room(accents, ACCENT_LIMIT)
	var bolt := Node3D.new()
	accents.add_child(bolt)
	bolt.position = Vector3(origin.x, 0.42, origin.y)
	bolt.rotation.y = -(target - origin).angle()
	var length := origin.distance_to(target)
	var previous := Vector2.ZERO
	for i in range(1, 5):
		var next := Vector2(length * i / 4.0, 0 if i == 4 else (0.12 if i % 2 else -0.12))
		var middle := (previous + next) * 0.5
		var ray := shapes.box(bolt, Vector3(middle.x, 0, middle.y),
			Vector3(previous.distance_to(next) + 0.04, 0.08, 0.09), "83fff4" if i % 2 else "fff693")
		ray.rotation.y = -(next - previous).angle()
		previous = next
	var tween := bolt.create_tween()
	tween.tween_property(bolt, "scale", Vector3(1, 0.01, 0.01), 0.14).set_delay(0.07)
	tween.tween_callback(bolt.queue_free)
	_pulse(target, 0.72, "83fff4")

func _pulse(point: Vector2, radius: float, color: String) -> void:
	make_room(accents, ACCENT_LIMIT)
	var ring := shapes.ring(accents, 1.0, 0.055, color)
	ring.position = Vector3(point.x, 0.12, point.y)
	ring.scale = Vector3.ONE * 0.2
	var tween := ring.create_tween()
	tween.tween_property(ring, "scale", Vector3.ONE * radius, 0.23).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_callback(ring.queue_free)

func present_belt_reward(point: Vector2) -> void:
	_pulse(point, 1.55, "fff184")
	_pulse(point, 0.95, "fff8e8")

func sync_beat(delta: float, bat_state: Dictionary, overdrive: bool) -> void:
	if get_tree().paused:
		return
	audio.sync_beat(bat_state, overdrive)
	factory.present_beat(delta, bat_state.get("phase", 0.0), overdrive)

func present_theft(exit_position: Vector2, kind: StringName, score_loss: int, reserve_loss: float) -> void:
	if score_loss <= 0 and reserve_loss <= 0:
		return
	audio.play_cue(&"theft", &"theft")
	if theft_view.is_valid():
		var pixel := factory.project_belt_point(exit_position, 0.45)
		theft_view.call(pixel, kind, score_loss, reserve_loss)

func present_theft_event(event: Dictionary) -> void:
	present_theft(event.position, event.kind, event.score_loss, event.quota_loss)
