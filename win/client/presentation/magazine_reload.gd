extends RefCounted
## Leader magazine reload (records/leader03/phase4/RELOAD.md): the detailed guns are one mesh, so
## the magazine is cut out of it at load time from an authored box (held-weapon local space,
## barrel +Y, underside +Z; measured with tests/probe_gun_profile.gd) and becomes its own node
## that the support hand can pull, drop and seat. The gun files are not changed.
##
## The reload runs on a normalised clock t in [0, 1] over the weapon's real reload time:
##   0.00-0.12  support hand leaves the handguard for the magazine
##   0.12-0.16  grips it
##   0.16-0.30  pulls it out along the magazine well
##   0.30       lets go: the empty magazine drops away
##   0.30-0.45  hand to the left hip pouch; 0.48 a fresh magazine is in the hand
##   0.52-0.68  brings it up under the well
##   0.68-0.76  seats it (fast, a slam)
##   0.76-0.82  holds while it locks
##   0.82-1.00  back to the handguard

## weapon -> [box (held local), insert direction (held local, into the gun)]
const MAGAZINES := {
	"rifle": [AABB(Vector3(-0.06, 0.07, 0.065), Vector3(0.12, 0.19, 0.20)), Vector3(0.0, 0.0, -1.0)],
	"smg": [AABB(Vector3(-0.07, 0.13, 0.085), Vector3(0.14, 0.11, 0.22)), Vector3(0.0, 0.0, -1.0)],
	"sniper": [AABB(Vector3(-0.07, 0.015, 0.06), Vector3(0.14, 0.10, 0.09)), Vector3(0.0, 0.0, -1.0)],
	"activity_engineer_laser": [AABB(Vector3(-0.07, 0.12, 0.07), Vector3(0.14, 0.09, 0.14)), Vector3(0.0, 0.0, -1.0)],
	"activity_medic_smg": [AABB(Vector3(-0.07, 0.105, 0.085), Vector3(0.14, 0.10, 0.13)), Vector3(0.0, 0.0, -1.0)],
	"pistol": [AABB(Vector3(-0.09, -0.25, 0.355), Vector3(0.18, 0.24, 0.11)), Vector3(0.0, 0.33, -1.0)],
}

const GRAB := 0.14
const RELEASE := 0.30
const FRESH := 0.48
const SEATED := 0.76
## How far the magazine is drawn out of the well before it is let go (m, gun scale).
const DRAW := 0.11

static var _cache := {}

## Cuts the magazine out of the held gun. Returns the new node (child of the held weapon, its
## rest transform in .transform), or null when the gun has no magazine entry.
static func split(held: Node3D, weapon: String) -> MeshInstance3D:
	if not MAGAZINES.has(weapon) or held == null:
		return null
	var body := held.find_child("geometry_0", true, false) as MeshInstance3D
	if body == null or body.mesh == null or body.mesh.get_surface_count() != 1:
		return null
	var to_held := held.global_transform.affine_inverse() * body.global_transform
	var key := "%s|%s" % [weapon, body.mesh.get_rid()]
	if not _cache.has(key):
		_cache[key] = _cut(body.mesh, to_held, MAGAZINES[weapon][0])
	var parts: Array = _cache[key]
	if parts.is_empty():
		return null
	body.mesh = parts[0]
	var magazine := MeshInstance3D.new()
	magazine.name = "Magazine"
	magazine.mesh = parts[1]
	magazine.skeleton = NodePath()
	held.add_child(magazine)
	# Same space as the body mesh, so the cut vertices need no conversion.
	magazine.transform = to_held
	magazine.set_meta("rest", magazine.transform)
	magazine.set_meta("insert", (MAGAZINES[weapon][1] as Vector3).normalized())
	var extent := _extent(parts[1], to_held)
	magazine.set_meta("centre", extent.centre)
	magazine.set_meta("half_width", extent.half_width)
	return magazine

## [body without the magazine, magazine], sharing the source vertex arrays.
static func _cut(source: Mesh, to_held: Transform3D, box: AABB) -> Array:
	var arrays := source.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	if indices.is_empty():
		for v in vertices.size():
			indices.append(v)
	var keep := PackedInt32Array()
	var cut := PackedInt32Array()
	for t in range(0, indices.size() - 2, 3):
		var centre := (vertices[indices[t]] + vertices[indices[t + 1]] + vertices[indices[t + 2]]) / 3.0
		(cut if box.has_point(to_held * centre) else keep).append_array(indices.slice(t, t + 3))
	if cut.size() < 30:
		return []
	var material := source.surface_get_material(0)
	var parts := []
	for subset in [keep, cut]:
		var copy := arrays.duplicate()
		copy[Mesh.ARRAY_INDEX] = subset
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, copy)
		mesh.surface_set_material(0, material)
		parts.append(mesh)
	return parts

## The magazine's centre (held local) and half its width across the gun (held X).
static func _extent(mesh: Mesh, to_held: Transform3D) -> Dictionary:
	var arrays := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var box := AABB()
	var first := true
	for i: int in arrays[Mesh.ARRAY_INDEX]:
		var p := to_held * vertices[i]
		if first:
			box = AABB(p, Vector3.ZERO)
			first = false
		else:
			box = box.expand(p)
	return {"centre": box.get_center(), "half_width": box.size.x * 0.5}

## Support-hand stage at t: [from, to, blend] between the named stops "wrap", "mag", "out",
## "pouch"; the hand eases between them.
static func hand_stage(t: float) -> Array:
	if t < 0.12:
		return ["wrap", "mag", _ease(t / 0.12)]
	if t < 0.16:
		return ["mag", "mag", 1.0]
	if t < 0.30:
		return ["mag", "out", _ease((t - 0.16) / 0.14)]
	if t < 0.45:
		return ["out", "pouch", _ease((t - 0.30) / 0.15)]
	if t < 0.52:
		return ["pouch", "pouch", 1.0]
	if t < 0.68:
		return ["pouch", "out", _ease((t - 0.52) / 0.16)]
	if t < 0.76:
		# A slam: accelerates into the well.
		return ["out", "mag", pow((t - 0.68) / 0.08, 2.0)]
	if t < 0.82:
		return ["mag", "mag", 1.0]
	return ["mag", "wrap", _ease((t - 0.82) / 0.18)]

## Where the magazine is at t: "gun" (seated), "hand" (carried), "none" (between drop and fresh).
static func magazine_state(t: float) -> String:
	if t < GRAB or t >= SEATED:
		return "gun"
	if t < RELEASE:
		return "hand"
	if t < FRESH:
		return "none"
	return "hand"

## Gun tuck toward the player: 0 at rest, 1 while the hand works the magazine.
static func tuck(t: float) -> float:
	return smoothstep(0.0, 0.14, t) * (1.0 - smoothstep(0.84, 1.0, t))

static func _ease(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)
