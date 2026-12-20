extends Node3D

const FactoryScript = preload("res://scripts/environment/factory.gd")
const PopulationScript = preload("res://scripts/entities/population.gd")
const BatScript = preload("res://scripts/player/bat.gd")
const EffectsScript = preload("res://scripts/effects/effects.gd")
const Capacity = preload("res://scripts/systems/capacity.gd")
const Survival = preload("res://scripts/systems/survival.gd")
const SAMPLE_SECONDS := 0.25
const LOAD_WINDOW := 120 # 30 seconds at four samples per second.

var main: Node
@export var environment: FactoryScript
@export var simulation: Node3D
@export var population: PopulationScript
@export var bat: BatScript
@export var effects: EffectsScript
var survival := Survival.new()
var monitor := preload("res://scripts/diagnostics/recorder.gd").new()
var review: CanvasLayer
var _cached := {}
var _until_sample := 0.0
var _load_history: Array[Vector2] = []
var _hp_sum := 0.0
var _useful_sum := 0.0

func _ready() -> void:
	set_physics_process(false)

# Keep the placed instances (including edited children) unless the level
# selected another component scene. Never edit the shared PackedScene.
func _component(placed: Node3D, selected: PackedScene, contract: Script) -> Node3D:
	if not selected.resource_path.is_empty() and placed.scene_file_path == selected.resource_path:
		return placed
	var replacement := selected.instantiate()
	if not is_instance_of(replacement, contract):
		push_error("Catalogue %s must use %s or a derived controller." % [placed.name, contract.resource_path])
		if replacement != null:
			replacement.free()
		return null
	var index := placed.get_index()
	replacement.name = placed.name
	simulation.remove_child(placed)
	placed.queue_free()
	simulation.add_child(replacement)
	simulation.move_child(replacement, index)
	return replacement

func setup(owner_main: Node) -> bool:
	main = owner_main
	review = main.review
	if environment == null or simulation == null or population == null or bat == null or effects == null:
		push_error("World needs Environment, Simulation, Population, Bat and Effects references.")
		return false
	for actor in [population, bat, effects]:
		if actor.get_parent() != simulation:
			push_error("World requires Population, Bat and Effects directly under Simulation.")
			return false
	bat = _component(bat, main.catalogue.bat_scene, BatScript)
	effects = _component(effects, main.catalogue.effects_scene, EffectsScript)
	if bat == null or effects == null:
		return false
	bat.catalogue = main.catalogue
	population.catalogue = main.catalogue
	effects.catalogue = main.catalogue
	bat.combat = main.combat
	population.combat = main.combat
	population.encounter_schedule = main.encounters
	population.spawn_seed = main.settings.run_seed
	var preset: String = main.playtest.get("preset", "candidate")
	if preset in ["reference", "systems"]:
		population.encounter_preset = &"reference"
	# Only Assembly drives the bat. Pausing Bat directly would settle an open late window.
	bat.process_mode = Node.PROCESS_MODE_ALWAYS
	var use_balance_size: bool = main.dimensions_from_balance or preset in ["reference", "systems"]
	if not environment.setup(main, use_balance_size):
		return false
	simulation.global_transform = environment.belt_transform
	if not population.setup(main) or not bat.setup(main) or not effects.setup(main):
		return false
	get_viewport().size_changed.connect(_update_picker_bounds)
	_update_picker_bounds()
	main.aim_requested.connect(_aim)
	main.radius_changed.connect(bat.set_radius_visible)
	var rules: Survival.Rules = main.survival_rules
	if preset in ["reference", "encounters"]:
		rules = Survival.Rules.new()
		rules.preset = Survival.Rules.Preset.REFERENCE
	var initial: Dictionary = monitor.initial_settings(self)
	survival.setup(population, rules, true, 0, main.catalogue)
	population.bind_combat(bat, survival)
	effects.bind_environment(environment)
	effects.theft_view = review.flow.show_theft
	survival.candy_stolen.connect(effects.present_theft_event)
	population.contact_feedback.connect(effects.present_swing)
	population.upgrade_feedback.connect(effects.present_upgrade)
	population.swing_resolved.connect(review.show_result)
	population.belt_reward.connect(review.picker.notify_belt_reward)
	review.picker.selected.connect(_choose)
	main.tuning_changed.connect(_sample)
	monitor.attach(self, main.playtest, initial)
	_sample()
	set_physics_process(true)
	return true

func _update_picker_bounds() -> void:
	if not is_inside_tree():
		return
	var screen := get_viewport().get_visible_rect().size
	if screen.x <= 0 or screen.y <= 0:
		return
	environment.stable.sync_lens()
	review.picker.set_belt_rect(environment.projected_belt_rect())

func _choose(id: StringName) -> void:
	if not is_inside_tree() or not survival.waiting_for_choice() or not survival.choose(id):
		return
	monitor.chosen(id)
	review.sync_offer()
	if not survival.waiting_for_choice():
		get_tree().paused = false
		_sample()

func _check_run() -> bool:
	if survival.game_over or survival.waiting_for_choice():
		# The picker owns releases while visible. Clear any held strike pointer
		# only after settlement, preserving the late window on manual pause.
		bat.cancel_primary()
		main.clear_pointers()
		review.sync_offer()
		if survival.game_over:
			monitor.finish("loss")
		else:
			monitor.offer()
		get_tree().paused = true
		return false
	return true

func _aim(pixel: Vector2) -> void:
	if input_locked():
		return
	var point = main.project_to_belt(environment.stable_camera(), pixel)
	if point != null:
		bat.set_target(point)

func input_locked() -> bool:
	return get_tree().paused or survival.game_over or survival.waiting_for_choice() or effects.is_holding()

func forward_primary(event: InputEvent, blocked: bool) -> void:
	var unavailable := get_tree().paused or survival.game_over or survival.waiting_for_choice()
	if bat.forward_primary(event, blocked or unavailable or (effects.is_holding() and not bat.late_open)):
		if _check_run():
			effects.update_cue(bat.snapshot())
			_sample()

func _physics_process(delta: float) -> void:
	if not _check_run():
		return
	var holding: bool = effects.advance_feedback(delta)
	monitor.block("hit_stop", holding)
	if holding:
		bat.advance_hold(delta)
		_present_beat(delta)
		_check_run()
		return
	population.advance_production(delta)
	monitor.production()
	if not _check_run():
		return
	environment.advance(delta)
	population.advance(delta)
	if not _check_run():
		return
	var previous_swing: int = bat.swing_id
	bat.advance(delta)
	_present_beat(delta)
	if not _check_run():
		return
	_until_sample -= delta
	if _until_sample <= 0.000001:
		_until_sample += SAMPLE_SECONDS
		_sample(true)
	elif bat.swing_id != previous_swing:
		_sample()

func _present_beat(delta: float) -> void:
	var beat: Dictionary = bat.snapshot()
	effects.sync_beat(delta, beat, survival.overdrive)
	effects.update_cue(beat)

func _sample(record := false) -> void:
	_cached = survival.forecast(bat.snapshot(), population.snapshot(), &"smash", false, bat.combat)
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

func metrics() -> Dictionary:
	return _cached.duplicate()
