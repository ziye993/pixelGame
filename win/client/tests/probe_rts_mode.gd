extends SceneTree
## Probe: RTS mode (Guardian, top-down camera, ` releases the cursor) against the running
## local server (PixelGameServer.exe on 17660, quick play enters as Guardian with a squad).
## Feeds the same InputEvents the player would make into main.gd's RTS entry point
## (_handle_rts_input) and prints RTS lines: toggle rules, box/click selection, smart
## right-click move that stops on arrival, stop, patrol, shift-queue, groups, camera pan.
## Screenshots go to records/rts_mode/.
##   PIXELGAME_CHECK=res://tests/probe_rts_mode.gd godot --path client --script res://tests/run_check.gd

var game: Node
var shots := "res://../records/rts_mode/"

func _initialize() -> void:
	call_deferred("_run")

func _wait_frames(count: int) -> void:
	for f in count:
		await process_frame

func _wait_ms(ms: int) -> void:
	var until := Time.get_ticks_msec() + ms
	while Time.get_ticks_msec() < until:
		await process_frame

func _key(code: Key, shift := false, ctrl := false) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		event.shift_pressed = shift
		event.ctrl_pressed = ctrl
		game._handle_rts_input(event)

func _button(index: MouseButton, at: Vector2, pressed: bool, shift := false, ctrl := false) -> bool:
	var event := InputEventMouseButton.new()
	event.button_index = index
	event.position = at
	event.global_position = at
	event.pressed = pressed
	event.shift_pressed = shift
	event.ctrl_pressed = ctrl
	return game._handle_rts_input(event)

func _motion(at: Vector2, relative: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = at
	event.relative = relative
	game._handle_rts_input(event)

func _click(index: MouseButton, at: Vector2, shift := false, ctrl := false) -> void:
	_button(index, at, true, shift, ctrl)
	_button(index, at, false, shift, ctrl)

func _monster(id: int) -> Dictionary:
	for monster in game._hud._activity_state.get("monsters", []):
		if int(monster.get("id", -1)) == id:
			return monster
	return {}

func _tile_screen(tile: Vector2) -> Vector2:
	return game._view.world_to_screen(Vector3(tile.x + 0.5, 0.0, tile.y + 0.5))

func _shot(name: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(shots))
	root.get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(shots + name))

