extends RefCounted

const Rules = preload("res://scripts/systems/survival_settings.gd")
const Catalogue = preload("res://scripts/entities/asset_catalogue.gd")
const Progression = preload("res://scripts/systems/progression.gd")
const Links = preload("res://scripts/systems/build_links.gd")
const Capacity = preload("res://scripts/systems/capacity.gd")
const DEFAULTS = preload("res://resources/configuration/survival.tres")
signal changed
signal ended
signal candy_stolen(event: Dictionary)
signal credited(swing_id: int, points: int, bonus_picks: int, actual_refill: float)
signal overdrive_ended(active_s: float)

const BeltStats = preload("res://scripts/systems/belt_stats.gd")

var rules: Rules
var _assets: Catalogue
var progression: Progression
var elapsed_s := 0.0
var score := 0
var overdrive_s := 0.0
var _stats_by_belt := BeltStats.new()
var _credited := {}
var _credit_swing := -1
var _animals_paid := 0
var _swing_bonus := 0
var combo_candy := 0
var chain_hits := 0
var chain_kills := 0
var reserve := 0.0
var overdrive := false
var animal_escapes := 0
var bonus_breaks := 0
var game_over := false
var _population: Node
var _last_swing := -1
var _factor := 1.0
var _base_interval := 0.0
var _applied_interval := 0.0
var _base_beat := 0.0
var _paced := true
var _final := {}
var _rng := RandomNumberGenerator.new()

func setup(population: Node, tuning: Rules = DEFAULTS, paced := true, seed_value := 0,
		assets: Catalogue = null) -> void:
	assert(_population == null, "Create a fresh survival state on restart")
	_population = population
	_assets = assets
	rules = tuning.for_run()
	_paced = paced
	if seed_value == 0:
		seed_value = population.spawn_seed
	if seed_value == 0:
		_rng.randomize()
		seed_value = _rng.seed
	_rng.seed = seed_value
	progression = Progression.new(rules.progression, seed_value ^ 0x517A)
	reserve = rules.capacity * rules.start_fraction
	_base_beat = population.main.settings.swing_interval
	_base_interval = population.main.settings.spawn_interval
	_applied_interval = _base_interval
	if _paced:
		_set_pace()
		population.spawn_delay = maxf(rules.first_arrival_delay_s, population.spawn_delay * _factor)
	population.swing_resolved.connect(_swing)
	population.contact_feedback.connect(_on_contact)
	population.exits_resolved.connect(_exits)

func advance(delta: float) -> void:
	if game_over or waiting_for_choice() or delta <= 0:
		return
	var was_active := overdrive
	if overdrive:
		var cost := rules.burn_cost(elapsed_s, overdrive_s, delta)
		if cost >= reserve - rules.capacity - 1e-9:
			var burn_time := minf(delta, rules.time_to_normal(elapsed_s, reserve - rules.capacity, overdrive_s))
			elapsed_s += burn_time
			delta -= burn_time
			reserve = rules.capacity
			_exit_overdrive()
		else:
			reserve -= cost
			elapsed_s += delta
			overdrive_s += delta
			delta = 0.0
	if delta > 0:
		var cost := rules.cost(elapsed_s, delta)
		if cost >= reserve - 1e-9:
			elapsed_s += rules.time_to_empty(elapsed_s, reserve)
			reserve = 0.0
			_finish()
			return
		reserve -= cost
		elapsed_s += delta
	if _paced:
		_set_pace()
	if was_active != overdrive:
		changed.emit()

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

func _exit_overdrive() -> void:
	overdrive_ended.emit(elapsed_s)
	overdrive = false
	overdrive_s = 0.0
	_sync_beat()

func _sync_beat() -> void:
	_population.main.settings.swing_interval = effective_stats(&"bat").interval_s

func _stats(mode: StringName, counters: Dictionary, active: bool, id: StringName = &"") -> Dictionary:
	var values := progression.stats(mode, counters, id)
	if values.is_empty():
		return {}
	if active:
		values.radius *= rules.radius_multiplier
		values.speed *= rules.speed_multiplier
		values.effect *= rules.effect_multiplier
		values.points *= rules.animal_multiplier
	values.interval_s = _base_beat / values.speed
	values.overdrive = active
	return values

func effective_stats(mode: StringName = &"smash") -> Dictionary:
	return _stats(mode, progression.hits, overdrive)

