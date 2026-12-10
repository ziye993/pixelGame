extends SceneTree

const HOST := "127.0.0.1"
const CREDENTIAL := "recover-fixture"
const PLAYER := "dev-recovery-player"
const WORLD := "recover-test"

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	Locale.set_locale("en-US")
	var server := TCPServer.new()
	if server.listen(0, HOST) != OK:
		fail("Could not create a loopback listener.")
		return
	var game = preload("res://main.gd").new()
	root.add_child(game)
	game.set_process(false)
	game._lobby.hide()
	game._hud.show()
	var canonical_before := OS.has_environment("PIXELGAME_CANONICAL_DEV_LAUNCH")
	var canonical_value := OS.get_environment("PIXELGAME_CANONICAL_DEV_LAUNCH")
	OS.set_environment("PIXELGAME_CANONICAL_DEV_LAUNCH", "1")

	game._begin(HOST, server.get_local_port(), CREDENTIAL, WORLD)
	var peer := await accept(server)
	if peer == null or not bool(hello(peer).get("quickPlay", false)):
		fail("A fresh developer entry must still request quick play.")
		return
	send(peer, {"kind": "development-session", "playerId": PLAYER})
	send(peer, {"type": "map", "width": 16, "height": 16, "tiles": "0".repeat(256)})
	send(peer, {"type": "vision", "full": true, "actors": []})
	if not await until(func() -> bool: return game._map_ready):
		fail("Bootstrap did not reach the valid map while waiting for a local actor.")
		return
	if game._world_ready or game._link._done:
		fail("A snapshot without the player should wait while bootstrap is still in progress.")
		return
	send(peer, snapshot())
	if not await until(func() -> bool: return game._world_ready):
		fail("The first valid local actor did not finish bootstrap.")
		return
	# Quick play announces the picked character on entry (the lobby defaults it
	# to Leader 03; this check enters without the lobby).
	peer.poll()
	var entry := peer.get_utf8_string(peer.get_available_bytes())
	if not entry.contains("\"chooseSkin\"") or not entry.contains("\"skin\":%d" % game._skin_picker.selected):
		fail("Quick play did not announce the picked character on entry: %s" % entry)
		return
	game._view.toggle_follow_view()
	game._deployment_shoulder = game._view.third_person_view
	game._held_fire_weapon = "rifle"
	var first_view_ms: int = game._link._last_world_state_ms
	if not await until(func() -> bool: return game._world_sync_delayed, 3_000):
		fail("An idle but still connected socket did not warn the player.")
		return
	peer.poll()
	if peer.get_status() != StreamPeerTCP.STATUS_CONNECTED or not game._world_ready or not game._network_sync_status.visible:
		fail("A brief snapshot stall should have a visible warning and stay on the established socket.")
		return
	game._send_type("reload", {})
	peer.poll()
	if not game._held_fire_weapon.is_empty() or peer.get_available_bytes() != 0:
		fail("Stalled commands or a held gesture escaped to the socket.")
		return
	send(peer, snapshot(1, 23))
	if not await until(func() -> bool: return game._tick == 23) or not game._world_sync_delayed or game._link._last_world_state_ms != first_view_ms:
		fail("A duplicate world update falsely cleared the stalled state.")
		return
	send(peer, snapshot(2, 24))
	if not await until(func() -> bool: return not game._world_sync_delayed) or game._network_sync_status.visible or game._hud._action_notice.text != "Battlefield sync has been restored":
		fail("A fresh snapshot did not restore input on the same connection.")
		return
	if not await until(func() -> bool: return game._recovery_attempt == 1, 7_500):
		fail("An established socket without fresh snapshots did not schedule a retry.")
		return
	if game._held_fire_weapon != "" or game._world_ready or game._network_sync_status.visible or game._hud._connection_return.text != "Cancel Reconnection":
		fail("Recovery must block input and have an explicit cancel action.")
		return
	peer = await accept(server)
	if peer == null:
		fail("The scheduled retry did not open another connection.")
		return
	var resumed := hello(peer)
	if bool(resumed.get("quickPlay", true)) or resumed.get("credential", "") != CREDENTIAL:
		fail("Recovery must keep its existing identity and skip quick-play spawning.")
		return
	send(peer, {"kind": "development-session", "playerId": PLAYER})
	send(peer, {"type": "map", "width": 16, "height": 16, "tiles": "0".repeat(256)})
	send(peer, snapshot())
	if not await until(func() -> bool: return game._world_ready):
		fail("Recovery failed to receive a complete battle snapshot.")
		return
	if game._hp != 62 or game._visual != Vector2(8.5, 10.5) or not game._view.first_person or game._view.third_person_view or game._hud._action_notice.text != "Original role restored":
		fail("Recovery did not use the verified position, health, and preferred camera.")
		return

	peer.disconnect_from_host()
	if not await until(func() -> bool: return game._recovery_attempt == 1):
		fail("A later drop did not start a fresh retry cycle.")
		return
	game._leave_match()
	await create_timer(0.65).timeout
	if server.is_connection_available() or game._hud.visible or game._recovery_attempt != 0:
		fail("Returning to the lobby must cancel a scheduled retry.")
		return
	server.stop()
	if canonical_before:
		OS.set_environment("PIXELGAME_CANONICAL_DEV_LAUNCH", canonical_value)
	else:
		OS.unset_environment("PIXELGAME_CANONICAL_DEV_LAUNCH")
	game.queue_free()
	await process_frame
	print("RECONNECT_FLOW_CHECK_OK")
	quit()

func snapshot(view_seq := 1, tick := 1) -> Dictionary:
	return {
		"type": "vision",
		"viewSeq": view_seq,
		"tick": tick,
		"full": true,
		"actors": [{"id": PLAYER, "hp": 62, "x": 8.5, "y": 10.5}],
		"viewerHp": 62,
		"viewerPhase": "Alive",
	}

func accept(server: TCPServer) -> StreamPeerTCP:
	if not await until(server.is_connection_available):
		return null
	var peer := server.take_connection()
	if not await until(func() -> bool:
		peer.poll()
		return peer.get_available_bytes() > 0
	):
		return null
	return peer

func hello(peer: StreamPeerTCP) -> Dictionary:
	var message = JSON.parse_string(peer.get_utf8_string(peer.get_available_bytes()).strip_edges())
	return message if message is Dictionary else {}

func send(peer: StreamPeerTCP, message: Dictionary) -> void:
	peer.put_data(JSON.stringify(message).to_utf8_buffer() + PackedByteArray([10]))

func until(condition: Callable, timeout_ms := 2_000) -> bool:
	var deadline := Time.get_ticks_msec() + timeout_ms
	while not condition.call():
		if Time.get_ticks_msec() >= deadline:
			return false
		await process_frame
	return true

func fail(message: String) -> void:
	push_error(message)
	quit(1)
