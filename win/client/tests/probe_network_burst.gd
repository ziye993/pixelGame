extends SceneTree
## Crowded-battle network load against the running local server (17660): takes a
## live vision, inflates its activity to PIXELGAME_BURST_MONSTERS monsters
## (default 330) and feeds it through the real DevLink at the server's 60 Hz,
## then as a 2 s backlog arriving at once (what a hitch leaves behind).
## Reports fps, the worst frame and how fast the backlog clears.
##   PIXELGAME_CHECK=res://tests/probe_network_burst.gd godot --path client --script res://tests/run_check.gd

var game: Node
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _expect(ok: bool, message: String) -> void:
	print(("PASS " if ok else "FAIL ") + message)
	if not ok:
		failures += 1

func _dev(body: String) -> void:
	var tcp := StreamPeerTCP.new()
	tcp.connect_to_host("127.0.0.1", 17660)
	var until := Time.get_ticks_msec() + 3000
	while tcp.get_status() == StreamPeerTCP.STATUS_CONNECTING and Time.get_ticks_msec() < until:
		tcp.poll()
		await process_frame
	tcp.put_data("{\"kind\":\"development-hello\",\"credential\":\"pixelgame-devtools\",\"worldId\":\"map_20260731_121503\"}\n".to_utf8_buffer())
	for i in 18:
		await process_frame
	tcp.put_data(("{\"protocolVersion\":1,\"worldId\":\"map_20260731_121503\",\"tick\":0,\"eventSeq\":1,\"type\":\"%s\"}\n" % body).to_utf8_buffer())
	for i in 36:
		await process_frame
	tcp.disconnect_from_host()

## Injected lines go in only between whole messages, never inside one the server
## is still delivering.
func _wait_for_boundary() -> void:
	while not _at_boundary():
		await process_frame

func _at_boundary() -> bool:
	var buffer: PackedByteArray = game._link._buffer
	return buffer.is_empty() or buffer[buffer.size() - 1] == 10

func _window(label: String, seconds: float, feed: Callable) -> Dictionary:
	var frames := 0
	var worst := 0.0
	var start := Time.get_ticks_usec()
	var last := start
	while Time.get_ticks_usec() - start < int(seconds * 1_000_000):
		feed.call(float(Time.get_ticks_usec() - start) / 1_000_000.0)
		if not game._link.is_processing() and not game._link._buffer.is_empty():
			game._link._drain()
		await process_frame
		var now := Time.get_ticks_usec()
		worst = maxf(worst, float(now - last) / 1000.0)
		last = now
		frames += 1
	var fps := frames / (float(Time.get_ticks_usec() - start) / 1_000_000.0)
	var stats: Dictionary = game._link.stats
	print("BURST %-10s fps=%5.1f worst=%6.1fms drain/frame=%.1fms monsters=%d coalesced=%d deferred=%d buffered=%dKB" % [label, fps, worst, float(stats.drain_us) / 1000.0 / maxf(1.0, frames),
		game._hud._activity_state.get("monsters", []).size(), int(stats.get("coalesced", 0)), int(stats.get("deferred", 0)), game._link._buffer.size() / 1024])
	return {"fps": fps, "worst": worst}

