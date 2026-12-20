extends Node3D
## Drives the tile shader on this floor instance.

func present_overdrive(glow: float) -> void:
	var tiles := $TiledSlab.material_override as ShaderMaterial
	if tiles != null:
		tiles.set_shader_parameter("drive", clampf(glow, 0.0, 1.0))
