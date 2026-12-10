extends SceneTree
## Renders static prop GLBs in a lit row for art review.
## Args after --: output png path, then res:// model paths.

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var output: String = args[0]
	var paths := args.slice(1)
	var root := Node3D.new()
	get_root().add_child(root)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("#141b33")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("#8ba9ee")
	env.environment.ambient_light_energy = 0.55
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, -35, 0)
	sun.light_energy = 1.1
	root.add_child(sun)
	var spacing := 2.4
	for index in paths.size():
		var scene := load(paths[index]) as PackedScene
		if scene == null:
			continue
		var model := scene.instantiate() as Node3D
		root.add_child(model)
		var box := AABB()
		var first := true
		for mesh in model.find_children("*", "MeshInstance3D", true, false):
			var m := mesh as MeshInstance3D
			var b := m.global_transform * m.get_aabb()
			box = b if first else box.merge(b)
			first = false
		var fit := 1.8 / maxf(0.001, maxf(box.size.x, maxf(box.size.y, box.size.z)))
		model.scale = Vector3.ONE * fit
		model.position = Vector3(index * spacing - (paths.size() - 1) * spacing * 0.5, -box.position.y * fit, -(box.get_center().z) * fit)
		model.position.x -= box.get_center().x * fit
		model.rotation_degrees.y = 25
		var label := Label3D.new()
		label.text = paths[index].get_file().get_basename()
		label.font_size = 40
		label.position = Vector3(model.position.x, -0.35, 0.9)
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		root.add_child(label)
	var camera := Camera3D.new()
	camera.fov = 40
	root.add_child(camera)
	camera.look_at_from_position(Vector3(0, 3.2, paths.size() * 1.55 + 2.0), Vector3(0, 0.7, 0))
	camera.current = true
	for i in 6:
		await process_frame
	get_root().get_texture().get_image().save_png(output)
	quit(0)
