extends RefCounted
## Compare one observation per run. Undefined ratios and absent fields stay null.
const Summary = preload("res://scripts/diagnostics/summary.gd")
const METRICS := {
	"duration": ["Observed duration (s)", "end", "t"],
	"score": ["Final score", "end", "score"], "xp": ["Final XP", "end", "xp"],
	"level": ["Final level", "end", "level"], "first_level": ["First level-up (s)", "", ""],
	"final_quota": ["Final quota", "end", "quota"], "quota": ["Time-weighted quota", "total", "avg_quota"],
	"min_quota": ["Minimum quota", "total", "min_quota"],
	"drain": ["Normal drain", "total", "drain"], "burn": ["Overdrive burn", "total", "burn"],
	"od": ["Overdrive seconds", "total", "od_s"], "od_rate": ["Overdrive uptime", "total", "od_uptime"],
	"od_entries": ["Overdrive entries", "total", "od_entries"],
	"swings": ["Swings", "total", "swings"], "timed": ["Timed swings", "total", "timed"],
	"late": ["Late swings", "total", "late"], "timed_rate": ["Timed / all swings", "total", "timed_rate"],
	"accuracy": ["Animal hits / swings", "total", "accuracy"], "misses": ["Empty misses", "total", "misses"],
	"lead": ["Tap lead (ms, negative = late)", "evidence", "lead_ms"],
	"damage": ["Applied damage", "total", "damage"], "useful": ["Useful damage", "total", "useful"],
	"useful_dps": ["Useful damage / active second", "total", "useful_dps"],
	"overkill": ["Overkill damage", "total", "overkill"],
	"spawns": ["Animal spawns", "total", "spawns"], "escapes": ["Animal escapes", "total", "escapes"],
	"kills": ["Animal kills", "total", "kills"], "kill_pos": ["Mean kill position (% belt)", "evidence", "kill_position_pct"],
	"entry": ["Entry kills (<20%)", "", ""], "mid": ["Middle kills (20–<80%)", "", ""], "exit": ["Exit kills (80%+)", "", ""],
	"offers": ["Offers shown", "total", "offers"], "choices": ["Choices made", "total", "choices"],
	"bonus_offers": ["Bonus offers", "total", "bonus_offers"], "bonus_picks": ["Bonus selections", "total", "bonus_picks"],
	"chain_hits": ["Chain hits", "total", "chain_hits"], "chain_kills": ["Chain kills", "total", "chain_kills"],
	"chain_useful": ["Chain useful damage", "total", "chain_useful"], "combo_candy": ["Combo candy", "total", "combo_candy"]
}
const BUCKET_METRICS := {
	"last_score": "Score at last sample", "last_xp": "XP at last sample", "levels": "Level-ups",
	"avg_quota": "Time-weighted quota", "min_quota": "Minimum quota", "od_s": "Overdrive seconds",
	"od_uptime": "Overdrive uptime", "swings": "Swings", "timed_rate": "Timed / swings", "accuracy": "Animal hits / swings",
	"damage": "Applied damage", "useful": "Useful damage", "overkill": "Overkill",
	"lead_ms": "Mean tap lead (ms, negative = late)", "kill_position_pct": "Mean kill position (% belt)",
	"spawns": "Animal spawns", "kills": "Animal kills", "escapes": "Animal escapes",
	"entry": "Entry kills", "mid": "Middle kills", "exit": "Exit kills", "offers": "Card offers", "choices": "Picks",
	"chain_hits": "Chain hits", "chain_kills": "Chain kills", "chain_useful": "Chain useful damage", "combo_candy": "Combo candy",
	"rank_total": "Total ranks at last recorded choice"
}
const SYNERGY := ["chain_hits", "chain_kills", "chain_useful", "combo_candy"]
const RATES := ["timed_rate", "accuracy", "od_rate", "od_uptime"]
const COHORT_KEYS := ["source", "schema", "engine", "build", "tuning_id", "preset",
	"protocol", "policy", "perks", "limit_s", "adjusted", "bucket_s"]

