extends SceneTree

class RecordingLink extends DevLink:
	var commands: Array[Dictionary] = []

	func send_line(line: String) -> void:
		commands.append(JSON.parse_string(line))

class RecordingAudio extends TemporaryAudio:
	var cues: Array[String] = []

	func play_combat(cue: String) -> void:
		cues.append(cue)

	func play_ui(cue: String) -> void:
		cues.append(cue)

var _failures := 0

func _init() -> void:
	call_deferred("run")

func run() -> void:
	var game = preload("res://main.gd").new()
	root.add_child(game)
	game.set_process(false)
	game._lobby.hide()
	game._hud.show()
	game._player_id = "deploy-check"
	var link := RecordingLink.new()
	game.add_child(link)
	game._link = link
	var audio := RecordingAudio.new()
	game.add_child(audio)
	game._audio = audio
	game._on_map({"width": 24, "height": 24, "tiles": "0".repeat(24 * 24)})

	var deployment = game._hud._deployment_status
	game._on_vision(snapshot("Selecting", 0, Vector2(12.5, 12.5)))
	expect(not game._view.first_person and not game._view.marker.visible and deployment._mode == "select", "First deployment must provide pointer selection without a living avatar.")

	var candidate := Vector2i(9, 12)
	click_tile(game, candidate)
	click_tile(game, Vector2i(13, 12))
	expect(_spawns(link).size() == 1 and game._hud.spawn_request_pending(), "A second click cannot change an in-flight selection.")
	if _spawns(link).size() == 1:
		expect(_spawns(link)[0].type == "selectSpawn" and _spawns(link)[0].x == candidate.x and _spawns(link)[0].y == candidate.y, "The submitted tile must match the displayed pointer tile.")
	game._on_command_failed("invalid_spawn")
	expect(not game._hud.spawn_request_pending() and deployment._mode == "rejected", "A server rejection must immediately allow a new selection.")

	click_tile(game, Vector2i(13, 12))
	var locked := Vector2(14.5, 12.5)
	game._on_vision(snapshot("Countdown", 0, locked))
	expect(game._deployment_tile == Vector2i(14, 12) and not game._view.first_person and deployment._mode == "countdown", "Countdown must lock the server's location without enabling combat input.")
	click_tile(game, Vector2i(12, 12))
	expect(_spawns(link).size() == 2, "Countdown clicks must never submit another spawn or fire a shot.")
	game._on_vision(snapshot("Selecting", 0, locked))
	expect(deployment._mode == "interrupted" and game._deployment_rejected_until > Time.get_ticks_msec(), "Returning to selection needs a feedback state and a rejected world anchor.")

	click_tile(game, Vector2i(12, 12))
	game._on_vision(snapshot("Countdown", 0, locked))
	game._on_vision(snapshot("Alive", 100, locked))
	expect(game._view.first_person and game._view.third_person_view and game._deployment_tile == Vector2i(-1, -1), "First authoritative deployment must restore the default shoulder view and clear its marker.")
	expect(audio.cues.count("deploy_ready") == 1, "The deployment completion audio must play once.")

	game._view.toggle_follow_view()
	game._deployment_shoulder = game._view.third_person_view
	game._held_fire_weapon = "rifle"
	game._hud.activity_panel.show()
	game._on_vision(snapshot("Alive", 0, locked))
	expect(game._hp > 0 and audio.cues.count("downed") == 0, "A zero HP reading in phase Alive is not a confirmed death.")
	game._on_vision(snapshot("Selecting", 0, locked))
	game._on_vision(snapshot("Selecting", 0, locked))
	expect(not game._view.first_person and game._pan == locked and deployment._mode == "downed", "Confirmed death must begin selection around the authoritative death position.")
	expect(game._held_fire_weapon.is_empty() and not game._hud.activity_panel.visible and audio.cues.count("downed") == 1, "Death must close actions and play its cue once across duplicate snapshots.")
	game._on_vision(snapshot("Alive", 100, locked))
	game._on_vision(snapshot("Alive", 100, locked))
	expect(game._view.first_person and not game._view.third_person_view and audio.cues.count("deploy_ready") == 2, "A server-driven return must restore the chosen camera and play one completion cue.")
	game._clear_world_presentation()
	expect(not game._recovering_from_death and not deployment._shell.visible, "Leaving or reconnecting must clear prior death and deployment state.")

	game.queue_free()
	await process_frame
	if _failures == 0:
		print("DEPLOYMENT_FLOW_CHECK_OK")
	quit(0 if _failures == 0 else 1)

func snapshot(phase: String, hp: int, position: Vector2) -> Dictionary:
	return {
		"full": true,
		"actors": [{"id": "deploy-check", "hp": hp, "x": position.x, "y": position.y}],
		"viewerHp": hp,
		"viewerPhase": phase,
	}

func click_tile(game, tile: Vector2i) -> void:
	var position := Vector3(tile.x + 0.5, 0.0, tile.y + 0.5)
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	event.position = game._view._render_camera.unproject_position(position)
	game._unhandled_input(event)

func expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)

## Spawn requests only: the respawn character choice is sent alongside them.
func _spawns(link) -> Array:
	return link.commands.filter(func(command) -> bool: return command.type == "selectSpawn")
