extends SceneTree

const View = preload("res://presentation/temporary_view.gd")
const Preview = preload("res://presentation/spawn_preview.gd")


func _initialize() -> void:
	call_deferred("run")


func _fail(message: String) -> void:
	push_error(message)
	quit(1)


func run() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(960, 540)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var view := View.new()
	viewport.add_child(view)
	view.build()
	view.set_process(false)
	view.marker.hide()
	var layout := "0".repeat(16 * 7 + 7) + "1" + "0".repeat(8) + "2" + "0".repeat(16 * 8 - 1)
	view.show_map(16, 16, layout)
	var camera: Camera3D = view.get_node("TEMPORARY_CAMERA")
	camera.position = Vector3(7.5, 3.05, 4.4)
	camera.look_at(Vector3(8.5, 0.4, 8.5))
	view._sync_render_camera()
	var visible_camera := viewport.get_camera_3d()
	var empty_tile := Vector2i(9, 7)
	var empty_screen := visible_camera.unproject_position(Vector3(9.5, 0.0, 7.5))
	var wall_screen := visible_camera.unproject_position(Vector3(7.5, 1.4, 7.02))
	var wall_tile := Vector2i(7, 7)
	if view.spawn_tile_at(empty_screen) != empty_tile or view.spawn_tile_at(wall_screen) != wall_tile or view.spawn_tile_at(Vector2(-1, -1)) != Vector2i(-1, -1):
		_fail("Overview pointer must select the render-camera tile and stop at the nearest visible wall")
		return
	var water_tile := Vector2i(0, 8)
	var shop := {"x": 10, "y": 5, "w": 2, "h": 2}
	var resource := {"x": empty_tile.x, "y": empty_tile.y, "kind": "brick", "hp": 1}
	var body := {"x": 9.68, "y": 7.71, "hp": 100, "shopId": ""}
	if view.spawn_preview_status(wall_tile, [], {}, "me", []) != "blocked" or view.spawn_preview_status(water_tile, [], {}, "me", []) != "blocked" or view.spawn_preview_status(Vector2i(10, 6), [], {}, "me", [shop]) != "blocked":
		_fail("Walls, water, and shop footprints should all mark blocked")
		return
	if view.spawn_preview_status(empty_tile, [resource], {}, "me", []) != "blocked" or view.spawn_preview_status(empty_tile, [], {"other": body}, "me", []) != "blocked":
		_fail("A known occupied tile was marked valid")
		return
	resource.hp = 0
	if view.spawn_preview_status(empty_tile, [resource], {"me": body}, "me", []) != "valid":
		_fail("A depleted resource and the local viewer should not block the candidate")
		return
	body.shopId = "shop_0"
	if view.spawn_preview_status(empty_tile, [], {"other": body}, "me", []) != "valid" or view.spawn_preview_status(Vector2i(16, 16), [], {}, "me", []) != "":
		_fail("A shop-space actor or unrendered coordinate must not change a field candidate")
		return
	var mark: Preview = view.get_node("SpawnPreview")
	view.show_spawn_preview(wall_tile, "blocked")
	if not mark.visible or not is_equal_approx(mark.position.y, view.obstacle_top(wall_tile) + Preview.GROUND_LIFT):
		_fail("Blocked marker should sit on the selected wall top")
		return
	view.show_spawn_preview(empty_tile, "pending")
	var waiting_mesh := mark.mesh
	var anchor := mark.position
	mark._process(0.34)
	view.show_spawn_preview(empty_tile, "pending")
	if mark.position != anchor or mark.mesh != waiting_mesh or not mark.is_processing():
		_fail("A repeated pending selection rebuilt or moved the marker")
		return
	view.show_spawn_preview(empty_tile, "confirmed")
	if mark.position != anchor or mark.mesh == waiting_mesh or mark.is_processing() or mark.get_aabb().size.x >= 1.0:
		_fail("Confirmation should retain the tile and replace its glyph without pulse or clipping into a neighbor")
		return
	var material := mark.material_override as StandardMaterial3D
	if material.no_depth_test:
		_fail("A spawn marker must respect world occlusion")
		return
	view.show_map(16, 16, layout)
	if mark.visible:
		_fail("World replacement left a stale spawn marker")
		return
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		var path := args[0]
		DirAccess.make_dir_recursive_absolute(path.get_base_dir())
		camera.position = Vector3(8.0, 4.15, 4.7)
		camera.look_at(Vector3(8.0, 0.0, 8.2))
		view._sync_render_camera()
		view.show_spawn_preview(Vector2i(5, 9), "valid")
		var blocked := Preview.new()
		view.add_child(blocked)
		blocked.present(wall_tile, "blocked", view.obstacle_top(wall_tile))
		var pending := Preview.new()
		view.add_child(pending)
		pending.present(Vector2i(8, 9), "pending", 0.0)
		var confirmed := Preview.new()
		view.add_child(confirmed)
		confirmed.present(Vector2i(10, 9), "confirmed", 0.0)
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		if viewport.get_texture().get_image().save_png(path) != OK:
			_fail("Could not save the spawn preview render")
			return
	print("SPAWN_PREVIEW_CHECK_OK")
	quit()
