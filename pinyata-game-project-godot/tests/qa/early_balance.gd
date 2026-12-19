extends SceneTree
## A reproducible comparison, not a model of player skill. Choose one aim per
## swing using the current forecast. No knowledge of future spawns or collisions.
const Capacity = preload("res://scripts/systems/capacity.gd")
const Main = preload("res://scenes/main/Main.tscn")
const SECONDS := 120
const SEEDS := [723, 2026, 5014, 119]
var failed := false

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var baseline: Dictionary = await trial(true)
	var tuned: Dictionary = await trial(false)
	var reduction: float = 1.0 - tuned.incoming / baseline.incoming
	print("Incoming HP reduction %.2f%%" % (100 * reduction))
	if reduction < 0.24 or reduction > 0.38 or tuned.loss >= baseline.loss:
		failed = true
	quit(1 if failed else 0)

func trial(old: bool) -> Dictionary:
	var totals := {"hp": 0.0, "lost": 0.0, "active": 0.0, "samples": 0, "escaped": 0, "spawned": 0}
	for initial_seed in SEEDS:
		var main := Main.instantiate()
		root.add_child(main)
		var game = main.assembly
		game.set_physics_process(false)
		var belt = game.population
		var bat = game.bat
		var s = main.settings
		if old:
			s.cluster_chance = 0.0
			s.bird_weight = 1
			s.donkey_weight = 1
			s.turtle_weight = 1
			s.spawn_interval = 0.60
			s.swing_interval = 0.65
		belt.rng.seed = initial_seed
		belt.setup(main)
		main.spawned.connect(func(_id): totals.hp += belt.active.back().max_hp)
		main.escaped.connect(func(_id, hp): totals.lost += hp)
		var seen := -1
		for tick in (SECONDS + 8) * 60:
			if tick == SECONDS * 60:
				belt.spawn_delay = 1000
			if seen != bat.swing_id:
				seen = bat.swing_id
				var forecast := Capacity.forecast(s, bat.snapshot(), belt.snapshot(), true)
				if forecast.contacts.size() > 0:
					bat.set_target(forecast.contacts[0].aim)
			belt.advance(1.0 / 60)
			bat.advance(1.0 / 60)
			if tick % 30 == 0:
				if tick >= 480 and tick < SECONDS * 60:
					for animal in belt.active:
						totals.active += animal.remaining_hp
					totals.samples += 1
				await process_frame
		totals.spawned += main.spawned_count
		totals.escaped += main.escaped_count
		if not belt.active.is_empty() or main.destroyed_count + main.escaped_count != main.spawned_count:
			failed = true
		main.queue_free()
		await process_frame
	var incoming: float = totals.hp / (SECONDS * SEEDS.size())
	var loss: float = totals.lost / totals.hp
	print("Baseline" if old else "Tuned", " | HP/s %.3f | mean active HP %.2f | escaped HP %.2f%% | escaped targets %d/%d"
		% [incoming, totals.active / totals.samples, 100 * loss, totals.escaped, totals.spawned])
	return {"incoming": incoming, "loss": loss}
