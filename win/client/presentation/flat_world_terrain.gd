extends Node3D

## Presentation of a baked flat world (docs/37-FLAT-WORLD-10KM-MAP.md).
##
## Gameplay walks rolling ground whose height is baked in ground.bin (0 at
## the sea, rivers, bridge ends, the activity arena and the summit foot).
## `ground()` is installed as ClientConfig's ground height while this node is
## in the tree. That height includes the rounded outcrops, so their skirts
## are walkable. Highlands and mountains are impassable relief rising out of
## that ground, rivers and the ocean lie below it, and bridges are decks at
## y = 0. This node only draws that: chunked terrain meshes streamed
## around the camera focus with two levels of detail, one water plane, the
## bridge decks, the relief vegetation, the ground paint and dressing, and the
## cities (flat_world_city.gd). Nothing here changes gameplay.
##
## Lift zones (the summit city) are walkable ground drawn at their height;
## while the local player is inside one the whole node is lowered by that
## height (`set_view_lift`) so actors, which stand on ground 0 there, meet it.

const CityScript := preload("res://presentation/flat_world_city.gd")
const GroundDecorScript := preload("res://presentation/flat_world_ground_decor.gd")
const GrassScript := preload("res://presentation/flat_world_grass.gd")
const ForestScript := preload("res://presentation/flat_world_forest.gd")
const CHUNK := 128
const NEAR_STEP := 2
const MID_STEP := 8
const FAR_STEP := 32
const COARSE_STEP := 128
const NEAR_RING := 1
const MID_RING := 4
const FAR_RING := 8
const SKIRT := 6.0
const BUILD_BUDGET_USEC := 5000
const DECOR_BLOCK := 512
const DECOR_RANGE := 760.0
## Least height of drawn relief above the ground beside it.
const RELIEF_MIN := 1.0
const WATER_LEVEL := -0.6

const TURF := [Color("#354c43"), Color("#40594d"), Color("#30463e"), Color("#3b5146")]
const BED := Color("#2b3d44")
const BANK := Color("#5b5a4c")
const FOREST := Color("#2f4636")
const ROCK := Color("#5f5966")
const ROCK_LIGHT := Color("#786b78")
const SNOW := Color("#b9c2cf")

var tiles: BakedWorldTiles
var _heights := PackedByteArray()
var _points := 0
var _ground := PackedByteArray()
var _ground_points := 0
var _grid_m := 4
var _bridges: Array[Dictionary] = []
var _chunks := {}
var _queue: Array[Vector2i] = []
var _focus_chunk := Vector2i(-99999, -99999)
var _material := ShaderMaterial.new()
var _lifts: Array[Dictionary] = []
var _dressing: RefCounted
var _grass: RefCounted
var _forest: RefCounted
var city: Node3D
## Summit city data: lift zones and the round lift (cities.json `elevator`).
var lift_zones: Array[Dictionary] = []
var elevator := {}
var view_lift := 0.0
var _indices := {}
var _far_material := ShaderMaterial.new()
## Same shader without a hole, for the coarsest (32 m) chunks.
var _coarse_material := ShaderMaterial.new()
## Development fly camera: when set (Vector3), terrain streams around it
## instead of the game camera.
var focus_override: Variant = null

