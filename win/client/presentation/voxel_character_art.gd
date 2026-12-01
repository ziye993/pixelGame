extends RefCounted

const SKINS := ["role-blue", "role-red", "role-yellow", "hero", "hero2", "hero3"]
const HERO := 3
const RED := 1
const SOLDIER_MOTION := {
	"role-blue": preload("res://presentation/blue_soldier_locomotion.res"),
	"role-red": preload("res://presentation/red_soldier_locomotion.res"),
	"role-yellow": preload("res://presentation/yellow_soldier_locomotion.res"),
}
const SOLDIER_WALK := {
	"role-blue": preload("res://presentation/blue_soldier_walk.res"),
	"role-red": preload("res://presentation/red_soldier_walk.res"),
	"role-yellow": preload("res://presentation/yellow_soldier_walk.res"),
}
const ACTIONS := {
	"role-blue": preload("res://presentation/blue_soldier_actions.res"),
	"role-red": preload("res://presentation/red_soldier_actions.res"),
	"role-yellow": preload("res://presentation/yellow_soldier_actions.res"),
}
const HEIGHT := 1.67
const PREFIX := "mixamorig_"

static var _libraries: Dictionary = {}

static func instantiate(role: int, catalog: ModelCatalog) -> Node3D:
	var key: String = SKINS[posmod(role, SKINS.size())] if role >= 0 else SKINS[0]
	var path := "res://mold/skins/%s.glb" % key
	if not ResourceLoader.exists(path):
		return null
	var scene := load(path) as PackedScene
	var model := scene.instantiate() as Node3D
	var skeleton := model.find_child("Skeleton3D", true, false) as Skeleton3D
	var animator := model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if skeleton == null or animator == null or skeleton.find_bone("mixamorig_RightHand") < 0 or not animator.has_animation(&"idle_001") or not animator.has_animation(&"run_001"):
		model.free()
		return null
	var bounds := catalog.model_bounds(model)
	if bounds.size.y <= 0.01:
		model.free()
		return null
	model.scale *= HEIGHT / bounds.size.y
	if not _libraries.has(key):
		_libraries[key] = _author_clips(animator, skeleton, SOLDIER_MOTION.get(key), SOLDIER_WALK.get(key))
	animator.add_animation_library(&"combat", _libraries[key])
	if ACTIONS.has(key):
		var actions: AnimationLibrary = ACTIONS[key]
		if not _libraries[key].has_animation(&"death"):
			_libraries[key].add_animation(&"death", actions.get_animation(&"death"))
		model.set_meta("soldier_actions", actions)
	model.set_meta("voxel_rig", true)
	return model

