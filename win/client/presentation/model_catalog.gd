extends RefCounted
class_name ModelCatalog

## Index entries live in win/mold/index, exposed to this Godot project through
## res://mold. Lines are: <game-key> </relative/model-path>.
const SUPPORTED_EXTENSIONS = ["glb", "gltf", "dae", "obj", "escn", "blend", "fbx"]

var _entries: Dictionary = {}
const Dimensions = preload("res://presentation/model_dimensions.gd")

func load_index() -> void:
	_entries = {}
	var file := FileAccess.open("res://mold/index", FileAccess.READ)
	if file == null:
		return
	_entries = parse_index(file.get_as_text())

static func parse_index(text: String) -> Dictionary:
	var result := {}
	for raw_line in text.split("\n"):
		var line := raw_line.split("//", true, 1)[0].strip_edges()
		if line.is_empty() or line.begins_with("#"):
			continue
		var fields := line.replace("\t", " ").split(" ", false)
		if fields.size() != 2:
			continue
		var key := str(fields[0]).strip_edges()
		var relative := str(fields[1]).strip_edges()
		if key.is_empty() or not relative.begins_with("/"):
			continue
		var extension := relative.get_extension().to_lower()
		if not SUPPORTED_EXTENSIONS.has(extension):
			continue
		result[key] = "res://mold" + relative
	return result

func instantiate_any(keys: Array[String], footprint: float) -> Node3D:
	for key in keys:
		if not _entries.has(key):
			continue
		var resource := load(str(_entries[key]))
		var model := _instantiate(resource)
		if model == null:
			continue
		apply_dimensions(model, key, footprint)
		return model
	return null

func _instantiate(resource: Resource) -> Node3D:
	if resource is PackedScene:
		var node := (resource as PackedScene).instantiate()
		if node is Node3D:
			return node as Node3D
		node.queue_free()
		return null
	if resource is Mesh:
		var instance := MeshInstance3D.new()
		instance.mesh = resource as Mesh
		return instance
	return null

func model_bounds(model: Node3D) -> AABB:
	var bounds := {"set": false, "min": Vector3.ZERO, "max": Vector3.ZERO}
	_accumulate_bounds(model, Transform3D.IDENTITY, bounds)
	var minimum: Vector3 = bounds["min"]
	var maximum: Vector3 = bounds["max"]
	return AABB(minimum, maximum - minimum)

func _normalize_footprint(model: Node3D, footprint: float) -> void:
	if footprint <= 0.0:
		return
	var size := model_bounds(model).size
	var horizontal := maxf(size.x, size.z)
	var basis := horizontal if horizontal > 0.0001 else size.y
	if basis > 0.0001:
		model.scale *= footprint / basis

func apply_dimensions(model: Node3D, key: String, footprint: float) -> void:
	var size := model_bounds(model).size
	if Dimensions.HEIGHTS.has(key) and size.y > 0.0001:
		model.scale *= float(Dimensions.HEIGHTS[key]) / size.y
	elif Dimensions.LENGTHS.has(key) and size.length() > 0.0001:
		model.scale *= float(Dimensions.LENGTHS[key]) / maxf(size.x, maxf(size.y, size.z))
	else:
		_normalize_footprint(model, footprint)

func _accumulate_bounds(node: Node, parent_transform: Transform3D, bounds: Dictionary) -> void:
	var transform := parent_transform
	if node is Node3D:
		transform *= (node as Node3D).transform
	var aabb := AABB()
	if node is MeshInstance3D and node.mesh != null:
		aabb = node.mesh.get_aabb()
	elif node is MultiMeshInstance3D and node.multimesh != null:
		aabb = node.multimesh.custom_aabb
		if not aabb.has_surface():
			aabb = node.multimesh.get_aabb()
	if aabb.has_surface():
		for x in [aabb.position.x, aabb.end.x]:
			for y in [aabb.position.y, aabb.end.y]:
				for z in [aabb.position.z, aabb.end.z]:
					_add_point(transform * Vector3(x, y, z), bounds)
	for child in node.get_children():
		_accumulate_bounds(child, transform, bounds)

func _add_point(point: Vector3, bounds: Dictionary) -> void:
	if not bool(bounds["set"]):
		bounds["set"] = true
		bounds["min"] = point
		bounds["max"] = point
		return
	bounds["min"] = (bounds["min"] as Vector3).min(point)
	bounds["max"] = (bounds["max"] as Vector3).max(point)
