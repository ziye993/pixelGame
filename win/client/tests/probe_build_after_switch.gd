extends SceneTree
## Probe: build placement before and after a weapon switch mid-placement (main.gd harness).
##   PIXELGAME_CHECK=res://tests/probe_build_after_switch.gd godot --path client --script res://tests/run_check.gd

class FocusGame extends "res://main.gd":
	func _world_input_has_focus() -> bool:
		return true
	func _world_pointer_is_captured() -> bool:
		return true

class RecordingLink extends DevLink:
	var commands: Array[Dictionary] = []
	func send_line(line: String) -> void:
		commands.append(JSON.parse_string(line))

var _viewport := SubViewport.new()
var _game: FocusGame
var _link := RecordingLink.new()

func _initialize() -> void:
	call_deferred("run")

func _state(tag: String) -> void:
	var preview: Node3D = _game._view._build_preview
	print("BUILD %-28s weapon %-26s blueprint %-8s placement %s preview %s wheel %s mouse %d sent %s" % [tag, _game._weapon, _game._building_blueprint,
		{"kind": _game._displayed_placement.get("kind", ""), "valid": _game._displayed_placement.get("valid", false)},
		is_instance_valid(preview) and preview.visible, _game._hud.build_wheel.visible, Input.mouse_mode, _link.commands.map(func(c): return c.get("type", "?"))])

func _tick() -> void:
	_game._process(0.016)
	await process_frame

func _click(button: MouseButton, pressed: bool, at := Vector2(480, 270)) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.pressed = pressed
	e.position = at
	e.global_position = at
	_viewport.push_input(e)

func _key(code: Key) -> void:
	for pressed in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = pressed
		_viewport.push_input(e)

func _wheel_pick(tag: String) -> void:
	_click(MOUSE_BUTTON_RIGHT, true)
	await _tick()
	var wheel: Control = _game._hud.build_wheel
	var pick := Vector2(-1, -1)
	var reason := ""
	for r in [60.0, 80.0, 100.0, 120.0, 140.0]:
		for a in 72:
			var p: Vector2 = wheel.global_position + wheel.size * 0.5 + Vector2.from_angle(a * TAU / 72.0) * r
			var i: int = wheel.index_at(p)
			if i >= 0 and str(wheel.IDS[i]) == "wall":
				pick = p
				reason = wheel.unavailable_reason_at(p)
	print("BUILD wheel %s visible %s pick %s reason '%s' centre %s size %s" % [tag, wheel.visible, pick, reason, wheel.global_position, wheel.size])
	_click(MOUSE_BUTTON_RIGHT, false, pick)
	await _tick()
	_state(tag)

const MAP_PATH := "res://../assets/maps/map_20260731_121503.png"
const CELL_KINDS := {"808080": "brick", "abffb5": "grass", "1b5e20": "tree", "c46a2d": "iron", "8d6e63": "crate"}

func _load_map() -> Dictionary:
	var image := Image.load_from_file(ProjectSettings.globalize_path(MAP_PATH))
	var tiles := ""
	var cells: Array = []
	for y in image.get_height():
		for x in image.get_width():
			var hex := image.get_pixel(x, y).to_html(false).to_lower()
			var code := "0"
			if hex == "000000":
				code = "1"
			elif hex == "2196f3":
				code = "2"
			elif CELL_KINDS.has(hex):
				cells.append({"x": x, "y": y, "kind": CELL_KINDS[hex]})
			tiles += code
	return {"width": image.get_width(), "height": image.get_height(), "tiles": tiles, "cells": cells}

func _open_tile(map: Dictionary, near: Vector2i) -> Vector2i:
	var occupied := {}
	for cell in map.cells:
		occupied[Vector2i(cell.x, cell.y)] = true
	for radius in 40:
		for dy in range(-radius, radius + 1):
			for dx in range(-radius, radius + 1):
				var tile := near + Vector2i(dx, dy)
				var index := tile.y * int(map.width) + tile.x
				if index >= 0 and index < str(map.tiles).length() and str(map.tiles)[index] == "0" and not occupied.has(tile):
					var clear := true
					for oy in range(-2, 3):
						for ox in range(-2, 3):
							if occupied.has(tile + Vector2i(ox, oy)):
								clear = false
					if clear:
						return tile
	return near

var OTHER := OS.get_environment("PROBE_OTHER") if not OS.get_environment("PROBE_OTHER").is_empty() else "activity_engineer_laser"
var ANIMATE := OS.get_environment("PROBE_ANIMATE") == "1"
var MODE := OS.get_environment("PROBE_MODE")

