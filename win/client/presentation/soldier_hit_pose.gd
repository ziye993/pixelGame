extends SkeletonModifier3D

var clip: Animation
var tracks := {}
var elapsed := 0.0
const DURATION := .32

func start(source: Animation) -> void:
	if clip == null:
		clip = source
		var skeleton := get_skeleton()
		for track in clip.get_track_count():
			var bone := str(clip.track_get_path(track).get_concatenated_subnames())
			if bone in ["mixamorig_Spine1","mixamorig_Spine2","mixamorig_Neck","mixamorig_Head"] and clip.track_get_type(track) == Animation.TYPE_ROTATION_3D:
				tracks[track] = skeleton.find_bone(bone)
	elapsed = 0
	active = true

func _process_modification_with_delta(delta: float) -> void:
	elapsed += delta
	if elapsed >= DURATION or clip == null:
		active = false
		return
	var sk := get_skeleton()
	for track: int in tracks:
		var bone: int = tracks[track]
		var rest := clip.rotation_track_interpolate(track,0)
		var change := rest.inverse() * clip.rotation_track_interpolate(track,elapsed/DURATION*clip.length)
		sk.set_bone_pose_rotation(bone,sk.get_bone_pose_rotation(bone)*change)
