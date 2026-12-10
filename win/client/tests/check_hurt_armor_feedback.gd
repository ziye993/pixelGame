extends SceneTree

const PlayerHud := preload("res://ui/player_hud.gd")
const HitFeel := preload("res://presentation/hit_feel.gd")
const AimReticle := preload("res://ui/aim_reticle.gd")
const Combat := preload("res://prediction/local_combat.gd")
const View := preload("res://presentation/temporary_view.gd")
const MAP_SIZE := 16
const EMPTY_MAP := "0000000000000000"

var _failures := 0
var _terrain := EMPTY_MAP.repeat(MAP_SIZE)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	Locale.set_locale("en-US")
	_check_vitals()
	_check_hurt_edges()
	if _failures == 0:
		await _check_armor_contacts()
	if _failures == 0 and not OS.get_cmdline_user_args().is_empty():
		await _save_fixtures(OS.get_cmdline_user_args()[0])
	if _failures == 0:
		print("HURT_ARMOR_FEEDBACK_OK")
	quit(0 if _failures == 0 else 1)


func _check_vitals() -> void:
	var hud := PlayerHud.new()
	root.add_child(hud)
	hud.show_vitals(26, 100, "", "", 0)
	_check(not hud._critical and hud.low_health_frame_alpha() == 0.0, "Health above 25 percent opened the persistent warning.")
	hud.show_vitals(25, 100, "", "", 0)
	var entered: int = hud._critical_cue_until
	_check(hud._critical and entered > 0 and hud.low_health_frame_alpha() == PlayerHud.LOW_HEALTH_EDGE_ALPHA, "25 percent did not enter the low-health state.")
	hud.show_vitals(26, 100, "", "", 0)
	hud.show_vitals(24, 100, "", "", 0)
	_check(hud._critical and hud._critical_cue_until == entered, "Threshold jitter repeated the one-time warning.")
	hud.show_vitals(29, 100, "", "", 0)
	_check(hud._critical, "Recovery inside the 30 percent band cleared the warning.")
	hud.show_vitals(30, 100, "", "", 0)
	_check(not hud._critical and hud._critical_cue_until == 0, "30 percent did not leave the low-health state.")
	hud.show_vitals(20, 80, "", "", 0)
	_check(hud._critical, "A non-100 maximum ignored the 25 percent threshold.")
	hud.show_vitals(23, 80, "", "", 0)
	_check(hud._critical, "The hysteresis band was hardcoded to 100 health.")
	hud.show_vitals(24, 80, "", "", 0)
	_check(not hud._critical, "30 percent of the real maximum did not clear the warning.")

	hud.set_reduced_flashing(true)
	hud.show_vitals(10, 100, "head_2", "body_1", 1)
	_check(hud._critical and hud._critical_cue_until == 0 and is_equal_approx(hud.low_health_frame_alpha(), 0.16), "Reduced flashing removed the static warning or animated it.")
	var view_size := Vector2(1920, 1080)
	var center := view_size * 0.5
	var covered_center := false
	for rect in PlayerHud.low_health_rects(view_size):
		if rect.has_point(center) or rect.has_point(center + Vector2(180, 80)):
			covered_center = true
	_check(not covered_center and PlayerHud.low_health_rects(view_size)[0].has_point(Vector2(960, 4)), "The static warning covered the aiming area or missed the screen edge.")
	_check(PlayerHud.LOW_HEALTH_EDGE_ALPHA <= 0.18, "The static warning exceeded its opacity budget.")

	_check(hud.armor_caption(0) == "Lv 2" and hud.armor_caption(1) == "Lv 1", "Equipped armor did not show its real level.")
	_check(not hud.armor_outline_dashed(0) and not hud.armor_outline_dashed(1), "Equipped armor used the empty outline.")
	var cue_before: int = hud._armor_cue_until[0]
	hud.show_vitals(10, 100, "head_2", "body_1", 1)
	_check(hud._armor_cue_until[0] == cue_before, "An unchanged armor snapshot repeated its cue.")
	hud.show_vitals(10, 100, "body_3", "durability", 1)
	_check(hud.armor_caption(0) == "Lv 2" and hud.armor_caption(1) == "Lv 1", "An invalid armor value replaced a confirmed piece.")
	hud._armor_cue_until[0] = 1
	hud._armor_cue_until[1] = 1
	hud.show_vitals(10, 100, "", "", 1)
	_check(hud.armor_caption(0) == "Empty" and hud.armor_caption(1) == "Empty", "Removing armor kept a level or invented durability.")
	_check(hud.armor_outline_dashed(0) and hud.armor_outline_dashed(1), "Empty confirmed slots stayed solid.")
	_check(hud._armor_cue_until[0] > 1 and hud._armor_cue_until[1] > 1, "Removing armor produced no confirmation.")
	for index in 2:
		var caption: String = hud.armor_caption(index)
		_check(caption in ["…", "Empty", "Lv 1", "Lv 2", "Lv 3"], "Armor text invented a state: %s" % caption)
	hud.show_vitals(0, 100, "head_3", "body_3", 1)
	hud.show_vitals(100, 100, "head_3", "body_2", 1)
	_check(not hud._critical and hud.armor_caption(0) == "Lv 3" and hud.armor_caption(1) == "Lv 2" and hud._armor_cue_until[0] == 0, "Respawn replayed an armor change or kept the death warning.")
	hud.queue_free()


