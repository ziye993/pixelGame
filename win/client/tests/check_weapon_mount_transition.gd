extends SceneTree

const View = preload("res://presentation/temporary_view.gd")
const Swap = preload("res://presentation/weapon_mount_transition.gd")
const LOADOUT := ["rifle", "pistol", "hammer", "activity_engineer_laser", "activity_engineer_builder"]


func _initialize() -> void:
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
	run.call_deferred()


func run() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1440, 810)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var view := View.new()
	view.first_person_body_hold = false  # covers the separate first-person rig
	viewport.add_child(view)
	view.build()
	view.set_process(false)
	view.show_map(16, 16, "0".repeat(256))
	view.set_first_person(true)
	var ok := _check_phases(view) and _check_retarget(view) and _check_camera_switch_and_actions(view)
	if ok:
		ok = await _check_repeated(view)
	var output := OS.get_cmdline_user_args()
	if ok and not output.is_empty():
		ok = await _render(view, viewport, output[0])
	viewport.queue_free()
	await process_frame
	if ok:
		print("WEAPON_MOUNT_TRANSITION_OK")
	quit(0 if ok else 1)


func _check_phases(view: TemporaryView) -> bool:
	view.set_local_weapon("rifle")
	view.play_local_weapon_fire("rifle", 0.0)
	var original := view._held_weapon
	if not view._weapon_flash.visible:
		return _fail("Fixture expected a prior rifle muzzle flash.")
	view.set_local_weapon("activity_engineer_laser", true)
	var overlay := view._weapon_swap as Swap
	if overlay == null or view._local_weapon_id != "activity_engineer_laser" or view._held_weapon == original or not original.is_queued_for_deletion():
		return _fail("The graphics transition retained the prior authoritative weapon.")
	if view._weapon_flash.visible or view._held_weapon.visible or view._first_person_arm.visible or not overlay._outgoing.visible or overlay._incoming.visible:
		return _fail("The first render stage did not isolate the outgoing draw proxy.")
	var arm_meshes := _visible_meshes(view._first_person_arm, false)
	if overlay._outgoing.find_children("*", "MeshInstance3D", true, false).size() == 0 or arm_meshes != 0:
		return _fail("Transition kept the live viewmodel visible or copied no geometry.")
	var muzzle := view._weapon_muzzle.global_transform
	var sight := view.shot_solution()
	overlay.advance(Swap.HOLSTER_TIME * 0.48)
	if overlay._outgoing.position.y >= -0.06 or not overlay._outgoing.visible:
		return _fail("The old gun did not move down before the visual exchange.")
	overlay.advance(Swap.HOLSTER_TIME * 0.62)
	if overlay._outgoing.visible or not overlay._incoming.visible or overlay._incoming.position.y > -0.24 or not view._weapon_muzzle.global_transform.is_equal_approx(muzzle) or sight != view.shot_solution():
		return _fail("Mid-swap rendering moved the logical muzzle or showed both weapons.")
	overlay.advance(Swap.DRAW_TIME * 0.65)
	if overlay._incoming.position.y <= -0.10 or not view._weapon_muzzle.global_transform.is_equal_approx(muzzle):
		return _fail("The new weapon failed to rise toward a stable live socket.")
	view._process(Swap.DRAW_TIME)
	if is_instance_valid(view._weapon_swap) or not view._held_weapon.is_visible_in_tree() or overlay.visible:
		return _fail("Finishing the draw left a hidden live weapon or a visible ghost.")
	return true


func _check_retarget(view: TemporaryView) -> bool:
	view.set_local_weapon("rifle", true)
	var old_swap := view._weapon_swap as Swap
	view.set_local_weapon("hammer", true)
	var current := view._weapon_swap as Swap
	var probes := view.melee_points()
	if old_swap.visible or not old_swap.is_queued_for_deletion() or current._outgoing != null or not current._incoming.visible:
		return _fail("A fast confirmed replacement resurrected the outgoing predecessor.")
	view.set_local_weapon("hammer", true)
	if current != view._weapon_swap or probes != view.melee_points():
		return _fail("A repeated authority snapshot reset the pose or the melee probes.")
	view.play_local_weapon_fire("hammer", 0.0)
	if is_instance_valid(view._weapon_swap) or not view._held_weapon.is_visible_in_tree() or not view._weapon_action.is_valid():
		return _fail("A valid melee action waited for the equip animation.")
	return true


