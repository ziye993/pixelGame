extends SceneTree
## The shoulder camera returns to its offset over 0.5 s, fast then slow, and a wall push is immediate.
##   PIXELGAME_CHECK=res://tests/check_follow_recover.gd godot --headless --path client --script res://tests/run_check.gd

const View = preload("res://presentation/temporary_view.gd")

func _initialize() -> void:
	call_deferred("_run")

func _fail(msg: String) -> void:
	push_error(msg)
	quit(1)

func _run() -> void:
	var view := View.new()
	root.add_child(view)
	view.build()
	view.set_first_person(false)
	var natural: Vector3 = View.FOLLOW_CAMERA_OFFSET
	var pulled := natural * 0.25
	view._follow_shown = natural
	view._follow_recovering = false
	view._follow_ease_frame = -1
	await process_frame
	var snapped: Vector3 = view._ease_follow_offset(pulled, natural)
	if snapped.distance_to(pulled) > 0.02:
		_fail("camera push did not happen on this frame (%.3f m off)" % snapped.distance_to(pulled))
		return
	view._follow_shown = pulled
	view._follow_recovering = false
	view._follow_ease_frame = -1
	var gap := pulled.distance_to(natural)
	var at15 := -1.0
	var at35 := -1.0
	var at50 := -1.0
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < 900:
		await process_frame
		var shown: Vector3 = view._ease_follow_offset(natural, natural)
		var t := float(Time.get_ticks_msec() - start) / 1000.0
		var progress := 1.0 - shown.distance_to(natural) / gap
		if at15 < 0.0 and t >= 0.15:
			at15 = progress
		if at35 < 0.0 and t >= 0.35:
			at35 = progress
		if at50 < 0.0 and t >= 0.50:
			at50 = progress
		if t >= 0.62:
			break
	var done: Vector3 = view._follow_shown
	print("FOLLOW_RECOVER at15 %.3f at35 %.3f at50 %.3f done %.3f" % [at15, at35, at50, done.distance_to(natural)])
	if at15 < 0.0 or at35 < 0.0 or at50 < 0.0:
		_fail("recover samples were not taken")
		return
	if at15 < 0.45:
		_fail("recover is not fast at the start (%.2f of the gap by 0.15 s)" % at15)
		return
	if at50 - at35 > at15 * 0.6:
		_fail("recover does not slow down (0.15 s moved %.2f, the late 0.15 s moved %.2f)" % [at15, at50 - at35])
		return
	if done.distance_to(natural) > 0.05:
		_fail("camera did not finish the 0.5 s return (%.3f m left)" % done.distance_to(natural))
		return
	print("FOLLOW_RECOVER_OK")
	quit(0)
