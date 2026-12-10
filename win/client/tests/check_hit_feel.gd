extends SceneTree

const HitFeelScript = preload("res://presentation/hit_feel.gd")


func _initialize() -> void:
	if not _check_math():
		quit(1)
		return
	call_deferred("_check_scene")


func _check_math() -> bool:
	if absf(HitFeelScript.sample(10.0, 0.0)) > 0.0001:
		push_error("pistol shake must start at zero")
		return false
	if absf(HitFeelScript.sample(10.0, 0.016) - 2.92) > 0.08:
		push_error("pistol shake at 16 ms drifted: %s" % HitFeelScript.sample(10.0, 0.016))
		return false
	if absf(HitFeelScript.sample(10.0, 0.033) - 2.71) > 0.08:
		push_error("pistol shake at 33 ms drifted: %s" % HitFeelScript.sample(10.0, 0.033))
		return false
	if absf(HitFeelScript.sample(110.0, 0.033) - 10.0) > 0.08:
		push_error("sniper shake at 33 ms drifted: %s" % HitFeelScript.sample(110.0, 0.033))
		return false
	if absf(HitFeelScript.meters_per_pixel(20.554, 65.0, 1080.0) - 0.02425) > 0.0002:
		push_error("pixel to meter conversion drifted")
		return false
	var grouped := HitFeelScript.group_reports([
		{"target": "a", "damage": 40, "path": [0, 0, 1, 0], "cell": [1, 2]},
		{"shot": "wall", "damage": 20},
		{"target": "a", "damage": 40, "path": [0, 0, 2, 0]},
		{"target": "b", "damage": 0},
		{"target": "b", "damage": 10},
	])
	if grouped.size() != 2 or int(grouped[0]["damage"]) != 80 or int(grouped[1]["damage"]) != 10:
		push_error("hit reports were not grouped by target")
		return false
	if grouped[0]["path"][2] != 2:
		push_error("grouped hit kept the wrong path")
		return false
	var feel = HitFeelScript.new()
	feel.push_shake(10.0, Vector2.RIGHT, false)
	feel.advance(0.0)
	feel.advance(0.023)
	var pistol_offset := feel.screen_offset().length()
	if absf(pistol_offset - HitFeelScript.raw_peak(10.0)) > 0.25:
		push_error("pistol peak was not reached: %s" % pistol_offset)
		return false
	var carried := feel.screen_offset()
	feel.push_shake(110.0, Vector2.RIGHT, false)
	if feel.screen_offset().distance_to(carried) > 0.05:
		push_error("a stronger hit snapped the picture back to center")
		return false
	if absf(feel.active_peak() - 10.0) > 0.01:
		push_error("sniper peak was not applied")
		return false
	feel.advance(0.0)
	feel.advance(0.033)
	feel.push_shake(5.0, Vector2.RIGHT, false)
	if absf(feel.active_peak() - 10.0) > 0.01:
		push_error("a weaker hit replaced the stronger shake")
		return false
	feel.shake_scale = 0.0
	if feel.screen_offset() != Vector2.ZERO:
		push_error("shake scale 0 still moves the picture")
		return false
	feel.kick_weapon(5.5)
	if feel.screen_offset() != Vector2.ZERO:
		push_error("shake scale 0 still allows weapon kick")
		return false
	feel.free()
	return true


