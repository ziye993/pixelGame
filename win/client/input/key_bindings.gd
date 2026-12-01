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
	&"move_up": "向前移动", &"move_left": "向左移动", &"move_down": "向后移动", &"move_right": "向右移动",
	&"jump": "跳跃 / 攀爬", &"sprint": "奔跑",
	&"interact": "交互", &"reload": "换弹 / 旋转工事", &"inventory": "背包",
	&"weapon_slot_1": "武器栏 1", &"weapon_slot_2": "武器栏 2", &"weapon_slot_3": "武器栏 3",
}
const MOVEMENT_ALIASES := {&"move_up": KEY_UP, &"move_left": KEY_LEFT, &"move_down": KEY_DOWN, &"move_right": KEY_RIGHT}
const NUMPAD_WEAPON_ALIASES := {&"weapon_slot_1": KEY_KP_1, &"weapon_slot_2": KEY_KP_2, &"weapon_slot_3": KEY_KP_3}
const FIXED_USES := {
	KEY_ESCAPE: "菜单与取消", KEY_ENTER: "确认", KEY_KP_ENTER: "确认",
	KEY_F1: "操作指南", KEY_F3: "开发诊断", KEY_F5: "视角切换", KEY_F11: "显示试用",
	KEY_SHIFT: "翻越和守护者追加指令", KEY_ALT: "自由观察", KEY_CTRL: "怪物编组", KEY_META: "系统快捷键",
	KEY_SPACE: "守护者角色定位", KEY_P: "进出商店", KEY_B: "切换建造吸附",
	KEY_A: "守护者攻击前进", KEY_S: "守护者停止", KEY_H: "守护者原地防守", KEY_V: "跟随角色",
	KEY_DELETE: "删除路线点", KEY_PAGEUP: "延长路线停留时间", KEY_PAGEDOWN: "缩短路线停留时间",
	KEY_CAPSLOCK: "键盘大小写切换", KEY_NUMLOCK: "数字键盘切换", KEY_SCROLLLOCK: "系统键盘切换", KEY_PRINT: "系统截屏",
	KEY_PAUSE: "系统暂停键",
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
		return "无法使用这个按键。请选择一个可识别的物理键。"
	if key == int(DEFAULTS[action]):
		return ""
	var use := _fixed_use(key)
	if use.is_empty() and _supports_keyboard_layout():
		var mapped := DisplayServer.keyboard_get_keycode_from_physical(key)
		use = _fixed_use(mapped)
	return "「%s」用于%s。请选择其他按键。" % [key_label(key), use] if not use.is_empty() else ""

func capture_blocked_reason(action: StringName, event: InputEventKey) -> String:
	var physical := physical_for(event)
	var logical := int(event.keycode)
	if logical != physical and logical != int(DEFAULTS.get(action, KEY_NONE)):
		var use := _fixed_use(logical)
		if not use.is_empty():
			return "「%s」用于%s。请选择其他按键。" % [OS.get_keycode_string(logical), use]
	return blocked_reason(action, physical)

func _fixed_use(key: int) -> String:
	if key in MOVEMENT_ALIASES.values():
		return "方向键备用移动"
	if key in NUMPAD_WEAPON_ALIASES.values():
		return "小键盘备用武器栏"
	if key >= KEY_1 and key <= KEY_3:
		return "守护者编组和武器栏默认键"
	if key >= KEY_4 and key <= KEY_9:
		return "守护者编组"
	return str(FIXED_USES.get(key, ""))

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
