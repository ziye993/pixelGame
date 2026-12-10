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
var _details: Array[Transform3D] = []
var _detail_colors: Array[Color] = []
var _signs: Array[Transform3D] = []
var _sign_colors: Array[Color] = []
var _sign_modes: Array[float] = []
var _terrain_material := ShaderMaterial.new()
var _sign_material := ShaderMaterial.new()
var _water_material := ShaderMaterial.new()
var _light_material := StandardMaterial3D.new()

func _init() -> void:
	_terrain_material.shader = preload("res://presentation/voxel_terrain.gdshader")
	_water_material.shader = preload("res://presentation/voxel_water.gdshader")
	_light_material.vertex_color_use_as_albedo = true
	_light_material.vertex_color_is_srgb = RenderingServer.get_current_rendering_method() != "gl_compatibility"
	_light_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_sign_material.shader = preload("res://presentation/neon_sign.gdshader")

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
						_wall_neighbours = _neighbour_walls(x, z, width, height, tiles) if code == 48 else 0
						_water_sides = _neighbour_water(x, z, width, height, tiles) if code == 48 else 0
						_tile = Vector2i(x, z)
						_build_tile(x, z, code, crossing)
			_flush("Chunk_%d_%d" % [chunk_x, chunk_z])
	for x in width:
		for z in [-2, -1, height, height + 1]:
			_water(Vector3(x + 0.5, 0, z + 0.5), (x * 13 + z * 19 + 62) % 31)
	for z in height:
		for x in [-2, -1, width, width + 1]:
			_water(Vector3(x + 0.5, 0, z + 0.5), (x * 13 + z * 19 + 62) % 31)
	_skyline(width, height)
	_far_skyline(width, height)
	_gate(width, height)
	_flush("Perimeter")
	_flush_signs("NeonSigns")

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
	# Ground detail (tufts, shore) is too small to matter in the sun shadow
	# map but would add thousands of casters to every shadow pass.
	_batch(label + "Detail", _details, _detail_colors, _terrain_material, false)
	_flush_marks(label + "Marks")
	_details.clear()
	_detail_colors.clear()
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
	elif kind == "grass":
		_voxel_bush()
	else:
		_cherry_tree(Vector3(0, -0.4, 0), 1.0)
	_batch("VoxelProp", _blocks, _colors, _terrain_material)
	_blocks.clear()
	_colors.clear()

## Grass cell: a stepped dome of leaf voxels with upright blade tips,
## replacing a few flat shards. The model is scaled to the cell's catalogued
## 0.4 m height and keeps a ~0.9 m footprint, so cover and collision are
## unchanged. Darker leaves sit low and inside, lighter ones on top.
const BUSH_DEEP := Color("#215a4e")
const BUSH_LEAVES := [Color("#2d7b66"), Color("#36917a"), Color("#2a6e5d"), Color("#3a9a7c")]
const BUSH_LIGHT := [Color("#4cb08f"), Color("#5bbf94"), Color("#47a888")]
const BUSH_TIPS := Color("#7fd9ae")

func _voxel_bush() -> void:
	# Low ring: wide, dark, slightly irregular so the outline is not a disc.
	_bush_box(Vector3(0, 0.10, 0), Vector3(0.46, 0.20, 0.46), BUSH_DEEP)
	for index in 8:
		var angle := index * TAU / 8.0 + 0.2
		var reach := 0.31 if index % 2 == 0 else 0.27
		var size := 0.24 if index % 3 != 1 else 0.20
		_bush_box(Vector3(cos(angle) * reach, size * 0.5, sin(angle) * reach), Vector3(size, size, size), BUSH_LEAVES[index % BUSH_LEAVES.size()])
	# Middle tier, pulled in and lifted.
	for index in 5:
		var angle := index * TAU / 5.0 + 0.6
		var reach := 0.15 + float(index % 2) * 0.04
		_bush_box(Vector3(cos(angle) * reach, 0.30, sin(angle) * reach), Vector3(0.22, 0.20, 0.22), BUSH_LIGHT[index % BUSH_LIGHT.size()])
	# Crown.
	_bush_box(Vector3(-0.03, 0.42, 0.02), Vector3(0.22, 0.16, 0.20), BUSH_LIGHT[1].lightened(0.05))
	_bush_box(Vector3(0.09, 0.40, -0.07), Vector3(0.14, 0.12, 0.14), BUSH_LIGHT[0])
	# Blade tips poke out of the top and the shoulders.
	for index in 9:
		var angle := index * TAU / 9.0 + 0.35
		var reach := 0.06 + float(index % 3) * 0.11
		var tall := 0.08 + float(index % 2) * 0.05
		var base := 0.50 - reach * 0.55
		_bush_box(Vector3(cos(angle) * reach, base + tall * 0.5, sin(angle) * reach), Vector3(0.05, tall, 0.05), BUSH_TIPS.darkened(float(index % 3) * 0.1))

