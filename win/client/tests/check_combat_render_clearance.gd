extends SceneTree

const View = preload("res://presentation/temporary_view.gd")

func _init() -> void:
	call_deferred("run")

func run() -> void:
	var view := View.new()
	root.add_child(view)
	view.build()
	view.set_process(false)
	view.set_first_person(true, true)
	view.place(Vector3(50.5, 0.0, 50.5))
	view.set_local_weapon("rifle")
	var camera := view._sight_camera()
	var original_pose := camera.global_transform
	var original_shot := view.shot_solution()
	var open_boom := view._render_camera.position.length()
	view.show_activity({"shipX": 50, "shipY": 50, "phase": "baseDefense"})
	view._sync_render_camera()
	var eye_gate := camera.to_global(Vector3(0.0, 0.0, -2.0))
	if view._render_camera.position.length() >= open_boom - 0.15 or view._lander_clips_camera(view._render_camera.global_position, eye_gate):
		fail("The render-only boom did not clear the lander near the regular development spawn.")
		return
	if not original_pose.is_equal_approx(camera.global_transform) or original_shot != view.shot_solution():
		fail("Lander boom retraction changed the aim camera or launch solution.")
		return
	view.show_activity({})
	view.place(Vector3(8.5, 0.0, 8.5))
	view._obstacle_heights[Vector2i(8, 8)] = 2.4
	view._sync_render_camera()
	if not view._render_camera.position.is_zero_approx() or view._render_camera.get_cull_mask_value(View.FOLLOW_AVATAR_LAYER):
		fail("A collapsed shoulder camera must cull the local avatar layer and keep world cover enabled.")
		return
	if not view._render_camera.get_cull_mask_value(1):
		fail("Shoulder cover changed the world render mask.")
		return
	view._obstacle_heights.clear()
	view.toggle_follow_view()
	view.set_local_weapon("activity_engineer_hammer")
	var probe_start := view.melee_points()[0]
	var head_at_rest := view._held_weapon.to_global(view._melee_probes[0])
	if head_at_rest.y > probe_start.y - 0.18:
		fail("Hammer carry did not lower the render geometry independently of the melee probe.")
		return
	view.play_local_weapon_fire("activity_engineer_hammer", 0.0)
	if not probe_start.is_equal_approx(view.melee_points()[0]) or not probe_start.is_equal_approx(view._held_weapon.to_global(view._melee_probes[0])):
		fail("The hammer no longer starts the original contact sweep at the rendered tool head.")
		return
	for weapon in ["rifle", "activity_engineer_laser"]:
		view.set_local_weapon(weapon)
		var muzzle := view._weapon_muzzle.global_position
		view.play_local_weapon_fire(weapon, 0.0)
		if not muzzle.is_equal_approx(view._weapon_muzzle.global_position) or view._weapon_recoil_detail.position.y >= 0.0:
			fail("Cosmetic recoil moved the launch socket or the weapon detail did not respond.")
			return
		if not view._weapon_flash.visible or not view._weapon_flash.mesh is BoxMesh:
			fail("The weapon did not present a shaped voxel muzzle flash.")
			return
	view.queue_free()
	await process_frame
	print("COMBAT_RENDER_CLEARANCE_OK")
	quit()

func fail(message: String) -> void:
	push_error(message)
	quit(1)
