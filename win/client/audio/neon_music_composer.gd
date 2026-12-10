extends RefCounted
class_name NeonMusicComposer

## Offline composer for the game's two original synthwave loops.
##
## Everything here is written note by note in this file and rendered with
## simple additive synthesis, so the music has no third-party samples or
## melodies.  `tests/bake_music.gd` renders both tracks once and saves them as
## looping AudioStreamWAV resources under res://audio/music/.

const RATE := 22050

# Chord tones as MIDI notes (root position, octave 3-4).
const CHORDS := {
	"Am": [57, 60, 64], "F": [53, 57, 60], "C": [48, 52, 55], "G": [55, 59, 62],
	"Dm": [50, 53, 57], "E": [52, 56, 59], "Bb": [46, 50, 53], "Gm": [55, 58, 62],
	"A": [57, 61, 64], "Em": [52, 55, 59],
}

var _left := PackedFloat32Array()
var _right := PackedFloat32Array()
var _loop_frames := 0
var _beat := 0.5
var _noise := RandomNumberGenerator.new()

static func midi_hz(note: float) -> float:
	return 440.0 * pow(2.0, (note - 69.0) / 12.0)

## "Neon Drift": calm lobby loop, A minor, 84 BPM, 8 bars.
static func neon_drift() -> AudioStreamWAV:
	var c: NeonMusicComposer = load("res://audio/neon_music_composer.gd").new()
	c._begin(84.0, 8)
	var bars := ["Am", "F", "C", "G", "Am", "F", "Dm", "E"]
	var melody := [
		[[0.0, 76, 1.5], [2.0, 74, 1.0], [3.0, 72, 1.0]],
		[[0.0, 72, 2.5], [3.0, 69, 1.0]],
		[[0.0, 67, 1.5], [1.5, 72, 1.5], [3.0, 76, 1.0]],
		[[0.0, 74, 3.0], [3.0, 71, 1.0]],
		[[0.0, 72, 1.0], [1.0, 76, 1.0], [2.0, 81, 2.0]],
		[[0.0, 79, 1.5], [1.5, 77, 1.5], [3.0, 76, 1.0]],
		[[0.0, 74, 2.0], [2.0, 77, 2.0]],
		[[0.0, 76, 3.5]],
	]
	for bar in bars.size():
		var chord: Array = CHORDS[bars[bar]]
		var t0 := c._bar_time(bar)
		for note: int in chord:
			c._pad(t0, c._beat * 4.0, note + 12, 0.050)
		c._tone(t0, c._beat * 3.8, chord[0] - 12, "saw", 0.13, 0.02, 0.4, 0.0, 0.18)
		c._tone(t0, c._beat * 3.8, chord[0] - 24, "sine", 0.18, 0.02, 0.4, 0.0, 1.0)
		for step in 16:
			var arp_note: int = chord[[0, 1, 2, 1][step % 4]] + 24 + (12 if step % 8 == 6 else 0)
			c._tone(t0 + step * c._beat * 0.25, c._beat * 0.22, arp_note, "square", 0.030, 0.004, 0.12, -0.45 if step % 2 else 0.45, 0.22, true)
		for event: Array in melody[bar]:
			c._tone(t0 + float(event[0]) * c._beat, float(event[2]) * c._beat, event[1], "bell", 0.075, 0.01, 0.9, 0.1, 0.5, true)
		c._kick(t0, 0.32)
		c._kick(t0 + c._beat * 2.0, 0.22)
		for beat in 4:
			c._hat(t0 + (beat + 0.5) * c._beat, 0.045, 0.05)
	c._echo(0.75, 0.32)
	return c._finish()

