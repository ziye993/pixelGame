extends RefCounted

const ACTIONS: Array[StringName] = [
	&"move_up", &"move_left", &"move_down", &"move_right", &"jump", &"sprint",
	&"interact", &"reload", &"inventory", &"weapon_slot_1", &"weapon_slot_2", &"weapon_slot_3",
]
const WEAPON_ACTIONS: Array[StringName] = [&"weapon_slot_1", &"weapon_slot_2", &"weapon_slot_3"]
const DEFAULTS := {
	&"move_up": KEY_W, &"move_left": KEY_A, &"move_down": KEY_S, &"move_right": KEY_D,
	&"jump": KEY_SPACE, &"sprint": KEY_SHIFT,
	&"interact": KEY_F, &"reload": KEY_R, &"inventory": KEY_TAB,
	&"weapon_slot_1": KEY_1, &"weapon_slot_2": KEY_2, &"weapon_slot_3": KEY_3,
}
const TITLES := {
	&"move_up": "input.forward.moves.833165", &"move_left": "input.move.to.left.658a27", &"move_down": "input.send.backward.24ec8c", &"move_right": "input.move.to.right.162e9a",
	&"jump": "input.jumping.climbing.996c0f", &"sprint": "input.benpao.90d584",
	&"interact": "input.interaction.1b2c73", &"reload": "input.reload.rotate.fortification.fdc451", &"inventory": "loot.backpack.ff3d08",
	&"weapon_slot_1": "input.weapon.slot.1.186efb", &"weapon_slot_2": "input.weapon.slot.2.a0f1b0", &"weapon_slot_3": "input.weapon.slot.3.619507",
}
const MOVEMENT_ALIASES := {&"move_up": KEY_UP, &"move_left": KEY_LEFT, &"move_down": KEY_DOWN, &"move_right": KEY_RIGHT}
const NUMPAD_WEAPON_ALIASES := {&"weapon_slot_1": KEY_KP_1, &"weapon_slot_2": KEY_KP_2, &"weapon_slot_3": KEY_KP_3}
const FIXED_USES := {
	KEY_ESCAPE: "input.menu.and.cancel.20bd3e", KEY_ENTER: "settings.confirmation.b56d9a", KEY_KP_ENTER: "settings.confirmation.b56d9a",
	KEY_F1: "input.operating.manual.1d33fa", KEY_F3: "input.development.diagnosis.5b107d", KEY_F5: "input.switch.view.1360db", KEY_F6: "input.top.down.view", KEY_F11: "input.show.trial.71a170",
	KEY_SHIFT: "input.additional.instructions.for.vaulting.and.g.a28a64", KEY_ALT: "input.free.observation.897def", KEY_CTRL: "input.monster.formation.2dd8e1", KEY_META: "input.system.hotkeys.141ed6",
	KEY_SPACE: "input.guardian.role.positioning.5d8b63", KEY_P: "input.entering.and.exiting.the.store.89e03a", KEY_B: "input.toggle.build.snap.11827c",
	KEY_A: "input.guardian.attacks.and.advances.d74570", KEY_S: "input.guardian.stopped.569add", KEY_H: "input.guardians.defend.in.place.f72306", KEY_V: "input.follow.character.677dcb",
	KEY_DELETE: "input.delete.route.point.68a7fa", KEY_PAGEUP: "input.extend.route.stop.time.80ce52", KEY_PAGEDOWN: "input.reduce.route.stop.time.2437b4",
	KEY_CAPSLOCK: "input.keyboard.case.toggle.c5c49e", KEY_NUMLOCK: "input.numeric.keypad.toggle.c0bc42", KEY_SCROLLLOCK: "input.system.keyboard.switch.5c848b", KEY_PRINT: "input.system.screenshot.a29c41",
	KEY_PAUSE: "input.system.pause.key.6d9260",
	KEY_QUOTELEFT: "input.rts.mode", KEY_M: "input.rts.move", KEY_F2: "input.rts.select.army",
}
const CONFIG_SECTION := "key_bindings"

