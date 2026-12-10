extends SceneTree
## Live probe of the block-built monsters against the running local server (17660).
## Starts the activity if needed, then as the guardian: walks a hound and a heavy to the
## player, makes them strike (dog pounce, heavy stomp, hold-stance hits), and kills a
## hound, a heavy and a flyer. Logs every clip each monster really plays (with
## speed_scale while walking) and the death debris, and saves close-camera frames of
## the real map to records/monsters/live/.
##   PIXELGAME_CHECK=res://tests/probe_monsters_live.gd godot --path client --script res://tests/run_check.gd

var game: Node
var view: Node
var shots := "res://../records/monsters/live/"
var failures := 0
var log_clips := {}
var watch := {}

func _initialize() -> void:
	call_deferred("_run")

func _wait_ms(ms: int) -> void:
	var until := Time.get_ticks_msec() + ms
	while Time.get_ticks_msec() < until:
		_sample()
		await process_frame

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
	await _wait_ms(300)
	tcp.put_data(("{\"protocolVersion\":1,\"worldId\":\"map_20260731_121503\",\"tick\":0,\"eventSeq\":1,\"type\":\"%s\"}\n" % body).to_utf8_buffer())
	await _wait_ms(600)
	tcp.disconnect_from_host()

func _monsters() -> Array:
	return game._hud._activity_state.get("monsters", [])

func _row(id: int) -> Dictionary:
	for m in _monsters():
		if int(m.get("id", -1)) == id:
			return m
	return {}

func _body(id: int) -> Node3D:
	return view._activity_objects.get("monster-%d" % id) as Node3D

## Records clip changes of watched monsters (one line per change).
func _sample() -> void:
	for id in watch.keys():
		var held: Variant = watch[id].get("node")
		var body: Node3D = null
		if is_instance_valid(held) and held is Node3D:
			body = held
		if body == null:
			body = _body(id)
			if body == null:
				continue
			watch[id]["node"] = body
		var animator: AnimationPlayer = view._monster_animator(body)
		if animator == null:
			continue
		var clip := str(animator.current_animation)
		if clip != str(watch[id].get("clip", "")):
			watch[id]["clip"] = clip
			var kind := str(body.get_meta("monster_kind", "?"))
			var line := "%s#%d %s speed=%.2f t=%d" % [kind, id, clip, animator.speed_scale, Time.get_ticks_msec()]
			print("CLIP ", line)
			if not log_clips.has(id):
				log_clips[id] = []
			log_clips[id].append(clip)
		if clip == "run":
			watch[id]["speeds"] = watch[id].get("speeds", []) + [animator.speed_scale]

func _shot(name: String, focus: Vector3, from: Vector3) -> void:
	var camera := Camera3D.new()
	camera.fov = 50
	view.add_child(camera)
	camera.look_at_from_position(focus + from, focus)
	var previous := root.get_viewport().get_camera_3d()
	# The view re-asserts its follow camera every frame; hold it for the still.
	var held_mode: int = game.process_mode
	var held_view: int = view.process_mode
	game.process_mode = Node.PROCESS_MODE_DISABLED
	view.process_mode = Node.PROCESS_MODE_DISABLED
	camera.process_mode = Node.PROCESS_MODE_ALWAYS
	camera.current = true
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	game.process_mode = held_mode
	view.process_mode = held_view
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(shots))
	root.get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(shots + name + ".png"))
	camera.current = false
	camera.queue_free()
	if previous != null:
		previous.current = true

func _pick(kind: String, exclude := []) -> int:
	var best := -1
	var best_d := INF
	for m in _monsters():
		if str(m.get("kind", "")) != kind or int(m.get("hp", 0)) <= 0 or str(m.get("ownerId", "")) != game._player_id or int(m.id) in exclude:
			continue
		# Prefer a body with open ground round it (the gait is measured on a free run).
		var at := Vector2(float(m.get("x", 0)), float(m.get("y", 0)))
		var d := 0.0
		for other in _monsters():
			if int(other.id) != int(m.id) and str(other.get("kind", "")) != "flying" and at.distance_to(Vector2(float(other.get("x", 0)), float(other.get("y", 0)))) < 2.5:
				d += 1.0
		if d < best_d:
			best_d = d
			best = int(m.id)
	return best

