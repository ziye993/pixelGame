extends SceneTree

## P1 radial-gravity walker check on the baked moon (design doc §7, P1).
##   PIXELGAME_CHECK=res://tests/check_moon_walker.gd godot --headless --path . --script res://tests/run_check.gd
## At a site, a face seam, a cube corner and the pole: the walker drops onto the
## real collision, stands on it, walks, and never sinks through the surface.
## It also walks across a face seam to check that collision streams across faces.

const MoonWorld := preload("res://moon/moon_world.gd")
const Walker := preload("res://moon/moon_walker.gd")
const Geo := preload("res://moon/moon_geometry.gd")

const SPOTS := {
	"site_alpha": Vector3.ZERO,
	"seam": Vector3(1.0, 0.12, 1.0),
	"corner": Vector3(1.0, 1.0, 1.0),
	"pole": Vector3(0.0, 1.0, 0.0),
}

var failures: Array[String] = []
var world: Node3D
var walker: CharacterBody3D

func _initialize() -> void:
	_run.call_deferred()

func _frames(count: int) -> void:
	for n in count:
		await physics_frame

func _run() -> void:
	var started := Time.get_ticks_msec()
	world = MoonWorld.new()
	world.vegetation_enabled = false
	root.add_child(world)
	if not world.setup():
		failures.append("moon data failed to load")
		_finish()
		return
	print("moon loaded: ", world.chunks.size(), " chunks in ", Time.get_ticks_msec() - started, " ms")
	walker = Walker.new()
	walker.world = world
	root.add_child(walker)
	for spot in SPOTS:
		var dir: Vector3 = SPOTS[spot]
		if spot == "site_alpha":
			var site: Dictionary = world.data.site("site_alpha")
			dir = Vector3(site.dir[0], site.dir[1], site.dir[2])
		await _spot(spot, dir.normalized())
	await _seam_crossing()
	_finish()

func _spot(spot: String, dir: Vector3) -> void:
	walker.input_vector = Vector2.ZERO
	walker.spawn(dir, Vector3.UP if absf(dir.y) < 0.95 else Vector3.FORWARD, 1.5)
	await _frames(90)
	var settled: float = walker.clearance()
	var floor_ok: bool = walker.is_on_floor()
	var best_moved := 0.0
	var lowest := INF
	for turn in 4:
		var start: Vector3 = walker.global_position
		walker.input_vector = Vector2(0, 1)
		for n in 120:
			await physics_frame
			lowest = minf(lowest, walker.clearance())
		walker.input_vector = Vector2.ZERO
		best_moved = maxf(best_moved, walker.global_position.distance_to(start))
		if best_moved > 3.0:
			break
		walker.frame = Basis(walker.up(), PI / 2.0) * walker.frame
	var address := Geo.dir_to_face(walker.global_position.normalized(), world.data.cells)
	print("%s: face %d, on floor %s, clearance %.3f m, walked %.2f m, lowest clearance %.3f m" % [spot, address.face, floor_ok, settled, best_moved, lowest])
	if not floor_ok or absf(settled) > 0.35:
		failures.append("%s: walker did not settle on the ground (floor %s, clearance %.3f)" % [spot, floor_ok, settled])
	if best_moved < 3.0:
		failures.append("%s: walker could not walk 3 m in any direction (%.2f)" % [spot, best_moved])
	if lowest < -0.35:
		failures.append("%s: walker sank %.3f m below the surface" % [spot, -lowest])

func _seam_crossing() -> void:
	# Start 6 m on face 4's side of the +X/+Z seam and walk toward +X for 8 s.
	var seam := Vector3(1.0, 0.05, 1.0).normalized()
	var toward := Vector3(1, 0, -1).normalized()
	var start_dir: Vector3 = (seam * world.data.radius - toward * 6.0).normalized()
	walker.spawn(start_dir, toward, 1.0)
	await _frames(60)
	var before := int(Geo.dir_to_face(walker.global_position.normalized(), world.data.cells).face)
	walker.input_vector = Vector2(0, 1)
	walker.running = true
	var lowest := INF
	for n in 480:
		await physics_frame
		lowest = minf(lowest, walker.clearance())
	walker.input_vector = Vector2.ZERO
	var after := int(Geo.dir_to_face(walker.global_position.normalized(), world.data.cells).face)
	print("seam crossing: face %d -> %d, lowest clearance %.3f m" % [before, after, lowest])
	if before == after:
		failures.append("seam crossing: walker stayed on face %d" % before)
	if lowest < -0.35:
		failures.append("seam crossing: walker sank %.3f m" % -lowest)

func _finish() -> void:
	if failures.is_empty():
		print("MOON_WALKER_OK")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)
