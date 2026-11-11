extends Node3D
class_name TemporaryView

const ModelCatalogScript = preload("res://presentation/model_catalog.gd")

var marker: Node3D

const CAMERA_HEIGHT := 16.0
const CAMERA_NORTH := 10.0
const LOOK_SOUTH := 3.5
const PLAYER_TURN_SPEED := 10.0

func build() -> void:
	name = "TEMPORARY_VIEW"
	_models = ModelCatalogScript.new()
	_models.load_index()
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.55, 0.74, 0.9)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.72, 0.74, 0.78)
	env.ambient_light_energy = 0.85
	world.environment = env
	add_child(world)

	var sun := DirectionalLight3D.new()
	sun.name = "TEMPORARY_LIGHT"
	sun.rotation_degrees = Vector3(-48, -28, 0)
	sun.light_energy = 1.15
	add_child(sun)

	marker = _model_or_box(["player_system", "player_local"], 0.7, Vector3(0.7, 1.5, 0.7), Color(0.86, 0.32, 0.18))
	marker.name = "TEMPORARY_MARKER"
	marker.position = Vector3(11.5, 0.75, 5.5)
	add_child(marker)
	_set_player_animation(marker, false)

	var camera := Camera3D.new()
	camera.name = "TEMPORARY_CAMERA"
	camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	camera.fov = 42.0
	camera.current = true
	add_child(camera)
	_aim(marker.position)

var _others := {}
var _drops := {}
var _cells := {}
var _bombs := {}
var _shots := {}
var _shot_tracks := {}
var _tracks := {}
var _actor_points := {}
var _terrain: Array[Node] = []
var _models: ModelCatalog
var _shop_shown := false
var _map_width := 16
var _map_height := 16

func _process(delta: float) -> void:
	_smooth_player_turn(marker, delta)
	for actor in _others.values():
		_smooth_player_turn(actor as Node3D, delta)

func show_map(width: int, height: int, tiles: String) -> void:
	_map_width = width
	_map_height = height
	for node in _terrain:
		node.queue_free()
	_terrain.clear()
	var count := mini(tiles.length(), width * height)
	for index in count:
		var code := tiles.unicode_at(index) - 48
		if code > 2:
			continue
		var x := index % width
		var y := int(index / width)
		var mesh: Node3D
		if code == 1:
			mesh = _model_or_box(["terrain_wall"], 1.0, Vector3(1.0, 1.6, 1.0), Color(0.42, 0.4, 0.38))
			mesh.position = Vector3(x + 0.5, 0.8, y + 0.5)
		elif code == 2:
			mesh = _model_or_box(["terrain_water"], 1.0, Vector3(1.0, 0.12, 1.0), Color(0.25, 0.45, 0.75))
			mesh.position = Vector3(x + 0.5, 0.06, y + 0.5)
		else:
			var shade := 0.0 if (x + y) % 2 == 0 else 0.04
			mesh = _model_or_box(["terrain_ground"], 1.0, Vector3(1.0, 0.08, 1.0), Color(0.4 + shade, 0.58 + shade, 0.3))
			mesh.position = Vector3(x + 0.5, 0.04, y + 0.5)
		mesh.name = "TEMPORARY_TILE"
		add_child(mesh)
		_terrain.append(mesh)

func ground_point(screen: Vector2) -> Vector3:
	var camera := get_node("TEMPORARY_CAMERA") as Camera3D
	var origin := camera.project_ray_origin(screen)
	var direction := camera.project_ray_normal(screen)
	if absf(direction.y) < 0.0001:
		return origin
	var travel := -origin.y / direction.y
	return origin + direction * travel

func tile_at(screen: Vector2) -> Vector2i:
	var point := ground_point(screen)
	return Vector2i(int(floor(point.x)), int(floor(point.z)))

func show_projectiles(points: Dictionary, now_ms: int) -> void:
	var keep := {}
	for id in points.keys():
		keep[str(id)] = true
		if not _shot_tracks.has(str(id)):
			_shot_tracks[str(id)] = Blender.new()
		(_shot_tracks[str(id)] as Blender).push(now_ms, points[id])
		if not _shots.has(str(id)):
			var mesh := _model_or_box(["projectile"], 0.18, Vector3(0.18, 0.18, 0.28), Color(0.95, 0.72, 0.25))
			mesh.name = "TEMPORARY_SHOT"
			add_child(mesh)
			_shots[str(id)] = mesh
		(_shots[str(id)] as Node3D).position = (_shot_tracks[str(id)] as Blender).at(now_ms, 40) + Vector3(0, 0.45, 0)
	for id in _shots.keys():
		if not keep.has(str(id)):
			(_shots[id] as Node).queue_free()
			_shots.erase(id)
			_shot_tracks.erase(id)