func preview(id: StringName, mode: StringName = &"smash") -> Dictionary:
	return _stats(mode, progression.hits, overdrive, id)

func strike_profile(mode: StringName, base_profile: Dictionary) -> Dictionary:
	var result := base_profile.duplicate(true)
	var stats := effective_stats(mode)
	result.mode = &"smash"
	result.contact_s = elapsed_s
	result.point_multiplier = stats.points
	result.radius = base_profile.get("radius", _population.main.settings.impact_radius) * stats.radius
	result.damage_multiplier = base_profile.get("damage_multiplier", 1.0) * stats.damage
	result.effect_scale = stats.effect
	result.overdrive = stats.overdrive
	result.triggers = stats.triggers
	result.links = Links.profile(progression.config, progression.ranks, stats.triggers)
	return result

# A normal kill is already visible and removed at contact. Credit it immediately
# so an unrelated escape during the late window sees the correct balances.
# Only the additional kills of a late upgrade can earn a second delta.
func _on_contact(result: Dictionary) -> void:
	if game_over or result.swing_id <= _last_swing or _population.pending.is_empty():
		return
	_credit(result)
	changed.emit()

func _credit(result: Dictionary) -> void:
	if result.swing_id != _credit_swing:
		_credit_swing = result.swing_id
		_credited.clear()
		_animals_paid = 0
		_swing_bonus = 0
	var multiplier: float = result.get("point_multiplier", effective_stats().points)
	var points := 0
	var rewards := 0
	for kill in result.kills:
		if _credited.has(kill.id):
			continue
		_credited[kill.id] = true
		var terms := _terms(kill, &"reward")
		if terms.is_empty():
			continue
		if terms.is_parcel:
			bonus_breaks += 1
			points += terms.reward
			if _rng.randf() < rules.belt_reward_chance:
				rewards += 1
		else:
			_stats_by_belt.kill(kill.position, _population.main.settings.belt_length,
				result.get("contact_s", elapsed_s))
			points += roundi(terms.reward * multiplier)
			if _animals_paid > 0 and _animals_paid <= Links.MAX_EXTRAS:
				var bonus: int = result.get("links", {}).get("candy", 0)
				points += bonus
				_swing_bonus += bonus
				combo_candy += bonus
			_animals_paid += 1
	if points == 0 and rewards == 0:
		return
	score += points
	progression.earn(points, rewards)
	var refill := points * (rules.refill_fraction if result.get("overdrive", overdrive) else 1.0)
	var previous_reserve := reserve
	reserve = minf(2.0 * rules.capacity, reserve + refill)
	if not overdrive and reserve >= 2.0 * rules.capacity:
		overdrive = true
		overdrive_s = 0.0
		_sync_beat()
	credited.emit(result.swing_id, points, rewards, reserve - previous_reserve)

# Use the immutable contact/exit snapshot, even if a late hit settles later.
func _terms(row: Dictionary, field: StringName) -> Dictionary:
	if _assets == null:
		# Standalone historical fixtures have no level catalogue.
		var parcel: bool = row.kind == &"positive"
		var prefix := "bonus" if parcel else String(row.kind)
		var key := prefix + ("_points" if field == &"reward" else "_theft")
		return {"is_parcel": parcel, field: rules.get(key)} if key in rules else {}
	if row.has(field) and row.has("is_parcel"):
		return row
	var entry := _assets.find_actor(row.kind)
	if entry == null:
		push_error("No Catalogue entry for '%s'." % row.kind)
		return {}
	return {"is_parcel": entry.is_parcel, field: entry.get(field)}

func _swing(result: Dictionary) -> void:
	if game_over or result.swing_id <= _last_swing:
		return
	_last_swing = result.swing_id
	_credit(result)
	result.combo_candy = _swing_bonus
	chain_hits += result.get("chain_hits", 0)
	chain_kills += result.get("chain_kills", 0)
	if result.animal_hit:
		progression.record_hit(&"smash", progression.hits)
	changed.emit()

