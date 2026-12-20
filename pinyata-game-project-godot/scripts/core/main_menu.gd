extends Control

## Select a different authored level here to test another layout.
@export var gameplay_level: PackedScene

func _ready() -> void:
	%Play.grab_focus()

func _play() -> void:
	if gameplay_level == null or get_tree().change_scene_to_packed(gameplay_level) != OK:
		push_error("Check Gameplay Level on MainMenu.")

func _quit() -> void:
	get_tree().quit()
