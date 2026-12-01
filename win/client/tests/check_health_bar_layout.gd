extends SceneTree

const View = preload("res://presentation/temporary_view.gd")
const Bars = preload("res://ui/health_bars.gd")


func _initialize() -> void:
	call_deferred("run")


func _fail(reason: String) -> void:
	push_error(reason)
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
	var overlay := Bars.new()
	var canvas := CanvasLayer.new()
	viewport.add_child(canvas)
	canvas.add_child(overlay)
	overlay.build(view)
	var terrain := "0".repeat(20 * 8 + 8) + "1" + "0".repeat(20 * 20 - (20 * 8 + 9))
	view.show_map(20, 20, terrain)
	var poses := {
		"focus": Vector3(8.5, 0.0, 7.9),
		"behind-wall": Vector3(8.5, 0.0, 11.0),
		"left": Vector3(6.1, 0.0, 10.4),
		"right": Vector3(10.7, 0.0, 10.1),
		"full": Vector3(5.7, 0.0, 12.0),
		"dead": Vector3(10.1, 0.0, 11.9),
	}
	var stats := {"focus": {"hp": 42}, "behind-wall": {"hp": 16}, "left": {"hp": 62}, "right": {"hp": 77}, "full": {"hp": 100}, "dead": {"hp": 0}, "aoi-left": {"hp": 23}}
	var phase := {"phase": "buildUp"}
	view.show_actors(poses, Vector3(8.5, 0.0, 5.0), 100)
	view.marker.hide()
	view.set_health_roster("viewer", 100, stats, phase)
	var aim: Camera3D = view.get_node("TEMPORARY_CAMERA")
	aim.position = Vector3(8.5, 1.49, 5.35)
	aim.look_at(Vector3(8.5, 1.16, 10.5))
	view._sync_render_camera()
	var camera := viewport.get_camera_3d()
	var blocked: Dictionary = view.health_bars().filter(func(row: Dictionary) -> bool: return row.id == "behind-wall")[0]
	if not view._bar_tile_cover(camera.global_position, blocked.body, {}) or view._bar_tile_cover(camera.global_position, blocked.world, {}):
		_fail("Fixture requires a partially occluded actor with clear overhead point")
		return
	var proof := OS.get_cmdline_user_args()
	for resolution in [Vector2i(960, 540), Vector2i(1440, 810)]:
		viewport.size = resolution
		await process_frame
		var layout := view.health_bar_layout()
		var ids := layout.map(func(row: Dictionary): return row.id)
		if ids.size() != 3 or ids[0] != "focus" or not ids.has("left") or not ids.has("right"):
			_fail("Expected just the available focus and two clear damaged actors. Visible %s" % [ids])
			return
		var expected_width := 66.0 if resolution.x == 960 else 99.0
		var focused_rect: Rect2 = layout[0].rect
		var focused_count := layout.filter(func(row: Dictionary) -> bool: return bool(row.focus)).size()
		if not is_equal_approx(focused_rect.size.x, expected_width) or focused_count != 1:
			_fail("The layout did not allocate a single scaled focus bar")
			return
		for i in layout.size():
			for j in range(i + 1, layout.size()):
				if (layout[i].rect as Rect2).intersects(layout[j].rect):
					_fail("Overlapping health bars survived budgeting")
					return
		var feel := view.combat_feedback()
		view.present_hits([{"target": "focus", "damage": 35, "path": [8.5, 5.4, 8.5, 7.65]}])
		feel.advance(0.0)
		var saw_number := false
		for number: Dictionary in feel._numbers:
			var label := number.label as Label
			if not label.visible:
				continue
			saw_number = true
			var size_px := label.size * label.scale
			var number_rect := Rect2(label.position + label.pivot_offset - size_px * 0.5, size_px)
			for entry: Dictionary in layout:
				if number_rect.intersects(entry.rect):
					_fail("Hit label used a different exclusion rect than the health bar renderer")
					return
		if not saw_number:
			_fail("Fixture did not place a visible hit label next to the focus bar")
			return
		if not proof.is_empty():
			DirAccess.make_dir_recursive_absolute(proof[0])
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			if viewport.get_texture().get_image().save_png(proof[0].path_join("health-bars-%d.png" % resolution.x)) != OK:
				_fail("Could not capture projected health bars")
				return
		if not _check_dense(view, camera, viewport.get_visible_rect(), resolution.x):
			quit(1)
			return
		feel.clear_combat_feedback()
	view.show_cells([{"x": 8, "y": 7, "kind": "tree", "hp": 4}])
	if view.health_bar_layout().any(func(row: Dictionary) -> bool: return row.id == "focus"):
		_fail("A visible resource blocked the viewpoint but left the health bar on screen")
		return
	view.show_cells([])
	var trail := {"ratio": 0.30, "from": 0.80, "at": 1000}
	if not is_equal_approx(overlay._trail_at(trail, 1060), 0.80) or not is_equal_approx(overlay._trail_at(trail, 1320), 0.30):
		_fail("Recent damage trail did not hold and return to current authoritative health")
		return
	view.set_health_bars_suppressed(true)
	if not view.health_bar_layout().is_empty():
		_fail("Suppression must clear both HUD bars and number blockers immediately")
		return
	view.set_health_bars_suppressed(false)
	view.show_actors({}, Vector3.ZERO, 200)
	if not view.health_bar_layout().is_empty():
		_fail("An actor's bar survived its presentation roster leaving")
		return
	print("HEALTH_BAR_LAYOUT_OK")
	quit()


