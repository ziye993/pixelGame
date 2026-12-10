extends SceneTree

# Renders the real fixed development map from the three official camera
# perspectives (first-person, over-the-shoulder, true top-down) so art passes
# can be compared frame-for-frame against the same scene.
#
#   Godot --path win/client --script res://tests/render_perspective_review.gd -- <mode> [tag]
#   mode: first | follow | topdown | overhead (legacy angled death camera)
#   env:  PIXELGAME_REVIEW_WEAPON, PIXELGAME_REVIEW_SIZE (e.g. 1920x1080),
#         PIXELGAME_REVIEW_TILT (top-down lean from straight down, degrees)

const View = preload("res://presentation/temporary_view.gd")
const MAP_PATH := "res://../assets/maps/map_20260731_121503.png"
const CELL_KINDS := {
	"808080": "brick", "abffb5": "grass", "1b5e20": "tree", "c46a2d": "iron", "8d6e63": "crate",
}

func _initialize() -> void:
	call_deferred("_render")

func _load_map() -> Dictionary:
	var image := Image.load_from_file(ProjectSettings.globalize_path(MAP_PATH))
	var tiles := ""
	var cells: Array = []
	for y in image.get_height():
		for x in image.get_width():
			var hex := image.get_pixel(x, y).to_html(false).to_lower()
			var code := "0"
			if hex == "000000":
				code = "1"
			elif hex == "2196f3":
				code = "2"
			elif CELL_KINDS.has(hex):
				cells.append({"x": x, "y": y, "kind": CELL_KINDS[hex]})
			tiles += code
	return {"width": image.get_width(), "height": image.get_height(), "tiles": tiles, "cells": cells}

func _open_tile(map: Dictionary, near: Vector2i) -> Vector2i:
	var occupied := {}
	for cell in map.cells:
		occupied[Vector2i(cell.x, cell.y)] = true
	for radius in 40:
		for dy in range(-radius, radius + 1):
			for dx in range(-radius, radius + 1):
				var tile := near + Vector2i(dx, dy)
				var index := tile.y * int(map.width) + tile.x
				if index >= 0 and index < str(map.tiles).length() and str(map.tiles)[index] == "0" and not occupied.has(tile):
					var clear := true
					for oy in range(-2, 3):
						for ox in range(-2, 3):
							if occupied.has(tile + Vector2i(ox, oy)):
								clear = false
					if clear:
						return tile
	return near