static func cohorts(runs: Array, include_exits: bool) -> Array:
	var grouped := {}
	for run in runs:
		if not include_exits and run.end.reason in ["quit", "restart"]:
			continue
		var meta := {}
		for key in COHORT_KEYS:
			meta[key] = run.get(key)
		var fingerprint := JSON.stringify(meta, "", true, true)
		if not grouped.has(fingerprint):
			grouped[fingerprint] = {"meta": meta, "runs": []}
		grouped[fingerprint].runs.append(run)
	return grouped.values()

static func metrics(runs: Array) -> Dictionary:
	var results := {}
	for key in METRICS:
		var values := []
		for run in runs:
			var value: Variant = _metric(run, key)
			if numeric(value):
				values.append(value)
		results[key] = _mean(values)
	return results

static func _metric(run: Dictionary, key: String) -> Variant:
	if key in SYNERGY and not _synergy_known(run):
		return null
	if key == "first_level":
		var levels = run.get("levels")
		return levels[0].get("t") if levels is Array and not levels.is_empty() and levels[0] is Dictionary else null
	if key in ["entry", "mid", "exit"]:
		return _zone(run.total, key)
	var path: Array = METRICS[key]
	var record = run.get(path[1])
	return record.get(path[2]) if record is Dictionary else null

static func _synergy_known(run: Dictionary) -> bool:
	var evidence = run.get("evidence", {})
	if evidence.has("synergy_recorded"):
		return evidence.synergy_recorded == true
	# Older CLI exports filled missing counters with zero. Positive evidence
	# proves the feature recorded data, but zeros alone cannot prove it.
	for metric in SYNERGY:
		var value = run.total.get(metric)
		if numeric(value) and value > 0:
			return true
	var choices = run.get("choices")
	if choices is Array:
		for choice in choices:
			if choice is Dictionary and choice.has("links"):
				return true
	return false

static func _zone(row: Dictionary, key: String) -> Variant:
	var zones = row.get("belt")
	return zones[["entry", "mid", "exit"].find(key)] if zones is Array and zones.size() == 3 else null

static func time_buckets(runs: Array, metric: String) -> Array:
	var observations := {}
	for run in runs:
		if metric == "rank_total":
			var ranks = run.get("choices")
			if not ranks is Array:
				continue
			var last_in_bucket := {}
			for choice in ranks:
				if not choice is Dictionary or not numeric(choice.get("t")) or not choice.get("ranks") is Dictionary:
					continue
				var width: int = run.bucket_s
				var at := floori(float(choice.t) / width) * width
				var count := 0
				for rank in choice.ranks.values():
					if numeric(rank):
						count += int(rank)
				last_in_bucket[at] = count
			for start in last_in_bucket:
				if not observations.has(start):
					observations[start] = []
				observations[start].append(last_in_bucket[start])
			continue
		if metric in SYNERGY and not _synergy_known(run):
			continue
		var buckets = run.get("buckets")
		if not buckets is Array:
			continue
		var seen := {}
		for row in buckets:
			if not row is Dictionary or not numeric(row.get("from_s")) or row.from_s < 0 or row.from_s > run.end.t + 0.0001:
				continue
			var start := float(row.from_s)
			if seen.has(start):
				continue
			seen[start] = true
			var value = _zone(row, metric) if metric in ["entry", "mid", "exit"] else row.get(metric)
			if not numeric(value):
				continue
			if not observations.has(start):
				observations[start] = []
			observations[start].append(value)
	var keys := observations.keys()
	keys.sort()
	var series := []
	for start in keys:
		var point := _mean(observations[start])
		point.from_s = start
		series.append(point)
	return series

static func animals(runs: Array) -> Array:
	var by_kind: Array = []
	var kinds := {}
	for run in runs:
		var table = run.total.get("by_kind")
		if table is Dictionary:
			by_kind.append(table)
			for kind in table:
				kinds[kind] = true
	var rows := []
	for kind in kinds:
		var row := {"kind": kind, "n": by_kind.size()}
		for key in ["spawns", "kills", "escapes"]:
			var values := []
			for table in by_kind:
				var stats = table.get(kind)
				var value = stats.get(key) if stats is Dictionary else (0 if not table.has(kind) else null)
				if numeric(value):
					values.append(value)
			row[key] = _mean(values)
		rows.append(row)
	return rows

