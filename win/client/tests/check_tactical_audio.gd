extends SceneTree

const Synth = preload("res://audio/firearm_synthesis.gd")
const DEMO_ORDER := ["pistol", "rifle", "smg", "shotgun", "slug", "sniper", "laser", "gatling", "medic_smg", "medic_pistol", "launcher", "ciws", "flak", "cannon"]

var _failures := 0
var _gate_open := true


class ClockedAudio extends TemporaryAudio:
	var clock := 1000

	func _clock_ms() -> int:
		return clock


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var audio := ClockedAudio.new()
	root.add_child(audio)
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.make_current()

	var warm_start := Time.get_ticks_usec()
	audio.build()
	print("TACTICAL_AUDIO_SYNTH profiles=", audio._firearms.size(), " variants=", Synth.VARIANTS, " build_ms=", (Time.get_ticks_usec() - warm_start) / 1000.0)
	_check_variants(audio)
	_check_voice_priority(audio)
	audio.stop_all()
	var recorder := AudioEffectCapture.new()
	recorder.buffer_length = 6.0
	AudioServer.add_bus_effect(0, recorder)
	await create_timer(0.1).timeout
	await _check_positional_audio(audio, recorder)
	await _check_muted_weapon_bus(audio, recorder)
	var master := await _record_stress(audio, recorder)

	var output := OS.get_cmdline_user_args()
	if not output.is_empty():
		DirAccess.make_dir_recursive_absolute(output[0])
		_write_preview(audio, output[0])
		_write_master(master, output[0])
	AudioServer.remove_bus_effect(0, AudioServer.get_bus_effect_count(0) - 1)
	audio.stop_all()
	await create_timer(0.2).timeout
	audio.queue_free()
	await process_frame
	if _failures == 0:
		print("TACTICAL_AUDIO_OK")
	quit(0 if _failures == 0 else 1)


func _check_variants(audio: ClockedAudio) -> void:
	var signatures := {}
	for profile in DEMO_ORDER:
		var rows: Array = audio._firearms[profile]
		_expect(rows.size() == 3, "Expected three variants of " + profile)
		for stream: AudioStreamWAV in rows:
			var peak := _pcm_peak(stream.data)
			var signature := hash(stream.data)
			_expect(stream.mix_rate == 48000 and stream.get_length() >= 0.119 and stream.get_length() <= 0.290, "Bad format or duration of " + stream.resource_name)
			_expect(peak >= 0.56 and peak <= 0.84 and not signatures.has(signature), "Unnormalized or duplicated PCM of " + stream.resource_name)
			signatures[signature] = true
	_expect(audio._firearms.size() == DEMO_ORDER.size(), "The audition list needs every shipped profile.")
	for id: String in Synth.WEAPON_PROFILES:
		audio.clock += 100
		audio.play_firearm(id)
		var wave := audio._weapon_voices[0].stream as AudioStreamWAV
		_expect(wave != null and wave.resource_name.begins_with(Synth.WEAPON_PROFILES[id] + " "), "Wrong firearm sound for " + id)
		audio._weapon_voices[0].stop()
	var previous: AudioStreamWAV
	audio._next_firearm_variant.erase("smg")
	for index in 4:
		audio.clock += 100
		audio.play_firearm("smg")
		var stream := audio._weapon_voices[0].stream as AudioStreamWAV
		_expect(stream != previous and stream == audio._firearms["smg"][index % 3], "SMG reports repeated before rotating three variants.")
		previous = stream
		audio._weapon_voices[0].stop()


