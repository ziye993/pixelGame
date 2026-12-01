extends SceneTree

const Link = preload("res://connection/dev_link.gd")
const LOCALHOST := "127.0.0.1"

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var server := TCPServer.new()
	if server.listen(0, LOCALHOST) != OK:
		_fail("could not bind the loopback test listener")
		return
	var link := Link.new()
	root.add_child(link)
	var failures: Array[String] = []
	link.failed.connect(func(code: String) -> void: failures.append(code))
	var refused_port := server.get_local_port()
	server.stop()
	link.start(LOCALHOST, refused_port, "", "test")
	if not await _until(func() -> bool: return not failures.is_empty(), 7_000):
		_fail("refused connection never reached a failure state")
		return
	if failures.size() != 1 or failures[0] not in ["connect_failed", "connect_timeout"]:
		_fail("refused connection produced an unexpected failure: %s" % [failures])
		return
	failures.clear()

	if server.listen(0, LOCALHOST) != OK:
		_fail("could not bind the handshake listener")
		return
	link.start(LOCALHOST, server.get_local_port(), "", "test")
	var peer := await _accept(server)
	if peer == null:
		_fail("client did not send its hello")
		return
	link._deadline_ms = Time.get_ticks_msec() - 1
	if not await _until(func() -> bool: return not failures.is_empty()) or failures != ["world_timeout"]:
		_fail("a stalled world bootstrap did not time out once")
		return
	peer.disconnect_from_host()
	failures.clear()

	var received: Array[String] = []
	link.session_ready.connect(func(_session: Dictionary) -> void: received.append("session"))
	link.map_ready.connect(func(_map: Dictionary) -> void: received.append("map"))
	link.vision_ready.connect(func(_vision: Dictionary) -> void:
		received.append("vision")
		link.mark_world_ready()
	)
	link.start(LOCALHOST, server.get_local_port(), "", "test")
	peer = await _accept(server)
	if peer == null:
		_fail("retry did not send a fresh hello")
		return
	var reply := '\n'.join([
		'{"kind":"development-session","playerId":"local-test"}',
		'{"type":"map","width":2,"height":2,"tiles":"0000"}',
		'{"type":"vision","full":true}',
		"",
	])
	if peer.put_data(reply.to_utf8_buffer()) != OK:
		_fail("could not send the test world")
		return
	if not await _until(func() -> bool: return received.size() == 3):
		_fail("retry did not finish loading the world")
		return
	if received != ["session", "map", "vision"] or link._deadline_ms != 0:
		_fail("ready state did not end the bootstrap deadline")
		return
	peer.disconnect_from_host()
	if not await _until(func() -> bool: return not failures.is_empty()) or failures != ["connection_lost"]:
		_fail("a closed ready transport did not report connection loss once")
		return

	failures.clear()
	link.start(LOCALHOST, server.get_local_port(), "", "test")
	link.close()
	await process_frame
	await process_frame
	if not failures.is_empty() or received.size() != 3:
		_fail("canceled link emitted a late signal")
		return
	server.stop()
	print("DEV_LINK_CHECK_OK")
	quit()

func _accept(server: TCPServer) -> StreamPeerTCP:
	if not await _until(server.is_connection_available):
		return null
	var peer := server.take_connection()
	if peer == null:
		return null
	var saw_hello := await _until(func() -> bool:
		peer.poll()
		return peer.get_available_bytes() > 0
	)
	return peer if saw_hello else null

func _until(condition: Callable, timeout_ms := 2_000) -> bool:
	var deadline := Time.get_ticks_msec() + timeout_ms
	while not condition.call():
		if Time.get_ticks_msec() >= deadline:
			return false
		await process_frame
	return true

func _fail(message: String) -> void:
	push_error(message)
	quit(1)
