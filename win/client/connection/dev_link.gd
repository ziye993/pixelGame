extends Node
class_name DevLink

signal session_ready(session: Dictionary)
signal map_ready(map_data: Dictionary)
signal vision_ready(vision: Dictionary)
signal command_failed(code: String)
signal failed(code: String)

var _peer := StreamPeerTCP.new()
var _buffer := PackedByteArray()
var _hello := ""
var _sent := false
var _done := false

func start(host: String, port: int, credential: String, world_id: String) -> void:
	_done = false
	_sent = false
	_buffer = PackedByteArray()
	_peer = StreamPeerTCP.new()
	_hello = JSON.stringify({
		"kind": "development-hello",
		"credential": credential,
		"worldId": world_id,
	})
	var err := _peer.connect_to_host(host, port)
	if err != OK:
		failed.emit("connect_failed")
		return
	set_process(true)

func _process(_delta: float) -> void:
	if _done:
		return
	_peer.poll()
	var status := _peer.get_status()
	if status == StreamPeerTCP.STATUS_CONNECTED and not _sent:
		_peer.put_data((_hello + "\n").to_utf8_buffer())
		_sent = true
	if status == StreamPeerTCP.STATUS_CONNECTED:
		var available := _peer.get_available_bytes()
		if available > 0:
			var chunk: Array = _peer.get_data(available)
			if int(chunk[0]) == OK:
				_buffer.append_array(chunk[1])
				_drain()
	if status == StreamPeerTCP.STATUS_ERROR or (status == StreamPeerTCP.STATUS_NONE and _sent):
		_fail("connect_failed")

func close() -> void:
	_done = true
	set_process(false)
	_peer.poll()
	if _peer.get_status() != StreamPeerTCP.STATUS_NONE:
		_peer.disconnect_from_host()

func send_line(text: String) -> void:
	if _peer.get_status() != StreamPeerTCP.STATUS_CONNECTED:
		return
	_peer.put_data((text + "\n").to_utf8_buffer())

func _drain() -> void:
	while not _done:
		var newline := _buffer.find(10)
		if newline < 0:
			return
		var raw := _buffer.slice(0, newline)
		_buffer = _buffer.slice(newline + 1)
		var text := raw.get_string_from_utf8().strip_edges()
		if text == "":
			continue
		var parsed = JSON.parse_string(text)
		if typeof(parsed) != TYPE_DICTIONARY:
			_fail("bad_message")
			return
		var kind := str(parsed.get("kind", ""))
		if kind == "development-rejected":
			_fail(str(parsed.get("code", "bad_message")))
			return
		if kind == "development-session":
			session_ready.emit(parsed)
			continue
		var message_type := str(parsed.get("type", ""))
		if message_type == "error":
			command_failed.emit(str(parsed.get("code", "bad_message")))
			continue
		if message_type == "map":
			map_ready.emit(parsed)
			continue
		if message_type == "vision":
			vision_ready.emit(parsed)
			continue

func _fail(code: String) -> void:
	if _done:
		return
	_done = true
	set_process(false)
	failed.emit(code)
