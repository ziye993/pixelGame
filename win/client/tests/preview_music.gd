extends SceneTree
## Writes the baked music loops to run/music-preview as WAV files and prints
## peak and RMS levels for a quick mix check.

func _init() -> void:
	var out := ProjectSettings.globalize_path("res://../run/music-preview")
	DirAccess.make_dir_recursive_absolute(out)
	for track in ["neon_drift", "paint_riot"]:
		var stream := load("res://audio/music/%s.res" % track) as AudioStreamWAV
		var data := stream.data
		var peak := 0
		var sum := 0.0
		var count := data.size() / 2
		for index in range(0, count, 3):
			var value := absi(data.decode_s16(index * 2))
			peak = maxi(peak, value)
			sum += float(value) * value
		var rms := sqrt(sum / (count / 3.0)) / 32768.0
		stream.save_to_wav("%s/%s.wav" % [out, track])
		print("%s peak %.1f dBFS rms %.1f dBFS loop %s" % [track, linear_to_db(peak / 32768.0), linear_to_db(rms), stream.loop_mode])
	quit(0)
