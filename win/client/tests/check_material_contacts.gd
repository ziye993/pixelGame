extends SceneTree

const Combat = preload("res://prediction/local_combat.gd")
const View = preload("res://presentation/temporary_view.gd")
const HitFeel = preload("res://presentation/hit_feel.gd")
const MAP_SIZE := 16
const EMPTY_MAP := "0000000000000000"

var _terrain := EMPTY_MAP.repeat(MAP_SIZE)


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
	viewport.add_child(view)
	view.build()
	view.set_process(false)
	view.set_first_person(true)
	var feel := view.combat_feedback() as HitFeel
	var surfaces := _check_prediction(view)
	var ok := not surfaces.is_empty()
	if ok:
		await process_frame
		ok = _check_surface_fx(view, feel, surfaces)
	if ok:
		await process_frame
		ok = _check_actor_contact(view, feel)
	if ok:
		await process_frame
		ok = _check_cover(view, feel)
	var args := OS.get_cmdline_user_args()
	if ok and not args.is_empty():
		ok = await _render(view, feel, viewport, args[0])
	viewport.queue_free()
	await process_frame
	if ok:
		print("MATERIAL_CONTACTS_OK")
	quit(0 if ok else 1)


func _check_prediction(view: TemporaryView) -> Dictionary:
	view.show_map(MAP_SIZE, MAP_SIZE, _terrain)
	var cells: Array = [
		{"kind": "crate", "hp": 6, "x": 5, "y": 4},
		{"kind": "brick", "hp": 6, "x": 5, "y": 6},
		{"kind": "iron", "hp": 6, "x": 5, "y": 8},
	]
	view.show_cells(cells)
	var impacts := {}
	for index in cells.size():
		var cell: Dictionary = cells[index]
		var material: String = ["wood", "stone", "metal"][index]
		var y := view.obstacle_top(Vector2i(cell.x, cell.y)) * 0.54
		var origin := Vector3(3.3, y, float(cell.y) + 0.5)
		var result := _shot(view, material, origin, Vector3.RIGHT, 6.0, cells)
		var report: Dictionary = result.report
		var detail: Dictionary = result.detail
		if report.get("cell") != [cell.x, cell.y] or int(report.damage) != 40 or not _keys_match(report, ["shot", "damage", "path", "cell"]):
			_fail("The %s fixture did not get the expected resource report: %s." % [material, report])
			return {}
		if detail.get("material") != material or detail.get("normal") != Vector3.LEFT or not is_equal_approx(float(detail.point.y), y) or not is_equal_approx(float(report.path[2]), float(detail.point.x)):
			_fail("A modeled obstruction had the wrong material, face, or actual vertical contact.")
			return {}
		impacts[material] = detail
	var ground := _shot(view, "ground", Vector3(3.4, 0.51, 9.7), Vector3(1.0, -0.55, 0.0), 5.0)
	var ground_detail: Dictionary = ground.detail
	if ground_detail.get("material") != "ground" or ground_detail.get("normal") != Vector3.UP or not is_zero_approx(float(ground_detail.point.y)) or int(ground.report.damage) != 0:
		_fail("A descending projectile did not retain the ground intersection without damage.")
		return {}
	impacts["ground"] = ground_detail

	var wall_terrain := _terrain
	wall_terrain[6 * MAP_SIZE + 5] = "1"
	view.show_cells([])
	view.show_map(MAP_SIZE, MAP_SIZE, wall_terrain)
	var origin := Vector3(3.3, 0.66, 6.5)
	var wall := _shot(view, "boundary", origin, Vector3.RIGHT, 6.0, [], {}, wall_terrain)
	view.show_map(MAP_SIZE, MAP_SIZE, _terrain)
	var expiry := _shot(view, "boundary", origin, Vector3.RIGHT, float(wall.report.path[2]) - origin.x)
	if wall.detail.get("material") != "stone" or not expiry.detail.is_empty() or wall.report != expiry.report:
		_fail("Expiring on the same horizontal coordinate was mistaken for a stone impact.")
		return {}
	view.show_cells(cells)
	return impacts


