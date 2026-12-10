extends Node3D

## Spherical moon presentation and client collision (P1 spike, design doc §4.8–4.9).
##
## - Every chunk (32 x 32 cells of one cube face) always has an LOD2 mesh, so the
##   whole planet draws from orbit; LOD1/LOD0 are meshed from the baked heights
##   on demand around the camera, within a per-frame time budget.
## - Horizon culling hides chunks wholly behind the planet's limb; Godot's own
##   frustum culling handles the rest.
## - Collision (ConcavePolygonShape3D from LOD0) exists only around the walker.
## - Meshing is a pure decode of baked data. No noise runs here.

const Geo := preload("res://moon/moon_geometry.gd")
const MoonData := preload("res://moon/moon_data.gd")

const LOD_STEPS: Array[int] = [1, 2, 4]
const LOD0_DISTANCE := 320.0
const LOD1_DISTANCE := 900.0
const VEGETATION_DISTANCE := 420.0
const COLLISION_RADIUS := 90.0
const SKIRT_DEPTH := 10.0
const STEEP_COS := 0.78
const BUILD_BUDGET_USEC := 6000
const WATER_STEP := 8

const BIOME_COLORS: Array[Color] = [
	Color("#5f8f8a"), # seabed
	Color("#e3cf94"), # sand
	Color("#86bf5c"), # grass
	Color("#5a9a4a"), # forest floor
	Color("#a39582"), # rock highland
	Color("#e8e4da"), # peak / pale regolith
	Color("#d2bf93"), # site plaza (buildable flat)
]
const CLIFF_COLOR := Color("#b58f6a")
const CLIFF_DARK := Color("#8e6c52")

class Chunk:
	var face := 0
	var cx := 0
	var cy := 0
	var centre := Vector3.ZERO
	var angular_radius := 0.0
	var top := 0.0
	var mid := 0.0
	var node: MeshInstance3D
	var meshes: Array = [null, null, null]
	var lod := -1
	var collision_faces := PackedVector3Array()
	var body: StaticBody3D
	var vegetation: Node3D
	var visible_now := true

var data := MoonData.new()
var chunks: Array[Chunk] = []
var stats := {"visible": 0, "lod0": 0, "lod1": 0, "lod2": 0, "collision": 0, "vegetation": 0, "queued": 0}
var vegetation_enabled := true
var _terrain_material := StandardMaterial3D.new()
var _water_material := StandardMaterial3D.new()
var _veg_material := StandardMaterial3D.new()
var _veg_meshes: Array[ArrayMesh] = []
var _queue: Array = []

func _init() -> void:
	_terrain_material.vertex_color_use_as_albedo = true
	_terrain_material.vertex_color_is_srgb = true
	_terrain_material.roughness = 1.0
	_terrain_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_water_material.albedo_color = Color("#3fb4c8")
	_water_material.roughness = 0.25
	_water_material.metallic_specular = 0.6
	_veg_material.vertex_color_use_as_albedo = true
	_veg_material.vertex_color_is_srgb = true
	_veg_material.roughness = 1.0
	_veg_material.cull_mode = BaseMaterial3D.CULL_DISABLED

## Loads the baked data and builds the always-present LOD2 shell and water.
func setup(verify := true) -> bool:
	if not data.load_baked(verify):
		push_error("moon: " + ", ".join(data.problems))
		return false
	var per_edge := data.chunks_per_edge()
	for face in 6:
		for cy in per_edge:
			for cx in per_edge:
				chunks.append(_make_chunk(face, cx, cy))
	_build_water()
	_veg_meshes = [_pine_mesh(), _round_tree_mesh(), _rock_mesh()]
	return true

func chunk_at(face: int, cx: int, cy: int) -> Chunk:
	var per_edge := data.chunks_per_edge()
	return chunks[(face * per_edge + cy) * per_edge + cx]

# ------------------------------------------------------------------ streaming

