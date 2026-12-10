extends SceneTree

# Renders the baked 10 km flat world (docs/37) through the real game view, so
# the terrain, rivers, bridges and spawn resources can be reviewed without
# controlling a game window.
#
#   Godot --path win/client --script res://tests/render_flat_world_review.gd -- <mode> [tag]
#   mode: follow | topdown | first | aerial
#   env:  PIXELGAME_REVIEW_TILE=x,y (default: the spawn), PIXELGAME_REVIEW_YAW (degrees),
#         PIXELGAME_REVIEW_FRAMES=N (frame timing), PIXELGAME_REVIEW_SIZE=WxH
# Output: win/run/flat-world-review/<mode><tag>.png

const View = preload("res://presentation/temporary_view.gd")
const CELL_KINDS := {3: "brick", 4: "grass", 5: "tree", 6: "iron", 7: "crate"}

func _initialize() -> void:
	# Never hang a review run (a failed compile would otherwise idle forever).
	create_timer(300).timeout.connect(func() -> void: quit(3))
	call_deferred("_render")

## Steps the lift from `point` (re-arming it first) until `share` of a ride
## has passed; returns where the rider is.
func _ride(ride: RefCounted, point: Vector2, share: float) -> Vector2:
	ride.update(point + Vector2(40, 0), 0.0)
	ride.set("_armed", true)
	var elapsed := 0.0
	while elapsed < share * ride.DURATION + 0.01:
		var next: Variant = ride.update(point, 0.05)
		if next is Vector2:
			point = next
		elif elapsed > 0.0:
			break
		elapsed += 0.05
	return point

