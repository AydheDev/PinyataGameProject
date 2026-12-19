extends Node3D

const Shapes = preload("res://ToyShapes.gd")
const Factory = preload("res://CandyFactory.gd")
const Bat = preload("res://SwingBat.gd")
const Pinata = preload("res://Pinata.gd")
const Burst = preload("res://CandyBurst.gd")

const ToyScene = preload("res://Pinata.tscn")
const Combat = preload("res://Combat.gd")
const Display = preload("res://ReviewHUD.gd")

signal destroyed(animal: int, location: Vector3, excess: float)
signal escaped(animal: int, remaining: float)

@export var combat: Combat
@export_range(4.0, 10.0) var half_width := 6.0
@export_range(0.5, 6.0) var belt_speed := 2.45
@export_range(0.2, 2.0) var spawn_interval := 0.60
const ENTRY := -9.0
const EXIT := 9.0
const MAX_AIM_Z := 7.5

var smashed := 0
var missed := 0
var forecast: Dictionary = {}
var _hud := Display.new()
var _shake := 0.0
var _forecast_in := 0.0
var _show_radius := false

var _art := Shapes.new()
var _belt := Factory.new()
@onready var _bat: Bat = $Bat
var _camera := Camera3D.new()
var _toys: Array[Pinata] = []
var _recent: Array[float] = []
var _spawn_in := 0.35
var _finger := -1


func _ready() -> void:
	add_child(_camera)
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.position = Vector3(0, 18, 10)
	_camera.look_at(Vector3.ZERO)
	_camera.make_current()
	get_viewport().size_changed.connect(_frame_belt)
	_frame_belt()
	add_child(_belt)
	_belt.build(_art, half_width)
	add_child(_hud)
	_hud.connect_controls(self)
	_bat.build(_art)
	_bat.impact.connect(_strike)
	for row in range(13):
		_spawn(6.0 - row * 1.16)


func _frame_belt() -> void:
	var window_size := get_viewport().get_visible_rect().size
	_camera.keep_aspect = Camera3D.KEEP_HEIGHT
	_camera.size = maxf(18.8, (half_width * 2 + 2) * window_size.y / maxf(1.0, window_size.x))


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed and _finger == -1:
			_finger = event.index
			_aim(event.position)
		elif not event.pressed and event.index == _finger:
			_finger = -1
	elif event is InputEventScreenDrag:
		if event.index == _finger:
			_aim(event.position)
	elif event is InputEventMouse and _finger == -1 and event.device >= 0:
		_aim(event.position)


func _aim(pixel: Vector2) -> void:
	var ray := _camera.project_ray_normal(pixel)
	var origin := _camera.project_ray_origin(pixel)
	var point := origin + ray * ((Bat.HEIGHT - origin.y) / ray.y)
	_bat.target = Vector3(clampf(point.x, -half_width, half_width), 0, clampf(point.z, -MAX_AIM_Z, MAX_AIM_Z))


func _physics_process(delta: float) -> void:
	var distance := belt_speed * delta
	_belt.advance(distance)
	for i in range(_toys.size() - 1, -1, -1):
		var toy := _toys[i]
		toy.advance(delta, distance)
		if toy.position.z > EXIT:
			missed += 1
			escaped.emit(toy.animal, toy.remaining_hp())
			_remove(i)
	_resolve_contacts()
	_spawn_in -= delta
	if _spawn_in <= 0:
		_spawn(ENTRY)
		_spawn_in = spawn_interval * randf_range(0.76, 1.24)
	_bat.advance(delta)
	_shake = move_toward(_shake, 0.0, delta * 0.90)
	_camera.h_offset = _shake * sin(97.0 * _shake)
	_camera.v_offset = _shake * cos(97.0 * _shake)
	_forecast_in -= delta
	if _forecast_in <= 0.0:
		forecast = combat.estimate(_toys, _bat, belt_speed, EXIT, Vector2(half_width, MAX_AIM_Z), delta)
		_forecast_in = 0.25
		_hud.refresh(self, _bat, _toys.size())