## Picks LOD and visibility for every chunk from the camera position, then
## meshes queued chunks within the time budget. Call once per frame.
func update(camera_position: Vector3, budget_usec := BUILD_BUDGET_USEC) -> void:
	var occluder := data.radius + data.sea_level
	var cam_distance := camera_position.length()
	var cam_dir := camera_position / maxf(cam_distance, 0.001)
	var cam_horizon := acos(clampf(occluder / cam_distance, -1.0, 1.0)) if cam_distance > occluder else PI
	_queue.clear()
	for key in stats:
		stats[key] = 0
	for chunk in chunks:
		var angle := acos(clampf(cam_dir.dot(chunk.centre), -1.0, 1.0))
		var top_horizon := acos(clampf(occluder / (data.radius + chunk.top), -1.0, 1.0))
		var seen := angle - chunk.angular_radius <= cam_horizon + top_horizon
		var distance := maxf(0.0, camera_position.distance_to(chunk.centre * (data.radius + chunk.mid)) - chunk.angular_radius * data.radius)
		var wanted := 0 if distance < LOD0_DISTANCE else (1 if distance < LOD1_DISTANCE else 2)
		chunk.visible_now = seen
		chunk.node.visible = seen
		if seen:
			stats.visible += 1
			if chunk.meshes[wanted] == null:
				_queue.append([distance, chunk, wanted])
			_show_best(chunk, wanted)
			stats["lod%d" % chunk.lod] += 1
		var want_vegetation := seen and vegetation_enabled and distance < VEGETATION_DISTANCE
		if want_vegetation and chunk.vegetation == null and chunk.meshes[0] != null:
			_build_vegetation(chunk)
		if chunk.vegetation != null:
			chunk.vegetation.visible = want_vegetation
			if want_vegetation:
				stats.vegetation += 1
		if chunk.body != null:
			stats.collision += 1
	_queue.sort_custom(func(a, b): return a[0] < b[0])
	stats.queued = _queue.size()
	var started := Time.get_ticks_usec()
	var built := 0
	for job in _queue:
		if Time.get_ticks_usec() - started > budget_usec:
			break
		_build_lod(job[1], job[2])
		_show_best(job[1], job[2])
		built += 1
	stats.queued = _queue.size() - built

## True when nothing visible still waits for a finer mesh.
func settled() -> bool:
	return stats.queued == 0

## Synchronously guarantees collision under and around a point (the walker).
func ensure_collision_around(point: Vector3, radius_m := COLLISION_RADIUS) -> void:
	for chunk in chunks:
		var distance := point.distance_to(chunk.centre * (data.radius + chunk.mid)) - chunk.angular_radius * data.radius
		if distance < radius_m:
			if chunk.body == null:
				if chunk.meshes[0] == null:
					_build_lod(chunk, 0)
				var shape := ConcavePolygonShape3D.new()
				shape.backface_collision = true
				shape.set_faces(chunk.collision_faces)
				var owner_shape := CollisionShape3D.new()
				owner_shape.shape = shape
				chunk.body = StaticBody3D.new()
				chunk.body.name = "Collision_%d_%d_%d" % [chunk.face, chunk.cx, chunk.cy]
				chunk.body.add_child(owner_shape)
				_add_tree_colliders(chunk)
				add_child(chunk.body)
		elif chunk.body != null and distance > radius_m * 2.0:
			chunk.body.queue_free()
			chunk.body = null

func _show_best(chunk: Chunk, wanted: int) -> void:
	var best := -1
	for lod in [wanted, wanted + 1, wanted + 2, wanted - 1, wanted - 2]:
		if lod >= 0 and lod < 3 and chunk.meshes[lod] != null:
			best = lod
			break
	if best >= 0 and best != chunk.lod:
		chunk.lod = best
		chunk.node.mesh = chunk.meshes[best]

# ------------------------------------------------------------------ meshing

func _make_chunk(face: int, cx: int, cy: int) -> Chunk:
	var chunk := Chunk.new()
	chunk.face = face
	chunk.cx = cx
	chunk.cy = cy
	var c := data.chunk_cells
	chunk.centre = Geo.face_dir(face, (cx + 0.5) * c, (cy + 0.5) * c, data.cells)
	var low := INF
	var high := -INF
	for j in range(cy * c, (cy + 1) * c + 1, 4):
		for i in range(cx * c, (cx + 1) * c + 1, 4):
			var h := data.vertex_height(face, i, j)
			low = minf(low, h)
			high = maxf(high, h)
	for corner in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
		var dir := Geo.face_dir(face, (cx + corner.x) * c, (cy + corner.y) * c, data.cells)
		chunk.angular_radius = maxf(chunk.angular_radius, acos(clampf(dir.dot(chunk.centre), -1.0, 1.0)))
	chunk.top = high + 4.0
	chunk.mid = (low + high) * 0.5
	chunk.node = MeshInstance3D.new()
	chunk.node.name = "Chunk_%d_%d_%d" % [face, cx, cy]
	chunk.node.material_override = _terrain_material
	add_child(chunk.node)
	_build_lod(chunk, 2)
	_show_best(chunk, 2)
	return chunk