func _check_hurt_edges() -> void:
	_check(HitFeel.HURT_LIFE >= 0.18 and HitFeel.HURT_LIFE <= 0.26, "The hurt pulse left the 180–260 ms range.")
	_check(HitFeel.HURT_BAND >= 0.06 and HitFeel.HURT_BAND <= 0.09, "The hurt band left the 6–9 percent range.")
	_check(HitFeel.hurt_sector(Vector2.RIGHT) == 0 and HitFeel.hurt_sector(Vector2.DOWN) == 2, "Cardinal bearings were not quantized to eight sectors.")
	_check(HitFeel.hurt_sector(Vector2.LEFT) == 4 and HitFeel.hurt_sector(Vector2.UP) == 6, "Opposite bearings collapsed to one sector.")
	_check(HitFeel.hurt_sector(Vector2.RIGHT * 0.4) == HitFeel.hurt_sector(Vector2.RIGHT * 40.0), "Distance changed an otherwise identical bearing.")

	var fire := {"fireZones": [{"xMilli": 1500, "yMilli": 2500}]}
	var origin := Vector2(1.5, 2.5)
	_check(HitFeel.inside_fire_zone(fire, origin) and HitFeel.inside_fire_zone(fire, origin + Vector2(0.75, 0.0)), "The existing fire radius was not honored.")
	_check(not HitFeel.inside_fire_zone(fire, origin + Vector2(0.76, 0.0)), "A point outside the fire was treated as fire.")
	_check(HitFeel.permitted_hurt_direction(Vector2.LEFT, fire, origin) == Vector2.ZERO, "Fire damage gained a heading.")
	_check(HitFeel.permitted_hurt_direction(Vector2.LEFT, fire, origin + Vector2(3.0, 0.0)).is_equal_approx(Vector2.LEFT), "A permitted heading outside fire was discarded.")
	_check(HitFeel.permitted_hurt_direction(Vector2.ZERO, {}, Vector2.ZERO) == Vector2.ZERO, "A missing bearing was fabricated.")
	_check(HitFeel.permitted_hurt_direction(Vector2(NAN, 1.0), {}, Vector2.ZERO) == Vector2.ZERO, "An invalid bearing was drawn.")

	var plain := HitFeel.new()
	plain.hurt(40)
	var neutral: Dictionary = plain.hurt_edge()
	var view_size := Vector2(1920, 1080)
	var frame := AimReticle.hurt_polygons(view_size, neutral)
	_check(bool(neutral.neutral) and float(neutral.alpha) <= 0.12 and float(neutral.alpha) > 0.0, "Unknown damage exceeded the neutral edge or hid it.")
	_check(not _covered(frame, view_size * 0.5) and _covered(frame, Vector2(view_size.x * 0.5, 8.0)), "The neutral edge covered the crosshair or missed the rim.")

	var arcs := HitFeel.new()
	arcs.hurt(12, Vector2.RIGHT)
	arcs.hurt(18, Vector2.DOWN)
	var shown: Dictionary = arcs.hurt_edge()
	_check(not bool(shown.neutral) and shown.sectors.size() == 2 and is_equal_approx(float(shown.alpha), 0.13), "Two light sources did not stay at two arcs.")
	arcs.hurt(70, Vector2.LEFT)
	shown = arcs.hurt_edge()
	_check(shown.sectors.size() == 2 and int(shown.sectors[0]) == 0 and int(shown.sectors[1]) == 2, "A third bearing was added or the first two moved.")
	_check(is_equal_approx(float(shown.alpha), 0.27), "Heavy damage did not use the heavy arc.")
	var polygons := AimReticle.hurt_polygons(view_size, shown)
	_check(not _covered(polygons, view_size * 0.5), "Directional arcs covered the crosshair.")
	_check(_covered(polygons, Vector2(view_size.x - 12.0, view_size.y * 0.5)), "The right arc missed its sector.")
	_check(_covered(polygons, Vector2(view_size.x * 0.5, view_size.y - 12.0)), "The down arc missed its sector.")
	_check(not _covered(polygons, Vector2(12.0, view_size.y * 0.5)), "An unconfirmed left bearing was drawn.")

	var reduced := HitFeel.new()
	reduced.hurt(55, Vector2.RIGHT)
	var regular_alpha := reduced.hurt_alpha()
	reduced.reduced_flashing = true
	_check(is_equal_approx(regular_alpha, 1.0) and is_equal_approx(reduced.hurt_alpha(), 0.35), "Reduced flashing changed the existing hurt scale.")
	_check(is_equal_approx(float(reduced.hurt_edge().alpha), 0.27 * 0.35), "Reduced flashing did not dim the directional arc.")

	var separated := HitFeel.new()
	separated.hurt(20, Vector2.UP)
	separated.advance(0.30)
	separated.hurt(20, Vector2.UP)
	_check(float(separated.hurt_edge().alpha) > 0.02, "A later separate hit was suppressed.")

	var sustained := HitFeel.new()
	sustained.hurt(8)
	var lit := 0
	var peak := 0.0
	for _step in 600:
		sustained.advance(0.05)
		var alpha := float(sustained.hurt_edge().alpha)
		peak = maxf(peak, alpha)
		if alpha > 0.02:
			lit += 1
		sustained.hurt(8)
	var ratio := float(lit) / 600.0
	_check(ratio > 0.05 and ratio < 0.40 and peak <= 0.12 and peak > 0.0, "Thirty seconds of damage held a red screen: ratio %s peak %s." % [ratio, peak])
	_check(bool(sustained.hurt_edge().neutral), "Repeated damage without a bearing grew a heading.")


