extends SceneTree

const SCENERY = preload("res://scenes/environment/components/scenery/FactoryScenery.tscn")
const FACTORY = "res://scenes/environment/Environment.tscn"
const VAT_PARTS := {
	"Foot": "VatFoot", "LowerBody": "VatBase", "CreamBand": "VatBand",
	"UpperBody": "VatBody", "Lid": "Lid", "Hub": "Hub", "Agitator": "Mixer",
}
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func expect(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL ", label)

func compare_mesh(current: MeshInstance3D, original: MeshInstance3D) -> void:
	expect(current.global_transform.is_equal_approx(original.transform), str(original.name) + " pose")
	expect(current.mesh.get_class() == original.mesh.get_class(), str(original.name) + " primitive")
	expect(current.mesh.get_aabb().is_equal_approx(original.mesh.get_aabb()), str(original.name) + " dimensions")
	if original.material_override is StandardMaterial3D:
		expect(current.material_override.albedo_color.is_equal_approx(original.material_override.albedo_color), str(original.name) + " paint")
	else:
		expect(current.material_override.shader == original.material_override.shader, str(original.name) + " shader")

func compare_original(layout: Node3D) -> void:
	var source: Node3D = load(FACTORY).instantiate()
	compare_mesh(layout.get_node("Floor/TiledSlab"), source.get_node("Floor"))
	for side in ["North", "South"]:
		for part in VAT_PARTS:
			compare_mesh(layout.get_node(side + "Vat/" + part), source.get_node(side + VAT_PARTS[part]))
		for i in range(1, 5):
			compare_mesh(layout.get_node("%sSupport%d/Leg" % [side, i]), source.get_node("%sLeg%d" % [side, i]))
	source.free()

func run() -> void:
	var layout := SCENERY.instantiate()
	root.add_child(layout)
	expect(layout.get_child_count() == 11, "one floor, two vats and eight supports")
	var floor_node = layout.get_node("Floor")
	var slab: MeshInstance3D = floor_node.get_node("TiledSlab")
	if "--compare-original" in OS.get_cmdline_user_args():
		compare_original(layout)
	var second := SCENERY.instantiate()
	root.add_child(second)
	for component in layout.get_children():
		for child in component.get_children():
			var peer := second.get_node(layout.get_path_to(child)) as MeshInstance3D
			expect(child.mesh != peer.mesh and child.material_override != peer.material_override, str(child.get_path()) + " instance-local resources")
	var north = layout.get_node("NorthVat")
	var south = layout.get_node("SouthVat")
	var north_arm: MeshInstance3D = north.get_node("Agitator")
	var south_arm: MeshInstance3D = south.get_node("Agitator")
	var north_leg: MeshInstance3D = layout.get_node("NorthSupport1/Leg")
	var other_leg: MeshInstance3D = layout.get_node("NorthSupport2/Leg")
	north_leg.mesh.size.y = 1.3
	north_leg.material_override.albedo_color = Color.GREEN
	expect(is_equal_approx(other_leg.mesh.size.y, 0.82), "editing support mesh leaves sibling alone")
	expect(other_leg.material_override.albedo_color != Color.GREEN, "editing support paint leaves sibling alone")
	var south_color: Color = south_arm.material_override.albedo_color
	var base_color: Color = north_arm.material_override.albedo_color
	north.present_overdrive(0.25, 1.0, 1.0)
	expect(is_equal_approx(north_arm.rotation.y, 0.8) and is_zero_approx(south_arm.rotation.y), "only commanded vat moves")
	expect(north_arm.material_override.albedo_color.is_equal_approx(Color("ff89e5")), "overdrive paint")
	expect(south_arm.material_override.albedo_color.is_equal_approx(south_color), "vat paint isolation")
	south.present_overdrive(0.25, 1.0, 1.0)
	expect(is_equal_approx(south_arm.rotation.y, -0.8), "opposite phase")
	north.present_overdrive(0, 0, 0)
	expect(is_zero_approx(north_arm.rotation.y) and north_arm.material_override.albedo_color.is_equal_approx(base_color), "restore authored vat")
	floor_node.present_overdrive(0.75)
	expect(is_equal_approx(slab.material_override.get_shader_parameter("drive"), 0.75), "tile overdrive")
	var other_slab: MeshInstance3D = second.get_node("Floor/TiledSlab")
	expect(is_zero_approx(other_slab.material_override.get_shader_parameter("drive")), "floor shader parameter isolation")
	print("Scenery checks: %d, failures: %d" % [checks, failures])
	quit(1 if failures else 0)
