extends SceneTree

const View = preload("res://presentation/temporary_view.gd")
const HitFeel = preload("res://presentation/hit_feel.gd")
const KNIFE := "knife"
const HAMMER := "activity_engineer_hammer"

var _points := PackedVector3Array()


class AudioClock extends TemporaryAudio:
	var clock := 1000

	func _clock_ms() -> int:
		return clock


func _initialize() -> void:
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
	run.call_deferred()


func run() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1440, 810)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var view := View.new()
	viewport.add_child(view)
	view.build()
	view.set_process(false)
	view.set_first_person(true)
	var feel := view.combat_feedback() as HitFeel
	var audio := AudioClock.new()
	root.add_child(audio)
	audio.build()
	feel.melee_swing.connect(audio.play_melee_motion)
	await process_frame
	var ok := _check_trails(view, feel, audio)
	if ok:
		await process_frame
		ok = _check_contacts(view, feel, audio)
	var args := OS.get_cmdline_user_args()
	if ok and not args.is_empty():
		ok = await _render(view, feel, audio, viewport, args[0])
	await create_timer(0.34).timeout
	audio.stop_all()
	await process_frame
	audio.queue_free()
	viewport.queue_free()
	await process_frame
	if ok:
		print("MELEE_PRESENTATION_OK")
	quit(0 if ok else 1)


func _check_trails(view: TemporaryView, feel: HitFeel, audio: AudioClock) -> bool:
	var motion := _motion(view)
	feel.track_melee(KNIFE, motion, _read_mock_points)
	_set_mock_points(Vector3(8.8, 1.3, 6.6))
	motion.custom_step(0.05)
	feel.advance(0.05, false)
	if feel._melee_trail.visible or audio._melee_motion_plays != 0 or audio._combat_plays != 0:
		return _fail("Knife windup produced a trace, contact, or early whoosh.")
	motion.custom_step(0.03)
	feel.advance(0.03, false)
	_set_mock_points(Vector3(9.25, 1.28, 6.6))
	motion.custom_step(0.028)
	feel.advance(0.028, false)
	if not feel._melee_trail.visible or audio._melee_motion_plays != 1 or audio._combat_plays != 0 or not feel._sparks.is_empty() or feel.hit_mark_alpha() > 0.0:
		return _fail("A valid knife sweep lost its air cue/trail or looked like an impact.")
	var sample := feel._melee_trail._samples[-1] as Dictionary
	if not is_equal_approx((sample.edge as Vector3).distance_to(sample.inside), 0.035):
		return _fail("Knife edge samples did not produce the specified narrow width.")
	feel.set_numbers_visible(false)
	if feel._melee_trail.visible or not feel._melee_trail._samples.is_empty():
		return _fail("Opening a modal left a melee trace in view.")
	feel.set_numbers_visible(true)
	motion.kill()

	feel.reduced_flashing = true
	audio.clock += 400
	motion = _motion(view)
	feel.track_melee(HAMMER, motion, _read_mock_points)
	_set_mock_points(Vector3(9.4, 1.8, 6.6))
	motion.custom_step(0.23)
	feel.advance(0.23, false)
	if audio._melee_motion_plays != 1:
		return _fail("Hammer windup used the faster knife cue timing.")
	motion.custom_step(0.027)
	feel.advance(0.027, false)
	_set_mock_points(Vector3(9.4, 1.18, 6.7))
	motion.custom_step(0.067)
	feel.advance(0.067, false)
	if not feel._melee_trail.visible or audio._melee_motion_plays != 2 or audio._combat_plays != 0:
		return _fail("Hammer sweep did not stay distinct from actual contact.")
	var colors: PackedColorArray = feel._melee_trail.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	if colors.is_empty() or colors[0].r <= colors[0].b or colors[2].a > 0.18 or colors[2].a < 0.15:
		return _fail("Hammer trace color or the reduced-flashing amplitude drifted.")
	_set_mock_points(Vector3(30.0, 1.2, 6.7))
	motion.custom_step(0.01)
	feel.advance(0.01, false)
	if feel._melee_trail.visible:
		return _fail("A pose discontinuity was connected by an impossible world-space trace.")
	motion.kill()
	feel.clear_combat_feedback()
	feel.reduced_flashing = false
	return true


