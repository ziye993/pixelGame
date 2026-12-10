extends Node
class_name NeonMusic

## Original background music on its own "Music" bus.  The lobby plays the calm
## "Neon Drift" loop and a match plays "Paint Riot"; switching crossfades so a
## menu change never cuts the music hard.

const MUSIC_BUS := &"Music"
const TRACKS := {
	&"lobby": "res://audio/music/neon_drift.res",
	&"match": "res://audio/music/paint_riot.res",
}
const LEVEL_DB := {&"lobby": -11.0, &"match": -15.0}
const SILENT_DB := -60.0
const FADE_SECONDS := 1.6

var _decks: Array[AudioStreamPlayer] = []
var _active := 0
var _mode := &""
var _streams := {}

func build() -> void:
	name = "NeonMusic"
	for index in 2:
		var deck := AudioStreamPlayer.new()
		deck.name = "MusicDeck%d" % index
		deck.bus = MUSIC_BUS
		deck.volume_db = SILENT_DB
		add_child(deck)
		_decks.append(deck)

func mode() -> StringName:
	return _mode

func play(mode_name: StringName) -> void:
	if mode_name == _mode or not TRACKS.has(mode_name):
		return
	var stream := _stream(mode_name)
	if stream == null:
		return
	_mode = mode_name
	var outgoing := _decks[_active]
	_active = 1 - _active
	var incoming := _decks[_active]
	incoming.stream = stream
	incoming.volume_db = SILENT_DB
	incoming.play()
	var fade := create_tween().set_parallel(true)
	fade.tween_property(incoming, "volume_db", float(LEVEL_DB[mode_name]), FADE_SECONDS).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_SINE)
	if outgoing.playing:
		fade.tween_property(outgoing, "volume_db", SILENT_DB, FADE_SECONDS).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_SINE)
		fade.chain().tween_callback(outgoing.stop)

func stop() -> void:
	_mode = &""
	for deck in _decks:
		deck.stop()

func _stream(mode_name: StringName) -> AudioStream:
	if not _streams.has(mode_name):
		var path: String = TRACKS[mode_name]
		_streams[mode_name] = load(path) if ResourceLoader.exists(path) else null
	return _streams[mode_name]
