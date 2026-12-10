extends Node3D

# The construction perimeter follows the outer edge of the last permitted tile.
# The service and PvP perimeters follow the point tests in main.gd and activity.rs.
const SERVICE_RADIUS := 1.75
const IMMUNITY_MARGIN := 14.0
const FIRE_RADIUS := 0.75
const FIRE_SEGMENTS := 48
const FIRE_DETAIL_RADIUS := 16.0
const FIRE_DETAIL_LIMIT := 6
const VOXELS_PER_FIRE := 13
const BUILD_COLOR := Color("#6ecedc")
const SERVICE_COLOR := Color("#edba71")
const IMMUNITY_COLOR := Color("#93a9da")
const ATTACK_COLOR := Color("#bd617f")

static func attack_tint(kind: String) -> Color:
	match kind:
		"flying":
			return Color("#ff993d")
		"heavy":
			return Color("#f8ca70")
		"dog":
			return Color("#7ad7ff")
		_:
			return ATTACK_COLOR
const FIRE_EDGE_COLOR := Color("#ec7956")
const FIRE_DARK := Color("#633043")
const FIRE_CORE := Color("#d56134")
const FIRE_TIP := Color("#edb256")

var _build_mark: MeshInstance3D
var _service_mark: MeshInstance3D
var _immunity_mark: MeshInstance3D
var _attack_mark: MeshInstance3D
var _fire_mark: MeshInstance3D
var _fire_detail: MultiMeshInstance3D
var _region_center := Vector2.ZERO
var _build_half := -1.0
var _immunity_half := -1.0
var _attack_rects: Array = []
var _attack_signature: Array = []
var _fire_centers := PackedVector2Array()
var _flame_holds := {}
var _next_flame_release := 0
var _detail_origin := Vector2.INF
var _material := StandardMaterial3D.new()


func _ready() -> void:
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.vertex_color_use_as_albedo = true
	_material.vertex_color_is_srgb = RenderingServer.get_current_rendering_method() != "gl_compatibility"
	_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_build_mark = _new_mark("ConstructionPerimeter", 0.027)
	_service_mark = _new_mark("ServicePerimeter", 0.031)
	_immunity_mark = _new_mark("PvpPerimeter", 0.029)
	_attack_mark = _new_mark("MonsterOrderPerimeters", 0.033)
	_fire_mark = _new_mark("FirePerimeters", 0.037)
	var flame_material := ShaderMaterial.new()
	flame_material.shader = preload("res://presentation/dragon_flame.gdshader")
	var flame_mesh := BoxMesh.new()
	flame_mesh.material = flame_material
	var voxels := MultiMesh.new()
	voxels.transform_format = MultiMesh.TRANSFORM_3D
	voxels.use_colors = true
	voxels.use_custom_data = true
	voxels.mesh = flame_mesh
	voxels.instance_count = FIRE_DETAIL_LIMIT * VOXELS_PER_FIRE
	voxels.visible_instance_count = 0
	_fire_detail = MultiMeshInstance3D.new()
	_fire_detail.name = "FireVoxels"
	_fire_detail.multimesh = voxels
	_fire_detail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_fire_detail)


func _new_mark(label: String, elevation: float) -> MeshInstance3D:
	var mark := MeshInstance3D.new()
	mark.name = label
	mark.position.y = elevation
	mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mark.material_override = _material
	add_child(mark)
	return mark


static func immunity_half_extent(state: Dictionary) -> float:
	var extent := float(state.get("buildHalfExtent", -1.0))
	return extent + IMMUNITY_MARGIN if extent >= 0.0 else -1.0


func show_regions(state: Dictionary) -> void:
	var active := str(state.get("phase", "")) in ["buildUp", "extraction"] and state.has("shipX") and state.has("shipY")
	var center := Vector2(float(state.shipX) + 0.5, float(state.shipY) + 0.5) if active else Vector2.ZERO
	var build_half := float(state.get("buildHalfExtent", -1.0)) if active else -1.0
	if center == _region_center and build_half == _build_half:
		return
	var rebuild := build_half != _build_half
	_region_center = center
	_build_half = build_half
	_immunity_half = immunity_half_extent(state) if active else -1.0
	for mark in [_build_mark, _service_mark, _immunity_mark]:
		mark.position.x = center.x
		mark.position.z = center.y
		mark.visible = false
	if build_half < 0.0 or not rebuild:
		return
	var edges := PackedVector3Array()
	_square_dashes(edges, Rect2(Vector2.ONE * -(build_half + 0.5), Vector2.ONE * (build_half * 2.0 + 1.0)), 0.65, 0.55, 0.065)
	_set_mesh(_build_mark, edges, BUILD_COLOR)
	edges.clear()
	for corner in 4:
		var start := PI * 0.25 + float(corner) * PI * 0.5 - 0.29
		for step in 6:
			var a := start + float(step) * 0.58 / 6.0
			var b := a + 0.58 / 6.0
			_add_segment(edges, Vector2.from_angle(a) * SERVICE_RADIUS, Vector2.from_angle(b) * SERVICE_RADIUS, 0.075)
	_set_mesh(_service_mark, edges, SERVICE_COLOR)
	edges.clear()
	var immune := _immunity_half
	_square_dashes(edges, Rect2(Vector2.ONE * -immune, Vector2.ONE * (immune * 2.0)), 1.22, 0.55, 0.045)
	immune -= 0.12
	_square_dashes(edges, Rect2(Vector2.ONE * -immune, Vector2.ONE * (immune * 2.0)), 1.22, 0.55, 0.045)
	_set_mesh(_immunity_mark, edges, IMMUNITY_COLOR)


