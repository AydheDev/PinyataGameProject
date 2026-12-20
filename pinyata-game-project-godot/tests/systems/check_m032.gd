extends SceneTree
## Focused rules only. Pass "-- --archive" to replay archived XP transactions
## without running gameplay, enabling the recorder or touching user histories.

const Rules = preload("res://scripts/systems/survival_settings.gd")
const Progression = preload("res://scripts/systems/progression.gd")
const Survival = preload("res://scripts/systems/survival.gd")
const Defaults = preload("res://resources/configuration/survival.tres")
const Archive = "res://docs/diagnostics/baseline/runs.zip"
var checks := 0
var failures := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func _initialize() -> void:
	var source: Rules = Defaults.duplicate()
	source.preset = Rules.Preset.REFERENCE
	var old: Rules = source.for_run()
	source.preset = Rules.Preset.CANDIDATE
	var current: Rules = source.for_run()
	test_costs(old, current)
	test_queue(current)
	test_credits(current)
	test_cards(old, current)
	test_quota(old, current)
	if OS.get_cmdline_user_args().has("--archive"):
		replay_credits(old, current)
	# A run must never edit a neighbouring run, the Inspector or the old deck.
	current.progression.perks[0].add.damage = 99.0
	current.progression.tag_limits.damage = 0
	for other in [old, source.for_run(), Defaults]:
		check(other.progression.perks[0].add.damage == 0.25
			and other.progression.tag_limits.damage == 5, "isolated nested settings")
	print("M03.2 systems checks ", checks, " failures ", failures)
	quit(1 if failures else 0)

func test_costs(old: Rules, current: Rules) -> void:
	var expected := [160, 288, 518, 933, 1446, 2242, 3475, 5386, 7109, 9385, 12000, 12000]
	var cumulative := 0
	var archived := 0
	var previous := 0
	for level in range(1, 100001):
		var cost: int = current.progression.cost(level)
		if cost < previous or cost < 1 or cost > 12000:
			check(false, "non-monotonic cost at %d" % level)
			break
		previous = cost
		if level <= expected.size():
			check(cost == expected[level - 1], "cost %d" % level)
			cumulative += cost
			archived += old.progression.cost(level)
			if level in [1, 4, 8, 12]:
				print("Award ", level, " cumulative XP ", archived, " -> ", cumulative)
	check(previous == 12000 and cumulative == 54942 and archived == 10050, "safe plateaus")
	var cfg = current.progression.duplicate()
	cfg.early_steps = 0
	cfg.middle_steps = 1
	cfg.middle_growth = 2.0
	cfg.late_growth = 1.5
	check(cfg.cost(1) == 160 and cfg.cost(2) == 320 and cfg.cost(3) == 480, "movable phases")
	cfg.max_cost = 1
	var p := Progression.new(cfg, 7)
	p.earn(9223372036854775807, 1)
	p.earn(200)
	check(p.xp == Progression.MAX_XP and p.level_floor == p.xp
		and p.next_level_xp > p.xp and p.pending > 0, "large award and integer headroom")

func test_queue(current: Rules) -> void:
	var p := Progression.new(current.progression, 723)
	p.earn(159)
	check(p.pending == 0 and p.choices.is_empty(), "one below threshold")
	p.earn(1)
	var offer := p.choices.duplicate(true)
	p.earn(1899 - 160 + 7, 2)
	check(p.pending == 6 and p.level == 5 and p.level_floor == 1899
		and p.xp == 1906 and p.next_level_xp == 3345, "queued levels, bonus picks and carry")
	check(p.choices == offer and not p.choose(&"missing"), "current cards preserved")
	p.earn(-999)
	check(p.xp == 1906 and p.pending == 6, "no XP debit")
	for i in 6:
		check(p.choices.size() == 3 and p.choose(p.choices[0].id), "three legal choices")
	check(p.pending == 0 and p.xp == 1906 and p.choices.is_empty(), "XP is never spent")
	p.earn(54942 - p.xp + 24000)
	check(p.level == 15 and p.level_floor == 78942 and p.next_level_xp == 90942
		and p.pending == 10, "exact cap crossing and skipped plateau awards")

func test_credits(current: Rules) -> void:
	# An overflow parcel crosses the XP threshold and grants a bonus card.
	# Only five of its eleven refill points fit. An escape then steals candy.
	var run := Survival.new()
	run.rules = current.for_run()
	run.rules.belt_reward_chance = 1
	run.progression = Progression.new(run.rules.progression, 47)
	run.progression.earn(120)
	run.score = 120
	run.reserve = 295
	run.overdrive = true
	var credits := []
	run.credited.connect(func(id, points, bonus, refill): credits.append([id, points, bonus, refill]))
	var parcel := {"swing_id": 1, "kills": [{"kind": &"positive", "id": 1}]}
	run._credit(parcel)
	run._credit(parcel)
	var p := run.progression
	check(credits == [[1, 50, 1, 5.0]] and run.reserve == 300, "single capped refill signal")
	check(p.xp == 170 and p.pending == 2 and p.level == 2, "bonus and level together")
	var cards := p.choices.duplicate(true)
	run._exits([{"kind": &"turtle", "id": 2, "position": Vector2.ZERO}])
	check(run.score == 155 and run.reserve == 285 and p.xp == 170 and p.level == 2
		and p.pending == 2 and p.choices == cards, "theft leaves XP and awards intact")