func _check_camera_switch_and_actions(view: TemporaryView) -> bool:
	view.set_local_weapon("rifle", true)
	view.play_local_pose("reload")
	if is_instance_valid(view._weapon_swap) or not view._held_weapon.is_visible_in_tree() or not view._weapon_action.is_valid():
		return _fail("Reload waited for the equip animation.")
	view.set_local_weapon("pistol", true)
	var hot_switch := view._weapon_swap as Swap
	var muzzle := view._weapon_muzzle
	view.play_local_weapon_fire("pistol", 0.0)
	if is_instance_valid(view._weapon_swap) or hot_switch.visible or view._weapon_muzzle != muzzle or not view._weapon_action.is_valid():
		return _fail("Immediate fire was changed by the equip animation.")
	view.set_local_weapon("rifle", true)
	var prior := view._weapon_swap as Swap
	view.toggle_follow_view()
	if not view.third_person_view or is_instance_valid(view._weapon_swap) or prior.visible or not view._held_weapon.is_visible_in_tree():
		return _fail("Changing to the shoulder camera retained the first-person proxy.")
	view.set_local_weapon("pistol", true)
	var shoulder := view._weapon_swap as Swap
	if shoulder == null or shoulder.get_parent() != view.marker or not shoulder._outgoing.visible:
		return _fail("The shoulder camera did not use its actor-relative weapon transition.")
	view.set_first_person(false)
	if is_instance_valid(view._weapon_swap) or shoulder.visible:
		return _fail("Leaving a live camera retained a held-weapon proxy.")
	view.set_first_person(true)
	return true


func _check_repeated(view: TemporaryView) -> bool:
	for group in 50:
		var next: String = LOADOUT[group % LOADOUT.size()]
		view.set_local_weapon(next, true)
		var current := view._weapon_swap as Swap
		var held := view._held_weapon
		view.set_local_weapon(next, true)
		if current != view._weapon_swap or held != view._held_weapon:
			return _fail("A repeated confirmed weapon recreated a live mount.")
		if group % 4 == 0:
			view.toggle_follow_view()
		elif group % 4 == 1:
			view.play_local_weapon_fire(next, 0.0)
		elif group % 4 == 2:
			view.play_local_pose("reload")
		else:
			view._process(Swap.HOLSTER_TIME + Swap.DRAW_TIME)
		if is_instance_valid(view._weapon_swap) or view._local_weapon_id != next or not view._held_weapon.is_visible_in_tree():
			return _fail("A rapid confirmed switch lost its final authoritative weapon.")
		if group % 10 == 9:
			await process_frame
	if view.find_children("WeaponMountTransition*", "Node3D", true, false).size() != 0:
		return _fail("Repeated swaps leaked render proxies.")
	print("WEAPON_MOUNT_CASES confirmed=50 holster_ms=", Swap.HOLSTER_TIME * 1000.0, " draw_ms=", Swap.DRAW_TIME * 1000.0)
	return true


func _visible_meshes(node: Node3D, own_visibility := true) -> int:
	return node.find_children("*", "MeshInstance3D", true, false).filter(func(part: MeshInstance3D) -> bool:
		return part.visible if own_visibility else part.is_visible_in_tree()
	).size()


func _render(view: TemporaryView, viewport: SubViewport, output: String) -> bool:
	DirAccess.make_dir_recursive_absolute(output)
	if view.third_person_view:
		view.toggle_follow_view()
	view.set_local_weapon("rifle")
	await RenderingServer.frame_post_draw
	if viewport.get_texture().get_image().save_png(output.path_join("swap-baseline.png")) != OK:
		return _fail("Could not save the equipped rifle baseline.")
	view.set_local_weapon("activity_engineer_laser", true)
	var swap := view._weapon_swap as Swap
	for step in [[0.035, "swap-035ms.png"], [0.035, "swap-070ms.png"], [0.041, "swap-111ms.png"], [0.048, "swap-159ms.png"]]:
		swap.advance(step[0])
		await RenderingServer.frame_post_draw
		if viewport.get_texture().get_image().save_png(output.path_join(step[1])) != OK:
			return _fail("Could not save the weapon swap OpenGL frame.")
	view._process(0.05)
	await RenderingServer.frame_post_draw
	if viewport.get_texture().get_image().save_png(output.path_join("swap-ready.png")) != OK:
		return _fail("Could not save the ready-state weapon.")
	view.toggle_follow_view()
	view.set_local_weapon("pistol")
	await RenderingServer.frame_post_draw
	if viewport.get_texture().get_image().save_png(output.path_join("shoulder-baseline.png")) != OK:
		return _fail("Could not save the shoulder view baseline.")
	view.set_local_weapon("hammer", true)
	swap = view._weapon_swap as Swap
	swap.advance(0.085)
	await RenderingServer.frame_post_draw
	if viewport.get_texture().get_image().save_png(output.path_join("shoulder-085ms.png")) != OK:
		return _fail("Could not save the shoulder view exchange.")
	view._process(0.14)
	await RenderingServer.frame_post_draw
	if viewport.get_texture().get_image().save_png(output.path_join("shoulder-ready.png")) != OK:
		return _fail("Could not save the ready-state shoulder model.")
	print("WEAPON_MOUNT_GL first_person=rifle_to_engineer_laser frames=baseline,35,70,111,159,ready; shoulder=pistol_to_hammer frames=baseline,85,ready")
	return true


func _fail(message: String) -> bool:
	push_error(message)
	return false
