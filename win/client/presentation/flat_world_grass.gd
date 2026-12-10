extends RefCounted

## Blade clumps from the Blender forest, stood on this map's own height.
##
## A warped value-noise field splits the land into three kinds of region.
## Most of it (the low and middle of the noise) grows nothing. A smaller
## band grows a single clump in the occasional 8 m patch. Only the high
## peaks grow a meadow: one clump per ~1.15 m cell, put anywhere inside
## that cell rather than on its centre, and thinned toward the edge of the
## peak so the patch feathers out. That is the same idea as the Blender
## scatter (random inside the cell, mixed clump and scale) limited to a
## few areas instead of the whole map.
##
## Buildings, relief and water are wall or water in the tile grid. Anything
## within 2 m of a wall tile is skipped, so blades do not stand inside a
## building. A clump is scaled down to shoe height on the 1.67 m character.

## Tallest exported blade, metres. World height stays at or under a shoe.
const CLUMP_HEIGHT := 0.383
const SHOE_HEIGHT := 0.12
const FINE := 1.15
const PATCH := 8.0
const BARE := 0.68
const DENSE := 0.80
const WALL := 1
const RANGE := 80.0
const SUB := 32
const KIT := "res://presentation/forest/grass_kit.glb"
const S_NATURAL := 0
const S_PARK := 3
const S_DIRT := 4
const S_FOREST := 8

var tiles: BakedWorldTiles
var surface := PackedByteArray()
var roads := PackedByteArray()
var span := 0
var _ground: Callable
var _meshes: Array = []


func _init(world: BakedWorldTiles, surface_bytes: PackedByteArray, road_bytes: PackedByteArray, blocks: int, ground: Callable) -> void:
	tiles = world
	surface = surface_bytes
	roads = road_bytes
	span = blocks
	_ground = ground
	_meshes = _load_meshes()


## This chunk's grass, or null when it has none.
func build(key: Vector2i, chunk: int) -> Node3D:
	if surface.is_empty() or _meshes.is_empty():
		return null
	var ox := key.x * chunk
	var oy := key.y * chunk
	var groups := {}
	var px0 := int(floor(float(ox) / PATCH))
	var px1 := int(floor(float(ox + chunk - 1) / PATCH))
	var py0 := int(floor(float(oy) / PATCH))
	var py1 := int(floor(float(oy + chunk - 1) / PATCH))
	for py in range(py0, py1 + 1):
		for px in range(px0, px1 + 1):
			var probe := _region((float(px) + 0.5) * PATCH, (float(py) + 0.5) * PATCH)
			if probe < BARE - 0.08:
				continue
			if probe < DENSE + 0.06:
				_place_sparse(px, py, ox, oy, chunk, groups)
			if probe > DENSE - 0.08:
				_place_dense(px, py, ox, oy, chunk, groups)
	if groups.is_empty():
		return null
	var holder := Node3D.new()
	holder.name = "Grass_%d_%d" % [key.x, key.y]
	for slot: Vector3i in groups:
		var list: Array = groups[slot]
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.mesh = _meshes[slot.z]
		multimesh.instance_count = list.size()
		for k in list.size():
			multimesh.set_instance_transform(k, list[k])
		var node := MultiMeshInstance3D.new()
		node.multimesh = multimesh
		node.position = Vector3((slot.x + 0.5) * SUB, 0.0, (slot.y + 0.5) * SUB)
		node.visibility_range_end = RANGE
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(node)
	return holder


func _place_sparse(px: int, py: int, ox: int, oy: int, chunk: int, groups: Dictionary) -> void:
	var h := _hash(px, py, 2)
	if h % 4 != 0:
		return
	var x := (float(px) + float(h & 1023) / 1023.0) * PATCH
	var y := (float(py) + float((h >> 10) & 1023) / 1023.0) * PATCH
	var n := _region(x, y)
	if n < BARE or n >= DENSE:
		return
	_add(x, y, h, ox, oy, chunk, groups)


func _place_dense(px: int, py: int, ox: int, oy: int, chunk: int, groups: Dictionary) -> void:
	var x0 := float(px) * PATCH
	var y0 := float(py) * PATCH
	var ix0 := int(floor(x0 / FINE))
	var ix1 := int(floor((x0 + PATCH - 0.001) / FINE))
	var iy0 := int(floor(y0 / FINE))
	var iy1 := int(floor((y0 + PATCH - 0.001) / FINE))
	for iy in range(iy0, iy1 + 1):
		for ix in range(ix0, ix1 + 1):
			var h := _hash(ix, iy, 1)
			var x := (float(ix) + float(h & 1023) / 1023.0) * FINE
			var y := (float(iy) + float((h >> 10) & 1023) / 1023.0) * FINE
			if x < x0 or x >= x0 + PATCH or y < y0 or y >= y0 + PATCH:
				continue
			var n := _region(x, y)
			if n < DENSE:
				continue
			var keep := 0.45 + 0.5 * clampf((n - DENSE) / (1.0 - DENSE), 0.0, 1.0)
			if float((h >> 20) & 1023) / 1023.0 > keep:
				continue
			_add(x, y, h, ox, oy, chunk, groups)