## Bushes are authored tall for readability, then squashed so the 0.4 m
## catalogue height does not shrink them below a full-tile footprint.
const BUSH_SQUASH := 0.62

func _bush_box(center: Vector3, size: Vector3, color: Color) -> void:
	_box(Vector3(center.x, center.y * BUSH_SQUASH, center.z), Vector3(size.x, size.y * BUSH_SQUASH, size.z), color)

func _cherry_tree(base: Vector3, scale_factor: float) -> void:
	_box(base + Vector3.UP * 0.65 * scale_factor, Vector3(0.17, 1.30, 0.17) * scale_factor, Color("#69434a"))
	for index in 5:
		var angle := index * TAU / 5.0
		var offset := Vector3(cos(angle) * 0.28, 1.28 + (index % 2) * 0.18, sin(angle) * 0.28)
		_box(base + offset * scale_factor, Vector3(0.40, 0.37, 0.40) * scale_factor, Color("#c44b94").lightened(index * 0.065))
	_box(base + Vector3.UP * 1.64 * scale_factor, Vector3(0.45, 0.32, 0.42) * scale_factor, Color("#f37cbc"))

## Bit mask of the 8 neighbouring wall tiles, used to bake contact occlusion.
## The Compatibility renderer has no SSAO, so walls would otherwise float.
var _wall_neighbours := 0
const NEIGHBOUR_STEPS: Array[Vector2i] = [
	Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1),
	Vector2i(-1, 0), Vector2i(1, 0),
	Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1),
]
const CONTACT_SHADE := 0.30

func _neighbour_walls(x: int, z: int, width: int, height: int, tiles: String) -> int:
	var mask := 0
	for bit in NEIGHBOUR_STEPS.size():
		var point := Vector2i(x, z) + NEIGHBOUR_STEPS[bit]
		var inside := point.x >= 0 and point.x < width and point.y >= 0 and point.y < height
		var index := point.y * width + point.x
		if inside and index < tiles.length() and tiles.unicode_at(index) == 49:
			mask |= 1 << bit
	return mask

func _wall_at(step: Vector2i) -> float:
	var bit := NEIGHBOUR_STEPS.find(step)
	return 1.0 if bit >= 0 and _wall_neighbours & (1 << bit) else 0.0

## Occlusion for the quarter of a tile that faces (dx, dz): full for the
## shared edges, a quarter for a lone diagonal corner.
func _quarter_occlusion(dx: int, dz: int) -> float:
	var edges := _wall_at(Vector2i(dx, 0)) + _wall_at(Vector2i(0, dz))
	var corner := _wall_at(Vector2i(dx, dz)) * 0.45
	return clampf(edges * 0.55 + corner, 0.0, 1.0)

## Water on the four sides of a ground tile (bit order LEFT, RIGHT, UP, DOWN
## as -X, +X, -Z, +Z). Outside the map is the perimeter canal, so it counts.
var _water_sides := 0
var _tile := Vector2i.ZERO
const SIDES: Array[Vector2i] = [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]
const WET_GROUND := Color("#2a4146")
const BANK_STONE := Color("#3b4153")
const FOAM := Color("#5fb9c6")

func _neighbour_water(x: int, z: int, width: int, height: int, tiles: String) -> int:
	var mask := 0
	for bit in SIDES.size():
		var point := Vector2i(x, z) + SIDES[bit]
		var inside := point.x >= 0 and point.x < width and point.y >= 0 and point.y < height
		var index := point.y * width + point.x
		if not inside or (index < tiles.length() and tiles.unicode_at(index) == 50):
			mask |= 1 << bit
	return mask

## Ground meets water with a wet darker band, a stone lip that hides the hard
## vertical cut down to the waterline, and a thin glowing foam line on the
## water. Purely visual: tiles keep their codes and collision.
func _shore(center: Vector3) -> void:
	for bit in SIDES.size():
		if not (_water_sides & (1 << bit)):
			continue
		var side := Vector3(SIDES[bit].x, 0.0, SIDES[bit].y)
		var along := Vector3(1.0, 0.0, 0.0) if side.x == 0.0 else Vector3(0.0, 0.0, 1.0)
		_detail(center + side * 0.42 + Vector3.UP * 0.014, along + Vector3.UP * 0.004 + side.abs() * 0.16, WET_GROUND)
		_detail(center + side * 0.53 + Vector3.DOWN * 0.06, along + Vector3.UP * 0.10 + side.abs() * 0.06, BANK_STONE)
		_box(center + side * 0.61 + Vector3.DOWN * 0.095, along + Vector3.UP * 0.01 + side.abs() * 0.08, FOAM, true)

