extends Node3D

const ConfigScript = preload("res://config/client_config.gd")
const LinkScript = preload("res://connection/dev_link.gd")
const InputScript = preload("res://input/local_input.gd")
const PredictorScript = preload("res://prediction/predictor.gd")
const LocalCollisionScript = preload("res://prediction/local_collision.gd")
const ViewScript = preload("res://presentation/temporary_view.gd")
const AudioScript = preload("res://audio/temporary_audio.gd")
const HudScript = preload("res://ui/temporary_hud.gd")
const LobbyScript = preload("res://ui/home_lobby.gd")
const MenuScript = preload("res://ui/pause_menu.gd")

var _view: Node3D
var _hud: CanvasLayer
var _lobby: CanvasLayer
var _menu
var _audio: Node
var _link: DevLink
var _predictor: Predictor
var _player_id := ""
var _world_id := "map_test"
var _host := "127.0.0.1"
var _port := 0
var _key := "slice-alpha"
var _authority := Vector2.ZERO
var _hp := 0
var _gold := 0
var _command_seq := 0
var _tick := 0
var _actors := {}
var _drops := {}
var _cells: Array = []
var _seen := {}
var _seen_drops := {}
var _satiety := 0
var _inside := false
var _shop := ""
var _shops: Array = []
var _phase := ""
var _weapon := "knife"
var _mag := 0
var _reserve := 0
var _apple := 0
var _wood := 0
var _grass := 0
var _using := ""
var _bag := false
var _errors := PackedStringArray()
var _spawn_sent := false
var _attack := false
var _aim := 0.0
var _move := Vector2.ZERO
var _next_input := 0
var _next_attack := 0
var _input_seq := 0
var _last_hp := -1
var _pan := Vector2(8, 8)
var _visual := Vector2.ZERO
var _visual_ready := false
var _terrain := ""
var _map_width := 0
var _map_height := 0

const SNAP_DISTANCE := 0.45

func _ready() -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	_lobby = LobbyScript.new()
	add_child(_lobby)
	_lobby.build()
	_lobby.start_requested.connect(_enter_from_lobby)
	_view = ViewScript.new()
	add_child(_view)
	_view.build()
	_hud = HudScript.new()
	add_child(_hud)
	_hud.build()
	_hud.visible = false
	_hud.connect_requested.connect(_on_connect_requested)
	_hud.reconnect_requested.connect(_reconnect)
	_hud.buy_requested.connect(_buy)
	_hud.use_requested.connect(_use_item)
	_audio = AudioScript.new()
	add_child(_audio)
	_audio.build()
	_predictor = PredictorScript.new()
	_menu = MenuScript.new()
	add_child(_menu)
	_menu.build()
	_menu.leave_match_requested.connect(_leave_match)
	_menu.quit_requested.connect(_quit_game)

func _enter_from_lobby() -> void:
	if _lobby == null or not _lobby.visible:
		return
	_lobby.visible = false
	_hud.visible = true
	var port_text := OS.get_environment("PIXELGAME_DEV_PORT")
	if port_text == "":
		_hud.set_status("TEMPORARY - enter host, port, key, world, then Connect")
		return
	var host := OS.get_environment("PIXELGAME_DEV_ADDR")
	if host == "":
		host = "127.0.0.1"
	var key := OS.get_environment("PIXELGAME_DEV_KEY")
	if key == "":
		key = "laptop-key"
	var world_id := OS.get_environment("PIXELGAME_WORLD")
	if world_id == "":
		world_id = "map_test"
	_attack = OS.get_environment("PIXELGAME_ATTACK") == "1"
	_aim = float(OS.get_environment("PIXELGAME_AIM"))
	_move = Vector2(float(OS.get_environment("PIXELGAME_MOVE_X")), float(OS.get_environment("PIXELGAME_MOVE_Y")))
	_begin(host, int(port_text), key, world_id)

func _leave_match() -> void:
	if _player_id != "" and _link != null:
		_send_type("leaveRoom", {})
	if _link != null:
		_link.close()
		_link.queue_free()
		_link = null
	_player_id = ""
	_hp = 0
	_last_hp = -1
	_gold = 0
	_satiety = 0
	_command_seq = 0
	_tick = 0
	_actors = {}
	_drops = {}
	_cells = []
	_shops = []
	_phase = ""
	_inside = false
	_shop = ""
	_bag = false
	_spawn_sent = false
	_errors = PackedStringArray()
	_input_seq = 0
	_visual = Vector2.ZERO
	_visual_ready = false
	_predictor = PredictorScript.new()
	var now := Time.get_ticks_msec()
	_view.show_actors({}, ConfigScript.tile_to_world(_pan.x, _pan.y), now)
	_view.show_drops({})
	_view.show_projectiles({}, now)
	_view.show_cells([])
	_view.show_bombs([])
	_hud.hide_bag()
	_hud.set_status("not connected")
	_menu.visible = false
	_hud.visible = false
	_lobby.visible = true

