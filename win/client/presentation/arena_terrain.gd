extends Node3D

const CHUNK_SIZE := 16
const WALL_HEIGHT := 1.60
const TURF := [Color("#354c43"), Color("#40594d"), Color("#30463e"), Color("#3b5146")]
const PAVING := [Color("#384c60"), Color("#45576b"), Color("#3d5268"), Color("#485969")]
const STONE := [Color("#605964"), Color("#726474"), Color("#59647a"), Color("#77606d")]
const WALL_CAP := [Color("#64788c"), Color("#697b8e"), Color("#5e7289"), Color("#738296")]
const WALL_TRIM_CYAN := Color("#477887")
const WALL_TRIM_VIOLET := Color("#765474")
const WALL_LAMP := Color("#856948")
const CYAN := Color("#39dfff")
const PINK := Color("#ff55ca")
const AMBER := Color("#ffbd58")

var _blocks: Array[Transform3D] = []
var _colors: Array[Color] = []
var _lights: Array[Transform3D] = []
var _light_colors: Array[Color] = []
var _water_blocks: Array[Transform3D] = []
var _terrain_material := ShaderMaterial.new()
var _water_material := ShaderMaterial.new()
var _light_material := StandardMaterial3D.new()

func _init() -> void:
	_terrain_material.shader = preload("res://presentation/voxel_terrain.gdshader")
	_water_material.shader = preload("res://presentation/voxel_water.gdshader")
	_light_material.vertex_color_use_as_albedo = true
	_light_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

func build(width: int, height: int, tiles: String) -> void:
	for chunk_z in range(0, height, CHUNK_SIZE):
		for chunk_x in range(0, width, CHUNK_SIZE):
			for z in range(chunk_z, mini(chunk_z + CHUNK_SIZE, height)):
				for x in range(chunk_x, mini(chunk_x + CHUNK_SIZE, width)):
					var index := z * width + x
					if index < tiles.length():
						var code := tiles.unicode_at(index)
						var crossing := Vector2i.ZERO
						if code == 48:
							crossing = _crossing(Vector2i(x, z), width, height, tiles)
						_build_tile(x, z, code, crossing)
			_flush("Chunk_%d_%d" % [chunk_x, chunk_z])
	for x in width:
		for z in [-2, -1, height, height + 1]:
			_water(Vector3(x + 0.5, 0, z + 0.5), (x * 13 + z * 19 + 62) % 31)
	for z in height:
		for x in [-2, -1, width, width + 1]:
			_water(Vector3(x + 0.5, 0, z + 0.5), (x * 13 + z * 19 + 62) % 31)
	_skyline(width, height)
	_gate(width, height)
	_flush("Perimeter")

# A dry tile with water on both sides of a one- or two-tile gap is a bridge deck.
func _crossing(tile: Vector2i, width: int, height: int, tiles: String) -> Vector2i:
	for axis in [Vector2i.DOWN, Vector2i.RIGHT]:
		var before := _water_distance(tile, -axis, width, height, tiles)
		var after := _water_distance(tile, axis, width, height, tiles)
		if before > 0 and after > 0 and before + after <= 3:
			return axis
	return Vector2i.ZERO

func _water_distance(tile: Vector2i, direction: Vector2i, width: int, height: int, tiles: String) -> int:
	for distance in [1, 2]:
		var point := tile + direction * int(distance)
		var index := point.y * width + point.x
		if point.x < 0 or point.x >= width or point.y < 0 or point.y >= height or index >= tiles.length():
			break
		var code := tiles.unicode_at(index)
		if code == 50:
			return distance
		if code != 48:
			break
	return 0

func _build_tile(x: int, z: int, code: int, crossing: Vector2i) -> void:
	var center := Vector3(x + 0.5, 0, z + 0.5)
	var pattern := (x * 13 + z * 19 + x * z * 7) % 31
	match code:
		48:
			if crossing == Vector2i.ZERO:
				_ground(center, pattern, x % 16 in [7, 8] or z % 16 in [7, 8])
			else:
				_bridge(center, crossing, pattern)
		49:
			_wall(center, pattern)
		50:
			_water(center, pattern)

func _bridge(center: Vector3, crossing: Vector2i, pattern: int) -> void:
	_box(center + Vector3.DOWN * 0.09, Vector3(1, 0.16, 1), Color("#4b3844"))
	var across := Vector3(crossing.x, 0, crossing.y)
	var size := Vector3(1, 0.08, 0.23) if crossing.y != 0 else Vector3(0.23, 0.08, 1)
	for row in 4:
		var offset := across * (row * 0.25 - 0.375)
		var color := Color("#756658").lightened(float((pattern + row) % 4) * 0.04)
		_box(center + offset + Vector3.DOWN * 0.035, size, color)

func _flush(label: String) -> void:
	_batch(label, _blocks, _colors, _terrain_material)
	_batch(label + "Lights", _lights, _light_colors, _light_material, false)
	_batch(label + "Water", _water_blocks, [], _water_material, false)
	_blocks.clear()
	_colors.clear()
	_lights.clear()
	_light_colors.clear()
	_water_blocks.clear()

