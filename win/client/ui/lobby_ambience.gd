extends Node

## Lobby soundscape under the existing lobby music: a gusting wind bed and a
## low neon hum that loop while the lobby is open, plus distant one-shots that
## follow the live Home scene (the runner's footsteps, rifle bursts, hits on the dragon, its breath and
## the impact, a passing meteor, a far rumble now and then).
##
## Every sound is synthesised here once per lobby; the rifle reuses the game's
## own firearm synthesis. Players sit on the existing buses (Music for the
## environment, Weapons and Impact for the action) so the settings sliders
## already control them. Presentation only: nothing here touches a match.

const Firearms = preload("res://audio/firearm_synthesis.gd")
const RATE := 22050
const ENV_BUS := &"Music"
const WEAPON_BUS := &"Weapons"
const IMPACT_BUS := &"Impact"
const SILENT := -60.0
## Loop levels per mode: 0 off, 1 lobby page other than Home, 2 Home.
const WIND_DB := [SILENT, -27.0, -21.0]
const HUM_DB := [SILENT, -36.0, -30.0]

var _cache: Dictionary = {}

var _wind: AudioStreamPlayer
var _hum: AudioStreamPlayer
var _voices: Array[AudioStreamPlayer] = []
var _next_voice := 0
var _mode := 0
var _fade: Tween
var _rng := RandomNumberGenerator.new()
var _rumble_in := 14.0

func build() -> void:
	name = "LobbyAmbience"
	_rng.seed = 90210
	_wind = _loop_player(_stream("wind"), ENV_BUS)
	_hum = _loop_player(_stream("hum"), ENV_BUS)
	for i in 8:
		var voice := AudioStreamPlayer.new()
		voice.name = "Voice%d" % i
		add_child(voice)
		_voices.append(voice)
	set_process(false)

func mode() -> int:
	return _mode

## 0 silences everything (lobby hidden), 1 keeps a quiet bed, 2 is the Home scene.
func set_mode(value: int) -> void:
	value = clampi(value, 0, 2)
	if value == _mode:
		return
	_mode = value
	if _fade != null and _fade.is_valid():
		_fade.kill()
	# The loops themselves start on the next frame (_process), so a lobby that
	# is built and torn down within one frame never leaves a playback running.
	set_process(value > 0)
	if not is_inside_tree():
		_wind.volume_db = WIND_DB[value]
		_hum.volume_db = HUM_DB[value]
		return
	_fade = create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE)
	_fade.tween_property(_wind, "volume_db", float(WIND_DB[value]), 1.2 if value > 0 else 0.45)
	_fade.tween_property(_hum, "volume_db", float(HUM_DB[value]), 1.2 if value > 0 else 0.45)
	if value == 0:
		_fade.chain().tween_callback(_stop_loops)

func _stop_loops() -> void:
	if _mode == 0:
		set_process(false)
		_wind.stop()
		_hum.stop()

func shot() -> void:
	var variant := _rng.randi_range(0, Firearms.VARIANTS - 1)
	_play(_stream("rifle_%d" % variant), WEAPON_BUS, -19.0, _rng.randf_range(0.96, 1.04))

func hit() -> void:
	_play(_stream("hit"), IMPACT_BUS, -25.0, _rng.randf_range(0.9, 1.12))

func breath() -> void:
	_play(_stream("breath"), IMPACT_BUS, -21.0, _rng.randf_range(0.94, 1.04))

func impact() -> void:
	_play(_stream("impact"), IMPACT_BUS, -17.0, _rng.randf_range(0.92, 1.05))

func step() -> void:
	_play(_stream("step"), IMPACT_BUS, -30.0, _rng.randf_range(0.9, 1.1))

func meteor() -> void:
	_play(_stream("meteor"), ENV_BUS, -27.0, _rng.randf_range(0.9, 1.1))

func _process(delta: float) -> void:
	for player in [_wind, _hum]:
		if not (player as AudioStreamPlayer).playing:
			(player as AudioStreamPlayer).play(_rng.randf() * 2.0)
	if _mode != 2:
		return
	_rumble_in -= delta
	if _rumble_in <= 0.0:
		_rumble_in = _rng.randf_range(16.0, 30.0)
		_play(_stream("rumble"), ENV_BUS, -24.0, _rng.randf_range(0.85, 1.05))

func _play(stream: AudioStream, bus: StringName, db: float, pitch: float) -> void:
	if _mode != 2 or stream == null or _voices.is_empty():
		return
	var voice := _voices[_next_voice]
	_next_voice = (_next_voice + 1) % _voices.size()
	voice.stream = stream
	voice.bus = bus
	voice.volume_db = db
	voice.pitch_scale = pitch
	voice.play()

func _loop_player(stream: AudioStream, bus: StringName) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.bus = bus
	player.volume_db = SILENT
	add_child(player)
	return player

# ------------------------------------------------------------- synthesis

