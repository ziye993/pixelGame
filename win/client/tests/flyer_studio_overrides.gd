extends RefCounted
## Preview-only pose for the flying dragon in the animation desk.
## The match never loads this file. Edit clips here while reviewing.
## Copy a result into presentation/voxel_creature_art.gd only when the user
## explicitly asks for it to be used in the game.

const WingCycle = preload("res://tests/flyer_wing_cycle.gd")

## Torso, head, jaw and legs, across the shoulders. 1 is the game body.
const BODY_WIDTH := 0.7
## Tail mesh in the tail pivot's axes: width, height, length. Slightly slimmer than
## the narrowed body, and longer behind the hips.
const TAIL_SCALE := Vector3(0.6, 0.85, 1.6)
## Wing mesh in the wing pivot's axes: span, thickness, chord.
## Longer and thinner than the game wings, with a slightly narrower membrane.
const WING_SCALE := Vector3(1.8, 0.5, 0.78)
## Eighteen wing columns, cut into shoulder, upper arm, forearm and hand.
## Boundaries sit between columns 4/5, 9/10 and 14/15.
const WING_SPLITS := [0.3985, 0.9035, 1.4085]
const WING_JOINTS := ["WingArm", "WingFore", "WingHand"]
## Whole head, including the jaw and horns. 1 is the game head.
const HEAD_SCALE := 0.66
## Chest-local seat of the smaller head, just past a two-segment neck.
const HEAD_POS := Vector3(0, 0.26, 1.12)
## One dorsal plate (the body's own spacing) toward the head.
const WING_FORWARD := 0.22

static func apply(root: Node3D) -> void:
	var rig := root.get_node_or_null("Rig") as Node3D
	if rig == null:
		return
	var chest := rig.get_node_or_null("Chest") as Node3D
	if chest == null:
		return
	_scale_x(chest.get_node_or_null("Blocks") as Node3D, BODY_WIDTH)
	for child in chest.get_children():
		var part := child as Node3D
		if part == null or part is MeshInstance3D:
			continue
		if part.name == "Head":
			_fit_head(chest, part)
			continue
		part.position.x *= BODY_WIDTH
		_scale_x(part.get_node_or_null("Blocks") as Node3D, BODY_WIDTH)
	var tail := rig.get_node_or_null("Tail/Blocks") as Node3D
	if tail != null:
		tail.scale = TAIL_SCALE
	for wing_name in ["LWing", "RWing"]:
		var wing := rig.get_node_or_null(wing_name) as Node3D
		if wing == null:
			continue
		wing.position.x *= BODY_WIDTH
		wing.position.z += WING_FORWARD
		var membrane := wing.get_node_or_null("Blocks") as MeshInstance3D
		if membrane != null:
			_segment_wing(wing, membrane, -1.0 if wing_name == "LWing" else 1.0)

static func _fit_head(chest: Node3D, head: Node3D) -> void:
	head.position = HEAD_POS
	head.scale = Vector3.ONE * HEAD_SCALE
	var from := Vector3(0, 0.14, 0.66)
	var to := HEAD_POS + Vector3(0, 0.0, -0.275 * HEAD_SCALE)
	var dir := to - from
	var pitch := -atan2(dir.y, dir.z)
	var count := 2
	var span := dir.length() / float(count) * 1.2
	for i in count:
		var t := (float(i) + 0.5) / float(count)
		var center := from.lerp(to, t)
		var girth := lerpf(0.18, 0.13, t)
		var height := lerpf(0.15, 0.11, t)
		_neck_box(chest, center, Vector3(girth, height, span), pitch, Color("#302039"))

static func _neck_box(chest: Node3D, center: Vector3, size: Vector3, pitch: float, color: Color) -> void:
	var box := MeshInstance3D.new()
	box.name = "StudioNeck"
	var mesh := BoxMesh.new()
	mesh.size = size
	box.mesh = mesh
	box.position = center
	box.rotation.x = pitch
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 1.0
	box.material_override = material
	chest.add_child(box)

static func _scale_x(part: Node3D, width: float) -> void:
	if part == null:
		return
	part.scale.x = width