func _check_dense(view: TemporaryView, camera: Camera3D, rect: Rect2, resolution: int) -> bool:
	var candidates := []
	for i in 500:
		var center := Vector3(4.7 + float(i % 25) * 0.31, 1.15, 10.0 + floorf(float(i) / 25.0) * 0.57)
		candidates.append({"id": "unit-%03d" % i, "kind": "player", "world": center + Vector3.UP * 0.74, "body": center, "hp": 61, "maxHp": 100, "color": Color.CYAN})
	var calls := [0]
	var deny := func(_entry: Dictionary) -> bool:
		calls[0] += 1
		return false
	var start := Time.get_ticks_usec()
	for i in 100:
		Bars.project_layout(camera, rect, candidates, deny)
	var cpu_ms := (Time.get_ticks_usec() - start) / 100000.0
	if calls[0] != Bars.MAX_VISIBILITY_CHECKS * 100:
		push_error("Dense layout violated the fixed LOS shortlist budget")
		return false
	var focused_body := Vector3(11.3, 1.15, 11.8)
	var focus: Vector2 = camera.unproject_position(focused_body)
	candidates.append({"id": "off-center-aim", "kind": "player", "world": focused_body + Vector3.UP * 0.74, "body": focused_body, "hp": 2, "maxHp": 100, "color": Color.CYAN})
	var allow := func(_entry: Dictionary) -> bool: return true
	var allowed := Bars.project_layout(camera, rect, candidates, allow, focus)
	if allowed.size() < 4 or allowed[0].id != "off-center-aim" or not allowed[0].focus:
		push_error("Dense layout starved separated targets or failed to prioritize the explicit reticle point.")
		return false
	var separated := []
	for i in 15:
		var screen := rect.size * Vector2(0.13 + float(i % 5) * 0.18, 0.25 + floorf(float(i) / 5.0) * 0.2)
		var head := camera.project_position(screen, 10.0)
		separated.append({"id": "separate-%d" % i, "kind": "player", "world": head, "body": head - Vector3.UP * 0.74, "hp": 70, "maxHp": 100, "color": Color.CYAN})
	var capped := Bars.project_layout(camera, rect, separated, allow)
	if capped.size() != Bars.MAX_BARS:
		push_error("The layout did not enforce its seven-bar draw cap.")
		return false
	var world_sight := view._health_bar_sight.bind(camera.global_position, {})
	start = Time.get_ticks_usec()
	for i in 100:
		Bars.project_layout(camera, rect, candidates, world_sight, focus)
	var world_ms := (Time.get_ticks_usec() - start) / 100000.0
	print("HEALTH_BAR_DENSE width=", resolution, " rows=500 clustered_draws=", allowed.size(), " cap=", capped.size(), " los_limit=", Bars.MAX_VISIBILITY_CHECKS, " projection_ms=", cpu_ms, " local_cover_ms=", world_ms)
	return true