func _order(ids: Array, order: String, tile: Vector2i) -> void:
	# "move" is the guardian's RTS right-click: walk there and idle.
	game._send_type("activityMonsterCommand", {"monsterIds": ids, "x": tile.x, "y": tile.y, "order": order, "idle": order == "move"})


## What the player sees: every rendered body of `ids` over 3 s, frame by frame.
func _measure_jitter(ids: Array, label: String) -> void:
	var crowd := ids
	var seen := {}
	var t_seen := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t_seen < 3000:
		for id in crowd:
			var body := _body(id)
			if body == null:
				continue
			var animator: AnimationPlayer = view._monster_animator(body)
			var clip := str(animator.current_animation) if animator != null else ""
			var rec: Dictionary = seen.get(id, {"first": body.position, "last": body.position, "path": 0.0, "yaw": body.rotation.y, "turn": 0.0, "turn_flips": 0, "clip": clip, "clip_flips": 0, "dir": Vector3.ZERO, "pos_flips": 0})
			var step: Vector3 = body.position - rec.last
			step.y = 0.0
			if step.length() > 0.0005:
				if rec.dir != Vector3.ZERO and step.dot(rec.dir) < 0.0:
					rec.pos_flips += 1
				rec.dir = step
			rec.path += step.length()
			rec.last = body.position
			var turn := angle_difference(float(rec.yaw), body.rotation.y)
			if absf(turn) > 0.002:
				if float(rec.turn) * turn < 0.0:
					rec.turn_flips += 1
				rec.turn = turn
			rec.yaw = body.rotation.y
			if clip != rec.clip:
				rec.clip_flips += 1
				rec.clip = clip
			var row := _row(id)
			var server := Vector2i(int(row.get("posXMilli", 0)), int(row.get("posYMilli", 0)))
			if not rec.has("server") or rec.server.back()[0] != server:
				if not rec.has("server"):
					rec.server = []
				rec.server.append([server, str(row.get("stance", "")), Vector2i(int(row.get("targetX", 0)), int(row.get("targetY", 0))), Time.get_ticks_msec() - t_seen])
			seen[id] = rec
		await process_frame
	var shaky := 0
	var worst_back := 0.0
	var worst_flips := 0
	var worst_turns := 0
	var worst_clips := 0
	for id in seen.keys():
		var rec: Dictionary = seen[id]
		var back: float = float(rec.path) - Vector3(rec.last - rec.first).length()
		worst_back = maxf(worst_back, back)
		worst_flips = maxi(worst_flips, int(rec.pos_flips))
		worst_turns = maxi(worst_turns, int(rec.turn_flips))
		worst_clips = maxi(worst_clips, int(rec.clip_flips))
		# Jitter is back-and-forth: reversals of position or facing, or run/idle
		# flicker. Being pushed aside along a smooth curve is not jitter.
		if int(rec.pos_flips) > 2 or int(rec.turn_flips) > 2 or int(rec.clip_flips) > 2:
			shaky += 1
			print("  SHAKY #%d back=%.3f m pos_flips=%d turn_flips=%d clip_flips=%d" % [id, back, rec.pos_flips, rec.turn_flips, rec.clip_flips])
			var trail: Array = rec.get("server", [])
			var text := ""
			for i in mini(trail.size(), 14):
				text += " %s@%d" % [trail[i][0], trail[i][3]]
			print("    server %d changes, stance=%s target=%s:%s" % [trail.size(), trail.back()[1] if trail else "?", trail.back()[2] if trail else "?", text])
	print("JITTER %s rendered: %d/%d shaky; worst back-and-forth %.3f m, %d position flips, %d facing flips, %d clip flips in 3 s" % [label, shaky, seen.size(), worst_back, worst_flips, worst_turns, worst_clips])
	_expect(shaky == 0, "%s: the crowd holds still on screen (no back-and-forth, turning or run/idle flicker)" % label)