func setup(world: BakedWorldTiles) -> void:
	tiles = world
	_grid_m = int(world.manifest.get("height_grid_m", 4))
	_heights = FileAccess.get_file_as_bytes(world.dir + "/heights.bin")
	if _heights.size() >= 12:
		_points = _heights.decode_u32(8)
	if FileAccess.file_exists(world.dir + "/ground.bin"):
		_ground = FileAccess.get_file_as_bytes(world.dir + "/ground.bin")
		if _ground.size() >= 12 and _ground.size() >= 12 + 2 * int(_ground.decode_u32(8)) ** 2:
			_ground_points = _ground.decode_u32(8)
	ClientConfig.set_ground(ground)
	for row in world.manifest.get("bridges", []):
		_bridges.append({
			"c": Vector2(float(row.x), float(row.y)),
			"n": Vector2(float(row.dx), float(row.dy)).normalized(),
			"half_len": float(row.length) * 0.5,
			"half_w": float(row.width) * 0.5,
			"sea": bool(row.get("sea", false)),
		})
	_far_material.shader = preload("res://presentation/flat_world_far.gdshader")
	_coarse_material.shader = _far_material.shader
	_material.shader = _far_material.shader
	_material.set_shader_parameter("water_mask_enabled", false)
	var surface := _load_l8(world.dir + "/surface.png", false)
	var roads := _load_l8(world.dir + "/roads.png", true)
	if not surface.is_empty() and not roads.is_empty():
		for material in [_material, _far_material, _coarse_material]:
			material.set_shader_parameter("surface_cls", surface.texture)
			material.set_shader_parameter("surface_road", roads.texture)
			material.set_shader_parameter("surface_span", float(world.width))
			material.set_shader_parameter("surface_enabled", true)
		_dressing = GroundDecorScript.new(world, surface.bytes, roads.bytes, int(surface.width), ground)
		_grass = GrassScript.new(world, surface.bytes, roads.bytes, int(surface.width), ground)
		_forest = ForestScript.new(ground, surface.bytes, int(surface.width))
	var city_data: Variant = JSON.parse_string(FileAccess.get_file_as_string(world.dir + "/cities.json"))
	if typeof(city_data) != TYPE_DICTIONARY:
		city_data = {}
	for row in city_data.get("lifts", []):
		var zone := {"c": Vector2(float(row.x), float(row.y)), "r": float(row.r), "r2": float(row.r) * float(row.r), "h": float(row.h)}
		_lifts.append(zone)
		lift_zones.append(zone)
	elevator = city_data.get("elevator", {})
	if _points > 0 and _heights.size() >= 12 + _points * _points * 2:
		# int16 little-endian read as RG8: G is the high byte, >= 128 below zero.
		var mask := Image.create_from_data(_points, _points, false, Image.FORMAT_RG8, _heights.slice(12, 12 + _points * _points * 2))
		var texture := ImageTexture.create_from_image(mask)
		for material in [_far_material, _coarse_material]:
			material.set_shader_parameter("water_mask", texture)
			material.set_shader_parameter("mask_points", float(_points))
			material.set_shader_parameter("grid_m", float(_grid_m))
	_build_water()
	_build_far()
	_build_bridges()
	_build_decor()
	var spawn: Array = world.manifest.get("spawn", [world.width / 2, world.height / 2])
	if not (city_data as Dictionary).is_empty():
		city = CityScript.new()
		city.name = "Cities"
		add_child(city)
		city.setup(city_data, sample, Vector2(float(spawn[0]), float(spawn[1])))
	update_focus(Vector3(float(spawn[0]), 0.0, float(spawn[1])))
	# The first rings are built at once so the opening frame has ground.
	_drain(1 << 30)

func _exit_tree() -> void:
	ClientConfig.set_ground(Callable())

## Lowers the whole world by `height` metres (the local player stands in a
## lift zone of that height, or rides the lift).
func set_view_lift(height: float) -> void:
	view_lift = height
	position.y = -height

## Height of the lift zone containing a walkable point, or 0.
func lift_height_at(x: float, y: float) -> float:
	for zone in _lifts:
		if Vector2(x, y).distance_squared_to(zone.c) <= zone.r2:
			return zone.h
	return 0.0

func set_cabin_height(height: float) -> void:
	if city != null:
		city.set_cabin_height(height)

