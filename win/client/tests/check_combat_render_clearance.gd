extends SceneTree

const View = preload("res://presentation/temporary_view.gd")

func _init() -> void:
	call_deferred("run")

func run() -> void:
	var view := View.new()
	view.first_person_body_hold = false  # covers the separate first-person rig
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
	view.set_local_weapon("hammer")
	var probe_start := view.melee_points()[0]
	var head_at_rest := view._held_weapon.to_global(view._melee_probes[0])
	# Judged as seen from the eye: the hammer is drawn scaled toward the eye
	# (same picture, nearer), so its carry drop is an angle, not world metres.
	var eye := view._render_camera.global_position
	if _elevation(head_at_rest - eye) > _elevation(probe_start - eye) - 0.12:
		fail("Hammer carry did not lower the render geometry independently of the melee probe.")
		return
	view.play_local_weapon_fire("hammer", 0.0)
	var drawn_head := view._held_weapon.to_global(view._melee_probes[0]) - view._render_camera.global_position
	var strike_start := view.melee_points()[0] - view._render_camera.global_position
	if not probe_start.is_equal_approx(view.melee_points()[0]) or drawn_head.angle_to(strike_start) > 0.01:
		fail("The hammer no longer starts the original contact sweep at the rendered tool head.")
		return
	for weapon in ["rifle", "activity_engineer_laser"]:
		view.set_local_weapon(weapon)
		var muzzle := view._weapon_muzzle.global_position
		view.play_local_weapon_fire(weapon, 0.0)
		if not muzzle.is_equal_approx(view._weapon_muzzle.global_position) or view._weapon_recoil_detail.position.y >= (view._weapon_recoil_detail.get_meta("recoil_rest", Vector3.ZERO) as Vector3).y:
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

func _elevation(direction: Vector3) -> float:
	return asin(clampf(direction.normalized().y, -1.0, 1.0))
