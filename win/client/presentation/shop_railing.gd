extends RefCounted
## Neon-voxel railing around a shop footprint (presentation only).
##
## Replaces the per-tile Kenney wall model, which had a single orientation and
## turned edge-on (a "ladder") along the shop's east and west sides. The rail
## runs along the centre line of the rim tiles, breaks at each door, and uses
## the market plaza palette: violet stone plinth, indigo posts and rails,
## cyan light strips, amber lamps on corner and gate posts.
## Collision is unchanged: the caller still records the same wall height per
## rim tile; this only draws it.

const STONE := Color("#5b5978")
const STONE_LIGHT := Color("#77728e")
const FRAME := Color("#343d62")
const BAR := Color("#4a4c74")
const CYAN := Color("#51caff")
const AMBER := Color("#ffd16b")

const PLINTH_HEIGHT := 0.38
const PLINTH_DEPTH := 0.46
const POST := 0.26
const POST_SPACING := 2.0
const BAR_SPACING := 0.25
const BAR_SIZE := 0.07

var _tools := {}

## origin: shop top-left tile; doors: {Vector2i: true}; height: the wall height
## used for collision (the rail's top sits there).
func build(origin: Vector2i, w: int, h: int, doors: Dictionary, height: float) -> Node3D:
	var railing := self
	var node := Node3D.new()
	node.name = "ShopRailing"
	# Each side as (tiles along it, function tile index -> world centre line).
	var sides := [
		{"n": w, "tile": func(i: int) -> Vector2i: return Vector2i(origin.x + i, origin.y), "axis": Vector3(1, 0, 0), "at": Vector3(origin.x, 0, origin.y + 0.5)},
		{"n": w, "tile": func(i: int) -> Vector2i: return Vector2i(origin.x + i, origin.y + h - 1), "axis": Vector3(1, 0, 0), "at": Vector3(origin.x, 0, origin.y + h - 0.5)},
		{"n": h, "tile": func(i: int) -> Vector2i: return Vector2i(origin.x, origin.y + i), "axis": Vector3(0, 0, 1), "at": Vector3(origin.x + 0.5, 0, origin.y)},
		{"n": h, "tile": func(i: int) -> Vector2i: return Vector2i(origin.x + w - 1, origin.y + i), "axis": Vector3(0, 0, 1), "at": Vector3(origin.x + w - 0.5, 0, origin.y)},
	]
	for side in sides:
		var n: int = side.n
		var start := -1
		for i in n + 1:
			var open: bool = i == n or doors.has((side.tile as Callable).call(i))
			if not open and start < 0:
				start = i
			elif open and start >= 0:
				# Corner tiles end at their centre (the perpendicular side meets
				# there); tiles next to a door end at the doorway's edge.
				var from := float(start) + (0.5 if start == 0 else 0.0)
				var to := float(i) - (0.5 if i == n else 0.0)
				railing._run(side.at, side.axis, from, to, start == 0, i == n, height)
				start = -1
	# Door thresholds: a dark sill with a cyan strip, flush with the floor.
	for door in doors:
		var tile: Vector2i = door
		var across := tile.y == origin.y or tile.y == origin.y + h - 1
		var size := Vector3(1.0, 0.06, 0.5) if across else Vector3(0.5, 0.06, 1.0)
		var strip := Vector3(0.9, 0.02, 0.06) if across else Vector3(0.06, 0.02, 0.9)
		var at := Vector3(tile.x + 0.5, 0.03, tile.y + 0.5)
		railing._box(at, size, FRAME)
		railing._box(at + Vector3.UP * 0.04, strip, CYAN)
	# One mesh per colour: a 22 x 22 shop is a handful of draw calls.
	for color in railing._tools:
		var mesh := MeshInstance3D.new()
		mesh.mesh = (railing._tools[color] as SurfaceTool).commit()
		var material := StandardMaterial3D.new()
		material.albedo_color = color
		if color == CYAN or color == AMBER:
			material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		else:
			material.roughness = 0.85
		mesh.material_override = material
		node.add_child(mesh)
	return node