func update_focus(point: Vector3) -> void:
	if focus_override is Vector3:
		point = focus_override
	if city != null:
		city.update_focus(point)
	var chunk := Vector2i(floori(point.x / CHUNK), floori(point.z / CHUNK))
	if chunk == _focus_chunk:
		return
	_focus_chunk = chunk
	_far_material.set_shader_parameter("hole_min", Vector2(chunk - Vector2i.ONE * FAR_RING) * CHUNK)
	_far_material.set_shader_parameter("hole_max", Vector2(chunk + Vector2i.ONE * (FAR_RING + 1)) * CHUNK)
	var wanted := {}
	for dy in range(-FAR_RING, FAR_RING + 1):
		for dx in range(-FAR_RING, FAR_RING + 1):
			var key := chunk + Vector2i(dx, dy)
			if key.x < -1 or key.y < -1 or key.x * CHUNK > tiles.width or key.y * CHUNK > tiles.height:
				continue
			wanted[key] = _step_for(maxi(absi(dx), absi(dy)))
	for key in _chunks.keys():
		if not wanted.has(key):
			_free_chunk(_chunks[key])
			_chunks.erase(key)
	_queue.clear()
	for key in wanted:
		if not _chunks.has(key) or int(_chunks[key].step) != int(wanted[key]):
			_queue.append(key)
	_queue.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return (a - chunk).length_squared() < (b - chunk).length_squared())

func pending_chunks() -> int:
	return _queue.size() + (city.pending_cells() if city != null else 0)

func _free_chunk(entry: Dictionary) -> void:
	(entry.node as Node).queue_free()
	if entry.get("dressing") != null:
		(entry.dressing as Node).queue_free()
	if entry.get("grass") != null:
		(entry.grass as Node).queue_free()
	if entry.get("forest") != null:
		(entry.forest as Node).queue_free()

func _process(_delta: float) -> void:
	if not _queue.is_empty():
		_drain(BUILD_BUDGET_USEC)

func _drain(budget_usec: int) -> void:
	var started := Time.get_ticks_usec()
	while not _queue.is_empty() and Time.get_ticks_usec() - started < budget_usec:
		var key: Vector2i = _queue.pop_front()
		var ring := maxi(absi(key.x - _focus_chunk.x), absi(key.y - _focus_chunk.y))
		var step := _step_for(ring)
		var node := MeshInstance3D.new()
		node.name = "Chunk_%d_%d" % [key.x, key.y]
		node.mesh = _chunk_mesh(key, step)
		node.material_override = _coarse_material if step == FAR_STEP else _material
		add_child(node)
		var dressing: Node3D = null
		var grass: Node3D = null
		if step == NEAR_STEP and _dressing != null:
			dressing = _dressing.build(key, CHUNK)
			add_child(dressing)
		if step == NEAR_STEP and _grass != null:
			grass = _grass.build(key, CHUNK)
			if grass != null:
				add_child(grass)
		var woods: Node3D = null
		if step != FAR_STEP and _forest != null:
			woods = _forest.build(key, CHUNK)
			if woods != null:
				add_child(woods)
		if _chunks.has(key):
			_free_chunk(_chunks[key])
		_chunks[key] = {"node": node, "step": step, "dressing": dressing, "grass": grass, "forest": woods}

func _step_for(ring: int) -> int:
	if ring <= NEAR_RING:
		return NEAR_STEP
	if ring <= MID_RING:
		return MID_STEP
	return FAR_STEP

## One coarse mesh of the whole map (plus a sea margin) for the horizon.
func _build_far() -> void:
	var margin := 2 * COARSE_STEP
	var n := (tiles.width + 2 * margin) / COARSE_STEP + 1
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var heights := PackedFloat32Array()
	heights.resize(n * n)
	for j in n:
		for i in n:
			heights[j * n + i] = _vertex_height(-margin + i * COARSE_STEP, -margin + j * COARSE_STEP, [], true)
	for j in n:
		for i in n:
			var height := heights[j * n + i]
			var gx := heights[j * n + mini(i + 1, n - 1)] - heights[j * n + maxi(i - 1, 0)]
			var gz := heights[mini(j + 1, n - 1) * n + i] - heights[maxi(j - 1, 0) * n + i]
			var normal := Vector3(-gx, 2.0 * COARSE_STEP, -gz).normalized()
			var x := -margin + i * COARSE_STEP
			var y := -margin + j * COARSE_STEP
			vertices.append(Vector3(x, height, y))
			normals.append(normal)
			colors.append(_color(x, y, height, normal.y))
	var indices := PackedInt32Array()
	for j in n - 1:
		for i in n - 1:
			var a := j * n + i
			indices.append_array([a, a + 1, a + n, a + 1, a + n + 1, a + n])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var node := MeshInstance3D.new()
	node.name = "FarTerrain"
	node.mesh = mesh
	node.material_override = _far_material
	add_child(node)