static func _author_clips(animator: AnimationPlayer, skeleton: Skeleton3D, body_motion: AnimationLibrary, walk_motion: AnimationLibrary) -> AnimationLibrary:
	var library := AnimationLibrary.new()
	var idle := animator.get_animation(&"idle_001")
	var run := animator.get_animation(&"run_001")
	# All actors use normalized copies instead of mixing source run_001 with the
	# locally-authored armed loop.  That keeps remote and local cadence aligned.
	# The earlier 0.53 s loop read as a sprint even at normal movement speed.
	library.add_animation(&"idle", _clip(idle, skeleton, idle.length if body_motion else 1.25, true, {}))
	library.add_animation(&"run", _clip(run, skeleton, 0.88, true, {}))
	library.add_animation(&"back_run", _clip(run, skeleton, 0.94, true, {}, true))
	library.add_animation(&"strafe_left", _clip(run, skeleton, 0.88, true, {
		"LeftUpLeg": [Vector3(0, 0, -13), Vector3(0, 0, 8), Vector3(0, 0, -13)],
		"RightUpLeg": [Vector3(0, 0, -9), Vector3(0, 0, 12), Vector3(0, 0, -9)],
		"Spine": [Vector3(0, 0, 9), Vector3(0, 0, 6), Vector3(0, 0, 9)],
	}))
	library.add_animation(&"strafe_right", _clip(run, skeleton, 0.88, true, {
		"LeftUpLeg": [Vector3(0, 0, 9), Vector3(0, 0, -12), Vector3(0, 0, 9)],
		"RightUpLeg": [Vector3(0, 0, 13), Vector3(0, 0, -8), Vector3(0, 0, 13)],
		"Spine": [Vector3(0, 0, -9), Vector3(0, 0, -6), Vector3(0, 0, -9)],
	}))
	# A three-phase ready pose makes the weapon read as being actively supported
	# rather than frozen to the wrist between shots.  It is intentionally subtle
	# so reticle aim stays stable and this still works on every imported skin.
	library.add_animation(&"rifle_ready", _clip(idle, skeleton, idle.length if body_motion else 1.15, true, {
		"RightArm": [Vector3(-42, -8, 7), Vector3(-45, -8, 8), Vector3(-42, -8, 7)],
		"RightForeArm": [Vector3(-43, 0, 0), Vector3(-46, 0, 0), Vector3(-43, 0, 0)],
		"LeftArm": [Vector3(-28, 10, -7), Vector3(-31, 10, -6), Vector3(-28, 10, -7)],
		"LeftForeArm": [Vector3(-44, -8, 0), Vector3(-47, -8, 0), Vector3(-44, -8, 0)],
		"Spine": [Vector3(1, 0, 0), Vector3(-2, 1, 0), Vector3(1, 0, 0)],
	}))
	library.add_animation(&"rifle_fire", _clip(idle, skeleton, 0.32, false, {
		"RightArm": [Vector3(-42, -8, 7), Vector3(-54, -8, 7), Vector3(-48, -8, 7), Vector3(-42, -8, 7)],
		"RightForeArm": [Vector3(-43, 0, 0), Vector3(-54, 0, 0), Vector3(-48, 0, 0), Vector3(-43, 0, 0)],
		"LeftArm": [Vector3(-28, 10, -7), Vector3(-33, 10, -6), Vector3(-30, 10, -7), Vector3(-28, 10, -7)],
		"LeftForeArm": [Vector3(-44, -8, 0), Vector3(-49, -8, 0), Vector3(-46, -8, 0), Vector3(-44, -8, 0)],
		"Spine": [Vector3(1, 0, 0), Vector3(-8, 3, 0), Vector3(-4, 1, 0), Vector3(1, 0, 0)],
	}))
	library.add_animation(&"reload", _clip(idle, skeleton, 1.12, false, {
		"RightArm": [Vector3(-42, -8, 7), Vector3(-31, 8, -5), Vector3(-19, 17, -11), Vector3(-31, 8, -5), Vector3(-42, -8, 7)],
		"RightForeArm": [Vector3(-43, 0, 0), Vector3(-51, 0, -5), Vector3(-64, 0, -8), Vector3(-51, 0, -5), Vector3(-43, 0, 0)],
		"LeftArm": [Vector3(-28, 0, 0), Vector3(-34, 7, 14), Vector3(-42, 11, 27), Vector3(-34, 7, 14), Vector3(-28, 0, 0)],
		"LeftForeArm": [Vector3(-44, -8, 0), Vector3(-57, -10, 8), Vector3(-68, -13, 16), Vector3(-57, -10, 8), Vector3(-44, -8, 0)],
		"Head": [Vector3.ZERO, Vector3(8, 0, 0), Vector3(14, 0, 0), Vector3(8, 0, 0), Vector3.ZERO],
	}))
	library.add_animation(&"jump", _clip(idle, skeleton, 0.68, false, {
		"LeftUpLeg": [Vector3(-18, 0, 0), Vector3(-53, 0, 0), Vector3(-12, 0, 0)],
		"RightUpLeg": [Vector3(15, 0, 0), Vector3(26, 0, 0), Vector3(-10, 0, 0)],
		"LeftLeg": [Vector3(18, 0, 0), Vector3(43, 0, 0), Vector3(16, 0, 0)],
		"RightLeg": [Vector3(27, 0, 0), Vector3(65, 0, 0), Vector3(16, 0, 0)],
		"Spine": [Vector3(11, 0, 0), Vector3(-6, 0, 0), Vector3(12, 0, 0)],
	}))
	library.add_animation(&"land", _clip(idle, skeleton, 0.28, false, {
		"LeftUpLeg": [Vector3(-22, 0, 0), Vector3(-29, 0, 5), Vector3.ZERO],
		"RightUpLeg": [Vector3(-22, 0, 0), Vector3(-29, 0, -5), Vector3.ZERO],
		"Spine": [Vector3(13, 0, 0), Vector3(21, 0, 0), Vector3.ZERO],
	}))
	library.add_animation(&"melee_swing", _clip(idle, skeleton, 0.44, false, {
		"RightArm": [Vector3(10, -24, 22), Vector3(-72, 18, -20), Vector3.ZERO],
		"RightForeArm": [Vector3(-39, 0, 0), Vector3(-12, 0, 0), Vector3.ZERO],
		"Spine": [Vector3(0, -13, 0), Vector3(12, 22, 0), Vector3.ZERO],
	}))
	library.add_animation(&"hurt", _clip(idle, skeleton, 0.38, false, {
		"Spine": [Vector3.ZERO, Vector3(-16, 11, 7), Vector3.ZERO],
		"Head": [Vector3.ZERO, Vector3(-10, -13, -9), Vector3.ZERO],
	}))
	var ready := library.get_animation(&"rifle_ready")
	var walks := ["run", "back_run", "strafe_left", "strafe_right"]
	if body_motion:
		# Eight in-place FBX cycles from Human Soldier Animations FREE, baked
		# onto this soldier skeleton. The recording drives the pelvis through the head
		# and both legs. Weapon hands take their pose independently.
		for gait in body_motion.get_animation_list():
			if library.has_animation(gait):
				library.remove_animation(gait)
			else:
				walks.append(gait)
			var body := _clip(body_motion.get_animation(gait), skeleton, 0.82, true, {})
			library.add_animation(gait, _with_arm_pose(body, idle))
		for gait in walk_motion.get_animation_list():
			var take := walk_motion.get_animation(gait)
			var name := walk_name(gait)
			library.add_animation(name, _with_arm_pose(_clip(take, skeleton, take.length, true, {}), idle))
			walks.append(name)
	for locomotion in walks:
		var legs := library.get_animation(locomotion)
		library.add_animation(StringName("armed_" + str(locomotion)), _armed_clip(legs, ready))
	return library

