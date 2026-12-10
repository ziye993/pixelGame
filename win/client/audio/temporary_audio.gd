extends Node
class_name TemporaryAudio

const Firearms = preload("res://audio/firearm_synthesis.gd")
const WEAPON_BUS := &"Weapons"
const IMPACT_BUS := &"Impact"
const INTERFACE_BUS := &"Interface"
const WORLD_RANGE := 15.0
const WEAPON_GAIN := -9.0
const WEAPON_DEBOUNCE_MS := 48
const CONTACT_DEBOUNCE_MS := 65
const WORLD_MERGE_MS := 80
const CRITICAL_DUCK_DB := 3.5
const CONTACT_CUES := ["hit", "heavy_hit", "blade_actor", "blade_wood", "blade_stone", "blade_metal", "hammer_contact"]
const FEEDBACK_PRIORITY := {
	"hit": 1, "heavy_hit": 2, "blade_actor": 1, "blade_wood": 1, "blade_stone": 1, "blade_metal": 1,
	"hammer_contact": 2, "construction_ready": 2, "recover": 3, "hurt": 4, "downed": 5,
}
const WEAPON_PRIORITY := {"dry": 2, "reload_start": 2, "reload_ready": 2, "mag_out": 2, "mag_in": 2, "shell_insert": 2, "rack": 2}
const INTERFACE_PRIORITY := {"menu_open": 1, "menu_confirm": 1, "resource_gain": 1, "switch_ready": 1, "ui_denied": 2, "transaction_ok": 2, "deploy_ready": 2, "activity_warning": 3, "activity_result": 3}
# Duration, transient decay, body start/end frequency, noise gain, body gain.
const SHAPES := {
	"shot": [0.16, 54.0, 180.0, 64.0, 0.62, 0.40],
	"heavy_shot": [0.23, 38.0, 135.0, 48.0, 0.67, 0.55],
	"laser_fire": [0.144, 58.0, 1080.0, 255.0, 0.35, 0.42],
	"reload_start": [0.088, 72.0, 590.0, 280.0, 0.42, 0.16],
	"reload_ready": [0.101, 76.0, 980.0, 430.0, 0.48, 0.23],
	# Reload beats: a dull release clack, a hard seat with a ring, a short
	# brass click per shell, and a two-tone metallic rack.
	"mag_out": [0.085, 64.0, 420.0, 210.0, 0.50, 0.20],
	"mag_in": [0.11, 90.0, 760.0, 320.0, 0.62, 0.30],
	"shell_insert": [0.06, 110.0, 1350.0, 900.0, 0.40, 0.22],
	"rack": [0.14, 58.0, 1150.0, 380.0, 0.55, 0.28],
	"swing": [0.13, 26.0, 225.0, 105.0, 0.53, 0.19],
	# The build tool: a short rising electric chirp per supply pulse.
	"build_pulse": [0.15, 30.0, 1400.0, 2100.0, 0.16, 0.30],
	"hammer_air": [0.169, 15.0, 208.0, 81.0, 0.46, 0.21],
	"blade_actor": [0.097, 47.0, 398.0, 122.0, 0.31, 0.31],
	"blade_wood": [0.115, 83.0, 670.0, 302.0, 0.48, 0.25],
	"blade_stone": [0.126, 64.0, 511.0, 185.0, 0.53, 0.22],
	"blade_metal": [0.143, 72.0, 1570.0, 1070.0, 0.29, 0.34],
	"hammer_contact": [0.179, 42.0, 212.0, 56.0, 0.57, 0.48],
	"construction_ready": [0.133, 76.0, 720.0, 1290.0, 0.19, 0.30],
	"hit": [0.082, 88.0, 810.0, 260.0, 0.22, 0.39],
	"heavy_hit": [0.107, 56.0, 515.0, 104.0, 0.36, 0.47],
	"hurt": [0.144, 38.0, 152.0, 59.0, 0.26, 0.57],
	"recover": [0.13, 46.0, 416.0, 1080.0, 0.08, 0.43],
	"downed": [0.22, 23.0, 122.0, 40.0, 0.14, 0.49],
	"dry": [0.047, 115.0, 1200.0, 430.0, 0.33, 0.18],
	"menu_open": [0.07, 75.0, 320.0, 600.0, 0.12, 0.32],
	"menu_confirm": [0.09, 69.0, 610.0, 855.0, 0.08, 0.41],
	"ui_denied": [0.11, 46.0, 310.0, 145.0, 0.17, 0.35],
	"resource_gain": [0.09, 72.0, 540.0, 880.0, 0.06, 0.29],
	"switch_ready": [0.065, 84.0, 470.0, 310.0, 0.28, 0.14],
	"transaction_ok": [0.125, 54.0, 570.0, 970.0, 0.07, 0.36],
	"deploy_ready": [0.155, 46.0, 450.0, 760.0, 0.08, 0.34],
	"activity_warning": [0.24, 22.0, 270.0, 520.0, 0.12, 0.5],
	"activity_result": [0.29, 20.0, 360.0, 920.0, 0.09, 0.48],
	"step": [0.075, 70.0, 140.0, 70.0, 0.55, 0.30],
	"step_alt": [0.07, 76.0, 168.0, 82.0, 0.50, 0.28],
	"land": [0.16, 30.0, 112.0, 44.0, 0.62, 0.55],
}

