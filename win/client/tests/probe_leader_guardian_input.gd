extends SceneTree
## Probe: Leader 03 controls after the activity starts, against the running local
## server (PixelGameServer.exe on 17660). Quick play makes the only player the guardian
## of all three monsters, which used to turn Space and the mouse buttons into monster
## commands even with the cursor locked.
## Expected: cursor locked (first person or top-down) -> moves, jumps and swings like any
## player; cursor released (` in top-down = RTS control) -> stands still and does nothing.
##   PIXELGAME_CHECK=res://tests/probe_leader_guardian_input.gd godot --path client --script res://tests/run_check.gd

var game: Node
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _wait_ms(ms: int) -> void:
	var until := Time.get_ticks_msec() + ms
	while Time.get_ticks_msec() < until:
		await process_frame

func _dev_command(body: String) -> String:
	var tcp := StreamPeerTCP.new()
	tcp.connect_to_host("127.0.0.1", 17660)
	var until := Time.get_ticks_msec() + 3000
	while tcp.get_status() == StreamPeerTCP.STATUS_CONNECTING and Time.get_ticks_msec() < until:
		tcp.poll()
		await process_frame
	tcp.put_data("{\"kind\":\"development-hello\",\"credential\":\"pixelgame-devtools\",\"worldId\":\"map_20260731_121503\"}\n".to_utf8_buffer())
	await _wait_ms(400)
	tcp.put_data((body + "\n").to_utf8_buffer())
	await _wait_ms(800)
	tcp.poll()
	var text := ""
	if tcp.get_available_bytes() > 0:
		text = tcp.get_utf8_string(tcp.get_available_bytes())
	tcp.disconnect_from_host()
	return text

func _key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)

func _tap(code: Key) -> void:
	_key(code, true)
	await _wait_ms(60)
	_key(code, false)
	await _wait_ms(200)