func build_prop(kind: String) -> void:
	if kind == "brick":
		_box(Vector3(0, -0.07, 0), Vector3(0.86, 0.58, 0.84), Color("#4b3940"))
		for course in 3:
			for column in 2:
				for row in 2:
					var point := Vector3(column * 0.44 - 0.22, course * 0.20 - 0.27, row * 0.44 - 0.22)
					var shade := float((column + row * 2 + course) % 4) * 0.045
					_box(point, Vector3(0.416, 0.185, 0.421), Color("#a16e58").lightened(shade))
	else:
		_cherry_tree(Vector3(0, -0.4, 0), 1.0)
	_batch("VoxelProp", _blocks, _colors, _terrain_material)
	_blocks.clear()
	_colors.clear()

func _cherry_tree(base: Vector3, scale_factor: float) -> void:
	_box(base + Vector3.UP * 0.65 * scale_factor, Vector3(0.17, 1.30, 0.17) * scale_factor, Color("#69434a"))
	for index in 5:
		var angle := index * TAU / 5.0
		var offset := Vector3(cos(angle) * 0.28, 1.28 + (index % 2) * 0.18, sin(angle) * 0.28)
		_box(base + offset * scale_factor, Vector3(0.40, 0.37, 0.40) * scale_factor, Color("#c44b94").lightened(index * 0.065))
	_box(base + Vector3.UP * 1.64 * scale_factor, Vector3(0.45, 0.32, 0.42) * scale_factor, Color("#f37cbc"))

func _ground(center: Vector3, pattern: int, paved: bool) -> void:
	_box(center + Vector3.DOWN * 0.07, Vector3(1, 0.14, 1), TURF[pattern % TURF.size()])
	for row in 2:
		for column in 2:
			var offset := Vector3(column * 0.5 - 0.25, 0.006, row * 0.5 - 0.25)
			var shade := (pattern + row + column * 2) % TURF.size()
			var color: Color = PAVING[shade] if paved else TURF[shade]
			_box(center + offset, Vector3(0.48, 0.012, 0.48), color)
	if not paved and pattern in [2, 8, 22]:
		for i in 5:
			var offset := Vector3((i % 3) * 0.077 - 0.21, 0.039, (i / 3.0) * 0.079 - 0.25)
			_box(center + offset, Vector3(0.052, 0.067 + (i % 3) * 0.031, 0.06), TURF[(pattern + i) % 4].lightened(0.09))

func _wall(center: Vector3, pattern: int) -> void:
	_box(center + Vector3.UP * 0.76, Vector3(0.94, 1.52, 0.94), Color("#242d43"))
	for course in 4:
		for side in 2:
			var along := side * 0.5 - 0.25
			var y := course * 0.38 + 0.19
			var color: Color = STONE[(pattern + course + side) % STONE.size()]
			_box(center + Vector3(along, y, -0.44), Vector3(0.48, 0.35, 0.12), color)
			_box(center + Vector3(along, y, 0.44), Vector3(0.48, 0.35, 0.12), color)
			_box(center + Vector3(-0.44, y, along), Vector3(0.12, 0.35, 0.48), color)
			_box(center + Vector3(0.44, y, along), Vector3(0.12, 0.35, 0.48), color)
	_box(center + Vector3.UP * (WALL_HEIGHT - 0.06), Vector3(1, 0.12, 1), WALL_CAP[pattern % WALL_CAP.size()])
	for row in 2:
		for column in 2:
			var cap: Color = WALL_CAP[(pattern + row + column * 2) % WALL_CAP.size()]
			_box(center + Vector3(column * 0.49 - 0.245, 1.584, row * 0.49 - 0.245), Vector3(0.45, 0.032, 0.44), cap)
	if pattern % 4 == 0:
		var trim := WALL_TRIM_VIOLET if pattern % 8 == 0 else WALL_TRIM_CYAN
		_box(center + Vector3(0, 1.35, 0), Vector3(1.006, 0.045, 1.006), trim, true)
	if pattern % 7 == 0:
		_box(center + Vector3(0.24, 0.9, -0.50), Vector3(0.10, 0.23, 0.025), WALL_LAMP, true)

func _water(center: Vector3, _pattern: int) -> void:
	_water_blocks.append(Transform3D(Basis.from_scale(Vector3(1, 0.12, 1)), center + Vector3.DOWN * 0.16))