func _render() -> void:
	var size_arg := OS.get_environment("PIXELGAME_REVIEW_SIZE")
	root.size = Vector2i(1600, 900) if size_arg.is_empty() else Vector2i(int(size_arg.get_slice("x", 0)), int(size_arg.get_slice("x", 1)))
	var args := OS.get_cmdline_user_args()
	var mode := "follow" if args.is_empty() else str(args[0])
	var tag := "" if args.size() < 2 else "-" + str(args[1])
	var problem := []
	var world := BakedWorldTiles.open("world_flat10k", "", problem)
	if world == null:
		push_error("flat world: %s" % [problem])
		quit(1)
		return
	var spawn: Array = world.manifest.spawn
	var tile := Vector2i(int(spawn[0]), int(spawn[1]))
	var focus_env := OS.get_environment("PIXELGAME_REVIEW_TILE")
	if not focus_env.is_empty():
		tile = Vector2i(int(focus_env.get_slice(",", 0)), int(focus_env.get_slice(",", 1)))
	var view := View.new()
	root.add_child(view)
	view.build()
	view.show_map(world.width, world.height, world)
	# Resource cells around the focus, as the server would reveal them.
	var cells := []
	for y in range(tile.y - 60, tile.y + 61):
		for x in range(tile.x - 60, tile.x + 61):
			var code := world.code(x, y)
			if CELL_KINDS.has(code):
				cells.append({"x": x, "y": y, "kind": CELL_KINDS[code], "hp": 3})
	view.show_cells(cells)
	# The baked shops, with a door in the middle of each side (server shop_spot).
	var shops := []
	for index in world.manifest.get("shops", []).size():
		var row: Dictionary = world.manifest.shops[index]
		var span := int(row.size)
		var sx := int(row.x)
		var sy := int(row.y)
		shops.append({"id": "shop_%d" % index, "x": sx, "y": sy, "w": span, "h": span, "doors": [
			{"x": sx + span / 2, "y": sy}, {"x": sx + span - 1, "y": sy + span / 2},
			{"x": sx + span / 2, "y": sy + span - 1}, {"x": sx, "y": sy + span / 2}]})
	view.show_shops(shops)
	var at := ClientConfig.tile_to_world(tile.x + 0.5, tile.y + 0.5)
	view.use_local_role(3)
	view.marker.show()
	view.place(at)
	view.set_local_weapon("rifle")
	view.set_local_player_motion(Vector2.ZERO)
	view.show_actors({}, at, 100)
	view.set_process(true)
	view.first_person_yaw = deg_to_rad(float(OS.get_environment("PIXELGAME_REVIEW_YAW")))
	view.first_person_pitch = -0.08
	match mode:
		"first":
			view.set_first_person(true)
		"follow":
			view.set_first_person(true, true)
		"topdown":
			view.set_first_person(true)
			view.toggle_top_down()
		_:
			pass
	for i in 30:
		await process_frame
	var terrain: Node = view.get_node("FlatWorldTerrain")
	# PIXELGAME_REVIEW_HIDE=Water|FarTerrain|SeaFloor: isolate a terrain layer.
	var hide := OS.get_environment("PIXELGAME_REVIEW_HIDE")
	if not hide.is_empty() and terrain.has_node(hide):
		(terrain.get_node(hide) as Node3D).hide()
	# PIXELGAME_REVIEW_LIFT=auto|metres: lower the world as on a lift zone (summit city).
	var lift_env := OS.get_environment("PIXELGAME_REVIEW_LIFT")
	if not lift_env.is_empty():
		var lift: float = terrain.lift_height_at(at.x, at.z) if lift_env == "auto" else float(lift_env)
		terrain.set_view_lift(lift)
		terrain.set_cabin_height(lift)
	# PIXELGAME_REVIEW_RIDE=0..1: ride the summit lift up from the tunnel cabin
	# and stop at that share of the ride; 1 also rides back down and checks both landings.
	var ride_env := OS.get_environment("PIXELGAME_REVIEW_RIDE")
	if not ride_env.is_empty():
		var ride: RefCounted = load("res://presentation/flat_world_lift.gd").new()
		ride.terrain = terrain
		var point := Vector2(float(terrain.elevator.bottom[0]), float(terrain.elevator.bottom[1]))
		point = _ride(ride, point, float(ride_env))
		if float(ride_env) >= 1.0:
			var height := float(terrain.elevator.height)
			var up_ok: bool = world.code(int(point.x), int(point.y)) == 0 and is_equal_approx(terrain.view_lift, height)
			print("RIDE up end=%s lift=%.1f ok=%s" % [point, terrain.view_lift, up_ok])
			# Walk away and back onto the gangway, then ride down.
			point = _ride(ride, Vector2(float(terrain.elevator.top[0]), float(terrain.elevator.top[1])), 1.0)
			var down_ok: bool = world.code(int(point.x), int(point.y)) == 0 and is_zero_approx(terrain.view_lift)
			print("RIDE down end=%s lift=%.1f ok=%s" % [point, terrain.view_lift, down_ok])
			if not (up_ok and down_ok):
				push_error("summit lift ride failed")
				quit(1)
				return
		at = ClientConfig.tile_to_world(point.x, point.y)
		view.place(at)
		view.show_actors({}, at, 100)
		print("RIDE lift=%.1f at=%s" % [terrain.view_lift, point])
	while terrain.pending_chunks() > 0:
		await process_frame
	if mode == "fly":
		# Development fly camera: hold W + Space for 2 s, then hover.
		var fly: Node3D = load("res://presentation/dev_fly_camera.gd").new()
		root.add_child(fly)
		fly.view = view
		fly.terrain = terrain
		view.set_first_person(true, true)
		await process_frame
		fly.set_active(true)
		fly._speed_index = 5
		var marker_before: Vector3 = view.marker.global_position
		var start: Vector3 = fly._camera.global_position
		for key in [KEY_W, KEY_SPACE, KEY_SHIFT]:
			var press := InputEventKey.new()
			press.physical_keycode = key
			press.keycode = key
			press.pressed = true
			Input.parse_input_event(press)
		var began := Time.get_ticks_msec()
		while Time.get_ticks_msec() - began < 2000:
			await process_frame
		for key in [KEY_W, KEY_SPACE, KEY_SHIFT]:
			var release := InputEventKey.new()
			release.physical_keycode = key
			release.keycode = key
			release.pressed = false
			Input.parse_input_event(release)
		await process_frame
		var hover: Vector3 = fly._camera.global_position
		for i in 20:
			await process_frame
		var moved := start.distance_to(hover)
		var drift := hover.distance_to(fly._camera.global_position)
		print("FLY moved=%.0fm climbed=%.0fm hover_drift=%.3fm marker_moved=%.3f current=%s" % [
			moved, hover.y - start.y, drift, marker_before.distance_to(view.marker.global_position), fly._camera.current])
		if moved < 100.0 or hover.y - start.y < 50.0 or drift > 0.01 or not fly._camera.current:
			push_error("fly camera did not fly / hover")
			quit(1)
			return
		# PIXELGAME_REVIEW_FLY_PITCH (degrees, negative looks down) after the flight.
		if not OS.get_environment("PIXELGAME_REVIEW_FLY_PITCH").is_empty():
			fly._pitch = deg_to_rad(float(OS.get_environment("PIXELGAME_REVIEW_FLY_PITCH")))
			for i in 5:
				await process_frame
		while terrain.pending_chunks() > 0:
			await process_frame
	if mode == "aerial" or mode == "close":
		# A high oblique camera over the focus to show relief, rivers and bridges
		# ("close": a near oblique view for props such as the shop railings).
		view.set_process(false)
		var camera := Camera3D.new()
		camera.fov = 55.0
		camera.far = 4000.0
		view.add_child(camera)
		var yaw := deg_to_rad(float(OS.get_environment("PIXELGAME_REVIEW_YAW")))
		var back := Vector3(sin(yaw), 0, cos(yaw))
		var default_reach := "260" if mode == "aerial" else "22"
		var reach := float(OS.get_environment("PIXELGAME_REVIEW_DIST") if OS.get_environment("PIXELGAME_REVIEW_DIST") != "" else default_reach)
		camera.global_position = at + back * reach + Vector3.UP * reach * 0.73
		camera.look_at(at, Vector3.UP)
		camera.make_current()
		var environment: Environment = view._environment
		environment.fog_density = 0.0012
	var timed := int(OS.get_environment("PIXELGAME_REVIEW_FRAMES"))
	if timed > 0:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0
		for i in 60:
			await process_frame
		var samples: Array[float] = []
		var last := Time.get_ticks_usec()
		for i in timed:
			await RenderingServer.frame_post_draw
			var now := Time.get_ticks_usec()
			samples.append((now - last) / 1000.0)
			last = now
		samples.sort()
		var total := 0.0
		for sample in samples:
			total += sample
		print("FRAME_TIME mode=%s mean=%.2fms p95=%.2fms" % [mode, total / samples.size(), samples[int(samples.size() * 0.95)]])
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	var output := ProjectSettings.globalize_path("res://../run/flat-world-review")
	DirAccess.make_dir_recursive_absolute(output)
	var path := output.path_join("%s%s.png" % [mode, tag])
	var result := frame.save_png(path) if frame != null else ERR_UNAVAILABLE
	print("FLAT_WORLD_REVIEW ", path, " ", result, " tile=", tile)
	quit(0 if result == OK else 1)
