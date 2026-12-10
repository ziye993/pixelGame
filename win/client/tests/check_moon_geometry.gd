extends SceneTree

## P1 moon geometry check (design doc §7, P1 acceptance b, plus data integrity).
##   PIXELGAME_CHECK=res://tests/check_moon_geometry.gd godot --headless --path . --script res://tests/run_check.gd
## - the baked files match their manifest hashes (every client sees the same world)
## - face address <-> direction round-trips
## - every seam vertex has one position and one height from both faces (no cracks)
## - great circles through a site, the pole and a cube corner return to the start within 0.5 m
## - the parallel-transported frame never flips (forward stays continuous over the pole)

const Geo := preload("res://moon/moon_geometry.gd")
const MoonData := preload("res://moon/moon_data.gd")

var failures: Array[String] = []

func _initialize() -> void:
	var data := MoonData.new()
	if not data.load_baked(true) or not data.verified:
		failures.append("baked data: " + ", ".join(data.problems))
	else:
		_round_trip(data)
		_seams(data)
		_great_circles(data)
		_frame_continuity(data)
	if failures.is_empty():
		print("MOON_GEOMETRY_OK world=", data.world_hash.substr(0, 16))
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)

func _round_trip(data) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var worst := 0.0
	for k in 4000:
		var dir := Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)).normalized()
		var address := Geo.dir_to_face(dir, data.cells)
		var back := Geo.face_dir(int(address.face), float(address.i), float(address.j), data.cells)
		worst = maxf(worst, back.distance_to(dir))
	if worst > 1e-6:
		failures.append("round trip error %.3g" % worst)
	print("round trip worst ", worst)

func _seams(data) -> void:
	var cells: int = data.cells
	var worst_position := 0.0
	var height_mismatch := 0
	var checked := 0
	for face in 6:
		for edge in 4:
			for k in cells + 1:
				var i := k if edge < 2 else (0 if edge == 2 else cells)
				var j := (0 if edge == 0 else cells) if edge < 2 else k
				var dir := Geo.face_dir(face, i, j, cells)
				for other in 6:
					if other == face:
						continue
					var along := dir.dot(Geo.FACE_N[other])
					if along <= 0.0 or absf(along - dir.dot(Geo.FACE_N[face])) > 1e-6:
						continue
					var alpha := atan(dir.dot(Geo.FACE_A[other]) / along)
					var beta := atan(dir.dot(Geo.FACE_B[other]) / along)
					var oi := roundi((alpha + PI / 4.0) / (PI / 2.0) * cells)
					var oj := roundi((beta + PI / 4.0) / (PI / 2.0) * cells)
					var other_dir := Geo.face_dir(other, oi, oj, cells)
					worst_position = maxf(worst_position, (other_dir - dir).length() * data.radius)
					if absf(data.vertex_height(other, oi, oj) - data.vertex_height(face, i, j)) > data.quantum * 0.5:
						height_mismatch += 1
					checked += 1
	print("seam vertices checked ", checked, " worst position gap ", worst_position, " m, height mismatches ", height_mismatch)
	if checked < 12 * cells * 2:
		failures.append("seam check found too few shared vertices (%d)" % checked)
	if worst_position > 0.001:
		failures.append("seam position gap %.4f m" % worst_position)
	if height_mismatch > 0:
		failures.append("%d seam vertices have two heights (crack)" % height_mismatch)

func _great_circles(data) -> void:
	var site: Dictionary = data.sites[0]
	var starts := [
		[Vector3(site.dir[0], site.dir[1], site.dir[2]), Vector3(0.3, 1, 0)],
		[Vector3(1, 0, 0), Vector3(0, 1, 0)], # over both poles (face 2 and 3 centres)
		[Vector3(1, 1, 1), Vector3(1, -1, 0)], # through a cube corner
	]
	var step := 0.5 # metres per frame: 30 m/s at 60 Hz, a fast walker
	var radius: float = data.radius + 1.0
	for start in starts:
		var origin: Vector3 = start[0].normalized() * radius
		var heading: Vector3 = start[1]
		var position := origin
		var steps := roundi(TAU * radius / step)
		var last := TAU * radius - (steps - 1) * step
		var travelled := 0.0
		for n in steps:
			var next: Array = Geo.step(position, heading, step if n < steps - 1 else last)
			travelled += position.distance_to(next[0])
			position = next[0]
			heading = next[1]
		var miss := position.distance_to(origin)
		print("great circle from ", start[0], ": ", steps, " steps, path ", snappedf(travelled, 0.01), " m, miss ", snappedf(miss, 0.0001), " m")
		if miss > 0.5:
			failures.append("great circle from %s missed the start by %.3f m" % [start[0], miss])

func _frame_continuity(data) -> void:
	# Walk straight over the north pole carrying a transported frame; its forward
	# must keep matching the travel direction (no flip, no spin).
	var position: Vector3 = Vector3(0, 0, 1) * data.radius
	var heading := Vector3(0, 1, 0)
	var frame := Geo.frame(position.normalized(), heading)
	var worst := 1.0
	for n in 12000:
		var next: Array = Geo.step(position, heading, 0.5)
		position = next[0]
		heading = next[1]
		frame = Geo.transport(frame, position.normalized())
		worst = minf(worst, (-frame.z).dot(heading))
	print("frame continuity over the pole: worst forward alignment ", worst)
	if worst < 0.999:
		failures.append("transported frame drifted or flipped (alignment %.4f)" % worst)
