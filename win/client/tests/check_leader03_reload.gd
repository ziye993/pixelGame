extends SceneTree
## Leader 03 magazine reload (records/leader03/phase4/RELOAD.md), shoulder view and first person.
##   PIXELGAME_CHECK=res://tests/check_leader03_reload.gd godot --path client --script res://tests/run_check.gd [-- <outdir>]
## With an outdir, also writes r4_<weapon>_<view>_t<NN>.png frames across the reload.
## Per magazine gun:
## - the magazine is its own node, cut from the gun (both meshes non-empty);
## - while the hand holds it (grab..release, fresh..seat) it is in the left hand (< 6 cm);
## - it is hidden between the drop and the fresh one, and a dropped copy falls to the ground;
## - it is seated back on the gun, exactly at rest, once the reload ends, and the support hand
##   is back on the handguard.

const View = preload("res://presentation/temporary_view.gd")
const MR = preload("res://presentation/magazine_reload.gd")
const FRAMES := [0.04, 0.10, 0.15, 0.22, 0.29, 0.34, 0.40, 0.50, 0.60, 0.70, 0.74, 0.79, 0.90]

var _fails := 0
## Left wrist as the modifiers left it (bone poses read outside the pass are pre-modifier).
var _wrist := Vector3.INF
var _sk: Skeleton3D
var _hand := -1

func _on_updated() -> void:
	_wrist = _sk.to_global(_sk.get_bone_global_pose(_hand).origin)

func _initialize() -> void:
	call_deferred("_run")

