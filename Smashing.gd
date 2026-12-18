extends Node3D

const Shapes = preload("res://ToyShapes.gd")
const Factory = preload("res://CandyFactory.gd")
const Bat = preload("res://SwingBat.gd")
const Pinata = preload("res://Pinata.gd")
const Burst = preload("res://CandyBurst.gd")

const HALF_WIDTH := 6.0
const ENTRY := -9.0
const EXIT := 9.0
const SPEED := 2.45
const MAX_DAMAGE := 3.0

var _art := Shapes.new()
var _belt := Factory.new()
var _bat := Bat.new()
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
	_belt.build(_art, HALF_WIDTH)
	add_child(_bat)
	_bat.build(_art)
	_bat.impact.connect(_strike)
	for row in range(13):
		_spawn(6.0 - row * 1.16)


func _frame_belt() -> void:
	var window_size := get_viewport().get_visible_rect().size
	_camera.size = maxf(14.4, 16.8 * window_size.y / maxf(1.0, window_size.x))


func _input(event: InputEvent) -> void:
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
	_bat.target = Vector3(clampf(point.x, -HALF_WIDTH, HALF_WIDTH), 0, clampf(point.z, -7.5, 7.5))


func _physics_process(delta: float) -> void:
	var distance := SPEED * delta
	_belt.advance(distance)
	for i in range(_toys.size() - 1, -1, -1):
		var toy := _toys[i]
		toy.advance(delta, distance)
		if toy.position.z > EXIT:
			_remove(i)
	_resolve_contacts()
	_spawn_in -= delta
	if _spawn_in <= 0:
		_spawn(ENTRY)
		_spawn_in = randf_range(0.32, 0.57)
	_bat.advance(delta)


func _spawn(z: float) -> void:
	var kind := randi_range(0, 2)
	var radius := Pinata.spawn_radius(kind)
	var limit := HALF_WIDTH - radius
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
	var toy := Pinata.new()
	add_child(toy)
	toy.position = Vector3(chosen, 0, z)
	toy.setup(_art, kind, 1.0 if chosen < 0.0 else -1.0)
	toy.velocity.x = randf_range(-0.6, 0.6)
	_toys.append(toy)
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
		var limit := HALF_WIDTH - toy.radius
		if absf(toy.position.x) > limit:
			toy.position.x = clampf(toy.position.x, -limit, limit)
			toy.velocity.x *= -0.45


func _strike(center: Vector3) -> void:
	var wave := _art.ring(self, Bat.RADIUS, 0.08, "ffec72")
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
		if distance >= Bat.RADIUS:
			continue
		var strength := 1.0 - smoothstep(Bat.FULL_RADIUS, Bat.RADIUS, distance)
		if toy.take_hit(MAX_DAMAGE * strength, offset.normalized() * strength * 3.2):
			var burst := Burst.new()
			add_child(burst)
			burst.position = toy.position
			burst.scatter(_art)
			_remove(i)


func _remove(index: int) -> void:
	_toys[index].queue_free()
	_toys.remove_at(index)
