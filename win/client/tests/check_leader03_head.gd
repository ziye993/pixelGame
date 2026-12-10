extends SceneTree
## Check (Leader 03): after every skeleton modifier, in the body's frame,
## - the head looks along the aim (pitch ~0 with a level aim) standing, walking and running;
## - a jump only nods the head slightly down (presentation/head_aim.gd JUMP_TILT);
## - a slow walk keeps the upper body upright (no backward lean);
## - at the walk playback rate the planted foot keeps pace with the 1.5 m/s walk mover
##   (temporary_view.gd WALK_CLIP_SPEED), so the feet do not slide.
##   PIXELGAME_CHECK=res://tests/check_leader03_head.gd godot --path client --script res://tests/run_check.gd
## Measurement method: tests/probe_leader03_gait.gd.

const View = preload("res://presentation/temporary_view.gd")

var _sk: Skeleton3D
var _view: View
var _samples: Array = []
var _head := -1
var _hips := -1
var _neck := -1
var _feet: Array[int] = []
var _head_rest := Basis.IDENTITY
var _failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _on_updated() -> void:
	var to_body := _view.marker.global_transform.orthonormalized().affine_inverse()
	var g := func(bone: int) -> Transform3D:
		return to_body * (_sk.global_transform * _sk.get_bone_global_pose(bone))
	var head: Transform3D = g.call(_head)
	var face: Vector3 = (head.basis.orthonormalized() * _head_rest.inverse()) * Vector3.BACK
	var spine: Vector3 = (g.call(_neck) as Transform3D).origin - (g.call(_hips) as Transform3D).origin
	var foot_a: Vector3 = (g.call(_feet[0]) as Transform3D).origin
	var foot_b: Vector3 = (g.call(_feet[1]) as Transform3D).origin
	_samples.append({
		"t": Time.get_ticks_usec() / 1e6,
		"pitch": rad_to_deg(asin(clampf(face.normalized().y, -1, 1))),
		"lean": rad_to_deg(atan2(spine.z, spine.y)),
		"planted": foot_a if foot_a.y < foot_b.y else foot_b,
		"which": 0 if foot_a.y < foot_b.y else 1,
	})

func _stats() -> Dictionary:
	var pitch_sum := 0.0
	var pitch_min := INF
	var pitch_max := -INF
	var lean_sum := 0.0
	var speeds: Array[float] = []
	for i in _samples.size():
		pitch_sum += _samples[i].pitch
		pitch_min = minf(pitch_min, _samples[i].pitch)
		pitch_max = maxf(pitch_max, _samples[i].pitch)
		lean_sum += _samples[i].lean
		if i > 0 and _samples[i].which == _samples[i - 1].which:
			var dt: float = _samples[i].t - _samples[i - 1].t
			if dt > 0.0:
				speeds.append(-((_samples[i].planted as Vector3).z - (_samples[i - 1].planted as Vector3).z) / dt)
	speeds.sort()
	var n := maxf(_samples.size(), 1)
	return {"pitch": pitch_sum / n, "pitch_min": pitch_min, "pitch_max": pitch_max, "lean": lean_sum / n,
		"stride": speeds[speeds.size() / 2] if speeds.size() > 0 else 0.0}

func _expect(ok: bool, message: String) -> void:
	if not ok:
		_failures += 1
		push_error(message)
		print("FAIL ", message)

func _run() -> void:
	_view = View.new()
	root.add_child(_view)
	_view.build()
	_view.use_local_role(View.CharacterArt.SKINS.find("hero2"))
	_view.set_first_person(true, true, false)
	_view.set_local_weapon("rifle", false)
	_view._finish_weapon_swap()
	_view.first_person_pitch = 0.0
	_sk = _view._find_skeleton(_view.marker)
	_head = _view._head_bone(_sk)
	_hips = _sk.find_bone("mixamorig_Hips")
	_neck = _sk.find_bone("mixamorig_Neck")
	_feet = [_sk.find_bone("mixamorig_LeftFoot"), _sk.find_bone("mixamorig_RightFoot")]
	_head_rest = (_view.marker.global_transform.orthonormalized().affine_inverse() * _sk.global_transform * _sk.get_bone_global_rest(_head)).basis.orthonormalized()
	_sk.skeleton_updated.connect(_on_updated)
	for state in ["idle", "walk", "run", "jump"]:
		var pace := _view.local_walk_pace() if state == "walk" else 1.0
		_view.set_local_player_motion(Vector2(0, 1) if state in ["walk", "run"] else Vector2.ZERO, state == "run", pace)
		if state == "jump":
			_view.play_local_pose("jump")
		else:
			for f in 60:
				await process_frame
		_samples.clear()
		for f in (40 if state == "jump" else 150):
			await process_frame
		var s := _stats()
		print("LEADER03_HEAD %-5s pitch %.1f [%.1f, %.1f] lean %.1f stride %.2f" % [state, s.pitch, s.pitch_min, s.pitch_max, s.lean, s.stride])
		if state == "jump":
			_expect(s.pitch_min > -12.0 and s.pitch_min < 0.0, "A jump should only tilt the head slightly down (min %.1f deg)." % s.pitch_min)
			_view.play_local_pose("land")
			for f in 40:
				await process_frame
		else:
			_expect(absf(s.pitch_min) < 3.0 and absf(s.pitch_max) < 3.0, "The head should hold the aim pitch while %s (%.1f..%.1f deg)." % [state, s.pitch_min, s.pitch_max])
		if state == "walk":
			_expect(s.lean > -3.0, "A slow walk must not lean the upper body back (%.1f deg)." % s.lean)
			_expect(absf(s.stride - View.GAIT_WALK_SPEED) < 0.15, "Walk feet should keep pace with the %.1f m/s mover (%.2f m/s)." % [View.GAIT_WALK_SPEED, s.stride])
	_sk.skeleton_updated.disconnect(_on_updated)
	if _failures == 0:
		print("LEADER03_HEAD_OK")
	quit(0 if _failures == 0 else 1)
