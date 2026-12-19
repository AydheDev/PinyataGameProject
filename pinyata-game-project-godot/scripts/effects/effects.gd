extends Node3D

const Burst = preload("res://scripts/effects/burst.gd")
const Shapes = preload("res://ToyShapes.gd")
const Settings = preload("res://scripts/core/settings.gd")
const Animal = preload("res://scenes/effects/AnimalVisual.tscn")
const Prop = preload("res://scripts/entities/obstacle_visual.gd")
const Factory = preload("res://scripts/environment/factory.gd")
const MAX_POSES := 24
@export_range(0.025, 0.1) var stop_per_kill := 0.065
@export_range(0.05, 0.4) var max_hold := 0.26
var source: Node
var factory: Factory
var cue: Node3D
var waiting: Node3D
var last_swing := -1
var hold_left := 0.0
var until_pop := 0.0
var spacing := 0.0
var batch_size := 1

var settings: Settings
var shapes := Shapes.new()
var bursts := Node3D.new()
var flashes := Node3D.new()
@export_range(1,32) var max_bursts := 12

func setup(main: Node) -> void:
	source = main
	settings = main.settings
	add_child(bursts)
	add_child(flashes)
	main.impact.connect(impact)
	main.destroyed.connect(destroyed)

func make_room(group: Node3D,limit: int) -> void:
	if group.get_child_count() >= limit:
		var oldest := group.get_child(0)
		group.remove_child(oldest)
		oldest.queue_free()

func impact(_id: int,point: Vector2) -> void:
	_flash(point, settings.impact_radius, false)

func _flash(point: Vector2, radius: float, boosted: bool) -> void:
	make_room(flashes,4)
	var flash := shapes.ring(flashes, 1.0, 0.073 if boosted else 0.043, "46fff2" if boosted else "ffe181")
	if boosted:
		shapes.ring(flash, 0.8, 0.029, "fff5a1")
		for i in 8:
			var angle := i * TAU / 8
			var ray := shapes.box(flash, Vector3(cos(angle), 0, sin(angle)) * 1.15, Vector3(0.25, 0.04, 0.07), "fff5a1")
			ray.rotation.y = -angle
	flash.position = Vector3(point.x,0.055,point.y)
	flash.scale = Vector3.ONE*0.12
	var tween := flash.create_tween()
	tween.tween_property(flash,"scale",Vector3.ONE*radius,0.15).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_callback(flash.queue_free)

func destroyed(_id: int,_kind: StringName,point: Vector2,_excess: float) -> void:
	make_room(bursts,max_bursts)
	var burst := Burst.new()
	bursts.add_child(burst)
	burst.position = Vector3(point.x,0,point.y)
	burst.start(settings.candy_count,settings.candy_lifetime)

func bind_environment(environment: Factory) -> void:
	if factory != null:
		return
	source.impact.disconnect(impact)
	source.destroyed.disconnect(destroyed)
	factory = environment
	factory.external_feedback = true
	waiting = Node3D.new()
	cue = Node3D.new()
	add_child(waiting)
	add_child(cue)
	cue.hide()
	for color in ["fff2ae", "ffba33", "38fff0"]:
		shapes.ring(cue, 1, 0.045, color)

func update_cue(state: Dictionary) -> void:
	if get_tree().paused:
		return
	var point: Vector2 = state.position
	var lead: float = state.next_impact_s
	var window: float = state.window_s
	var approach := minf(state.interval_s, window + 0.13)
	cue.visible = not is_holding() and lead <= approach
	cue.position = Vector3(point.x, 0.075, point.y)
	cue.scale = Vector3.ONE * lerpf(0.38, 0.98, clampf(lead / approach, 0, 1))
	var mode := 2 if state.armed else (1 if lead <= window else 0)
	for i in 3:
		cue.get_child(i).visible = i == mode

func present_swing(result: Dictionary) -> void:
	if get_tree().paused or result.swing_id <= last_swing:
		return
	last_swing = result.swing_id
	cue.hide()
	var kills: Array = result.kills
	factory.contact_shake(result.useful_damage, kills.size(), result.excess)
	_flash(result.center, result.get("radius", settings.impact_radius), result.boosted)
	if kills.is_empty():
		return
	# Gameplay has already removed these targets. Freeze only their copied poses.
	var count := mini(kills.size(), MAX_POSES - waiting.get_child_count())
	for i in count:
		var row: Dictionary = kills[i]
		var visual: Node3D
		if row.kind in [&"positive", &"negative"]:
			visual = Prop.new()
		else:
			visual = Animal.instantiate()
		waiting.add_child(visual)
		visual.configure(row.kind)
		var point: Vector2 = row.position
		visual.global_transform = row.get("visual_transform", Transform3D(Basis.IDENTITY, Vector3(point.x, 0, point.y)))
		visual.set_damage(1.0 - float(row.get("before", 1)) / maxf(0.001, row.get("max_hp", 1)))
		visual.set_meta("point", point)
	if is_holding():
		return
	var total := waiting.get_child_count()
	hold_left = minf(max_hold, stop_per_kill * total)
	var slots := mini(total, maxi(1, floori(hold_left * Engine.physics_ticks_per_second)))
	batch_size = ceili(float(total) / slots)
	spacing = hold_left / ceilf(float(total) / batch_size)
	until_pop = spacing
	_prime()

func _prime() -> void:
	for i in mini(batch_size, waiting.get_child_count()):
		waiting.get_child(i).scale *= 1.18

func _pop(count: int) -> void:
	factory.contact_shake(0, 0, 0)
	for i in mini(count, waiting.get_child_count()):
		var pose := waiting.get_child(0)
		var point: Vector2 = pose.get_meta("point")
		waiting.remove_child(pose)
		pose.queue_free()
		destroyed(0, &"", point, 0)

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
	until_pop -= delta
	if hold_left <= 0.000001:
		hold_left = 0
		_pop(waiting.get_child_count())
	elif until_pop <= 0.000001:
		_pop(batch_size)
		_prime()
		until_pop += spacing
	return true

func reset_feedback() -> void:
	for group in [waiting, flashes, bursts]:
		for child in group.get_children():
			group.remove_child(child)
			child.queue_free()
	cue.hide()
	hold_left = 0
	last_swing = -1
	factory.reset_shake()
