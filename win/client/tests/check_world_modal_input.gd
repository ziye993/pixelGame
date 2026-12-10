extends SceneTree

const POINT := Vector2(790, 355)

class FocusGame extends "res://main.gd":
	var synthetic_focus := true
	var synthetic_capture := true

	func _world_input_has_focus() -> bool:
		return synthetic_focus

	func _world_pointer_is_captured() -> bool:
		return synthetic_capture

class RecordingLink extends DevLink:
	var commands: Array[Dictionary] = []

	func send_line(line: String) -> void:
		commands.append(JSON.parse_string(line))

var _viewport := SubViewport.new()
var _game: FocusGame
var _link := RecordingLink.new()
var _failures := 0
var _initial_epoch := 0

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	_viewport.size = Vector2i(960, 540)
	root.add_child(_viewport)
	_game = FocusGame.new()
	_viewport.add_child(_game)
	_game.set_process(false)
	_game._view.set_process(false)
	_game._menu.cue_requested.disconnect(_game._audio.play_ui)
	_game.add_child(_link)
	_game._link = _link
	_game._lobby.hide()
	_game._hud.show()
	_game._player_id = "input-check"
	_game._world_ready = true
	_game._map_ready = true
	_game._hp = 100
	_game._phase = "Alive"
	_game._client_pose = true
	_game._mag = 12
	_game._inventory = {"slot": 1, "primary": "rifle", "weapon": "rifle", "mag": 12, "reserve": 30}
	_game._hud.bag.observe_weapon_slots(_game._inventory)
	_game._view.set_first_person(true, true)
	await process_frame
	_key(KEY_F)
	_expect(_link.commands.size() == 1 and _link.commands[0].type == "shopDoorEnter", "The fixture must deliver allowed unhandled input to the world.")
	for repeat in 5:
		_pause_sequence()
		_bag_sequence()
		_loot_sequence([KEY_F, KEY_TAB, KEY_ESCAPE][repeat % 3])
		_activity_sequence(KEY_F if repeat % 2 == 0 else KEY_ESCAPE)
		_build_wheel_sequence()
		_focus_sequence()
	_check_shop_counter()
	_check_activity_diagnostics()
	await _check_interrupted_melee()
	_check_rebound_actions()
	_check_rebound_jump_and_weapon_slots()
	_viewport.queue_free()
	await process_frame
	if _failures == 0:
		print("WORLD_MODAL_INPUT_OK cases=31")
	quit(0 if _failures == 0 else 1)

func _start_case() -> void:
	_game.synthetic_focus = true
	_game.synthetic_capture = true
	_game._menu.close()
	_game._close_bag()
	_game._loot_panel.dismiss()
	_game._hud.activity_panel.hide()
	_game._hud.hide_build_wheel()
	_game._weapon = "rifle"
	# Seed pending gestures so the boundary is exercised before an extra process tick.
	_game._held_fire_weapon = "rifle"
	_game._package_target = 41
	_game._build_target = 42
	_game._turret_trigger = true
	_game._medic_trigger = true
	_game._guardian_order_start = POINT
	_game._guardian_selection_start = POINT
	_game._view.set_free_look(false)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_link.commands.clear()
	_initial_epoch = _game._world_input_epoch

func _pause_sequence() -> void:
	_start_case()
	_key(KEY_ESCAPE)
	_expect(_game._menu.visible and _gestures_clear(), "Esc must immediately open pause and cancel held world actions.")
	_game._menu._show_page("settings")
	_click_twice()
	_key(KEY_F)
	_key(KEY_ESCAPE)
	_expect(_game._menu.visible and _game._menu._page == "menu", "Esc must return from settings to pause before resuming gameplay.")
	_key(KEY_ESCAPE)
	_expect(not _game._menu.visible and _gestures_clear() and _link.commands.is_empty(), "Closing pause in the same frame must leave no held action or transmitted click.")

func _bag_sequence() -> void:
	_start_case()
	_key(KEY_TAB)
	_expect(_game._bag and _gestures_clear(), "Tab must open the bag and synchronously clear world actions.")
	_key(KEY_F)
	_key(KEY_R)
	_key(KEY_ENTER)
	_click_twice()
	_key(KEY_TAB)
	_expect(not _game._bag and _gestures_clear() and _link.commands.is_empty(), "The bag must consume underlying world commands, including a double click.")

