extends SceneTree
## Leader 03 (hero2) animation audit: measures every authored combat/* clip on the
## game's own mount (TemporaryView, hammer in hand) and renders filmstrips.
##   PIXELGAME_CHECK=res://tests/audit_leader03_animation.gd godot --path client --script res://tests/run_check.gd -- <outdir> [frames_per_clip]
## Writes <outdir>/metrics.json and <outdir>/<clip>_<n>.png (and transition strips).
## Read-only with respect to the game: nothing here changes assets or gameplay code.

const View = preload("res://presentation/temporary_view.gd")
const LEADER := 4
const RATE := 60.0
const PREFIX := "mixamorig_"
const FEET := ["LeftFoot", "RightFoot", "LeftToeBase", "RightToeBase"]
const TRANSITIONS := [
	# [from, to, blend seconds, time into `from` when switching]: blends the game uses
	["idle", "run", 0.12, 1.0], ["run", "idle", 0.25, 0.3], ["walk", "run", 0.12, 0.4],
	["run", "hammer_swing", 0.12, 0.3], ["hammer_swing", "run", 0.2, 0.75],
	["idle", "hammer_swing", 0.12, 1.0], ["hammer_swing", "hammer_swing", 0.0, 0.3],
	["jump", "fall", 0.1, 0.6], ["fall", "land", 0.12, 0.3], ["land", "idle", 0.25, 0.45],
	["rifle_ready", "reload", 0.12, 1.0], ["reload", "rifle_ready", 0.25, 1.6],
	["run", "strafe_left", 0.12, 0.3], ["strafe_left", "back_run", 0.12, 0.3],
]

var _out := ""
var _frames := 8
var _view: View
var _animator: AnimationPlayer
var _skeleton: Skeleton3D
var _camera: Camera3D

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_out = str(args[0]) if args.size() > 0 else ProjectSettings.globalize_path("res://../records/leader03/audit/godot")
	_frames = int(args[1]) if args.size() > 1 else 8
	DirAccess.make_dir_recursive_absolute(_out)
	call_deferred("_run")