# ---- heights

func _grid_height(gx: int, gy: int) -> float:
	gx = clampi(gx, 0, _points - 1)
	gy = clampi(gy, 0, _points - 1)
	return float(_heights.decode_s16(12 + 2 * (gy * _points + gx))) * 0.1

## Bilinear baked relief (positive) or water depth (negative), metres.
func sample(x: float, y: float) -> float:
	if _points == 0:
		return 0.0
	var fx := x / _grid_m
	var fy := y / _grid_m
	var gx := floori(fx)
	var gy := floori(fy)
	var tx := fx - gx
	var ty := fy - gy
	var top := lerpf(_grid_height(gx, gy), _grid_height(gx + 1, gy), tx)
	var bottom := lerpf(_grid_height(gx, gy + 1), _grid_height(gx + 1, gy + 1), tx)
	return lerpf(top, bottom, ty)

func _grid_ground(gx: int, gy: int) -> float:
	gx = clampi(gx, 0, _ground_points - 1)
	gy = clampi(gy, 0, _ground_points - 1)
	return float(_ground.decode_s16(12 + 2 * (gy * _ground_points + gx))) * 0.01

## Bilinear walkable ground height (metres); 0 where none is baked.
func ground(x: float, y: float) -> float:
	if _ground_points == 0:
		return 0.0
	var fx := x / _grid_m
	var fy := y / _grid_m
	var gx := floori(fx)
	var gy := floori(fy)
	var tx := fx - gx
	var ty := fy - gy
	var top := lerpf(_grid_ground(gx, gy), _grid_ground(gx + 1, gy), tx)
	var bottom := lerpf(_grid_ground(gx, gy + 1), _grid_ground(gx + 1, gy + 1), tx)
	return lerpf(top, bottom, ty)

## Client movement asks this before stepping into a forest tree. The server
## accepts the pose the client reports, so the volume lives here and not in
## the tile grid.
func tree_blocks(position: Vector2, body: float) -> bool:
	return _forest != null and _forest.blocks(position, body)

func _on_bridge(point: Vector2, bridges: Array) -> bool:
	for bridge in bridges:
		var offset: Vector2 = point - bridge.c
		var along := absf(offset.dot(bridge.n))
		var across := absf(offset.dot(Vector2(-bridge.n.y, bridge.n.x)))
		if along <= bridge.half_len + 0.5 and across <= bridge.half_w + 0.5:
			return true
	return false

## Height drawn at a mesh vertex. A vertex touching any walkable tile sits on
## the walkable ground, so relief never covers ground a player can stand on.
## `coarse` geometry (32 m and coarser) is too sparse to carve 20-40 m
## rivers; it stays at ground level there and the water mask paints them.
func _vertex_height(x: int, y: int, bridges: Array, coarse := false) -> float:
	var walk := false
	var water := false
	for n in [Vector2i(x - 1, y - 1), Vector2i(x, y - 1), Vector2i(x - 1, y), Vector2i(x, y)]:
		var code := tiles.code(n.x, n.y)
		if code == 1:
			continue
		if code == 2:
			water = true
		elif not bridges.is_empty() and _on_bridge(Vector2(n) + Vector2(0.5, 0.5), bridges):
			water = true
		else:
			walk = true
	if walk:
		for zone in _lifts:
			if Vector2(x, y).distance_squared_to(zone.c) <= zone.r2:
				return zone.h
		return ground(x, y)
	var h := sample(x, y)
	if water:
		return 0.0 if coarse else minf(h, -1.4)
	var base := ground(x, y)
	# Wall without relief height is a building or parked car on the ground.
	if h - base < 0.05:
		return base
	return maxf(h, base + RELIEF_MIN)

# ---- meshes

