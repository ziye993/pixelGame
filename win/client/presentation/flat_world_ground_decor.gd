extends RefCounted

## Walk-through dressing on the flat world's open ground (docs/37): grass
## tufts, flower heads (some softly glowing at night), pebbles and crop rows.
## Placed deterministically per terrain chunk from a hash, only on ground
## tiles away from roads and pavement, and built only for the nearest
## chunks. Nothing here exists in the tile grid. Presentation only.

enum {TUFT, HEAD, GLOW_HEAD, PEBBLE, CROP}

const CELL := 2
const RANGE := 190.0
const S_NATURAL := 0
const S_PARK := 3
const S_DIRT := 4
const S_FIELD := 5
const S_SAND := 6
const S_ROCKY := 7
const S_FOREST := 8
const FLOWERS := [Color("#ff8fc8"), Color("#ffe27a"), Color("#f4f4ff"), Color("#b79bff")]
const GLOWS := [Color("#7af4ff"), Color("#ff7ad9"), Color("#b8ff7a")]

var tiles: BakedWorldTiles
var surface := PackedByteArray()
var roads := PackedByteArray()
var span := 0
var _meshes := []
## Walkable ground height, Callable(x, y) -> float.
var _ground: Callable

func _init(world: BakedWorldTiles, surface_bytes: PackedByteArray, road_bytes: PackedByteArray, blocks: int, ground: Callable) -> void:
	tiles = world
	_ground = ground
	surface = surface_bytes
	roads = road_bytes
	span = blocks
	_meshes = [_tuft(0.45, 5), _head(false), _head(true), _pebble(), _tuft(0.85, 4)]

## A node holding this chunk's dressing, positioned at the chunk centre.
func build(key: Vector2i, chunk: int) -> Node3D:
	var holder := Node3D.new()
	holder.name = "Dressing_%d_%d" % [key.x, key.y]
	if surface.is_empty():
		return holder
	var ox := key.x * chunk
	var oy := key.y * chunk
	var centre := Vector3(ox + chunk * 0.5, 0.0, oy + chunk * 0.5)
	holder.position = centre
	var lists := [[], [], [], [], []]
	var cells := chunk / CELL
	for gy in cells:
		for gx in cells:
			var x0 := ox + gx * CELL
			var y0 := oy + gy * CELL
			var h := _hash(x0, y0)
			var x := x0 + float(h & 1023) / 1024.0 * CELL
			var y := y0 + float((h >> 10) & 1023) / 1024.0 * CELL
			var tx := int(x)
			var ty := int(y)
			if tiles.code(tx, ty) != 0:
				continue
			var block := (ty >> 1) * span + (tx >> 1)
			if block < 0 or block >= surface.size() or roads[block] > 12:
				continue
			var cls := surface[block]
			var roll := float((h >> 20) & 1023) / 1024.0
			var meadow := _meadow(x, y)
			var at := Vector3(x, 0.0, y) - centre
			var yaw := float(h % 628) * 0.01
			match cls:
				S_NATURAL:
					# The ground itself is the Blender grass carpet. Flowers and
					# pebbles stay sparse on top of it.
					var bloom := float((h >> 5) & 1023) / 1024.0
					if bloom < 0.004 + 0.008 * meadow:
						lists[GLOW_HEAD].append([at + Vector3(0, 0.22, 0), yaw, 1.0, GLOWS[h % GLOWS.size()]])
					elif bloom < 0.012 + 0.03 * meadow:
						lists[HEAD].append([at + Vector3(0, 0.22, 0), yaw, 1.0, FLOWERS[h % FLOWERS.size()]])
					elif roll > 0.992:
						lists[PEBBLE].append([at, yaw, 0.6 + roll, Color("#77737d")])
				S_PARK:
					if roll < 0.06:
						lists[HEAD].append([at + Vector3(0, 0.22, 0), yaw, 1.1, FLOWERS[h % FLOWERS.size()]])
				S_FIELD:
					var row := fposmod(x, 2.2)
					if row < 1.1 and roll < 0.85:
						lists[CROP].append([Vector3(x - row + 0.55, 0.0, y) - centre, yaw, 0.8 + 0.4 * roll, Color("#9aa44a").lerp(Color("#c8b25a"), roll)])
				S_SAND:
					if roll < 0.05:
						lists[PEBBLE].append([at, yaw, 0.4 + roll, Color("#cfc3a6")])
				S_FOREST:
					var bloom := float((h >> 5) & 1023) / 1024.0
					if bloom < 0.012:
						lists[GLOW_HEAD].append([at + Vector3(0, 0.24, 0), yaw, 1.05, GLOWS[h % GLOWS.size()]])
					elif bloom < 0.04:
						lists[HEAD].append([at + Vector3(0, 0.24, 0), yaw, 1.05, FLOWERS[h % FLOWERS.size()]])
					elif roll > 0.985:
						lists[PEBBLE].append([at, yaw, 0.5 + roll, Color("#8a8078")])
				S_DIRT, S_ROCKY:
					if roll < 0.12:
						lists[PEBBLE].append([at, yaw, 0.6 + 1.2 * roll, Color("#6e6a72")])
					elif roll < 0.2:
						lists[TUFT].append([at, yaw, 0.6, Color("#7d7a48")])
	for kind in lists.size():
		var list: Array = lists[kind]
		if list.is_empty():
			continue
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.use_colors = true
		multimesh.mesh = _meshes[kind]
		multimesh.instance_count = list.size()
		for k in list.size():
			var row: Array = list[k]
			var basis := Basis(Vector3.UP, row[1]).scaled(Vector3.ONE * float(row[2]))
			var at: Vector3 = row[0]
			at.y += float(_ground.call(centre.x + at.x, centre.z + at.z))
			multimesh.set_instance_transform(k, Transform3D(basis, at))
			multimesh.set_instance_color(k, row[3])
		var node := MultiMeshInstance3D.new()
		node.multimesh = multimesh
		node.visibility_range_end = RANGE
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(node)
	return holder