var _keys := DEFAULTS.duplicate()
var _held_after_capture: Dictionary = {}
var _logical_held: Dictionary = {}

static func physical_for(event: InputEventKey) -> int:
	return int(event.keycode if _uses_logical_fallback(event) else event.physical_keycode)

static func _uses_logical_fallback(event: InputEventKey) -> bool:
	var physical := int(event.physical_keycode)
	var logical := int(event.keycode)
	# On Windows a synthesized key without a scan code can report Pause as
	# the physical key even when the logical event identifies a different key.
	return physical in [KEY_NONE, KEY_UNKNOWN] or (physical == KEY_PAUSE and logical not in [KEY_NONE, KEY_UNKNOWN, KEY_PAUSE])

static func key_label(key: int) -> String:
	if key == KEY_NONE:
		return ""
	var localized := DisplayServer.keyboard_get_label_from_physical(key) if _supports_keyboard_layout() else key
	var caption := OS.get_keycode_string(localized if localized != KEY_NONE else key)
	return caption if not caption.is_empty() else OS.get_keycode_string(key)

static func title(action: StringName) -> String:
	return Locale.tr_key(str(TITLES.get(action, action)))

static func _supports_keyboard_layout() -> bool:
	return DisplayServer.get_name() in ["Windows", "macOS", "X11", "Wayland"]

static func layout_index() -> int:
	return DisplayServer.keyboard_get_current_layout() if _supports_keyboard_layout() else -1

func label(action: StringName) -> String:
	return key_label(int(_keys.get(action, KEY_NONE)))

func movement_label() -> String:
	return " / ".join([label(&"move_up"), label(&"move_left"), label(&"move_down"), label(&"move_right")])

func weapon_slot_labels() -> Array[String]:
	var labels: Array[String] = []
	for action in WEAPON_ACTIONS:
		labels.append(label(action))
	return labels

func key_for(action: StringName) -> int:
	return int(_keys.get(action, KEY_NONE))

func matches(action: StringName, event: InputEventKey) -> bool:
	var key := physical_for(event)
	return key != KEY_NONE and (key == key_for(action) or key == _alternate_for(action))

func is_pressed(action: StringName) -> bool:
	return _is_down(key_for(action)) or _is_down(_alternate_for(action))

func _alternate_for(action: StringName) -> int:
	return int(MOVEMENT_ALIASES.get(action, NUMPAD_WEAPON_ALIASES.get(action, KEY_NONE)))

static func guardian_group_number(event: InputEventKey) -> int:
	var physical := physical_for(event)
	if physical >= KEY_KP_0 and physical <= KEY_KP_9:
		return 0
	var logical := int(event.keycode)
	var key := physical if physical >= KEY_1 and physical <= KEY_9 else logical
	return key - KEY_1 + 1 if key >= KEY_1 and key <= KEY_9 else 0

func weapon_slot(event: InputEventKey, guardian_fallback := false) -> int:
	var group := guardian_group_number(event) if guardian_fallback else 0
	if group > 0 and event.ctrl_pressed:
		return 0
	for index in WEAPON_ACTIONS.size():
		if matches(WEAPON_ACTIONS[index], event):
			return index + 1
	return group if group <= WEAPON_ACTIONS.size() else 0

func observe_key(event: InputEventKey) -> void:
	if not _uses_logical_fallback(event) or event.keycode in [KEY_NONE, KEY_UNKNOWN]:
		return
	if event.pressed:
		_logical_held[event.keycode] = true
	else:
		_logical_held.erase(event.keycode)

func clear_fallback_holds() -> void:
	_logical_held.clear()

func suppress_until_release(key: int) -> void:
	if key != KEY_NONE:
		_held_after_capture[key] = true

func consume_suppressed(event: InputEventKey) -> bool:
	var key := physical_for(event)
	if not _held_after_capture.has(key):
		return false
	if not event.pressed:
		_held_after_capture.erase(key)
	elif not event.echo:
		# A fresh non-echo event can arrive after the window lost focus before
		# it saw the captured press's corresponding release.
		_held_after_capture.erase(key)
		return false
	return true