func _mouse(index: MouseButton, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = index
	event.pressed = pressed
	var centre: Vector2 = root.get_viewport().get_visible_rect().size * 0.5 + Vector2(0, -60)
	event.position = centre
	event.global_position = centre
	Input.parse_input_event(event)

func _expect(ok: bool, message: String) -> void:
	print(("PASS " if ok else "FAIL ") + message)
	if not ok:
		failures += 1

func _trial(label: String) -> Dictionary:
	await _wait_ms(300)
	var start: Vector2 = game._visual
	_key(KEY_W, true)
	await _wait_ms(700)
	_key(KEY_W, false)
	var after_walk: Vector2 = game._visual
	_key(KEY_D, true)
	await _wait_ms(500)
	_key(KEY_D, false)
	var after_strafe: Vector2 = game._visual
	await _wait_ms(200)
	_key(KEY_SPACE, true)
	var air := false
	for i in 12:
		await process_frame
		air = air or game._jump_elapsed >= 0.0 or game._climb_direction != 0
	_key(KEY_SPACE, false)
	await _wait_ms(900)
	var melee_before: int = game._next_melee_ms
	_mouse(MOUSE_BUTTON_LEFT, true)
	await _wait_ms(120)
	_mouse(MOUSE_BUTTON_LEFT, false)
	await _wait_ms(1000)
	var result := {"walk": start.distance_to(after_walk), "strafe": after_walk.distance_to(after_strafe), "air": air,
		"swung": game._next_melee_ms != melee_before, "mode": Input.mouse_mode, "rts": game._rts_mode,
		"top_down": game._view.top_down_view, "selected": game._selected_guardian_monsters.size()}
	print("TRIAL %s %s" % [label, result])
	return result

func _run() -> void:
	for pair in [["PIXELGAME_CANONICAL_DEV_LAUNCH", "1"], ["PIXELGAME_DEV_ADDR", "127.0.0.1"], ["PIXELGAME_DEV_PORT", "17660"],
			["PIXELGAME_DEV_KEY", "slice-alpha"], ["PIXELGAME_WORLD", "map_20260731_121503"]]:
		OS.set_environment(pair[0], pair[1])
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	var started := Time.get_ticks_msec()
	while not game._world_ready and Time.get_ticks_msec() - started < 30000:
		await process_frame
	DisplayServer.window_move_to_foreground()
	await _wait_ms(1500)
	if game._hud._activity_state.is_empty() or str(game._hud._activity_state.get("phase", "")) in ["", "freeForAll"]:
		print("DEV start: ", (await _dev_command("{\"protocolVersion\":1,\"worldId\":\"map_20260731_121503\",\"tick\":0,\"eventSeq\":1,\"type\":\"startActivity\"}")).left(200))
	started = Time.get_ticks_msec()
	while not game._is_local_guardian(game._hud._activity_state) and Time.get_ticks_msec() - started < 40000:
		await process_frame
	await _wait_ms(1500)
	var activity: Dictionary = game._hud._activity_state
	print("STATE phase=%s guardian=%s skin=%s weapon=%s first_person=%s top_down=%s focus=%s" % [activity.get("phase", "?"), game._is_local_guardian(activity), game._skin_picker.selected, game._weapon, game._view.first_person, game._view.top_down_view, root.get_window().has_focus()])
	if game._view.top_down_view:
		await _tap(KEY_F6)
	var fp := await _trial("first-person locked")
	print("FOCUS window_focused=", DisplayServer.window_is_focused(), " has_focus=", root.get_window().has_focus(), " mode=", Input.mouse_mode)
	_expect(fp.mode == Input.MOUSE_MODE_CAPTURED, "First person keeps the cursor locked")
	_expect(fp.walk > 0.3 and fp.strafe > 0.2, "Locked, first person: W/D move (%.2f, %.2f)" % [fp.walk, fp.strafe])
	_expect(fp.air, "Locked, first person: Space jumps")
	_expect(fp.swung, "Locked, first person: LMB swings the hammer")
	await _tap(KEY_F6)
	var td := await _trial("top-down locked")
	_expect(td.top_down and td.mode == Input.MOUSE_MODE_CAPTURED and not td.rts, "Top-down, cursor locked")
	_expect(td.walk > 0.3 and td.strafe > 0.2, "Locked, top-down: W/D move (%.2f, %.2f)" % [td.walk, td.strafe])
	_expect(td.air, "Locked, top-down: Space jumps")
	_expect(td.swung, "Locked, top-down: LMB swings the hammer")
	await _tap(KEY_QUOTELEFT)
	var rts := await _trial("released (RTS)")
	_expect(rts.rts and rts.mode != Input.MOUSE_MODE_CAPTURED, "` releases the cursor (RTS control)")
	_expect(rts.walk < 0.02 and rts.strafe < 0.02, "Released: the body stays put (%.3f, %.3f)" % [rts.walk, rts.strafe])
	_expect(not rts.air, "Released: no jump")
	_expect(not rts.swung, "Released: no hammer swing")
	await _tap(KEY_QUOTELEFT)
	_expect(not game._rts_mode and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED, "` locks the cursor again")
	# Walk, then release mid-stride: motion must stop at once.
	_key(KEY_W, true)
	await _wait_ms(450)
	var before: Vector2 = game._visual
	_key(KEY_QUOTELEFT, true)
	await _wait_ms(40)
	_key(KEY_QUOTELEFT, false)
	await _wait_ms(40)
	var at_release: Vector2 = game._visual
	await _wait_ms(500)
	_key(KEY_W, false)
	_expect(game._rts_mode and at_release.distance_to(game._visual) < 0.02, "Releasing mid-stride stops at once (moved %.3f before, %.3f after)" % [before.distance_to(at_release), at_release.distance_to(game._visual)])
	await _tap(KEY_QUOTELEFT)
	var back := await _trial("locked again")
	_expect(back.walk > 0.3 and back.air and back.swung, "Locking again restores full control")
	print("leader_guardian_input: ", failures, " failures")
	quit(0 if failures == 0 else 1)