func _chunk_mesh(key: Vector2i, step: int) -> ArrayMesh:
	var n := CHUNK / step + 1
	var ox := key.x * CHUNK
	var oy := key.y * CHUNK
	var bridges := []
	var area := Rect2(ox - 40, oy - 40, CHUNK + 80, CHUNK + 80)
	for bridge in _bridges:
		if area.has_point(bridge.c):
			bridges.append(bridge)
	# Heights with a one-vertex border so normals match across chunks.
	var span := n + 2
	var h := PackedFloat32Array()
	h.resize(span * span)
	for j in span:
		for i in span:
			h[j * span + i] = _vertex_height(ox + (i - 1) * step, oy + (j - 1) * step, bridges, step >= FAR_STEP)
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	vertices.resize(n * n + 4 * n)
	normals.resize(n * n + 4 * n)
	colors.resize(n * n + 4 * n)
	for j in n:
		for i in n:
			var at := (j + 1) * span + (i + 1)
			var height := h[at]
			var gx := h[at + 1] - h[at - 1]
			var gz := h[at + span] - h[at - span]
			var normal := Vector3(-gx, 2.0 * step, -gz).normalized()
			var x := ox + i * step
			var y := oy + j * step
			var index := j * n + i
			vertices[index] = Vector3(x, height, y)
			normals[index] = normal
			colors[index] = _color(x, y, height, normal.y)
	# Skirts hide cracks where chunks of different detail meet.
	var edges := [_edge(n, 0), _edge(n, 1), _edge(n, 2), _edge(n, 3)]
	for side in 4:
		var row: PackedInt32Array = edges[side]
		for k in n:
			var source := row[k]
			var target := n * n + side * n + k
			vertices[target] = vertices[source] - Vector3(0, SKIRT, 0)
			normals[target] = normals[source]
			colors[target] = colors[source].darkened(0.3)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = _index_array(n)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

func _edge(n: int, side: int) -> PackedInt32Array:
	var row := PackedInt32Array()
	for k in n:
		match side:
			0: row.append(k)
			1: row.append((n - 1) * n + k)
			2: row.append(k * n)
			_: row.append(k * n + n - 1)
	return row

func _index_array(n: int) -> PackedInt32Array:
	if _indices.has(n):
		return _indices[n]
	var out := PackedInt32Array()
	for j in n - 1:
		for i in n - 1:
			var a := j * n + i
			out.append_array([a, a + 1, a + n, a + 1, a + n + 1, a + n])
	for side in 4:
		var row := _edge(n, side)
		for k in n - 1:
			var a := row[k]
			var b := row[k + 1]
			var sa := n * n + side * n + k
			out.append_array([a, sa, b, b, sa, sa + 1])
	_indices[n] = out
	return out

func _color(x: int, y: int, height: float, up: float) -> Color:
	var noise := absi((x * 73856093) ^ (y * 19349663)) % 997
	if height <= -0.05:
		return BED.lerp(BANK, clampf(1.0 + height / 1.4, 0.0, 1.0) * 0.6)
	if height - ground(x, y) < 0.05:
		return TURF[noise % TURF.size()]
	var rock := ROCK.lerp(ROCK_LIGHT, float(noise % 17) / 17.0)
	var green := clampf((up - 0.72) / 0.2, 0.0, 1.0) * clampf((120.0 - height) / 60.0, 0.0, 1.0)
	var base := rock.lerp(FOREST, green)
	var snow := clampf((height - 150.0) / 30.0, 0.0, 1.0) * clampf((up - 0.55) / 0.2, 0.0, 1.0)
	return base.lerp(SNOW, snow)

