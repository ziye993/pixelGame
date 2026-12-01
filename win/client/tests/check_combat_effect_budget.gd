extends SceneTree

const View = preload("res://presentation/temporary_view.gd")
const HitFeel = preload("res://presentation/hit_feel.gd")
const Art = preload("res://presentation/voxel_weapon_art.gd")

const FOCUS := Vector3(9.5, 0.0, 9.5)
const LOCAL_ID := "local-shot"
const PROJECTILE_REQUESTS := 192


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(960, 540)
	root.add_child(viewport)
	var view := View.new()
	viewport.add_child(view)
	view.build()
	view.set_process(false)
	view.set_first_person(true)
	view.show_actors({}, FOCUS, 0)
	var camera := view.get_node("TEMPORARY_CAMERA") as Camera3D
	camera.position = FOCUS + Vector3(0, 1.43, 0)
	camera.look_at(FOCUS + Vector3(0, 1.16, 10.0))
	view._sync_render_camera()
	var feel := view.combat_feedback() as HitFeel
	var ok := _check_tracers(view)
	if ok:
		ok = await _check_target_budget(view, feel)
	if ok:
		ok = _check_cover(view, feel, camera)
	if ok:
		ok = await _check_deferred_cover(view, feel)
	if ok:
		ok = await _check_activity_entry(view, feel, camera)
	viewport.queue_free()
	await process_frame
	if ok:
		print("COMBAT_EFFECT_BUDGET_OK")
	quit(0 if ok else 1)


func _check_tracers(view: TemporaryView) -> bool:
	var velocities := {LOCAL_ID: Vector3.RIGHT}
	var instance_ids := {}
	var timings := PackedInt64Array()
	for frame in 320:
		var points := {LOCAL_ID: FOCUS + Vector3(40, 0.6, 1)}
		# Slide the input window to force reclamation while nearer candidates stay ahead.
		for index in PROJECTILE_REQUESTS:
			points["shot-%04d" % (index + frame / 2)] = FOCUS + Vector3(index * 0.12, 0.6, 2.0 + frame * 0.02)
		var start := Time.get_ticks_usec()
		view.show_projectiles(points, frame * 16, velocities)
		if frame >= 20:
			timings.append(Time.get_ticks_usec() - start)
		if view._shots.size() != View.PROJECTILE_VISUAL_LIMIT or view._shot_tracks.size() != View.PROJECTILE_VISUAL_LIMIT:
			return _fail("Active tracer nodes or interpolation records exceeded the configured budget.")
		if not view._shots.has(LOCAL_ID) or not view._shots.has("shot-%04d" % (frame / 2)):
			return _fail("Farther remote tracers evicted the closest or locally owned candidate.")
		if view._shots.has("shot-%04d" % (PROJECTILE_REQUESTS - 1 + frame / 2)):
			return _fail("A farthest remote tracer took a slot over a nearer candidate.")
		for prop: Node3D in view._shots.values():
			instance_ids[prop.get_instance_id()] = true
		if not view._shot_pool.is_empty():
			return _fail("A saturated pool lost a free slot during recycling.")
	var original := view._shots[LOCAL_ID] as Node3D
	view.show_projectiles({}, 6000)
	if not view._shots.is_empty() or not view._shot_tracks.is_empty() or original.visible or view._shot_pool.size() != View.PROJECTILE_VISUAL_LIMIT or instance_ids.size() != View.PROJECTILE_VISUAL_LIMIT:
		return _fail("Leaving the visible set did not immediately hide and retain only the bounded pool.")
	var reused_id := "fresh-color"
	var position := Vector3(24.3, 2.8, 20.1)
	view.show_projectiles({reused_id: position}, 6001, {reused_id: Vector3.UP})
	var actual := view._shots[reused_id] as Node3D
	var reference := Art.tracer(reused_id)
	var expected_color := _tracer_color(reference)
	reference.free()
	if not actual.visible or not actual.position.is_equal_approx(position) or not (-actual.basis.z).is_equal_approx(Vector3.UP) or _tracer_color(actual) != expected_color:
		return _fail("A reused tracer carried old motion, orientation, hidden state or tint.")
	view.show_projectiles({}, 6002)
	print("COMBAT_BUDGET_TRACERS requests=", PROJECTILE_REQUESTS + 1, " active_nodes=", instance_ids.size(), " active_tracks=", View.PROJECTILE_VISUAL_LIMIT, " motion_frames=", timings.size(), " headless_p95_ms=", _p95_ms(timings))
	return true


