extends SceneTree
## Leader hold close-ups on the live game mount (shoulder view, aim pose running), for judging the
## grip, the support hand and the upper body while standing and moving.
##   PIXELGAME_CHECK=res://tests/capture_leader_hold.gd godot --path client --script res://tests/run_check.gd -- <outdir>
## Env: PIXELGAME_HOLD_WIDE (1 = whole-body views), PIXELGAME_HOLD_ROLE (default 4), PIXELGAME_HOLD_WEAPONS (default rifle,activity_engineer_laser,shotgun,pistol).
## Writes <outdir>/<weapon>_<still|move>_<frame>_<view>.png and prints HOLD lines (barrel-aim error). Capture only.

const View = preload("res://presentation/temporary_view.gd")
# camera [position, look-at] in the marker's space (character faces +Z)
const VIEWS := {
	"side_R": [Vector3(-1.1, 1.25, 0.35), Vector3(0, 1.1, 0.3)],
	"side_L": [Vector3(1.1, 1.25, 0.35), Vector3(0, 1.1, 0.3)],
	"front34": [Vector3(-0.7, 1.3, 1.2), Vector3(0, 1.1, 0.25)],
	"top": [Vector3(-0.15, 2.0, 0.35), Vector3(0, 1.1, 0.35)],
	"left_hand": [Vector3(0.45, 1.05, 0.75), Vector3(0, 1.1, 0.35)],
}

## PIXELGAME_HOLD_WIDE=1: whole-body framings, for long weapons such as the hammer.
const WIDE_VIEWS := {
	"wide_side_R": [Vector3(-2.6, 1.1, 0.3), Vector3(0, 0.95, 0.3)],
	"wide_front34": [Vector3(-1.7, 1.3, 2.2), Vector3(0, 0.95, 0.25)],
	"wide_side_L": [Vector3(2.6, 1.1, 0.3), Vector3(0, 0.95, 0.3)],
}

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := str(args[0]) if args.size() > 0 else ProjectSettings.globalize_path("res://../records/leader03/phase4/hold")
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(640, 640)
	var light := DirectionalLight3D.new(); light.rotation_degrees = Vector3(-50, 150, 0); root.add_child(light)
	var env := WorldEnvironment.new(); env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR; env.environment.background_color = Color(0.29, 0.32, 0.38)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.environment.ambient_light_color = Color(0.6, 0.6, 0.65)
	root.add_child(env)
	var view := View.new()
	root.add_child(view)
	view.build()
	var role := int(OS.get_environment("PIXELGAME_HOLD_ROLE")) if not OS.get_environment("PIXELGAME_HOLD_ROLE").is_empty() else 4
	view.use_local_role(role)
	view.set_first_person(true, true, false)
	var cam := Camera3D.new(); cam.fov = 40; cam.near = 0.02; root.add_child(cam)
	var weapons := (OS.get_environment("PIXELGAME_HOLD_WEAPONS") if not OS.get_environment("PIXELGAME_HOLD_WEAPONS").is_empty() else "rifle,activity_engineer_laser,shotgun,pistol").split(",", false)
	var n := 0
	for weapon in weapons:
		view.set_local_weapon(weapon, false)
		view._finish_weapon_swap()
		for moving in [false, true]:
			view.set_local_player_motion(Vector2(0, 1) if moving else Vector2.ZERO)
			view.first_person_pitch = -0.08
			for shot in 3:
				for f in 11:
					await process_frame
				print("HOLD %s %s frame %d barrel-aim %.2f deg" % [weapon, "move" if moving else "still", shot, view.barrel_aim_error_deg()])
				var sk := view._find_skeleton(view.marker)
				var sh := sk.to_global(sk.get_bone_global_pose(sk.find_bone("mixamorig_LeftArm")).origin)
				var el := sk.to_global(sk.get_bone_global_pose(sk.find_bone("mixamorig_LeftForeArm")).origin)
				var wr := sk.to_global(sk.get_bone_global_pose(sk.find_bone("mixamorig_LeftHand")).origin)
				var ik = sk.get_node_or_null("SupportHandIK")
				var wrap: Dictionary = ik._wrap_grip(sk, view._weapon_pivot.global_transform.orthonormalized()) if ik != null and not "pistol" in weapon else {}
				var target: Vector3 = wrap.get("wrist", wr)
				var rsh := sk.to_global(sk.get_bone_global_pose(sk.find_bone("mixamorig_RightArm")).origin)
				if ik != null and shot == 0 and not moving and weapon != "hammer":
					var hold: Transform3D = view._weapon_pivot.global_transform.orthonormalized()
					var c: Vector3 = ik._underside_contact()
					var row := ""
					for f in [0.0, 0.1, 0.2, 0.3, 0.4, 0.5]:
						row += " f%.1f:%.3f" % [f, sh.distance_to(hold * Vector3(0, f * view._soldier_pose.muzzle_offset.length(), 0.03))]
					print("HOLDGEO %s barrel_len %.3f m contact_y %.3f (%.2f) | left shoulder to barrel line%s" % [weapon, view._soldier_pose.muzzle_offset.length(), c.y, c.y / view._soldier_pose.muzzle_offset.length(), row])
				print("HOLDDBG %s reach %.3f need %.3f wrist_miss %.3f | right shoulder->grip %.3f | gun %.3f m" % [weapon, sh.distance_to(el) + el.distance_to(wr), sh.distance_to(target), wr.distance_to(target), rsh.distance_to(view._weapon_pivot.global_position), view._models.model_bounds(view._held_weapon).size.length()])
				# Freeze the frame (view and animation) and look through the capture camera.
				view.set_process(false)
				var anim := view._find_animation_player(view.marker)
				anim.pause()
				var game_cam := root.get_camera_3d()
				var views: Dictionary = WIDE_VIEWS if OS.get_environment("PIXELGAME_HOLD_WIDE") == "1" else VIEWS
				for v in views:
					cam.current = true
					var m := view.marker.global_transform
					cam.look_at_from_position(m * views[v][0], m * views[v][1])
					await process_frame
					await process_frame
					root.get_texture().get_image().save_png(out.path_join("%s_%s_%d_%s.png" % [weapon, "move" if moving else "still", shot, v]))
					n += 1
				if game_cam != null and game_cam != cam:
					game_cam.current = true
				anim.play()
				view.set_process(true)
	print("HOLD_DONE ", n)
	quit(0)
