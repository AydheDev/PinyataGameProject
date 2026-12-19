extends Resource

@export var id: StringName
@export var title: String
@export_multiline var description: String
@export_enum("player", "bat", "smash") var scope := "player"
@export_range(1, 100) var limit := 1
@export_range(0, 10, 0.05) var weight := 1.0
# First tag sets the draw group. All tags consume their shared rank budgets.
@export var tags := PackedStringArray()
@export_range(0, 100) var every := 0 # Zero is passive.
@export var add: Dictionary = {}
@export var multiply: Dictionary = {}