func _check_surface_fx(view: TemporaryView, feel: HitFeel, surfaces: Dictionary) -> bool:
	_place_camera(view, Vector3(2.4, 1.60, 6.2), Vector3(5.8, 0.72, 7.0))
	var impacts := surfaces.duplicate()
	impacts["metal-duplicate"] = impacts.metal
	feel.present_surface_contacts(impacts, view)
	feel.present_surface_contacts(impacts, view)
	if feel._sparks.size() != 4 or feel._surface_emissions != 4:
		return _fail("Repeated reports in one frame escaped material deduplication or the visual cap.")
	for spark in feel._sparks:
		var material: String = spark.material
		var detail: Dictionary = surfaces[material]
		var model := spark.node as Node3D
		if not model.global_position.is_equal_approx((detail.point as Vector3) + (detail.normal as Vector3) * HitFeel.SURFACE_CONTACT_OFFSET):
			return _fail("A material effect drifted from the true contact point.")
		var profile: Array = HitFeel.SURFACE_SPARKS[material]
		var chips := _chips(model)
		if chips.size() != int(profile[0]) or not (chips[0].material_override as StandardMaterial3D).albedo_color.is_equal_approx(Color(profile[1], 0.92)):
			return _fail("A pooled burst lost its angular chip count or material color.")
	if not feel._numbers.is_empty() or not feel._tints.is_empty() or not feel._paints.is_empty() or feel.hit_mark_alpha() > 0 or not feel.screen_offset().is_zero_approx():
		return _fail("A material-only impact acquired a hit marker, damage number or character effect.")
	feel.advance(0.0)
	feel.advance(0.176)
	if not feel._sparks.is_empty() or feel._spark_pool.size() != HitFeel.SPARK_LIMIT:
		return _fail("Short surface bursts failed to return shared spark slots.")
	return true


func _check_actor_contact(view: TemporaryView, feel: HitFeel) -> bool:
	view.show_cells([])
	var position := Vector3(5.5, 0, 6.5)
	view.show_actors({"victim": position}, Vector3(3.1, 0, 6.5), 100)
	_place_camera(view, Vector3(3.1, 1.42, 6.5), position + Vector3.UP)
	var roster := {"victim": {"hp": 100, "x": 5.5, "y": 6.5, "armorReduction": 0.6}}
	var low := _shot(view, "low", Vector3(3.1, 0.43, 6.5), Vector3.RIGHT, 6.0, [], roster)
	var high := _shot(view, "high", Vector3(3.1, 1.35, 6.5), Vector3.RIGHT, 6.0, [], roster)
	roster.victim.erase("armorReduction")
	var plain := _shot(view, "plain", Vector3(3.1, 0.43, 6.5), Vector3.RIGHT, 6.0, [], roster)
	if low.detail.get("target") != "victim" or high.detail.get("material") != "actor" or not _keys_match(low.report, ["shot", "damage", "path", "target"]) or int(low.report.damage) != 16 or int(plain.report.damage) != 40:
		return _fail("An actor contact changed outgoing report fields or real damage.")
	if low.detail.get("armor_absorbed") != 24 or plain.detail.has("armor_absorbed"):
		return _fail("Predicted armor absorption was mixed with a regular actor contact.")
	if not _check_actor_pose(view, feel, low, 0.43, true) or not _check_actor_pose(view, feel, high, 1.35, true) or not _check_actor_pose(view, feel, plain, 0.43, false):
		return false
	feel.clear_combat_feedback()
	view.show_actors({}, Vector3(3.1, 0, 6.5), 101)
	feel.present([low.report], view, true, {"low": low.detail})
	feel.present_surface_contacts({"low": low.detail}, view)
	if not feel._sparks.is_empty() or not feel._numbers.is_empty() or not feel._tints.is_empty():
		return _fail("A precise local contact recreated a retired visual target.")
	feel.clear_combat_feedback()
	return true


func _check_actor_pose(view: TemporaryView, feel: HitFeel, impact: Dictionary, y: float, armored: bool) -> bool:
	feel.clear_combat_feedback()
	var shot_id: String = impact.report.shot
	var damage := feel.present([impact.report], view, true, {shot_id: impact.detail})
	if damage != (16 if armored else 40) or feel.hit_mark_alpha() <= 0.0 or feel.hit_mark_heavy() or feel._numbers.size() != 1 or feel._sparks.size() != 1:
		return _fail("The regular local actor hit lost its existing confirmation amount or visuals.")
	var spark: Dictionary = feel._sparks[0]
	var root := spark.node as Node3D
	var chips := _chips(root)
	if not is_equal_approx(root.global_position.y, y) or chips.size() != (4 if armored else 9) or spark.get("material", "") != ("armor" if armored else ""):
		return _fail("The shared pool lost the actor contact or the square armor shape.")
	if armored:
		var chip := chips[0] as MeshInstance3D
		if float(spark.life) != 0.112 or not (chip.material_override as StandardMaterial3D).albedo_color.is_equal_approx(Color(Color("#86dfff"), 0.92)):
			return _fail("Armor used the wrong color or exceeded its visual lifetime.")
	return true