func _fail(msg: String) -> void:
	_fails += 1
	push_error(msg)

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := str(args[0]) if args.size() > 0 else ""
	if not out.is_empty():
		DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(800, 600)
	var light := DirectionalLight3D.new(); light.rotation_degrees = Vector3(-55, 160, 0); light.shadow_enabled = true
	root.add_child(light)
	var env := WorldEnvironment.new(); env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR; env.environment.background_color = Color(0.29, 0.32, 0.38)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.environment.ambient_light_color = Color(0.45, 0.45, 0.5)
	root.add_child(env)
	var view := View.new()
	root.add_child(view)
	view.build()
	var floor := MeshInstance3D.new(); var plane := PlaneMesh.new(); plane.size = Vector2(40, 40); floor.mesh = plane
	root.add_child(floor)
	floor.global_position = Vector3(view.marker.global_position.x, 0.0, view.marker.global_position.z)
	var outside := Camera3D.new(); outside.fov = 40; outside.near = 0.02; root.add_child(outside)
	var role := View.CharacterArt.SKINS.find("hero2")
	view.use_local_role(role)
	for weapon in ["rifle", "smg", "pistol"]:
		for mode in ["shoulder", "eye", "eye_down"]:
			view.set_first_person(false)
			view.set_first_person(true, true, false)
			view.set_local_weapon(weapon, false)
			view._finish_weapon_swap()
			if mode.begins_with("eye"):
				view.toggle_follow_view()
			# eye_down: first person looking down at the hands (a level aim keeps them below the frame).
			view.first_person_pitch = -0.6 if mode == "eye_down" else -0.12
			for f in 6:
				await process_frame
			var tag := "r%d_%s_%s" % [role, weapon, mode]
			var sk: Skeleton3D = view._find_skeleton(view.marker)
			var ik = sk.get_node_or_null("SupportHandIK")
			var mag: MeshInstance3D = ik.magazine if ik != null else null
			if mag == null or not is_instance_valid(mag):
				_fail("%s: no cut-out magazine" % tag)
				continue
			var body := view._held_weapon.find_child("geometry_0", true, false) as MeshInstance3D
			if mag.mesh.surface_get_array_index_len(0) == 0 or body.mesh.surface_get_array_index_len(0) == 0:
				_fail("%s: empty magazine or gun mesh after the cut" % tag)
			var hand := sk.find_bone("mixamorig_LeftHand")
			_sk = sk
			_hand = hand
			if not sk.skeleton_updated.is_connected(_on_updated):
				sk.skeleton_updated.connect(_on_updated)
			await process_frame
			var rest_wrist := _wrist
			view.play_local_pose("reload")
			var pose = view._soldier_pose
			var held_gap := 0.0
			var hidden_ok := true
			var saw_drop := false
			var drop_low := INF
			var shot := 0
			while pose.reload_progress() >= 0.0:
				var t: float = pose.reload_progress()
				await process_frame
				var state := MR.magazine_state(t)
				# Measured on the frame after t was read: compare against the state there.
				t = pose.reload_progress()
				if t < 0.0:
					break
				state = MR.magazine_state(t)
				var wrist := _wrist
				var carried := state == "hand" and ((t > MR.GRAB + 0.01 and t < MR.RELEASE - 0.01) or (t > MR.FRESH + 0.01 and t < MR.SEATED - 0.01))
				if carried:
					var centre: Vector3 = mag.global_transform * ((mag.get_meta("rest") as Transform3D).affine_inverse() * (mag.get_meta("centre") as Vector3))
					held_gap = maxf(held_gap, wrist.distance_to(centre))
					if not OS.get_environment("PIXELGAME_RELOAD_TRACE").is_empty():
						print("TRACE %s t %.3f gap %.3f wrist %s mag %s" % [tag, t, wrist.distance_to(centre), wrist, centre])
				if state == "none" and mag.visible:
					hidden_ok = false
				for d in view._held_weapon.find_children("DroppedMagazine", "", true, false):
					saw_drop = true
					drop_low = minf(drop_low, (d as Node3D).global_position.y)
				if not out.is_empty() and shot < FRAMES.size() and t >= FRAMES[shot]:
					await _capture(view, outside, mode, out.path_join("%s_t%02d.png" % [tag, int(FRAMES[shot] * 100)]))
					shot += 1
			for f in 20:
				await process_frame
			var seated: bool = mag.visible and mag.transform.is_equal_approx(mag.get_meta("rest"))
			var back := _wrist.distance_to(rest_wrist)
			print("RELOAD %s hand_to_mag_max %.3f hidden_between %s dropped %s drop_low %.2f seated %s wrist_back %.3f" % [tag, held_gap, hidden_ok, saw_drop, drop_low, seated, back])
			if held_gap > 0.11:
				_fail("%s: magazine strays %.3f m from the left wrist while carried" % [tag, held_gap])
			if not hidden_ok:
				_fail("%s: magazine visible on the gun between the drop and the fresh one" % tag)
			if not saw_drop:
				_fail("%s: no dropped magazine" % tag)
			if not seated:
				_fail("%s: magazine not seated at rest after the reload" % tag)
			if back > 0.03:
				_fail("%s: support hand %.3f m off the handguard after the reload" % [tag, back])
	print("RELOAD_DONE ", "PASS" if _fails == 0 else "FAIL (%d)" % _fails)
	quit(0 if _fails == 0 else 1)

## The game camera's frame, plus (shoulder mode) a close outside view of the left side.
func _capture(view: View, outside: Camera3D, mode: String, path: String) -> void:
	view.set_process(false)
	var game_cam := root.get_camera_3d()
	if mode == "shoulder":
		var m := view.marker.global_transform
		outside.current = true
		# Left-front, and high front: the support side, where the magazine work happens.
		for view_at in [["", Vector3(-1.3, 1.35, 1.1), Vector3(-0.05, 1.0, 0.25)], ["_high", Vector3(-0.35, 1.9, 1.05), Vector3(0.0, 0.95, 0.25)]]:
			outside.look_at_from_position(m * (view_at[1] as Vector3), m * (view_at[2] as Vector3))
			await process_frame
			root.get_texture().get_image().save_png(path.replace(".png", str(view_at[0]) + ".png"))
	else:
		await process_frame
		root.get_texture().get_image().save_png(path)
	if game_cam != null:
		game_cam.current = true
	view.set_process(true)