func test_cards(old: Rules, current: Rules) -> void:
	var ref := Progression.new(old.progression, 723)
	var p := Progression.new(current.progression, 723)
	for state in [ref, p]:
		state.ranks = {&"quake": 1, &"frenzy": 1}
		var damage := 0.0
		for n in range(1, 13):
			var v: Dictionary = state.stats(&"smash", state.hits)
			var quake := n % 3 == 0
			var drum := n % 4 == 0
			var factor := (3.0 if state == ref else 2.0) if quake else 1.0
			if drum:
				factor *= 4.0 if state == ref else 2.5
			var radius := (2.0 if state == ref else 1.25) if quake else 1.0
			check(v.damage == factor and v.radius == radius, "hit %d" % n)
			damage += v.damage
			state.record_hit(&"smash", state.hits)
		print("Mean paired damage over 12 contacts ", damage / 12.0)
		state.ranks.merge({&"batter": 2, &"smash_core": 1, &"reach": 2})
		var counts := {"bat": 11, "smash": 11, "player": 11}
		var peak: Dictionary = state.stats(&"smash", counts)
		check(peak.damage == (36.0 if state == ref else 15.0)
			and is_equal_approx(peak.radius, 2.48 if state == ref else 1.55), "legal combined peak")
		check(state.stats(&"smash", counts, &"reach").is_empty()
			and state.stats(&"smash", counts, &"batter").is_empty()
			and state.stats(&"smash", counts, &"quake").is_empty(), "tags and uniqueness")

func test_quota(old: Rules, current: Rules) -> void:
	check(is_equal_approx(old.drain(300), 162) and is_equal_approx(current.drain(300), 66.6),
		"five-minute normal demand")
	var amount := current.cost(150, 45)
	check(is_equal_approx(amount, current.cost(150, 5) + current.cost(155, 40))
		and is_equal_approx(current.time_to_empty(150, amount), 45), "integral and inverse")
	check(old.burn_cost(290, 8, 1) == current.burn_cost(290, 8, 1)
		and current.refill_fraction == 0.22 and current.capacity == 150, "unchanged overflow")
	# Hold the archived 40/47/13 mix and 0.72 s interval constant when
	# isolating the demand change from any later encounter revisions.
	var base := 0.40 * current.bird_points + 0.47 * current.donkey_points + 0.13 * current.turtle_points
	var mixed := lerpf(base, current.bonus_points, current.bonus_share)
	for t in [150, 240, 300, 420]:
		var income: float = mixed / (0.72 * current.interval_multiplier(t))
		print(t, " s expected gross ", snappedf(income, 0.01), " normal drain ", old.drain(t), " -> ", current.drain(t))
		check((current.drain(t) < income) == (t <= 300), "unbuffed crossover at %d" % t)

func matches_archive(saved: Variant, actual: Variant) -> bool:
	if saved is Dictionary:
		for key in saved:
			if not matches_archive(saved[key], actual.get(key)):
				return false
		return true
	if saved is Array:
		if saved.size() != actual.size():
			return false
		for i in saved.size():
			if not matches_archive(saved[i], actual[i]):
				return false
		return true
	return saved == actual

func replay_credits(old: Rules, current: Rules) -> void:
	var zip := ZIPReader.new()
	if zip.open(Archive) != OK:
		check(false, "missing archived runs")
		return
	var totals := [0, 0]
	var opening := [0, 0]
	var count := 0
	for path in zip.get_files():
		if not path.ends_with(".jsonl"):
			continue
		var events := []
		var picks := []
		for line in zip.read_file(path).get_string_from_utf8().split("\n", false):
			var row: Dictionary = JSON.parse_string(line)
			if row.event == "choice":
				picks.append(row.id)
			elif row.event in ["start", "credit", "end"]:
				events.append(row)
		count += 1
		if count == 1:
			check(matches_archive(events[0].tuning.survival, old), "all archived settings restored")
		for index in 2:
			var cfg = old.progression if index == 0 else current.progression
			var p := Progression.new(cfg, int(events[0].reward_seed) ^ 0x517A)
			var taken := 0
			for row in events:
				if row.event != "credit":
					continue
				p.earn(int(row.points), int(row.bonus))
				# Identical catalogue weights mean the same picks stay legal in order.
				while p.pending > 0:
					if taken >= picks.size() or not p.choose(picks[taken]):
						check(false, "offer mismatch " + path)
						return
					taken += 1
					if row.t <= 120:
						opening[index] += 1
			check(p.xp == events.back().xp, "XP conservation " + path)
			if index == 0:
				check(taken == picks.size() and p.level == events.back().level, "reference " + path)
			totals[index] += taken
	zip.close()
	print("Archived credit streams ", count, " choices ", totals, " by 120 s ", opening)
	check(count == 24 and totals[1] < totals[0], "fewer choices at equal XP and bonus rolls")