func _check_voice_priority(audio: ClockedAudio) -> void:
	audio.stop_all()
	var sequence := audio._combat_plays
	for index in 50:
		audio.play_firearm("smg")
	_expect(audio._combat_plays == sequence + 1 and audio._weapon_voices.size() == 6, "A clustered report spent more than one gun voice.")
	audio.play_combat("hit")
	audio.play_combat("heavy_hit")
	audio.play_combat("hit")
	_expect(audio._combat_plays == sequence + 3, "Light spam lost the first contact or suppressed the stronger contact upgrade.")
	audio.play_combat("hurt")
	audio.play_combat("downed")
	audio.play_combat("recover")
	audio.play_ui("activity_warning")
	audio.play_ui("activity_result")
	audio.play_ui("menu_open")
	_expect(_has_cue(audio._feedback_voices, audio._combat_sound("hurt")) and _has_cue(audio._feedback_voices, audio._combat_sound("downed")), "Reserved player impact voices were stolen.")
	_expect(_has_cue(audio._interface_voices, audio._combat_sound("activity_warning")) and _has_cue(audio._interface_voices, audio._combat_sound("activity_result")), "An incidental menu cue cut an activity cue.")
	var weapons_bus := AudioServer.get_bus_index(audio.WEAPON_BUS)
	var original_gain := AudioServer.get_bus_volume_db(weapons_bus)
	audio._process(0.024)
	var gain := audio._weapon_voices[0].volume_db
	_expect(is_equal_approx(gain, audio.WEAPON_GAIN - audio.CRITICAL_DUCK_DB) and AudioServer.get_bus_volume_db(weapons_bus) == original_gain, "Cue duck should reduce voices while retaining the user bus gain.")
	audio._process(0.20)
	audio._process(0.135)
	_expect(is_equal_approx(audio._weapon_voices[0].volume_db, audio.WEAPON_GAIN), "Weapon level did not recover.")


func _check_positional_audio(audio: ClockedAudio, recorder: AudioEffectCapture) -> void:
	audio.set_world_impact_gate(func(_point: Vector3, _eye: Vector3) -> bool: return _gate_open)
	var left := await _capture_positional(audio, recorder, Vector3(-4.0, 0.0, -3.0))
	var right := await _capture_positional(audio, recorder, Vector3(4.0, 0.0, -3.0))
	_expect(left.x > 0.02 and right.y > 0.02 and left.x > left.y * 1.3 and right.y > right.x * 1.3, "Left/right impacts did not pan to the corresponding side.")
	var near := await _capture_positional(audio, recorder, Vector3(0.0, 0.0, -3.0))
	var middle := await _capture_positional(audio, recorder, Vector3(0.0, 0.0, -12.0))
	_expect(middle.length() > 0.0 and near.length() > middle.length() * 2.0, "World voices did not attenuate with distance inside the audible range.")
	_gate_open = false
	var blocked := await _capture_positional(audio, recorder, Vector3(-4.0, 0.0, -3.0))
	_expect(blocked == Vector2.ZERO, "A denied position generated samples.")
	_gate_open = true
	var far := await _capture_positional(audio, recorder, Vector3(-4.0, 0.0, -20.0))
	_expect(far == Vector2.ZERO, "A position outside the current world range generated samples.")
	audio.play_world_impact(Vector3(2.0, 0.0, -3.0), 55)
	_gate_open = false
	audio._process(0.0)
	_expect(not audio._world_voices.any(func(voice: AudioStreamPlayer3D) -> bool: return voice.playing), "Revoking position visibility did not silence its active voice.")
	_gate_open = true
	print("TACTICAL_AUDIO_PAN left=", left, " right=", right, " gain_3m=", near.x, " gain_12m=", middle.x, " blocked=", blocked, " beyond_15m=", far)


func _capture_positional(audio: ClockedAudio, recorder: AudioEffectCapture, point: Vector3) -> Vector2:
	await create_timer(0.07).timeout
	recorder.clear_buffer()
	audio.clock += 200
	audio.play_world_impact(point, 60)
	await create_timer(0.23).timeout
	return _channel_peaks(_drain(recorder))


func _check_muted_weapon_bus(audio: ClockedAudio, recorder: AudioEffectCapture) -> void:
	var bus := AudioServer.get_bus_index(audio.WEAPON_BUS)
	AudioServer.set_bus_mute(bus, true)
	await create_timer(0.08).timeout
	recorder.clear_buffer()
	audio.clock += 200
	audio.play_firearm("rifle")
	await create_timer(0.29).timeout
	_expect(_channel_peaks(_drain(recorder)) == Vector2.ZERO, "Muting Weapons failed to silence a synthesized report.")
	AudioServer.set_bus_mute(bus, false)