static func cards(runs: Array) -> Dictionary:
	var cards_by_id := {}
	var known_offers := 0
	var known_choices := 0
	var rank_snapshots := 0
	for run in runs:
		var timeline := []
		for kind in ["offers", "choices"]:
			var entries = run.get(kind)
			if not entries is Array:
				continue
			for event in entries:
				if event is Dictionary and numeric(event.get("t")):
					timeline.append({"kind": kind, "event": event})
		# Stream order can share timestamps. Pair by offer/choice sequence
		# and timestamp, allowing a choice to resolve an existing same-time offer.
		var offer_index := 0
		var offer_times: Array = timeline.filter(func(e): return e.kind == "offers")
		var choice_times: Array = timeline.filter(func(e): return e.kind == "choices")
		var pending := {}
		for choice_entry in choice_times:
			var choice: Dictionary = choice_entry.event
			var id = choice.get("id")
			if not id is String or id.is_empty():
				continue
			known_choices += 1
			_card(cards_by_id, id).picked += 1
			# Skip an abandoned offer only when a later one was definitely
			# presented before this choice. Preserve same-time sequence.
			while offer_index + 1 < offer_times.size() and offer_times[offer_index + 1].event.t < choice.t:
				offer_index += 1
			if offer_index < offer_times.size() and offer_times[offer_index].event.t <= choice.t:
				pending = offer_times[offer_index].event
				offer_index += 1
			var offered := _ids(pending.get("cards"))
			if id in offered:
				for card in offered:
					_card(cards_by_id, card).settled += 1
				_card(cards_by_id, id).paired += 1
			pending = {}
		for entry in offer_times:
			var offered := _ids(entry.event.get("cards"))
			if not offered.is_empty():
				known_offers += 1
				for id in offered:
					_card(cards_by_id, id).offered += 1
		var ranks = run.end.get("ranks")
		if ranks is Dictionary:
			rank_snapshots += 1
			for id in ranks:
				if numeric(ranks[id]):
					_card(cards_by_id, str(id)).rank_sum += ranks[id]
	var rows := cards_by_id.values()
	for row in rows:
		row.offer_rate = Summary.ratio(row.offered, known_offers)
		row.pick_rate = Summary.ratio(row.paired, row.settled)
		row.mean_rank = Summary.ratio(row.rank_sum, rank_snapshots)
	return {"rows": rows, "offers": known_offers, "choices": known_choices, "ranks": rank_snapshots}

static func links(runs: Array) -> Dictionary:
	var recorded := 0
	var counts := {}
	for run in runs:
		var choices = run.get("choices")
		if not choices is Array:
			continue
		var known := false
		var seen := {}
		for event in choices:
			if not event is Dictionary or not event.get("links") is Array:
				continue
			known = true
			for link in event.links:
				if link is String and not link.is_empty():
					seen[link] = true
		recorded += int(known)
		for link in seen:
			counts[link] = counts.get(link, 0) + 1
	return {"known": recorded, "links": counts}

static func _ids(value: Variant) -> Array:
	var ids := []
	if value is Array:
		for card in value:
			if card is Dictionary and card.get("id") is String and not card.id.is_empty() and card.id not in ids:
				ids.append(card.id)
	return ids

static func _card(table: Dictionary, id: String) -> Dictionary:
	if not table.has(id):
		table[id] = {"id": id, "offered": 0, "picked": 0, "paired": 0, "settled": 0, "rank_sum": 0.0}
	return table[id]

static func numeric(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(float(value))

static func _mean(values: Array) -> Dictionary:
	var sum := 0.0
	for value in values:
		sum += value
	return {"value": Summary.ratio(sum, values.size()), "n": values.size()}
