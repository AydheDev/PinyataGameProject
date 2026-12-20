extends RefCounted
## Reduce one v1 stream. Contact timestamps can precede credit/settlement rows.
const Journal = preload("res://scripts/diagnostics/journal.gd")
var header := {}
var end := {}
var total := {}
var buckets := {}
var levels := []
var picks := []
var offers := []
var bonuses := []
var _bonus_queue := 0
var _origin := ""
var drives := []
var interruptions := {}
var adjusted := false
var invalid := false
var width := 30
var _last_id := 0
const REQUIRED := {
	"sample": ["dt", "min_quota", "peak_burn", "active", "hp", "density", "drain", "burn",
		"od_s", "quota_area", "quota", "score", "xp"],
	"spawn": ["kind"], "escape": ["kind"], "theft": ["quota_loss", "score_loss"],
	"credit": ["points", "bonus", "pending", "refill"], "resumed": ["reason", "duration_wall_s"],
	"swing": ["id", "hits", "timed", "late", "animal_hit"]
}

func _init(seconds := 30) -> void:
	width = seconds
	total = _empty()

func _empty() -> Dictionary:
	return {"seconds": 0.0, "swings": 0, "animal_hits": 0, "misses": 0,
		"timed": 0, "timed_hits": 0, "late": 0, "damage": 0.0, "useful": 0.0, "overkill": 0.0,
		"spawns": 0, "kills": 0, "escapes": 0, "by_kind": {}, "belt": [0, 0, 0],
		"min_quota": INF, "quota_area": 0.0, "drain": 0.0, "burn": 0.0, "theft": 0.0,
		"score_loss": 0, "refill": 0.0, "peak_burn": 0.0, "od_s": 0.0, "od_entries": 0,
		"active_area": 0.0, "hp_area": 0.0, "density_area": 0.0, "peak_active": 0,
		"earned": 0, "levels": 0, "offers": 0, "choices": 0, "bonus_rolls": 0,
		"chain_hits": 0, "chain_kills": 0, "chain_useful": 0.0, "combo_candy": 0,
		"bonus_queued": 0, "bonus_offers": 0, "bonus_picks": 0}

func _parcel(row: Dictionary) -> bool:
	# Early v1 sessions predate explicit classification.
	return row.get("is_parcel", row.kind == "positive")

func _kind(stats: Dictionary, row: Dictionary, key: String) -> void:
	var kind: String = row.kind
	if not stats.by_kind.has(kind):
		stats.by_kind[kind] = {"spawns": 0, "kills": 0, "escapes": 0}
	stats.by_kind[kind][key] += 1
	if not _parcel(row):
		stats[key] += 1

func _add(stats: Dictionary, row: Dictionary) -> void:
	match row.event:
		"sample":
			stats.seconds += row.dt
			stats.min_quota = minf(stats.min_quota, row.min_quota)
			stats.peak_burn = maxf(stats.peak_burn, row.peak_burn)
			stats.peak_active = maxi(stats.peak_active, int(row.active))
			for key in ["drain", "burn", "od_s", "quota_area"]:
				stats[key] += row[key]
			for key in ["active", "hp", "density"]:
				stats[key + "_area"] += row[key] * row.dt
			stats.last_quota = row.quota
			stats.last_score = row.score
			stats.last_xp = row.xp
		"spawn":
			_kind(stats, row, "spawns")
		"escape":
			_kind(stats, row, "escapes")
		"theft":
			stats.theft += row.quota_loss
			stats.score_loss += int(row.score_loss)
		"credit":
			stats.earned += int(row.points)
			stats.combo_candy += int(row.get("combo_candy", 0))
			stats.refill += row.refill
			stats.bonus_rolls += int(row.bonus)
			stats.bonus_queued += int(row.queued)
		"level":
			stats.levels += 1
		"choice":
			stats.choices += 1
			stats.bonus_picks += int(row.origin == "bonus")
		"offer":
			stats.offers += 1
			stats.bonus_offers += int(row.origin == "bonus")
		"od_start":
			stats.od_entries += 1
		"swing":
			stats.swings += 1
			stats.timed += int(row.timed)
			stats.timed_hits += int(row.timed and row.animal_hit)
			stats.animal_hits += int(row.animal_hit)
			stats.misses += int(row.hits.is_empty())
			stats.late += int(row.late)
			for hit in row.hits:
				if hit.get("chain", false):
					stats.chain_hits += 1
					stats.chain_kills += int(hit.kill)
					stats.chain_useful += hit.useful
				stats.damage += hit.applied
				stats.useful += hit.useful
				stats.overkill += hit.overkill
				if hit.kill:
					_kind(stats, hit, "kills")
					if not _parcel(hit):
						var zone := 0 if hit.belt_pct < 20 else (1 if hit.belt_pct < 80 else 2)
						stats.belt[zone] += 1