func _run() -> void:
	root.size = Vector2i(560, 640)
	_stage()
	_view = View.new()
	root.add_child(_view)
	_view.build()
	_view.set_process(false)
	var gc := _view.get_node_or_null("TEMPORARY_CAMERA") as Camera3D
	if gc != null:
		gc.current = false
	_view.use_local_role(LEADER)
	_view.marker.show()
	_view.place(Vector3.ZERO)
	_view.marker.rotation.y = 0.0
	_view.set_local_weapon("hammer", false)
	if is_instance_valid(_view._weapon_swap):
		_view._finish_weapon_swap()
	if is_instance_valid(_view._held_weapon):
		_view._held_weapon.show()
	_view.set_process(false)
	_camera.current = true
	_animator = _view.marker.find_child("AnimationPlayer", true, false) as AnimationPlayer
	_skeleton = _view.marker.find_child("Skeleton3D", true, false) as Skeleton3D
	if _animator == null or _skeleton == null:
		printerr("AUDIT: leader rig missing"); quit(4); return
	await process_frame
	var report := {"model_scale": _view.marker.scale, "clips": {}, "transitions": []}
	var clips: Array = []
	for name in _animator.get_animation_list():
		if str(name).begins_with("combat/"):
			clips.append(str(name))
	clips.sort()
	var only := OS.get_environment("PIXELGAME_AUDIT_CLIPS")
	if not only.is_empty():
		clips = clips.filter(func(c): return ("," + only + ",").contains("," + str(c).trim_prefix("combat/") + ","))
	report["clip_names"] = clips
	report["raw_takes"] = Array(_animator.get_animation_list()).filter(func(n): return not str(n).begins_with("combat/")).map(func(n): return str(n))
	for clip in clips:
		report["clips"][clip] = _measure(clip)
		await _strip(clip)
	for tr in ([] if OS.get_environment("PIXELGAME_AUDIT_NO_TR") == "1" else TRANSITIONS):
		var res := await _transition(tr[0], tr[1], tr[2], tr[3])
		if not res.is_empty():
			report["transitions"].append(res)
	var f := FileAccess.open(_out.path_join("metrics.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(report, " "))
	f.close()
	print("AUDIT_ANIM_OK ", clips.size(), " clips")
	quit(0)

func _stage() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("#1c2030")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color("#8a90b0")
	e.ambient_light_energy = 0.6
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	root.add_child(env)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-40, 35, 0)
	key.light_energy = 1.2
	key.shadow_enabled = true
	root.add_child(key)
	var floor := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(12, 12)
	floor.mesh = plane
	var m := StandardMaterial3D.new()
	m.albedo_color = Color("#2a2f42")
	floor.material_override = m
	root.add_child(floor)
	# grid lines so foot sliding is visible in strips
	for i in range(-6, 7):
		for axis in 2:
			var line := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = Vector3(12, 0.002, 0.01) if axis == 0 else Vector3(0.01, 0.002, 12)
			line.mesh = box
			line.position = Vector3(0, 0.001, i * 0.5) if axis == 0 else Vector3(i * 0.5, 0.001, 0)
			var lm := StandardMaterial3D.new()
			lm.albedo_color = Color("#3d4560")
			line.material_override = lm
			root.add_child(line)
	_camera = Camera3D.new()
	_camera.fov = 34
	root.add_child(_camera)
	var cams := {"back": Vector3(2.3, 1.7, -3.2), "front": Vector3(2.2, 1.5, 3.3), "side": Vector3(3.8, 1.2, 0.2), "front_close": Vector3(1.1, 1.3, 1.6)}
	var which := OS.get_environment("PIXELGAME_AUDIT_CAM")
	_camera.look_at_from_position(cams.get(which, cams["back"]), Vector3(0, 0.85 if which != "front_close" else 1.0, 0))

func _pose_at(clip: String, t: float) -> void:
	_animator.play(StringName(clip))
	_animator.seek(t, true)

func _bone_quats() -> Array:
	var q: Array = []
	for i in _skeleton.get_bone_count():
		q.append(_skeleton.get_bone_global_pose(i).basis.get_rotation_quaternion())
	return q

func _bone_world(name: String) -> Vector3:
	var i := _skeleton.find_bone(PREFIX + name)
	return (_skeleton.global_transform * _skeleton.get_bone_global_pose(i)).origin if i >= 0 else Vector3.ZERO

func _measure(clip: String) -> Dictionary:
	var anim := _animator.get_animation(StringName(clip))
	var length := anim.length
	var n := maxi(2, int(ceil(length * RATE)))
	var prev: Array = []
	var prev_vel: Array = []
	var max_vel := {}
	var max_acc := {"v": 0.0}
	var feet := {}
	for fb in FEET:
		feet[fb] = []
	var hips_y: Array = []
	var first: Array = []
	var last: Array = []
	var hand_r: Array = []
	for k in n + 1:
		var t := minf(length, length * k / n)
		_pose_at(clip, t)
		var q := _bone_quats()
		if k == 0: first = q
		if k == n: last = q
		if not prev.is_empty():
			var vel: Array = []
			for i in q.size():
				var ang := rad_to_deg((prev[i] as Quaternion).angle_to(q[i])) * RATE * n / (length * RATE)
				vel.append(ang)
				var bn := _skeleton.get_bone_name(i)
				if ang > float(max_vel.get(bn, [0.0, 0.0])[0]):
					max_vel[bn] = [ang, t]
				if not prev_vel.is_empty():
					var acc := absf(ang - float(prev_vel[i]))
					if acc > float(max_acc["v"]):
						max_acc = {"v": acc, "bone": bn, "t": t}
			prev_vel = vel
		prev = q
		for fb in FEET:
			feet[fb].append(_bone_world(fb))
		hips_y.append(_bone_world("Hips").y)
		hand_r.append(_bone_world("RightHand"))
	# loop seam
	var seam := 0.0
	var seam_bone := ""
	for i in first.size():
		var a := rad_to_deg((first[i] as Quaternion).angle_to(last[i]))
		if a > seam:
			seam = a; seam_bone = _skeleton.get_bone_name(i)
	# feet: contact when within 3 cm of that foot's lowest point
	var foot_rep := {}
	var dt := length / n
	for fb in FEET:
		var pts: Array = feet[fb]
		var lo := INF
		for p in pts: lo = minf(lo, (p as Vector3).y)
		var vz: Array = []
		var lateral := 0.0
		for k in range(1, pts.size()):
			if (pts[k] as Vector3).y < lo + 0.03 and (pts[k - 1] as Vector3).y < lo + 0.03:
				var d: Vector3 = (pts[k] - pts[k - 1]) / dt
				vz.append(d.z)
				lateral = maxf(lateral, absf(d.x))
		var mean := 0.0
		for v in vz: mean += v
		mean = mean / maxf(vz.size(), 1)
		var sd := 0.0
		for v in vz: sd += (v - mean) * (v - mean)
		sd = sqrt(sd / maxf(vz.size(), 1))
		foot_rep[fb] = {"min_y": snappedf(lo, 0.001), "contact_share": snappedf(float(vz.size()) / maxf(pts.size() - 1, 1), 0.01),
			"contact_vz_mean": snappedf(mean, 0.01), "contact_vz_sd": snappedf(sd, 0.01), "contact_vx_max": snappedf(lateral, 0.01)}
	var top: Array = []
	for bn in max_vel:
		top.append([bn, snappedf(float(max_vel[bn][0]), 1), snappedf(float(max_vel[bn][1]), 0.01)])
	top.sort_custom(func(a, b): return a[1] > b[1])
	var hy_min := 1e9; var hy_max := -1e9
	for h in hips_y: hy_min = minf(hy_min, h); hy_max = maxf(hy_max, h)
	return {"length": snappedf(length, 0.001), "loop_mode": anim.loop_mode, "tracks": anim.get_track_count(),
		"seam_deg": snappedf(seam, 0.1), "seam_bone": seam_bone, "max_ang_vel_deg_s": top.slice(0, 6),
		"max_ang_accel_step": {"deg_s_change": snappedf(float(max_acc["v"]), 1), "bone": max_acc.get("bone", ""), "t": snappedf(float(max_acc.get("t", 0)), 0.01)},
		"feet": foot_rep, "hips_y": [snappedf(hy_min, 0.001), snappedf(hy_max, 0.001)]}

func _capture(path: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)

func _strip(clip: String) -> void:
	var anim := _animator.get_animation(StringName(clip))
	var safe := clip.replace("/", "_")
	for k in _frames:
		var t := anim.length * k / maxf(_frames - 1, 1)
		_pose_at(clip, t)
		await process_frame
		_pose_at(clip, t)
		await _capture(_out.path_join("%s_%02d.png" % [safe, k]))

func _transition(a: String, b: String, blend: float, at: float) -> Dictionary:
	var ca := "combat/" + a
	var cb := "combat/" + b
	if not _animator.has_animation(StringName(ca)) or not _animator.has_animation(StringName(cb)):
		return {}
	_animator.play(StringName(ca), 0.0)
	_animator.seek(minf(at, _animator.get_animation(StringName(ca)).length), true)
	_animator.speed_scale = 1.0
	# Advance only through advance(): captures below await real frames, which would otherwise
	# move the animation by the wall-clock delta and fake a spike right after every capture.
	var mode := _animator.callback_mode_process
	_animator.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var prev := _bone_quats()
	var prev_local := _local_quats()
	var lpeak := 0.0; var lpeak_bone := ""; var lpeak_t := 0.0; var lseries: Array = []
	var series: Array = []
	var peak := 0.0; var peak_bone := ""; var peak_t := 0.0
	var steps := int((blend + 0.4) * RATE) + 12
	var shots := 0
	var safe := "tr_%s__%s" % [a, b]
	for k in steps:
		if k == 6:
			if a == b:
				_animator.seek(0.0, true)
			else:
				_animator.play(StringName(cb), blend)
		_animator.advance(1.0 / RATE)
		var q := _bone_quats()
		var frame_peak := 0.0; var fb := ""
		for i in q.size():
			var v := rad_to_deg((prev[i] as Quaternion).angle_to(q[i])) * RATE
			if v > frame_peak:
				frame_peak = v; fb = _skeleton.get_bone_name(i)
		series.append(snappedf(frame_peak, 1))
		var ql := _local_quats()
		var lp := 0.0; var lb := ""
		for i in ql.size():
			if _is_extremity(i): continue
			var lv := rad_to_deg((prev_local[i] as Quaternion).angle_to(ql[i])) * RATE
			if lv > lp:
				lp = lv; lb = _skeleton.get_bone_name(i)
		lseries.append(snappedf(lp, 1))
		if k >= 6 and lp > lpeak:
			lpeak = lp; lpeak_bone = lb; lpeak_t = (k - 6) / RATE
		prev_local = ql
		if k >= 6 and frame_peak > peak:
			peak = frame_peak; peak_bone = fb; peak_t = (k - 6) / RATE
		prev = q
		if k >= 4 and (k - 4) % 4 == 0 and shots < 8:
			await process_frame
			await _capture(_out.path_join("%s_%02d.png" % [safe, shots]))
			shots += 1
	# baseline: steady peak in the 6 frames before the switch
	_animator.callback_mode_process = mode
	var before := 0.0
	for k in range(1, 6): before = maxf(before, float(series[k]))
	var lbefore := 0.0
	for k in range(1, 6): lbefore = maxf(lbefore, float(lseries[k]))
	# steady local peak of the target clip on its own, for comparison
	return {"from": a, "to": b, "blend": blend, "peak_deg_s_after_switch": snappedf(peak, 1), "peak_bone": peak_bone,
		"peak_t": snappedf(peak_t, 0.001), "steady_peak_before": before, "series_deg_s": series,
		"local_peak_after_switch": snappedf(lpeak, 1), "local_peak_bone": lpeak_bone, "local_peak_t": snappedf(lpeak_t, 0.001),
		"local_steady_before": lbefore, "local_series_deg_s": lseries}

func _local_quats() -> Array:
	var q: Array = []
	for i in _skeleton.get_bone_count():
		q.append(_skeleton.get_bone_pose_rotation(i))
	return q

func _is_extremity(i: int) -> bool:
	var n := _skeleton.get_bone_name(i)
	return n.contains("Hand") and n != PREFIX + "LeftHand" and n != PREFIX + "RightHand" or n.contains("Toe") or n.contains("HeadTop") or not n.begins_with(PREFIX)
