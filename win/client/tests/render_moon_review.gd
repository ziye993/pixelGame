extends SceneTree

## P1 moon render review (design doc §7, P1 acceptance a and c).
##   Godot --path win/client --script res://tests/render_moon_review.gd
## Writes win/run/moon-review/<spot>-<camera>.png for site alpha, site beta,
## a face seam, a cube corner and the pole, in top-down and third-person, plus
## an orbit view. It also prints FRAME_TIME and GPU time per shot.
## env: PIXELGAME_REVIEW_SIZE (e.g. 1920x1080), PIXELGAME_REVIEW_FRAMES (timed frames, default 120)

const Dev := preload("res://moon/moon_dev.gd")

const SHOTS := ["site_alpha", "site_beta", "seam", "corner", "pole"]

var dev: Node3D
var output := ""

func _initialize() -> void:
	# Watchdog: a windowed run never hangs the pipeline.
	create_timer(420.0).timeout.connect(func(): push_error("render_moon_review timed out"); quit(3))
	_render.call_deferred()

func _render() -> void:
	var size_arg := OS.get_environment("PIXELGAME_REVIEW_SIZE")
	root.size = Vector2i(1600, 900) if size_arg.is_empty() else Vector2i(int(size_arg.get_slice("x", 0)), int(size_arg.get_slice("x", 1)))
	output = ProjectSettings.globalize_path("res://../run/moon-review")
	DirAccess.make_dir_recursive_absolute(output)
	var timed := int(OS.get_environment("PIXELGAME_REVIEW_FRAMES"))
	timed = 120 if timed <= 0 else timed
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	dev = Dev.new()
	dev.manual = false
	root.add_child(dev)
	# Adding the dev scene runs its setup (from _ready).
	if dev.world == null or dev.world.chunks.is_empty():
		quit(1)
		return
	print("moon ready, world ", dev.world.data.world_hash.substr(0, 16))
	var ok := true
	for spot in SHOTS:
		for top_down in [true, false]:
			dev.go_to(spot)
			dev.rig.top_down = top_down
			ok = await _shot("%s-%s" % [spot, "topdown" if top_down else "third"], timed) and ok
	ok = await _orbit() and ok
	quit(0 if ok else 1)

func _settle() -> void:
	for n in 600:
		await process_frame
		if n > 20 and dev.world.settled():
			break
	for n in 20:
		await process_frame

func _shot(label: String, timed: int) -> bool:
	await _settle()
	var samples: Array[float] = []
	var gpu := 0.0
	var last := Time.get_ticks_usec()
	for n in timed:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		samples.append((now - last) / 1000.0)
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid())
		last = now
	samples.sort()
	var total := 0.0
	for sample in samples:
		total += sample
	var stats: Dictionary = dev.world.stats
	print("FRAME_TIME %s mean=%.2fms p95=%.2fms gpu=%.2fms visible=%d L0=%d L1=%d L2=%d veg=%d" % [
		label, total / samples.size(), samples[int(samples.size() * 0.95)], gpu / timed,
		stats.visible, stats.lod0, stats.lod1, stats.lod2, stats.vegetation])
	return _save(label)

func _orbit() -> bool:
	dev.rig.process_mode = Node.PROCESS_MODE_DISABLED
	dev.process_mode = Node.PROCESS_MODE_DISABLED
	var camera: Camera3D = dev.rig.camera
	var dir := Vector3(0.45, 0.55, 0.7).normalized()
	camera.global_position = dir * dev.world.data.radius * 3.3
	camera.look_at(Vector3.ZERO, Vector3.UP)
	camera.fov = 40.0
	camera.far = dev.world.data.radius * 6.0
	camera.near = 5.0
	dev.world_environment.environment.fog_enabled = false
	dev.world.update(camera.global_position)
	for n in 10:
		await process_frame
	return _save("orbit")

func _save(label: String) -> bool:
	var frame := root.get_texture().get_image()
	var path := output.path_join(label + ".png")
	var result := frame.save_png(path) if frame != null else ERR_UNAVAILABLE
	print("MOON_REVIEW ", path, " ", result)
	return result == OK