var _player: AudioStreamPlayer
var _weapon_voices: Array[AudioStreamPlayer] = []
var _feedback_voices: Array[AudioStreamPlayer] = []
var _interface_voices: Array[AudioStreamPlayer] = []
var _world_voices: Array[AudioStreamPlayer3D] = []
var _foot_voices: Array[AudioStreamPlayer] = []
var _foot_side := false
var _footstep_plays := 0
var _combat_sounds: Dictionary = {}
var _firearms: Dictionary = {}
var _next_firearm_variant: Dictionary = {}
var _last_cue_time: Dictionary = {}
var _last_contact_priority := 0
var _voice_sequence := 0
var _combat_plays := 0
var _melee_motion_plays := 0
var _duck_gain := 0.0
var _duck_hold := 0.0
var _world_impact_gate: Callable

func build() -> void:
	name = "TEMPORARY_AUDIO"
	set_process(false)
	_weapon_voices = _build_voices(WEAPON_BUS, 6, WEAPON_GAIN)
	_feedback_voices = _build_voices(IMPACT_BUS, 2, -8.0)
	_interface_voices = _build_voices(INTERFACE_BUS, 2, -12.0)
	_foot_voices = _build_voices(IMPACT_BUS, 2, -19.0)
	for voice in _foot_voices:
		voice.name = "Footstep" + voice.name
	_player = _interface_voices[0]
	for index in 4:
		var voice := AudioStreamPlayer3D.new()
		voice.name = "WorldImpact%d" % index
		voice.bus = IMPACT_BUS
		voice.volume_db = -12.0
		voice.unit_size = 3.0
		voice.max_distance = WORLD_RANGE
		voice.attenuation_filter_cutoff_hz = 4600.0
		voice.attenuation_filter_db = -13.0
		add_child(voice)
		_world_voices.append(voice)
	# The first shot or warning should have the same cost as later plays.
	for cue in SHAPES:
		_combat_sound(cue)
	for profile in Firearms.PROFILES:
		var variants: Array[AudioStreamWAV] = []
		for variant in Firearms.VARIANTS:
			variants.append(Firearms.make_variant(profile, variant))
		_firearms[profile] = variants

func _build_voices(bus_name: StringName, count: int, volume_db: float) -> Array[AudioStreamPlayer]:
	var voices: Array[AudioStreamPlayer] = []
	for index in count:
		var voice := AudioStreamPlayer.new()
		voice.name = "%sVoice%d" % [bus_name, index]
		voice.bus = bus_name
		voice.volume_db = volume_db
		add_child(voice)
		voices.append(voice)
	return voices

func play_combat(cue: String) -> void:
	var now := _clock_ms()
	if FEEDBACK_PRIORITY.has(cue):
		var priority: int = FEEDBACK_PRIORITY[cue]
		var contact := cue in CONTACT_CUES
		var key := "contact" if contact else cue
		var interval := CONTACT_DEBOUNCE_MS if contact else 120
		if not _can_play(key, now, interval) and (not contact or priority <= _last_contact_priority):
			return
		if not _play_cue(_feedback_voices, cue, priority):
			return
		_last_cue_time[key] = now
		if contact:
			_last_contact_priority = priority
		elif cue in ["hurt", "downed"]:
			_duck_weapons(0.17)
	else:
		if cue == "dry" and not _can_play(cue, now, 160):
			return
		if not _play_cue(_weapon_voices, cue, int(WEAPON_PRIORITY.get(cue, 1))):
			return
		_last_cue_time[cue] = now
	_combat_plays += 1