func _build_lod(chunk: Chunk, lod: int) -> void:
	if chunk.meshes[lod] != null:
		return
	var step := LOD_STEPS[lod]
	var c := data.chunk_cells
	var count := c / step + 1
	var i0 := chunk.cx * c
	var j0 := chunk.cy * c
	var points := PackedVector3Array()
	points.resize(count * count)
	var ups := PackedVector3Array()
	ups.resize(count * count)
	for gy in count:
		for gx in count:
			var i := i0 + gx * step
			var j := j0 + gy * step
			var dir := Geo.face_dir(chunk.face, i, j, data.cells)
			ups[gy * count + gx] = dir
			points[gy * count + gx] = dir * (data.radius + data.vertex_height(chunk.face, i, j))
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var faces := PackedVector3Array()
	for gy in count - 1:
		for gx in count - 1:
			var k00 := gy * count + gx
			var k10 := k00 + 1
			var k01 := k00 + count
			var k11 := k01 + 1
			var i := i0 + gx * step
			var j := j0 + gy * step
			var base := BIOME_COLORS[data.vertex_biome(chunk.face, i, j)]
			var shade := 0.96 + 0.08 * float(((i * 73856093) ^ (j * 19349663)) & 255) / 255.0
			# Clockwise from outside (Godot front faces): (00, 11, 10) and (00, 01, 11).
			for tri in [[k00, k11, k10], [k00, k01, k11]]:
				var a := points[tri[0]]
				var b := points[tri[1]]
				var d := points[tri[2]]
				var normal := (d - a).cross(b - a).normalized()
				var up := ups[tri[0]]
				if normal.dot(up) < 0.0:
					normal = -normal
				var color := base
				if normal.dot(up) < STEEP_COS and base != BIOME_COLORS[0]:
					color = CLIFF_COLOR if normal.dot(up) > 0.45 else CLIFF_DARK
				color = Color(color.r * shade, color.g * shade, color.b * shade)
				for point in [a, b, d]:
					vertices.append(point)
					normals.append(normal)
					colors.append(color)
				if lod == 0:
					faces.append(a)
					faces.append(b)
					faces.append(d)
	_add_skirts(points, ups, count, vertices, normals, colors)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	chunk.meshes[lod] = mesh
	if lod == 0:
		chunk.collision_faces = faces

## Skirts hang SKIRT_DEPTH metres toward the centre along every chunk edge so
## neighbouring chunks at different LODs never show a crack.
func _add_skirts(points: PackedVector3Array, ups: PackedVector3Array, count: int, vertices: PackedVector3Array, normals: PackedVector3Array, colors: PackedColorArray) -> void:
	var edges: Array = []
	for g in count - 1:
		edges.append([g, g + 1])
		edges.append([(count - 1) * count + g, (count - 1) * count + g + 1])
		edges.append([g * count, (g + 1) * count])
		edges.append([g * count + count - 1, (g + 1) * count + count - 1])
	for edge in edges:
		var a := points[edge[0]]
		var b := points[edge[1]]
		var a_low := a - ups[edge[0]] * SKIRT_DEPTH
		var b_low := b - ups[edge[1]] * SKIRT_DEPTH
		var normal := (b - a).cross(ups[edge[0]]).normalized()
		for point in [a, b, b_low, a, b_low, a_low]:
			vertices.append(point)
			normals.append(normal)
			colors.append(CLIFF_DARK)

func _build_water() -> void:
	var r := data.radius + data.sea_level
	var cells := data.cells
	var count := cells / WATER_STEP + 1
	for face in 6:
		var vertices := PackedVector3Array()
		var normals := PackedVector3Array()
		var points := PackedVector3Array()
		points.resize(count * count)
		for gy in count:
			for gx in count:
				points[gy * count + gx] = Geo.face_dir(face, gx * WATER_STEP, gy * WATER_STEP, cells) * r
		for gy in count - 1:
			for gx in count - 1:
				var k00 := gy * count + gx
				for tri in [[k00, k00 + count + 1, k00 + 1], [k00, k00 + count, k00 + count + 1]]:
					var normal := points[tri[0]].normalized()
					for index in tri:
						vertices.append(points[index])
						normals.append(normal)
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var node := MeshInstance3D.new()
		node.name = "Water_%d" % face
		node.mesh = mesh
		node.material_override = _water_material
		add_child(node)

# ------------------------------------------------------------------ vegetation

func _vegetation_transform(record: Array, face: int) -> Transform3D:
	var dir := Geo.face_dir(face, record[1], record[2], data.cells)
	var height := data.height_at(face, record[1], record[2])
	var basis := Geo.frame(dir, dir.cross(Vector3.UP if absf(dir.y) < 0.9 else Vector3.RIGHT))
	basis = Basis(dir, float(record[4])) * basis
	return Transform3D(basis.scaled(Vector3.ONE * float(record[3])), dir * (data.radius + height - 0.25))

func _build_vegetation(chunk: Chunk) -> void:
	chunk.vegetation = Node3D.new()
	chunk.vegetation.name = "Vegetation_%d_%d_%d" % [chunk.face, chunk.cx, chunk.cy]
	add_child(chunk.vegetation)
	var records: Array = data.vegetation.get(data.chunk_key(chunk.face, chunk.cx, chunk.cy), [])
	var by_type: Array = [[], [], []]
	for record in records:
		by_type[int(record[0])].append(_vegetation_transform(record, chunk.face))
	for kind in 3:
		if by_type[kind].is_empty():
			continue
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.mesh = _veg_meshes[kind]
		multimesh.instance_count = by_type[kind].size()
		for index in by_type[kind].size():
			multimesh.set_instance_transform(index, by_type[kind][index])
		var node := MultiMeshInstance3D.new()
		node.multimesh = multimesh
		node.material_override = _veg_material
		chunk.vegetation.add_child(node)