func _skyline(width: int, height: int) -> void:
	for side in 4:
		var span := width if side % 2 == 0 else height
		var inward: Vector3 = [Vector3.BACK, Vector3.LEFT, Vector3.FORWARD, Vector3.RIGHT][side]
		var across := inward.cross(Vector3.UP)
		for index in range(2, span, 5):
			var pattern := (index * 7 + side * 11) % 17
			var city_scale := clampf(span / 48.0, 1.0, 1.75)
			var tower_height := (3.0 + pattern * 0.39) * city_scale
			var distance := 3.0 + pattern % 3
			var center: Vector3 = [
				Vector3(index, 0, -distance),
				Vector3(width + distance, 0, index),
				Vector3(index, 0, height + distance),
				Vector3(-distance, 0, index),
			][side]
			_box(center + Vector3.UP * (tower_height * 0.5 - 1.0), Vector3(2.8, tower_height, 2.8), Color("#253553"))
			_box(center + Vector3.UP * (tower_height - 0.60), Vector3(1.8, 0.84, 1.8), Color("#1a2540"))
			_box(center + Vector3(0.36, tower_height + 0.20, 0), Vector3(0.18, 1.4, 0.18), Color("#233250"))
			_box(center + Vector3.UP * (tower_height - 1.0), Vector3(2.86, 0.08, 2.86), CYAN if pattern % 3 else PINK, true)
			if pattern % 4 != 1:
				var rear := center - inward * 5.8 + across * 2.1
				var rear_height := tower_height * .73 + 1.9 + pattern % 5
				_box(rear + Vector3.UP * (rear_height * .5 - 1.1), Vector3(2.4, rear_height, 2.4), Color("#1a2a4c"))
				_box(rear + Vector3.UP * (rear_height - 1.05), Vector3(2.48, .055, 2.48), CYAN.darkened(.55), true)
			var window_size := Vector3(0.22, 0.12, 0.04) if side % 2 == 0 else Vector3(0.04, 0.12, 0.22)
			for floor_index in range(1, int(tower_height * 2)):
				var column := (floor_index + pattern) % 3 - 1
				var point := center + inward * 1.41 + across * column * 0.61
				point.y = floor_index * 0.5 - 1.0
				_box(point, window_size, AMBER if floor_index % 4 == 0 else CYAN.darkened(0.35), true)

func _gate(width: int, height: int) -> void:
	var center := Vector3(width * 0.5, 0, height + 1.65)
	for side in [-1, 1]:
		var x: float = side * 2.2
		_box(center + Vector3(x, 1.75, 0), Vector3(1.1, 4.5, 1.4), STONE[2])
		_box(center + Vector3(x * 0.81, 1.72, -0.72), Vector3(0.09, 3.4, 0.06), CYAN, true)
		_box(center + Vector3(x * 1.46, 1.98, -.48), Vector3(.66, 1.58, .09), Color("#832753"))
		_box(center + Vector3(x * 1.46, 2.81, -.52), Vector3(.81, .12, .16), STONE[1])
		_box(center + Vector3(x * 1.46, 2.15, -.539), Vector3(.27, .055, .03), AMBER, true)
		_box(center + Vector3(x * 1.46, 2.15, -.539), Vector3(.055, .27, .03), AMBER, true)
		_cherry_tree(center + Vector3(x * 1.44, -0.4, -0.4), 2.25)
		var tower := center + Vector3(x * 1.95, 0, .93)
		_box(tower + Vector3.UP * 2.30, Vector3(1.10, 5.5, 1.40), Color("#273656"))
		_box(tower + Vector3.UP * 5.12, Vector3(1.62, .27, 1.48), Color("#182742"))
		for lamp in 4:
			_box(tower + Vector3((lamp - 1.5) * .30, 4.99, -.765), Vector3(.195, .18, .031), Color("#eaf8ff"), true)
	_box(center + Vector3(0, 3.7, 0), Vector3(5.5, 0.85, 1.4), STONE[0])
	_box(center + Vector3(0, 3.45, -0.72), Vector3(3.7, 0.09, 0.06), CYAN, true)
	_box(center + Vector3(0, 4.36, -.4), Vector3(1.50, 1.18, .62), Color("#213155"))
	var crest := ["0111110", "1111111", "1101011", "1111111", "0111110", "0010100"]
	for row in crest.size():
		for column in crest[row].length():
			if crest[row][column] == "1":
				_box(center + Vector3((column - 3) * .128, 4.73 - row * .127, -.727), Vector3(.122, .121, .028), CYAN, true)

func _box(center: Vector3, size: Vector3, color: Color, luminous := false) -> void:
	var transform := Transform3D(Basis.from_scale(size), center)
	if luminous:
		_lights.append(transform)
		_light_colors.append(color)
	else:
		_blocks.append(transform)
		_colors.append(color)

func _batch(label: String, transforms: Array[Transform3D], colors: Array[Color], material: Material, shadows := true) -> void:
	if transforms.is_empty():
		return
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE
	mesh.material = material
	var instances := MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.use_colors = not colors.is_empty()
	instances.mesh = mesh
	instances.instance_count = transforms.size()
	var unit_bounds := AABB(-Vector3.ONE * 0.5, Vector3.ONE)
	var bounds := transforms[0] * unit_bounds
	for index in transforms.size():
		var transform := transforms[index]
		bounds = bounds.merge(transform * unit_bounds)
		instances.set_instance_transform(index, transform)
		if instances.use_colors:
			instances.set_instance_color(index, colors[index])
	instances.custom_aabb = bounds
	var batch := MultiMeshInstance3D.new()
	batch.name = label
	batch.multimesh = instances
	if not shadows:
		batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(batch)
