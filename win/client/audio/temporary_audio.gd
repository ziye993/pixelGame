extends Node
class_name TemporaryAudio

var _player: AudioStreamPlayer

func build() -> void:
	name = "TEMPORARY_AUDIO"
	_player = AudioStreamPlayer.new()
	_player.name = "TEMPORARY_TONE"
	add_child(_player)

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
