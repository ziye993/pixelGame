extends SceneTree

const TemporaryViewScript = preload("res://presentation/temporary_view.gd")

func _init() -> void:
	call_deferred("run")

func run() -> void:
	var view := TemporaryViewScript.new()
	view.first_person_body_hold = false  # covers the separate first-person rig
	root.add_child(view)
	view.build()
	view.set_local_weapon("rifle")
	if view._held_weapon == null or view._held_weapon.get_parent().name != "RightHandWeaponSocket":
		fail("third-person weapon is not mounted to the block hand")
		return
	view.set_first_person(true)
	if view._held_weapon == null or view._held_weapon.get_parent().name != "FirstPersonWeaponSocket":
		fail("first-person weapon is not mounted to the block hand")
		return
	# First person renders the real body (head stripped) with its own arms
	# solved onto the weapon socket; the block arm meshes stay hidden.
	if not view.marker.visible or view._find_skeleton(view.marker).get_node_or_null("FirstPersonBodyIK") == null:
		fail("first-person view does not render the local body with arm IK")
		return
	view.first_person_pitch = -0.45
	view._aim(view.marker.position)
	var sight: Array = view.shot_solution().sight
	var combat := preload("res://prediction/local_combat.gd").new()
	combat.sync_shots([{"id":"pitch-shot","clientLaunch":[4,4,10],"flight":[sight[1],sight[3]],"vx":0,"vy":10,"damage":40,"attackerScale":1}])
	view.show_projectiles(combat.points(),0)
	var pitch_tracer := view._shots["pitch-shot"] as Node3D
	var start_y := pitch_tracer.position.y
	combat.step(.1,"0".repeat(100),Vector2i(10,10),{},[],[],"viewer")
	view.show_projectiles(combat.points(),100)
	if pitch_tracer.position.y >= start_y - .08:
		fail("tracer did not follow the pitched projectile")
		return
	view.show_projectiles({}, 101)
	view.first_person_pitch = -0.15
	view._aim(view.marker.position)
	# The held weapon (which the body's hands are solved onto) must be on screen.
	if not root.get_camera_3d().is_position_in_frustum(view._held_weapon.to_global(Vector3.UP * 0.45)):
		fail("first-person weapon is outside the rendered camera frustum")
		return
	view.look_first_person(Vector2(100.0, 0.0))
	if absf(view.marker.rotation.y - view.first_person_yaw) > 0.001:
		fail("first-person look did not turn the body")
		return
	view.first_person_yaw = 0.0
	view.set_local_player_motion(Vector2(0.0, -1.0))
	if str(view.marker.get_meta("player_animation", "")).find("walk_backward") < 0:
		fail("backward movement did not select back_run")
		return
	if absf(float(view.marker.get_meta("player_target_yaw", 99.0))) > 0.001:
		fail("backward movement changed the first-person body heading")
		return
	var aim_camera := view.get_node("TEMPORARY_CAMERA") as Camera3D
	view.place(view.marker.position)
	var aim_pose := aim_camera.global_transform
	view.toggle_follow_view()
	if not view.first_person or not view.third_person_view or not aim_pose.is_equal_approx(aim_camera.global_transform):
		fail("local F5 view changed the first-person gameplay camera")
		return
	if not view.marker.visible or view._held_weapon.get_parent().name != "SoldierGrip" or view._first_person_arm.visible:
		fail("shoulder camera did not display the equipped actor")
		return
	var shoulder_pose := view._render_camera.global_transform
	var body_heading := view.marker.rotation.y
	view.set_free_look(true)
	view.look_first_person(Vector2(1000, -160))
	if view._render_camera.global_position.distance_to(shoulder_pose.origin) < 1.0 or not aim_camera.global_transform.is_equal_approx(aim_pose) or not is_equal_approx(view.marker.rotation.y,body_heading):
		fail("free look did not orbit independently of body and gameplay aim")
		return
	view.set_free_look(false)
	if not shoulder_pose.is_equal_approx(view._render_camera.global_transform):
		fail("free look release did not restore the shoulder camera")
		return
	for role in [0, 1, 2]:
		view.use_local_role(role)
		view.set_local_weapon("rifle")
		var soldier := view._find_animation_player(view.marker)
		for clip in [&"combat/idle", &"combat/rifle_ready"]:
			if not is_equal_approx(soldier.get_animation(clip).length, soldier.get_animation(&"idle_001").length):
				fail("soldier idle cadence differs from the source take")
				return
		for pitch: float in [-0.55, 0.0, 0.6]:
			view.first_person_pitch = pitch
			view._aim(view.marker.position)
			for settle in 4:
				await process_frame
			var solution := view.shot_solution()
			var launch: Array = solution.sight
			var muzzle := Vector3(view.marker.position.x + launch[0], launch[1], view.marker.position.z + launch[2])
			var direction := Vector3(cos(solution.aim)*cos(launch[3]), sin(launch[3]), sin(solution.aim)*cos(launch[3]))
			if muzzle.distance_to(view._weapon_flash.global_position) > 0.001 or direction.dot(view.barrel_direction()) < 0.99999 or view.barrel_aim_error_deg() > 4.0:
				# Shots leave along the barrel; the barrel converges on the aim
				# (records/leader03/phase4/HOLD-AND-BARREL.md).
				fail("soldier %d pitch %.2f muzzle %s flash %s target %s direction %s" % [role,pitch,muzzle,view._weapon_flash.global_position,view._sight_target(),direction])
				return
			if Vector2(launch[0],launch[2]).length() > 2.0 or launch[1] < 0:
				fail("projectile launch outside the supported sight bounds")
				return
	view.look_first_person(Vector2(200, 0))
	if absf(view.marker.rotation.y - view.first_person_yaw) > 0.001:
		fail("first-person body heading did not remain synchronized")
		return
	view.toggle_follow_view()
	if not view.marker.visible or view._held_weapon.get_parent().name != "FirstPersonWeaponSocket":
		fail("returning to first person did not restore the viewmodel")
		return
	# Remote players must resolve to the same normalized combat/run loop as the
	# local character instead of falling back to the imported run_001 cadence.
	view.show_actors({"enemy-motion": Vector3(3.0, 0.0, 3.0)}, Vector3.ZERO, 100)
	view.show_actors({"enemy-motion": Vector3(3.4, 0.0, 3.0)}, Vector3.ZERO, 200)
	var remote := view.visual_for_actor("enemy-motion")
	var remote_animator := view._find_animation_player(remote)
	if remote_animator == null or remote_animator.assigned_animation != &"combat/run":
		fail("remote walking did not select the normalized combat/run animation")
		return
	var remote_skeleton := view._find_skeleton(remote)
	var left_leg := remote_skeleton.find_bone("mixamorig_LeftUpLeg")
	if left_leg < 0:
		fail("remote skin has no left upper leg bone")
		return
	remote_animator.advance(0.22)
	remote_skeleton.force_update_all_bone_transforms()
	var leg_start := remote_skeleton.get_bone_pose_rotation(left_leg)
	remote_animator.advance(0.22)
	remote_skeleton.force_update_all_bone_transforms()
	if remote_skeleton.get_bone_pose_rotation(left_leg).angle_to(leg_start) < 0.03:
		fail("remote combat/run does not visibly move the leg bone")
		return
	for running: bool in [false, true]:
		var stamp := 300 if not running else 400
		view.show_actors({"enemy-motion":Vector3(3.0 + stamp * .003,0,3.0)}, Vector3.ZERO, stamp, {}, {}, {}, {"enemy-motion":running})
		var clip := &"combat/run" if running else &"combat/walk"
		if remote_animator.assigned_animation != clip:
			fail("remote player did not follow the reported walk/run state")
			return
	# The quick-play development character is the pink/white hero rather than
	# the blue default. Verify that this exact local skin receives the same
	# continuous walk clip and visibly swings its leg bones.
	view.use_local_role(TemporaryViewScript.CharacterArt.HERO)
	view.set_local_weapon("")
	view.set_local_player_motion(Vector2.RIGHT)
	var local_animator := view._find_animation_player(view.marker)
	var local_skeleton := view._find_skeleton(view.marker)
	var local_leg := local_skeleton.find_bone("mixamorig_LeftUpLeg")
	if local_animator == null or not local_animator.assigned_animation in [&"combat/run", &"combat/back_run", &"combat/strafe_left", &"combat/strafe_right"] or local_leg < 0:
		fail("development hero did not enter a normalized combat walk clip")
		return
	local_animator.advance(0.22)
	local_skeleton.force_update_all_bone_transforms()
	var local_leg_start := local_skeleton.get_bone_pose_rotation(local_leg)
	local_animator.advance(0.22)
	local_skeleton.force_update_all_bone_transforms()
	if local_skeleton.get_bone_pose_rotation(local_leg).angle_to(local_leg_start) < 0.03:
		fail("development hero combat/run does not visibly move the leg bone")
		return
	view.set_local_weapon("rifle")
	view.set_local_player_motion(Vector2.ZERO)
	var animator := view._find_animation_player(view.marker)
	# Standing still loops the living idle (breathing, glance, weight shift).
	if not animator.is_playing() or animator.get_animation(animator.assigned_animation).loop_mode != Animation.LOOP_LINEAR:
		fail("standing still must loop the idle instead of freezing")
		return
	if animator.assigned_animation != &"combat/rifle_ready" or not is_equal_approx(view.player_height(), 1.67):
		fail("armed idle or the existing traversal height was lost")
		return
	var skeleton := view._find_skeleton(view.marker)
	var wrist := skeleton.find_bone("mixamorig_RightHand")
	skeleton.force_update_all_bone_transforms()
	var ready_wrist := skeleton.get_bone_global_pose(wrist).origin
	view.play_local_pose("reload")
	animator.advance(0.36)
	skeleton.force_update_all_bone_transforms()
	if skeleton.get_bone_global_pose(wrist).origin.distance_to(ready_wrist) < 0.047:
		fail("reload does not move the skinned weapon hand")
		return
	for clip in ["reload", "jump", "land", "hurt", "melee_swing", "rifle_fire"]:
		view.play_local_pose(clip)
		if animator.assigned_animation != StringName("combat/" + clip):
			fail("action did not enter its animation: " + clip)
			return
		animator.advance(0.12)
	view.use_local_role(TemporaryViewScript.CharacterArt.RED)
	view.toggle_follow_view()
	view.set_local_weapon("rifle")
	view.first_person_yaw = 0.7
	var heading := view.first_person_yaw
	for row in [[Vector2(0,-1),"walk_backward"], [Vector2(1,-1),"back_left"], [Vector2(-1,-1),"back_right"]]:
		view.set_local_player_motion(row[0].rotated(-heading))
		if not str(view.marker.get_meta("player_animation")).contains(row[1]) or not is_equal_approx(view.marker.rotation.y,heading):
			fail("red soldier turned away from aim or selected wrong diagonal")
			return
	view.set_local_player_motion(Vector2(0,1).rotated(-heading), true)
	if not str(view.marker.get_meta("player_animation")).contains("armed_run"):
		fail("Shift did not switch from walking to running")
		return
	view.set_local_player_motion(Vector2(0,1).rotated(-heading))
	if not str(view.marker.get_meta("player_animation")).contains("armed_walk"):
		fail("releasing Shift did not resume walking")
		return
	view.play_local_pose("reload")
	view.set_local_player_motion(Vector2(1,0).rotated(-heading))
	if view._soldier_pose.action != "reload" or not str(view.marker.get_meta("player_animation")).contains("strafe_left"):
		fail("changing direction interrupted moving reload")
		return
	view.play_local_weapon_fire("rifle",0)
	if view._soldier_pose.action != "rifle_fire" or not str(view.marker.get_meta("player_animation")).contains("strafe_left"):
		fail("firing interrupted footwork")
		return
	for item in ["hammer"]:
		view.play_local_weapon_fire(item,0)
		if view._soldier_pose.action != "hammer":
			fail("wrong melee choreography")
			return
	view.queue_free()
	await process_frame
	print("PLAYER_PRESENTATION_CHECK_OK")
	quit()

func fail(message: String) -> void:
	push_error(message)
	quit(1)
