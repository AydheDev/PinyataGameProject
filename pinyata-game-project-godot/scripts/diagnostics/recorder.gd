extends RefCounted
## Observes the live Assembly. No input, gameplay RNG, scheduling or state writes.
const Journal = preload("res://scripts/diagnostics/journal.gd")
var logbook := Journal.new()
var running := false
var source := ""
var _game: Node
var _run
var _start_us := 0
var _last_swing := -1
var _combo_total := 0
var _level := 1
var _previous := {}
var _blocks := {}
var _t := 0.0
var _q := 0.0
var _od_start := -1.0
var _od_end := -1.0
var _theft_end := false
var _sample_at := 1.0
var _since := 0.0
var _q_area := 0.0
var _min_q := 0.0
var _drain := 0.0
var _burn := 0.0
var _peak := 0.0
var _od_time := 0.0
var _offered := false
var _offer_wall := 0.0

func initial_settings(game: Node) -> Dictionary:
	if game.main.playtest.get("disabled", false):
		return {}
	# Capture before Survival applies the opening arrival multiplier.
	var settings: Dictionary = Journal.snapshot(game.main.settings)
	settings.erase("run_seed")
	for key in ["bird_hp", "donkey_hp", "turtle_hp"]:
		settings.erase(key)
	var bat: Dictionary = Journal.snapshot(game.bat.combat)
	var population: Dictionary = Journal.snapshot(game.population.combat)
	bat.erase("positive_hp")
	population.erase("positive_hp")
	return {"game": settings, "combat": bat, "population_combat": population,
		"catalogue": game.main.catalogue.fingerprint(),
		"encounters": game.population.encounter_snapshot(),
		"hit_stop": {"single_s": game.effects.single_hold, "max_s": game.effects.max_hold},
		"physics_hz": Engine.physics_ticks_per_second}

func attach(game: Node, options: Dictionary, tuning: Dictionary) -> void:
	if options.get("disabled", false):
		return
	_game = game
	_run = game.survival
	var pop = game.population
	var scripted := DisplayServer.get_name() == "headless" or game.get_tree().get_script() != null or options.has("policy")
	source = "scripted" if scripted else "manual"
	tuning.survival = Journal.snapshot(_run.rules)
	for key in ["bird_points", "donkey_points", "turtle_points", "bonus_points", "bird_theft", "donkey_theft", "turtle_theft"]:
		tuning.survival.erase(key)
	var header := {"game": ProjectSettings.get_setting("application/config/name"),
		"engine": Engine.get_version_info().string, "build": Journal.build_id(),
		"preset": options.get("preset", "candidate"),
		"tuning": tuning, "tuning_id": JSON.stringify(tuning, "", true, true).sha256_text().left(16),
		"seed": game.main.settings.run_seed, "population_seed": str(pop.rng.seed),
		"reward_seed": str(_run._rng.seed), "source": source,
		"policy": options.get("policy", source), "perks": options.get("perks", "player"),
		"protocol": options.get("protocol", ""), "limit_s": options.get("limit_s", 0),
		"physics_hz": Engine.physics_ticks_per_second}
	_start_us = Time.get_ticks_usec()
	logbook.start(options.get("folder", Journal.ROOT.path_join(source)), header)
	if logbook.status != "Recording":
		return
	running = true
	_q = _run.reserve
	_min_q = _q
	game.main.spawned.connect(_spawn)
	game.main.tuning_changed.connect(_tuning)
	pop.swing_resolved.connect(_swing)
	pop.exits_resolved.connect(_exits)
	_run.credited.connect(_credit)
	_run.overdrive_ended.connect(_od_exit)
	_run.candy_stolen.connect(_theft)
	_sample()

func wall() -> float:
	return (Time.get_ticks_usec() - _start_us) * 0.000001

func _event(name: String, fields: Dictionary, at := -1.0) -> void:
	if not running:
		return
	fields.event = name
	fields.t = _t if at < 0 else at
	fields.wall = wall()
	logbook.append(fields)

func _tuning() -> void:
	var s = _game.main.settings
	_event("adjust", {"power": s.power, "speed": s.belt_speed, "spawn_interval": s.spawn_interval})

func _spawn(id: int) -> void:
	var item = _game.population.active.back()
	_event("spawn", {"id": id, "kind": item.kind, "is_parcel": item.is_parcel, "hp": item.max_hp})

func _swing(result: Dictionary, open_at_exit := false) -> void:
	if result.swing_id <= _last_swing:
		return
	_last_swing = result.swing_id
	var hits := []
	for h in result.hits:
		hits.append({"id": h.id, "kind": h.kind, "is_parcel": h.is_parcel, "applied": h.applied, "useful": h.useful,
			"overkill": h.excess, "kill": h.destroyed, "chain": h.has("arc_from"),
			"belt_pct": clampf(50 + 100 * h.position.y / _game.main.settings.belt_length, 0, 100)})
	_event("swing", {"id": result.swing_id, "timed": result.boosted, "late": result.late,
		"lead_s": result.press_lead_s if result.boosted else null, "open_at_exit": open_at_exit,
		"animal_hit": result.animal_hit, "hits": hits, "max_damage": result.max_damage,
		"radius": result.radius, "settled_s": _t}, result.contact_s)

func _interval(name: String) -> Dictionary:
	var prev: Dictionary = _previous.get(name, {"t": 0.0, "wall": 0.0})
	var now := wall()
	_previous[name] = {"t": _t, "wall": now}
	return {"interval_s": _t - prev.t, "interval_wall_s": now - prev.wall}