func play_melee_motion(weapon_id: String) -> void:
	if weapon_id != "hammer":
		return
	var cue := "hammer_air"
	var now := _clock_ms()
	if _can_play(cue, now, 90) and _play_cue(_weapon_voices, cue, 1, null, false):
		_last_cue_time[cue] = now
		_melee_motion_plays += 1

func play_melee_contact(weapon_id: String, _material: String) -> void:
	if weapon_id != "hammer":
		return
	play_combat("hammer_contact")

func play_build_pulse() -> void:
	var now := _clock_ms()
	if _can_play("build_pulse", now, 200) and _play_cue(_weapon_voices, "build_pulse", 1, null, false):
		_last_cue_time["build_pulse"] = now

func play_firearm(weapon_id: String) -> void:
	var now := _clock_ms()
	if not _can_play("firearm", now, WEAPON_DEBOUNCE_MS):
		return
	var profile: String = Firearms.WEAPON_PROFILES.get(weapon_id, "rifle")
	var variant := int(_next_firearm_variant.get(profile, 0))
	var variants: Array = _firearms[profile]
	# Preserve existing attacks at their authored cadence, dropping excess mix
	# requests instead of cutting a still-audible report in the same gun pool.
	if _play_cue(_weapon_voices, "firearm", 1, variants[variant], false):
		_next_firearm_variant[profile] = (variant + 1) % variants.size()
		_last_cue_time["firearm"] = now
		_combat_plays += 1

func play_ui(cue: String) -> void:
	var now := _clock_ms()
	if not INTERFACE_PRIORITY.has(cue) or not _can_play(cue, now, 160):
		return
	if _play_cue(_interface_voices, cue, int(INTERFACE_PRIORITY[cue])):
		_last_cue_time[cue] = now
		if cue in ["activity_warning", "activity_result"]:
			_duck_weapons(0.20)

func _clock_ms() -> int:
	return Time.get_ticks_msec()

func _can_play(key: String, now: int, interval_ms: int) -> bool:
	return now - int(_last_cue_time.get(key, -interval_ms)) >= interval_ms

func _play_cue(voices: Array[AudioStreamPlayer], cue: String, priority: int, sample: AudioStreamWAV = null, allow_steal := true) -> bool:
	var chosen: AudioStreamPlayer
	for voice in voices:
		if not voice.playing:
			chosen = voice
			break
		var current := int(voice.get_meta(&"priority", 0))
		if not allow_steal or current > priority:
			continue
		if chosen == null or current < int(chosen.get_meta(&"priority", 0)) or (
			current == int(chosen.get_meta(&"priority", 0))
			and int(voice.get_meta(&"sequence", -1)) < int(chosen.get_meta(&"sequence", -1))
		):
			chosen = voice
	if chosen == null or (sample == null and not SHAPES.has(cue)):
		return false
	chosen.stop()
	chosen.set_meta(&"priority", priority)
	chosen.set_meta(&"sequence", _voice_sequence)
	chosen.stream = _combat_sound(cue) if sample == null else sample
	chosen.play()
	_voice_sequence += 1
	return true

func _duck_weapons(duration: float) -> void:
	_duck_hold = maxf(_duck_hold, duration)
	set_process(true)

func _process(delta: float) -> void:
	_duck_hold = maxf(0.0, _duck_hold - delta)
	var ducking := _duck_hold > 0.0
	var target_gain := -CRITICAL_DUCK_DB if ducking else 0.0
	var gain := move_toward(_duck_gain, target_gain, delta * CRITICAL_DUCK_DB / (0.024 if ducking else 0.135))
	if gain != _duck_gain:
		_duck_gain = gain
		for voice in _weapon_voices:
			voice.volume_db = WEAPON_GAIN + gain
	var positional := _cull_world_impacts()
	if _duck_gain == 0.0 and not ducking and not positional:
		set_process(false)

func stop_all() -> void:
	for voice in _weapon_voices + _feedback_voices + _interface_voices + _foot_voices:
		voice.stop()
	for voice in _world_voices:
		voice.stop()
	_last_cue_time.clear()
	_last_contact_priority = 0
	_duck_gain = 0.0
	_duck_hold = 0.0
	for voice in _weapon_voices:
		voice.volume_db = WEAPON_GAIN
	set_process(false)

func set_world_impact_gate(check: Callable) -> void:
	_world_impact_gate = check

