extends SceneTree

# The lobby's live Home scene and soundscape stay presentation-only and cost
# nothing outside Home: the 3D scene renders only while Home is shown, the
# ambience is a quiet bed elsewhere in the lobby and silent once it is hidden,
# its players use buses that already exist, and the scene emits no entry.

const Lobby := preload("res://ui/home_lobby.gd")

var _failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	Locale.set("_current", "en-US")
	var lobby := Lobby.new()
	root.add_child(lobby)
	lobby.build()
	var starts := 0
	lobby.start_requested.connect(func() -> void: starts += 1)
	var world: SubViewport = lobby._world
	var ambience: Node = lobby._ambience
	_check(world != null and ambience != null, "The lobby has no live scene or ambience.")
	_check(world.is_active() and world.render_target_update_mode == SubViewport.UPDATE_ALWAYS, "Home did not run the live scene.")
	_check(ambience.mode() == 2, "Home did not play the full ambience.")
	for player in ambience.find_children("*", "AudioStreamPlayer", true, false):
		_check(AudioServer.get_bus_index((player as AudioStreamPlayer).bus) >= 0, "Ambience used a bus that does not exist: %s" % (player as AudioStreamPlayer).bus)
	world.advance(12.0)
	_check(starts == 0, "The live scene asked to enter a match.")
	lobby._show_page("weapons")
	_check(not world.is_active() and world.render_target_update_mode == SubViewport.UPDATE_DISABLED, "The live scene kept rendering off Home.")
	_check(ambience.mode() == 1, "Leaving Home did not drop the ambience to its quiet bed.")
	lobby._show_page("home")
	_check(world.is_active(), "Returning Home did not resume the live scene.")
	lobby.visible = false
	_check(not world.is_active() and ambience.mode() == 0, "Hiding the lobby left the scene or ambience running.")
	lobby.visible = true
	_check(world.is_active() and ambience.mode() == 2, "Showing the lobby again did not resume Home.")
	lobby.queue_free()
	# Let the audio thread release the one-shots the scene fired before quitting.
	for i in 30:
		await process_frame
	if _failures == 0:
		print("LOBBY_LIFE_OK")
	quit(0 if _failures == 0 else 1)

func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("LOBBY_LIFE_FAIL: " + message)
