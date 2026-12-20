class_name PinataAssetCatalogue
extends Resource

const ActorDefinition = preload("res://scripts/entities/actor_definition.gd")

@export var actors: Array[ActorDefinition] = []
@export var bat_scene: PackedScene
@export var bat_visual: PackedScene
@export var effects_scene: PackedScene
@export var burst_scene: PackedScene

func find_actor(id: StringName) -> ActorDefinition:
	for entry in actors:
		if entry != null and entry.id == id:
			return entry
	return null

# Old standalone scenes pass their own balance fixture to setup. Only that path
# reads historical HP fields. A level-provided catalogue always takes priority.
func legacy_entry(id: StringName, settings: Resource, combat: Resource) -> ActorDefinition:
	var source := find_actor(id)
	if source == null:
		return null
	var entry := source.duplicate() as ActorDefinition
	var balance := combat if source.is_parcel else settings
	var key := String(id) + "_hp"
	if balance != null and key in balance:
		entry.base_hp = balance.get(key)
	return entry

func validation_errors() -> PackedStringArray:
	var errors := PackedStringArray()
	var seen := {}
	for index in actors.size():
		var entry := actors[index]
		if entry == null or String(entry.id).strip_edges().is_empty():
			errors.append("Actor slot %d needs a stable ID." % index)
			continue
		if seen.has(entry.id):
			errors.append("Duplicate actor ID '%s'." % entry.id)
		seen[entry.id] = true
		if not is_finite(entry.base_hp) or entry.base_hp <= 0 or not is_finite(entry.collision_radius) or entry.collision_radius <= 0:
			errors.append("Actor '%s' needs positive finite HP and collision radius." % entry.id)
		if entry.reward < 0 or entry.theft < 0:
			errors.append("Actor '%s' has a negative reward or theft." % entry.id)
		if entry.is_parcel != (entry.id == &"positive"):
			errors.append("Only the 'positive' ID can be the bonus parcel.")
		_check_scene(errors, entry.actor_scene, "%s actor" % entry.id, &"configure_actor")
		_check_scene(errors, entry.visual_scene, "%s visual" % entry.id, &"")
	for required in [&"bird", &"donkey", &"turtle", &"positive"]:
		if not seen.has(required):
			errors.append("Missing required actor ID '%s'." % required)
	_check_scene(errors, bat_scene, "bat_scene", &"setup")
	_check_scene(errors, bat_visual, "bat_visual", &"", true)
	_check_scene(errors, effects_scene, "effects_scene", &"present_swing")
	_check_scene(errors, burst_scene, "burst_scene", &"start")
	return errors

func _check_scene(errors: PackedStringArray, scene: PackedScene, label: String, method: StringName, bat := false) -> void:
	if scene == null or not scene.can_instantiate():
		errors.append("Missing or empty %s scene." % label)
		return
	var node := scene.instantiate()
	if not node is Node3D:
		errors.append("%s scene requires a Node3D root." % label)
	elif method != &"" and not node.has_method(method):
		errors.append("%s scene requires %s()." % [label, method])
	elif bat and not node.get_node_or_null("ImpactAnchor") is Marker3D:
		errors.append("bat_visual requires a direct ImpactAnchor Marker3D.")
	elif node.has_method("binding_errors"):
		for error in node.binding_errors():
			errors.append("%s: %s" % [label, error])
	if node != null:
		node.free()

func fingerprint() -> Dictionary:
	var result := {"bat_scene": bat_scene.resource_path, "bat_visual": bat_visual.resource_path,
		"effects_scene": effects_scene.resource_path, "burst_scene": burst_scene.resource_path, "actors": {}}
	for entry in actors:
		result.actors[String(entry.id)] = {"actor": entry.actor_scene.resource_path,
			"visual": entry.visual_scene.resource_path, "base_hp": entry.base_hp, "weak": entry.weak,
			"reward": entry.reward, "theft": entry.theft, "collision_radius": entry.collision_radius,
			"is_parcel": entry.is_parcel}
	return result