func _spawn(z: float) -> void:
	var kind := randi_range(0, 2)
	var radius := Pinata.spawn_radius(kind)
	var limit := half_width - radius
	var chosen := 0.0
	var total := 0.0
	var surprise := randf() < 0.15
	# Weighted reservoir sample over continuous positions. Crowds lower the
	# chance of another spawn nearby, but only physical overlap rules it out.
	for attempt in range(5):
		var x := randf_range(-limit, limit)
		var crowd := 0.0
		var blocked := false
		for other in _toys:
			var gap := Vector2(x - other.position.x, z - other.position.z).length()
			if gap < radius + other.radius:
				blocked = true
				break
			crowd += maxf(0.0, 1.0 - gap / 3.4)
		if blocked:
			continue
		for previous in _recent:
			crowd += maxf(0.0, 1.0 - absf(previous - x) / 3.0)
		var weight := 1.0 if surprise else 1.0 / (1.0 + crowd * crowd)
		total += weight
		if randf() * total < weight:
			chosen = x
	if total == 0.0:
		return
	var toy: Pinata = ToyScene.instantiate()
	add_child(toy)
	toy.position = Vector3(chosen, 0, z)
	toy.setup(_art, kind, 1.0 if chosen < 0.0 else -1.0, combat.power)
	toy.velocity.x = randf_range(-0.6, 0.6)
	_toys.append(toy)
	_forecast_in = 0.0
	_recent.append(chosen)
	if _recent.size() > 6:
		_recent.pop_front()


func _resolve_contacts() -> void:
	for i in range(_toys.size()):
		var a := _toys[i]
		for j in range(i):
			var b := _toys[j]
			var gap := a.position - b.position
			var overlap := a.radius + b.radius - gap.length()
			if overlap <= 0.0:
				continue
			var normal := gap.normalized() if gap.length_squared() > 0.00001 else Vector3.RIGHT
			a.position += normal * overlap * 0.5
			b.position -= normal * overlap * 0.5
			var axis := Vector2(normal.x, normal.z)
			var push := maxf(0, (b.velocity - a.velocity).dot(axis)) * 0.6
			a.velocity += axis * push
			b.velocity -= axis * push
	for toy in _toys:
		var limit := half_width - toy.radius
		if absf(toy.position.x) > limit:
			toy.position.x = clampf(toy.position.x, -limit, limit)
			toy.velocity.x *= -0.45


func _strike(center: Vector3) -> void:
	_forecast_in = 0.0
	var wave := _art.ring(self, _bat.radius, 0.08, "ffec72")
	wave.position = Vector3(center.x, 0.18, center.z)
	wave.scale = Vector3.ONE * 0.16
	var ripple := create_tween()
	ripple.tween_property(wave, "scale", Vector3(1, 0.1, 1), 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	ripple.tween_callback(wave.queue_free)

	# A single sample per swing, iterated backwards so removals cannot skip a target.
	for i in range(_toys.size() - 1, -1, -1):
		var toy := _toys[i]
		var offset := Vector2(toy.position.x - center.x, toy.position.z - center.z)
		var distance := offset.length()
		var strength := combat.strength(distance, _bat.radius)
		if strength <= 0.0:
			continue
		var amount := strength * combat.base_damage * combat.power
		var excess := maxf(0, amount - toy.remaining_hp())
		if toy.take_hit(amount, offset.normalized() * strength * 3.2):
			smashed += 1
			_shake = minf(combat.max_shake, _shake + excess * 0.05)
			destroyed.emit(toy.animal, toy.position, excess)
			var burst := Burst.new()
			add_child(burst)
			burst.position = toy.position
			burst.scatter(_art)
			_remove(i)


func _remove(index: int) -> void:
	_toys[index].queue_free()
	_toys.remove_at(index)
	_forecast_in = 0.0


func review_action(action: String) -> void:
	match action:
		"restart":
			get_tree().paused = false
			get_tree().reload_current_scene()
			return
		"pause":
			_finger = -1
			get_tree().paused = not get_tree().paused
		"radius":
			_show_radius = not _show_radius
			_bat.set_radius_visible(_show_radius)
		"faster", "slower":
			belt_speed = clampf(belt_speed + (0.25 if action == "faster" else -0.25), 0.5, 6.0)
		"more", "less":
			spawn_interval = clampf(spawn_interval + (-0.1 if action == "more" else 0.1), 0.2, 2.0)
			_spawn_in = minf(_spawn_in, spawn_interval)
	_forecast_in = 0.0
	_hud.refresh(self, _bat, _toys.size())
