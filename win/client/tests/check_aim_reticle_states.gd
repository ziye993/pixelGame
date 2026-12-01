extends SceneTree

const View = preload("res://presentation/temporary_view.gd")
const Reticle = preload("res://ui/aim_reticle.gd")

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(960, 540)
	root.add_child(viewport)
	var view := View.new()
	viewport.add_child(view)
	view.build()
	view.set_process(false)
	view.set_first_person(true, true)
	view.place(Vector3(8.5, 0, 8.5))
	var reticle := Reticle.new()
	reticle.player_view = view
	viewport.add_child(reticle)
	reticle.set_process(false)
	if reticle._aim_is_visible(true) or not is_equal_approx(reticle._aim_zoom(), 0.82):
		fail("The reticle enabled itself outside battle or did not respect the small-display minimum.")
		return
	var sight := view._sight_camera().global_transform
	var expected := view.reticle_position(reticle.size * 0.5)
	for mode: StringName in [&"firearm", &"melee", &"interact", &"support", &"mounted"]:
		reticle.set_aim_state(true, mode)
		if not reticle._aim_is_visible(true) or reticle._aim_is_visible(false) or not reticle._aim_point().is_equal_approx(expected):
			fail("A gameplay mode changed the sight projection or appeared without mouse capture.")
			return
	var initial_yaw := view.first_person_yaw
	view.look_first_person(Vector2(32, 0))
	var default_turn := view.first_person_yaw - initial_yaw
	view.set_mouse_sensitivity(0.5)
	var slower_yaw := view.first_person_yaw
	view.look_first_person(Vector2(32, 0))
	if not is_equal_approx(default_turn, -32.0 * view.MOUSE_LOOK_RADIANS_PER_PIXEL) or not is_equal_approx(view.first_person_yaw - slower_yaw, default_turn * 0.5):
		fail("Sensitivity should scale aim without altering the original 100% gain.")
		return
	sight = view._sight_camera().global_transform
	view.set_free_look(true)
	view.set_mouse_sensitivity(2.0)
	view.look_first_person(Vector2(32, 0))
	if not is_equal_approx(view._orbit_angles.x, default_turn * 2.0):
		fail("Free look did not use the same sensitivity setting as the aiming camera.")
		return
	if reticle._aim_is_visible(true) or not sight.is_equal_approx(view._sight_camera().global_transform):
		fail("Free look must hide the glyph and leave the gameplay sight fixed.")
		return
	view.set_free_look(false)
	reticle.set_aim_state(false)
	if reticle._aim_is_visible(true):
		fail("Disabling the gameplay reticle did not suppress it during UI or deployment.")
		return
	viewport.size = Vector2i(2560, 1440)
	await process_frame
	if reticle._aim_zoom() <= 1.3 or reticle._aim_zoom() > 1.42:
		fail("The high-resolution reticle glyph did not scale within its visual budget.")
		return
	viewport.queue_free()
	await process_frame
	print("AIM_RETICLE_STATES_OK")
	quit()

func fail(message: String) -> void:
	push_error(message)
	quit(1)