## One straight stretch from `from` to `to` metres along `axis` from `at`.
func _run(at: Vector3, axis: Vector3, from: float, to: float, corner_start: bool, corner_end: bool, height: float) -> void:
	var length := to - from
	if length <= 0.01:
		return
	var across := Vector3(axis.z, 0, axis.x)
	var mid := at + axis * (from + to) * 0.5
	var top := height - 0.09
	# Plinth with a capstone and a cyan strip on both faces.
	_box(mid + Vector3.UP * PLINTH_HEIGHT * 0.5, _along(axis, length, PLINTH_HEIGHT, PLINTH_DEPTH), STONE)
	_box(mid + Vector3.UP * (PLINTH_HEIGHT + 0.03), _along(axis, length, 0.06, PLINTH_DEPTH + 0.06), STONE_LIGHT)
	for face in [-1.0, 1.0]:
		_box(mid + Vector3.UP * (PLINTH_HEIGHT - 0.09) + across * face * (PLINTH_DEPTH * 0.5 + 0.005), _along(axis, length, 0.045, 0.02), CYAN)
	# Rails: a heavy top rail with a light strip under it, a thin mid rail.
	_box(mid + Vector3.UP * top, _along(axis, length, 0.18, 0.24), FRAME)
	for face in [-1.0, 1.0]:
		_box(mid + Vector3.UP * (top - 0.12) + across * face * 0.1, _along(axis, length, 0.035, 0.02), CYAN)
	_box(mid + Vector3.UP * (PLINTH_HEIGHT + (top - PLINTH_HEIGHT) * 0.45), _along(axis, length, 0.08, 0.12), FRAME)
	# Posts spaced evenly, about every POST_SPACING metres, end posts included.
	var spans := maxi(1, roundi(length / POST_SPACING))
	var posts: Array[float] = []
	for k in spans + 1:
		posts.append(from + length * k / spans)
	for k in posts.size():
		var p := at + axis * posts[k]
		var end := k == 0 or k == posts.size() - 1
		var gate := (k == 0 and not corner_start) or (k == posts.size() - 1 and not corner_end)
		var post_height := height + (0.25 if gate else 0.0)
		var size := POST + (0.08 if end else 0.0)
		_box(p + Vector3.UP * post_height * 0.5, Vector3(size, post_height, size), FRAME)
		_box(p + Vector3.UP * (post_height + 0.05), Vector3(size + 0.08, 0.1, size + 0.08), STONE_LIGHT)
		if end:
			# Corner and gate posts carry an amber lamp on top.
			_box(p + Vector3.UP * (post_height + 0.19), Vector3(0.2, 0.18, 0.2), AMBER)
	# Vertical bars between the posts.
	var bar_height := top - 0.09 - (PLINTH_HEIGHT + 0.06)
	var bar_y := PLINTH_HEIGHT + 0.06 + bar_height * 0.5
	for k in posts.size() - 1:
		var a := posts[k] + POST * 0.5
		var b := posts[k + 1] - POST * 0.5
		var count := maxi(1, floori((b - a) / BAR_SPACING))
		for j in count:
			var u := a + (b - a) * (j + 0.5) / count
			_box(at + axis * u + Vector3.UP * bar_y, Vector3(BAR_SIZE, bar_height, BAR_SIZE), BAR)

static func _along(axis: Vector3, length: float, height: float, depth: float) -> Vector3:
	return Vector3(length, height, depth) if axis.x != 0.0 else Vector3(depth, height, length)

func _box(center: Vector3, size: Vector3, color: Color) -> void:
	if not _tools.has(color):
		var fresh := SurfaceTool.new()
		fresh.begin(Mesh.PRIMITIVE_TRIANGLES)
		_tools[color] = fresh
	var tool := _tools[color] as SurfaceTool
	var half := size * 0.5
	for axis in 3:
		for sign in [-1.0, 1.0]:
			var normal := Vector3.ZERO
			normal[axis] = sign
			var u := Vector3.ZERO
			var v := Vector3.ZERO
			u[(axis + 1) % 3] = 1.0
			v[(axis + 2) % 3] = 1.0
			if sign < 0.0:
				var swap := u
				u = v
				v = swap
			var c := center + normal * half
			var du := u * half
			var dv := v * half
			var corners := [c - du - dv, c + du - dv, c + du + dv, c - du + dv]
			tool.set_normal(normal)
			# Clockwise seen from outside (Godot's front face).
			for index in [0, 2, 1, 0, 3, 2]:
				tool.add_vertex(corners[index])
