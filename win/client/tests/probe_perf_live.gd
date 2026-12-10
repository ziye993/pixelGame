extends SceneTree
## Frame-time probe of the real game against the running local server (17660).
## Measures fps, process (script) time, physics time, draw calls, objects and the
## GPU/CPU render time: first in the open world, then during the activity with
## its monsters in view (top-down camera over the pads), then with
## PIXELGAME_PERF_SPAWN extra monsters seeded to stress the crowd.
##   PIXELGAME_CHECK=res://tests/probe_perf_live.gd godot --path client --script res://tests/run_check.gd

var game: Node
var view: Node

func _initialize() -> void:
	call_deferred("_run")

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

func _measure(label: String, seconds: float) -> void:
	var rid := root.get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	var frames := 0
	var process := 0.0
	var physics := 0.0
	var gpu := 0.0
	var cpu := 0.0
	var worst := 0.0
	var draws := 0.0
	var started := Time.get_ticks_usec()
	var last := started
	while Time.get_ticks_usec() - started < int(seconds * 1_000_000):
		await process_frame
		var now := Time.get_ticks_usec()
		worst = maxf(worst, float(now - last) / 1000.0)
		last = now
		frames += 1
		process += Performance.get_monitor(Performance.TIME_PROCESS)
		physics += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(rid)
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(rid) + RenderingServer.get_frame_setup_time_cpu()
		draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	var elapsed := float(Time.get_ticks_usec() - started) / 1_000_000.0
	var state: Dictionary = game._hud._activity_state
	print("PERF %-14s fps=%5.1f worst=%5.1fms process=%5.2fms physics=%5.2fms render_cpu=%5.2fms gpu=%5.2fms draws=%5.0f objects=%d nodes=%d monsters=%d debris=%d" % [
		label, frames / elapsed, worst, process / frames * 1000.0, physics / frames * 1000.0, cpu / frames, gpu / frames, draws / frames,
		Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME), Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		state.get("monsters", []).size(), view._debris.size()])

func _run() -> void:
	for pair in [["PIXELGAME_CANONICAL_DEV_LAUNCH", "1"], ["PIXELGAME_DEV_ADDR", "127.0.0.1"], ["PIXELGAME_DEV_PORT", "17660"],
			["PIXELGAME_DEV_KEY", "slice-alpha"], ["PIXELGAME_WORLD", "map_20260731_121503"]]:
		OS.set_environment(pair[0], pair[1])
	DisplayServer.window_set_size(Vector2i(1600, 900))
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	var started := Time.get_ticks_msec()
	while not game._world_ready and Time.get_ticks_msec() - started < 30000:
		await process_frame
	view = game._view
	for i in 120:
		await process_frame
	print("PERF vsync=%s max_fps=%d window=%s" % [DisplayServer.window_get_vsync_mode(), Engine.max_fps, DisplayServer.window_get_size()])
	await _measure("world", 4.0)
	if game._hud._activity_state.is_empty() or str(game._hud._activity_state.get("phase", "")) in ["", "freeForAll"]:
		await _dev("startActivity")
	started = Time.get_ticks_msec()
	while not game._is_local_guardian(game._hud._activity_state) and Time.get_ticks_msec() - started < 40000:
		await process_frame
	for i in 90:
		await process_frame
	await _measure("activity", 4.0)
	var wait_s := float(OS.get_environment("PIXELGAME_PERF_WAIT")) if OS.has_environment("PIXELGAME_PERF_WAIT") else 0.0
	if wait_s > 0.0:
		started = Time.get_ticks_msec()
		while Time.get_ticks_msec() - started < int(wait_s * 1000):
			await process_frame
		await _measure("activity+%ds" % int(wait_s), 4.0)
	_census()
	await _split_costs()
	quit(0)