func _world_audible(point: Vector3, camera: Camera3D) -> bool:
	if camera == null or camera.global_position.distance_squared_to(point) > WORLD_RANGE * WORLD_RANGE:
		return false
	return not _world_impact_gate.is_valid() or bool(_world_impact_gate.call(point, camera.global_position))

func _cull_world_impacts() -> bool:
	var positional := false
	var camera := get_viewport().get_camera_3d()
	for voice in _world_voices:
		if not voice.playing:
			continue
		if not _world_audible(voice.global_position, camera):
			voice.stop()
			continue
		positional = true
	return positional

func play_world_impact(point: Vector3, damage: int) -> void:
	var camera := get_viewport().get_camera_3d()
	if damage <= 0 or not _world_audible(point, camera):
		return
	var now := _clock_ms()
	var chosen: AudioStreamPlayer3D
	var greatest_distance := camera.global_position.distance_to(point) + 1.5
	for voice in _world_voices:
		if voice.playing:
			if now - int(voice.get_meta(&"started_at", 0)) <= WORLD_MERGE_MS and voice.global_position.distance_squared_to(point) <= 1.44:
				return
			var distance := camera.global_position.distance_to(voice.global_position)
			if distance > greatest_distance and (chosen == null or chosen.playing):
				chosen = voice
				greatest_distance = distance
		elif chosen == null or chosen.playing:
			chosen = voice
	if chosen == null:
		return
	chosen.stop()
	chosen.set_meta(&"started_at", now)
	chosen.global_position = point
	chosen.stream = _combat_sound("heavy_hit" if damage >= 50 else "hit")
	chosen.play()
	set_process(true)

func _combat_sound(cue: String) -> AudioStreamWAV:
	if not _combat_sounds.has(cue):
		_combat_sounds[cue] = _make_combat_sound(cue)
	return _combat_sounds[cue] as AudioStreamWAV

func _make_combat_sound(cue: String) -> AudioStreamWAV:
	const MIX_RATE := 24000
	var shape: Array = SHAPES[cue]
	var duration := float(shape[0])
	var noise := RandomNumberGenerator.new()
	noise.seed = absi(cue.hash())
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = MIX_RATE
	var count := int(duration * MIX_RATE)
	var data := PackedByteArray()
	data.resize(count * 2)
	var phase := 0.0
	var low_noise := 0.0
	for index in count:
		var t := float(index) / MIX_RATE
		low_noise = lerpf(low_noise, noise.randf_range(-1.0, 1.0), 0.38)
		phase += TAU * lerpf(float(shape[2]), float(shape[3]), t / duration) / MIX_RATE
		var transient := low_noise * float(shape[4]) * exp(-float(shape[1]) * t)
		var body := sin(phase) * float(shape[5]) * exp(-t * 5.5 / duration)
		var edge := minf(1.0, minf(t * 800.0, (duration - t) * 150.0))
		if cue in ["hammer_air", "build_pulse"]:
			edge *= sin(PI * t / duration)
		data.encode_s16(index * 2, roundi(clampf((transient + body) * edge, -1.0, 1.0) * 32767.0))
	stream.data = data
	return stream

func beep(freq: float) -> void:
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_8_BITS
	stream.mix_rate = 8000
	stream.stereo = false
	var count := 700
	var data := PackedByteArray()
	data.resize(count)
	for index in count:
		var sample := sin(float(index) / 8000.0 * TAU * freq)
		data[index] = 128 + int(sample * 40.0)
	stream.data = data
	_player.stream = stream
	_player.play()

## Local footsteps alternate between two soft scuffs; running plays them a
## little louder and brighter.  They use their own small voice pool so they
## never steal a hit or injury cue.
func play_footstep(running: bool) -> void:
	_foot_side = not _foot_side
	var cue := "step_alt" if _foot_side else "step"
	var voice := _foot_voices[0] if not _foot_voices[0].playing else _foot_voices[1]
	voice.stop()
	voice.stream = _combat_sound(cue)
	voice.volume_db = -16.5 if running else -19.0
	voice.pitch_scale = (1.06 if running else 0.98) + (0.03 if _foot_side else -0.02)
	voice.play()
	_footstep_plays += 1

func play_land() -> void:
	var voice := _foot_voices[1] if _foot_voices[0].playing else _foot_voices[0]
	voice.stop()
	voice.stream = _combat_sound("land")
	voice.volume_db = -14.0
	voice.pitch_scale = 1.0
	voice.play()

func footstep_plays() -> int:
	return _footstep_plays
