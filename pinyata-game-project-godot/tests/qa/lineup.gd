extends SceneTree
## Render a repeatable lineup in the configured game scene, at its normal camera.
func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	if change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")) != OK:
		quit(1)
		return
	await scene_changed
	var main = current_scene
	var pop = main.assembly.population
	pop.spawn_delay = 1000
	pop.rng.seed = 1138
	var kinds := [&"bird", &"donkey", &"turtle"]
	for i in 3:
		for j in 3:
			var animal = pop.spawn_at(kinds[j],Vector2(-3+j*3,-5+i*5))
			if j != 0 and i > 0:
				animal.hit(animal.max_hp * i * 0.45)
				# Let the dislodged panels fall before comparing damage levels.
				animal.get_node("Visual").peeling.custom_step(0.5)
	main.assembly.bat.position.z = -7.2
	paused = true
	await RenderingServer.frame_post_draw
	var target := "res://build/damage-lineup.png"
	if "--portrait" in OS.get_cmdline_user_args():
		root.size = Vector2i(390,844)
		var review = main.get_node("Review")
		review.drawer.show()
		review.dispatch(&"review_debug")
		for i in 5:
			await RenderingServer.frame_post_draw
		target = "res://build/damage-portrait.png"
	var result := root.get_texture().get_image().save_png(target)
	print("Integrated viewport ",root.size," image write ",result)
	quit(0 if result == OK else 1)