func _credit(swing: int, points: int, bonus: int, refill: float) -> void:
	var progress = _run.progression
	_q = _run.reserve
	var combo: int = _run.combo_candy - _combo_total
	_combo_total = _run.combo_candy
	_event("credit", {"swing": swing, "points": points, "combo_candy": combo, "bonus": bonus, "refill": refill,
		"quota": _q, "score": _run.score, "xp": progress.xp, "pending": progress.pending})
	while _level < progress.level:
		_level += 1
		var fields := _interval("level")
		fields.merge({"level": _level, "xp": progress.xp, "score": _run.score})
		_event("level", fields)
	if _run.overdrive and _od_start < 0:
		_od_start = _t
		_event("od_start", {"quota": _q})

func _od_exit(at: float) -> void:
	_od_end = at
	_peak = maxf(_peak, _run.rules.burn(at, at - _od_start))
	_event("od_end", {"duration_s": at - _od_start}, at)
	_od_start = -1.0

func _theft(row: Dictionary) -> void:
	_q = _run.reserve
	_min_q = minf(_min_q, _q)
	_theft_end = _q <= 0
	_event("theft", {"id": row.id, "kind": row.kind, "quota_loss": row.quota_loss,
		"score_loss": row.score_loss, "quota": _q, "score": _run.score, "xp": _run.progression.xp})

func _exits(rows: Array) -> void:
	for row in rows:
		_event("escape", {"id": row.id, "kind": row.kind, "is_parcel": row.is_parcel, "hp": row.remaining_hp})

func block(reason: String, active: bool) -> void:
	if not running or active == _blocks.has(reason):
		return
	if active:
		_blocks[reason] = wall()
		_event("blocked", {"reason": reason})
	else:
		_event("resumed", {"reason": reason, "duration_wall_s": wall() - _blocks[reason]})
		_blocks.erase(reason)
	if reason != "hit_stop":
		logbook.flush()

func offer() -> void:
	if not running or _offered or not _run.waiting_for_choice():
		return
	block("choice", true)
	var cards := []
	for card in _run.progression.choices:
		cards.append({"id": card.id, "rank": card.rank})
	_offered = true
	_offer_wall = wall()
	_event("offer", {"cards": cards, "pending": _run.progression.pending})
	logbook.flush()

func chosen(id: StringName) -> void:
	if not running:
		return
	var fields := _interval("choice")
	fields.merge({"id": id, "ranks": _run.progression.ranks, "links": _run.progression.active_links(), "offer_wall_s": wall() - _offer_wall,
		"level": _level, "score": _run.score, "xp": _run.progression.xp})
	_event("choice", fields)
	_offered = false
	if _run.waiting_for_choice():
		offer()
	else:
		block("choice", false)

# Called immediately after production and before any spawn, exit or contact.
# Quota deltas therefore never include theft or earnings. OD can end mid-tick.
func production() -> void:
	if not running:
		return
	var now: float = _run.elapsed_s
	var quota: float = _run.reserve
	if _run.game_over:
		var last: Dictionary = _run.summary()
		now = last.elapsed_s
		quota = last.reserve
	var cost := maxf(0, _q - quota)
	var stop := now if _od_start >= 0 else _od_end
	if stop > _t:
		_od_time += stop - _t
		var od_cost := cost if _od_start >= 0 else maxf(0, _q - _run.rules.capacity)
		_burn += od_cost
		cost -= od_cost
	_drain += maxf(0, cost)
	_q_area += (now - _t) * (_q + quota) * 0.5
	_q = quota
	_min_q = minf(_min_q, _q)
	_t = now
	if _od_start >= 0:
		_peak = maxf(_peak, _run.rules.burn(now, now - _od_start))
	if now + 1e-8 >= _sample_at:
		_sample()
		_sample_at += 1.0

func _sample() -> void:
	var state: Dictionary = _run.hud()
	var active := 0
	var hp := 0.0
	var by_kind := {}
	for item in _game.population.active:
		if not item.is_parcel:
			active += 1
			hp += item.remaining_hp
			by_kind[item.kind] = by_kind.get(item.kind, 0) + 1
	var cfg = _game.main.settings
	_event("sample", {"dt": _t - _since, "quota": _q, "min_quota": _min_q, "quota_area": _q_area,
		"drain": _drain, "burn": _burn, "peak_burn": _peak, "od_s": _od_time,
		"score": state.score, "xp": state.xp, "level": state.level, "active": active,
		"kinds": by_kind, "hp": hp, "density": active / (cfg.belt_width * cfg.belt_length),
		"spawn_interval": cfg.spawn_interval})
	_since = _t
	_min_q = _q
	_q_area = 0.0
	_drain = 0.0
	_burn = 0.0
	_peak = 0.0
	_od_time = 0.0

func finish(reason: String) -> void:
	if not running:
		return
	if _run.game_over:
		reason = "theft" if _theft_end else "depletion"
	# A quit may leave an ordinary contact applied but still upgradable.
	if not _game.population.pending.is_empty():
		_swing(_game.population.pending, true)
	for key in _blocks.keys():
		block(key, false)
	if _od_start >= 0:
		_event("od_cut", {"duration_s": _t - _od_start})
	_sample()
	var state: Dictionary = _run.hud()
	logbook.finish({"event": "end", "t": _t, "wall": wall(), "reason": reason,
		"quota": state.reserve, "score": state.score, "xp": state.xp, "level": state.level,
		"ranks": state.ranks, "kills": state.animal_kills, "escapes": state.animal_escapes,
		"belt": _run.belt_stats(), "swings": maxi(0, _last_swing)})
	running = false