func _loot_sequence(key: Key) -> void:
	_start_case()
	_game._loot_panel.present("box-fixture", {"revision": 1}, _game._inventory)
	_key(key)
	_expect(not _game._loot_panel.visible and not _game._menu.visible and not _game._bag and _gestures_clear() and _link.commands.is_empty(), "F, Tab or Escape must close loot without routing to the world or another panel.")

func _activity_sequence(key: Key) -> void:
	_start_case()
	_game._hud.activity_panel.show()
	_game._hud.shop_prompt.show()
	_game._process(0.0)
	_expect(not _game._hud.shop_prompt.visible, "The unrelated world shop prompt must stay behind the activity panel.")
	_click_twice()
	_key(key)
	_expect(not _game._hud.activity_panel.visible and not _game._menu.visible and _gestures_clear() and _link.commands.is_empty(), "Activity panel close must only affect the top panel and cancel prior gestures.")

func _check_activity_diagnostics() -> void:
	_start_case()
	var key := "PIXELGAME_CANONICAL_DEV_LAUNCH"
	var existed := OS.has_environment(key)
	var previous := OS.get_environment(key)
	OS.set_environment(key, "1")
	_game._hud.activity_panel.show()
	_key(KEY_F3)
	_expect(_game._hud.diagnostics_visible() and _game._hud.activity_panel._tab_buttons["developer"].visible,
		"The live developer shortcut must expose the activity diagnostics tab.")
	_key(KEY_F)
	_expect(not _game._hud.activity_panel.visible and _link.commands.is_empty(),
		"F must close the activity panel with diagnostics visible without sending a world command.")
	_key(KEY_F3)
	if existed:
		OS.set_environment(key, previous)
	else:
		OS.unset_environment(key)

func _build_wheel_sequence() -> void:
	_start_case()
	_game._weapon = "activity_engineer_builder"
	_game._hud.show_build_wheel(_viewport.size * 0.5)
	_key(KEY_F)
	_key(KEY_R)
	_click_twice()
	_key(KEY_ESCAPE)
	_expect(not _game._hud.build_wheel.visible and not _game._menu.visible and _gestures_clear() and _link.commands.is_empty(), "The build wheel must block gameplay keys/clicks and consume its own Escape.")
	# A weapon slot key under the wheel switches weapons and closes the wheel.
	_start_case()
	var fixture_inventory: Dictionary = _game._inventory
	_game._hud.bag.observe_weapon_slots({"slot": 2, "primary": "rifle", "secondary": "activity_engineer_builder"})
	_game._weapon = "activity_engineer_builder"
	_game._hud.show_build_wheel(_viewport.size * 0.5)
	_key(KEY_1)
	_expect(not _game._hud.build_wheel.visible and not _game._menu.visible and _link.commands.size() == 1 and _link.commands[0].type == "selectWeaponSlot" and int(_link.commands[0].slot) == 1, "A weapon slot key with the build wheel open must request that slot and close the wheel.")
	_game._hud.bag._clear_pending_slot()
	_game._hud.bag.observe_weapon_slots(fixture_inventory)
	# With only the wheel open the player keeps walking (the main loop's walk_under_wheel).
	_game._hud.show_build_wheel(_viewport.size * 0.5)
	_expect(_game._build_wheel_only_open(), "The build wheel alone must leave movement to the world.")
	_game._menu.open()
	_expect(not _game._build_wheel_only_open(), "Another panel over the wheel must still stop movement.")
	_game._menu.close()
	_game._hud.hide_build_wheel()

func _focus_sequence() -> void:
	_start_case()
	_game._view.set_free_look(true)
	var sight := _game._view._sight_camera().global_transform
	_game.synthetic_focus = false
	_game.synthetic_capture = false
	_game.get_window().focus_exited.emit()
	_expect(_gestures_clear() and not _game._view.free_look and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED, "Focus exit must synchronously release capture, free look and held world actions.")
	_key(KEY_F)
	_click_twice()
	_game.synthetic_focus = true
	_game.get_window().focus_entered.emit()
	_click_twice()
	_expect(_link.commands.is_empty() and sight.is_equal_approx(_game._view._sight_camera().global_transform), "Refocus cannot replay a world action or move the aim camera.")

func _gestures_clear() -> bool:
	var triggers_clear := _game._held_fire_weapon.is_empty() and not _game._turret_trigger and not _game._medic_trigger
	var interactions_clear := _game._package_target < 0 and _game._build_target < 0
	var drags_clear := _game._guardian_order_start.x < 0 and _game._guardian_selection_start.x < 0
	return triggers_clear and interactions_clear and drags_clear and _game._world_input_epoch > _initial_epoch