func _check_target_budget(view: TemporaryView, feel: HitFeel) -> bool:
	var actors := {"bot-local-priority": FOCUS + Vector3(7.0, 0.0, 12.0)}
	for index in 32:
		actors["bot-%02d" % index] = FOCUS + Vector3((index % 8 - 3.5) * 0.43, 0, 4.0 + index / 8)
	view.show_actors(actors, FOCUS, 100)

	var contact := {"target": "bot-local-priority", "damage": 60, "path": [9.5, 9.5, 16.5, 21.5]}
	var timings := PackedInt64Array()
	var paint_frame_timings := PackedInt64Array()
	var total_timings := PackedInt64Array()
	var observed := {}
	for index in range(31, -1, -1):
		observed["bot-%02d" % index] = 18
	for burst in 72:
		await process_frame
		feel.clear_combat_feedback()
		var start := Time.get_ticks_usec()
		if burst % 2 == 0:
			view.present_hits([contact])
		feel.present_world_hits(observed, view)
		if burst % 2 != 0:
			view.present_hits([contact])
		var submission := Time.get_ticks_usec() - start
		timings.append(submission)
		start = Time.get_ticks_usec()
		feel._advance_paints()
		var paint_slice := Time.get_ticks_usec() - start
		paint_frame_timings.append(paint_slice)
		total_timings.append(submission + paint_slice)
		if feel._numbers.size() != HitFeel.NUMBER_LIMIT or feel._sparks.size() != HitFeel.SPARK_LIMIT or feel._paints.size() != HitFeel.PAINT_LIMIT or feel._tints.size() != HitFeel.TINT_LIMIT:
			return _fail("The damage, spark, stamp or tint pool missed its saturation limit.")
		var priority := view.visual_for_actor("bot-local-priority")
		var nearest := view.visual_for_actor("bot-03")
		var farthest := view.visual_for_actor("bot-31")
		for effects in [feel._sparks, feel._paints, feel._tints]:
			if not _has_anchor(effects, priority) or not _has_anchor(effects, nearest) or _has_anchor(effects, farthest):
				return _fail("Local/near priority was lost under a burst of observed hits.")
		if not feel._numbers.any(func(row: Dictionary) -> bool: return row.source == HitFeel.NumberSource.LOCAL) or not feel.hit_mark_heavy():
			return _fail("Local damage text or the hit marker was lost under a burst of observed hits.")
		if not (_effect_node(feel._paints, priority) as Node3D).visible:
			return _fail("An observed burst delayed the reserved local paint slot.")
		var visible := _visible_paints(feel)
		if visible != HitFeel.PAINT_STAMPS_PER_FRAME or feel._observed_paint_writes != HitFeel.OBSERVED_STAMPS_PER_FRAME:
			return _fail("A batch wrote more than the reserved paint budget in a single frame.")
		feel._advance_paints()
		if _visible_paints(feel) != visible:
			return _fail("Repeated submission in the same frame wrote extra stamps.")

	var retired := view.visual_for_actor("bot-local-priority")
	var spark := _effect_node(feel._sparks, retired) as Node3D
	var paint := _effect_node(feel._paints, retired) as MultiMeshInstance3D
	var deferred := feel._paints.filter(func(row: Dictionary) -> bool: return row.has("point"))
	if deferred.is_empty():
		return _fail("The fixture did not leave a deferred observed paint slot.")
	for step in 3:
		await process_frame
		var before := _visible_paints(feel)
		feel._advance_paints()
		var increment := _visible_paints(feel) - before
		if increment != mini(HitFeel.OBSERVED_STAMPS_PER_FRAME, HitFeel.PAINT_LIMIT - before):
			return _fail("The deferred queue failed to drain slices into the selected rows.")
	# New unpainted slots must still be canceled by the target removal path.
	await process_frame
	feel.clear_combat_feedback()
	feel.present_world_hits(observed, view)
	view.present_hits([contact])
	spark = _effect_node(feel._sparks, retired) as Node3D
	paint = _effect_node(feel._paints, retired) as MultiMeshInstance3D
	deferred = feel._paints.filter(func(row: Dictionary) -> bool: return row.has("point"))
	if deferred.is_empty():
		return _fail("The removal fixture did not contain deferred rows.")
	# An authoritative fall may still render a body for its animation.
	view.show_actors({}, FOCUS, 200, {}, {}, {"bot-local-priority": true})
	if retired.is_queued_for_deletion() or spark.visible or paint.visible:
		return _fail("A retired actor left a spark or paint in the same update while its fall played.")
	if not (feel._numbers.is_empty() and feel._sparks.is_empty() and feel._paints.is_empty() and feel._tints.is_empty()):
		return _fail("Target-bound effects survived actor removal before the next frame.")
	if feel._tint_pool.size() != HitFeel.TINT_LIMIT or feel._spark_pool.size() != HitFeel.SPARK_LIMIT or feel._paint_pool.size() != HitFeel.PAINT_LIMIT:
		return _fail("Retirement did not return all allocated effects to their pools.")
	await process_frame
	feel._advance_paints()
	if deferred.any(func(row: Dictionary) -> bool: return (row["node"] as Node3D).visible):
		return _fail("A delayed stamp reappeared after its target left AOI.")
	feel.present_world_hit("bot-local-priority", 18, view)
	if not feel._numbers.is_empty() or not feel._sparks.is_empty():
		return _fail("An observed hit for a missing actor generated position feedback.")
	view.show_actors({"bot-local-priority": actors["bot-local-priority"]}, FOCUS, 220)
	feel.advance(0.0)
	if view.visual_for_actor("bot-local-priority") == retired or not feel._numbers.is_empty():
		return _fail("AOI re-entry recreated old hit feedback.")
	view.show_actors({}, FOCUS, 230)
	feel.clear_combat_feedback()
	print("COMBAT_BUDGET_CROWD actors=", actors.size(), " bursts=", timings.size(), " numbers=", HitFeel.NUMBER_LIMIT, " sparks=", HitFeel.SPARK_LIMIT, " paints=", HitFeel.PAINT_LIMIT, " tints=", HitFeel.TINT_LIMIT, " headless_submission_p95_ms=", _p95_ms(timings), " headless_paint_slice_p95_ms=", _p95_ms(paint_frame_timings), " headless_with_first_paint_slice_p95_ms=", _p95_ms(total_timings))
	return true


