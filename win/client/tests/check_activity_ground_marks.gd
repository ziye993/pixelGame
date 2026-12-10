extends SceneTree

const View = preload("res://presentation/temporary_view.gd")
const Marks = preload("res://presentation/activity_ground_marks.gd")
const SHIP_CENTER := Vector2(12.5, 12.5)


func _initialize() -> void:
	call_deferred("run")


func _fire(id: int, point: Vector2) -> Dictionary:
	return {"id": id, "xMilli": roundi(point.x * 1000.0), "yMilli": roundi(point.y * 1000.0)}


func _state(fires: Array) -> Dictionary:
	return {
		"phase": "buildUp", "shipX": 12, "shipY": 12, "shipHp": 10000,
		"buildHalfExtent": 5, "fireZones": fires,
		"monsters": [{"id": 1, "kind": "heavy", "x": 16, "y": 15, "hp": 90, "attackArea": {"x": 16, "y": 16, "halfExtent": 1}}],
		"supplyPackages": [{"id": 1, "x": 13, "y": 15, "hp": 1000}],
	}


func _count(mark: MeshInstance3D) -> int:
	return mark.mesh.surface_get_array_len(0) if mark.mesh != null else 0


func _fail(message: String) -> void:
	push_error(message)
	quit(1)


func run() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(960, 540)
	viewport.msaa_3d = Viewport.MSAA_DISABLED
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var view := View.new()
	viewport.add_child(view)
	view.build()
	view.set_process(false)
	view.show_map(32, 32, "0".repeat(32 * 32))
	view.show_activity(_state([_fire(1, Vector2(15.1, 14.9))]))
	var marks: Marks = view.get_node("ActivityGroundMarks")
	var fire: MeshInstance3D = marks.get_node("FirePerimeters")
	var building: MeshInstance3D = marks.get_node("ConstructionPerimeter")
	var service: MeshInstance3D = marks.get_node("ServicePerimeter")
	var pvp: MeshInstance3D = marks.get_node("PvpPerimeter")
	var orders: MeshInstance3D = marks.get_node("MonsterOrderPerimeters")
	var voxels: MultiMeshInstance3D = marks.get_node("FireVoxels")
	var single_count := _count(fire)
	if single_count != (Marks.FIRE_SEGMENTS + 2) * 6 or absf(fire.mesh.get_aabb().size.x - 1.5) > 0.07:
		_fail("Single fire outline must cover the current 0.75 m client fire radius")
		return
	if absf(building.mesh.get_aabb().size.x - 11.0) > 0.08 or orders.mesh == null:
		_fail("Construction perimeter or monster order area did not match its snapshot")
		return
	marks.update_focus(SHIP_CENTER, true, true)
	if not building.visible or not service.visible or pvp.visible:
		_fail("Service and build marks should be visible near the ship with no PvP outline")
		return
	marks.update_focus(SHIP_CENTER + Vector2(19.0, 0.0), true, true)
	if service.visible or not pvp.visible or absf(pvp.mesh.get_aabb().size.x - 38.0) > 0.06 or Marks.immunity_half_extent({}) >= 0.0:
		_fail("PvP outline must follow the shared edge and service must hide at a distance")
		return
	marks.update_focus(SHIP_CENTER + Vector2(19.0, 0.0), true, false)
	if pvp.visible:
		_fail("PvP boundary should not be shown to the guardian")
		return
	var overlapping := [_fire(1, Vector2(15.1, 14.9)), _fire(2, Vector2(15.8, 14.9)), _fire(3, Vector2(15.8, 14.9))]
	view.show_activity(_state(overlapping))
	# New patches are breath fire: their flames wait for the fireball to land
	# while the outline shows at once. Release the hold to check the voxels.
	if marks._flame_holds.is_empty():
		_fail("New fire patches must hold their flames until the fireball lands")
		return
	marks._flame_holds.clear()
	marks.update_focus(SHIP_CENTER, true, true)
	if _count(fire) <= single_count or _count(fire) >= single_count * 2 or voxels.multimesh.visible_instance_count != Marks.VOXELS_PER_FIRE * 2:
		_fail("Overlapping and duplicate fire rows must share the outside outline and avoid duplicate voxels")
		return
	var prior_mesh := fire.mesh
	view.show_activity(_state(overlapping))
	if fire.mesh != prior_mesh:
		_fail("An unchanged fire snapshot rebuilt a render surface")
		return
	var dense := []
	for z in 15:
		for x in 16:
			dense.append(_fire(dense.size(), Vector2(7.0 + x * 0.72, 9.0 + z * 0.73)))
	var started := Time.get_ticks_usec()
	marks.show_fire_zones(dense)
	var rebuild_us := Time.get_ticks_usec() - started
	marks.update_focus(SHIP_CENTER, true, true)
	if voxels.multimesh.visible_instance_count != Marks.FIRE_DETAIL_LIMIT * Marks.VOXELS_PER_FIRE or fire.mesh.get_surface_count() != 1:
		_fail("Dense fire exceeds the decorative budget or uses multiple outline surfaces")
		return
	started = Time.get_ticks_usec()
	for repeat in 120:
		marks.show_fire_zones(dense)
		marks.update_focus(SHIP_CENTER + Vector2(float(repeat) * 0.03, 0.0), true, true)
	var steady_us := (Time.get_ticks_usec() - started) / 120.0
	print("ACTIVITY_GROUND_CPU fires=", dense.size(), " mesh_vertices=", _count(fire), " rebuild_ms=", rebuild_us / 1000.0, " steady_ms=", steady_us / 1000.0)
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		var output: String = args[0]
		DirAccess.make_dir_recursive_absolute(output)
		root.mode = Window.MODE_WINDOWED
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		var camera := Camera3D.new()
		viewport.add_child(camera)
		camera.make_current()
		camera.position = Vector3(13.4, 3.2, 19.0)
		camera.look_at(Vector3(14.8, 0.4, 13.8))
		camera.fov = 58.0
		view.get_node("TEMPORARY_LIGHT").shadow_enabled = false
		view.marker.hide()
		var trifold := overlapping.duplicate()
		trifold.append(_fire(4, Vector2(16.2, 16.4)))
		view.show_activity(_state(trifold))
		marks.update_focus(Vector2(13.4, 17.0), true, true)
		if not await _capture(viewport, output.path_join("low-ship-and-fire.png")):
			_fail("Could not capture the ship and fire proof")
			return
		camera.position = Vector3(12.5, 12.0, 24.0)
		camera.look_at(Vector3(12.5, 0.0, 13.5))
		marks.show_fire_zones([])
		var empty_ms := await _render_ms()
		marks.show_fire_zones(dense)
		marks.update_focus(SHIP_CENTER, true, true)
		var dense_ms := await _render_ms()
		print("ACTIVITY_GROUND_OPENGL low_960x540 empty_ms=", empty_ms, " dense_ms=", dense_ms)
		if not await _capture(viewport, output.path_join("low-dense-fire.png")):
			_fail("Could not capture the dense fire proof")
			return
		view.show_map(48, 48, "0".repeat(48 * 48))
		var edge_state := _state([])
		edge_state.shipX = 24
		edge_state.shipY = 24
		view.show_activity(edge_state)
		camera.position = Vector3(39.0, 3.8, 36.0)
		camera.look_at(Vector3(43.5, 0.0, 31.5))
		marks.update_focus(Vector2(42.5, 33.0), true, true)
		if not await _capture(viewport, output.path_join("low-pvp-edge.png")):
			_fail("Could not capture the PvP perimeter proof")
			return
	view.show_activity({})
	if _count(fire) != 0 or _count(orders) != 0 or voxels.multimesh.visible_instance_count != 0 or building.visible or service.visible or pvp.visible:
		_fail("Leaving activity state did not clear ground cues")
		return
	print("ACTIVITY_GROUND_MARKS_OK")
	quit()


func _capture(viewport: SubViewport, path: String) -> bool:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	return viewport.get_texture().get_image().save_png(path) == OK


func _render_ms() -> float:
	for frame in 10:
		await RenderingServer.frame_post_draw
	var started := Time.get_ticks_usec()
	for frame in 90:
		await RenderingServer.frame_post_draw
	return (Time.get_ticks_usec() - started) / 90000.0