func _check_contacts(view: TemporaryView, feel: HitFeel, audio: AudioClock) -> bool:
	view.show_map(20, 20, "0".repeat(400))
	view.show_actors({"victim": Vector3(9.8, 0, 7.5)}, Vector3(9.6, 0, 4.1), 100)
	_camera(view, Vector3(9.5, 1.65, 4.15), Vector3(9.5, 1.15, 7.5))
	var actor := view.visual_for_actor("victim")
	var position := Vector3(9.5, 1.22, 7.12)
	var detail := {"point": position, "normal": Vector3.FORWARD, "material": "actor"}
	if not feel.present_melee_contact(KNIFE, view, detail, actor):
		return _fail("A visible body contact was suppressed.")
	audio.clock += 130
	audio.play_melee_contact(KNIFE, "actor")
	var spark: Dictionary = feel._sparks[0]
	var model := spark.node as Node3D
	if spark.anchor != actor or not model.global_position.is_equal_approx(position + Vector3.FORWARD * HitFeel.SURFACE_CONTACT_OFFSET) or _chip_count(model) != 6:
		return _fail("Knife actor feedback failed its confirmed geometry anchor.")
	if not _plays(audio._feedback_voices, audio._combat_sound("blade_actor")) or not feel._numbers.is_empty() or feel.hit_mark_alpha() > 0.0 or not feel.screen_offset().is_zero_approx():
		return _fail("Predicted knife contact emitted a hit confirmation or the wrong sound.")
	view.show_actors({}, Vector3(9.6, 0, 4.1), 101)
	if model.visible or not feel._sparks.is_empty() or feel.present_melee_contact(KNIFE, view, detail, actor):
		return _fail("An actor left its contact visible after AOI removal.")

	view._show_activity_box("structure-7", Vector3(9.65, 0.55, 7.1), Vector3(0.6, 1.1, 0.3), Color("#41506a"))
	var body := view.visual_for_actor("structure-7")
	var contact := {"point": Vector3(9.62, 0.75, 6.95), "normal": Vector3.FORWARD, "material": "metal"}
	if not feel.present_melee_contact(HAMMER, view, contact, body):
		return _fail("Visible hammer impact did not produce the physical contact burst.")
	audio.clock += 130
	audio.play_melee_contact(HAMMER, "metal")
	var hammer: Dictionary = feel._sparks[0]
	if _chip_count(hammer.node) != 6 or hammer.surface_color.r <= hammer.surface_color.b or not _plays(audio._feedback_voices, audio._combat_sound("hammer_contact")) or _plays(audio._feedback_voices, audio._combat_sound("construction_ready")):
		return _fail("A hammer contact resembled the construction completion state.")
	if not feel.present_construction_ready(view, Vector3(9.62, 1.14, 7.1), body):
		return _fail("A visible completed structure did not get its own result pulse.")
	var confirmation: Dictionary = feel._sparks[-1]
	if confirmation.material != "construction" or _chip_count(confirmation.node) != 4 or confirmation.surface_color.r >= confirmation.surface_color.g:
		return _fail("Completion reused the physical impact palette or shape.")
	view.show_activity({})
	if not feel._sparks.is_empty():
		return _fail("Removing a structure did not reclaim both local pulses.")
	feel.clear_combat_feedback()
	return true


func _motion(view: TemporaryView) -> Tween:
	var motion := view.create_tween()
	motion.tween_interval(0.8)
	motion.pause()
	return motion


func _read_mock_points() -> PackedVector3Array:
	return _points


func _set_mock_points(edge: Vector3) -> void:
	_points = PackedVector3Array([edge, edge - Vector3(0.05, 0.16, 0), edge + Vector3(0.08, 0.13, 0)])


func _camera(view: TemporaryView, eye: Vector3, toward: Vector3) -> void:
	var camera := view.get_node("TEMPORARY_CAMERA") as Camera3D
	camera.position = eye
	camera.look_at(toward)
	view.marker.hide()
	view._sync_render_camera()


func _chip_count(model: Node3D) -> int:
	return model.get_children().filter(func(chip: Node3D) -> bool: return chip.visible).size()


func _plays(voices: Array[AudioStreamPlayer], stream: AudioStreamWAV) -> bool:
	return voices.any(func(voice: AudioStreamPlayer) -> bool: return voice.playing and voice.stream == stream)


