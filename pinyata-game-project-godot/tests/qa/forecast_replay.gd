extends SceneTree
## Recalculate the forecast's trace with an independent per-target damage ledger.
## Use the actual live bat to replay each selected aim, including missed swings.
const Capacity = preload("res://scripts/systems/capacity.gd")
var failures := 0
var replayed := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)

func run() -> void:
	if change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")) != OK:
		quit(1)
		return
	await scene_changed
	var main = current_scene
	var bat = main.assembly.bat
	var settings = main.settings
	var rng := RandomNumberGenerator.new()
	rng.seed = 73142
	for count in [0,1,9,86]:
		for speed in [0.25,2.45,12.0]:
			for power in [0.25,1.0,10.0]:
				settings.power = power
				settings.tracking_response = 0.9 if speed == 12.0 else 0.12
				var rows := []
				var hp := []
				var total := 0.0
				for i in count:
					var pos := Vector2(rng.randf_range(-5,5),rng.randf_range(-8,9))
					var initial := rng.randf_range(0.25,8)
					rows.append({"id":i,"position":pos,"velocity":Vector2(0,speed),"weak":i%3==0,"remaining_hp":initial,"max_hp":8.0,"exit_s":(9-pos.y)/speed})
					hp.append(initial)
					total += initial
				bat.position = Vector3(-4,0,0)
				bat.velocity = Vector2(-1,2)
				bat.elapsed = settings.swing_interval - 0.05
				bat.set_target(Vector2(5,8))
				var state: Dictionary = bat.snapshot()
				var original := rows.duplicate(true)
				var projection := Capacity.forecast(settings,state,rows,true)
				check(original == rows and state == bat.snapshot(),"immutable input")
				var previous := 0.0
				for k in projection.contacts.size():
					var contact = projection.contacts[k]
					var t: float = contact.time
					check(is_equal_approx(t,0.05+k*settings.swing_interval),"one contact per clock")
					bat.set_target(contact.aim)
					bat.advance(t-previous)
					check(bat.snapshot().position.distance_to(contact.center) < 0.0001,"reachable with live bat")
					previous = t
					replayed += 1
					for i in count:
						var row = rows[i]
						if t > row.exit_s + 1e-9:
							continue
						var dist: float = contact.center.distance_to(row.position+Vector2(0,speed*t))
						if dist <= float(Vector2(2.15,0).x):
							var raw: float = power*(3.0-2.4*minf(dist,2.15)/2.15)
							hp[i] = 0.0 if row.weak else maxf(0.0,hp[i]-raw)
				var escaping := 0.0
				for i in count:
					check(is_equal_approx(hp[i],projection.hp_by_id[i]),"target ledger")
					escaping += hp[i]
				check(is_equal_approx(escaping,projection.escaping) and is_equal_approx(total-escaping,projection.achievable),"total useful and escape")
	print("36 scenarios, ",replayed," centres replayed, failures ",failures)
	quit(1 if failures else 0)