## Seeded voxel grass clumps on open turf (never near walls or shores, so
## they never poke through walls or the bank). A few carry a flower.
const BLADE := [Color("#4d7656"), Color("#58845c"), Color("#456c50"), Color("#62905f")]
const FLOWER := [Color("#ff79c8"), Color("#ffcf6a"), Color("#8fd8ff")]
const TUFT_CHANCE := 34

func _tufts(center: Vector3) -> void:
	var seed := absi((_tile.x * 73856093) ^ (_tile.y * 19349663)) % 1000003
	if seed % 100 >= TUFT_CHANCE:
		return
	var clump := Vector3(float((seed / 7) % 60) / 100.0 - 0.30, 0.0, float((seed / 13) % 60) / 100.0 - 0.30)
	var blades := 6 + seed % 5
	for i in blades:
		var angle := float(i) / blades * TAU + float(seed % 17)
		var reach := 0.03 + float((seed + i * 5) % 5) * 0.026
		var tall := 0.07 + float((seed + i * 7) % 5) * 0.03 - reach * 0.4
		var at := center + clump + Vector3(cos(angle) * reach, 0.012 + tall * 0.5, sin(angle) * reach)
		_detail(at, Vector3(0.055, tall, 0.055), BLADE[(seed + i) % BLADE.size()])
	if seed % 7 == 0:
		_detail(center + clump + Vector3(0.0, 0.12, 0.0), Vector3(0.045, 0.04, 0.045), FLOWER[seed % FLOWER.size()])

func _ground(center: Vector3, pattern: int, paved: bool) -> void:
	var whole := 0.0
	for step in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		whole += _wall_at(step) * 0.25
	_box(center + Vector3.DOWN * 0.07, Vector3(1, 0.14, 1), TURF[pattern % TURF.size()].darkened(whole * CONTACT_SHADE))
	for row in 2:
		for column in 2:
			var offset := Vector3(column * 0.5 - 0.25, 0.006, row * 0.5 - 0.25)
			var shade := (pattern + row + column * 2) % TURF.size()
			var color: Color = PAVING[shade] if paved else TURF[shade]
			var occlusion := _quarter_occlusion(column * 2 - 1, row * 2 - 1)
			_box(center + offset, Vector3(0.48, 0.012, 0.48), color.darkened(occlusion * CONTACT_SHADE))
	_shore(center)
	_ground_marks(center, paved)
	if not paved and _wall_neighbours == 0 and _water_sides == 0:
		_tufts(center)

func _wall(center: Vector3, pattern: int) -> void:
	_box(center + Vector3.UP * 0.76, Vector3(0.94, 1.52, 0.94), Color("#242d43"))
	for course in 4:
		for side in 2:
			var along := side * 0.5 - 0.25
			var y := course * 0.38 + 0.19
			var color: Color = STONE[(pattern + course + side) % STONE.size()]
			# Grounding: the bottom course sits in the contact shadow.
			if course == 0:
				color = color.darkened(0.22)
			elif course == 1:
				color = color.darkened(0.08)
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
			# Rooftop beacon on every tower; it blinks slowly like an aircraft light.
			_sign(center + Vector3(0.36, tower_height + 0.95, 0), Vector3(0.16, 0.16, 0.16), Color("#ff3d5a"), 1.0)
			# Vertical neon billboard hanging off the tower face toward the arena.
			if pattern % 3 != 2 and tower_height > 4.0:
				var sign_color: Color = [PINK, CYAN, AMBER, Color("#9b6bff")][pattern % 4]
				var board := center + inward * 1.47 + across * (0.95 if pattern % 2 else -0.95)
				var board_height := minf(tower_height * 0.45, 3.2)
				board.y = tower_height * 0.55 - 1.0
				var thin := Vector3(0.05, board_height, 0.34) if side % 2 else Vector3(0.34, board_height, 0.05)
				_box(board - inward * 0.03, thin * Vector3(1.4, 1.06, 1.4), Color("#0e1428"))
				var rail := Vector3(0.05, board_height, 0.06) if side % 2 else Vector3(0.06, board_height, 0.05)
				_sign(board + across * 0.15, rail, sign_color, 0.0)
				_sign(board - across * 0.15, rail, sign_color, 0.0)
				for glyph in int(board_height / 0.42):
					var cell := Vector3(0.05, 0.16, 0.16) if side % 2 else Vector3(0.16, 0.16, 0.05)
					var glyph_point := board + Vector3.UP * (glyph * 0.42 - board_height * 0.5 + 0.3)
					_sign(glyph_point, cell, sign_color.lightened(0.25), 2.0 if (glyph + pattern) % 5 == 0 else 0.0)

