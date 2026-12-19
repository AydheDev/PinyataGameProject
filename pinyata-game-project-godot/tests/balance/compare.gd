extends SceneTree

const Run = preload("res://tests/balance/run_fixture.gd")
const SEEDS := [723, 2026, 5014, 119]
const MARKS := [15, 30, 60, 90, 120]
const DT := 1.0 / 60
var failed := false

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	# Each column uses the same four seeds. Report actual death time separately.
	var baseline := {}
	for paced in [false, true]:
		for taps in [false, true]:
			var windows := {}
			for mark in MARKS:
				windows[mark] = {"hp": 0.0, "loss": 0.0, "n": 0, "esc": 0, "alive": 0, "boosts": 0}
			var stops := []
			for seed_value in SEEDS:
				stops.append(await trial(seed_value, paced, taps, windows))
			print("paced=", paced, " taps=", taps, " final times ", stops)
			for mark in MARKS:
				var w: Dictionary = windows[mark]
				var pct: float = 100.0 * w.loss / w.hp if w.hp > 0 else 0.0
				print("%ds samples=%d meanHP=%.2f projected_escape_pct=%.2f animal_esc=%d alive=%d/4 boosts=%d" %
					[mark, w.n, w.hp/maxi(1,w.n), pct, w.esc, w.alive, w.boosts])
			if not paced:
				baseline[taps] = windows[60]
			elif windows[60].esc > baseline[taps].esc or windows[60].alive < 4:
				push_error("Opening balance regression at 60 seconds")
				failed = true
	quit(1 if failed else 0)

func trial(seed_value: int, paced: bool, taps: bool, windows: Dictionary) -> float:
	var game := Run.new()
	root.add_child(game)
	game.setup(seed_value, paced)
	var previous_mark := 0
	for mark in MARKS:
		var window: Dictionary = windows[mark]
		for tick in range(previous_mark * 60, mark * 60):
			if game.survival.game_over:
				break
			# Slow pointer updates, visible position only, consistently off-centre.
			if tick % 24 == 0:
				var oldest = null
				for actor in game.belt.active:
					if actor.kind in [&"negative", &"positive"]:
						continue
					if oldest == null or actor.position.z > oldest.position.z:
						oldest = actor
				if oldest != null:
					game.bat.set_target(oldest.point() + Vector2(0.4, 0))
			if taps and game.bat.swing_id % 3 == 2 and game.bat.snapshot().next_impact_s < 0.095:
				if not game.bat.armed:
					game.tap()
			game.survival.advance(DT)
			game.belt.advance(DT)
			if not game.survival.game_over:
				game.bat.advance(DT)
			if (tick + 1) % 15 == 0:
				var reading := game.forecast()
				window.hp += reading.remaining_hp
				window.loss += reading.escaping
				window.n += 1
			if tick % 30 == 0:
				await process_frame
		window.esc += game.survival.animal_escapes
		window.boosts += game.boosts
		if not game.survival.game_over:
			window.alive += 1
		previous_mark = mark
	var stopped := game.survival.elapsed_s
	game.queue_free()
	await process_frame
	return snappedf(stopped, 0.01)
