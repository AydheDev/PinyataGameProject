extends RefCounted

const Rules = preload("res://scripts/systems/survival_settings.gd")
const DEFAULTS = preload("res://resources/configuration/survival.tres")
signal changed
signal ended

var rules: Rules
var elapsed_s := 0.0
var score := 0
var mistakes := 0
var animal_escapes := 0
var negative_breaks := 0
var bonus_breaks := 0
var game_over := false
var _population: Node
var _last_swing := -1
var _factor := 1.0
var _base_interval := 0.0
var _applied_interval := 0.0
var _paced := true

# Scene reload supplies a fresh population and survival state.
func setup(population: Node, tuning: Rules = DEFAULTS, paced := true) -> void:
	assert(_population == null, "Create a fresh survival state on restart")
	_population = population
	rules = tuning.duplicate()
	_paced = paced
	_base_interval = population.main.settings.spawn_interval
	_applied_interval = _base_interval
	if _paced:
		_set_pace()
		population.spawn_delay = maxf(rules.first_arrival_delay_s, population.spawn_delay * _factor)
	population.swing_resolved.connect(_swing)
	population.target_escaped.connect(_escape)

func advance(delta: float) -> void:
	if game_over:
		return
	elapsed_s += delta
	if _paced:
		_set_pace()

func _set_pace() -> void:
	var settings = _population.main.settings
	if not is_equal_approx(settings.spawn_interval, _applied_interval):
		_base_interval = settings.spawn_interval / _factor
	_factor = rules.interval_multiplier(elapsed_s)
	_applied_interval = clampf(_base_interval * _factor, 0.1, 4.0)
	settings.spawn_interval = _applied_interval
	var combat = _population.combat
	combat.positive_start = rules.bonus_share * rules.ramp(elapsed_s, rules.bonus_onset_s)
	combat.positive_end = combat.positive_start
	combat.negative_start = rules.negative_share * rules.ramp(elapsed_s, rules.negative_onset_s)
	combat.negative_end = combat.negative_start

func _swing(result: Dictionary) -> void:
	if game_over or result.swing_id <= _last_swing:
		return
	_last_swing = result.swing_id
	for kill in result.kills:
		match kill.kind:
			&"bird": score += rules.bird_points
			&"donkey": score += rules.donkey_points
			&"turtle": score += rules.turtle_points
			&"positive":
				score += rules.bonus_points
				bonus_breaks += 1
			&"negative":
				mistakes += rules.negative_break_weight
				negative_breaks += 1
	if not result.kills.is_empty():
		_commit()

func _escape(_id: int, kind: StringName, _remaining_hp: float) -> void:
	if game_over or kind not in [&"bird", &"donkey", &"turtle"]:
		return
	animal_escapes += 1
	mistakes += rules.animal_escape_weight
	_commit()

func _commit() -> void:
	game_over = mistakes >= rules.mistake_limit
	mistakes = mini(mistakes, rules.mistake_limit)
	changed.emit()
	if game_over:
		ended.emit()

func hud() -> Dictionary:
	return {"score": score, "mistakes": mistakes, "mistake_limit": rules.mistake_limit,
		"animal_escapes": animal_escapes, "negative_breaks": negative_breaks,
		"bonus_breaks": bonus_breaks, "elapsed_s": elapsed_s, "game_over": game_over}
