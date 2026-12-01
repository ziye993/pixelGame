extends SkeletonModifier3D

const BLEND_TIME := 0.108
const LEG_BONES := [
	"mixamorig_LeftUpLeg", "mixamorig_LeftLeg", "mixamorig_LeftFoot", "mixamorig_LeftToeBase",
	"mixamorig_RightUpLeg", "mixamorig_RightLeg", "mixamorig_RightFoot", "mixamorig_RightToeBase",
]

var _gait: Animation
var _tracks: Array[Vector2i] = []
var _phase := 0.0
var _weight := 0.0
var _moving := false
var _covering := false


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
	active = not _tracks.is_empty()


func finish() -> void:
	_covering = false


func cancel() -> void:
	_covering = false
	_moving = false
	_weight = 0.0
	_gait = null
	_tracks.clear()
	active = false


func _process_modification_with_delta(delta: float) -> void:
	if _gait == null or _tracks.is_empty():
		return
	var target := 1.0 if _covering and _moving else 0.0
	_weight = move_toward(_weight, target, delta / BLEND_TIME)
	if _moving:
		_phase = fposmod(_phase + delta / maxf(_gait.length, 0.001), 1.0)
	if _weight <= 0.0:
		if not _covering:
			cancel()
		return
	var skeleton := get_skeleton()
	var moment := _phase * _gait.length
	var blend := smoothstep(0.0, 1.0, _weight)
	for binding in _tracks:
		var running := _gait.rotation_track_interpolate(binding.x, moment)
		var pose := skeleton.get_bone_pose_rotation(binding.y)
		skeleton.set_bone_pose_rotation(binding.y, pose.slerp(running, blend))
