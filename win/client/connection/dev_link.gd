extends Node
class_name DevLink

signal session_ready(session: Dictionary)
signal map_ready(map_data: Dictionary)
signal vision_ready(vision: Dictionary)
signal command_failed(code: String)
signal shop_receipt(item_id: String)
signal activity_notice(message: Dictionary)
signal dev_camera(settings: Dictionary)
signal world_sync_delayed(delayed: bool)
signal failed(code: String)

const CONNECT_TIMEOUT_MS := 6_000
const WORLD_TIMEOUT_MS := 12_000
const SYNC_NOTICE_MS := 2_000
const SYNC_TIMEOUT_MS := 6_000

var _peer := StreamPeerTCP.new()
var _buffer := PackedByteArray()
var _hello := ""
var _sent := false
var _done := true
var _deadline_ms := 0
var _last_world_state_ms := -1
var _last_world_view_seq := 0
var _sync_delayed := false

func start(host: String, port: int, credential: String, world_id: String, quick_play := false) -> void:
	close()
	_done = false
	_sent = false
	_deadline_ms = Time.get_ticks_msec() + CONNECT_TIMEOUT_MS
	_buffer = PackedByteArray()
	_peer = StreamPeerTCP.new()
	_hello = JSON.stringify({
		"kind": "development-hello",
		"credential": credential,
		"worldId": world_id,
		"quickPlay": quick_play,
	})
	var err := _peer.connect_to_host(host, port)
	if err != OK:
		_fail("connect_failed")
		return
	set_process(true)

func _process(_delta: float) -> void:
	if _done:
		return
	var poll_error := _peer.poll()
	var status := _peer.get_status()
	if poll_error != OK or status in [StreamPeerTCP.STATUS_ERROR, StreamPeerTCP.STATUS_NONE]:
		_fail("connection_lost" if _deadline_ms == 0 else "connect_failed")
		return
	if status == StreamPeerTCP.STATUS_CONNECTED and not _sent:
		if _peer.put_data((_hello + "\n").to_utf8_buffer()) != OK:
			_fail("connect_failed")
			return
		_sent = true
		_deadline_ms = Time.get_ticks_msec() + WORLD_TIMEOUT_MS
	if status == StreamPeerTCP.STATUS_CONNECTED:
		var available := _peer.get_available_bytes()
		if available > 0:
			var chunk: Array = _peer.get_data(available)
			if int(chunk[0]) == OK:
				_buffer.append_array(chunk[1])
				_drain()
			else:
				_fail("connection_lost" if _deadline_ms == 0 else "connect_failed")
	if _done:
		return
	var now := Time.get_ticks_msec()
	if _deadline_ms != 0:
		if now >= _deadline_ms:
			_fail("world_timeout" if _sent else "connect_timeout")
	elif _last_world_state_ms >= 0:
		var silence := now - _last_world_state_ms
		if silence >= SYNC_TIMEOUT_MS:
			_fail("sync_timeout")
		elif silence >= SYNC_NOTICE_MS and not _sync_delayed:
			_sync_delayed = true
			world_sync_delayed.emit(true)

func mark_world_ready() -> void:
	_deadline_ms = 0
	_last_world_state_ms = Time.get_ticks_msec()

func note_world_state(view_seq: int) -> void:
	if _done or _last_world_state_ms < 0 or (_last_world_view_seq > 0 and view_seq <= _last_world_view_seq):
		return
	_last_world_view_seq = maxi(_last_world_view_seq, view_seq)
	_last_world_state_ms = Time.get_ticks_msec()
	if _sync_delayed:
		_sync_delayed = false
		world_sync_delayed.emit(false)

func close() -> void:
	_done = true
	set_process(false)
	if _peer.get_status() != StreamPeerTCP.STATUS_NONE:
		_peer.disconnect_from_host()
	_buffer.clear()
	_last_world_state_ms = -1
	_last_world_view_seq = 0
	_sync_delayed = false

func send_line(text: String) -> void:
	if _done or _peer.get_status() != StreamPeerTCP.STATUS_CONNECTED:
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
		if message_type == "shopReceipt":
			shop_receipt.emit(str(parsed.get("itemId", "")))
			continue
		if message_type == "activityWarning" or message_type == "activityStarted" or message_type == "activityPhaseAdvanced":
			activity_notice.emit(parsed)
			continue
		if message_type == "devCamera":
			dev_camera.emit(parsed)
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
	close()
	failed.emit(code)