func _run() -> void:
	for pair in [["PIXELGAME_CANONICAL_DEV_LAUNCH", "1"], ["PIXELGAME_DEV_ADDR", "127.0.0.1"], ["PIXELGAME_DEV_PORT", "17660"],
			["PIXELGAME_DEV_KEY", "slice-alpha"], ["PIXELGAME_WORLD", "map_20260731_121503"]]:
		OS.set_environment(pair[0], pair[1])
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	var started := Time.get_ticks_msec()
	while not game._world_ready and Time.get_ticks_msec() - started < 30000:
		await process_frame
	view = game._view
	await _wait_ms(1500)
	if game._hud._activity_state.is_empty() or str(game._hud._activity_state.get("phase", "")) in ["", "freeForAll"]:
		await _dev("startActivity")
	started = Time.get_ticks_msec()
	while not game._is_local_guardian(game._hud._activity_state) and Time.get_ticks_msec() - started < 40000:
		await process_frame
	await _wait_ms(1500)
	var state: Dictionary = game._hud._activity_state
	var brief := {}
	for k in state.keys():
		if not (state[k] is Array) or state[k].size() < 4:
			brief[k] = state[k]
	print("SHIP (%s,%s) buildHalf=%s" % [brief.get("shipX"), brief.get("shipY"), brief.get("buildHalfExtent")])
	print("STATE phase=%s limited=%s monsters=%d player=%s" % [state.get("phase", "?"), state.get("monstersRangeLimited", "?"), _monsters().size(), game._visual])
	var waiting := []
	for m in _monsters():
		if str(m.get("ownerId", "")) == game._player_id and int(m.get("hp", 0)) > 0 and str(m.get("kind", "")) != "flying":
			waiting.append(int(m.id))
	await _measure_jitter(waiting, "default march (waiting on the lander rim)")
	var dog := _pick("dog")
	var heavy := _pick("heavy")
	var flyer := _pick("flying")
	for id in [dog, heavy, flyer]:
		watch[id] = {}
	print("PICK dog=%d heavy=%d flyer=%d" % [dog, heavy, flyer])
	_expect(dog >= 0 and heavy >= 0 and flyer >= 0, "Guardian owns all three kinds")
	var dog_body := _body(dog)
	_expect(dog_body != null and dog_body.has_meta("voxel_kind"), "The hound in the world is the block-built model")
	_expect(_body(heavy) != null and _body(heavy).has_meta("voxel_kind"), "The heavy in the world is the block-built model")
	# Rest frames near their pads.
	for pair in [[dog, "dog_rest"], [heavy, "heavy_rest"]]:
		var body := _body(pair[0])
		if body != null:
			var front: Vector3 = body.global_basis.z
			await _shot(pair[1], body.global_position + Vector3.UP * 0.6, (front * 2.6 + body.global_basis.x * 2.0 + Vector3.UP * 1.6) * (1.6 if pair[0] == heavy else 1.0))
	# Walk: send both a few tiles along open ground.
	print("ROWS dog=%s heavy=%s" % [_row(dog), _row(heavy)])
	# Walk 6 tiles and stay inside the BuildUp leash (20 tiles round the pad):
	# toward the kind's pad (the centroid of its kind) when far from it, else
	# away from the lander (whose perimeter blocks the way in).
	var away := func(id: int) -> Vector2i:
		var at := Vector2(float(_row(id).get("x", 0)), float(_row(id).get("y", 0)))
		var pad := Vector2.ZERO
		var n := 0
		for m in _monsters():
			if str(m.get("kind", "")) == str(_row(id).get("kind", "")):
				pad += Vector2(float(m.get("x", 0)), float(m.get("y", 0)))
				n += 1
		pad /= maxf(1.0, float(n))
		var ship := Vector2(float(game._hud._activity_state.get("shipX", 0)), float(game._hud._activity_state.get("shipY", 0)))
		var out: Vector2 = (pad - at).normalized() if at.distance_to(pad) > 6.0 else (at - ship).normalized()
		return Vector2i((at + out * 6.0).round())
	var goal_dog: Vector2i = away.call(dog)
	var goal_heavy: Vector2i = away.call(heavy)
	# The BuildUp leash, the lander perimeter and crowds close some directions:
	# try a 12-tile walk each way and keep the one each walker covers fastest.
	_order([dog, heavy], "stop", Vector2i.ZERO)
	await _wait_ms(400)
	for id in [dog, heavy]:
		var tile := Vector2i(int(_row(id).get("x", 0)), int(_row(id).get("y", 0)))
		var best_goal := tile
		var best_gain := -1.0
		for offset in [Vector2i(12, 0), Vector2i(-12, 0), Vector2i(0, 12), Vector2i(0, -12)]:
			var at := Vector2(float(_row(id).get("posXMilli", 0)), float(_row(id).get("posYMilli", 0))) / 1000.0
			var goal: Vector2i = Vector2i(at.floor()) + offset
			_order([id], "move", goal)
			await _wait_ms(700)
			var gain := ((Vector2(float(_row(id).get("posXMilli", 0)), float(_row(id).get("posYMilli", 0))) / 1000.0) - at).dot(Vector2(offset).normalized())
			if gain > best_gain:
				best_gain = gain
				best_goal = Vector2i(at.floor()) + offset
		print("WALK #%d toward %s (trial %.2f tiles in 0.7 s)" % [id, best_goal, best_gain])
		_order([id], "move", best_goal)
	for id in [dog, heavy]:
		watch[id]["speeds"] = []
	await _wait_ms(300)
	var trail := {}
	for id in [dog, heavy]:
		trail[id] = [Vector2(float(_row(id).get("posXMilli", 0)), float(_row(id).get("posYMilli", 0))) / 1000.0, Time.get_ticks_msec()]
	await _wait_ms(2000)
	for id in [dog, heavy]:
		var now_at := Vector2(float(_row(id).get("posXMilli", 0)), float(_row(id).get("posYMilli", 0))) / 1000.0
		print("  ROW #%d stance=%s target=(%s,%s) tile=(%s,%s) stop=%s" % [id, _row(id).get("stance"), _row(id).get("targetX"), _row(id).get("targetY"), _row(id).get("x"), _row(id).get("y"), _row(id).get("stopOnArrival")])
		print("SERVER #%d %.2f tiles/s (%s -> %s)" % [id, now_at.distance_to(trail[id][0]) / ((Time.get_ticks_msec() - int(trail[id][1])) / 1000.0), trail[id][0], now_at])
	for pair in [[dog, "dog_walk"], [heavy, "heavy_walk"]]:
		var body := _body(pair[0])
		if body != null:
			await _shot(pair[1], body.global_position + Vector3.UP * 0.6, (body.global_basis.x * 3.0 + Vector3.UP * 1.2) * (1.6 if pair[0] == heavy else 1.0))
	await _wait_ms(2500)
	_expect(log_clips.get(dog, []).has("run") and log_clips.get(heavy, []).has("run"), "Both walk with the run clip")
	for id in [dog, heavy]:
		var speeds: Array = watch[id].get("speeds", [])
		speeds.sort()
		var median: float = speeds[speeds.size() / 2] if not speeds.is_empty() else 0.0
		print("WALK #%d gait rate median=%.2f min=%.2f max=%.2f (n=%d)" % [id, median, speeds.front() if speeds else 0.0, speeds.back() if speeds else 0.0, speeds.size()])
		_expect(absf(median - 1.0) < 0.2, "#%d gait plays near its authored speed (feet do not skate)" % id)
	_order([dog, heavy], "stop", Vector2i.ZERO)
	await _wait_ms(2500)
	for id in [dog, heavy]:
		var slide: Dictionary = view._monster_slide.get(str(id), {})
		print("  STOPPED #%d clip=%s stance=%s pos=%s dest=%s vel=%s pace=%.2f" % [id, watch[id].get("clip", ""), _row(id).get("stance"), slide.get("pos"), slide.get("dest"), slide.get("velocity"), float(slide.get("speed", 0.0))])
	_expect(str(watch[dog].get("clip", "")) == "idle" and str(watch[heavy].get("clip", "")) == "idle", "Both settle to idle when stopped")
	# Altitude: flyers cruise three times higher than the original 0.9 m.
	var flyer_body := _body(flyer)
	if flyer_body != null:
		print("FLYER height=%.2f" % flyer_body.position.y)
		_expect(flyer_body.position.y >= 2.6, "The flyer cruises at least 3x the original 0.9 m")
		await _shot("flyer_altitude", flyer_body.global_position + Vector3.DOWN * 1.2, Vector3(4.5, 1.0, 4.5))
	# Collision: send every guardian ground monster within 20 tiles of the hound
	# pad onto the pad's centre (inside every leash), let the pack settle, then
	# look for overlapping bodies.
	var centre := Vector2.ZERO
	var hounds := 0
	for m in _monsters():
		if str(m.get("kind", "")) == "dog" and str(m.get("ownerId", "")) == game._player_id and int(m.get("hp", 0)) > 0:
			centre += Vector2(float(m.get("x", 0)), float(m.get("y", 0)))
			hounds += 1
	var rally := Vector2i((centre / maxf(1.0, float(hounds))).round())
	var crowd := []
	for m in _monsters():
		if str(m.get("ownerId", "")) == game._player_id and int(m.get("hp", 0)) > 0 and str(m.get("kind", "")) != "flying" 				and Vector2(float(m.get("x", 0)), float(m.get("y", 0))).distance_to(Vector2(rally)) < 20.0:
			crowd.append(int(m.id))
	_order(crowd, "move", rally)
	var settle_start := Time.get_ticks_msec()
	var last_sig := ""
	var last_where := {}
	var still_since := Time.get_ticks_msec()
	while Time.get_ticks_msec() - settle_start < 20000 and Time.get_ticks_msec() - still_since < 1500:
		await _wait_ms(250)
		var sig := ""
		var where := {}
		for m in _monsters():
			if int(m.id) in crowd:
				sig += "%d,%d;" % [int(m.get("posXMilli", 0)) / 20, int(m.get("posYMilli", 0)) / 20]
				where[int(m.id)] = "%s %s (%d,%d) target (%d,%d)" % [m.kind, m.get("stance"), int(m.posXMilli), int(m.posYMilli), int(m.targetX), int(m.targetY)]
		if sig != last_sig:
			if Time.get_ticks_msec() - settle_start > 15000:
				for id in where.keys():
					if not last_where.has(id) or str(last_where[id]).split(" (")[1] != str(where[id]).split(" (")[1]:
						print("  STILL MOVING #%d %s" % [id, where[id]])
			last_sig = sig
			still_since = Time.get_ticks_msec()
		last_where = where
	var radius := {"dog": 0.42, "heavy": 0.78}
	var rows := []
	for m in _monsters():
		if int(m.id) in crowd and m.has("posXMilli"):
			rows.append(m)
	var pairs := 0
	var overlapping := 0
	var worst := 1.0
	for i in rows.size():
		for j in range(i + 1, rows.size()):
			var a: Dictionary = rows[i]
			var b: Dictionary = rows[j]
			var need: float = radius.get(str(a.kind), 0.42) + radius.get(str(b.kind), 0.42)
			var d := Vector2(float(a.posXMilli) - float(b.posXMilli), float(a.posYMilli) - float(b.posYMilli)).length() / 1000.0
			if d < need * 1.5:
				pairs += 1
				worst = minf(worst, d / need)
				if d < need * 0.8:
					overlapping += 1
					for r in [a, b]:
						print("  OVERLAP #%d %s stance=%s target=(%s,%s) tile=(%s,%s) pos=(%s,%s) stop=%s route=%d" % [int(r.id), r.kind, r.get("stance"), r.get("targetX"), r.get("targetY"), r.x, r.y, r.posXMilli, r.posYMilli, r.get("stopOnArrival"), r.get("route", []).size()])
	print("CROWD monsters=%d settled_after=%d ms touching_pairs=%d overlapping=%d worst=%.2f of body size" % [rows.size(), Time.get_ticks_msec() - settle_start, pairs, overlapping, worst])
	_expect(rows.size() >= 2 and overlapping == 0, "A settled pack keeps its bodies apart (no pair inside 80% of their radii)")
	# Measure once every rallied monster has arrived (RTS move ends in "stop").
	var t_arrive := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t_arrive < 25000:
		var walking := 0
		for id in crowd:
			if str(_row(id).get("stance", "")) == "move":
				walking += 1
		if walking == 0:
			break
		await _wait_ms(250)
	print("RALLY arrived after %d ms" % (Time.get_ticks_msec() - settle_start))
	await _wait_ms(1000)
	await _measure_jitter(crowd, "settled rally")
	var rally_world: Vector3 = view.to_global(Vector3(rally.x + 0.5, 0.0, rally.y + 0.5))
	await _shot("crowd_rally", rally_world, Vector3(0.0, 8.0, 5.0))
	await _shot("crowd_rally_side", rally_world, Vector3(5.0, 2.5, 5.0))
	# Group move: the whole settled selection gets ONE right-click 8 tiles on;
	# every unit must get there (none stops behind a mate). Aim from where the
	# pack actually settled, toward the lander: the pads sit round the build
	# zone, so that stays inside the 20-tile BuildUp leash (a click past the
	# leash is clamped to its edge by design).
	var ship_at := Vector2(float(game._hud._activity_state.get("shipX", 0)), float(game._hud._activity_state.get("shipY", 0)))
	var settled := Vector2.ZERO
	for id in crowd:
		settled += Vector2(float(_row(id).get("x", 0)), float(_row(id).get("y", 0)))
	settled /= maxf(1.0, float(crowd.size()))
	var inward := (ship_at - settled).normalized()
	if settled.distance_to(ship_at) < 8.0 + float(game._hud._activity_state.get("buildHalfExtent", 10)) + 4.0:
		inward = inward.orthogonal()
	var group_goal := Vector2i((settled + inward * 8.0).round())
	var dest := {}
	_order(crowd, "move", group_goal)
	var t_group := Time.get_ticks_msec()
	await _wait_ms(500)
	for id in crowd:
		var r := _row(id)
		dest[id] = Vector2(float(r.get("targetX", group_goal.x)), float(r.get("targetY", group_goal.y)))
	var group_walking := crowd.size()
	while Time.get_ticks_msec() - t_group < 30000 and group_walking > 0:
		await _wait_ms(250)
		group_walking = 0
		for id in crowd:
			if str(_row(id).get("stance", "")) == "move":
				group_walking += 1
	var short := []
	for id in crowd:
		var r := _row(id)
		if r.is_empty():
			continue
		var at := Vector2(float(r.get("posXMilli", 0)), float(r.get("posYMilli", 0))) / 1000.0 - Vector2(0.5, 0.5)
		var d: float = at.distance_to(dest[id])
		if str(r.get("stance", "")) == "move" or d > 5.0:
			short.append("#%d %s %s at (%.1f,%.1f) spot %s, %.1f tiles off" % [id, r.get("kind"), r.get("stance"), at.x, at.y, dest[id], d])
	print("GROUP MOVE %d units from %s to %s in %d ms, short: %s" % [crowd.size(), Vector2i(settled.round()), group_goal, Time.get_ticks_msec() - t_group, short])
	_expect(short.is_empty(), "One right-click brings the whole selected group to its destination")
	var group_world: Vector3 = view.to_global(Vector3(group_goal.x + 0.5, 0.0, group_goal.y + 0.5))
	await _shot("group_move", group_world, Vector3(0.0, 9.0, 6.0))
	_order(crowd, "stop", Vector2i.ZERO)
	await _wait_ms(800)
	# Special attacks on the player (client-trusted dev path, as the guardian's buttons send them).
	var before_dog: int = log_clips.get(dog, []).size()
	game._send_type("activityDogPounce", {"monsterId": dog, "targetId": game._player_id})
	await _wait_ms(350)
	for pair in [[dog, "dog_pounce"], [heavy, "heavy_stomp"]]:
		var body := _body(pair[0])
		if body != null:
			await _shot(pair[1], body.global_position + Vector3.UP * 0.6, (body.global_basis.x * 3.0 + Vector3.UP * 1.0) * (1.6 if pair[0] == heavy else 1.0))
	await _wait_ms(1500)
	print("CLIPS dog=%s heavy=%s" % [log_clips.get(dog, []), log_clips.get(heavy, [])])
	_expect(log_clips.get(dog, []).has("attack"), "The pounce plays the hound's attack clip")
	# Ordinary hits: send both against the nearest structure; they strike once a second.
	var target := -1
	var target_d := INF
	for row in game._hud._activity_state.get("structures", []):
		var d := Vector2(float(row.get("x", 0)), float(row.get("y", 0))).distance_to(Vector2(_row(dog).get("x", 0), _row(dog).get("y", 0)))
		if int(row.get("hp", 0)) > 0 and d < target_d:
			target_d = d
			target = int(row.id)
	print("STRUCTURE target=%d distance=%.1f" % [target, target_d])
	if target >= 0:
		game._send_type("activityMonsterCommand", {"monsterIds": [dog, heavy], "x": 0, "y": 0, "order": "attackStructure", "structureId": target})
	var t_hit := Time.get_ticks_msec()
	while target >= 0 and Time.get_ticks_msec() - t_hit < 30000 and not (log_clips.get(dog, []).has("attack_claw") and log_clips.get(heavy, []).has("attack_gore")):
		await _wait_ms(100)
	await _wait_ms(300)
	print("CLIPS dog=%s heavy=%s" % [log_clips.get(dog, []), log_clips.get(heavy, [])])
	var dog_hits: Array = log_clips.get(dog, [])
	var heavy_hits: Array = log_clips.get(heavy, [])
	if target >= 0:
		_expect(dog_hits.has("attack_claw") or heavy_hits.has("attack_gore"), "Hold-stance hits play the hit clip (claw / gore)")
	else:
		print("SKIP hold-stance hits: no structure on this map (covered by check_creature_animation)")
	for pair in [[dog, "dog_hit"], [heavy, "heavy_hit"]]:
		var body := _body(pair[0])
		if body != null:
			await _shot(pair[1], body.global_position + Vector3.UP * 0.5, (body.global_basis.x * 2.6 + body.global_basis.z * 1.2 + Vector3.UP * 1.0) * (1.6 if pair[0] == heavy else 1.0))
	# Deaths.
	for id in [dog, heavy, flyer]:
		var body := _body(id)
		if body == null:
			continue
		var kind := str(body.get_meta("monster_kind", ""))
		var focus := body.global_position + Vector3.UP * (0.5 if kind != "flying" else 0.3)
		var eye := (body.global_basis.x * 3.0 + Vector3.UP * 1.6 + body.global_basis.z * 1.0) * (1.6 if kind == "heavy" else 1.2)
		var debris_before: int = view._debris.size()
		game._send_type("activityDamageMonster", {"monsterId": id, "amount": 100000})
		var t0 := Time.get_ticks_msec()
		while is_instance_valid(body) and Time.get_ticks_msec() - t0 < 3000 and str(view._monster_animator(body).current_animation) != "death":
			_sample()
			await process_frame
		_expect(is_instance_valid(body) and str(view._monster_animator(body).current_animation) == "death", "%s plays its death clip" % kind)
		await _wait_ms(450)
		await _shot(kind + "_death_mid", focus + Vector3.DOWN * (0.5 if kind == "flying" else 0.0), eye)
		while is_instance_valid(body) and Time.get_ticks_msec() - t0 < 4000:
			await process_frame
		await _wait_ms(150)
		await _shot(kind + "_shatter", focus + Vector3.DOWN * (0.5 if kind == "flying" else 0.0), eye)
		print("DEATH %s debris %d -> %d after %d ms" % [kind, debris_before, view._debris.size(), Time.get_ticks_msec() - t0])
		_expect(view._debris.size() - debris_before > 20, "%s breaks into blocks" % kind)
		await _wait_ms(2200)
	_expect(view._debris.is_empty(), "Debris clears")
	print("monsters_live: ", failures, " failures")
	quit(0 if failures == 0 else 1)
