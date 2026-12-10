extends SkeletonModifier3D

const BLEND_TIME := 0.108
const LEG_BONES := [
	"mixamorig_LeftUpLeg", "mixamorig_LeftLeg", "mixamorig_LeftFoot", "mixamorig_LeftToeBase",
	"mixamorig_RightUpLeg", "mixamorig_RightLeg", "mixamorig_RightFoot", "mixamorig_RightToeBase",
	# The pelvis belongs to the stride too: an upper-body action must not drop
	# or twist the hips over running legs.
	"mixamorig_Hips",
]

var _gait: Animation
var _tracks: Array[Vector2i] = []
var _phase := 0.0
var _weight := 0.0
var _moving := false
var _covering := false
## Playback rate of the gait being covered (the view scales strides to ground speed).
var rate := 1.0
var _hips_position := Vector2i(-1, -1)
## Pelvis and first spine bone: the stride may turn the pelvis toward the travel
## direction, but the chest (and the gun in its hands) must keep the heading the
## upper-body action authored, or shots taken while strafing aim off the crosshair.
var _hips_bone := -1
var _spine_bone := -1


func cover(gait: Animation, phase: float) -> void:
	# The body is already showing this phase on the preceding frame.
	if not active or _gait == null:
		_phase = fposmod(phase, 1.0)
		_weight = 1.0 if gait != null else 0.0
	_covering = true
	retarget(gait)


func is_covering() -> bool:
	return _covering


func retarget(gait: Animation) -> void:
	_moving = gait != null
	if gait == null or _gait == gait:
		return
	_gait = gait
	_tracks.clear()
	var skeleton := get_skeleton()
	for track in gait.get_track_count():
		if gait.track_get_type(track) != Animation.TYPE_ROTATION_3D:
			continue
		var name := str(gait.track_get_path(track).get_concatenated_subnames())
		if name not in LEG_BONES:
			continue
		var bone := skeleton.find_bone(name)
		if bone >= 0:
			_tracks.append(Vector2i(track, bone))
	_hips_bone = skeleton.find_bone("mixamorig_Hips")
	_spine_bone = skeleton.find_bone("mixamorig_Spine")
	_hips_position = Vector2i(-1, -1)
	for track in gait.get_track_count():
		if gait.track_get_type(track) == Animation.TYPE_POSITION_3D and str(gait.track_get_path(track).get_concatenated_subnames()) == "mixamorig_Hips":
			_hips_position = Vector2i(track, skeleton.find_bone("mixamorig_Hips"))
	active = not _tracks.is_empty()


func finish() -> void:
	_covering = false


func cancel() -> void:
	_covering = false
	_moving = false
	_weight = 0.0
	_gait = null
	_hips_position = Vector2i(-1, -1)
	_tracks.clear()
	active = false


func _process_modification_with_delta(delta: float) -> void:
	if _gait == null or _tracks.is_empty():
		return
	var target := 1.0 if _covering and _moving else 0.0
	_weight = move_toward(_weight, target, delta / BLEND_TIME)
	if _moving:
		_phase = fposmod(_phase + delta * rate / maxf(_gait.length, 0.001), 1.0)
	if _weight <= 0.0:
		if not _covering:
			cancel()
		return
	var skeleton := get_skeleton()
	var moment := _phase * _gait.length
	var blend := smoothstep(0.0, 1.0, _weight)
	var action_hips := skeleton.get_bone_pose_rotation(_hips_bone) if _hips_bone >= 0 else Quaternion.IDENTITY
	for binding in _tracks:
		var running := _gait.rotation_track_interpolate(binding.x, moment)
		var pose := skeleton.get_bone_pose_rotation(binding.y)
		skeleton.set_bone_pose_rotation(binding.y, pose.slerp(running, blend))
	if _hips_bone >= 0 and _spine_bone >= 0:
		# Hand the spine whatever turn the stride added to the pelvis, so the
		# chest stays where the action put it.
		var stride_hips := skeleton.get_bone_pose_rotation(_hips_bone)
		var spine := skeleton.get_bone_pose_rotation(_spine_bone)
		skeleton.set_bone_pose_rotation(_spine_bone, (stride_hips.inverse() * action_hips * spine).normalized())
	if _hips_position.x >= 0:
		var height := _gait.position_track_interpolate(_hips_position.x, moment)
		var placed := skeleton.get_bone_pose_position(_hips_position.y)
		skeleton.set_bone_pose_position(_hips_position.y, placed.lerp(height, blend))


## Stride phase (0-1) the legs are showing, so locomotion can resume in step.
func phase() -> float:
	return _phase