func _quit_game() -> void:
	get_tree().quit()

func _process(_delta: float) -> void:
	if _menu != null and _menu.visible:
		return
	if _link == null or _player_id == "":
		return
	if _hp <= 0:
		return
	var now := Time.get_ticks_msec()
	var move := InputScript.read_move()
	if move == Vector2.ZERO:
		move = _move
	var step := move
	if step.length() > 1.0:
		step = step.normalized()
	if _visual_ready:
		_visual = LocalCollisionScript.move(_visual, step, _delta, _terrain, _map_width, _map_height, _visible_cells(), _actors, _player_id, _inside, _shop, _shops)
		_view.place(_draw_point(_visual.x, _visual.y))
		_view.set_local_player_motion(step)
	_aim = _mouse_aim()
	if now >= _next_input:
		_input_seq += 1
		var dt := 0.05
		_predictor.note_input(_input_seq, move, dt)
		_send({
			"protocolVersion": 1,
			"worldId": _world_id,
			"tick": 0,
			"eventSeq": _input_seq,
			"type": "input",
			"moveX": move.x,
			"moveY": move.y,
			"aim": _aim,
			"inputSeq": _input_seq,
		})
		_next_input = now + 50
	if _attack and now >= _next_attack:
		_send_attack()
		_next_attack = now + 1000

func _input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key := event as InputEventKey
	if key.pressed and not key.echo and key.keycode == KEY_ESCAPE:
		if _lobby == null or not _lobby.visible:
			_menu.visible = not _menu.visible
		get_viewport().set_input_as_handled()
		return
	if not key.pressed or key.echo or key.keycode != KEY_F11:
		return
	var mode := DisplayServer.window_get_mode()
	if mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if _menu != null and _menu.visible:
		return
	if _link == null or _player_id == "":
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if _hp <= 0 and _phase != "Countdown":
			var tile: Vector2i = _view.tile_at(event.position)
			_send({
				"protocolVersion": 1,
				"worldId": _world_id,
				"tick": 0,
				"eventSeq": 1,
				"type": "selectSpawn",
				"x": tile.x,
				"y": tile.y,
			})
		elif _hp > 0:
			_send_attack()
		return
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var key := event as InputEventKey
	if _hp <= 0:
		return
	if key.keycode == KEY_F:
		var shop_id := "shop_0"
		if not _shops.is_empty():
			shop_id = str(_shops[0].get("id", "shop_0"))
		_send_type("shopDoorEnter", {"shopId": shop_id})
	elif key.keycode == KEY_P:
		_send_type("shopToggle", {})
	elif key.keycode == KEY_R:
		_send_type("reload", {})
	elif key.keycode == KEY_1:
		_send_type("selectWeaponSlot", {"slot": 1})
	elif key.keycode == KEY_2:
		_send_type("selectWeaponSlot", {"slot": 2})
	elif key.keycode == KEY_3:
		_send_type("selectWeaponSlot", {"slot": 3})
	elif key.keycode == KEY_TAB:
		_bag = not _bag
		if _bag:
			_hud.show_bag(_apple, _wood, _grass, _using)
		else:
			_hud.hide_bag()

func _on_connect_requested(host: String, port_text: String, key: String, world_id: String) -> void:
	if port_text == "" or world_id == "":
		_hud.set_status("port and world are required")
		return
	_begin(host, int(port_text), key, world_id)

func _reconnect() -> void:
	if _port == 0:
		return
	_player_id = ""
	_spawn_sent = false
	_begin(_host, _port, _key, _world_id)

func _begin(host: String, port: int, key: String, world_id: String) -> void:
	_host = host
	_port = port
	_key = key
	_world_id = world_id
	if _link != null:
		_link.queue_free()
	var link := LinkScript.new()
	add_child(link)
	_link = link
	link.session_ready.connect(_on_session)
	link.map_ready.connect(_on_map)
	link.vision_ready.connect(_on_vision)
	link.command_failed.connect(_on_command_failed)
	link.failed.connect(_on_failed)
	link.start(host, port, key, world_id)
	_hud.set_status("connecting %s:%s world=%s" % [host, port, world_id])