static func _hash(x: int, y: int) -> int:
	var h := (x * 73856093) ^ (y * 19349663) ^ 0x5bd1e995
	h = (h ^ (h >> 13)) * 1274126177
	return absi(h ^ (h >> 16)) & 0x3FFFFFFF

## Slow 0..1 field: meadow patches are lusher and flowered.
static func _meadow(x: float, y: float) -> float:
	var cx := floori(x / 48.0)
	var cy := floori(y / 48.0)
	var fx := x / 48.0 - cx
	var fy := y / 48.0 - cy
	var a := float(_hash(cx, cy) & 1023) / 1023.0
	var b := float(_hash(cx + 1, cy) & 1023) / 1023.0
	var c := float(_hash(cx, cy + 1) & 1023) / 1023.0
	var d := float(_hash(cx + 1, cy + 1) & 1023) / 1023.0
	return lerpf(lerpf(a, b, fx), lerpf(c, d, fx), fy)

func _material(glow: float) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = preload("res://presentation/flat_world_decor.gdshader")
	material.set_shader_parameter("glow", glow)
	return material

## Blades fanned round the origin, darker at the root.
func _tuft(height: float, blades: int) -> Mesh:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	for k in blades:
		var angle := TAU * k / blades + 0.4 * k
		var lean := Vector3(cos(angle), 0, sin(angle))
		var side := Vector3(-lean.z, 0, lean.x) * 0.05
		var tip := lean * 0.16 + Vector3(0, height * (0.75 + 0.25 * ((k * 7) % 3) / 2.0), 0)
		for p in [-side, side, tip]:
			v.append(p + lean * 0.04)
			n.append(Vector3(0, 0.6, 0) + lean * 0.4)
		c.append_array([Color(0.55, 0.55, 0.55), Color(0.55, 0.55, 0.55), Color.WHITE])
	return _mesh(v, n, c, _material(0.0))

func _head(glowing: bool) -> Mesh:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var r := 0.07
	var petals := [Vector3(r, 0, 0), Vector3(0, 0, r), Vector3(-r, 0, 0), Vector3(0, 0, -r)]
	for k in 4:
		for p in [Vector3(0, 0.03, 0), petals[k], petals[(k + 1) % 4]]:
			v.append(p)
			n.append(Vector3.UP)
			c.append(Color.WHITE)
	return _mesh(v, n, c, _material(2.2 if glowing else 0.25))

func _pebble() -> Mesh:
	var sphere := SphereMesh.new()
	sphere.radius = 0.16
	sphere.height = 0.14
	sphere.radial_segments = 5
	sphere.rings = 2
	var arrays := sphere.get_mesh_arrays()
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors := PackedColorArray()
	for k in vertices.size():
		vertices[k].y += 0.03
		colors.append(Color.WHITE)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, _material(0.0))
	return mesh

func _mesh(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, material: Material) -> Mesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_NORMAL] = n
	arrays[Mesh.ARRAY_COLOR] = c
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, material)
	return mesh