func update_focus(focus: Vector2, in_field: bool, show_pvp: bool) -> void:
	if _build_half >= 0.0:
		var offset := (focus - _region_center).abs()
		var bound_distance := maxf(offset.x, offset.y)
		_build_mark.visible = absf(bound_distance - _build_half - 0.5) < 13.0
		_service_mark.visible = in_field and offset.length_squared() < 7.0 * 7.0
		_immunity_mark.visible = in_field and show_pvp and absf(bound_distance - _immunity_half) < 4.0
	var released := _next_flame_release > 0 and Time.get_ticks_msec() >= _next_flame_release
	if _fire_centers.is_empty() or (_detail_origin.distance_squared_to(focus) < 0.45 * 0.45 and not released):
		return
	_update_fire_detail(focus)

## Keeps one fire patch's flame voxels hidden until a fireball lands on it.
## The perimeter outline (the hazard warning) is shown immediately as before.
func hold_flames(center_milli: Vector2i, until_ms: int) -> void:
	_flame_holds[center_milli] = until_ms
	_detail_origin = Vector2.INF


func show_attack_areas(rects: Array, kinds: Array = []) -> void:
	var signature: Array = [rects, kinds]
	if signature == _attack_signature:
		return
	_attack_signature = signature
	_attack_rects = rects
	var edges := PackedVector3Array()
	var colors := PackedColorArray()
	for index in rects.size():
		var before := edges.size()
		_square_dashes(edges, rects[index], 0.43, 0.18, 0.057)
		var tint := attack_tint(str(kinds[index])) if index < kinds.size() else ATTACK_COLOR
		for _vertex in edges.size() - before:
			colors.append(tint)
	_set_mesh(_attack_mark, edges, ATTACK_COLOR, colors)


func show_fire_zones(rows: Array) -> void:
	var unique := {}
	var centers := PackedVector2Array()
	for row: Dictionary in rows:
		if not row.has("xMilli") or not row.has("yMilli"):
			continue
		var milli := Vector2i(int(row.xMilli), int(row.yMilli))
		if not unique.has(milli):
			unique[milli] = true
			centers.append(Vector2(milli) / 1000.0)
	if centers == _fire_centers:
		return
	_fire_centers = centers
	_fire_detail.multimesh.visible_instance_count = 0
	_detail_origin = Vector2.INF
	_rebuild_fire_outline()


func _rebuild_fire_outline() -> void:
	var buckets := {}
	var diameter := FIRE_RADIUS * 2.0
	for center in _fire_centers:
		var bucket := Vector2i((center / diameter).floor())
		if not buckets.has(bucket):
			buckets[bucket] = []
		buckets[bucket].append(center)
	var edges := PackedVector3Array()
	var offsets := PackedVector2Array()
	for step in FIRE_SEGMENTS:
		offsets.append(Vector2.from_angle(float(step) * TAU / FIRE_SEGMENTS) * FIRE_RADIUS)
	for center in _fire_centers:
		var bucket := Vector2i((center / diameter).floor())
		var neighbors: Array[Vector2] = []
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				for nearby: Vector2 in buckets.get(bucket + Vector2i(dx, dz), []):
					if nearby != center and center.distance_squared_to(nearby) < diameter * diameter:
						neighbors.append(nearby)
		for step in FIRE_SEGMENTS:
			var start := center + offsets[step]
			var finish := center + offsets[(step + 1) % FIRE_SEGMENTS]
			# Mark the outside of the union. Circle segments are under 0.10 m.
			var middle := (start + finish) * 0.5
			var covered := false
			for nearby in neighbors:
				if middle.distance_squared_to(nearby) < FIRE_RADIUS * FIRE_RADIUS:
					covered = true
					break
			if not covered:
				_add_segment(edges, start, finish, 0.063)
	# Keep the interior identifiable when a large cluster only has one outside edge.
	# One glyph per bucket stays inside a real patch without shading the whole floor.
	for bucket in buckets:
		var center: Vector2 = buckets[bucket][0]
		_add_segment(edges, center + Vector2(-0.13, 0.06), center + Vector2(0.0, -0.06), 0.040)
		_add_segment(edges, center + Vector2(0.0, -0.06), center + Vector2(0.13, 0.06), 0.040)
	_set_mesh(_fire_mark, edges, FIRE_EDGE_COLOR)