func _run() -> void:
	for pair in [["PIXELGAME_CANONICAL_DEV_LAUNCH", "1"], ["PIXELGAME_DEV_ADDR", "127.0.0.1"], ["PIXELGAME_DEV_PORT", "17660"],
			["PIXELGAME_DEV_KEY", "slice-alpha"], ["PIXELGAME_WORLD", "map_20260731_121503"]]:
		OS.set_environment(pair[0], pair[1])
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	var started := Time.get_ticks_msec()
	while not game._world_ready and Time.get_ticks_msec() - started < 30000:
		await process_frame
	await _wait_frames(120)
	var view = game._view
	print("RTS guardian=%s first_person=%s top_down=%s" % [game._is_local_guardian(game._hud._activity_state), view.first_person, view.top_down_view])
	if view.top_down_view:
		view.toggle_top_down()
	_key(KEY_QUOTELEFT)
	print("RTS toggle outside top-down: rts=%s status=%s" % [game._rts_mode, game._hud.readout.text])
	view.toggle_top_down() # what F6 does
	await _wait_frames(30)
	_key(KEY_QUOTELEFT)
	await _wait_frames(10)
	print("RTS toggle in top-down: rts=%s view.rts=%s mouse_mode=%s overlay=%s movement=%s" % [game._rts_mode, view.rts_mode, Input.mouse_mode, game._rts_overlay.visible, game._read_movement()])

	# Centre the camera on the squad so it is all on screen.
	var owned: Array = game._rts_owned()
	var sum := Vector2.ZERO
	for monster in owned:
		sum += Vector2(float(monster.x) + 0.5, float(monster.y) + 0.5)
	view.focus_rts_tile(game._visual) # the seeded squad stands beside the Guardian
	await _wait_frames(20)
	var on_screen := []
	var lo := Vector2.INF
	var hi := -Vector2.INF
	var screen_rect: Rect2 = root.get_viewport().get_visible_rect()
	for monster in owned:
		var at: Vector2 = game._rts_screen_of(monster)
		if screen_rect.has_point(at):
			on_screen.append(int(monster.id))
			lo = lo.min(at)
			hi = hi.max(at)
	var act: Dictionary = game._hud._activity_state
	print("RTS owned=%d on_screen=%d phase=%s ship=(%s,%s) keys=%s" % [owned.size(), on_screen.size(), act.get("phase"), act.get("shipX"), act.get("shipY"), act.keys()])

	# Box-select everything on screen.
	_button(MOUSE_BUTTON_LEFT, lo - Vector2(25, 25), true)
	_motion(hi + Vector2(25, 25), hi - lo + Vector2(50, 50))
	await _shot("01_box_drag.png")
	_button(MOUSE_BUTTON_LEFT, hi + Vector2(25, 25), false)
	await _wait_frames(5)
	print("RTS box select: selected=%d of on_screen=%d" % [game._selected_guardian_monsters.size(), on_screen.size()])
	await _shot("02_box_selected.png")

	# Click one dog; Ctrl+click it for all dogs on screen; click empty ground to clear.
	var dog := {}
	for monster in owned:
		if monster.kind == "dog" and on_screen.has(int(monster.id)):
			dog = monster
			break
	var dog_id := int(dog.get("id", -1))
	_click(MOUSE_BUTTON_LEFT, game._rts_screen_of(dog))
	print("RTS click dog %d: selection=%s" % [dog_id, game._selected_guardian_monsters])
	_click(MOUSE_BUTTON_LEFT, game._rts_screen_of(dog), false, true)
	var dogs_on_screen := 0
	for monster in owned:
		if monster.kind == "dog" and on_screen.has(int(monster.id)):
			dogs_on_screen += 1
	print("RTS ctrl+click dog: selected=%d dogs_on_screen=%d" % [game._selected_guardian_monsters.size(), dogs_on_screen])
	_click(MOUSE_BUTTON_LEFT, Vector2(screen_rect.size.x * 0.5, 60))
	print("RTS click empty ground: selection=%s" % [game._selected_guardian_monsters])
	_key(KEY_S)
	print("RTS S with no selection sends nothing: status=%s" % [game._hud.readout.text])

	# During BuildUp each kind only walks within 20 tiles of its pad and never into the base
	# perimeter; the flyers' pad is this corner, so the movement orders below use a flyer.
	# First, a dog sent at the ship is stopped by the perimeter and idles instead of hanging.
	var ship := Vector2(float(act.get("shipX", 0)), float(act.get("shipY", 0)))
	_click(MOUSE_BUTTON_LEFT, game._rts_screen_of(dog))
	view.focus_rts_tile(ship)
	await _wait_frames(5)
	_click(MOUSE_BUTTON_RIGHT, _tile_screen(ship))
	var blocked := {}
	for i in 170:
		await _wait_ms(500)
		blocked = _monster(dog_id)
		if blocked.get("stance") == "stop":
			break
	print("RTS dog RMB on the ship = attack-ship move %s (BuildUp keeps dogs within 20 tiles of their pad, half %s): reaches (%s,%s) stance=%s" % [ship, act.get("buildHalfExtent"), blocked.get("x"), blocked.get("y"), blocked.get("stance")])
	view.focus_rts_tile(game._visual)
	await _wait_frames(5)
	for monster in owned:
		if monster.kind == "flying" and on_screen.has(int(monster.id)):
			dog = monster
			break
	dog_id = int(dog.get("id", -1))
	print("RTS mover: %s %d at (%s,%s)" % [dog.get("kind"), dog_id, dog.get("x"), dog.get("y")])
	# Select it, Ctrl+1, then right-click ground 4 tiles east: it walks there and stops.
	_click(MOUSE_BUTTON_LEFT, game._rts_screen_of(dog))
	_key(KEY_1, false, true)
	_click(MOUSE_BUTTON_LEFT, Vector2(screen_rect.size.x * 0.5, 60))
	_key(KEY_1)
	print("RTS group 1 recall: selection=%s groups=%s" % [game._selected_guardian_monsters, game._control_groups])
	var start := Vector2i(int(dog.x), int(dog.y))
	var goal := start + Vector2i(4, 0)
	var goal_screen := _tile_screen(Vector2(goal))
	_click(MOUSE_BUTTON_RIGHT, goal_screen)
	await _shot("03_move_marker.png")
	await _wait_ms(5000)
	var arrived := _monster(dog_id)
	await _wait_ms(3000)
	var later := _monster(dog_id)
	print("RTS RMB move: from %s goal %s -> at %s after 5 s (stance %s), at %s after 8 s (stance %s)" % [start, goal, Vector2i(int(arrived.x), int(arrived.y)), arrived.get("stance"), Vector2i(int(later.x), int(later.y)), later.get("stance")])

	# Patrol between here and 3 tiles south: positions over time should bounce.
	_key(KEY_P)
	var here := Vector2i(int(later.x), int(later.y))
	_click(MOUSE_BUTTON_LEFT, _tile_screen(Vector2(here + Vector2i(0, 3))))
	await _wait_ms(300) # route ends count as reached on entering the tile (existing waypoint rule)
	print("RTS patrol order: route=%s index=%s" % [_monster(dog_id).get("route"), _monster(dog_id).get("routeIndex")])
	var trace := []
	for i in 10:
		await _wait_ms(1000)
		var m := _monster(dog_id)
		trace.append(Vector2i(int(m.x), int(m.y)))
	print("RTS patrol %s <-> %s trace=%s" % [here, here + Vector2i(0, 3), trace])

	# S stops it; then Shift+RMB queue two points: it visits both and stops.
	_key(KEY_S)
	await _wait_ms(1500)
	var stopped := _monster(dog_id)
	var base := Vector2i(int(stopped.x), int(stopped.y))
	_click(MOUSE_BUTTON_RIGHT, _tile_screen(Vector2(base + Vector2i(3, 0))), true)
	_click(MOUSE_BUTTON_RIGHT, _tile_screen(Vector2(base + Vector2i(3, 3))), true)
	var queue_trace := []
	for i in 9:
		await _wait_ms(1000)
		var m := _monster(dog_id)
		queue_trace.append(Vector2i(int(m.x), int(m.y)))
	print("RTS stop then shift-queue from %s via %s to %s: trace=%s stance=%s" % [base, base + Vector2i(3, 0), base + Vector2i(3, 3), queue_trace, _monster(dog_id).get("stance")])

	# Camera: middle-drag and arrow-key pan move the focus; Space centres on the body.
	var before: Vector2 = view.rts_focus_tile()
	_button(MOUSE_BUTTON_MIDDLE, Vector2(400, 300), true)
	_motion(Vector2(300, 300), Vector2(-100, 0))
	_button(MOUSE_BUTTON_MIDDLE, Vector2(300, 300), false)
	var dragged: Vector2 = view.rts_focus_tile()
	game._update_rts(0.5, true) # no edge / arrows held: no pan
	var idle_pan: Vector2 = view.rts_focus_tile()
	_key(KEY_SPACE)
	print("RTS camera: focus %s -> middle-drag left 100 px %s -> idle %s -> Space %s (body %s)" % [before, dragged, idle_pan, view.rts_focus_tile(), game._visual])

	# A then left-click ground = attack-move order; Esc cancels an armed command.
	_key(KEY_A)
	var armed: StringName = game._rts_target
	_key(KEY_ESCAPE)
	print("RTS A armed=%s, after Esc armed='%s'" % [armed, game._rts_target])

	_key(KEY_QUOTELEFT)
	await _wait_frames(5)
	print("RTS toggle off: rts=%s view.rts=%s overlay=%s top_down=%s" % [game._rts_mode, view.rts_mode, game._rts_overlay.visible, view.top_down_view])
	print("RTS errors=%s" % [game._errors])
	quit(0)