# Population removes each exiting target once, then delivers the whole physics
# tick in ID order so even a depleted meter includes every simultaneous exit.
func _exits(rows: Array) -> void:
	if game_over:
		return
	var events := []
	for row in rows:
		var terms := _terms(row, &"theft")
		if terms.is_empty() or terms.is_parcel:
			continue
		var amount: int = terms.theft
		var score_loss := mini(amount, score)
		var quota_loss := minf(amount, reserve)
		score -= score_loss
		reserve -= quota_loss
		animal_escapes += 1
		_stats_by_belt.escape(elapsed_s)
		events.append({"id": row.id, "kind": row.kind, "position": row.position,
			"amount": amount, "score_loss": score_loss, "quota_loss": quota_loss})
	if events.is_empty():
		return
	if overdrive and reserve <= rules.capacity:
		_exit_overdrive()
	for event in events:
		candy_stolen.emit(event)
	if reserve <= 0:
		_finish()
	else:
		changed.emit()

func belt_stats() -> Dictionary:
	return _stats_by_belt.snapshot()

func waiting_for_choice() -> bool:
	return progression.pending > 0 and _population.pending.is_empty()

func choose(id: StringName) -> bool:
	if game_over or not waiting_for_choice() or not progression.choose(id):
		return false
	_sync_beat()
	changed.emit()
	return true

func hud() -> Dictionary:
	if game_over:
		return summary()
	return {"score": score, "xp": progression.xp, "reserve": reserve, "capacity": rules.capacity,
		"fraction": reserve / rules.capacity, "overdrive": overdrive,
		"overdrive_s": overdrive_s, "animal_rate_multiplier": 1.0 + (rules.arrival_boost() if overdrive else 0.0),
		"drain_per_s": rules.burn(elapsed_s, overdrive_s) if overdrive else rules.drain(elapsed_s),
		"level": progression.level, "level_floor": progression.level_floor,
		"next_level_xp": progression.next_level_xp, "pending": progression.pending,
		"choices": progression.choices.duplicate(true), "ranks": progression.ranks.duplicate(),
		"hits": progression.hits.duplicate(), "elapsed_s": elapsed_s, "game_over": false,
		"animal_escapes": animal_escapes, "animal_kills": _stats_by_belt.total.kills,
		"bonus_breaks": bonus_breaks, "combo_candy": combo_candy,
		"chain_hits": chain_hits, "chain_kills": chain_kills}

func summary() -> Dictionary:
	return _final.duplicate(true)

func _finish() -> void:
	# Finalize already-applied hits before the terminal snapshot. Their kills
	# have already paid at contact and remain protected by _credited.
	if _population.bat != null:
		_population.bat.cancel_primary()
	_final = hud()
	_final.game_over = true
	_final.belt_stats = belt_stats()
	_final.links = progression.active_links()
	_final.pending = 0
	_final.choices = []
	game_over = true
	progression = Progression.new(rules.progression, 0)
	_credited.clear()
	score = 0
	overdrive_s = 0.0
	overdrive = false
	_population.main.settings.swing_interval = _base_beat
	elapsed_s = 0.0
	animal_escapes = 0
	bonus_breaks = 0
	combo_candy = 0
	chain_hits = 0
	chain_kills = 0
	_animals_paid = 0
	changed.emit()
	ended.emit()

func forecast(bat: Dictionary, rows: Array, mode: StringName = &"smash", trace := false,
		combat: Resource = Capacity.DEFAULT_COMBAT) -> Dictionary:
	var counters := progression.hits.duplicate()
	if _population.pending.get("animal_hit", false):
		progression.record_hit(&"smash", counters)
	var seconds_left := rules.time_to_normal(elapsed_s, reserve - rules.capacity, overdrive_s) if overdrive else 0.0
	var motion := bat.duplicate()
	var base_interval: float = _stats(mode, counters, false).interval_s
	# Bat retains elapsed seconds when Overdrive expires during a wind-up.
	if overdrive and motion.next_impact_s >= seconds_left:
		motion.next_impact_s += base_interval - motion.interval_s
	var predict := func(at: float, hit: bool) -> Dictionary:
		if hit:
			progression.record_hit(mode, counters)
		var values := _stats(mode, counters, at < seconds_left)
		if not hit and motion.get("armed", false) and is_equal_approx(at, motion.next_impact_s):
			values.links = Links.profile(progression.config, progression.ranks, values.triggers)
		if at + values.interval_s >= seconds_left:
			values.interval_s = base_interval
		return values
	return Capacity.forecast(_population.main.settings, motion, rows, trace, combat, predict)