func _check_shop_counter() -> void:
	_start_case()
	_game._inside = true
	_game._hud.show_shop(true, true, {"near": 0}, 0)
	_key(KEY_F)
	_expect(_game._hud.shop_panel.visible and _gestures_clear(), "F must open the nearby shop counter and clear any previous hold.")
	_key(KEY_TAB)
	_click_twice(Vector2(12, 12))
	_key(KEY_ESCAPE)
	_expect(not _game._hud.shop_panel.visible and not _game._menu.visible and not _game._bag and _link.commands.is_empty(), "The open counter must own Escape and keep world or bag actions from clicking through.")
	_game._inside = false
	_game._hud.show_shop(false, true, {}, 0)

func _check_interrupted_melee() -> void:
	_start_case()
	_game._weapon = "hammer"
	_game._view.set_local_weapon("hammer")
	_game._next_melee_ms = 0
	_game._start_melee()
	var swing := _game._view._weapon_action
	_expect(is_instance_valid(swing) and swing.is_valid() and _link.commands.is_empty(), "The fixture must begin a melee animation before its contact window.")
	_key(KEY_TAB)
	_key(KEY_TAB)
	if is_instance_valid(swing) and swing.is_valid():
		swing.pause()
		swing.custom_step(0.24)
	await process_frame
	_expect(not _game._bag and _link.commands.is_empty(), "A pre-modal melee coroutine must not transmit after the bag closes in the same frame.")

func _check_rebound_actions() -> void:
	_start_case()
	var keys := _game._key_bindings
	_expect(keys.bind(&"interact", KEY_J) and keys.bind(&"reload", KEY_K) and keys.bind(&"inventory", KEY_I) and keys.bind(&"move_up", KEY_U),
		"The fixture must be able to rebind movement, interaction, reload and inventory.")
	_game._refresh_binding_labels()
	_key(KEY_F)
	_key(KEY_R)
	_key(KEY_TAB)
	_expect(_link.commands.is_empty() and not _game._bag, "Rebound defaults still reach world actions.")
	_key(KEY_J)
	_key(KEY_K)
	_expect(_link.commands.size() == 2 and _link.commands[0].type == "shopDoorEnter" and _link.commands[1].type == "reload",
		"The new interaction and reload keys should reach the original world handlers.")
	_key(KEY_I)
	_expect(_game._bag, "The rebound inventory key did not open the bag.")
	_key(KEY_I)
	_expect(not _game._bag and _link.commands.size() == 2, "The rebound inventory key did not close the bag cleanly.")
	_game._loot_panel.present("rebind-fixture", {"revision": 1}, _game._inventory)
	_key(KEY_J)
	_expect(not _game._loot_panel.visible, "The rebound interaction key must also close an opened loot window.")
	_game._hud.show_shop(false, true, {"nearDoor": true}, 0)
	_game._hud.show_equipment("rifle", 0, 15)
	_expect(_game._hud.shop_prompt.text.begins_with("Press J") and _game._hud._player_status._equipment_status() == "K Reload"
		and _game._first_match_guide._binding_labels[&"inventory"] == "I", "Rebound hints must match the live action routes.")
	var move := InputEventKey.new()
	move.physical_keycode = KEY_U
	move.pressed = true
	Input.parse_input_event(move.duplicate())
	Input.flush_buffered_events()
	_expect(_game.InputScript.read_move(keys) == Vector2(0, 1), "The bound movement key must reach real input polling.")
	move.pressed = false
	Input.parse_input_event(move.duplicate())
	Input.flush_buffered_events()
	move.physical_keycode = KEY_UP
	move.pressed = true
	Input.parse_input_event(move.duplicate())
	Input.flush_buffered_events()
	_expect(_game.InputScript.read_move(keys) == Vector2(0, 1), "The fixed arrow key must stay available after rebinding.")
	move.pressed = false
	Input.parse_input_event(move.duplicate())
	Input.flush_buffered_events()
	move.keycode = KEY_U
	move.physical_keycode = KEY_PAUSE
	move.pressed = true
	Input.parse_input_event(move.duplicate())
	Input.flush_buffered_events()
	_game._input(move)
	_expect(not Input.is_physical_key_pressed(KEY_U) and _game.InputScript.read_move(keys) == Vector2(0, 1),
		"Logical input only falls back to movement when a missing scan code was observed.")
	_game.get_window().focus_exited.emit()
	_expect(_game.InputScript.read_move(keys) == Vector2.ZERO, "A fallback movement hold survived focus loss.")
	move.pressed = false
	Input.parse_input_event(move.duplicate())
	Input.flush_buffered_events()
	keys.reset()
	_game._refresh_binding_labels()

