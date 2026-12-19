extends Node3D

const Shapes = preload("res://ToyShapes.gd")
const PITCH := 1.6
const PANEL_COUNT := 14

var art: Shapes
var _treads := Node3D.new()
var _travel := 0.0


func build(shapes: Shapes, half_width: float) -> void:
	art = shapes
	var world := WorldEnvironment.new()
	var sky_light := Environment.new()
	sky_light.background_mode = Environment.BG_COLOR
	sky_light.background_color = Color("1bb6ba")
	sky_light.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	sky_light.ambient_light_color = Color("f0f5ff")
	sky_light.ambient_light_energy = 0.32
	world.environment = sky_light
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-56, -34, 0)
	sun.light_energy = 0.63
	sun.directional_shadow_max_distance = 45.0
	sun.shadow_enabled = true
	sun.shadow_opacity = 0.85
	add_child(sun)

	art.box(self, Vector3(0, -1.22, 0), Vector3(120, 0.4, 120), "129797")
	for x in range(-6, 7):
		for z in range(-5, 6):
			if (x + z) % 2 == 0:
				art.box(self, Vector3(x * 3, -1.02, z * 3), Vector3(3, 0.03, 3), "1aa7a1")
	art.box(self, Vector3(0, -0.53, 0), Vector3(half_width * 2 + 1.3, 0.94, 19.2), "242554")
	add_child(_treads)
	for i in range(PANEL_COUNT):
		var z := (i - PANEL_COUNT * 0.5 - 0.5) * PITCH
		var ink := "413d70" if i % 2 == 0 else "48447a"
		art.box(_treads, Vector3(0, -0.09, z), Vector3(half_width * 2, 0.18, PITCH - 0.035), ink)
		for side in [-1.0, 1.0]:
			art.box(_treads, Vector3(side * (half_width - 0.23), 0.005, z), Vector3(0.1, 0.02, 0.73), "a6a4d9")
			if i % 2 == 0:
				var arrow := art.box(_treads, Vector3(side * 0.42, 0.004, z), Vector3(0.98, 0.018, 0.13), "665e95")
				arrow.rotation.y = side * 0.43

	for side in [-1.0, 1.0]:
		var x: float = side * (half_width + 0.36)
		art.box(self, Vector3(x, -0.22, 0), Vector3(0.78, 0.85, 19.4), "f86a52")
		art.box(self, Vector3(x, 0.21, 0), Vector3(0.72, 0.2, 19.4), "ffbb35")
		art.box(self, Vector3(x - side * 0.28, 0.32, 0), Vector3(0.095, 0.05, 19.4), "fff0af")
		for i in range(-3, 4):
			art.tube(self, Vector3(x, 0.345, i * 2.8), 0.08, 0.15, 0.15, "c2594e")
			art.tube(self, Vector3(x, 0.39, i * 2.8), 0.05, 0.095, 0.095, "fff5d5")
		# Fixed end housings conceal the tread wrap on tall displays.
		art.box(self, Vector3(0, -0.37, side * 11.1), Vector3(half_width * 2 + 1.5, 1.14, 4.2), "303064")
		art.box(self, Vector3(0, 0.26, side * 9.35), Vector3(half_width * 2, 0.14, 0.5), "ffbb35")
		for i in range(3):
			var pos := Vector3(side * (half_width + 3.7 + (i % 2) * 1.5), -0.82, (i - 1) * 6.3 + side * 0.9)
			_lollipop(pos, "ff5385" if i != 1 else "995be6", side * (i + 1) * 0.57)


func _lollipop(pos: Vector3, color: String, angle: float) -> void:
	var decoration := Node3D.new()
	add_child(decoration)
	decoration.position = pos
	decoration.rotation.y = angle
	art.box(decoration, Vector3(0, 0, 1.9), Vector3(0.22, 0.22, 3.4), "fff1ca")
	art.tube(decoration, Vector3.ZERO, 0.38, 1.38, 1.38, color)
	art.ring(decoration, 0.98, 0.14, "fff3d5").position.y = 0.19
	art.ring(decoration, 0.47, 0.14, "fff3d5").position.y = 0.19


func advance(distance: float) -> void:
	_travel = fposmod(_travel + distance, PITCH * 2.0)
	_treads.position.z = _travel