func _check_cover(view: TemporaryView, feel: HitFeel, camera: Camera3D) -> bool:
	var terrain := "0".repeat(20 * 8 + 8) + "1" + "0".repeat(20 * 20 - (20 * 8 + 9))
	view.show_map(20, 20, terrain)
	view.show_actors({"hidden": Vector3(8.5, 0, 11.0), "clear": Vector3(6.2, 0.0, 9.4)}, Vector3(8.5, 0, 5.35), 300)
	camera.position = Vector3(8.5, 1.43, 5.35)
	camera.look_at(Vector3(8.5, 1.16, 10.5))
	view._sync_render_camera()
	feel.present_world_hit("hidden", 18, view)
	if not feel._numbers.is_empty() or not feel._sparks.is_empty() or not feel._paints.is_empty() or not feel._tints.is_empty():
		return _fail("A snapshot hit exposed an enemy behind a solid wall.")
	feel.present_world_hits({"hidden": 28, "clear": 18, "unseen": 180}, view)
	var clear := view.visual_for_actor("clear")
	for events in [feel._sparks, feel._paints, feel._tints]:
		if events.size() != 1 or not _has_anchor(events, clear):
			return _fail("Batch eligibility admitted a blocked or missing target.")
	feel.clear_combat_feedback()
	view.present_hits([{"target": "hidden", "damage": 20, "path": [8.5, 5.35, 8.5, 10.75]}])
	feel.advance(0.0)
	if not feel._numbers.is_empty() or feel.hit_mark_alpha() <= 0.0:
		return _fail("The wall exposed a spatial damage number or erased the local impact cue.")
	feel.clear_combat_feedback()
	return true


func _check_deferred_cover(view: TemporaryView, feel: HitFeel) -> bool:
	view.show_map(20, 20, "0".repeat(20 * 20))
	feel.present_world_hits({"hidden": 28, "clear": 18}, view)
	if feel._paints.size() != 2 or _visible_paints(feel) != 0:
		return _fail("Deferred cover fixture did not start with two visible-source requests.")
	var hidden := view.visual_for_actor("hidden")
	var pending := _effect_node(feel._paints, hidden)
	var terrain := "0".repeat(20 * 8 + 8) + "1" + "0".repeat(20 * 20 - (20 * 8 + 9))
	view.show_map(20, 20, terrain)
	await process_frame
	feel._advance_paints()
	if _has_anchor(feel._paints, hidden) or pending.visible or _visible_paints(feel) != 1:
		return _fail("An observed deferred stamp appeared after its source went behind a wall.")
	feel.clear_combat_feedback()
	return true


