extends SceneTree

const Feedback := preload("res://presentation/activity_hit_feedback.gd")

func _init() -> void:
	var activity := {"phase": "buildUp", "shipX": 50, "shipY": 50, "buildHalfExtent": 10}
	if not Feedback.implies_protected_contact(activity, {"x": 74.5, "y": 50.5}, []):
		_fail("A visible target on the closed immunity edge must not show predicted damage")
		return
	if not Feedback.implies_protected_contact(activity, {"x": 80, "y": 50.5}, [20, 50.5, 80, 50.5]):
		_fail("A projectile crossing the immunity zone must not show predicted damage")
		return
	if not Feedback.implies_protected_contact(activity, {}, [20, 26.5, 30, 26.5]):
		_fail("A path tangent to the immunity boundary must suppress predicted damage")
		return
	if Feedback.implies_protected_contact(activity, {"x": 80, "y": 25}, [20, 25, 80, 25]):
		_fail("A contact outside the protected area must keep its feedback")
		return
	activity.phase = "freeForAll"
	if Feedback.implies_protected_contact(activity, {"x": 50.5, "y": 50.5}, []):
		_fail("Free-for-all must not add a speculative protection cue from old activity geometry")
		return
	print("ACTIVITY_HIT_FEEDBACK_CHECK_OK")
	quit()

func _fail(message: String) -> void:
	push_error(message)
	quit(1)
