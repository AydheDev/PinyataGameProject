extends SceneTree
## Dense scene uses its production tick, collisions, forecast cadence and effects.
func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	if change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")) != OK:
		quit(1)
		return
	await scene_changed
	var main = current_scene
	var pop = main.assembly.population
	main.settings.spawn_interval = 0.1
	pop.rng.seed = 4417
	pop.spawn_delay = 0
	var a = pop.spawn_at(&"turtle",Vector2(1,1))
	var b = pop.spawn_at(&"turtle",Vector2(1,1))
	a.side_speed = 0
	b.side_speed = 0
	var widths := {}
	var peak := 0
	var problems := 0
	main.spawned.connect(func(_id):
		var x: float = pop.active.back().position.x
		widths[roundi(x*100)] = true)
	for i in 1800:
		await physics_frame
		if i == 2 and a.point().distance_to(b.point()) <= 0.01:
			problems += 1
		peak = maxi(peak,pop.active.size())
		if pop.active.size() != main.spawned_count-main.destroyed_count-main.escaped_count:
			problems += 1
		for animal in pop.active:
			if not animal.position.is_finite() or absf(animal.position.x) > 6 or animal.position.z > 9:
				problems += 1
	print("30s born=",main.spawned_count," active=",pop.active.size()," escaped=",main.escaped_count," destroyed=",main.destroyed_count," peak=",peak," distinct x (cm)=",widths.size())
	pop.spawn_delay = 1000
	for i in 680:
		await physics_frame
	if main.assembly.metrics().window_s != 30.0:
		problems += 1
	var fx = main.assembly.effects
	print("After drain population children=",pop.get_child_count()," bursts=",fx.bursts.get_child_count()," HP=",main.assembly.metrics().remaining_hp," violations=",problems)
	quit(0 if problems==0 and widths.size()>100 and peak>40 and pop.get_child_count()==0 and fx.bursts.get_child_count()==0 and main.assembly.metrics().remaining_hp==0 else 1)