func _on_session(session: Dictionary) -> void:
	_player_id = str(session.get("playerId", ""))
	_hud.set_status("connected %s - click open ground to spawn" % _player_id)
	if bool(session.get("secure", false)):
		_on_failed("not_a_security_scheme")
		return
	if _spawn_sent:
		return
	var spawn_x := OS.get_environment("PIXELGAME_SPAWN_X")
	var spawn_y := OS.get_environment("PIXELGAME_SPAWN_Y")
	if spawn_x == "" or spawn_y == "":
		return
	_spawn_sent = true
	_send({
		"protocolVersion": 1,
		"worldId": _world_id,
		"tick": 0,
		"eventSeq": 1,
		"type": "selectSpawn",
		"x": int(spawn_x),
		"y": int(spawn_y),
	})
	if OS.get_environment("PIXELGAME_PROBE") == "1":
		_send({
			"protocolVersion": 1,
			"worldId": _world_id,
			"tick": 0,
			"eventSeq": 1,
			"type": "input",
			"moveX": 1.0,
			"moveY": 0.0,
			"aim": 0.0,
			"x": 99,
		})
		_send({
			"protocolVersion": 1,
			"worldId": _world_id,
			"tick": 0,
			"eventSeq": 1,
			"type": "attack",
			"weaponId": "knife",
		})

func _on_map(map_data: Dictionary) -> void:
	_map_width = int(map_data.get("width", 0))
	_map_height = int(map_data.get("height", 0))
	_terrain = str(map_data.get("tiles", ""))
	_view.show_map(_map_width, _map_height, _terrain)
	_pan = Vector2(float(_map_width if _map_width > 0 else 16) * 0.5, float(_map_height if _map_height > 0 else 16) * 0.5)

func _on_vision(vision: Dictionary) -> void:
	if bool(vision.get("full", false)):
		_actors = {}
		_drops = {}
	for gone in vision.get("dropLeaves", []):
		_drops.erase(str(gone))
	for drop in vision.get("drops", []):
		var drop_id := str(drop.get("id", ""))
		_drops[drop_id] = drop
		_seen_drops[drop_id] = true
	for gone in vision.get("actorLeaves", []):
		_actors.erase(str(gone))
	for actor in vision.get("actors", []):
		var actor_id := str(actor.get("id", ""))
		_actors[actor_id] = actor
		_seen[actor_id] = true
	if not _actors.has(_player_id):
		if bool(vision.get("full", false)):
			_on_failed("missing_actor")
		return
	var actor: Dictionary = _actors[_player_id]
	_inside = bool(vision.get("viewerInside", false))
	_shop = str(vision.get("viewerShop", ""))
	_shops = vision.get("shops", [])
	_phase = str(vision.get("viewerPhase", ""))
	_weapon = str(vision.get("viewerWeapon", "knife"))
	_mag = int(vision.get("viewerMag", 0))
	_reserve = int(vision.get("viewerReserve", 0))
	_apple = int(vision.get("viewerApple", 0))
	_wood = int(vision.get("viewerWood", 0))
	_grass = int(vision.get("viewerGrass", 0))
	_using = str(vision.get("viewerUse", ""))
	var server_pos := Vector2(float(actor["x"]), float(actor["y"]))
	_predictor.confirm(server_pos, int(vision.get("ackInput", 0)))
	var next_hp := int(actor.get("hp", 0))
	if next_hp <= 0 or not _visual_ready:
		_visual = server_pos
		_visual_ready = next_hp > 0
	elif server_pos.distance_to(_visual) > SNAP_DISTANCE:
		_visual = server_pos
	var shown := _visual
	var mapped: Vector3 = _draw_point(shown.x, shown.y)
	var now := Time.get_ticks_msec()
	var others := {}
	for actor_id in _actors.keys():
		if str(actor_id) == _player_id:
			continue
		var other: Dictionary = _actors[actor_id]
		if int(other.get("hp", 0)) <= 0:
			continue
		others[str(actor_id)] = _draw_point(float(other["x"]), float(other["y"]))
	var drop_points := {}
	for drop_id in _drops.keys():
		var drop: Dictionary = _drops[drop_id]
		drop_points[str(drop_id)] = ConfigScript.tile_to_world(float(drop["x"]), float(drop["y"]))
	var shots := {}
	for shot in vision.get("projectiles", []):
		shots[str(shot.get("id", ""))] = ConfigScript.tile_to_world(float(shot.get("x", 0)), float(shot.get("y", 0)))
	_view.show_drops(drop_points)
	_cells = vision.get("cells", [])
	_view.show_cells(_cells)
	_view.show_bombs(vision.get("resourceBombs", []))
	_view.show_projectiles(shots, now)
	if _hp <= 0:
		if _menu == null or not _menu.visible:
			var pan := InputScript.read_move()
			_pan += pan * 0.15
		_view.show_actors(others, ConfigScript.tile_to_world(_pan.x, _pan.y), now)
	else:
		_view.show_actors(others, mapped, now)
	_authority = shown
	if _last_hp > 0 and next_hp < _last_hp:
		_audio.beep(180.0 if next_hp <= 0 else 440.0)
	_last_hp = next_hp
	_hp = next_hp
	_gold = int(vision.get("viewerGold", 0))
	_satiety = int(vision.get("viewerSatiety", 0))
	_view.show_shops(_shops)
	_command_seq = int(vision.get("commandSeq", 0))
	_tick = int(vision.get("tick", 0))
	var note := ""
	if _errors.size() > 0:
		note = _errors[_errors.size() - 1]
	_hud.show_authority(_player_id, shown.x, shown.y, _tick, _hp, _gold, _satiety, _shop, _inside, note, _phase, _weapon, _mag, _reserve)
	if _bag:
		_hud.show_bag(_apple, _wood, _grass, _using)
	_write_proof()

