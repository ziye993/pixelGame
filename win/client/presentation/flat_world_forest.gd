extends RefCounted

## Blender forest trees and glowing dots, scattered on the baked woodland
## (surface class 8) as chunks stream in. Every instance stands on this map's
## own ground. Kinds 0-11 are the kit meshes, 12 and 13 the two night dots.
## The grid is aligned to the world, so a tree belongs to whichever chunk its
## jittered point lands in.

const TREE_STEP := 9.0
const DOT_STEP := 12.0
const RANGE := 900.0
const KIT := "res://presentation/forest/forest_kit.glb"
const S_DIRT := 4
const S_FOREST := 8
## Body height the crown is tested against. Matches CharacterArt.HEIGHT.
const BODY_HEIGHT := 1.67
## Trunk radius, crown radius and the crown's vertical span, in mesh space
## (multiplied by the instance scale). Measured from forest_kit.glb: the trunk
## is the solid core at the base, the crown is the wide foliage.
const TRUNK_R: Array[float] = [0.30, 0.59, 0.40, 1.11, 0.68, 0.60, 0.38, 0.86, 0.37, 0.28, 0.98, 1.02]
const CROWN_R: Array[float] = [1.85, 1.78, 1.32, 3.31, 3.30, 1.79, 1.33, 1.70, 1.83, 1.15, 2.78, 3.23]
const CROWN_Y0: Array[float] = [0.80, 2.77, 4.41, 3.79, 1.04, 2.25, 4.93, 4.20, 0.45, 1.17, 3.79, 3.33]
const CROWN_Y1: Array[float] = [1.30, 4.02, 6.42, 10.94, 1.91, 3.68, 6.90, 10.50, 1.33, 4.37, 5.90, 10.99]

var _ground: Callable
var _surface: PackedByteArray
var _span: int
var _meshes: Array = []


func _init(ground: Callable, surface: PackedByteArray, span: int) -> void:
	_ground = ground
	_surface = surface
	_span = span
	_meshes = _load_meshes()


## The chunk's trees and dots, or null when this chunk has none.
func build(key: Vector2i, chunk: int) -> Node3D:
	if _surface.is_empty() or _meshes.size() < 14:
		return null
	var ox := key.x * chunk
	var oy := key.y * chunk
	var groups := {}
	_scatter(ox, oy, chunk, TREE_STEP, 3.0, 1, groups, false)
	_scatter(ox, oy, chunk, DOT_STEP, 5.0, 2, groups, true)
	if groups.is_empty():
		return null
	var holder := Node3D.new()
	holder.name = "Forest_%d_%d" % [key.x, key.y]
	var centre := Vector3(ox + chunk * 0.5, 0.0, oy + chunk * 0.5)
	holder.position = centre
	for kind: int in groups:
		var list: Array = groups[kind]
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.mesh = _meshes[kind]
		multimesh.instance_count = list.size()
		for k in list.size():
			multimesh.set_instance_transform(k, list[k])
		var node := MultiMeshInstance3D.new()
		node.multimesh = multimesh
		node.visibility_range_end = RANGE
		if kind >= 12:
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(node)
	return holder


func _scatter(ox: int, oy: int, chunk: int, step: float, margin: float, salt: int, groups: Dictionary, dots: bool) -> void:
	var ix0 := int(floor((float(ox) - margin) / step))
	var ix1 := int(floor((float(ox + chunk) + margin) / step))
	var iy0 := int(floor((float(oy) - margin) / step))
	var iy1 := int(floor((float(oy + chunk) + margin) / step))
	var limit := float(_span * 2)
	var centre := Vector3(ox + chunk * 0.5, 0.0, oy + chunk * 0.5)
	for iy in range(iy0, iy1 + 1):
		for ix in range(ix0, ix1 + 1):
			var h := _hash(ix, iy, salt)
			if dots and h % 5 == 0:
				continue
			var span := 10.0 if dots else 6.0
			var jx := (float(h & 1023) / 1023.0 - 0.5) * span
			var jy := (float((h >> 10) & 1023) / 1023.0 - 0.5) * span
			var x := float(ix) * step + jx
			var y := float(iy) * step + jy
			if x < float(ox) or x >= float(ox + chunk) or y < float(oy) or y >= float(oy + chunk):
				continue
			if x < 2.0 or y < 2.0 or x >= limit - 2.0 or y >= limit - 2.0:
				continue
			var cls := _class(x, y)
			if dots:
				if cls != S_FOREST and cls != S_DIRT:
					continue
			elif cls != S_FOREST:
				continue
			var kind := int((h >> 20) % 12)
			var scale := 0.75 + 0.45 * float((h >> 7) & 1023) / 1023.0
			var hover := 0.0
			if dots:
				kind = 12 if ((h >> 20) & 1) == 0 else 13
				scale = 0.65 + 0.70 * float((h >> 7) & 1023) / 1023.0
				hover = 1.1 + 2.5 * float((h >> 14) & 1023) / 1023.0
			var height := float(_ground.call(x, y)) + hover
			var basis := Basis(Vector3.UP, float(h % 628) * 0.01).scaled(Vector3.ONE * scale)
			if not groups.has(kind):
				groups[kind] = []
			(groups[kind] as Array).append(Transform3D(basis, Vector3(x, height, y) - centre))