func _add(x: float, y: float, h: int, ox: int, oy: int, chunk: int, groups: Dictionary) -> void:
	if x < float(ox) or x >= float(ox + chunk) or y < float(oy) or y >= float(oy + chunk):
		return
	var limit := float(span * 2)
	if x < 2.0 or y < 2.0 or x >= limit - 2.0 or y >= limit - 2.0:
		return
	if not _open(x, y):
		return
	var kind := int((h >> 17) % _meshes.size())
	var unit := float((h >> 7) & 1023) / 1023.0
	var blade := (0.05 + (SHOE_HEIGHT - 0.05) * unit) / CLUMP_HEIGHT
	var basis := Basis(Vector3.UP, float(h % 628) * 0.01).scaled(Vector3.ONE * blade)
	var height := float(_ground.call(x, y))
	var centre := Vector3((floorf(x / SUB) + 0.5) * SUB, 0.0, (floorf(y / SUB) + 0.5) * SUB)
	var slot := Vector3i(int(floor(x / SUB)), int(floor(y / SUB)), kind)
	if not groups.has(slot):
		groups[slot] = []
	(groups[slot] as Array).append(Transform3D(basis, Vector3(x, height, y) - centre))


## Ground that can hold grass: not a road, not pavement or plaza, and not
## within 2 m of a wall tile (building or relief).
func _open(x: float, y: float) -> bool:
	var tx := int(floor(x))
	var ty := int(floor(y))
	if tiles.code(tx, ty) != 0:
		return false
	for oy in range(-2, 3):
		for ox in range(-2, 3):
			if tiles.code(tx + ox, ty + oy) == WALL:
				return false
	var block := (ty >> 1) * span + (tx >> 1)
	if block < 0 or block >= surface.size() or block >= roads.size() or roads[block] > 12:
		return false
	var cls := int(surface[block])
	return cls == S_NATURAL or cls == S_PARK or cls == S_DIRT or cls == S_FOREST


## 0..1 field. Warping the sample point keeps the patches from coming out as squares.
func _region(x: float, y: float) -> float:
	var wx := x + (_value(x, y, 40.0, 3) - 0.5) * 24.0
	var wy := y + (_value(x, y, 40.0, 5) - 0.5) * 24.0
	return clampf(_value(wx, wy, 64.0, 11) * 0.75 + _value(wx, wy, 26.0, 29) * 0.25, 0.0, 1.0)


func _value(x: float, y: float, scale: float, salt: int) -> float:
	var cx := int(floor(x / scale))
	var cy := int(floor(y / scale))
	var fx := x / scale - float(cx)
	var fy := y / scale - float(cy)
	fx = fx * fx * (3.0 - 2.0 * fx)
	fy = fy * fy * (3.0 - 2.0 * fy)
	var a := float(_hash(cx, cy, salt) & 1023) / 1023.0
	var b := float(_hash(cx + 1, cy, salt) & 1023) / 1023.0
	var c := float(_hash(cx, cy + 1, salt) & 1023) / 1023.0
	var d := float(_hash(cx + 1, cy + 1, salt) & 1023) / 1023.0
	return lerpf(lerpf(a, b, fx), lerpf(c, d, fx), fy)


func _load_meshes() -> Array:
	var out: Array = []
	if not ResourceLoader.exists(KIT):
		return out
	var scene := load(KIT) as PackedScene
	if scene == null:
		return out
	var root := scene.instantiate()
	var found: Array = []
	_collect(root, found)
	found.sort_custom(func(a: MeshInstance3D, b: MeshInstance3D) -> bool: return a.name < b.name)
	for item: MeshInstance3D in found:
		var mesh := item.mesh
		if mesh == null:
			continue
		for surface_i in mesh.get_surface_count():
			var material := mesh.surface_get_material(surface_i)
			if material is BaseMaterial3D:
				(material as BaseMaterial3D).vertex_color_use_as_albedo = true
		out.append(mesh)
	root.free()
	return out


func _collect(node: Node, found: Array) -> void:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		found.append(node)
	for child in node.get_children():
		_collect(child, found)


static func _hash(ix: int, iy: int, salt: int) -> int:
	var h := (ix * 73856093) ^ (iy * 19349663) ^ (salt * 83492791) ^ 0x27d4eb2f
	h = (h ^ (h >> 13)) * 1274126177
	return absi(h ^ (h >> 16)) & 0x3FFFFFFF
