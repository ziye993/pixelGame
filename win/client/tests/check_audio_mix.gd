extends SceneTree

func _initialize() -> void:
	_check.call_deferred()

func _check() -> void:
	var audio := TemporaryAudio.new()
	root.add_child(audio)
	audio.build()
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.make_current()

	var limiter := AudioServer.get_bus_effect(0, 0) as AudioEffectHardLimiter
	if limiter == null or not is_equal_approx(limiter.ceiling_db, -1.0) or not AudioServer.is_bus_effect_enabled(0, 0):
		_fail("Master limiter is missing or disabled")
		return
	for bus in [TemporaryAudio.WEAPON_BUS, TemporaryAudio.IMPACT_BUS, TemporaryAudio.INTERFACE_BUS]:
		var index := AudioServer.get_bus_index(bus)
		if index <= 0 or AudioServer.get_bus_send(index) != &"Master":
			_fail("Audio category does not route to Master")
			return

	audio.play_combat("hurt")
	audio.play_combat("downed")
	audio.play_combat("hit")
	for i in 12:
		audio.play_combat("shot")
	if audio._combat_plays != 14 or audio._feedback_voices[0].stream != audio._combat_sound("hurt") or audio._feedback_voices[1].stream != audio._combat_sound("downed"):
		_fail("A low priority impact or weapon burst replaced critical feedback")
		return
	if audio._weapon_voices.size() != 6 or audio._weapon_voices[0].bus != TemporaryAudio.WEAPON_BUS or audio._feedback_voices[0].bus != TemporaryAudio.IMPACT_BUS:
		_fail("Weapon and critical feedback voices do not have independent budgets")
		return

	audio.play_ui("activity_warning")
	audio.play_ui("activity_result")
	audio.play_ui("menu_open")
	if audio._interface_voices[0].stream != audio._combat_sound("activity_warning") or audio._interface_voices[1].stream != audio._combat_sound("activity_result"):
		_fail("A menu sound interrupted an activity warning or result")
		return

	audio.play_world_impact(Vector3(0, 0, -30), 40)
	audio.play_world_impact(Vector3(0, 0, -4), 40)
	audio.play_world_impact(Vector3(0, 0, -4.5), 40)
	audio.play_world_impact(Vector3(3, 0, -4), 60)
	if not audio._world_voices[0].global_position.is_equal_approx(Vector3(0, 0, -4)) or not audio._world_voices[1].global_position.is_equal_approx(Vector3(3, 0, -4)) or audio._world_voices[2].stream != null:
		_fail("World voices did not cull far impacts or merge nearby repeated impacts")
		return

	audio.stop_all()
	for voice in audio._weapon_voices + audio._feedback_voices + audio._interface_voices:
		if voice.playing:
			_fail("A local voice kept playing after world teardown")
			return
	for voice in audio._world_voices:
		if voice.playing:
			_fail("A positional voice kept playing after world teardown")
			return
	await create_timer(0.3).timeout
	audio.queue_free()
	await process_frame
	print("AUDIO_MIX_CHECK_OK")
	quit()

func _fail(message: String) -> void:
	push_error(message)
	quit(1)