# A deeper, darker ring of towers that only shows as silhouettes and sparse
# windows.  It sits well beyond the playable map and casts no shadows.
func _far_skyline(width: int, height: int) -> void:
	var middle := Vector3(width * 0.5, 0, height * 0.5)
	var radius := maxf(width, height) * 0.5 + 15.0
	var count := 36
	for index in count:
		var angle := TAU * index / count + 0.07 * (index % 3)
		var pattern := (index * 37 + 11) % 23
		var spot := middle + Vector3(cos(angle), 0, sin(angle)) * (radius + (pattern % 4) * 2.6)
		var tower_height := 7.0 + pattern * 0.55
		var footprint := 3.0 + (pattern % 3) * 0.8
		_box(spot + Vector3.UP * (tower_height * 0.5 - 1.2), Vector3(footprint, tower_height, footprint), Color("#121b34"))
		var facing := (middle - spot).normalized()
		var lateral := facing.cross(Vector3.UP)
		for floor_index in range(2, int(tower_height * 1.4), 2):
			if (floor_index * 7 + pattern) % 5 > 1:
				continue
			var point := spot + facing * (footprint * 0.5 + 0.02) + lateral * (((floor_index + pattern) % 3) - 1) * 0.8
			point.y = floor_index * 0.7 - 1.0
			_box(point, Vector3(0.36, 0.16, 0.36), CYAN.darkened(0.55) if floor_index % 3 else AMBER.darkened(0.4), true)
		if pattern % 2 == 0:
			_sign(spot + facing * (footprint * 0.5 + 0.05) + Vector3.UP * (tower_height - 2.0), Vector3(footprint * 0.8, 0.12, footprint * 0.8), [PINK, CYAN, Color("#9b6bff")][pattern % 3].darkened(0.2), 0.0)
		_sign(spot + Vector3.UP * (tower_height - 1.05), Vector3(0.22, 0.22, 0.22), Color("#ff3d5a"), 1.0)

func _sign(center: Vector3, size: Vector3, color: Color, mode: float) -> void:
	_signs.append(Transform3D(Basis.from_scale(size), center))
	_sign_colors.append(color)
	_sign_modes.append(mode)

func _flush_signs(label: String) -> void:
	if _signs.is_empty():
		return
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE
	mesh.material = _sign_material
	var instances := MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.use_colors = true
	instances.use_custom_data = true
	instances.mesh = mesh
	instances.instance_count = _signs.size()
	var unit_bounds := AABB(-Vector3.ONE * 0.5, Vector3.ONE)
	var bounds := _signs[0] * unit_bounds
	for index in _signs.size():
		bounds = bounds.merge(_signs[index] * unit_bounds)
		instances.set_instance_transform(index, _signs[index])
		instances.set_instance_color(index, _sign_colors[index])
		instances.set_instance_custom_data(index, Color(_sign_modes[index], 0, 0, 0))
	instances.custom_aabb = bounds
	var batch := MultiMeshInstance3D.new()
	batch.name = label
	batch.multimesh = instances
	batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(batch)
	_signs.clear()
	_sign_colors.clear()
	_sign_modes.clear()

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

func _detail(center: Vector3, size: Vector3, color: Color) -> void:
	_details.append(Transform3D(Basis.from_scale(size), center))
	_detail_colors.append(color)

## Ground marks: pixel-art decals from GroundDecals' generated atlas, placed by
## rule rather than per-tile noise. Cracks and rubble gather at wall feet,
## puddles and moss at the waterline, centre-line dashes and drain covers on
## the streets, and a sparse scatter (cracks, petals, moss, burns) elsewhere.
## Flat lit quads, so they work in Forward+ and the Compatibility fallback.
const GroundDecals := preload("res://presentation/ground_decals.gd")
const MARK_HEIGHT := 0.019
var _marks: Array[Transform3D] = []
var _mark_data: Array[Color] = []
var _mark_material: ShaderMaterial
## Every placed mark as [kind, world position], for checks and tools (the
## GPU-side MultiMesh cannot be read back on a headless renderer).
var mark_log: Array = []

