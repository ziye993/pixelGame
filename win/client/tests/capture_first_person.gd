extends SceneTree
## First-person look on the live game mount: what the eye sees (no head), and an outside view
## of the same frame with the ground shadow (which must keep the head).
##   PIXELGAME_CHECK=res://tests/capture_first_person.gd godot --path client --script res://tests/run_check.gd -- <outdir>
## Env: PIXELGAME_FP_ROLES (default 0,3,4,5). Writes <outdir>/r<role>_<weapon>_<still|move>_<eye|outside|shadow>.png
## and prints FPHEAD lines: drawn (not shadow-only) triangles of the local body above the neck. Capture only.

const View = preload("res://presentation/temporary_view.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := str(args[0]) if args.size() > 0 else ProjectSettings.globalize_path("res://../records/leader03/phase4/first_person")
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(800, 600)
	var light := DirectionalLight3D.new(); light.rotation_degrees = Vector3(-55, 160, 0); light.shadow_enabled = true
	root.add_child(light)
	var env := WorldEnvironment.new(); env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR; env.environment.background_color = Color(0.29, 0.32, 0.38)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.environment.ambient_light_color = Color(0.45, 0.45, 0.5)
	root.add_child(env)
	var floor := MeshInstance3D.new(); var plane := PlaneMesh.new(); plane.size = Vector2(40, 40); floor.mesh = plane
	var floor_mat := StandardMaterial3D.new(); floor_mat.albedo_color = Color(0.78, 0.78, 0.74); floor.material_override = floor_mat
	root.add_child(floor)
	var view := View.new()
	if not OS.get_environment("PIXELGAME_FP_DROP").is_empty():
		view.first_person_eye_drop = float(OS.get_environment("PIXELGAME_FP_DROP"))
	root.add_child(view)
	view.build()
	floor.global_position = Vector3(view.marker.global_position.x, 0.0, view.marker.global_position.z)
	var outside := Camera3D.new(); outside.fov = 45; outside.near = 0.02; root.add_child(outside)
	var roles := (OS.get_environment("PIXELGAME_FP_ROLES") if not OS.get_environment("PIXELGAME_FP_ROLES").is_empty() else "0,3,4,5").split(",", false)
	var n := 0
	for r in roles:
		var role := int(r)
		view.use_local_role(role)
		view.set_first_person(false)
		view.set_first_person(true, false, false)
		var weapons := ["rifle", "pistol"]
		if View.CharacterArt.SKINS[role] == "hero2":
			weapons.append("hammer")
		for weapon in weapons:
			view.set_local_weapon(weapon, false)
			view._finish_weapon_swap()
			for moving in [false, true]:
				view.set_local_player_motion(Vector2(0, 1) if moving else Vector2.ZERO)
				view.first_person_pitch = -0.12
				for f in 14:
					await process_frame
				var tag := "r%d_%s_%s" % [role, weapon, "move" if moving else "still"]
				print("FPHEAD %s drawn_head_tris %d viewmodel %s pivot %s muzzle_on_screen %s screen_y muzzle,grip%s eye_gap %s" % [tag, drawn_head_tris(view), view._viewmodel_active(), view._weapon_pivot.name if is_instance_valid(view._weapon_pivot) else "none", _on_screen(view), _screen_y(view), _eye_gap(view)])
				view.set_process(false)
				var anim := view._find_animation_player(view.marker)
				anim.pause()
				var game_cam := root.get_camera_3d()
				await process_frame
				root.get_texture().get_image().save_png(out.path_join(tag + "_eye.png"))
				# The same hold seen looking further down (the pose follows the pitch).
				view.set_process(true); anim.play()
				for pitch: float in [-0.45, -0.8]:
					view.first_person_pitch = pitch
					for f in 10:
						await process_frame
					view.set_process(false); anim.pause()
					await process_frame
					root.get_texture().get_image().save_png(out.path_join("%s_eye%02d.png" % [tag, int(-pitch * 100)]))
					print("FPEYE %s pitch %.2f muzzle_on_screen %s" % [tag, pitch, _on_screen(view)])
					view.set_process(true); anim.play()
				view.first_person_pitch = -0.12
				for f in 10:
					await process_frame
				view.set_process(false); anim.pause()
				await process_frame
				var m := view.marker.global_transform
				outside.current = true
				for shot in [["outside", Vector3(-1.6, 1.5, 1.9), Vector3(0, 1.0, 0.2)], ["shadow", Vector3(0.0, 4.2, -0.6), Vector3(0, 0, 1.0)]]:
					outside.look_at_from_position(m * shot[1], m * shot[2])
					await process_frame
					await process_frame
					root.get_texture().get_image().save_png(out.path_join("%s_%s.png" % [tag, shot[0]]))
				n += 3
				if game_cam != null:
					game_cam.current = true
				anim.play()
				view.set_process(true)
	view.set_local_player_motion(Vector2.ZERO)
	print("FP_DONE ", n)
	quit(0)

## Screen height (0 top, 1 bottom) of the muzzle and the grip, from the game camera.
func _screen_y(view: View) -> String:
	var cam := root.get_camera_3d()
	if cam == null or not is_instance_valid(view._weapon_muzzle):
		return "-"
	var row := ""
	for at: Vector3 in [view._weapon_muzzle.global_position, view._weapon_pivot.global_position]:
		row += " %.2f" % (cam.unproject_position(at).y / float(root.size.y)) if not cam.is_position_behind(at) else " behind"
	return row

## Where the head's eye point lies from the camera, in the view's (forward, side, up) metres.
func _eye_gap(view: View) -> String:
	var cam := root.get_camera_3d()
	var yaw_fwd := Vector2(0.0, 1.0).rotated(-view.first_person_yaw)
	var want: Vector3 = view._full_body_eye(yaw_fwd)
	if cam == null or not want.is_finite():
		return "-"
	var d := want - cam.global_position
	var fwd := Vector3(yaw_fwd.x, 0, yaw_fwd.y)
	return "fwd %.2f side %.2f up %.2f" % [d.dot(fwd), d.dot(fwd.cross(Vector3.UP)), d.y]

func _on_screen(view: View) -> bool:
	var cam := root.get_camera_3d()
	if cam == null or not is_instance_valid(view._weapon_muzzle):
		return false
	var at: Vector3 = view._weapon_muzzle.global_position
	return not cam.is_position_behind(at) and Rect2(Vector2.ZERO, Vector2(root.size)).has_point(cam.unproject_position(at))

## Triangles the camera can draw (visible, not shadow-only) that belong to the head: in skinned
## meshes, all three vertices weighted over half to the head bone or its children; unskinned
## parts whose centre sits above the head bone.
static func drawn_head_tris(view: View) -> int:
	var sk := view._find_skeleton(view.marker)
	if sk == null:
		return -1
	var head := view._head_bone(sk)
	var count := 0
	for node in view.marker.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if not mi.is_visible_in_tree() or mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY or mi.mesh == null:
			continue
		if mi.skin == null:
			# Unskinned parts are counted when they sit above the neck.
			var neck := (sk.global_transform * sk.get_bone_global_pose(head)).origin.y
			if (mi.global_transform * mi.get_aabb().get_center()).y > neck:
				for s in mi.mesh.get_surface_count():
					count += mi.mesh.surface_get_array_index_len(s) / 3
			continue
		var binds := {}
		for b in mi.skin.get_bind_count():
			var bone := sk.find_bone(mi.skin.get_bind_name(b)) if not mi.skin.get_bind_name(b).is_empty() else mi.skin.get_bind_bone(b)
			while bone >= 0:
				if bone == head:
					binds[b] = true
					break
				bone = sk.get_bone_parent(bone)
		for s in mi.mesh.get_surface_count():
			var arrays := mi.mesh.surface_get_arrays(s)
			var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			if bones.is_empty() or verts.is_empty():
				continue
			var k := bones.size() / verts.size()
			var on_head := PackedByteArray(); on_head.resize(verts.size())
			for v in verts.size():
				var w := 0.0
				for j in k:
					if binds.has(bones[v * k + j]):
						w += weights[v * k + j]
				on_head[v] = 1 if w > 0.5 else 0
			for t in range(0, idx.size() - 2, 3):
				if on_head[idx[t]] == 1 and on_head[idx[t + 1]] == 1 and on_head[idx[t + 2]] == 1:
					count += 1
	return count