func _build_water() -> void:
	var water := MeshInstance3D.new()
	water.name = "Water"
	var plane := PlaneMesh.new()
	plane.size = Vector2(tiles.width + 16000, tiles.height + 16000)
	water.mesh = plane
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.13, 0.33, 0.42, 0.82)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.roughness = 0.12
	material.metallic_specular = 0.7
	water.material_override = material
	water.position = Vector3(tiles.width * 0.5, WATER_LEVEL, tiles.height * 0.5)
	add_child(water)
	var floor_node := MeshInstance3D.new()
	floor_node.name = "SeaFloor"
	var floor_plane := PlaneMesh.new()
	floor_plane.size = plane.size
	floor_node.mesh = floor_plane
	var floor_material := StandardMaterial3D.new()
	floor_material.albedo_color = BED.darkened(0.3)
	floor_node.material_override = floor_material
	floor_node.position = Vector3(tiles.width * 0.5, -9.5, tiles.height * 0.5)
	add_child(floor_node)

func _build_bridges() -> void:
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color("#6d5140")
	var rail := StandardMaterial3D.new()
	rail.albedo_color = Color("#8c6c4e")
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color("#5d5862")
	var concrete := StandardMaterial3D.new()
	concrete.albedo_color = Color("#4a4d57")
	var asphalt := StandardMaterial3D.new()
	asphalt.albedo_color = Color("#26272e")
	var neon := StandardMaterial3D.new()
	neon.albedo_color = Color("#3fe8ff")
	neon.emission_enabled = true
	neon.emission = Color("#3fe8ff")
	neon.emission_energy_multiplier = 2.5
	var holder := Node3D.new()
	holder.name = "Bridges"
	add_child(holder)
	for bridge in _bridges:
		var node := Node3D.new()
		node.position = Vector3(bridge.c.x, 0.0, bridge.c.y)
		node.rotation.y = atan2(bridge.n.x, bridge.n.y)
		var length: float = bridge.half_len * 2.0 + 2.0
		var width: float = bridge.half_w * 2.0
		holder.add_child(node)
		if bridge.sea:
			_box(node, Vector3(width + 1.2, 0.9, length), Vector3(0, -0.47, 0), concrete)
			_box(node, Vector3(width - 0.4, 0.04, length), Vector3(0, 0.0, 0), asphalt)
			for side in [-1.0, 1.0]:
				var edge: float = side * (width * 0.5 + 0.35)
				_box(node, Vector3(0.5, 0.9, length), Vector3(edge, 0.45, 0), concrete)
				_box(node, Vector3(0.1, 0.08, length), Vector3(edge, 0.94, 0), neon)
			var spans := maxi(1, int(length / 36.0))
			for k in spans + 1:
				var along := -length * 0.5 + length * k / spans
				_box(node, Vector3(width - 1.0, 11.0, 2.4), Vector3(0, -6.4, along), concrete)
				for side in [-1.0, 1.0]:
					_box(node, Vector3(0.18, 6.0, 0.18), Vector3(side * (width * 0.5 + 0.35), 3.9, along), concrete)
					_box(node, Vector3(0.9, 0.16, 0.5), Vector3(side * (width * 0.5 - 0.1), 6.9, along), neon)
			continue
		_box(node, Vector3(width, 0.4, length), Vector3(0, -0.2, 0), wood)
		for side in [-1.0, 1.0]:
			_box(node, Vector3(0.12, 0.45, length), Vector3(side * (width * 0.5 + 0.06), 0.22, 0), rail)
		var piers := maxi(1, int(length / 14.0))
		for k in piers:
			var along := -length * 0.5 + length * (k + 0.5) / piers
			_box(node, Vector3(width - 1.0, 4.0, 1.2), Vector3(0, -2.4, along), stone)

## A single-channel PNG as a texture plus its raw bytes, or {} when missing.
func _load_l8(path: String, mipmaps: bool) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var image := Image.load_from_file(path)
	if image == null or image.is_empty():
		return {}
	if image.get_format() != Image.FORMAT_L8:
		image.convert(Image.FORMAT_L8)
	var bytes := image.get_data()
	if mipmaps:
		image.generate_mipmaps()
	return {"texture": ImageTexture.create_from_image(image), "bytes": bytes, "width": image.get_width()}