func _render(view: TemporaryView, feel: HitFeel, audio: AudioClock, viewport: SubViewport, output: String) -> bool:
	DirAccess.make_dir_recursive_absolute(output)
	view.show_actors({"victim": Vector3(10.05, 0, 6.55)}, Vector3(9.6, 0, 4.1), 230)
	view.show_cells([{"kind": "crate", "hp": 6, "x": 8, "y": 6}])
	_camera(view, Vector3(9.5, 1.51, 4.15), Vector3(9.5, 1.14, 7.5))
	for weapon in [KNIFE, HAMMER]:
		feel.clear_combat_feedback()
		audio.clock += 400
		var hammer: bool = weapon == HAMMER
		if hammer:
			view.show_cells([])
			view._show_activity_box("structure-7", Vector3(8.52, 0.52, 6.48), Vector3(0.92, 1.04, 0.84), Color("#4e616c"))
		view.play_local_weapon_fire(weapon, 0.0)
		var motion := view._weapon_action as Tween
		motion.pause()
		motion.custom_step(0.244 if hammer else 0.069)
		for step in 5:
			motion.custom_step(0.023 if hammer else 0.019)
			feel.advance(0.023 if hammer else 0.019)
		if not feel._melee_trail.visible:
			return _fail("Actual weapon probes did not produce a drawable trail.")
		await RenderingServer.frame_post_draw
		var name := "hammer" if hammer else "knife"
		if viewport.get_texture().get_image().save_png(output.path_join(name + "-sweep.png")) != OK:
			return _fail("Could not capture melee sweep frame.")
		var detail := {"point": Vector3(8.52, 0.49, 6.06) if hammer else Vector3(10.02, 1.25, 6.25), "normal": Vector3.FORWARD, "material": "metal" if hammer else "actor"}
		var root := view.visual_for_actor("structure-7" if hammer else "victim")
		if not feel.present_melee_contact(weapon, view, detail, root):
			return _fail("The OpenGL contact fixture did not allocate its visible impact.")
		feel.advance(0.0)
		await RenderingServer.frame_post_draw
		if viewport.get_texture().get_image().save_png(output.path_join(name + "-contact.png")) != OK:
			return _fail("Could not capture melee contact frame.")
		motion.kill()
		if not hammer:
			feel.clear_combat_feedback()
			var crate := view._cells.get("8,6") as Node3D
			var wood := {"point": Vector3(8.52, 0.49, 6.08), "normal": Vector3.FORWARD, "material": "wood"}
			if not feel.present_melee_contact(KNIFE, view, wood, crate):
				return _fail("Could not allocate the knife and wood contact fixture.")
			await RenderingServer.frame_post_draw
			if viewport.get_texture().get_image().save_png(output.path_join("knife-wood.png")) != OK:
				return _fail("Could not capture knife and wood contact frame.")
	feel.clear_combat_feedback()
	if not feel.present_construction_ready(view, Vector3(8.52, 1.08, 6.4), view.visual_for_actor("structure-7")):
		return _fail("Could not create the construction completion fixture.")
	feel.advance(0.0)
	await RenderingServer.frame_post_draw
	if viewport.get_texture().get_image().save_png(output.path_join("construction-ready.png")) != OK:
		return _fail("Could not capture construction completion frame.")
	var reel := AudioStreamWAV.new()
	reel.format = AudioStreamWAV.FORMAT_16_BITS
	reel.mix_rate = 24000
	var pcm := PackedByteArray()
	for cue in ["knife_air", "blade_actor", "blade_wood", "blade_stone", "blade_metal", "hammer_air", "hammer_contact", "construction_ready"]:
		pcm.append_array(audio._combat_sound(cue).data)
		pcm.resize(pcm.size() + 10800)
	reel.data = pcm
	if reel.save_to_wav(output.path_join("melee-cues-dry.wav")) != OK:
		return _fail("Could not save the melee audio audition reel.")
	print("MELEE_PRESENTATION_GL frames=knife-sweep,knife-contact,knife-wood,hammer-sweep,hammer-contact,construction-ready; dry_cues=knife_air,blade_actor,blade_wood,blade_stone,blade_metal,hammer_air,hammer_contact,construction_ready")
	return true


func _fail(message: String) -> bool:
	push_error(message)
	return false