## "Paint Riot": driving match loop, D minor, 116 BPM, 8 bars.
static func paint_riot() -> AudioStreamWAV:
	var c: NeonMusicComposer = load("res://audio/neon_music_composer.gd").new()
	c._begin(116.0, 8)
	var bars := ["Dm", "Bb", "F", "C", "Dm", "Bb", "Gm", "A"]
	var hook := [74, 77, 81, 79, 77, 74, 72, 74]
	for bar in bars.size():
		var chord: Array = CHORDS[bars[bar]]
		var t0 := c._bar_time(bar)
		for note: int in chord:
			c._pad(t0, c._beat * 4.0, note + 12, 0.030)
		for eighth in 8:
			var bass_note: int = chord[0] - 12 + (12 if eighth % 4 == 3 else 0)
			c._tone(t0 + eighth * c._beat * 0.5, c._beat * 0.42, bass_note, "saw", 0.16, 0.003, 0.05, 0.0, 0.16)
		for step in 16:
			var arp_note: int = chord[[0, 2, 1, 2][step % 4]] + 24 + (12 if step >= 12 else 0)
			c._tone(t0 + step * c._beat * 0.25, c._beat * 0.18, arp_note, "square", 0.026, 0.003, 0.08, 0.5 if step % 2 else -0.5, 0.25, true)
		if bar >= 4:
			for index in 8:
				if index in [2, 6] and bar % 2 == 1:
					continue
				c._tone(t0 + index * c._beat * 0.5, c._beat * 0.45, hook[(index + bar) % hook.size()], "saw", 0.050, 0.006, 0.15, 0.0, 0.32, true)
		for beat in 4:
			c._kick(t0 + beat * c._beat, 0.42)
			c._hat(t0 + (beat + 0.5) * c._beat, 0.06, 0.04)
			c._hat(t0 + (beat + 0.75) * c._beat, 0.025, 0.03)
			if beat % 2 == 1:
				c._snare(t0 + beat * c._beat, 0.2)
		if bar % 4 == 3:
			for roll in 4:
				c._snare(t0 + (3.0 + roll * 0.25) * c._beat, 0.07 + roll * 0.025)
	c._echo(0.75, 0.28)
	return c._finish()

func _begin(bpm: float, bar_count: int) -> void:
	_beat = 60.0 / bpm
	_loop_frames = int(round(_beat * 4.0 * bar_count * RATE))
	var total := _loop_frames + RATE * 3
	_left.resize(total)
	_right.resize(total)
	_left.fill(0.0)
	_right.fill(0.0)
	_noise.seed = 0x5eed

func _bar_time(bar: int) -> float:
	return bar * _beat * 4.0

func _add(index: int, value: float, pan: float) -> void:
	if index < 0 or index >= _left.size():
		return
	_left[index] += value * (1.0 - maxf(pan, 0.0))
	_right[index] += value * (1.0 + minf(pan, 0.0))

## One note.  `wave` is sine, saw, square or bell.  `tone` is a 0..1 one-pole
## low-pass coefficient (lower is darker).  `echo_send` marks the voice for the
## shared stereo delay by writing a quieter copy into the echo buffer.
func _tone(start: float, length: float, note: float, wave: String, gain: float, attack: float, release: float, pan: float, tone: float, echo_send := false) -> void:
	var frequency := midi_hz(note)
	var first := int(start * RATE)
	var frames := int((length + release) * RATE)
	var phase := 0.0
	var filtered := 0.0
	var harmonics := 6 if wave == "saw" else 4
	for offset in frames:
		var t := float(offset) / RATE
		var envelope := minf(1.0, t / maxf(attack, 0.001))
		if t > length:
			envelope *= maxf(0.0, 1.0 - (t - length) / maxf(release, 0.001))
		if wave == "bell":
			envelope *= exp(-t * 1.6)
		phase += TAU * frequency / RATE
		var sample := 0.0
		match wave:
			"sine":
				sample = sin(phase)
			"bell":
				sample = sin(phase) + 0.35 * sin(phase * 2.0) * exp(-t * 6.0) + 0.12 * sin(phase * 3.01)
			"square":
				for k in harmonics:
					var n := 2 * k + 1
					sample += sin(phase * n) / n
			_:
				for k in range(1, harmonics + 1):
					sample += sin(phase * k) / k
		filtered += (sample - filtered) * tone
		var value := filtered * gain * envelope
		_add(first + offset, value, pan)
		if echo_send:
			_echo_bus_add(first + offset, value * 0.6, pan)

