extends SceneTree

func _initialize() -> void:
	var catalog = preload("res://presentation/model_catalog.gd").new()
	catalog.load_index()
	var checked := 0
	for key in catalog._entries:
		var has_height: bool = catalog.Dimensions.HEIGHTS.has(key)
		var has_length: bool = catalog.Dimensions.LENGTHS.has(key)
		if not has_height and not has_length:
			continue
		var model: Node3D = catalog.instantiate_any([str(key)], 0.7)
		if model == null:
			push_error("Missing model: " + str(key))
			quit(1)
			return
		var size: Vector3 = catalog.model_bounds(model).size
		var actual: float = size.y if has_height else maxf(size.x, maxf(size.y, size.z))
		var expected: float = catalog.Dimensions.HEIGHTS[key] if has_height else catalog.Dimensions.LENGTHS[key]
		if absf(actual - expected) > 0.001:
			push_error("Size mismatch: " + str(key))
			quit(1)
			return
		checked += 1
		model.free()
	print("MODEL_DIMENSIONS_OK count=", checked, " default_player_height=1.60m")
	quit(0)
