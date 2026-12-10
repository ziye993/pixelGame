extends SceneTree
## Leader 03: the camera does not shake while the character moves; only hits shake it.
##   PIXELGAME_CHECK=res://tests/check_camera_steady.gd godot --path client --script res://tests/run_check.gd
## First person and the shoulder view, standing, walking and running with the rifle: after the
## gait settles, the rendered camera's position (relative to the player's anchor) and its
## rotation must hold still over two seconds: peak-to-peak under STEADY_M and STEADY_RAD. A body
## lean may move the eye, but only as a slow glide, never at the gait's step rate.
## Then a hit (HitFeel.push_shake) must still move the camera by at least HIT_MIN_M.

const View = preload("res://presentation/temporary_view.gd")
const STEADY_M := 0.004
const STEADY_RAD := 0.002
const HIT_MIN_M := 0.01

var _fails := 0

func _initialize() -> void:
	call_deferred("_run")

func _fail(msg: String) -> void:
	_fails += 1
	push_error(msg)

func _run() -> void:
	root.size = Vector2i(800, 600)
	var view := View.new()
	root.add_child(view)
	view.build()
	view.use_local_role(View.CharacterArt.SKINS.find("hero2"))
	for mode in ["shoulder", "eye"]:
		for gait in ["still", "walk", "run"]:
			view.set_first_person(false)
			view.set_first_person(true, true, false)
			view.set_local_weapon("rifle", false)
			view._finish_weapon_swap()
			if mode == "eye":
				view.toggle_follow_view()
			view.first_person_pitch = -0.12
			view.set_local_player_motion(Vector2.ZERO if gait == "still" else Vector2(0, 1), gait == "run")
			# Let the gait and the eye's slow follow settle (a few filter time constants).
			for f in 300:
				await process_frame
			var lo := Vector3.INF
			var hi := -Vector3.INF
			var turn := 0.0
			var cam: Camera3D = view._render_camera
			var first_basis := cam.global_basis
			for f in 120:
				await process_frame
				var p: Vector3 = cam.global_position - view.marker.global_position
				lo = lo.min(p)
				hi = hi.max(p)
				turn = maxf(turn, Quaternion(first_basis.orthonormalized()).angle_to(Quaternion(cam.global_basis.orthonormalized())))
			var spread := hi - lo
			var tag := "%s %s" % [mode, gait]
			print("CAMSTEADY %s spread x %.4f y %.4f z %.4f turn %.4f" % [tag, spread.x, spread.y, spread.z, turn])
			if spread.length() > STEADY_M:
				_fail("%s: camera moves %.4f m peak-to-peak (limit %.3f)" % [tag, spread.length(), STEADY_M])
			if turn > STEADY_RAD:
				_fail("%s: camera turns %.4f rad (limit %.3f)" % [tag, turn, STEADY_RAD])
			if gait == "run":
				# A hit still shakes the camera.
				var before: Vector3 = cam.global_position
				view._hit_feel.push_shake(40.0, Vector2(1, 0), mode == "eye")
				var moved := 0.0
				for f in 12:
					await process_frame
					moved = maxf(moved, (cam.global_position - view.marker.global_position).distance_to(before - view.marker.global_position))
				print("CAMSTEADY %s hit_shake %.4f" % [tag, moved])
				if moved < HIT_MIN_M:
					_fail("%s: a hit no longer shakes the camera (%.4f m)" % [tag, moved])
				for f in 60:
					await process_frame
	view.set_local_player_motion(Vector2.ZERO)
	print("CAMSTEADY_DONE ", "PASS" if _fails == 0 else "FAIL (%d)" % _fails)
	quit(0 if _fails == 0 else 1)