func _visible_cells() -> Array:
	# Cells are only delivered with the latest vision packet. Keep this cache
	# separate from terrain because cells can be destroyed while the map does not.
	return _cells

func _on_command_failed(code: String) -> void:
	if not _errors.has(code):
		_errors.append(code)
	_hud.set_status("server says %s" % code)
	_write_proof()

func _on_failed(code: String) -> void:
	_hud.set_status("connection %s - use Reconnect" % code)
	_write_proof()
	if OS.get_environment("PIXELGAME_PROOF") != "":
		get_tree().quit(0)

func _draw_point(x: float, y: float) -> Vector3:
	if _inside:
		for shop in _shops:
			if str(shop.get("id", "")) == _shop:
				x += float(shop.get("x", 0))
				y += float(shop.get("y", 0))
				break
	return ConfigScript.tile_to_world(x, y)

func _mouse_aim() -> float:
	var ground: Vector3 = _view.ground_point(get_viewport().get_mouse_position())
	var origin := _draw_point(_authority.x, _authority.y)
	return atan2(ground.z - origin.z, ground.x - origin.x)

func _send_attack() -> void:
	_send({
		"protocolVersion": 1,
		"worldId": _world_id,
		"tick": 0,
		"eventSeq": 1,
		"type": "attack",
		"aim": _mouse_aim(),
	})

func _send_type(kind: String, extra: Dictionary) -> void:
	var body := {
		"protocolVersion": 1,
		"worldId": _world_id,
		"tick": 0,
		"eventSeq": 1,
		"type": kind,
	}
	for key in extra.keys():
		body[key] = extra[key]
	_send(body)

func _buy(item_id: String) -> void:
	_send_type("shopBuy", {"itemId": item_id})

func _use_item(item_id: String) -> void:
	_send_type("useItem", {"itemType": item_id})

func _send(body: Dictionary) -> void:
	if _link == null:
		return
	_link.send_line(JSON.stringify(body))

func _write_proof() -> void:
	var path := OS.get_environment("PIXELGAME_PROOF")
	if path == "":
		return
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return
	var seen := PackedStringArray()
	var seen_hp := PackedStringArray()
	var seen_drops := PackedStringArray()
	var current := PackedStringArray()
	for actor_id in _seen.keys():
		if str(actor_id) == _player_id:
			continue
		seen.append(str(actor_id))
		if _actors.has(actor_id):
			seen_hp.append("%s:%s" % [str(actor_id), int(_actors[actor_id].get("hp", 0))])
	for drop_id in _seen_drops.keys():
		seen_drops.append(str(drop_id))
	for actor_id in _actors.keys():
		if str(actor_id) != _player_id:
			current.append(str(actor_id))
	seen.sort()
	seen_hp.sort()
	seen_drops.sort()
	current.sort()
	file.store_string("playerId=%s\nx=%s\ny=%s\nhp=%s\ngold=%s\nsatiety=%s\ninside=%s\nshop=%s\ntick=%s\ncommandSeq=%s\nseen=%s\ncurrent=%s\nseenHp=%s\nseenDrops=%s\nerrors=%s\n" % [
		_player_id, _authority.x, _authority.y, _hp, _gold, _satiety, _inside, _shop, _tick, _command_seq, ",".join(seen), ",".join(current), ",".join(seen_hp), ",".join(seen_drops), ",".join(_errors)
	])
	file.close()