func _is_down(key: int) -> bool:
	if key == KEY_NONE:
		return false
	var down := Input.is_physical_key_pressed(key) or (_logical_held.has(key) and Input.is_key_pressed(key))
	if not down:
		_logical_held.erase(key)
		_held_after_capture.erase(key)
	return down and not _held_after_capture.has(key)

func blocked_reason(action: StringName, key: int) -> String:
	if not DEFAULTS.has(action) or key <= KEY_NONE or key >= KEY_UNKNOWN or OS.find_keycode_from_string(OS.get_keycode_string(key)) != key:
		return Locale.tr_key("input.this.key.cannot.be.used.please.select.a.re.10e7f9")
	if key == int(DEFAULTS[action]):
		return ""
	var use := _fixed_use(key)
	if use.is_empty() and _supports_keyboard_layout():
		var mapped := DisplayServer.keyboard_get_keycode_from_physical(key)
		use = _fixed_use(mapped)
	return Locale.tr_key("input.is.used.for.please.select.another.key.0d42da") % [key_label(key), use] if not use.is_empty() else ""

func capture_blocked_reason(action: StringName, event: InputEventKey) -> String:
	var physical := physical_for(event)
	var logical := int(event.keycode)
	if logical != physical and logical != int(DEFAULTS.get(action, KEY_NONE)):
		var use := _fixed_use(logical)
		if not use.is_empty():
			return Locale.tr_key("input.is.used.for.please.select.another.key.0d42da") % [OS.get_keycode_string(logical), use]
	return blocked_reason(action, physical)

func _fixed_use(key: int) -> String:
	if key in MOVEMENT_ALIASES.values():
		return Locale.tr_key("input.alternative.movement.with.arrow.keys.86966e")
	if key in NUMPAD_WEAPON_ALIASES.values():
		return Locale.tr_key("input.numpad.alternate.weapon.slot.19fb02")
	if key >= KEY_1 and key <= KEY_3:
		return Locale.tr_key("input.guardian.squad.and.weapon.slot.default.key.95c219")
	if key >= KEY_4 and key <= KEY_9:
		return Locale.tr_key("input.guardian.group.71df08")
	var key_name := str(FIXED_USES.get(key, ""))
	return Locale.tr_key(key_name) if not key_name.is_empty() else ""

func conflict_for(action: StringName, key: int) -> StringName:
	for other in ACTIONS:
		if other != action and key == key_for(other):
			return other
	return &""

func bind(action: StringName, key: int, swap := false) -> bool:
	if not blocked_reason(action, key).is_empty() or key == key_for(action):
		return false
	var other := conflict_for(action, key)
	if other != &"":
		if not swap or not blocked_reason(other, key_for(action)).is_empty():
			return false
		_keys[other] = key_for(action)
	_keys[action] = key
	return true

func reset() -> void:
	_keys = DEFAULTS.duplicate()

func load_config(config: ConfigFile) -> void:
	reset()
	if config.get_value(CONFIG_SECTION, "version", 1) != 1:
		return
	for action in ACTIONS:
		var saved: Variant = config.get_value(CONFIG_SECTION, str(action), DEFAULTS[action])
		if saved is int and blocked_reason(action, saved).is_empty():
			_keys[action] = saved
	# Restore malformed overlapping assignments to their defaults. Repeat after
	# each pass, because restoring one default can expose a second conflict.
	for _pass in ACTIONS.size():
		var duplicates: Array[StringName] = []
		for action in ACTIONS:
			if key_for(action) != int(DEFAULTS[action]) and conflict_for(action, key_for(action)) != &"":
				duplicates.append(action)
		if duplicates.is_empty():
			break
		for action in duplicates:
			_keys[action] = DEFAULTS[action]

func save_config(config: ConfigFile) -> void:
	config.set_value(CONFIG_SECTION, "version", 1)
	for action in ACTIONS:
		config.set_value(CONFIG_SECTION, str(action), key_for(action))