func place(world_point: Vector3) -> void:
	marker.position = world_point + Vector3(0, 0.75, 0)
	_aim(world_point)

func set_local_player_motion(move: Vector2) -> void:
	_set_player_motion(marker, move)

func _aim(world_point: Vector3) -> void:
	var camera := get_node("TEMPORARY_CAMERA") as Camera3D
	camera.position = world_point + Vector3(0, CAMERA_HEIGHT, -CAMERA_NORTH)
	camera.look_at(world_point + Vector3(0, 0.4, LOOK_SOUTH), Vector3.UP)

func show_shops(rows: Array) -> void:
	if _shop_shown or rows.is_empty():
		return
	_shop_shown = true
	var shop: Dictionary = rows[0]
	var origin_x := int(shop.get("x", 0))
	var origin_y := int(shop.get("y", 0))
	var w := int(shop.get("w", 1))
	var h := int(shop.get("h", 1))
	var doors := {}
	for door in shop.get("doors", []):
		doors["%s,%s" % [int(door.get("x", 0)), int(door.get("y", 0))]] = true
	for y in h:
		for x in w:
			var tx := origin_x + x
			var ty := origin_y + y
			var rim := x == 0 or y == 0 or x == w - 1 or y == h - 1
			if doors.has("%s,%s" % [tx, ty]):
				_place_model_or_box(["shop_door"], 0.9, Vector3(0.9, 0.16, 0.9), Vector3(tx + 0.5, 0.12, ty + 0.5), Color(0.9, 0.72, 0.28))
			elif rim:
				_place_model_or_box(["shop_wall"], 1.0, Vector3(1.0, 1.7, 1.0), Vector3(tx + 0.5, 0.85, ty + 0.5), Color(0.55, 0.36, 0.22))
			else:
				_place_model_or_box(["shop_floor"], 1.0, Vector3(1.0, 0.1, 1.0), Vector3(tx + 0.5, 0.08, ty + 0.5), Color(0.72, 0.58, 0.38))

func show_cells(rows: Array) -> void:
	var keep := {}
	for cell in rows:
		var id := "%s,%s" % [int(cell.get("x", 0)), int(cell.get("y", 0))]
		keep[id] = true
		if not _cells.has(id):
			var kind := str(cell.get("kind", ""))
			var mesh := _model_or_box(["cell_" + kind], 0.86, Vector3(0.86, 0.7, 0.86), _cell_color(kind))
			add_child(mesh)
			_cells[id] = mesh
		var tx := float(cell.get("x", 0)) + 0.5
		var ty := float(cell.get("y", 0)) + 0.5
		(_cells[id] as Node3D).position = Vector3(tx, 0.4, ty)
	for id in _cells.keys():
		if not keep.has(str(id)):
			(_cells[id] as Node).queue_free()
			_cells.erase(id)

func show_bombs(rows: Array) -> void:
	var keep := {}
	for bomb in rows:
		var id := str(bomb.get("id", ""))
		keep[id] = true
		if not _bombs.has(id):
			var radius := float(bomb.get("radius", 1.0))
			var mesh := _models.instantiate_any(["bomb"], radius * 2.0)
			if mesh == null:
				mesh = MeshInstance3D.new()
				var cyl := CylinderMesh.new()
				cyl.top_radius = radius
				cyl.bottom_radius = radius
				cyl.height = 0.12
				(mesh as MeshInstance3D).mesh = cyl
				var mat := StandardMaterial3D.new()
				mat.albedo_color = Color(0.85, 0.25, 0.2, 0.35)
				mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				(mesh as MeshInstance3D).material_override = mat
			add_child(mesh)
			_bombs[id] = mesh
		(_bombs[id] as Node3D).position = Vector3(float(bomb.get("x", 0)), 0.2, float(bomb.get("y", 0)))
	for id in _bombs.keys():
		if not keep.has(str(id)):
			(_bombs[id] as Node).queue_free()
			_bombs.erase(id)

