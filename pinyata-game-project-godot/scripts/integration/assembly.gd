extends Node3D

const FactoryScene = preload("res://scenes/environment/Environment.tscn")
const PopulationScene = preload("res://scenes/entities/Population.tscn")
const BatScene = preload("res://scenes/player/Bat.tscn")
const EffectsScene = preload("res://scenes/effects/Effects.tscn")
const Capacity = preload("res://scripts/systems/capacity.gd")
const Survival = preload("res://scripts/systems/survival.gd")
const SAMPLE_SECONDS := 0.25
const LOAD_WINDOW := 120 # 30 seconds at four samples per second.

var main: Node
var environment := FactoryScene.instantiate()
var population := PopulationScene.instantiate()
var bat := BatScene.instantiate()
var effects := EffectsScene.instantiate()
var survival := Survival.new()
var _damage := Label.new()
var _cached := {}
var _until_sample := 0.0
var _load_history: Array[Vector2] = []
var _hp_sum := 0.0
var _useful_sum := 0.0

func setup(owner_main: Node) -> void:
	main = owner_main
	for component in [environment, population, bat, effects]:
		add_child(component)
		component.setup(main)
	main.aim_requested.connect(_aim)
	main.radius_changed.connect(bat.set_radius_visible)
	survival.setup(population)
	effects.bind_environment(environment)
	bat.strike_contact.connect(population.resolve_impact)
	population.swing_resolved.connect(effects.present_swing)
	var review = main.get_node("Review")
	population.swing_resolved.connect(review.show_result)
	survival.changed.connect(func(): review.show_survival(survival.hud()))
	survival.ended.connect(_end_run)
	review.show_survival(survival.hud())
	main.tuning_changed.connect(_sample)

	# Extend the Lead's F1 panel without taking over input or its text updates.
	var debug: Label = main.get_node("Review").debug
	debug.add_sibling(_damage)
	_damage.name = "Damage"
	_damage.visible = debug.visible
	debug.visibility_changed.connect(func(): _damage.visible = debug.visible)
	_sample()

func _aim(pixel: Vector2) -> void:
	if input_locked():
		return
	var point = main.project_to_belt(environment.stable_camera(), pixel)
	if point != null:
		bat.set_target(point)

func input_locked() -> bool:
	return get_tree().paused or survival.game_over or effects.is_holding()

func forward_primary(event: InputEvent, blocked: bool) -> void:
	if bat.forward_primary(event, blocked or input_locked()):
		effects.update_cue(bat.snapshot())
		_sample()

func _end_run() -> void:
	bat.cancel_primary()
	effects.cue.hide()

func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED and main != null:
		_sample()

func _physics_process(delta: float) -> void:
	if effects.advance_feedback(delta) or survival.game_over:
		return
	environment.advance(delta)
	survival.advance(delta)
	population.advance(delta)
	if survival.game_over:
		_sample()
		return
	var previous_swing: int = bat.swing_id
	bat.advance(delta)
	if survival.game_over:
		_sample()
		return
	effects.update_cue(bat.snapshot())
	_until_sample -= delta
	if _until_sample <= 0.000001:
		_until_sample += SAMPLE_SECONDS
		_sample(true)
	elif bat.swing_id != previous_swing:
		_sample()

func _sample(record := false) -> void:
	_cached = Capacity.forecast(main.settings, bat.snapshot(), population.snapshot(), false, bat.combat)
	# Pausing and changing the tuning refresh the reading without adding time.
	if record:
		var sample := Vector2(_cached.remaining_hp, _cached.achievable)
		_load_history.append(sample)
		_hp_sum += sample.x
		_useful_sum += sample.y
		if _load_history.size() > LOAD_WINDOW:
			var expired: Vector2 = _load_history.pop_front()
			_hp_sum -= expired.x
			_useful_sum -= expired.y
	_cached.mean_hp = _hp_sum / maxi(1, _load_history.size())
	_cached.window_s = _load_history.size() * SAMPLE_SECONDS
	# Ratio of sums keeps empty and unreachable snapshots in the window.
	_cached.mean_load = Capacity.load_ratio(_hp_sum, _useful_sum)
	var multiplier: float = bat.combat.boosted_damage if bat.armed else 1.0
	_damage.text = "Damage %.2f at centre" % (main.settings.damage_at(0.0) * multiplier)
	if _cached.limited:
		_damage.text += "   Forecast capped"

func metrics() -> Dictionary:
	return _cached.duplicate()
