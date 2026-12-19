extends Node3D

const Survival = preload("res://scripts/systems/survival.gd")
const Bat = preload("res://scenes/player/Bat.tscn")
const Population = preload("res://scenes/entities/Population.tscn")

signal spawned(id: int)
signal escaped(id: int, hp: float)
signal impact(id: int, center: Vector2)
signal destroyed(id: int, kind: StringName, center: Vector2, excess: float)
signal damaged(id: int, damage: float)

var settings = preload("res://resources/configuration/defaults.tres").duplicate()
var radius_visible := false
var bat := Bat.instantiate()
var belt := Population.instantiate()
var run := Survival.new()

func start(seed_value: int, tuning = Survival.DEFAULTS) -> void:
	add_child(bat)
	add_child(belt)
	bat.setup(self)
	belt.spawn_seed = seed_value
	belt.setup(self)
	run.setup(belt, tuning, true, seed_value)
	belt.bind_combat(bat, run)

func pick_first() -> void:
	while run.waiting_for_choice():
		if not run.choose(run.hud().choices[0].id):
			push_error("Failed to resolve a choice")
			break