func _check_rebound_jump_and_weapon_slots() -> void:
	_start_case()
	_game._map_width = 10
	_game._map_height = 10
	_game._terrain = "0".repeat(100)
	_game._visual = Vector2(4.5, 4.5)
	_game._reset_climb()
	_game._inventory = {"slot": 1, "primary": "rifle", "secondary": "pistol", "mag": 12, "reserve": 30}
	_game._hud.bag.observe_weapon_slots(_game._inventory)
	var keys := _game._key_bindings
	_expect(keys.bind(&"jump", KEY_J) and keys.bind(&"sprint", KEY_K) and keys.bind(&"weapon_slot_2", KEY_Y),
		"Jump, sprint and weapon bindings failed in the live route fixture.")
	_game._refresh_binding_labels()
	_key(KEY_SPACE)
	_key(KEY_2)
	_expect(_game._jump_elapsed < 0.0 and _link.commands.is_empty(), "The old jump and slot keys still affect normal gameplay after rebinding.")
	_key(KEY_J)
	_expect(_game._jump_elapsed == 0.0, "The rebound key did not start the original jump action.")
	_game._reset_climb()
	_key(KEY_Y)
	_expect(_link.commands.size() == 1 and _link.commands[0].type == "selectWeaponSlot" and _link.commands[0].slot == 2,
		"A rebound weapon key must request the original weapon slot exactly once.")
	_expect(_game._hud._player_status._weapon_keys[1] == "Y" and "J" in _game._first_match_guide._binding_context[&"move"],
		"Weapon HUD and first-match instructions must reflect the live bindings.")
	_game._hud.bag.clear_selection_feedback()
	_link.commands.clear()
	_game._hud._activity_state = {"guardians": [{"playerId": _game._player_id}], "monsters": []}
	_game._control_groups[2] = []
	_game._guardian_camera_focus = Vector2(10.0, 10.0)
	_game._group_tap_index = -1
	# Mouse locked: the guardian plays as an ordinary character. Space has no
	# guardian meaning, the rebound J jumps and the main-row 2 is no control group.
	_key(KEY_SPACE)
	_key(KEY_2)
	_key(KEY_J)
	_expect(is_equal_approx(_game._guardian_camera_focus.x, 10.0) and _game._jump_elapsed == 0.0 and _game._group_tap_index != 2
		and _link.commands.all(func(command: Dictionary) -> bool: return command.type != "selectWeaponSlot"),
		"With the mouse locked a guardian must jump like any player and never take guardian commands.")
	_game._reset_climb()
	_link.commands.clear()
	_key(KEY_KP_2)
	_expect(_link.commands.size() == 1 and _link.commands[0].type == "selectWeaponSlot" and _link.commands[0].slot == 2,
		"The numpad weapon fallback must not be consumed by a guardian control group.")
	# Cursor released: guardian Space and an existing main-row control group take over.
	_game.synthetic_capture = false
	_link.commands.clear()
	_key(KEY_SPACE)
	_key(KEY_2)
	_expect(_game._guardian_camera_focus.x < 0.0 and _game._group_tap_index == 2
		and _link.commands.all(func(command: Dictionary) -> bool: return command.type != "selectWeaponSlot"),
		"With the cursor released, guardian Space and a main-row control group must take priority.")
	_game.synthetic_capture = true
	_game._hud._activity_state = {}
	keys.reset()
	_game._refresh_binding_labels()

func _key(code: Key) -> void:
	var key := InputEventKey.new()
	key.keycode = code
	key.physical_keycode = code
	key.pressed = true
	_viewport.push_input(key, true)
	var release := key.duplicate() as InputEventKey
	release.pressed = false
	_viewport.push_input(release, true)

func _click_twice(point := POINT) -> void:
	for click in 2:
		var button := InputEventMouseButton.new()
		button.position = point
		button.global_position = point
		button.button_index = MOUSE_BUTTON_LEFT
		button.pressed = true
		button.double_click = click > 0
		_viewport.push_input(button, true)
		var release := button.duplicate() as InputEventMouseButton
		release.pressed = false
		_viewport.push_input(release, true)

func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)
