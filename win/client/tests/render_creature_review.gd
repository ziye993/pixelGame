extends SceneTree
## Side view of the three creatures posed at one moment of a clip.
## Args after --: output png, clip name, then one time per creature
## (flying, heavy, dog), in seconds.

const CreatureArt = preload("res://presentation/voxel_creature_art.gd")

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var output: String = args[0]
	var clip := StringName(args[1])
	var root := Node3D.new()
	get_root().add_child(root)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("#141b33")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("#8ba9ee")
	env.environment.ambient_light_energy = 0.6
	env.environment.glow_enabled = true
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, -60, 0)
	root.add_child(sun)
	var kinds := ["flying", "heavy", "dog"]
	for index in kinds.size():
		var model := CreatureArt.compose(kinds[index])
		root.add_child(model)
		model.position = Vector3(0, 0.9 if kinds[index] == "flying" else 0.0, (index - 1) * 3.2)
		model.rotation_degrees.y = 0
		var player := model.find_child("AnimationPlayer", true, false) as AnimationPlayer
		player.play(clip)
		player.seek(float(args[2 + index]), true)
	var camera := Camera3D.new()
	camera.fov = 45
	root.add_child(camera)
	camera.look_at_from_position(Vector3(-7.5, 1.6, 0), Vector3(0.3, 0.9, 0))
	camera.current = true
	for i in 4:
		await process_frame
	get_root().get_texture().get_image().save_png(output)
	quit(0)
