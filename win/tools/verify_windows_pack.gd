extends SceneTree

func _initialize() -> void:
	var scene := load("res://main.tscn") as PackedScene
	var script := load("res://presentation/model_catalog.gd") as Script
	if scene == null or script == null:
		push_error("Missing main scene or model catalog in the mounted pack.")
		quit(1)
		return
	var catalog = script.new()
	catalog.load_index()
	var models_loaded := 0
	for key: String in catalog._entries:
		var keys: Array[String] = [key]
		var model: Node3D = catalog.instantiate_any(keys, 1.0)
		if model == null:
			push_error("Could not instantiate indexed model: %s" % key)
			quit(1)
			return
		model.free()
		models_loaded += 1
	if models_loaded == 0:
		push_error("The mounted pack has no indexed models.")
		quit(1)
		return
	print("WIN_PACK_RUNTIME_LOAD_OK main_scene=true models=", models_loaded)
	quit(0)