func _check_armor_contacts() -> void:
	var profile: Array = HitFeel.ARMOR_CHIPS
	_check(int(profile[0]) >= 3 and int(profile[0]) <= 5 and float(profile[2]) >= 0.09 and float(profile[2]) <= 0.125 and float(profile[5]) <= 0.24, "Armor chips left the count, lifetime, or radius budget.")
	var viewport := SubViewport.new()
	viewport.size = Vector2i(960, 540)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var view := View.new()
	viewport.add_child(view)
	view.build()
	view.set_process(false)
	await process_frame
	view.show_map(MAP_SIZE, MAP_SIZE, _terrain)
	var position := Vector3(5.5, 0.0, 6.5)
	view.show_actors({"victim": position}, Vector3(3.1, 0.0, 6.5), 100)
	var camera := view.get_node("TEMPORARY_CAMERA") as Camera3D
	camera.position = Vector3(3.1, 1.42, 6.5)
	camera.look_at(position + Vector3.UP)
	view.marker.hide()
	view._sync_render_camera()
	var feel := view.combat_feedback() as HitFeel
	for reduction in [0.10, 0.60]:
		var roster := {"victim": {"hp": 100, "x": 5.5, "y": 6.5, "armorReduction": reduction}}
		var impact := _shot(view, "armor-%s" % reduction, Vector3(3.1, 0.9, 6.5), Vector3.RIGHT, 6.0, roster)
		var expected := maxi(1, roundi(40.0 * (1.0 - reduction)))
		if impact.report.is_empty() or int(impact.report.damage) != expected or int(impact.detail.get("armor_absorbed", 0)) != 40 - expected:
			_fail("Armor reduction changed the reported remainder: %s" % impact.report)
			return
		feel.clear_combat_feedback()
		var details := {}
		details[str(impact.report.shot)] = impact.detail
		var dealt := feel.present([impact.report], view, true, details)
		if dealt != expected or feel._numbers.size() != 1 or int(feel._numbers[0].damage) != expected or feel._sparks.size() != 1:
			_fail("The damage number was not the remaining integer.")
			return
		var spark: Dictionary = feel._sparks[0]
		var chips := _visible_chips(spark.node)
		var farthest := 0.0
		if chips.size() != int(profile[0]) or spark.get("material", "") != "armor" or not is_equal_approx(float(spark.life), float(profile[2])):
			_fail("Armor contact did not use the short shield chips.")
			return
		for chip in chips:
			var mesh := chip as MeshInstance3D
			farthest = maxf(farthest, mesh.position.length())
			if not is_equal_approx(mesh.scale.x, mesh.scale.y) or mesh.scale.z >= mesh.scale.x:
				_fail("Armor chips were drawn as long streaks.")
				return
			var color := (mesh.material_override as StandardMaterial3D).albedo_color
			var shield := Color("#86dfff")
			if not is_equal_approx(color.r, shield.r) or not is_equal_approx(color.g, shield.g) or not is_equal_approx(color.b, shield.b) or absf(color.a - 0.92) > 0.03:
				_fail("Armor chips lost the shield color: %s" % color)
				return
		if farthest > 0.24:
			_fail("Armor chips spread beyond 0.24 m.")
			return
	var plain := _shot(view, "plain", Vector3(3.1, 0.9, 6.5), Vector3.RIGHT, 6.0, {"victim": {"hp": 100, "x": 5.5, "y": 6.5}})
	feel.clear_combat_feedback()
	var plain_details := {}
	plain_details[str(plain.report.shot)] = plain.detail
	feel.present([plain.report], view, true, plain_details)
	if plain.detail.has("armor_absorbed") or feel._sparks.is_empty() or feel._sparks[0].get("material", "") == "armor":
		_fail("An unarmored hit used the armor cue or invented absorption.")
		return
	view.show_actors({}, Vector3(3.1, 0.0, 6.5), 200)
	if not feel._sparks.is_empty():
		_fail("An armored actor leaving spawned another burst.")
		return
	feel.present([plain.report], view, true, plain_details)
	if not feel._sparks.is_empty() or not feel._numbers.is_empty():
		_fail("A departed actor gained a break effect.")
		return
	viewport.queue_free()


