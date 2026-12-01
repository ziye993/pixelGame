extends SceneTree

const View = preload("res://presentation/temporary_view.gd")


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var view := View.new()
	root.add_child(view)
	view.build()
	view.set_process(false)
	var ground := Vector3(20.5, 0.0, 21.5)
	view.show_map(40, 40, "0".repeat(40 * 40))
	view.set_first_person(true, true)
	view.first_person_yaw = 0.28
	view.frame_deployment(ground, Vector2.ZERO)
	if not is_equal_approx(view.first_person_yaw, 0.28):
		_fail("Deployment changed a clear existing heading")
		return
	view.show_map(40, 40, "0".repeat(40 * 23) + "1".repeat(40) + "0".repeat(40 * 16))
	var cover := view._visual_cover()
	for shoulder in [true, false]:
		if view.third_person_view != shoulder:
			view.toggle_follow_view()
		view.first_person_yaw = 0.0
		var before := view._deployment_clearance(ground, 0.0, View.DEPLOYMENT_PITCH, cover)
		view.frame_deployment(ground, Vector2.ZERO)
		var after := view._deployment_clearance(ground, view.first_person_yaw, view.first_person_pitch, cover)
		if after < before + 3.0 or not is_equal_approx(view.marker.rotation.y, view.first_person_yaw):
			_fail("Deployment must clear a near wall with a matching body heading in both view modes")
			return
		if not Vector2(view.marker.position.x, view.marker.position.z).is_equal_approx(Vector2(ground.x, ground.z)):
			_fail("Camera framing moved the authoritative ground anchor")
			return
	view.show_map(40, 40, "0".repeat(40 * 40))
	view.show_activity({"shipX": 20, "shipY": 24, "phase": "building"})
	view.toggle_follow_view()
	var lander_ground := Vector3(20.5, 0.0, 20.5)
	view.first_person_yaw = 0.0
	cover = view._visual_cover()
	var lander_before := view._deployment_clearance(lander_ground, 0.0, View.DEPLOYMENT_PITCH, cover)
	view.frame_deployment(lander_ground, Vector2(0.0, 12.0))
	var lander_after := view._deployment_clearance(lander_ground, view.first_person_yaw, view.first_person_pitch, cover)
	if lander_before >= View.DEPLOYMENT_CLEARANCE_SCORE or lander_after < View.DEPLOYMENT_CLEARANCE_SCORE:
		_fail("Actual lander model did not improve the blocked showcase heading: %f -> %f" % [lander_before, lander_after])
		return
	print("DEPLOYMENT_FRAMING_OK")
	quit()


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
