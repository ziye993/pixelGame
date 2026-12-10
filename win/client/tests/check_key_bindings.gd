extends SceneTree

const Menu := preload("res://ui/pause_menu.gd")
const Bindings := preload("res://input/key_bindings.gd")
const WorldInput := preload("res://input/local_input.gd")
const Guide := preload("res://ui/first_match_guide.gd")

var _failures := 0
var _changes := 0
var _settings_file := ""

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	Locale.set_locale("en-US")
	_check_data()
	_settings_file = "user://pixdog-bindings-test-%d.cfg" % OS.get_process_id()
	var viewport := SubViewport.new()
	viewport.size = Vector2i(960, 320)
	root.add_child(viewport)
	var menu := _create_menu(viewport)
	var bindings := menu.key_bindings()
	menu.bindings_changed.connect(func() -> void: _changes += 1)
	menu.open()
	menu._settings.pressed.emit()
	menu._binding_entry.pressed.emit()
	await process_frame
	await process_frame
	var card := menu._panel.get_global_rect()
	_expect(menu._binding_buttons.size() == 12, "All twelve independent actions appear in settings.")
	_expect(Rect2(16, 16, 928, 288).encloses(card) and card.encloses(menu._binding_back.get_global_rect()), "The binding panel and pinned footer fit a 960 by 320 window.")
	_expect(menu._binding_back.find_next_valid_focus() == menu._binding_buttons[&"move_up"], "Keyboard focus stays inside the bindings page.")
	menu._binding_buttons[&"weapon_slot_3"].grab_focus()
	await process_frame
	_expect(menu._binding_scroll.scroll_vertical > 0, "Keyboard focus scrolls to the last action.")
	menu._binding_buttons[&"interact"].pressed.emit()
	_expect(menu._cancel.has_focus() and not menu._confirm.visible and menu._detail.text.contains("5 Seconds"), "Capture displays timing and keeps focus on Cancel.")
	_expect(menu.consume_binding_input(_key(KEY_F11)) and menu._page == "binding_capture" and menu._detail.text.contains("Show Trial"), "F11 is explained and consumed while capturing.")
	_expect(menu.consume_binding_input(_key(KEY_F11, false)), "Release of a rejected key does not escape to game controls.")
	var windows_f11 := _key(KEY_F11)
	windows_f11.keycode = KEY_F11
	windows_f11.physical_keycode = KEY_PAUSE
	_expect(menu.consume_binding_input(windows_f11) and menu._page == "binding_capture" and menu._detail.text.contains("Show Trial"),
		"An injected Windows F11 event without a scan code must stay reserved.")
	var windows_release := windows_f11.duplicate() as InputEventKey
	windows_release.pressed = false
	_expect(menu.consume_binding_input(windows_release), "The release of the normalized key stays captured.")
	var conflicting_logical := _key(KEY_I)
	conflicting_logical.keycode = KEY_F11
	_expect(bindings.capture_blocked_reason(&"interact", conflicting_logical).contains("Show Trial"),
		"A reserved logical action must stay reserved even when a different physical key is reported.")
	var injected_interact := _key(KEY_F)
	injected_interact.keycode = KEY_F
	injected_interact.physical_keycode = KEY_PAUSE
	_expect(bindings.matches(&"interact", injected_interact) and not bindings.blocked_reason(&"interact", KEY_PAUSE).is_empty(),
		"Missing scan codes should fall back to the intended letter without allowing physical Pause to be saved.")
	_expect(not menu.consume_binding_input(InputEventMouseMotion.new()), "Capture leaves mouse navigation available.")
	_expect(menu.consume_binding_input(_key(KEY_R)) and menu._page == "binding_swap", "An occupied editable key asks for confirmation.")
	_expect(menu._detail.text.contains("The interaction will be changed to") and menu._detail.text.contains("Reloading / Rotating Fortifications will change to"), "The swap explicitly shows the two affected actions.")
	_expect(bindings.key_for(&"interact") == KEY_F and _changes == 0, "A proposed swap changes neither active binding before confirmation.")
	menu.handle_escape()
	menu.consume_binding_input(_key(KEY_R, false))
	_expect(menu._page == "bindings" and menu._binding_buttons[&"interact"].has_focus(), "Escape cancels swap and restores the initiating keycap focus.")
	menu._binding_buttons[&"interact"].pressed.emit()
	menu.consume_binding_input(_key(KEY_R))
	menu._confirm.pressed.emit()
	_expect(bindings.key_for(&"interact") == KEY_R and bindings.key_for(&"reload") == KEY_F and _changes == 1, "Confirmed swap installs both bindings and sends one refresh.")
	await process_frame
	await process_frame
	var interact: Button = menu._binding_buttons[&"interact"]
	_expect(interact.has_focus() and menu._binding_scroll.get_global_rect().encloses(interact.get_global_rect()), "The changed keycap stays visible and focused in the short window.")
	var repeat := _key(KEY_R)
	repeat.echo = true
	_expect(menu.consume_binding_input(repeat) and menu.consume_binding_input(_key(KEY_R, false)), "The captured key's repeat and release remain isolated after confirmation.")
	_expect(not menu.consume_binding_input(_key(KEY_R)), "The next independent key press can reach game input.")
	menu._binding_buttons[&"move_up"].pressed.emit()
	var movement := _key(KEY_I)
	Input.parse_input_event(movement)
	Input.flush_buffered_events()
	menu.consume_binding_input(movement)
	_expect(bindings.key_for(&"move_up") == KEY_I and Input.is_physical_key_pressed(KEY_I) and not bindings.is_pressed(&"move_up"), "The held capture key does not start movement if the settings close before release.")
	var release := _key(KEY_I, false)
	Input.parse_input_event(release)
	Input.flush_buffered_events()
	menu.consume_binding_input(release)
	Input.parse_input_event(_key(KEY_I))
	Input.flush_buffered_events()
	_expect(bindings.is_pressed(&"move_up"), "A fresh press moves with the new binding.")
	Input.parse_input_event(_key(KEY_I, false))
	Input.flush_buffered_events()
	menu._binding_buttons[&"inventory"].pressed.emit()
	menu._binding_deadline = Time.get_ticks_msec()
	menu._process(0.0)
	_expect(menu._page == "bindings" and menu._detail.text.contains("Time's up") and bindings.key_for(&"inventory") == KEY_TAB, "Capture timeout returns with no change.")
	menu._binding_buttons[&"inventory"].pressed.emit()
	root.focus_exited.emit()
	_expect(menu._page == "bindings" and menu._detail.text.contains("Out of Focus"), "Losing focus cancels the capture.")
	var loaded := _create_menu(viewport)
	_expect(loaded.key_bindings().key_for(&"move_up") == KEY_I and loaded.key_bindings().key_for(&"interact") == KEY_R, "Reopening from settings loads custom movement and the confirmed swap.")
	_check_expanded_actions(menu)
	_check_guide_mapping(viewport, bindings)
	menu._binding_reset.pressed.emit()
	_expect(menu._page == "binding_reset" and bindings.key_for(&"move_up") == KEY_I and menu._detail.text.contains("12 Items"), "Default restore names the twelve actions and has an explicit confirmation.")
	menu._confirm.pressed.emit()
	_expect(bindings.movement_label() == "W / A / S / D" and bindings.key_for(&"interact") == KEY_F and bindings.key_for(&"jump") == KEY_SPACE and bindings.key_for(&"sprint") == KEY_SHIFT and bindings.weapon_slot_labels() == ["1", "2", "3"], "Confirmed restore reinstates all baseline bindings.")
	menu.handle_escape()
	_expect(menu._page == "settings" and menu._binding_entry.has_focus(), "Leaving bindings returns focus to its settings entry.")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_settings_file))
	if _failures == 0:
		print("KEY_BINDINGS_CHECK_OK")
	quit(0 if _failures == 0 else 1)

