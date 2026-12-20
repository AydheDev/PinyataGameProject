extends SceneTree

const Fixture = preload("res://tests/combat/check_gameplay.gd")
const Assets = preload("res://resources/catalogue/default.tres")
const Catalogue = preload("res://scripts/entities/asset_catalogue.gd")
const Definition = preload("res://scripts/entities/actor_definition.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		push_error(label)
		failures += 1

# Keep PackedScenes shared. Only rows being edited need a private resource.
func local_assets() -> Catalogue:
	var copy := Assets.duplicate() as Catalogue
	copy.actors = []
	for entry in Assets.actors:
		copy.actors.append(entry.duplicate())
	return copy

func run() -> void:
	check_lookup()
	var host := Fixture.Host.new()
	root.add_child(host)
	host.position = Vector3(5, 2, -4)
	host.rotation.y = 0.7
	check_actors(host)
	check_bat(host)
	host.queue_free()
	await process_frame
	print("Catalogue components: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func check_lookup() -> void:
	check(Assets.validation_errors().is_empty(), "default bindings")
	check(Assets.find_actor(&"not_a_kind") == null, "no silent fallback")
	for row in [[&"bird", 0.5, true, 10, 5], [&"donkey", 3.25, false, 20, 10],
			[&"turtle", 8.0, false, 30, 15], [&"positive", 3.0, false, 50, 0]]:
		var entry := Assets.find_actor(row[0])
		check([entry.base_hp, entry.weak, entry.reward, entry.theft] == row.slice(1), "defaults " + row[0])
	var broken := local_assets()
	broken.actors.append(broken.actors[0])
	broken.actors.append(null)
	broken.actors.append(Definition.new())
	broken.find_actor(&"turtle").id = &""
	broken.find_actor(&"donkey").base_hp = -2
	broken.find_actor(&"positive").visual_scene = null
	broken.find_actor(&"donkey").actor_scene = Assets.bat_visual
	broken.bat_visual = Assets.burst_scene
	broken.burst_scene = null
	var errors := " ".join(broken.validation_errors())
	for message in ["Duplicate actor ID 'bird'", "stable ID", "Missing required actor ID 'turtle'",
			"positive finite HP", "positive visual", "configure_actor", "ImpactAnchor", "burst_scene"]:
		check(message in errors, "validation: " + message)
	var edited := local_assets()
	edited.find_actor(&"donkey").base_hp = 12.0
	edited.actors.reverse()
	var path := "user://catalogue_fixture_%d.tres" % OS.get_process_id()
	check(ResourceSaver.save(edited, path) == OK, "save local catalogue")
	var restored := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as Catalogue
	check(restored != null and restored.validation_errors().is_empty(), "reopen typed catalogue")
	check(restored.find_actor(&"donkey").base_hp == 12.0 and Assets.find_actor(&"donkey").base_hp == 3.25,
		"local edit persists without affecting default")
	check(restored.fingerprint() == edited.fingerprint(), "stable fingerprint after save")
	for iteration in 2:
		var host := Fixture.Host.new()
		root.add_child(host)
		var belt = Fixture.Population.instantiate()
		host.add_child(belt)
		belt.catalogue = restored
		check(belt.setup(host), "bind reopened asset set")
		var actor = belt.spawn_at(&"donkey", Vector2.ZERO)
		check(actor.remaining_hp == 12.0 and actor.id == 1, "reopened override on run %d" % iteration)
		actor.hit(2)
		host.free()

func check_actors(host: Node3D) -> void:
	var assets := local_assets()
	var belt = Fixture.Population.instantiate()
	host.add_child(belt)
	belt.catalogue = assets
	belt.spawn_seed = 731
	check(belt.setup(host), "bind population")
	var first = belt.spawn_at(&"donkey", Vector2(-3, 0))
	var second = belt.spawn_at(&"donkey", Vector2(-3, 3))
	check(first.max_hp == 3.25 and first.radius == 0.68, "catalogue overrides legacy host")
	check(first.visual != second.visual and first.visual.paper != second.visual.paper, "unique damage material")
	first.hit(1)
	check(second.remaining_hp == 3.25 and second.visual.damage == 0 and first.visual.damage > 0,
		"independent health and damage")
	var a = belt.spawn_at(&"positive", Vector2(2, -3))
	var b = belt.spawn_at(&"positive", Vector2(2, -5))
	a.hit(1)
	check(a.visual.shell != b.visual.shell and a.visual.lid.position.y > b.visual.lid.position.y,
		"independent parcel lid and shader")
	var custom := assets.find_actor(&"donkey")
	custom.base_hp = 15.0
	custom.weak = true
	custom.reward = 71
	custom.theft = 17
	custom.visual_scene = assets.find_actor(&"bird").visual_scene
	host.settings.power = 4.0
	var swapped = belt.spawn_at(&"donkey", Vector2.ZERO)
	check(swapped.max_hp == 30 and first.max_hp == 3.25 and first.remaining_hp == 2.25,
		"only new spawns scale")
	check(swapped.kind == &"donkey" and swapped.visual.kind == &"bird" and swapped.weak and not second.weak,
		"visual swap independent of rule and identity")
	var kills := []
	belt.swing_resolved.connect(func(result): kills.append_array(result.kills))
	host.settings.power = 0.25
	belt.resolve_impact(1, Vector2.ZERO)
	belt.resolve_impact(1, Vector2.ZERO)
	check(kills.size() == 1 and kills[0].reward == 71 and not kills[0].is_parcel, "weak override and single award row")
	var exits := []
	belt.exits_resolved.connect(func(rows): exits.append_array(rows))
	belt.spawn_at(&"donkey", Vector2(1, host.settings.belt_length * 0.5))
	belt.advance(0.01)
	check(exits.size() == 1 and exits[0].theft == 17 and not exits[0].is_parcel, "exit carries birth theft")
	host.settings.power = 1.0
	belt.queue_free()

func check_bat(host: Node3D) -> void:
	var assets := local_assets()
	var visual := Node3D.new()
	visual.position = Vector3(0.3, 0.2, -0.1)
	var anchor := Marker3D.new()
	anchor.name = "ImpactAnchor"
	visual.add_child(anchor)
	anchor.owner = visual
	anchor.position = Vector3(0.2, 1.7, 0.05)
	assets.bat_visual = PackedScene.new()
	check(assets.bat_visual.pack(visual) == OK, "pack alternate bat")
	visual.free()
	var bat = assets.bat_scene.instantiate()
	host.add_child(bat)
	var grip: Node3D = bat.get_node("Grip")
	grip.rotate_y(0.3)
	grip.position += Vector3(0.5, 0.1, -0.25)
	grip.scale = Vector3(1.1, 0.94, 0.97)
	var rest := grip.transform
	var saved := PackedScene.new()
	var path := "user://grip_fixture_%d.tscn" % OS.get_process_id()
	check(saved.pack(bat) == OK and ResourceSaver.save(saved, path) == OK, "save edited grip")
	bat.free()
	bat = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE).instantiate()
	host.add_child(bat)
	grip = bat.grip
	check(grip.transform.is_equal_approx(rest), "reload edited grip")
	check(bat.contact_probe == grip.get_node("Contact"), "saved probe stays a child reference")
	rest = grip.transform
	bat.catalogue = assets
	check(bat.setup(host) and grip.transform == rest, "authored rest pose")
	check(bat.impact_anchor.position == Vector3(0.2, 1.7, 0.05), "bat model swap")
	var expected: Vector3 = rest * (Vector3(0.3, 0.2, -0.1) + bat.impact_anchor.position)
	check(bat.snapshot().position.is_equal_approx(Vector2(expected.x, expected.z)), "forecast follows authored contact")
	for cycle in 1000:
		bat._pose(0.7)
		bat._pose(0.0)
	check(grip.transform == rest, "1000 cycles without drift")
	bat._pose(0.6)
	check(bat.setup(host) and grip.transform == rest, "rebind from raised pose")
	var hits := []
	bat.strike_contact.connect(func(id, center, profile):
		var point: Vector3 = host.to_local(bat.impact_anchor.global_position)
		check(center.distance_to(Vector2(point.x, point.z)) < 0.00001, "actual visual anchor at contact")
		check(center.is_equal_approx(bat.snapshot().position), "forecast equals actual center")
		hits.append([id, profile.boosted]))
	bat.set_target(Vector2(2.6, -1.3))
	var beat: float = host.settings.swing_interval
	bat.advance(beat - 0.05)
	var tap := InputEventScreenTouch.new()
	tap.pressed = true
	check(bat.forward_primary(tap), "timing window")
	bat.advance(0.05)
	bat.advance(beat)
	check(hits == [[1, true], [2, false]], "timed then unboosted with held press")
	var fresh = Assets.bat_scene.instantiate()
	host.add_child(fresh)
	fresh.catalogue = Assets
	fresh.contact_probe.free()
	fresh.radius_guide.free()
	check(fresh.setup(host) and fresh.snapshot().position == Vector2.ZERO and fresh.swing_id == 0,
		"fresh default has independent pose and clock")
	fresh.advance(beat)
	check(fresh.swing_id == 1, "optional guides removed safely")
	fresh.grip = null
	check("Grip" in " ".join(fresh.binding_errors()), "diagnose missing authored grip")