func _add_tree_colliders(chunk: Chunk) -> void:
	for record in data.vegetation.get(data.chunk_key(chunk.face, chunk.cx, chunk.cy), []):
		var at := _vegetation_transform(record, chunk.face)
		var shape := CollisionShape3D.new()
		var cylinder := CylinderShape3D.new()
		var rock := int(record[0]) == 2
		cylinder.radius = (0.9 if rock else 0.35) * float(record[3])
		cylinder.height = 3.0
		shape.shape = cylinder
		shape.transform = Transform3D(at.basis.orthonormalized(), at.origin + at.basis.y.normalized() * 1.5)
		chunk.body.add_child(shape)

func _pine_mesh() -> ArrayMesh:
	var tool := _Builder.new()
	tool.prism(Vector3.ZERO, 0.28, 1.4, 5, Color("#7a5236"))
	tool.cone(Vector3(0, 1.0, 0), 1.9, 2.6, 6, Color("#2f7d4f"))
	tool.cone(Vector3(0, 2.5, 0), 1.35, 2.3, 6, Color("#3f9a5c"))
	return tool.mesh()

func _round_tree_mesh() -> ArrayMesh:
	var tool := _Builder.new()
	tool.prism(Vector3.ZERO, 0.3, 1.6, 5, Color("#86593a"))
	tool.blob(Vector3(0, 2.6, 0), Vector3(1.7, 1.4, 1.7), Color("#74b84f"))
	return tool.mesh()

func _rock_mesh() -> ArrayMesh:
	var tool := _Builder.new()
	tool.blob(Vector3(0, 0.35, 0), Vector3(1.2, 0.8, 1.0), Color("#9c9488"))
	return tool.mesh()

## Tiny flat-shaded mesh builder for the low-poly vegetation.
class _Builder:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	## Normals face away from this point (the current primitive's centre).
	var pivot := Vector3.ZERO
	var axial := false

	func tri(a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
		var normal := (b - a).cross(c - a).normalized()
		var centroid := (a + b + c) / 3.0
		var away := centroid - (Vector3(pivot.x, centroid.y, pivot.z) if axial else pivot)
		if normal.dot(away) < 0.0:
			normal = -normal
		for point in [a, b, c]:
			vertices.append(point)
			normals.append(normal)
			colors.append(color)

	func prism(base: Vector3, radius: float, height: float, sides: int, color: Color) -> void:
		pivot = base
		axial = true
		for s in sides:
			var a0 := TAU * s / sides
			var a1 := TAU * (s + 1) / sides
			var p0 := base + Vector3(cos(a0), 0, sin(a0)) * radius
			var p1 := base + Vector3(cos(a1), 0, sin(a1)) * radius
			var up := Vector3(0, height, 0)
			tri(p0, p0 + up, p1, color)
			tri(p1, p0 + up, p1 + up, color)

	func cone(base: Vector3, radius: float, height: float, sides: int, color: Color) -> void:
		pivot = base + Vector3(0, height * 0.3, 0)
		axial = false
		var tip := base + Vector3(0, height, 0)
		for s in sides:
			var a0 := TAU * s / sides
			var a1 := TAU * (s + 1) / sides
			var p0 := base + Vector3(cos(a0), 0, sin(a0)) * radius
			var p1 := base + Vector3(cos(a1), 0, sin(a1)) * radius
			tri(p0, tip, p1, color)
			tri(p0, p1, base, color.darkened(0.3))

	func blob(centre: Vector3, size: Vector3, color: Color) -> void:
		# Octahedron with a ring of 6: a chunky faceted crown or boulder.
		pivot = centre
		axial = false
		var top := centre + Vector3(0, size.y, 0)
		var bottom := centre - Vector3(0, size.y * 0.7, 0)
		var ring: Array[Vector3] = []
		for s in 6:
			var angle := TAU * s / 6.0 + 0.3
			ring.append(centre + Vector3(cos(angle) * size.x, (0.15 if s % 2 == 0 else -0.1) * size.y, sin(angle) * size.z))
		for s in 6:
			var p0 := ring[s]
			var p1 := ring[(s + 1) % 6]
			tri(p0, top, p1, color.lightened(0.08 if s % 2 == 0 else 0.0))
			tri(p0, p1, bottom, color.darkened(0.18))

	func mesh() -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colors
		var result := ArrayMesh.new()
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return result