func _update_fire_detail(focus: Vector2) -> void:
	_detail_origin = focus
	var now := Time.get_ticks_msec()
	_next_flame_release = 0
	var nearby: Array[Vector2] = []
	for center in _fire_centers:
		var held := int(_flame_holds.get(Vector2i((center * 1000.0).round()), 0))
		if held > now:
			_next_flame_release = held if _next_flame_release == 0 else mini(_next_flame_release, held)
			continue
		if center.distance_squared_to(focus) < FIRE_DETAIL_RADIUS * FIRE_DETAIL_RADIUS:
			nearby.append(center)
	nearby.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.distance_squared_to(focus) < b.distance_squared_to(focus))
	var detail_centers: Array[Vector2] = []
	for center in nearby:
		if detail_centers.size() >= FIRE_DETAIL_LIMIT:
			break
		var packed := false
		for chosen in detail_centers:
			if center.distance_squared_to(chosen) < 0.64 * 0.64:
				packed = true
				break
		if not packed:
			detail_centers.append(center)
	var voxels := _fire_detail.multimesh
	var bounds := AABB()
	for index in detail_centers.size():
		var center := detail_centers[index]
		var at := Vector3(center.x, 0.0, center.y)
		var patch := AABB(at + Vector3(-0.56, 0.0, -0.56), Vector3(1.12, 0.55, 1.12))
		bounds = patch if index == 0 else bounds.merge(patch)
		_write_fire_voxels(voxels, index * VOXELS_PER_FIRE, at)
	_fire_detail.custom_aabb = bounds
	voxels.visible_instance_count = detail_centers.size() * VOXELS_PER_FIRE


func _write_fire_voxels(voxels: MultiMesh, start: int, at: Vector3) -> void:
	# Four stacked cube columns (dark base, orange body, yellow tip) around one
	# taller hot core, all cube-shaped so the fire matches the voxel world.
	var twist := (at.x + 2.0 * at.z) * 1.7
	for column in 4:
		var dir := Vector2.from_angle(twist + float(column) * TAU / 4.0)
		var base := at + Vector3(dir.x * 0.27, 0.0, dir.y * 0.27)
		var phase := fposmod(float(column) / 4.0 + twist, 1.0)
		var index := start + column * 3
		var body := 0.13 + float(column % 2) * 0.04
		voxels.set_instance_transform(index, Transform3D(Basis.from_scale(Vector3(0.26, 0.10, 0.26)), base + Vector3.UP * 0.06))
		voxels.set_instance_color(index, FIRE_DARK)
		voxels.set_instance_custom_data(index, Color(0, 0, 0, 0))
		voxels.set_instance_transform(index + 1, Transform3D(Basis.from_scale(Vector3.ONE * body), base + Vector3.UP * (0.11 + body * 0.5)))
		voxels.set_instance_color(index + 1, FIRE_CORE)
		voxels.set_instance_custom_data(index + 1, Color(phase, 0.7, 0, 0))
		voxels.set_instance_transform(index + 2, Transform3D(Basis.from_scale(Vector3.ONE * 0.09), base + Vector3(dir.x * -0.03, 0.13 + body + 0.05, dir.y * -0.03)))
		voxels.set_instance_color(index + 2, FIRE_TIP)
		voxels.set_instance_custom_data(index + 2, Color(fposmod(phase + 0.37, 1.0), 1, 0, 0))
	var core := start + 12
	voxels.set_instance_transform(core, Transform3D(Basis.from_scale(Vector3.ONE * 0.2), at + Vector3.UP * 0.2))
	voxels.set_instance_color(core, FIRE_TIP.lerp(FIRE_CORE, 0.35))
	voxels.set_instance_custom_data(core, Color(fposmod(twist, 1.0), 1, 0, 0))

func _square_dashes(edges: PackedVector3Array, rect: Rect2, length: float, gap: float, width: float) -> void:
	var corners := [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]
	for side in 4:
		var start: Vector2 = corners[side]
		var end: Vector2 = corners[(side + 1) % 4]
		var direction := start.direction_to(end)
		var distance := start.distance_to(end)
		var along := 0.0
		while along < distance:
			_add_segment(edges, start + direction * along, start + direction * minf(distance, along + length), width)
			along += length + gap


func _add_segment(edges: PackedVector3Array, start: Vector2, finish: Vector2, width: float) -> void:
	var across := start.direction_to(finish).orthogonal() * width * 0.5
	var p0 := Vector3(start.x + across.x, 0.0, start.y + across.y)
	var p1 := Vector3(start.x - across.x, 0.0, start.y - across.y)
	var p2 := Vector3(finish.x + across.x, 0.0, finish.y + across.y)
	var p3 := Vector3(finish.x - across.x, 0.0, finish.y - across.y)
	edges.append(p0)
	edges.append(p1)
	edges.append(p2)
	edges.append(p2)
	edges.append(p1)
	edges.append(p3)


func _set_mesh(mark: MeshInstance3D, edges: PackedVector3Array, color: Color, colors := PackedColorArray()) -> void:
	if edges.is_empty():
		mark.mesh = null
		return
	if colors.is_empty():
		colors.resize(edges.size())
		colors.fill(color)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = edges
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mark.mesh = mesh