func _stream(key: String) -> AudioStream:
	if _cache.has(key):
		return _cache[key]
	var stream: AudioStream = null
	if key.begins_with("rifle_"):
		stream = Firearms.make_variant("rifle", int(key.trim_prefix("rifle_")))
	else:
		match key:
			"wind": stream = _wind_loop()
			"hum": stream = _hum_loop()
			"hit": stream = _ping()
			"breath": stream = _whoosh(0.55, 900.0, 260.0, 0.5, 7)
			"impact": stream = _thump(0.7, 0.9)
			"meteor": stream = _whoosh(1.1, 2600.0, 700.0, 0.35, 11)
			"rumble": stream = _thump(2.4, 0.55)
			"step": stream = _thump(0.09, 0.8)
	_cache[key] = stream
	return stream

## Four seconds of gusting, low-passed noise. The tail is crossfaded into the
## head so the loop point is seamless.
static func _wind_loop() -> AudioStreamWAV:
	var length := RATE * 4
	var fade := RATE / 2
	var rng := RandomNumberGenerator.new()
	rng.seed = 4401
	var raw := PackedFloat32Array()
	raw.resize(length + fade)
	var low := 0.0
	var lower := 0.0
	for i in length + fade:
		var t := float(i) / RATE
		var gust := 0.55 + 0.3 * sin(TAU * t / 4.0) + 0.15 * sin(TAU * t * 3.0 / 4.0 + 1.1)
		var cutoff := 0.03 + 0.05 * gust
		low += (rng.randf_range(-1.0, 1.0) - low) * cutoff
		lower += (low - lower) * 0.2
		raw[i] = lower * gust * 3.2
	var out := PackedFloat32Array()
	out.resize(length)
	for i in length:
		if i < fade:
			var k := float(i) / fade
			out[i] = raw[i] * k + raw[length + i] * (1.0 - k)
		else:
			out[i] = raw[i]
	return _wav(out, true)

## Three seconds of mains-like neon hum; every partial completes whole cycles
## inside the loop so it repeats without a click.
static func _hum_loop() -> AudioStreamWAV:
	var seconds := 3.0
	var length := int(RATE * seconds)
	var out := PackedFloat32Array()
	out.resize(length)
	for i in length:
		var t := float(i) / RATE
		var tremolo := 0.8 + 0.2 * sin(TAU * t * 2.0)
		var v := sin(TAU * 60.0 * t) * 0.5 + sin(TAU * 120.0 * t) * 0.3 + sin(TAU * 180.0 * t) * 0.12 + sin(TAU * 240.0 * t + 0.4) * 0.06
		v += sin(TAU * 61.0 * t) * 0.18
		out[i] = v * tremolo * 0.32
	return _wav(out, true)

## Bright metallic tick for a round striking the dragon's scales.
static func _ping() -> AudioStreamWAV:
	var length := int(RATE * 0.22)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var out := PackedFloat32Array()
	out.resize(length)
	for i in length:
		var t := float(i) / RATE
		var ring := sin(TAU * 1240.0 * t) * 0.5 + sin(TAU * 1873.0 * t) * 0.3 + sin(TAU * 2711.0 * t) * 0.2
		var click := rng.randf_range(-1.0, 1.0) * exp(-t * 260.0)
		out[i] = (ring * exp(-t * 24.0) * 0.6 + click * 0.5) * 0.8
	return _wav(out, false)

## Filtered noise sweeping from one cutoff to another: the dragon's breath
## leaving, or a meteor passing high overhead.
static func _whoosh(seconds: float, from_hz: float, to_hz: float, gain: float, seed_value: int) -> AudioStreamWAV:
	var length := int(RATE * seconds)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var out := PackedFloat32Array()
	out.resize(length)
	var low := 0.0
	var band := 0.0
	for i in length:
		var p := float(i) / length
		var hz := lerpf(from_hz, to_hz, p)
		var k := clampf(TAU * hz / RATE, 0.0, 1.0)
		low += (rng.randf_range(-1.0, 1.0) - low) * k
		band += (low - band) * k * 0.5
		var envelope := sin(PI * pow(p, 0.6))
		out[i] = (low - band) * envelope * gain * 2.4
	return _wav(out, false)

## A soft low thump that decays over the given time: the breath's impact, or
## the far rumble of fighting somewhere beyond the horizon.
static func _thump(seconds: float, gain: float) -> AudioStreamWAV:
	var length := int(RATE * seconds)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(seconds * 1000.0)
	var out := PackedFloat32Array()
	out.resize(length)
	var low := 0.0
	var phase := 0.0
	for i in length:
		var t := float(i) / RATE
		var decay := exp(-t * 5.0 / seconds)
		low += (rng.randf_range(-1.0, 1.0) - low) * 0.035
		phase += TAU * lerpf(70.0, 38.0, minf(1.0, t / seconds)) / RATE
		var attack := minf(1.0, t / 0.012)
		out[i] = (low * 4.0 + sin(phase) * 0.6) * decay * attack * gain
	return _wav(out, false)

static func _wav(samples: PackedFloat32Array, loop: bool) -> AudioStreamWAV:
	var peak := 0.0001
	for v in samples:
		peak = maxf(peak, absf(v))
	var scale := minf(1.0, 0.9 / peak)
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i] * scale, -1.0, 1.0) * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.stereo = false
	stream.data = data
	if loop:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = 0
		stream.loop_end = samples.size()
	return stream

func _exit_tree() -> void:
	# Release the looping playbacks so nothing is left playing as the lobby goes.
	for player in [_wind, _hum]:
		if player != null:
			player.stop()
	for voice in _voices:
		voice.stop()