func _shot(view: TemporaryView, shot_id: String, origin: Vector3, direction: Vector3, reach: float, actors: Dictionary) -> Dictionary:
	var combat := Combat.new()
	var unit := direction.normalized()
	var flat := Vector2(direction.x, direction.z).normalized() * 20.0
	combat.sync_shots([{"id": shot_id, "clientLaunch": [origin.x, origin.z, reach], "vx": flat.x, "vy": flat.y, "flight": [origin.y, asin(unit.y)], "damage": 40, "attackerScale": 1}])
	var reports := combat.step(1.0, _terrain, Vector2i.ONE * MAP_SIZE, actors, [], [], "local", view)
	var report: Dictionary = reports[0] if not reports.is_empty() else {}
	return {"report": report, "detail": combat.take_impact_details().get(shot_id, {})}


func _visible_chips(root: Node3D) -> Array:
	return root.get_children().filter(func(child: Node) -> bool: return child is MeshInstance3D and (child as MeshInstance3D).visible)


func _covered(polygons: Array, point: Vector2) -> bool:
	for polygon in polygons:
		if Geometry2D.is_point_in_polygon(point, polygon):
			return true
	return false


func _save_fixtures(directory: String) -> void:
	DirAccess.make_dir_recursive_absolute(directory)
	var viewport := SubViewport.new()
	viewport.size = Vector2i(960, 540)
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var background := ColorRect.new()
	background.color = Color("#f4f7fb")
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	viewport.add_child(background)
	var hud := PlayerHud.new()
	viewport.add_child(hud)
	hud.show_vitals(22, 100, "head_2", "", 3)
	hud.show_equipment("rifle", 18, 42)
	if not await _capture(viewport, directory.path_join("low-health-armor.png")):
		_fail("The low-health fixture could not be saved.")
		return
	var feel := HitFeel.new()
	var overlay := _EdgeOverlay.new(feel)
	viewport.add_child(overlay)
	feel.hurt(48)
	overlay.queue_redraw()
	if not await _capture(viewport, directory.path_join("neutral-edge.png")):
		_fail("The neutral-edge fixture could not be saved.")
		return
	feel.clear_combat_feedback()
	feel.hurt(16, Vector2.RIGHT)
	feel.hurt(16, Vector2.UP)
	overlay.queue_redraw()
	if not await _capture(viewport, directory.path_join("directional-arcs.png")):
		_fail("The directional-arc fixture could not be saved.")
	viewport.queue_free()


func _capture(viewport: SubViewport, path: String) -> bool:
	await process_frame
	RenderingServer.force_draw()
	var texture := viewport.get_texture()
	if texture == null:
		return false
	var image := texture.get_image()
	return image != null and image.save_png(path) == OK


func _check(passed: bool, message: String) -> void:
	if not passed:
		_failures += 1
		push_error(message)


func _fail(message: String) -> void:
	_failures += 1
	push_error(message)


class _EdgeOverlay extends Control:
	var feel: HitFeel

	func _init(source: HitFeel) -> void:
		feel = source
		mouse_filter = MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(PRESET_FULL_RECT)

	func _draw() -> void:
		var edge: Dictionary = feel.hurt_edge()
		var color := Color("#de554a", float(edge.get("alpha", 0.0)))
		for polygon in AimReticle.hurt_polygons(size, edge):
			draw_colored_polygon(polygon, color)
