extends SceneTree

const Run = preload("res://tests/balance/run_fixture.gd")
const Survival = preload("res://scripts/systems/survival.gd")
var checks := 0
var failures := 0
var endings := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		push_error(label)
		failures += 1

func _initialize() -> void:
	run.call_deferred()

func fresh(limit: int) -> Run:
	var g := Run.new()
	root.add_child(g)
	var rules = Survival.DEFAULTS.duplicate()
	rules.mistake_limit = limit
	g.setup(2026, true, rules)
	g.survival.ended.connect(func(): endings += 1)
	return g

func run() -> void:
	var g := fresh(4)
	var s := g.survival
	check(g.belt.spawn_delay >= 1.5 and is_equal_approx(g.host.settings.spawn_interval, 0.72*s.rules.opening_interval_multiplier),
		"first arrival and opening spacing")
	s.advance(12)
	check(g.belt.combat.positive_start == 0 and g.belt.combat.negative_end == 0, "quiet opening")
	g.host.settings.spawn_interval *= 0.8
	s.advance(18)
	check(g.belt.combat.positive_start > 0 and g.belt.combat.negative_end == 0, "bonus introduced first")
	s.advance(100)
	check(is_equal_approx(g.host.settings.spawn_interval, 0.72*0.8*s.rules.final_interval_multiplier)
		and g.belt.combat.negative_end == s.rules.negative_share, "full ramp preserves density control")
	g.belt.spawn_delay = 100
	for kind in [&"negative", &"positive", &"bird"]:
		g.belt.spawn_at(kind, Vector2(0, 10))
	g.belt.advance(0.01)
	check(s.mistakes == 1 and s.animal_escapes == 1 and s.score == 0, "only animal escape costs one")
	for kind in [&"negative", &"turtle", &"positive", &"bird", &"donkey"]:
		g.belt.spawn_at(kind, Vector2.ZERO)
	g.belt.resolve_impact(1, Vector2.ZERO)
	check(s.mistakes == 1 and s.score == 60 and s.bonus_breaks == 1, "partial hits safe and rewards automatic")
	g.belt.resolve_impact(2, Vector2.ZERO)
	check(s.score == 110 and s.mistakes == 4 and s.game_over and endings == 1,
		"atomic mixed kills at threshold")
	check(s.negative_breaks == 1 and s.hud().mistake_limit == 4, "shared HUD")
	var terminal := s.hud()
	g.belt.spawn_at(&"bird", Vector2.ZERO)
	g.belt.resolve_impact(3, Vector2.ZERO)
	g.belt.target_escaped.emit(100, &"bird", 0.5)
	s.advance(2)
	check(s.hud() == terminal and endings == 1, "terminal state frozen")
	g.free()
	g = fresh(2)
	s = g.survival
	check(not s.game_over and s.score == 0 and s.mistakes == 0 and s.elapsed_s == 0
		and s.negative_breaks == 0 and s.animal_escapes == 0 and s.bonus_breaks == 0, "scene restart")
	g.belt.spawn_at(&"negative", Vector2.ZERO)
	g.belt.resolve_impact(1, Vector2.ZERO)
	g.belt.resolve_impact(2, Vector2.ZERO)
	check(s.game_over and s.mistakes == 2 and endings == 2, "overshoot clips to limit and emits once")
	g.free()
	g = fresh(12)
	var animal = g.belt.spawn_at(&"turtle", Vector2.ZERO)
	animal.remaining_hp = 30
	animal.max_hp = 30
	animal.side_speed = 0
	g.belt.spawn_at(&"negative", Vector2.ZERO)
	g.belt.spawn_at(&"positive", Vector2.ZERO)
	g.bat.combat = g.bat.combat.duplicate()
	g.bat.combat.boosted_damage = 1.8
	g.bat.advance(g.host.settings.swing_interval - 0.05)
	check(g.tap(), "accepted committed input")
	# Fix two available contacts to compare the exact live strike profile.
	var rows: Array = g.belt.snapshot()
	for r in rows:
		r.velocity = Vector2.ZERO
		r.exit_s = 0.7
	var state: Dictionary = g.bat.snapshot()
	var original := rows.duplicate(true)
	var saved := state.duplicate(true)
	var f := Run.Capacity.forecast(g.host.settings, state, rows, true, g.bat.combat)
	check(f.swings == 2 and f.contacts[0].boosted and not f.contacts[1].boosted
		and is_equal_approx(f.achievable, 3*1.8 + 3), "one committed bonus then standard damage")
	check(f.remaining_hp == 30 and f.max_hp == 30 and f.negative_hp == 4 and f.bonus_hp == 3,
		"optional and hazard HP excluded")
	check(state == saved and rows == original and g.bat.armed and animal.remaining_hp == 30,
		"live and copied state unchanged")
	g.bat.advance(0.7)
	check(is_equal_approx(30-animal.remaining_hp, f.achievable), "two real contacts match forecast")
	state.armed = false
	rows[0].exit_s = 0.05
	rows[0].weak = true
	rows[0].position = Vector2(2.6, 0)
	state.next_impact_s = 0
	var plain := Run.Capacity.forecast(g.host.settings, state, rows)
	state.armed = true
	var expanded := Run.Capacity.forecast(g.host.settings, state, rows)
	check(plain.achievable == 0 and expanded.achievable == 30, "committed radius and explicit weak rule")
	g.free()
	print("Survival and forecast: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