func consume(line: String) -> void:
	if invalid or line.is_empty():
		return
	var parser := JSON.new()
	if not end.is_empty() or parser.parse(line) != OK or not parser.data is Dictionary:
		invalid = true
		return
	var row: Dictionary = parser.data
	if header.is_empty():
		invalid = row.get("event") != "start" or row.get("schema") != Journal.VERSION or not row.has_all([
			"id", "build", "engine", "limit_s", "seed", "source", "policy", "perks", "protocol", "tuning_id", "tuning"])
		if not invalid:
			invalid = not row.tuning is Dictionary or not row.tuning.get("survival") is Dictionary or not row.tuning.survival.has_all(["capacity", "start_fraction"])
		header = row
		return
	if not row.has_all(["t", "wall", "event"]) or row.event == "start" or not row.has_all(REQUIRED.get(row.event, [])):
		invalid = true
		return
	match row.event:
		"end":
			end = row
			return
		"swing":
			if not row.hits is Array or int(row.id) != _last_id + 1:
				invalid = true
				return
			for hit in row.hits:
				if not hit is Dictionary or not hit.has_all(["kind", "applied", "useful", "overkill", "kill", "belt_pct"]):
					invalid = true
					return
			_last_id += 1
		"level":
			levels.append(row)
		"credit":
			# The picker presents rare rewards first. The perk pool can already
			# be exhausted even though a parcel roll succeeded.
			row.queued = mini(int(row.bonus), int(row.pending))
			if row.bonus > 0:
				bonuses.append(row)
			_bonus_queue = mini(int(row.pending), _bonus_queue + row.queued)
		"choice":
			row.origin = _origin
			_bonus_queue = maxi(0, _bonus_queue - 1)
			picks.append(row)
		"offer":
			_origin = "bonus" if _bonus_queue > 0 else "level"
			row.origin = _origin
			offers.append(row)
		"od_end", "od_cut":
			drives.append(row)
		"resumed":
			interruptions[row.reason] = interruptions.get(row.reason, 0.0) + row.duration_wall_s
		"adjust":
			adjusted = true
	# One-second integrals belong to the interval that just finished.
	var at := snappedf(row.t, 0.000001)
	if row.event == "sample" and at > 0:
		at -= 0.00001
	var start := maxi(0, floori(at / width) * width)
	if not buckets.has(start):
		buckets[start] = _empty()
	_add(total, row)
	_add(buckets[start], row)

static func ratio(num: float, den: float) -> Variant:
	return num / den if den > 0 else null

func _metrics(data: Dictionary) -> Dictionary:
	var result := data.duplicate()
	if is_inf(data.min_quota):
		result.min_quota = null
	for key in ["active", "density", "hp", "quota"]:
		result["avg_" + key] = ratio(data[key + "_area"], data.seconds)
		result.erase(key + "_area")
	result.useful_dps = ratio(data.useful, data.seconds)
	result.spawn_rate = ratio(data.spawns, data.seconds)
	result.accuracy = ratio(data.animal_hits, data.swings)
	result.timed_rate = ratio(data.timed, data.swings)
	result.od_uptime = ratio(data.od_s, data.seconds)
	return result

func report() -> Dictionary:
	if invalid or header.is_empty() or not end.has_all(["t", "wall", "reason", "quota", "level", "score",
			"xp", "ranks", "swings", "escapes", "kills", "belt"]):
		return {}
	var rules: Dictionary = header.tuning.survival
	var expected: float = rules.capacity * rules.start_fraction + total.refill - total.drain - total.burn - total.theft
	if absf(expected - end.quota) > 0.001 or absf(total.seconds - end.t) > 0.0001 or total.swings != end.swings:
		return {}
	if total.kills != end.kills or total.escapes != end.escapes or total.earned != end.xp or total.earned - total.score_loss != end.score:
		return {}
	var rows := []
	var starts := buckets.keys()
	starts.sort()
	for start in starts:
		# A contact exactly at cutoff can land at the start of a zero-time
		# bucket. Keep such events but omit buckets containing no observations.
		if starts.size() > 1 and buckets[start].seconds == 0 and buckets[start] == _empty():
			continue
		var row := _metrics(buckets[start])
		row.from_s = start
		rows.append(row)
	var result := {"id": header.id, "source": header.source, "seed": header.seed,
		"preset": header.get("preset", "legacy"),
		"policy": header.policy, "perks": header.perks, "build": header.build,
		"protocol": header.protocol, "tuning_id": header.tuning_id, "adjusted": adjusted,
		"engine": header.engine, "limit_s": header.limit_s, "bonuses": bonuses,
		"end": end, "total": _metrics(total), "buckets": rows, "levels": levels, "choices": picks,
		"offers": offers, "drives": drives, "interruption_wall_s": interruptions}
	return result