## Direct timings of the per-frame and per-snapshot client work with the live state.
func _split_costs() -> void:
	var captured := []
	game._link.vision_ready.connect(func(v: Dictionary) -> void: captured.append(v))
	var wait_until := Time.get_ticks_msec() + 30000
	while captured.is_empty() and Time.get_ticks_msec() < wait_until:
		await process_frame
	if not captured.is_empty():
		var vision: Dictionary = captured[0]
		var activity: Dictionary = vision.get("activity", {})
		var parts := {
			"hud.show_activity_state": func() -> void: game._hud.show_activity_state(activity.duplicate(true)),
			"view.show_activity": func() -> void: view.show_activity(activity.duplicate(true)),
			"sync_turret": func() -> void: game._sync_turret(activity),
			"resolve_structures": func() -> void: game._resolve_completed_activity_structures(activity),
			"minimap.show_state": func() -> void: game._activity_minimap.show_state(Vector2i(game._map_width, game._map_height), activity, game._visual, game._camera_focus_point(), true, game._is_local_guardian(activity)),
			"report_fire_damage": func() -> void: game._report_activity_fire_damage(activity, game._visual),
			"duplicate(true)": func() -> void: activity.duplicate(true),
			"on_vision(full)": func() -> void: game._on_vision(vision.duplicate(true)),
		}
		for label in parts:
			var t := Time.get_ticks_usec()
			(parts[label] as Callable).call()
			print("COST %-24s %8.1fms" % [label, (Time.get_ticks_usec() - t) / 1000.0])
		print("COST json=%d bytes, monsters=%d structures=%d" % [JSON.stringify(vision).length(), activity.get("monsters", []).size(), activity.get("structures", []).size()])
	var state: Dictionary = game._hud._activity_state
	for i in 3:
		var t := Time.get_ticks_usec()
		view.show_activity(state)
		var a := Time.get_ticks_usec()
		view._process(1.0 / 60.0)
		var b := Time.get_ticks_usec()
		game._process(1.0 / 60.0)
		var c := Time.get_ticks_usec()
		print("SPLIT show_activity=%.2fms view._process=%.2fms main._process=%.2fms" % [(a - t) / 1000.0, (b - a) / 1000.0, (c - b) / 1000.0])
		await process_frame
	# Frame spikes: which frames stall, and how long.
	var spikes: Array = []
	game._link.stats = {"bytes": 0, "messages": 0, "largest": 0, "drain_us": 0, "largest_type": ""}
	var last := Time.get_ticks_usec()
	var start := last
	while Time.get_ticks_usec() - start < 15_000_000:
		await process_frame
		var now := Time.get_ticks_usec()
		if now - last > 100_000:
			spikes.append("%dms@%.1fs drain_total=%.0fms" % [(now - last) / 1000, (now - start) / 1_000_000.0, game._link.stats.drain_us / 1000.0])
		last = now
	print("SPIKES ", spikes, " errors=", game._errors)
	var link_stats: Dictionary = game._link.stats
	print("LINK bytes=%d messages=%d largest=%d (%s) drain=%.0fms" % [link_stats.bytes, link_stats.messages, link_stats.largest, link_stats.largest_type, link_stats.drain_us / 1000.0])
	if OS.has_environment("PIXELGAME_PERF_BISECT"):
		await _bisect()

func _spike_window(seconds: float) -> int:
	var worst := 0
	var last := Time.get_ticks_usec()
	var start := last
	while Time.get_ticks_usec() - start < int(seconds * 1_000_000):
		await process_frame
		var now := Time.get_ticks_usec()
		worst = maxi(worst, int((now - last) / 1000))
		last = now
	return worst

## Pauses one subsystem at a time; the one whose pause removes the stall owns it.
func _bisect() -> void:
	var candidates: Array[Node] = []
	for child in game.get_children():
		candidates.append(child)
	for child in view.get_children():
		if child.get_script() != null and not str(child.name).begins_with("Activity_"):
			candidates.append(child)
	for node in candidates:
		if not is_instance_valid(node):
			continue
		var before := node.process_mode
		node.process_mode = Node.PROCESS_MODE_DISABLED
		var worst := await _spike_window(9.0)
		node.process_mode = before
		print("BISECT %-28s %-22s worst=%dms" % [node.name, node.get_class(), worst])

## Mesh instances and surfaces per monster kind, and the biggest other draw sources.
func _census() -> void:
	var kinds := {}
	for key in view._activity_objects.keys():
		var body := view._activity_objects[key] as Node3D
		if not is_instance_valid(body) or not str(key).begins_with("monster-"):
			continue
		var kind := str(body.get_meta("monster_kind", "?"))
		var meshes := body.find_children("*", "MeshInstance3D", true, false)
		var surfaces := 0
		var overlays := 0
		var shadows := 0
		for mesh: MeshInstance3D in meshes:
			if mesh.mesh != null:
				surfaces += mesh.mesh.get_surface_count()
			if mesh.material_overlay != null:
				overlays += 1
			if mesh.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				shadows += 1
		var row: Array = kinds.get(kind, [0, 0, 0, 0, 0, 0])
		kinds[kind] = [row[0] + 1, row[1] + meshes.size(), row[2] + surfaces, row[3] + overlays, row[4] + shadows, row[5] + body.find_children("*", "", true, false).size()]
	for kind in kinds:
		var r: Array = kinds[kind]
		print("CENSUS %s count=%d meshes/each=%.1f surfaces/each=%.1f overlay/each=%.1f shadowcasters/each=%.1f nodes/each=%.1f" % [kind, r[0], float(r[1]) / r[0], float(r[2]) / r[0], float(r[3]) / r[0], float(r[4]) / r[0], float(r[5]) / r[0]])
	var groups := {}
	for node in root.find_children("*", "GeometryInstance3D", true, false):
		var parent := node.get_parent()
		var key := str(parent.name) if parent != null else "?"
		groups[key] = int(groups.get(key, 0)) + 1
	var top := groups.keys()
	top.sort_custom(func(a, b): return groups[a] > groups[b])
	for i in mini(12, top.size()):
		print("CENSUS parent %s geometry=%d" % [top[i], groups[top[i]]])
