extends Node3D
## Phase is measured in radians. The opposite vat uses PI in the factory.

@export var phase_offset_radians := 0.0
@export_range(0.0, 1.57) var rock_radians := 0.8
@export var overdrive_enamel := Color("ff89e5")

@onready var agitator: MeshInstance3D = $Agitator
@onready var rest_yaw: float = agitator.rotation.y
var enamel_colors: Dictionary[StandardMaterial3D, Color] = {}

func _ready() -> void:
	for piece in [$LowerBody, $UpperBody, $Agitator]:
		var paint := piece.material_override as StandardMaterial3D
		if paint != null:
			enamel_colors[paint] = paint.albedo_color

func present_overdrive(beat_phase: float, drive_mix: float, glow: float) -> void:
	agitator.rotation.y = rest_yaw + sin(beat_phase * TAU + phase_offset_radians) * clampf(drive_mix, 0.0, 1.0) * rock_radians
	for paint in enamel_colors:
		paint.albedo_color = enamel_colors[paint].lerp(overdrive_enamel, clampf(glow, 0.0, 1.0))