func _check_data() -> void:
	var bindings := Bindings.new()
	var synthetic := InputEventKey.new()
	synthetic.keycode = KEY_F
	_expect(bindings.matches(&"interact", synthetic), "Logical-only simulated input keeps its compatibility fallback.")
	synthetic.physical_keycode = KEY_J
	_expect(not bindings.matches(&"interact", synthetic), "Physical key overrides a different logical value.")
	_expect(bindings.matches(&"move_up", _key(KEY_UP)) and not bindings.blocked_reason(&"interact", KEY_UP).is_empty(), "Arrows remain a movement alternate and cannot be assigned elsewhere.")
	_expect(bindings.blocked_reason(&"move_left", KEY_A).is_empty() and bindings.blocked_reason(&"move_down", KEY_S).is_empty() and bindings.blocked_reason(&"interact", KEY_S).contains("Guardian"), "Guardian A and S do not occupy any new bindable slot.")
	_expect(not bindings.bind(&"interact", KEY_R) and bindings.key_for(&"interact") == KEY_F, "The model rejects unconfirmed overwrites.")
	var malformed := ConfigFile.new()
	malformed.set_value(Bindings.CONFIG_SECTION, "move_up", KEY_D)
	malformed.set_value(Bindings.CONFIG_SECTION, "move_right", KEY_P)
	malformed.set_value(Bindings.CONFIG_SECTION, "inventory", 99999)
	malformed.set_value(Bindings.CONFIG_SECTION, "interact", KEY_G)
	bindings.load_config(malformed)
	_expect(bindings.key_for(&"move_up") == KEY_W and bindings.key_for(&"move_right") == KEY_D and bindings.key_for(&"inventory") == KEY_TAB and bindings.key_for(&"interact") == KEY_G, "Malformed or duplicate entries fall back without losing unrelated valid keys.")
	_expect(bindings.key_for(&"jump") == KEY_SPACE and bindings.key_for(&"sprint") == KEY_SHIFT and bindings.weapon_slot_labels() == ["1", "2", "3"], "A saved seven-action configuration supplies all five new defaults.")
	_expect(bindings.blocked_reason(&"inventory", KEY_SPACE).contains("Guardian") and bindings.blocked_reason(&"jump", KEY_SHIFT).contains("Climb over"), "Guardian Space and the contextual Shift modifier cannot become an unrelated binding.")
	_expect(bindings.blocked_reason(&"weapon_slot_1", KEY_2).contains("Consists") and bindings.blocked_reason(&"interact", KEY_KP_1).contains("keypad"), "Top-row groups and the fixed keypad alternates stay protected.")
	var assign := _key(KEY_1)
	assign.ctrl_pressed = true
	_expect(bindings.weapon_slot(assign, true) == 0 and bindings.weapon_slot(assign) == 1, "Guardian Ctrl+1 retains group assignment even with the default weapon binding.")