func _check_cover(view: TemporaryView, feel: HitFeel) -> bool:
	var terrain := _terrain
	terrain[6 * MAP_SIZE + 4] = "1"
	view.show_map(MAP_SIZE, MAP_SIZE, terrain)
	_place_camera(view, Vector3(2.6, 0.75, 6.5), Vector3(6.1, 0.68, 6.5))
	var contacts := {"inside": {"point": Vector3(5.6, 0.59, 6.5), "normal": Vector3.LEFT, "material": "metal"}}
	feel.present_surface_contacts(contacts, view)
	if not feel._sparks.is_empty():
		return _fail("An opaque intervening wall exposed a surface effect behind it.")
	view.show_map(MAP_SIZE, MAP_SIZE, _terrain)
	feel.present_surface_contacts(contacts, view)
	if feel._sparks.size() != 1:
		return _fail("The same contact without an intervening wall did not create a burst.")
	feel.clear_combat_feedback()
	return true


func _shot(view: TemporaryView, shot_id: String, origin: Vector3, direction: Vector3, reach: float, cells := [], actors := {}, terrain := "") -> Dictionary:
	var combat := Combat.new()
	var unit := direction.normalized()
	var flight := [origin.y, asin(unit.y)]
	var flat := Vector2(direction.x, direction.z).normalized() * 20.0
	combat.sync_shots([{"id": shot_id, "clientLaunch": [origin.x, origin.z, reach], "vx": flat.x, "vy": flat.y, "flight": flight, "damage": 40, "attackerScale": 1}])
	var reports := combat.step(1.0, _terrain if terrain.is_empty() else terrain, Vector2i.ONE * MAP_SIZE, actors, cells, [], "local", view)
	var details := combat.take_impact_details()
	assert(combat.take_impact_details().is_empty())
	return {"report": reports[0], "detail": details.get(shot_id, {})}


func _place_camera(view: TemporaryView, eye: Vector3, toward: Vector3) -> void:
	var camera := view.get_node("TEMPORARY_CAMERA") as Camera3D
	camera.position = eye
	camera.look_at(toward)
	view.marker.hide()
	view._sync_render_camera()


func _chips(root: Node3D) -> Array:
	return root.get_children().filter(func(child: Node3D) -> bool: return child.visible)


func _keys_match(report: Dictionary, expected: Array) -> bool:
	var keys := report.keys().map(func(key) -> String: return str(key))
	keys.sort()
	expected.sort()
	return keys == expected


func _render(view: TemporaryView, feel: HitFeel, viewport: SubViewport, output: String) -> bool:
	DirAccess.make_dir_recursive_absolute(output)
	var cells: Array = [
		{"kind": "crate", "hp": 10, "x": 6, "y": 7},
		{"kind": "brick", "hp": 10, "x": 8, "y": 7},
		{"kind": "iron", "hp": 10, "x": 10, "y": 7},
	]
	view.show_cells(cells)
	view.show_actors({"victim": Vector3(12.9, 0, 7.7)}, Vector3(9.5, 0, 2.5), 250)
	_place_camera(view, Vector3(9.55, 2.55, 2.5), Vector3(9.55, 0.68, 7.3))
	if is_instance_valid(view._first_person_arm):
		view._first_person_arm.hide()
	var surface_contacts := {}
	for index in cells.size():
		var cell: Dictionary = cells[index]
		var y := view.obstacle_top(Vector2i(cell.x, cell.y)) * 0.67
		var shot_id := "surface-%d" % index
		surface_contacts[shot_id] = _shot(view, shot_id, Vector3(float(cell.x) + 0.5, y, 4.2), Vector3.BACK, 7, cells).detail
	surface_contacts["ground"] = _shot(view, "ground", Vector3(11.8, 0.50, 5.7), Vector3(0, -0.38, 1), 6.0).detail
	var roster := {"victim": {"hp": 100, "x": 12.9, "y": 7.7}}
	var actor := _shot(view, "actor", Vector3(12.9, 1.1, 4.2), Vector3.BACK, 7, [], roster)
	await process_frame
	await RenderingServer.frame_post_draw
	if viewport.get_texture().get_image().save_png(output.path_join("material-f00-base.png")) != OK:
		return _fail("Could not capture the material fixture baseline.")
	feel.present([actor.report], view, true, {"actor": actor.detail})
	feel.present_surface_contacts(surface_contacts, view)
	if feel._sparks.size() != 5:
		return _fail("OpenGL fixture did not show four materials and one actor.")
	feel.advance(0)
	for frame in [0, 3, 7]:
		if frame > 0:
			feel.advance(0.05 if frame == 3 else 0.067)
		await RenderingServer.frame_post_draw
		if viewport.get_texture().get_image().save_png(output.path_join("material-f%02d.png" % frame)) != OK:
			return _fail("Could not capture an OpenGL material frame.")
	print("MATERIAL_CONTACTS_GL frames=baseline,0,3,7 left_to_right=actor,ground,metal,stone,wood")
	return true


func _fail(message: String) -> bool:
	push_error(message)
	return false
