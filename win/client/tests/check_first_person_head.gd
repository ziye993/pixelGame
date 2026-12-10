extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var view = load("res://presentation/temporary_view.gd").new()
	root.add_child(view)
	view.build()
	var rig: Skeleton3D = view._find_skeleton(view.marker)
	if rig != null:
		for bone in rig.get_bone_count():
			if "head" in rig.get_bone_name(bone).to_lower():
				print("HEAD BONE ", rig.get_bone_name(bone))
	view.set_first_person(true)
	if rig == null:
		var voxel_head := view.marker.find_child("VoxelHead", true, false) as Node3D
		if voxel_head == null or voxel_head.visible:
			push_error("Local voxel head was not hidden in first person")
			quit(1)
			return
		print("FIRST_PERSON_HEAD_OK voxel_head_hidden")
		quit(0)
		return
	var removed := 0
	for node in view.marker.find_children("*", "MeshInstance3D", true, false):
		print("MESH ", node.name, " skin=", node.skin, " skeleton=", node.skeleton, " meta=", node.has_meta("full_body_mesh"))
		if not node.has_meta("full_body_mesh"):
			continue
		var original: Mesh = node.get_meta("full_body_mesh")
		for surface in original.get_surface_count():
			removed += original.surface_get_array_index_len(surface)
		for surface in node.mesh.get_surface_count():
			removed -= node.mesh.surface_get_array_index_len(surface)
	if removed <= 0:
		push_error("Local head triangles were not removed")
		quit(1)
		return
	# The camera sits at the rendered head: it must track the body, stay near
	# the nominal eye, and not shake vertically with the walk cycle.
	view.set_local_player_motion(Vector2(0, 1))
	var last_height := -1.0
	for frame in 30:
		view.place(Vector3(10, 0, 10 + frame * 0.1))
		await process_frame
		view._process(0.0)
		var camera: Camera3D = view.get_node("TEMPORARY_CAMERA")
		# Under the body hold the eye is lowered toward the held gun by first_person_eye_drop.
		var drop: float = view.first_person_eye_drop if view.first_person_body_hold else 0.0
		var nominal := Vector3(10, view.player_height() * 0.9 - drop, 10 + frame * 0.1)
		if Vector2(camera.global_position.x - nominal.x, camera.global_position.z - nominal.z).length() > 0.35 or absf(camera.global_position.y - nominal.y) > 0.3:
			push_error("First-person camera left the rendered head: %s vs %s" % [camera.global_position, nominal])
			quit(1)
			return
		if last_height >= 0.0 and frame > 5 and absf(camera.global_position.y - last_height) > 0.03:
			push_error("First-person camera shook vertically with the gait")
			quit(1)
			return
		last_height = camera.global_position.y
	print("FIRST_PERSON_HEAD_OK removed_indices=", removed)
	quit(0)