func _render() -> void:
	var size_arg := OS.get_environment("PIXELGAME_REVIEW_SIZE")
	root.size = Vector2i(1600, 900) if size_arg.is_empty() else Vector2i(int(size_arg.get_slice("x", 0)), int(size_arg.get_slice("x", 1)))
	var args := OS.get_cmdline_user_args()
	var mode := "first" if args.is_empty() else str(args[0])
	var tag := "" if args.size() < 2 else "-" + str(args[1])
	var map := _load_map()
	var view := View.new()
	root.add_child(view)
	view.build()
	view.show_map(int(map.width), int(map.height), str(map.tiles))
	view.show_cells(map.cells)
	var focus_env := OS.get_environment("PIXELGAME_REVIEW_TILE")
	var near := Vector2i(int(map.width) / 2, int(map.height) / 2)
	if not focus_env.is_empty():
		near = Vector2i(int(focus_env.get_slice(",", 0)), int(focus_env.get_slice(",", 1)))
	var tile := _open_tile(map, near)
	var at := Vector3(tile.x + 0.5, 0.0, tile.y + 0.5)
	var role_env := OS.get_environment("PIXELGAME_REVIEW_ROLE")
	view.use_local_role(3 if role_env.is_empty() else int(role_env))
	view.marker.show()
	view.place(at)
	var weapon := OS.get_environment("PIXELGAME_REVIEW_WEAPON")
	if weapon.is_empty():
		weapon = "rifle"
	view.set_local_weapon(weapon)
	view.set_local_player_motion(Vector2.ZERO)
	view.show_actors({
		"red-unit": at + Vector3(-2.5, 0, 4.0),
		"blue-unit": at + Vector3(1.8, 0, 5.5),
		"bot-art": at + Vector3(3.2, 0, 2.6),
	}, at, 100)
	var phase_env := OS.get_environment("PIXELGAME_REVIEW_PHASE")
	var scene := {"phase": "freeForAll" if phase_env.is_empty() else phase_env, "monsters": [
		{"id": 1, "kind": "heavy", "x": at.x + 3.0, "y": at.z + 8.0, "hp": 150},
		{"id": 2, "kind": "dog", "x": at.x - 1.5, "y": at.z + 7.0, "hp": 100},
		{"id": 3, "kind": "flying", "x": at.x + 0.5, "y": at.z + 10.0, "hp": 90},
	]}
	var ship_env := OS.get_environment("PIXELGAME_REVIEW_SHIP")
	if not ship_env.is_empty():
		scene["shipX"] = int(at.x + float(ship_env.get_slice(",", 0)))
		scene["shipY"] = int(at.z + float(ship_env.get_slice(",", 1)))
	# PIXELGAME_REVIEW_STRUCTURES=1: a few built defences and one blueprint.
	if OS.get_environment("PIXELGAME_REVIEW_STRUCTURES") == "1":
		scene["structures"] = [
			{"id": 901, "kind": "wall", "x": int(at.x) - 2, "y": int(at.z) + 2, "z": 0, "complete": true, "hp": 100},
			{"id": 902, "kind": "wall", "x": int(at.x) - 1, "y": int(at.z) + 2, "z": 0, "complete": true, "hp": 100},
			{"id": 903, "kind": "machineGun", "x": int(at.x) + 1, "y": int(at.z) + 2, "z": 0, "complete": true, "hp": 100},
			{"id": 904, "kind": "closeDefenseGun", "x": int(at.x) + 3, "y": int(at.z) + 1, "z": 0, "complete": true, "hp": 100},
			{"id": 905, "kind": "antiAirGun", "x": int(at.x) - 4, "y": int(at.z), "z": 0, "complete": false, "hp": 100},
		]
	# PIXELGAME_REVIEW_SHOP=span: a shop (server shop_spot layout) just ahead.
	var shop_env := OS.get_environment("PIXELGAME_REVIEW_SHOP")
	if not shop_env.is_empty():
		var span := int(shop_env)
		var sx := tile.x - span / 2
		var sy := tile.y - span - 3
		view.show_shops([{"id": "review_shop", "x": sx, "y": sy, "w": span, "h": span, "doors": [
			{"x": sx + span / 2, "y": sy}, {"x": sx + span - 1, "y": sy + span / 2},
			{"x": sx + span / 2, "y": sy + span - 1}, {"x": sx, "y": sy + span / 2}]}])
	view.show_activity(scene)
	view.set_health_roster("local", 100, {}, scene)
	view.show_drops({"yellow": at + Vector3(-1.2, 0, 1.4), "green": at + Vector3(1.0, 0, 2.2)})
	view.set_process(true)
	view.first_person_yaw = 0.0
	view.first_person_pitch = -0.08
	match mode:
		"first":
			view.set_first_person(true)
		"follow":
			view.set_first_person(true, true)
		"topdown":
			if not OS.get_environment("PIXELGAME_REVIEW_TILT").is_empty():
				view.top_down_tilt_deg = float(OS.get_environment("PIXELGAME_REVIEW_TILT"))
			view.set_first_person(true)
			view.toggle_top_down()
			for i in 3:
				await process_frame
			# Put the cursor on the red soldier, as a player lining up a shot would.
			view.look_first_person(Vector2(-60, -170))
		_:
			pass
	# PIXELGAME_REVIEW_HUD=1: build the real HUD (dock, minimap, compass,
	# reticle) over the view, wired the way main.gd wires it.
	if OS.get_environment("PIXELGAME_REVIEW_HUD") == "1":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		var hud = load("res://ui/temporary_hud.gd").new()
		root.add_child(hud)
		hud.build()
		hud.set_player_skin(3 if role_env.is_empty() else int(role_env))
		var reticle = load("res://ui/aim_reticle.gd").new()
		reticle.player_view = view
		hud.add_child(reticle)
		reticle.set_aim_state(true)
		var minimap = load("res://ui/activity_minimap.gd").new()
		hud.add_child(minimap)
		minimap.build()
		var hud_scene := scene.duplicate(true)
		hud_scene["shipX"] = int(at.x) - 18
		hud_scene["shipY"] = int(at.z) + 22
		hud_scene["buildHalfExtent"] = 6
		hud.show_activity_state(hud_scene)
		hud.show_vitals(84, 100, "", "", 72)
		hud.show_equipment(weapon, 24, 90)
		hud.show_weapon_slots(1, weapon, "pistol")
		var ship := Node3D.new()
		view.add_child(ship)
		ship.global_position = Vector3(hud_scene.shipX + 0.5, 0.0, hud_scene.shipY + 0.5)
		hud.compass.set_target(ship, "Ship", view.marker, Vector3.UP * 5.0)
		var top_down: bool = view.first_person and view.top_down_view
		hud.set_top_down(top_down)
		minimap.show_state(Vector2i(int(map.width), int(map.height)), hud_scene, Vector2(at.x, at.z), Vector2(at.x, at.z), true, false)
		minimap.set_heading(view.facing_bearing() if top_down else hud.compass.heading)
	if OS.get_environment("PIXELGAME_REVIEW_FIRE") == "1":
		view.play_local_weapon_fire(weapon, 0.0)
	for i in (60 if mode == "topdown" else 8):
		await process_frame
	# PIXELGAME_REVIEW_SHOULDER="x,y,z,rx,ry,rz": try a first-person hold pose.
	var pose := OS.get_environment("PIXELGAME_REVIEW_SHOULDER")
	if not pose.is_empty() and is_instance_valid(view._first_person_arm):
		var v := pose.split_floats(",")
		var shoulder := view._first_person_arm.get_node("FirstPersonRightShoulder") as Node3D
		shoulder.position = Vector3(v[0], v[1], v[2])
		shoulder.rotation_degrees = Vector3(v[3], v[4], v[5])
		for i in 4:
			await process_frame
	# PIXELGAME_REVIEW_HIDE=weapon|body: isolate which part draws a pixel.
	match OS.get_environment("PIXELGAME_REVIEW_HIDE"):
		"weapon":
			if is_instance_valid(view._held_weapon):
				view._held_weapon.hide()
		"body":
			for mesh in view.marker.find_children("*", "GeometryInstance3D", true, false):
				(mesh as GeometryInstance3D).hide()
	# PIXELGAME_REVIEW_INSPECT=side|front|close: keep the first-person rig and
	# pose live but render from an outside camera, to see the local arms.
	var inspect := OS.get_environment("PIXELGAME_REVIEW_INSPECT")
	if not inspect.is_empty():
		view.set_process(false)
		var eye: Camera3D = view.get_node("TEMPORARY_CAMERA")
		var outside := Camera3D.new()
		outside.fov = 30.0
		outside.near = 0.01
		view.add_child(outside)
		var forward := -eye.global_basis.z
		var right := eye.global_basis.x
		var offsets := {"side": right * 1.3 + Vector3.UP * 0.1, "front": forward * 1.6, "close": right * 0.55 - forward * 0.05, "left": -right * 0.9 + forward * 0.35 + Vector3.UP * 0.15, "under": forward * 0.9 - Vector3.UP * 0.7 - right * 0.2}
		outside.global_position = eye.global_position + offsets.get(inspect, right)
		outside.look_at(eye.global_position + forward * 0.3 - Vector3.UP * 0.25, Vector3.UP)
		outside.make_current()
		for i in 3:
			await process_frame
	# PIXELGAME_REVIEW_FRAMES=N: time N uncapped frames after a warm-up and
	# report mean and 95th-percentile frame time for renderer comparisons.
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
		print("FRAME_TIME renderer=%s mode=%s size=%s mean=%.2fms p95=%.2fms" % [
			RenderingServer.get_current_rendering_method(), mode, root.size,
			total / samples.size(), samples[int(samples.size() * 0.95)]])
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	var output := ProjectSettings.globalize_path("res://../run/perspective-review")
	DirAccess.make_dir_recursive_absolute(output)
	var path := output.path_join("%s%s.png" % [mode, tag])
	var result := frame.save_png(path) if frame != null else ERR_UNAVAILABLE
	print("PERSPECTIVE_REVIEW ", path, " ", result, " tile=", tile, " map=", map.width, "x", map.height)
	quit(0 if result == OK else 1)