func _box(parent: Node3D, size: Vector3, offset: Vector3, material: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.position = offset
	part.material_override = material
	parent.add_child(part)

func _build_decor() -> void:
	var bytes := FileAccess.get_file_as_bytes(tiles.dir + "/decor.bin")
	if bytes.size() < 12:
		return
	var count := bytes.decode_u32(8)
	var meshes := [_decor_mesh(0), _decor_mesh(1), _decor_mesh(2)]
	var groups := {}
	for index in count:
		var at := 12 + index * 20
		var kind := bytes[at]
		var x := bytes.decode_float(at + 4)
		var y := bytes.decode_float(at + 8)
		var scale := bytes.decode_float(at + 12)
		var yaw := bytes.decode_float(at + 16)
		var key := Vector3i(floori(x / DECOR_BLOCK), floori(y / DECOR_BLOCK), kind)
		if not groups.has(key):
			groups[key] = []
		var basis := Basis(Vector3.UP, yaw).scaled(Vector3.ONE * scale)
		var centre := Vector3((key.x + 0.5) * DECOR_BLOCK, 0.0, (key.y + 0.5) * DECOR_BLOCK)
		(groups[key] as Array).append(Transform3D(basis, Vector3(x, sample(x, y), y) - centre))
	var holder := Node3D.new()
	holder.name = "Decor"
	add_child(holder)
	for key: Vector3i in groups:
		var list: Array = groups[key]
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.mesh = meshes[clampi(key.z, 0, 2)]
		multimesh.instance_count = list.size()
		for k in list.size():
			multimesh.set_instance_transform(k, list[k])
		var node := MultiMeshInstance3D.new()
		node.multimesh = multimesh
		# Visibility range measures from the node origin: the block centre.
		node.position = Vector3((key.x + 0.5) * DECOR_BLOCK, 0.0, (key.y + 0.5) * DECOR_BLOCK)
		node.visibility_range_end = DECOR_RANGE
		holder.add_child(node)

func _decor_mesh(kind: int) -> Mesh:
	var material := StandardMaterial3D.new()
	material.roughness = 0.9
	var mesh: PrimitiveMesh
	if kind == 0:
		var cone := CylinderMesh.new()
		cone.top_radius = 0.05
		cone.bottom_radius = 1.6
		cone.height = 6.0
		cone.radial_segments = 6
		cone.rings = 1
		material.albedo_color = Color("#2b4a3b")
		mesh = cone
		return _with_trunk(mesh, material, 4.4, 2.4, 0.22)
	if kind == 1:
		var crown := SphereMesh.new()
		crown.radius = 2.0
		crown.height = 3.4
		crown.radial_segments = 7
		crown.rings = 4
		material.albedo_color = Color("#3c5a3e")
		return _with_trunk(crown, material, 3.6, 2.2, 0.26)
	var rock := SphereMesh.new()
	rock.radius = 1.6
	rock.height = 1.8
	rock.radial_segments = 5
	rock.rings = 3
	material.albedo_color = Color("#6b6470")
	return _lifted(rock, material, 0.4)

## Foliage sitting on a trunk, so the crown no longer grows straight out of the ground.
func _with_trunk(mesh: PrimitiveMesh, material: Material, lift: float, trunk_h: float, trunk_r: float) -> Mesh:
	var out := _lifted(mesh, material, lift)
	var trunk := CylinderMesh.new()
	trunk.top_radius = trunk_r
	trunk.bottom_radius = trunk_r * 1.25
	trunk.height = trunk_h
	trunk.radial_segments = 6
	trunk.rings = 1
	var bark := StandardMaterial3D.new()
	bark.albedo_color = Color("#6a4630")
	bark.roughness = 0.92
	var arrays := trunk.get_mesh_arrays()
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for k in vertices.size():
		vertices[k].y += trunk_h * 0.5
	arrays[Mesh.ARRAY_VERTEX] = vertices
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	out.surface_set_material(1, bark)
	return out

## Primitive meshes are centred; decor stands on its origin.
func _lifted(mesh: PrimitiveMesh, material: Material, lift: float) -> Mesh:
	var arrays := mesh.get_mesh_arrays()
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for k in vertices.size():
		vertices[k].y += lift
	arrays[Mesh.ARRAY_VERTEX] = vertices
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	out.surface_set_material(0, material)
	return out
