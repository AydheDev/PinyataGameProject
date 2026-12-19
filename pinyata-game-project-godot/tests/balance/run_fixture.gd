extends Node3D

const Gameplay = preload("res://tests/combat/check_gameplay.gd")
const Survival = preload("res://scripts/systems/survival.gd")
const Capacity = preload("res://scripts/systems/capacity.gd")
var host := Gameplay.Host.new()
var bat := Gameplay.Bat.instantiate()
var belt := Gameplay.Population.instantiate()
var survival := Survival.new()
var boosts := 0

func setup(seed_value: int, paced: bool, rules = Survival.DEFAULTS) -> void:
	add_child(host)
	host.add_child(bat)
	host.add_child(belt)
	bat.setup(host)
	belt.spawn_seed = seed_value
	belt.setup(host)
	bat.strike_contact.connect(belt.resolve_impact)
	belt.swing_resolved.connect(func(result):
		if result.boosted:
			boosts += 1)
	survival.setup(belt, rules, paced)

func forecast(trace := false) -> Dictionary:
	return Capacity.forecast(host.settings, bat.snapshot(), belt.snapshot(), trace, bat.combat)

func tap() -> bool:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	var accepted: bool = bat.forward_primary(event)
	event.pressed = false
	bat.forward_primary(event)
	return accepted