func _check_expanded_actions(menu: Menu) -> void:
	var bindings := menu.key_bindings()
	var changes := {&"jump": KEY_J, &"sprint": KEY_K, &"weapon_slot_1": KEY_U, &"weapon_slot_2": KEY_L, &"weapon_slot_3": KEY_O}
	for action: StringName in changes:
		menu._binding_buttons[action].pressed.emit()
		var key: int = changes[action]
		menu.consume_binding_input(_key(key))
		menu.consume_binding_input(_key(key, false))
		_expect(bindings.key_for(action) == key, "The new action %s can be remapped independently." % action)
	_expect(not bindings.matches(&"jump", _key(KEY_SPACE)) and bindings.matches(&"jump", _key(KEY_J)), "Ordinary jump accepts only its remapped key.")
	var shifted_jump := _key(KEY_J)
	shifted_jump.shift_pressed = true
	_expect(bindings.matches(&"jump", shifted_jump) and shifted_jump.shift_pressed, "Matching a jump preserves Shift for the world vault branch.")
	Input.parse_input_event(_key(KEY_K))
	Input.flush_buffered_events()
	_expect(WorldInput.read_sprint(bindings) and not WorldInput.read_sprint(), "Sprint polling uses its new key and leaves legacy callers unchanged.")
	Input.parse_input_event(_key(KEY_K, false))
	Input.flush_buffered_events()
	_expect(not WorldInput.read_sprint(bindings), "Sprint stops when the newly bound key is released.")
	for slot in range(1, 4):
		var top := _key(KEY_1 + slot - 1)
		var keypad := _key(KEY_KP_1 + slot - 1)
		keypad.keycode = [KEY_END, KEY_DOWN, KEY_PAGEDOWN][slot - 1]
		_expect(bindings.weapon_slot(top) == 0 and bindings.weapon_slot(top, true) == slot and Bindings.guardian_group_number(top) == slot, "Old top-row keys are exclusive to the preserved guardian group or fallback.")
		_expect(bindings.weapon_slot(keypad) == slot and Bindings.guardian_group_number(keypad) == 0, "Each physical keypad key remains an alternate even when Num Lock changes its logical key.")
		top.ctrl_pressed = true
		_expect(bindings.weapon_slot(top, true) == 0, "Ctrl+number is reserved for group operations and never the guardian weapon fallback.")
	var missing_scan := _key(KEY_PAUSE)
	missing_scan.keycode = KEY_L
	_expect(bindings.weapon_slot(missing_scan) == 2, "The Windows no-scan fallback still reaches the remapped weapon slot.")
	var prefs := ConfigFile.new()
	var saved := Bindings.new()
	_expect(prefs.load(menu.settings_path) == OK, "All new settings are saved through the existing preferences file.")
	saved.load_config(prefs)
	_expect(saved.key_for(&"jump") == KEY_J and saved.key_for(&"sprint") == KEY_K and saved.weapon_slot_labels() == ["U", "L", "O"], "All five new values persist alongside the original seven.")
	menu._binding_buttons[&"sprint"].pressed.emit()
	var shift := _key(KEY_SHIFT)
	shift.shift_pressed = true
	shift.ctrl_pressed = true
	menu.consume_binding_input(shift)
	_expect(menu._page == "binding_capture" and menu._detail.text.contains("Modifier key"), "Capture refuses a two-modifier chord.")
	menu.consume_binding_input(_key(KEY_SHIFT, false))
	shift.ctrl_pressed = false
	menu.consume_binding_input(shift)
	menu.consume_binding_input(_key(KEY_SHIFT, false))
	_expect(bindings.key_for(&"sprint") == KEY_SHIFT, "Standalone Shift remains valid for restoring Sprint.")