func _check_activity_entry(view: TemporaryView, feel: HitFeel, camera: Camera3D) -> bool:
	view.show_actors({}, FOCUS, 350)
	view.show_map(24, 24, "0".repeat(24 * 24))
	camera.position = FOCUS + Vector3(0, 1.43, 0)
	camera.look_at(FOCUS + Vector3(0, 1.16, 10.0))
	view._sync_render_camera()
	var rows: Array[Dictionary] = []
	for index in range(31, -1, -1):
		var point := FOCUS + Vector3((index % 8 - 3.5) * 0.43, 0, 4.0 + index / 8)
		rows.append({"id": index + 1, "kind": "dog", "posXMilli": roundi(point.x * 1000.0), "posYMilli": roundi(point.z * 1000.0), "hp": 100})
	var healthy := {"phase": "freeForAll", "monsters": rows}
	var damaged := healthy.duplicate(true)
	for row in damaged.monsters:
		row.hp = 82
	var timings := PackedInt64Array()
	var baseline := PackedInt64Array()
	var delta_timings := PackedInt64Array()
	var summed := PackedInt64Array()
	for burst in 48:
		await process_frame
		feel.clear_combat_feedback()
		view.show_activity(healthy)
		var start := Time.get_ticks_usec()
		view.show_activity(healthy)
		var no_hits := Time.get_ticks_usec() - start
		start = Time.get_ticks_usec()
		view.show_activity(damaged)
		var submission := Time.get_ticks_usec() - start
		var selected := feel._sparks.size() == HitFeel.SPARK_LIMIT and feel._tints.size() == HitFeel.TINT_LIMIT
		if not selected or feel._paints.size() != HitFeel.PAINT_LIMIT or _visible_paints(feel) != 0:
			return _fail("Actual activity snapshot did not queue a bounded final set of hit effects.")
		start = Time.get_ticks_usec()
		feel._advance_paints()
		var paint_slice := Time.get_ticks_usec() - start
		if _visible_paints(feel) != HitFeel.OBSERVED_STAMPS_PER_FRAME or feel.hit_mark_alpha() > 0:
			return _fail("Observed activity hits exceeded their paint slice or created a local marker.")
		if burst >= 8:
			timings.append(submission)
			baseline.append(no_hits)
			summed.append(submission + paint_slice)
			delta_timings.append(maxi(submission + paint_slice - no_hits, 0))
	view.show_activity({})
	if not feel._tints.is_empty() or not feel._sparks.is_empty() or not feel._paints.is_empty():
		return _fail("Actual activity teardown left a material, spark, or pending paint effect.")
	print("COMBAT_BUDGET_ACTIVITY monsters=", rows.size(), " frames=", timings.size(), " headless_no_damage_p95_ms=", _p95_ms(baseline), " headless_show_activity_p95_ms=", _p95_ms(timings), " headless_with_first_paint_slice_p95_ms=", _p95_ms(summed), " headless_paired_extra_p95_ms=", _p95_ms(delta_timings))
	return true


func _visible_paints(feel: HitFeel) -> int:
	return feel._paints.filter(func(row: Dictionary) -> bool: return (row["node"] as Node3D).visible).size()


func _tracer_color(prop: Node3D) -> Color:
	var mesh := prop.get_child(1) as MeshInstance3D
	return (mesh.get_active_material(0) as StandardMaterial3D).albedo_color


func _effect_node(effects: Array[Dictionary], anchor: Node3D) -> Node3D:
	for effect in effects:
		if effect.anchor == anchor:
			return effect.node
	return null


func _has_anchor(effects: Array[Dictionary], anchor: Node3D) -> bool:
	return effects.any(func(effect: Dictionary) -> bool: return effect.anchor == anchor)


func _p95_ms(timings: PackedInt64Array) -> float:
	timings.sort()
	return timings[ceili(timings.size() * 0.95) - 1] / 1000.0


func _fail(message: String) -> bool:
	push_error(message)
	return false