static func walk_name(gait: StringName) -> StringName:
	if gait == &"run":
		return &"walk"
	if gait == &"back_run":
		return &"walk_backward"
	return StringName("walk_" + str(gait))

static func _with_arm_pose(body: Animation, pose: Animation) -> Animation:
	for track in pose.get_track_count():
		if pose.track_get_type(track) != Animation.TYPE_ROTATION_3D:
			continue
		var path := pose.track_get_path(track)
		var bone := str(path.get_concatenated_subnames())
		if "Arm" in bone or "Hand" in bone or "Shoulder" in bone:
			var arm := body.add_track(Animation.TYPE_ROTATION_3D)
			body.track_set_path(arm, path)
			body.rotation_track_insert_key(arm, 0, pose.rotation_track_interpolate(track, 0))
	return body

static func _armed_clip(locomotion: Animation, ready: Animation) -> Animation:
	var animation := locomotion.duplicate() as Animation
	for track in animation.get_track_count():
		if animation.track_get_type(track) != Animation.TYPE_ROTATION_3D:
			continue
		var path := animation.track_get_path(track)
		var bone := str(path.get_concatenated_subnames())
		if not ("Arm" in bone or "Hand" in bone or "Shoulder" in bone):
			continue
		var ready_track := ready.find_track(path, Animation.TYPE_ROTATION_3D)
		if ready_track < 0:
			continue
		var rotation := ready.rotation_track_interpolate(ready_track, 0.13)
		for index in animation.track_get_key_count(track):
			animation.track_set_key_value(track, index, rotation)
	return animation

static func _clip(source: Animation, skeleton: Skeleton3D, duration: float, loop: bool, offsets: Dictionary, reverse := false) -> Animation:
	var clip := Animation.new()
	clip.length = duration
	clip.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	# Fixed-rate samples preserve the imported poses and keep copies small.
	var steps := maxi(6, ceili(duration * 24))
	for source_track in source.get_track_count():
		var kind := source.track_get_type(source_track)
		var path := source.track_get_path(source_track)
		if kind != Animation.TYPE_ROTATION_3D and kind != Animation.TYPE_POSITION_3D:
			continue
		if source.track_get_key_count(source_track) == 0:
			continue
		var name := str(path.get_concatenated_subnames())
		var bone := skeleton.find_bone(name)
		if bone < 0:
			continue
		var track := clip.add_track(kind)
		clip.track_set_path(track, path)
		var adjustments: Array = offsets.get(name.trim_prefix(PREFIX), [])
		var axes := skeleton.get_bone_global_rest(bone).basis.orthonormalized().inverse()
		for index in range(steps + 1):
			var ratio := float(index) / steps
			var sample := (1.0 - ratio if reverse else ratio) * source.length
			var stamp := duration * ratio
			if kind == Animation.TYPE_ROTATION_3D:
				var rotation := source.rotation_track_interpolate(source_track, sample)
				if not adjustments.is_empty():
					var phase := ratio * (adjustments.size() - 1)
					var first := int(phase)
					var angle: Vector3 = adjustments[first].lerp(adjustments[mini(first + 1, adjustments.size() - 1)], phase - first)
					var shift := Quaternion(axes * Vector3.RIGHT, deg_to_rad(angle.x))
					shift *= Quaternion(axes * Vector3.UP, deg_to_rad(angle.y))
					shift *= Quaternion(axes * Vector3.BACK, deg_to_rad(angle.z))
					rotation = (rotation * shift).normalized()
				clip.rotation_track_insert_key(track, stamp, rotation)
			else:
				var position := source.position_track_interpolate(source_track, sample)
				if name.ends_with("_Hips"):
					var origin := source.position_track_interpolate(source_track, 0.0)
					position.x = origin.x
					position.z = origin.z
				clip.position_track_insert_key(track, stamp, position)
	return clip