func _check_scene() -> void:
	var view = load("res://presentation/temporary_view.gd").new()
	root.add_child(view)
	view.build()
	var logical: Camera3D = view.get_node("TEMPORARY_CAMERA")
	var render: Camera3D = logical.get_node("HIT_FEEL_CAMERA")
	if logical.current or not render.current:
		push_error("render camera is not separated from the picking camera")
		quit(1)
		return
	var before := logical.global_position
	var aim_before: Vector3 = view.ground_point(Vector2(400, 300))
	view._hit_feel.push_shake(110.0, Vector2.RIGHT, false)
	view._hit_feel.advance(0.0)
	view._hit_feel.advance(0.033)
	view._aim(view.marker.position)
	if logical.global_position.distance_to(before) > 0.001:
		push_error("shake moved the picking camera")
		quit(1)
		return
	if render.position.x > -0.15:
		push_error("shake did not offset the render camera: %s" % render.position)
		quit(1)
		return
	var aim_after: Vector3 = view.ground_point(Vector2(400, 300))
	if aim_before.distance_to(aim_after) > 0.001:
		push_error("shake moved the ground point under the cursor")
		quit(1)
		return
	view.present_hits([
		{"target": "missing-actor", "damage": 20, "path": [1, 1, 3, 1]},
		{"target": "missing-actor", "damage": 20, "path": [1, 1, 4, 1]},
	])
	if view._hit_feel._numbers.size() != 1 or int(view._hit_feel._numbers[0]["damage"]) != 40:
		push_error("two pellets did not become one damage number")
		quit(1)
		return
	if view._hit_feel._sparks.size() != 1:
		push_error("two pellets did not share one spark")
		quit(1)
		return
	if not _check_extended_feedback(view, logical):
		quit(1)
		return
	view.queue_free()
	await process_frame
	print("HIT_FEEL_CHECK_OK")
	quit(0)


func _check_extended_feedback(view: TemporaryView, logical: Camera3D) -> bool:
	var feedback := view.combat_feedback()
	if feedback.hit_mark_alpha() <= 0 or feedback.hit_mark_heavy():
		push_error("regular actor hit did not trigger the regular hit marker")
		return false
	feedback.advance(0.0)
	feedback.advance(0.20)
	var state := {"phase": "freeForAll", "monsters": [{"id": 1, "kind": "dog", "x": 2, "y": 2, "hp": 100}]}
	var impacts: Array[int] = []
	view.monster_impact.connect(func(_point: Vector3, damage: int) -> void: impacts.append(damage))
	view.show_activity(state)
	var monster := view.visual_for_actor("monster-1")
	# Block-built monsters keep their player inside the imported model.
	var animator := view._monster_animator(monster)
	animator.speed_scale = 0.8
	state["monsters"][0]["hp"] = 35
	view.show_activity(state)
	view.show_activity(state)
	if impacts != [65] or animator.speed_scale != 0.0 or feedback.hit_mark_alpha() != 0.0:
		push_error("monster HP loss must trigger one local pose hold and no shooter marker")
		return false
	feedback.advance(0.0)
	feedback.advance(0.050)
	# The hurt clip that starts with the hit plays at its authored rate (1.0); the
	# hit-stop must hand exactly that rate back.
	if not is_equal_approx(animator.speed_scale, 1.0):
		push_error("the target's original animation speed was not restored")
		return false
	view.show_activity({})
	feedback.advance(0.0)
	feedback.advance(0.25)
	var camera_pose := logical.global_transform
	view.play_local_weapon_fire("activity_medic_smg", 0.0)
	if not is_instance_valid(view._weapon_flash) or not view._weapon_flash.visible or feedback.screen_offset().length() < 1.0:
		push_error("medic SMG did not use the existing SMG model or trigger fire feedback")
		return false
	view._sync_render_camera()
	if not camera_pose.is_equal_approx(logical.global_transform):
		push_error("weapon recoil moved the gameplay camera")
		return false
	view.present_local_damage(30)
	if feedback.hurt_alpha() <= 0.0:
		push_error("local damage did not trigger hurt feedback")
		return false
	feedback.advance(0.30)
	if feedback.hurt_alpha() != 0.0 or feedback.screen_offset() != Vector2.ZERO:
		push_error("local damage overlay or fire recoil did not decay")
		return false
	var audio := TemporaryAudio.new()
	view.add_child(audio)
	audio.build()
	var shot: AudioStreamWAV = audio._combat_sound("heavy_shot")
	var hit: AudioStreamWAV = audio._combat_sound("hit")
	if shot == hit or shot.data.is_empty() or hit.data.is_empty():
		push_error("fire and impact should produce separate, playable audio streams")
		return false
	return true
