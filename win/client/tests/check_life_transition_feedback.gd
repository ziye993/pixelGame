extends SceneTree

const View = preload("res://presentation/temporary_view.gd")

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var view := View.new()
	root.add_child(view)
	view.build()
	view.set_process(false)
	var feedback := view.combat_feedback()
	var vignette := feedback._life_vignette as ColorRect
	var material := vignette.material as ShaderMaterial
	var aim := view._sight_camera().global_transform
	feedback.hurt(40)
	feedback.kick_weapon(5.5)
	feedback.present_life_transition(true)
	if not vignette.visible or vignette.mouse_filter != Control.MOUSE_FILTER_IGNORE:
		fail("The downed cue must be visible and ignore input.")
		return
	if material.get_shader_parameter("opacity") != 0.0 or feedback.hurt_alpha() != 0.0 or not feedback.screen_offset().is_zero_approx():
		fail("The downed cue must start softly and replace the previous hit impulses.")
		return
	feedback.advance(0.085)
	var peak: float = material.get_shader_parameter("opacity")
	feedback.present_life_transition(true)
	if peak < 0.35 or peak > 0.45 or material.get_shader_parameter("opacity") != peak:
		fail("The downed cue exceeded its opacity budget or restarted while active.")
		return
	feedback.advance(0.52)
	if vignette.visible:
		fail("The downed cue still covered deployment after its short fade.")
		return
	feedback.present_life_transition(false)
	feedback.advance(0.10)
	var return_peak: float = material.get_shader_parameter("opacity")
	if not vignette.visible or return_peak <= 0.0 or return_peak > 0.15 or not aim.is_equal_approx(view._sight_camera().global_transform):
		fail("The return cue affected the aim camera or exceeded its opacity budget.")
		return
	feedback.set_numbers_visible(false)
	feedback.present_life_transition(true)
	if vignette.visible:
		fail("A modal overlay did not cancel and suppress the life cue.")
		return
	feedback.set_numbers_visible(true)
	feedback.present_life_transition(false)
	feedback.advance(0.1)
	feedback.clear_combat_feedback()
	if vignette.visible:
		fail("The life cue survived world teardown.")
		return
	feedback.reduced_flashing = true
	feedback.hurt(55)
	if not is_equal_approx(feedback.hurt_alpha(), 0.35):
		fail("Reduced flashing changed the hurt cue by the wrong visual scale.")
		return
	feedback.present_life_transition(true)
	feedback.advance(0.085)
	if not is_equal_approx(float(material.get_shader_parameter("opacity")), peak * 0.45):
		fail("Reduced flashing changed the downed cue by the wrong visual scale.")
		return
	feedback.advance(0.52)
	if vignette.visible:
		fail("Reduced flashing changed the downed cue's duration.")
		return
	feedback.present_life_transition(false)
	feedback.advance(0.10)
	if not is_equal_approx(float(material.get_shader_parameter("opacity")), return_peak * 0.45):
		fail("Reduced flashing changed the return cue by the wrong visual scale.")
		return
	view.queue_free()
	await process_frame
	print("LIFE_TRANSITION_FEEDBACK_OK")
	quit()

func fail(message: String) -> void:
	push_error(message)
	quit(1)
