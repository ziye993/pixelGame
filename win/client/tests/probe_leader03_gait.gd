extends SceneTree
## Probe (Leader 03): per state, after every modifier has run, in the body's frame:
## - head_pitch: where the head's face points, degrees above the body's level forward (aim
##   pitch is level here), mean and peak-to-peak;
## - lean: the hips->neck line tilted forward of vertical, degrees (negative = leaning back);
## - stride_speed: the ground speed the legs imply, from the planted (lower) foot's backward
##   speed relative to the body (m/s). The mover's speed is 2.5 running, 1.5 walking.
##   PIXELGAME_CHECK=res://tests/probe_leader03_gait.gd godot --path client --script res://tests/run_check.gd
## Env PIXELGAME_GAIT_WEAPONS (default rifle,hammer). Measurement only.

const View = preload("res://presentation/temporary_view.gd")

var _sk: Skeleton3D
var _view: View
var _samples: Array = []
var _head := -1
var _hips := -1
var _neck := -1
var _feet: Array[int] = []
var _head_rest := Basis.IDENTITY

func _initialize() -> void:
	call_deferred("_run")

func _on_updated() -> void:
	var body := _view.marker.global_transform.orthonormalized()
	var to_body := body.affine_inverse()
	var g := func(bone: int) -> Transform3D:
		return to_body * (_sk.global_transform * _sk.get_bone_global_pose(bone))
	var head: Transform3D = g.call(_head)
	# Face direction: the rest head looks along body +Z; carry that through the head's turn.
	var face: Vector3 = (head.basis.orthonormalized() * _head_rest.inverse()) * Vector3.BACK
	var hips: Transform3D = g.call(_hips)
	var neck: Transform3D = g.call(_neck)
	var spine := neck.origin - hips.origin
	var foot_a: Vector3 = (g.call(_feet[0]) as Transform3D).origin
	var foot_b: Vector3 = (g.call(_feet[1]) as Transform3D).origin
	_samples.append({
		"t": Time.get_ticks_usec() / 1e6,
		"pitch": rad_to_deg(asin(clampf(face.normalized().y, -1, 1))),
		"lean": rad_to_deg(atan2(spine.z, spine.y)),
		"planted": foot_a if foot_a.y < foot_b.y else foot_b,
		"which": 0 if foot_a.y < foot_b.y else 1,
	})

func _report(tag: String) -> void:
	var pitches := PackedFloat32Array()
	var leans := PackedFloat32Array()
	var speeds := PackedFloat32Array()
	for i in _samples.size():
		pitches.append(_samples[i].pitch)
		leans.append(_samples[i].lean)
		if i > 0 and _samples[i].which == _samples[i - 1].which:
			var dt: float = _samples[i].t - _samples[i - 1].t
			if dt > 0.0:
				speeds.append(-((_samples[i].planted as Vector3).z - (_samples[i - 1].planted as Vector3).z) / dt)
	speeds.sort()
	var stride := speeds[speeds.size() / 2] if speeds.size() > 0 else 0.0
	print("GAIT %-22s head_pitch mean %6.1f p2p %5.1f min %6.1f | lean mean %6.1f min %6.1f max %6.1f | stride_speed(median) %.2f" % [
		tag, _mean(pitches), _max(pitches) - _min(pitches), _min(pitches), _mean(leans), _min(leans), _max(leans), stride])

func _mean(a: PackedFloat32Array) -> float:
	var s := 0.0
	for v in a: s += v
	return s / maxf(a.size(), 1)
func _min(a: PackedFloat32Array) -> float:
	var m := INF
	for v in a: m = minf(m, v)
	return m
func _max(a: PackedFloat32Array) -> float:
	var m := -INF
	for v in a: m = maxf(m, v)
	return m

func _run() -> void:
	_view = View.new()
	root.add_child(_view)
	_view.build()
	_view.use_local_role(View.CharacterArt.SKINS.find("hero2"))
	var weapons := (OS.get_environment("PIXELGAME_GAIT_WEAPONS") if not OS.get_environment("PIXELGAME_GAIT_WEAPONS").is_empty() else "rifle,hammer").split(",")
	for weapon in weapons:
		for mode in ["shoulder", "eye"]:
			_view.set_first_person(false)
			_view.set_first_person(true, true, false)
			_view.set_local_weapon(weapon, false)
			_view._finish_weapon_swap()
			if mode == "eye":
				_view.toggle_follow_view()
			_view.first_person_pitch = 0.0
			_sk = _view._find_skeleton(_view.marker)
			_head = _view._head_bone(_sk)
			_hips = _sk.find_bone("mixamorig_Hips")
			_neck = _sk.find_bone("mixamorig_Neck")
			_feet = [_sk.find_bone("mixamorig_LeftFoot"), _sk.find_bone("mixamorig_RightFoot")]
			_head_rest = (_view.marker.global_transform.orthonormalized().affine_inverse() * _sk.global_transform * _sk.get_bone_global_rest(_head)).basis.orthonormalized()
			if not _sk.skeleton_updated.is_connected(_on_updated):
				_sk.skeleton_updated.connect(_on_updated)
			for state in ["idle", "walk", "run", "jump"]:
				_view.set_local_player_motion(Vector2(0, 1) if state in ["walk", "run"] else Vector2.ZERO, state == "run", _view.local_walk_pace() if state == "walk" else 1.0)
				if state == "jump":
					_view.play_local_pose("jump")
				else:
					for f in 60:
						await process_frame
				_samples.clear()
				for f in (40 if state == "jump" else 150):
					await process_frame
				_report("%s %s %s" % [weapon, mode, state])
				if state == "jump":
					_view.play_local_pose("land")
					for f in 40:
						await process_frame
			_view.set_local_player_motion(Vector2.ZERO)
			_sk.skeleton_updated.disconnect(_on_updated)
	quit(0)
