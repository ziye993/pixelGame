extends SceneTree
## Renders the four market merchants (as built in a match) plus the printer,
## terminal, ammo box and wreck at their in-game sizes, seen from the player side.

const Plaza = preload("res://presentation/market_plaza.gd")
const Catalog = preload("res://presentation/model_catalog.gd")

func _initialize() -> void:
	var output: String = OS.get_cmdline_user_args()[0]
	var root := Node3D.new()
	get_root().add_child(root)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("#0b1330")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("#8ba9ee")
	env.environment.ambient_light_energy = 0.45
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment.glow_enabled = true
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, 150, 0)
	sun.light_energy = 0.9
	root.add_child(sun)
	var models: ModelCatalog = Catalog.new()
	models.load_index()
	for id in 4:
		var merchant := Plaza.build_merchant(id, models)
		merchant.position = Vector3((id - 1.5) * 6.0, 0, 0)
		root.add_child(merchant)
	var keys := ["medical_printer", "construction_terminal", "ammo_box", "structure_wreck"]
	for index in keys.size():
		var model := models.instantiate_any([keys[index]], 1.0)
		if model == null:
			continue
		models.apply_dimensions(model, keys[index], 1.0)
		model.position = Vector3((index - 1.5) * 2.0, -models.model_bounds(model).position.y, -4.5)
		root.add_child(model)
	var camera := Camera3D.new()
	camera.fov = 50
	root.add_child(camera)
	camera.look_at_from_position(Vector3(0, 5.5, -16), Vector3(0, 1.0, 0))
	camera.current = true
	for i in 8:
		await process_frame
	get_root().get_texture().get_image().save_png(output)
	quit(0)
