extends RefCounted

## Cube-sphere maths shared by the moon loader, walker, cameras and checks.
## Must match win/tools/moon_bake/bake.py exactly (FACES table and mapping).
## Design: win/docs/36-SPHERICAL-MOON-WORLD-DESIGN.md §4.1.
##
## Face address: (face 0..5, i, j) with i, j in [0, cells] along the face's a and b
## tangents. Equi-angular: alpha = -pi/4 + i * (pi/2) / cells.

const FACE_N: Array[Vector3] = [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, -1, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]
const FACE_A: Array[Vector3] = [Vector3(0, 0, -1), Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(1, 0, 0), Vector3(1, 0, 0), Vector3(-1, 0, 0)]
const FACE_B: Array[Vector3] = [Vector3(0, 1, 0), Vector3(0, 1, 0), Vector3(0, 0, -1), Vector3(0, 0, 1), Vector3(0, 1, 0), Vector3(0, 1, 0)]

## Unit direction for a face address. Computed in double precision (GDScript floats)
## before the final Vector3, so seam vertices shared by two faces agree to float32.
static func face_dir(face: int, i: float, j: float, cells: int) -> Vector3:
	var ta := tan(-PI / 4.0 + i * (PI / 2.0) / cells)
	var tb := tan(-PI / 4.0 + j * (PI / 2.0) / cells)
	var n := FACE_N[face]
	var a := FACE_A[face]
	var b := FACE_B[face]
	var x := float(n.x) + ta * a.x + tb * b.x
	var y := float(n.y) + ta * a.y + tb * b.y
	var z := float(n.z) + ta * a.z + tb * b.z
	var length := sqrt(x * x + y * y + z * z)
	return Vector3(x / length, y / length, z / length)

## Face address of a direction: {face, i, j} with float i, j.
static func dir_to_face(dir: Vector3, cells: int) -> Dictionary:
	var ax := absf(dir.x)
	var ay := absf(dir.y)
	var az := absf(dir.z)
	var face := 0
	if ax >= ay and ax >= az:
		face = 0 if dir.x > 0.0 else 1
	elif ay >= az:
		face = 2 if dir.y > 0.0 else 3
	else:
		face = 4 if dir.z > 0.0 else 5
	var along := dir.dot(FACE_N[face])
	var alpha := atan(dir.dot(FACE_A[face]) / along)
	var beta := atan(dir.dot(FACE_B[face]) / along)
	return {
		"face": face,
		"i": (alpha + PI / 4.0) / (PI / 2.0) * cells,
		"j": (beta + PI / 4.0) / (PI / 2.0) * cells,
	}

## Rotates `basis` by the minimal rotation taking its Y axis onto `up`
## (parallel transport). Never derives a frame from a global north, so it
## has no singularity at the poles or cube corners.
static func transport(basis: Basis, up: Vector3) -> Basis:
	var old_up := basis.y.normalized()
	var new_up := up.normalized()
	var axis := old_up.cross(new_up)
	var s := axis.length()
	var result := basis
	if s > 1e-9:
		result = Basis(axis / s, atan2(s, old_up.dot(new_up))) * basis
	return result.orthonormalized()

## A right-handed frame with Y = up and -Z = forward projected onto the tangent plane.
static func frame(up: Vector3, forward_hint: Vector3) -> Basis:
	var y := up.normalized()
	var f := forward_hint - y * forward_hint.dot(y)
	if f.length_squared() < 1e-10:
		f = y.cross(Vector3.RIGHT if absf(y.x) < 0.9 else Vector3.FORWARD)
	f = f.normalized()
	var x := f.cross(y).normalized()
	return Basis(x, y, -f)

## One step of surface travel: move arc length `distance` along `heading` from
## `position` (radius kept) and transport the heading. Used for open-world
## dead-reckoning and by the geometry check.
static func step(position: Vector3, heading: Vector3, distance: float) -> Array:
	# Scalar doubles throughout; only the result is rounded to Vector3 (float32).
	var px := float(position.x)
	var py := float(position.y)
	var pz := float(position.z)
	var radius := sqrt(px * px + py * py + pz * pz)
	var ux := px / radius
	var uy := py / radius
	var uz := pz / radius
	var hx := float(heading.x)
	var hy := float(heading.y)
	var hz := float(heading.z)
	var along := hx * ux + hy * uy + hz * uz
	hx -= ux * along
	hy -= uy * along
	hz -= uz * along
	var hl := sqrt(hx * hx + hy * hy + hz * hz)
	hx /= hl
	hy /= hl
	hz /= hl
	# Exact great-circle advance by arc length `distance` at this radius.
	var angle := distance / radius
	var c := cos(angle)
	var s := sin(angle)
	var mx := ux * c + hx * s
	var my := uy * c + hy * s
	var mz := uz * c + hz * s
	var nx := hx * c - ux * s
	var ny := hy * c - uy * s
	var nz := hz * c - uz * s
	return [Vector3(mx * radius, my * radius, mz * radius), Vector3(nx, ny, nz)]