func _tile_roll(salt: int) -> int:
	var h := (_tile.x * 73856093) ^ (_tile.y * 19349663) ^ (salt * 83492791)
	h = (h ^ (h >> 13)) * 1274126177
	return absi(h ^ (h >> 16)) % 100

func _mark(center: Vector3, kind: int, quarter_turns: int, size := 1.0, offset := Vector3.ZERO) -> void:
	var basis := Basis(Vector3.UP, quarter_turns * PI * 0.5).scaled(Vector3(size, 1.0, size))
	_marks.append(Transform3D(basis, center + offset + Vector3.UP * MARK_HEIGHT))
	var cell := GroundDecals.cell_of(kind)
	_mark_data.append(Color(cell.x, cell.y, 1.0 if kind in GroundDecals.GLOSSY else 0.0, 0.0))
	mark_log.append([kind, center + offset])

func _ground_marks(center: Vector3, paved: bool) -> void:
	var turn := _tile_roll(1) % 4
	var vertical_street := _tile.x % 16 in [7, 8]
	var horizontal_street := _tile.y % 16 in [7, 8]
	if paved:
		# Dashed centre line on the seam between the two street lanes; none
		# inside junctions.
		if vertical_street and not horizontal_street and _tile.x % 16 == 7 and _tile.y % 2 == 0:
			_mark(center, GroundDecals.Kind.LANE_DASH, 1, 0.9, Vector3(0.5, 0, 0))
		elif horizontal_street and not vertical_street and _tile.y % 16 == 7 and _tile.x % 2 == 0:
			_mark(center, GroundDecals.Kind.LANE_DASH, 0, 0.9, Vector3(0, 0, 0.5))
		var roll := _tile_roll(2)
		if roll < 3 and not (vertical_street and horizontal_street):
			_mark(center, GroundDecals.Kind.DRAIN, 0, 0.62)
		elif roll < 9:
			_mark(center, GroundDecals.Kind.CRACK_A + _tile_roll(3) % 3, turn)
		elif roll < 13:
			_mark(center, GroundDecals.Kind.PUDDLE_A + _tile_roll(3) % 2, turn, 0.95)
		elif roll < 15:
			_mark(center, GroundDecals.Kind.SCORCH, turn, 0.9)
		return
	var roll := _tile_roll(4)
	if _wall_neighbours != 0:
		if roll < 26:
			_mark(center, GroundDecals.Kind.CRACK_A + _tile_roll(5) % 3, turn)
		elif roll < 44:
			_mark(center, GroundDecals.Kind.DEBRIS_A + _tile_roll(5) % 2, turn, 0.85)
	elif _water_sides != 0:
		if roll < 12:
			_mark(center, GroundDecals.Kind.PUDDLE_A + _tile_roll(5) % 2, turn, 0.9)
		elif roll < 30:
			_mark(center, GroundDecals.Kind.MOSS, turn, 0.95)
	else:
		if roll < 4:
			_mark(center, GroundDecals.Kind.CRACK_A + _tile_roll(5) % 3, turn)
		elif roll < 7:
			_mark(center, GroundDecals.Kind.DEBRIS_A + _tile_roll(5) % 2, turn, 0.8)
		elif roll < 10:
			_mark(center, GroundDecals.Kind.PETALS, turn, 0.9)
		elif roll < 14:
			_mark(center, GroundDecals.Kind.MOSS, turn, 0.85)
		elif roll < 15:
			_mark(center, GroundDecals.Kind.SCORCH, turn, 0.9)

func _flush_marks(label: String) -> void:
	if _marks.is_empty():
		return
	if _mark_material == null:
		_mark_material = ShaderMaterial.new()
		_mark_material.shader = preload("res://presentation/ground_decal.gdshader")
		_mark_material.set_shader_parameter("atlas", GroundDecals.atlas())
		_mark_material.set_shader_parameter("cells", float(GroundDecals.CELLS))
		_mark_material.set_shader_parameter("cell_pixels", float(GroundDecals.CELL))
	var quad := PlaneMesh.new()
	quad.size = Vector2.ONE
	quad.material = _mark_material
	var instances := MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.use_custom_data = true
	instances.mesh = quad
	instances.instance_count = _marks.size()
	for index in _marks.size():
		instances.set_instance_transform(index, _marks[index])
		instances.set_instance_custom_data(index, _mark_data[index])
	var batch := MultiMeshInstance3D.new()
	batch.name = label
	batch.multimesh = instances
	batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(batch)
	_marks.clear()
	_mark_data.clear()
