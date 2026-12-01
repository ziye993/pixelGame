extends SceneTree

# Decode a wire snapshot before rendering it. Godot JSON numbers are floats.
class RecordingLink extends DevLink:
	var commands: Array = []

	func send_line(line: String) -> void:
		commands.append(JSON.parse_string(line))

func _init() -> void:
	call_deferred("check_field_claim")

func press_f(pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_F
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func check_field_claim() -> void:
	var game := preload("res://main.gd").new()
	root.add_child(game)
	game.set_process(false)
	game._view.set_process(false)
	game._lobby.visible = false
	game._hud.visible = true
	var link := RecordingLink.new()
	game.add_child(link)
	game._link = link
	game._hp = 100
	game._player_id = "builder"
	game._world_ready = true
	game._visual = Vector2(12.5, 12)
	game._view.set_first_person(true)
	game._view._sync_render_camera()
	var state: Dictionary = JSON.parse_string('{"supply":0,"supplyPackages":[{"id":6,"x":12,"y":10,"hp":1000,"amount":1600}]}')
	game._hud.show_activity_state(state)
	game._view.show_activity(state)
	var camera := game._view._render_camera
	camera.global_position = Vector3(12.5, 1.6, 12)
	camera.look_at(Vector3(12.5, 0.38, 10.5))

	press_f(true)
	game._tick_world_interactions()
	press_f(false)
	if game._package_target >= 0 or not link.commands.is_empty():
		push_error("Releasing F must cancel unpacking.")
		quit(1)
		return
	press_f(true)
	if game._package_target != 6:
		push_error("Crosshair failed to select the networked supply package.")
		quit(1)
		return
	var start: int = game._package_started
	while Time.get_ticks_msec() < start + 5100:
		game._tick_world_interactions()
		if not link.commands.is_empty() and Time.get_ticks_msec() - start < 5000:
			push_error("Package claimed before five seconds.")
			quit(1)
			return
		await process_frame
	press_f(false)
	if link.commands.size() != 1 or link.commands[0].type != "activityClaimSupply" or link.commands[0].packageId != 6:
		push_error("Holding F must claim the aimed package exactly once.")
		quit(1)
		return
	print("FIELD_CLAIM_OK")
	quit()
