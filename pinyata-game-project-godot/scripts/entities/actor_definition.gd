class_name PinataActorDefinition
extends Resource
## Shared authoring data. Health and animation state belong to each spawned actor.

@export var id: StringName
@export var actor_scene: PackedScene
@export var visual_scene: PackedScene
@export var is_parcel := false
@export_range(0.01, 100, 0.01, "or_greater") var base_hp := 1.0
@export var weak := false
@export_range(0.01, 5, 0.01) var collision_radius := 0.5
@export_range(0, 1000, 1, "or_greater") var reward := 0
@export_range(0, 1000, 1, "or_greater") var theft := 0