## True when a standing body of half-width `body` overlaps a forest trunk or
## the part of a crown that hangs into the body. Same hash and scale as the
## meshes, so the collider sits on the tree the player sees. Dots are not solid.
func blocks(position: Vector2, body: float) -> bool:
	if _surface.is_empty():
		return false
	var reach := 3.0 + 3.31 * 1.2 + body
	var ix0 := int(floor((position.x - reach) / TREE_STEP))
	var ix1 := int(floor((position.x + reach) / TREE_STEP))
	var iy0 := int(floor((position.y - reach) / TREE_STEP))
	var iy1 := int(floor((position.y + reach) / TREE_STEP))
	var feet := float(_ground.call(position.x, position.y))
	var head := feet + BODY_HEIGHT
	for iy in range(iy0, iy1 + 1):
		for ix in range(ix0, ix1 + 1):
			var tree := tree_at(ix, iy)
			if tree.is_empty():
				continue
			var scale := float(tree.scale)
			var kind := int(tree.kind)
			var dist := Vector2(float(tree.x), float(tree.y)).distance_to(position)
			if dist < TRUNK_R[kind] * scale + body:
				return true
			if dist < CROWN_R[kind] * scale + body:
				var base := float(_ground.call(float(tree.x), float(tree.y)))
				var bottom := base + CROWN_Y0[kind] * scale
				var top := base + CROWN_Y1[kind] * scale
				if head > bottom and feet < top:
					return true
	return false


## Mesh-space trunk and crown for kind 0-11. Tests use this so the radii stay
## next to the collider.
func volume(kind: int) -> Dictionary:
	return {"trunk": TRUNK_R[kind], "crown": CROWN_R[kind], "y0": CROWN_Y0[kind], "y1": CROWN_Y1[kind], "body": BODY_HEIGHT}


## The tree this grid cell would draw, or {} when the cell is not woodland.
## Placement matches `_scatter` (salt 1, step, jitter, kind, scale).
func tree_at(ix: int, iy: int) -> Dictionary:
	var h := _hash(ix, iy, 1)
	var span := 6.0
	var jx := (float(h & 1023) / 1023.0 - 0.5) * span
	var jy := (float((h >> 10) & 1023) / 1023.0 - 0.5) * span
	var x := float(ix) * TREE_STEP + jx
	var y := float(iy) * TREE_STEP + jy
	if _class(x, y) != S_FOREST:
		return {}
	var kind := int((h >> 20) % 12)
	var scale := 0.75 + 0.45 * float((h >> 7) & 1023) / 1023.0
	return {"x": x, "y": y, "kind": kind, "scale": scale}


func _class(x: float, y: float) -> int:
	var tx := int(floor(x))
	var ty := int(floor(y))
	var block := (ty >> 1) * _span + (tx >> 1)
	if block < 0 or block >= _surface.size():
		return -1
	return int(_surface[block])


func _load_meshes() -> Array:
	var out: Array = []
	if ResourceLoader.exists(KIT):
		var scene := load(KIT) as PackedScene
		if scene != null:
			var root := scene.instantiate()
			var found: Array = []
			_collect(root, found)
			found.sort_custom(func(a: MeshInstance3D, b: MeshInstance3D) -> bool: return a.name < b.name)
			for item: MeshInstance3D in found:
				var mesh := item.mesh
				if mesh == null:
					continue
				for surface in mesh.get_surface_count():
					var material := mesh.surface_get_material(surface)
					if material is BaseMaterial3D:
						(material as BaseMaterial3D).vertex_color_use_as_albedo = true
				out.append(mesh)
			root.free()
	out.append(_dot(Color(0.82, 0.94, 1.0)))
	out.append(_dot(Color(1.0, 0.95, 0.86)))
	return out


func _collect(node: Node, found: Array) -> void:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		found.append(node)
	for child in node.get_children():
		_collect(child, found)


## A small white point with a strong glow, one of the two night colours.
func _dot(tint: Color) -> Mesh:
	var sphere := SphereMesh.new()
	sphere.radius = 0.09
	sphere.height = 0.18
	sphere.radial_segments = 6
	sphere.rings = 3
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(1, 1, 1)
	material.emission_enabled = true
	material.emission = tint
	material.emission_energy_multiplier = 16.0
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.billboard_keep_scale = true
	sphere.material = material
	return sphere


static func _hash(ix: int, iy: int, salt: int) -> int:
	var h := (ix * 73856093) ^ (iy * 19349663) ^ (salt * 83492791) ^ 0x5bd1e995
	h = (h ^ (h >> 13)) * 1274126177
	return absi(h ^ (h >> 16)) & 0x3FFFFFFF