func _run() -> void:
	for pair in [["PIXELGAME_CANONICAL_DEV_LAUNCH", "1"], ["PIXELGAME_DEV_ADDR", "127.0.0.1"], ["PIXELGAME_DEV_PORT", "17660"],
			["PIXELGAME_DEV_KEY", "slice-alpha"], ["PIXELGAME_WORLD", "map_20260731_121503"]]:
		OS.set_environment(pair[0], pair[1])
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	var started := Time.get_ticks_msec()
	while not game._world_ready and Time.get_ticks_msec() - started < 30000:
		await process_frame
	if game._hud._activity_state.is_empty() or str(game._hud._activity_state.get("phase", "")) in ["", "freeForAll"]:
		await _dev("startActivity")
	var captured := []
	var grab := func(v: Dictionary) -> void: captured.append(v.duplicate(true))
	started = Time.get_ticks_msec()
	while (captured.is_empty() or game._hud._activity_state.get("monsters", []).is_empty()) and Time.get_ticks_msec() - started < 40000:
		# Starting the activity re-enters the world on a fresh link: follow it.
		if game._link != null and not game._link.vision_ready.is_connected(grab):
			game._link.vision_ready.connect(grab)
		await process_frame
	if captured.is_empty() or game._hud._activity_state.get("monsters", []).is_empty():
		_expect(false, "A live vision and activity with monsters arrived")
		quit(1)
		return
	captured[-1]["activity"] = game._hud._activity_state.duplicate(true)
	captured[0] = captured[-1]
	var vision: Dictionary = captured[0]
	var monsters: Array = vision.activity.monsters
	var target := int(OS.get_environment("PIXELGAME_BURST_MONSTERS")) if OS.has_environment("PIXELGAME_BURST_MONSTERS") else 330
	var crowd: Array = []
	for i in target:
		var row: Dictionary = (monsters[i % monsters.size()] as Dictionary).duplicate(true)
		row.id = 900000 + i
		row.x = int(row.x) + (i % 17) - 8
		row.y = int(row.y) + (i / 17) % 17 - 8
		if row.has("posXMilli"):
			row.posXMilli = int(row.x) * 1000 + 500
			row.posYMilli = int(row.y) * 1000 + 500
		crowd.append(row)
	vision.activity.monsters = crowd
	vision.erase("full")
	var tick := int(vision.get("tick", 0))
	var lines: Array[PackedByteArray] = []
	for i in 120:
		# Monsters creep a little each message, as in a live battle.
		for row: Dictionary in crowd:
			if row.has("posXMilli"):
				row.posXMilli = int(row.posXMilli) + 16
		vision.tick = tick + i
		if i % 3 == 0:
			lines.append((JSON.stringify(vision) + "\n").to_utf8_buffer())
		else:
			# Like the server above 60 monsters: the full activity on every third tick.
			var light := vision.duplicate()
			light.erase("activity")
			light["activitySuperseded"] = true
			lines.append((JSON.stringify(light) + "\n").to_utf8_buffer())
	print("BURST message=%dKB monsters=%d" % [lines[0].size() / 1024, crowd.size()])
	if OS.has_environment("PIXELGAME_BURST_SPLIT"):
		var view: Node = game._view
		var text := lines[0].get_string_from_utf8()
		for i in 3:
			var tp := Time.get_ticks_usec()
			var parsed: Variant = JSON.parse_string(text)
			var tq := Time.get_ticks_usec()
			var decoded := lines[0].get_string_from_utf8()
			var tr := Time.get_ticks_usec()
			game._on_vision(parsed)
			var ts := Time.get_ticks_usec()
			print("MSG utf8=%.1fms parse=%.1fms on_vision=%.1fms" % [(tr - tq) / 1000.0, (tq - tp) / 1000.0, (ts - tr) / 1000.0])
			await process_frame
		game._hud.show_activity_state((vision.activity as Dictionary).duplicate(true))
		view.show_activity((vision.activity as Dictionary).duplicate(true))
		for i in 3:
			var state: Dictionary = (vision.activity as Dictionary).duplicate(true)
			var t0 := Time.get_ticks_usec()
			game._hud.show_activity_state(state)
			var t1 := Time.get_ticks_usec()
			view.show_activity(state)
			var t2 := Time.get_ticks_usec()
			var parts := {
				"hit_feel.advance": func() -> void: view._hit_feel.advance(1.0 / 60.0, false),
				"monster_slides": func() -> void: view._advance_monster_slides(1.0 / 60.0),
				"debris": func() -> void: view._advance_debris(1.0 / 60.0),
				"top_down_rings": func() -> void: view._update_top_down_rings(),
				"projected_numbers": func() -> void: view._hit_feel.advance_projected_numbers(1.0 / 60.0),
			}
			var line := ""
			for label in parts:
				var tp := Time.get_ticks_usec()
				(parts[label] as Callable).call()
				line += " %s=%.1fms" % [label, (Time.get_ticks_usec() - tp) / 1000.0]
			print("PARTS", line)
			var t3 := Time.get_ticks_usec()
			game._activity_minimap.show_state(Vector2i(game._map_width, game._map_height), state, game._visual, game._camera_focus_point(), true, true)
			var t4 := Time.get_ticks_usec()
			await process_frame
			var t5 := Time.get_ticks_usec()
			print("SPLIT hud=%.1fms view.show_activity=%.1fms view._process=%.1fms minimap=%.1fms next_frame=%.1fms" % [(t1 - t0) / 1000.0, (t2 - t1) / 1000.0, (t3 - t2) / 1000.0, (t4 - t3) / 1000.0, (t5 - t4) / 1000.0])
		quit(0)
		return
	# From here the probe is the only source: the live socket stops being read
	# and the probe runs the link's drain itself, once per frame like _process.
	await _wait_for_boundary()
	game._link.set_process(false)
	game._link.stats = {"bytes": 0, "messages": 0, "largest": 0, "drain_us": 0, "largest_type": ""}
	# Steady 60 Hz stream of crowded snapshots.
	var sent := [0]
	var stream := func(t: float) -> void:
		while sent[0] < int(t * 60.0) and _at_boundary():
			game._link._buffer.append_array(lines[sent[0] % lines.size()])
			sent[0] += 1
	var arrival := await _window("arrival", 3.0, stream)
	sent[0] = 0
	game._link.stats = {"bytes": 0, "messages": 0, "largest": 0, "drain_us": 0, "largest_type": ""}
	var steady := await _window("steady", 6.0, stream)
	_expect(arrival.worst < 250.0, "A crowd of %d arriving at once never stalls a frame past 250 ms" % crowd.size())
	# A 2 s backlog arrives in one go.
	game._link.stats = {"bytes": 0, "messages": 0, "largest": 0, "drain_us": 0, "largest_type": ""}
	var burst := await _window("backlog", 4.0, func(t: float) -> void:
		if sent[0] >= 0 and _at_boundary():
			for line in lines:
				game._link._buffer.append_array(line)
			sent[0] = -1)
	_expect(steady.worst < 250.0, "Steady crowded stream never stalls a frame past 250 ms")
	_expect(burst.worst < 250.0, "A 2 s backlog clears without a frame past 250 ms")
	_expect(game._link._buffer.size() < 300_000, "The backlog is drained")
	print("LINKSTATE done=", game._link._done, " errors=", game._errors, " world_ready=", game._world_ready)
	print("network_burst: ", failures, " failures")
	quit(0 if failures == 0 else 1)