func run() -> void:
	_viewport.size = Vector2i(960, 540)
	root.add_child(_viewport)
	_game = FocusGame.new()
	_viewport.add_child(_game)
	_game.set_process(false)
	_game._menu.cue_requested.disconnect(_game._audio.play_ui)
	_game.add_child(_link)
	_game._link = _link
	_game._lobby.hide()
	_game._hud.show()
	_game._player_id = "builder"
	_game._world_ready = true
	_game._map_ready = true
	_game._visual_ready = true
	_game._hp = 100
	_game._phase = "Alive"
	_game._client_pose = true
	_game._hud._activity_state = {"phase": "buildUp", "constructionAllowed": true, "supply": 500, "structures": [], "blueprints": {}, "unlocked": ["wall", "machineGun"], "players": {"builder": {"profession": "engineer"}}}
	_game._inventory = {"slot": 2, "primary": "activity_engineer_laser", "secondary": "activity_engineer_builder", "weapon": "activity_engineer_builder", "mag": 40, "reserve": 40}
	_game._hud.bag.observe_weapon_slots(_game._inventory)
	_game._weapon = "activity_engineer_builder"
	var map := _load_map()
	_game._view.show_map(int(map.width), int(map.height), str(map.tiles))
	_game._view.show_cells(map.cells)
	_game._map_width = int(map.width)
	_game._map_height = int(map.height)
	_game._terrain = str(map.tiles)
	_game._cells = map.cells
	var tile := _open_tile(map, Vector2i(int(map.width) / 2, int(map.height) / 2))
	_game._visual = Vector2(tile.x + 0.5, tile.y + 0.5)
	_game._hud._activity_state["shipX"] = tile.x
	_game._hud._activity_state["shipY"] = tile.y + 6
	_game._view.place(Vector3(tile.x + 0.5, 0.0, tile.y + 0.5))
	_game._view.set_first_person(true, OS.get_environment("PROBE_VIEW") == "shoulder")
	_game._view.first_person_pitch = -0.6
	_game._view.set_local_weapon("activity_engineer_builder")
	for f in 3:
		await _tick()
	await _wheel_pick("first pick")
	_link.commands.clear()
	_click(MOUSE_BUTTON_LEFT, true); _click(MOUSE_BUTTON_LEFT, false)
	await _tick()
	_state("click to place (before)")
	_link.commands.clear()
	if MODE == "wheel":
		# Switch while the wheel is open (right button still held), then let go.
		var at0: Vector2 = _game._visual
		_game._drill_strafe = true
		for f in 10:
			await _tick()
		_game._drill_strafe = false
		print("BUILD moved without wheel %.3f m" % at0.distance_to(_game._visual))
		_click(MOUSE_BUTTON_RIGHT, true)
		await _tick()
		_state("wheel open")
		var at: Vector2 = _game._visual
		_game._drill_strafe = true
		for f in 10:
			await _tick()
		_game._drill_strafe = false
		print("BUILD moved under wheel %.3f m in 10 ticks, wheel still %s" % [at.distance_to(_game._visual), _game._hud.build_wheel.visible])
		_key(KEY_1)
		await _tick()
		_state("pressed 1 under wheel")
		_click(MOUSE_BUTTON_RIGHT, false)
		await _tick()
		_state("released right")
	elif MODE == "construct":
		# The placed blueprint is now a structure under construction; hold to build, then switch.
		_game._hud._activity_state["structures"] = [{"id": 7, "kind": "wall", "x": int(_game._displayed_placement.origin.x), "y": int(_game._displayed_placement.origin.y), "z": 0, "hp": 10, "complete": false, "supplied": 0}]
		_game._building_blueprint = ""
		_game._update_build_preview()
		_game._view.show_activity(_game._hud._activity_state)
		for f in 3:
			await _tick()
		print("BUILD aimed id ", _game._aimed_activity_id(false))
		_click(MOUSE_BUTTON_LEFT, true)
		await _tick()
		_state("hold to construct (before)")
		_key(KEY_1)
		await _tick()
		_click(MOUSE_BUTTON_LEFT, false)
		_state("pressed 1 while building")
	else:
		_key(KEY_1)
		await _tick()
		_state("pressed 1")
	_game._weapon = OTHER
	_game._inventory["slot"] = 1
	_game._hud.bag.observe_weapon_slots(_game._inventory)
	_game._view.set_local_weapon(OTHER, ANIMATE)
	for f in 3:
		await _tick()
	_state("on laser")
	_key(KEY_2)
	await _tick()
	_state("pressed 2")
	_game._weapon = "activity_engineer_builder"
	_game._inventory["slot"] = 2
	_game._hud.bag.observe_weapon_slots(_game._inventory)
	_game._view.set_local_weapon("activity_engineer_builder", ANIMATE)
	for f in 3:
		await _tick()
	_state("back on builder")
	if MODE == "construct":
		_link.commands.clear()
		_game._next_melee_ms = 0
		print("BUILD aimed id ", _game._aimed_activity_id(false))
		_click(MOUSE_BUTTON_LEFT, true)
		await _tick()
		_state("hold to construct (after)")
		_click(MOUSE_BUTTON_LEFT, false)
	else:
		_link.commands.clear()
		_click(MOUSE_BUTTON_LEFT, true); _click(MOUSE_BUTTON_LEFT, false)
		await _tick()
		_state("click, no re-pick")
		await _wheel_pick("pick after switch")
		_link.commands.clear()
		_click(MOUSE_BUTTON_LEFT, true); _click(MOUSE_BUTTON_LEFT, false)
		await _tick()
		_state("click to place (after)")
	quit(0)