## A wide, soft three-voice detuned pad.
func _pad(start: float, length: float, note: int, gain: float) -> void:
	for detune: float in [-0.09, 0.0, 0.08]:
		_tone(start, length, note + detune, "saw", gain, 0.55, 0.9, detune * 6.0, 0.07)

func _kick(start: float, gain: float) -> void:
	var first := int(start * RATE)
	var phase := 0.0
	for offset in int(0.32 * RATE):
		var t := float(offset) / RATE
		phase += TAU * lerpf(48.0, 130.0, exp(-t * 28.0)) / RATE
		_add(first + offset, sin(phase) * exp(-t * 9.0) * gain, 0.0)

func _snare(start: float, gain: float) -> void:
	var first := int(start * RATE)
	var phase := 0.0
	var filtered := 0.0
	for offset in int(0.22 * RATE):
		var t := float(offset) / RATE
		phase += TAU * 190.0 / RATE
		filtered += (_noise.randf_range(-1.0, 1.0) - filtered) * 0.55
		_add(first + offset, (filtered * exp(-t * 18.0) * 0.8 + sin(phase) * exp(-t * 30.0) * 0.4) * gain, 0.05)

func _hat(start: float, gain: float, length: float) -> void:
	var first := int(start * RATE)
	var low := 0.0
	for offset in int(length * RATE):
		var t := float(offset) / RATE
		var white := _noise.randf_range(-1.0, 1.0)
		low += (white - low) * 0.35
		_add(first + offset, (white - low) * exp(-t * 60.0) * gain, -0.2)

var _echo_left := PackedFloat32Array()
var _echo_right := PackedFloat32Array()

func _echo_bus_add(index: int, value: float, pan: float) -> void:
	if _echo_left.is_empty():
		_echo_left.resize(_left.size())
		_echo_right.resize(_left.size())
		_echo_left.fill(0.0)
		_echo_right.fill(0.0)
	if index >= 0 and index < _echo_left.size():
		_echo_left[index] += value * (1.0 - maxf(pan, 0.0))
		_echo_right[index] += value * (1.0 + minf(pan, 0.0))

## Ping-pong delay of the echo bus, `beats` long, mixed back in.
func _echo(beats: float, feedback: float) -> void:
	if _echo_left.is_empty():
		return
	var delay := int(beats * _beat * RATE)
	for index in range(delay, _echo_left.size()):
		_echo_left[index] += _echo_right[index - delay] * feedback
		_echo_right[index] += _echo_left[index - delay] * feedback
	for index in _left.size():
		_left[index] += _echo_left[index] * 0.5
		_right[index] += _echo_right[index] * 0.5

## Wraps the release tail onto the start so the loop is seamless, soft-clips,
## normalises to about -3 dBFS and encodes 16-bit stereo.
func _finish() -> AudioStreamWAV:
	for index in _left.size() - _loop_frames:
		_left[index] += _left[_loop_frames + index]
		_right[index] += _right[_loop_frames + index]
	var peak := 0.0001
	for index in _loop_frames:
		peak = maxf(peak, maxf(absf(_left[index]), absf(_right[index])))
	var scale := 0.9 / peak
	var data := PackedByteArray()
	data.resize(_loop_frames * 4)
	for index in _loop_frames:
		data.encode_s16(index * 4, roundi(tanh(_left[index] * scale) * 0.78 * 32767.0))
		data.encode_s16(index * 4 + 2, roundi(tanh(_right[index] * scale) * 0.78 * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.stereo = true
	stream.mix_rate = RATE
	stream.data = data
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = _loop_frames
	return stream
