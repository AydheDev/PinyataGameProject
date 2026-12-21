extends "res://scripts/effects/animal_visual.gd"

func _ready() -> void:
	super()
	if torso != null:
		paper.shader = preload("res://shaders/sugar_paper.gdshader")
		torso.material_override = paper
