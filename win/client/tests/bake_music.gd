extends SceneTree
## Renders the two original music loops with audio/neon_music_composer.gd and
## saves them as looping AudioStreamWAV resources.  Run after changing a score:
##   godot --headless --path client --script res://tests/bake_music.gd

const Composer = preload("res://audio/neon_music_composer.gd")

func _init() -> void:
	var tracks := {
		"res://audio/music/neon_drift.res": Composer.neon_drift,
		"res://audio/music/paint_riot.res": Composer.paint_riot,
	}
	for path: String in tracks:
		var started := Time.get_ticks_msec()
		var stream: AudioStreamWAV = (tracks[path] as Callable).call()
		var error := ResourceSaver.save(stream, path, ResourceSaver.FLAG_COMPRESS)
		print("%s %s %.1fs audio, rendered in %d ms" % [path, error_string(error), float(stream.loop_end) / stream.mix_rate, Time.get_ticks_msec() - started])
		if error != OK:
			quit(1)
			return
	quit(0)