func _cell_color(kind: String) -> Color:
	if kind == "crate":
		return Color(0.62, 0.42, 0.22)
	if kind == "brick":
		return Color(0.58, 0.28, 0.24)
	if kind == "grass":
		return Color(0.35, 0.7, 0.32)
	if kind == "iron":
		return Color(0.55, 0.58, 0.62)
	if kind == "water":
		return Color(0.25, 0.45, 0.72)
	return Color(0.2, 0.45, 0.22)

func show_drops(points: Dictionary) -> void:
	var keep := {}
	for id in points.keys():
		keep[str(id)] = true
		if not _drops.has(str(id)):
			var mesh := _model_or_box(["drop"], 0.35, Vector3(0.35, 0.35, 0.35), Color(0.95, 0.8, 0.2))
			add_child(mesh)
			_drops[str(id)] = mesh
		var point: Vector3 = points[id]
		(_drops[str(id)] as Node3D).position = point + Vector3(0, 0.25, 0)
	for id in _drops.keys():
		if not keep.has(str(id)):
			(_drops[id] as Node).queue_free()
			_drops.erase(id)

func show_actors(points: Dictionary, focus: Vector3, now_ms: int) -> void:
	var keep := {}
	for id in points.keys():
		keep[str(id)] = true
		if not _tracks.has(str(id)):
			_tracks[str(id)] = Blender.new()
		var point: Vector3 = points[id]
		(_tracks[str(id)] as Blender).push(now_ms, point)
		if not _others.has(str(id)):
			var mesh := _model_or_box(["player_system", "player_remote", "player"], 0.65, Vector3(0.65, 1.4, 0.65), Color(0.25, 0.45, 0.85))
			mesh.name = "TEMPORARY_ACTOR"
			add_child(mesh)
			_others[str(id)] = mesh
		var previous: Vector3 = _actor_points.get(str(id), point)
		var motion := Vector2(point.x - previous.x, point.z - previous.z)
		_set_player_motion(_others[str(id)] as Node3D, motion)
		_actor_points[str(id)] = point
		(_others[str(id)] as Node3D).position = (_tracks[str(id)] as Blender).at(now_ms, 80) + Vector3(0, 0.7, 0)
	for id in _others.keys():
		if not keep.has(str(id)):
			(_others[id] as Node).queue_free()
			_others.erase(id)
			_tracks.erase(id)
			_actor_points.erase(id)
	place(focus)

func _set_player_motion(model: Node3D, motion: Vector2) -> void:
	var moving := motion.length_squared() > 0.000001
	if moving:
		model.set_meta("player_target_yaw", atan2(motion.x, motion.y))
	_set_player_animation(model, moving)

func _smooth_player_turn(model: Node3D, delta: float) -> void:
	if model == null or not model.has_meta("player_target_yaw"):
		return
	var target_yaw := float(model.get_meta("player_target_yaw"))
	model.rotation.y = lerp_angle(model.rotation.y, target_yaw, minf(1.0, PLAYER_TURN_SPEED * delta))

func _set_player_animation(model: Node3D, moving: bool) -> void:
	var animation_player := _find_animation_player(model)
	if animation_player == null:
		return
	var wanted := _find_animation_name(animation_player, "run" if moving else "idle")
	if wanted == &"":
		return
	var animation := animation_player.get_animation(wanted)
	if animation != null:
		animation.loop_mode = Animation.LOOP_LINEAR
	if str(model.get_meta("player_animation", "")) != str(wanted):
		animation_player.play(wanted, 0.15)
		model.set_meta("player_animation", wanted)

func _find_animation_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child in node.get_children():
		var found := _find_animation_player(child)
		if found != null:
			return found
	return null

func _find_animation_name(animation_player: AnimationPlayer, purpose: String) -> StringName:
	for name in animation_player.get_animation_list():
		var normalized := str(name).to_lower()
		if normalized.contains(purpose):
			return name
	return &""

func _model_or_box(keys: Array[String], footprint: float, size: Vector3, color: Color) -> Node3D:
	if _models != null:
		var model := _models.instantiate_any(keys, footprint)
		if model != null:
			return model
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mesh.material_override = mat
	return mesh

func _place_model_or_box(keys: Array[String], footprint: float, size: Vector3, pos: Vector3, color: Color) -> void:
	var mesh := _model_or_box(keys, footprint, size, color)
	mesh.position = pos
	add_child(mesh)