func _check_guide_mapping(viewport: SubViewport, bindings: Bindings) -> void:
	var guide := Guide.new()
	viewport.add_child(guide)
	guide.set_binding_labels(bindings.movement_label(), bindings.label(&"interact"), bindings.label(&"reload"), bindings.label(&"inventory"),
		bindings.label(&"jump"), bindings.label(&"sprint"), bindings.weapon_slot_labels())
	guide.update_context(0.65, true, false, true)
	_expect(guide._binding_hint.visible and guide._binding_hint.text.contains("Climbing J") and guide._binding_hint.text.contains("Run Shift"), "The movement guide derives Jump and Sprint text from the same preferences.")
	guide.record(&"move")
	guide.record(&"aim")
	guide.record(&"interact")
	guide.update_context(0.16, true, false, true)
	guide.update_context(0.65, true, false, true)
	_expect(guide._step == &"inventory" and guide._binding_hint.text.contains("U / L / O"), "The inventory guide names the active weapon keys.")
	guide.queue_free()

func _create_menu(viewport: Viewport) -> Menu:
	var menu := Menu.new()
	menu.settings_path = _settings_file
	viewport.add_child(menu)
	menu.build()
	return menu

func _key(code: int, pressed := true) -> InputEventKey:
	var event := InputEventKey.new()
	event.pressed = pressed
	event.physical_keycode = code
	return event

func _expect(value: bool, message: String) -> void:
	if not value:
		_failures += 1
		push_error(message)