func _record_stress(audio: ClockedAudio, recorder: AudioEffectCapture) -> PackedVector2Array:
	audio.stop_all()
	await create_timer(0.08).timeout
	recorder.clear_buffer()
	var accepted_shots := 0
	for tick in 22:
		audio.clock += 100
		var before := audio._combat_plays
		audio.play_firearm("smg")
		for _duplicate in 49:
			audio.play_firearm("smg")
		accepted_shots += audio._combat_plays - before
		for index in 16:
			var point := Vector3((index % 4 - 1.5) * 2.0, 0.0, -3.0 - 1.8 * (index / 4.0))
			audio.play_world_impact(point, 58 if index % 2 == 0 else 16)
		audio.play_combat("hit")
		if tick in [2, 12]:
			audio.play_combat("hurt")
			audio.play_ui("activity_warning")
			_expect(_has_cue(audio._feedback_voices, audio._combat_sound("hurt")) and _has_cue(audio._interface_voices, audio._combat_sound("activity_warning")), "A live burst obscured a reserved cue allocation.")
		if tick == 18:
			audio.play_combat("downed")
			audio.play_ui("activity_result")
		await create_timer(0.1).timeout
	await create_timer(0.30).timeout
	var master := _drain(recorder)
	var channels := _channel_peaks(master)
	var peak_db := linear_to_db(maxf(channels.x, channels.y))
	_expect(accepted_shots == 22 and master.size() > 50000 and peak_db < -0.9 and peak_db > -20.0, "The 10 Hz mix lost accepted reports, clipped or produced no real samples.")
	print("TACTICAL_AUDIO_MASTER driver=", AudioServer.get_driver_name(), " accepted_10Hz=", accepted_shots, " requests_per_tick=50 guns +16 3D +combat", " frames=", master.size(), " sample_peak_dBFS=", peak_db)
	return master


func _has_cue(voices: Array[AudioStreamPlayer], stream: AudioStreamWAV) -> bool:
	return voices.any(func(voice: AudioStreamPlayer) -> bool: return voice.playing and voice.stream == stream)


func _pcm_peak(bytes: PackedByteArray) -> float:
	var peak := 0
	for index in range(0, bytes.size(), 2):
		peak = maxi(peak, absi(bytes.decode_s16(index)))
	return peak / 32767.0


func _drain(recorder: AudioEffectCapture) -> PackedVector2Array:
	return recorder.get_buffer(recorder.get_frames_available())


func _channel_peaks(frames: PackedVector2Array) -> Vector2:
	var peak := Vector2.ZERO
	for frame in frames:
		peak = peak.max(frame.abs())
	return peak


func _write_preview(audio: ClockedAudio, path: String) -> void:
	var stream := AudioStreamWAV.new()
	stream.mix_rate = 48000
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	var data := PackedByteArray()
	data.resize(24000)
	for profile in DEMO_ORDER:
		for variant: AudioStreamWAV in audio._firearms[profile]:
			data.append_array(variant.data)
			data.resize(data.size() + 19000)
		data.resize(data.size() + 26000)
	stream.data = data
	_expect(stream.save_to_wav(path.path_join("firearm-families-dry.wav")) == OK, "Could not save dry audition reel.")
	print("TACTICAL_AUDIO_REEL order=", DEMO_ORDER)


func _write_master(master: PackedVector2Array, path: String) -> void:
	var stream := AudioStreamWAV.new()
	stream.mix_rate = roundi(AudioServer.get_mix_rate())
	stream.stereo = true
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	var data := PackedByteArray()
	data.resize(master.size() * 4)
	for index in master.size():
		data.encode_s16(index * 4, roundi(clampf(master[index].x, -1.0, 1.0) * 32767.0))
		data.encode_s16(index * 4 + 2, roundi(clampf(master[index].y, -1.0, 1.0) * 32767.0))
	stream.data = data
	_expect(stream.save_to_wav(path.path_join("combat-master-stress.wav")) == OK, "Could not save Master bus capture.")


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)