static func _segment_wing(wing: Node3D, membrane: MeshInstance3D, _side: float) -> void:
	var source := membrane.mesh as ArrayMesh
	if source == null:
		return
	var hinges: Array[Vector3] = []
	for split in WING_SPLITS:
		hinges.append(_wing_hinge(source, float(split), WING_SCALE))
	var parts := _split_wing_mesh(source, WING_SCALE, hinges)
	for part in parts:
		if part == null:
			membrane.scale = WING_SCALE
			return
	# Drop the rigid membrane before the shoulder section reuses its name.
	membrane.free()
	var shoulder := MeshInstance3D.new()
	shoulder.name = "Blocks"
	shoulder.mesh = parts[0]
	wing.add_child(shoulder)
	var parent := wing
	var previous := Vector3.ZERO
	for index in hinges.size():
		var joint := Node3D.new()
		joint.name = WING_JOINTS[index]
		joint.position = hinges[index] - previous
		parent.add_child(joint)
		var blocks := MeshInstance3D.new()
		blocks.name = "Blocks"
		blocks.mesh = parts[index + 1]
		joint.add_child(blocks)
		parent = joint
		previous = hinges[index]
	var cycle := WingCycle.new()
	cycle.name = "WingCycle"
	wing.add_child(cycle)


static func _wing_hinge(mesh: ArrayMesh, split_abs: float, scale: Vector3) -> Vector3:
	var near: Array[Vector3] = []
	var max_y := -999.0
	for surface in mesh.get_surface_count():
		var verts: PackedVector3Array = mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
		for point in verts:
			if absf(absf(point.x) - split_abs) > 0.055:
				continue
			var scaled := Vector3(point.x * scale.x, point.y * scale.y, point.z * scale.z)
			near.append(scaled)
			max_y = maxf(max_y, scaled.y)
	if near.is_empty():
		return Vector3(split_abs * scale.x, 0.15, 0.0)
	var total := Vector3.ZERO
	var count := 0
	for point in near:
		if point.y < max_y - 0.025:
			continue
		total += point
		count += 1
	if count == 0:
		return near[0]
	return total / float(count)


static func _split_wing_mesh(mesh: ArrayMesh, scale: Vector3, hinges: Array[Vector3]) -> Array:
	var count := hinges.size() + 1
	var built: Array[ArrayMesh] = []
	for _band in count:
		built.append(ArrayMesh.new())
	for surface in mesh.get_surface_count():
		var arrays: Array = mesh.surface_get_arrays(surface)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var out_v: Array = []
		var out_n: Array = []
		var out_c: Array = []
		var out_i: Array = []
		for _band in count:
			out_v.append(PackedVector3Array())
			out_n.append(PackedVector3Array())
			out_c.append(PackedColorArray())
			out_i.append(PackedInt32Array())
		var triangles := int(indices.size() / 3)
		for triangle in triangles:
			var i0 := indices[triangle * 3]
			var i1 := indices[triangle * 3 + 1]
			var i2 := indices[triangle * 3 + 2]
			var span := (absf(verts[i0].x) + absf(verts[i1].x) + absf(verts[i2].x)) / 3.0
			for band in _bands_for(span, count):
				var origin := Vector3.ZERO if band == 0 else hinges[band - 1]
				var slot_v: PackedVector3Array = out_v[band]
				var slot_n: PackedVector3Array = out_n[band]
				var slot_c: PackedColorArray = out_c[band]
				var slot_i: PackedInt32Array = out_i[band]
				var base := slot_v.size()
				var corner := 0
				for index in [i0, i1, i2]:
					var point := verts[index]
					slot_v.append(Vector3(point.x * scale.x, point.y * scale.y, point.z * scale.z) - origin)
					var normal := normals[index] if index < normals.size() else Vector3.UP
					slot_n.append(Vector3(normal.x / scale.x, normal.y / scale.y, normal.z / scale.z).normalized())
					slot_c.append(colors[index] if index < colors.size() else Color.WHITE)
					slot_i.append(base + corner)
					corner += 1
				out_v[band] = slot_v
				out_n[band] = slot_n
				out_c[band] = slot_c
				out_i[band] = slot_i
		var material := mesh.surface_get_material(surface)
		for band in count:
			var ready: PackedVector3Array = out_v[band]
			if ready.is_empty():
				continue
			var arrays_out: Array = []
			arrays_out.resize(Mesh.ARRAY_MAX)
			arrays_out[Mesh.ARRAY_VERTEX] = out_v[band]
			arrays_out[Mesh.ARRAY_NORMAL] = out_n[band]
			arrays_out[Mesh.ARRAY_COLOR] = out_c[band]
			arrays_out[Mesh.ARRAY_INDEX] = out_i[band]
			built[band].add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays_out)
			built[band].surface_set_material(built[band].get_surface_count() - 1, material)
	var result: Array = []
	for band in count:
		result.append(built[band] if built[band].get_surface_count() > 0 else null)
	return result


static func _bands_for(span: float, count: int) -> Array[int]:
	var bands: Array[int] = []
	for band in count:
		var low := -999.0 if band == 0 else float(WING_SPLITS[band - 1]) - 0.03
		var high := 999.0 if band == count - 1 else float(WING_SPLITS[band]) + 0.03
		if span >= low and span < high:
			bands.append(band)
	return bands
