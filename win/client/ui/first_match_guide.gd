extends PanelContainer

const Vitals = preload("res://ui/player_hud.gd")
var STEPS := [
	[&"move", "W A S D", Locale.tr_key("guide.move.to.an.open.area.2c1b48")],
	[&"aim", Locale.tr_key("settings.mouse.dec974"), Locale.tr_key("guide.rotate.the.view.to.observe.your.surroundin.ed0253")],
	[&"interact", "F", Locale.tr_key("guide.open.the.interaction.interface.when.close.7cf968")],
	[&"inventory", "Tab", Locale.tr_key("guide.view.personal.gear.260f2a")],
	[&"reload", "R", Locale.tr_key("guide.reload.after.magazine.is.empty.a64627")],
]
const START_DELAY := 0.45
const DISPLAY_SECONDS := 2.8
const FADE_SECONDS := 0.15
const MOVE_TILES := 0.45
const AIM_RADIANS := 0.20

var _caption := Label.new()
var _key := Label.new()
var _binding_hint := Label.new()
var _completed: Dictionary[StringName, bool] = {}
var _binding_labels: Dictionary[StringName, String] = {}
var _binding_context: Dictionary[StringName, String] = {}
var _settings_path := ""
var _active := true
var _eligible := false
var _step := &""
var _elapsed := -START_DELAY
var _walked := 0.0
var _turned := 0.0
var _vitals_reservation := 0.0

func _ready() -> void:
	name = "FIRST_MATCH_GUIDE"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(PRESET_BOTTOM_LEFT)
	get_viewport().size_changed.connect(_fit)
	add_theme_stylebox_override("panel", _surface(Color("#0b1524ed"), Color("#426273"), 10))
	var copy := VBoxContainer.new()
	copy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	copy.add_theme_constant_override("separation", 3)
	add_child(copy)
	var line := HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_constant_override("separation", 8)
	copy.add_child(line)
	var keycap := PanelContainer.new()
	keycap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	keycap.add_theme_stylebox_override("panel", _surface(Color("#213a46"), Color("#5b8a93"), 5))
	line.add_child(keycap)
	_style_label(_key, 14, Color("#b8f1e5"))
	keycap.add_child(_key)
	_style_label(_caption, 15, Color("#edf6ff"))
	line.add_child(_caption)
	_style_label(_binding_hint, 12, Color("#acbfd2"))
	_binding_hint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	copy.add_child(_binding_hint)
	var instruction := Label.new()
	instruction.text = Locale.tr_key("guide.f1.hide.or.replay.446a25")
	_style_label(instruction, 12, Color("#acbfd2"))
	copy.add_child(instruction)
	_update_binding_hint()
	hide()

func _fit() -> void:
	var view_size := get_viewport().get_visible_rect().size
	var hud_zoom := Vitals.hud_scale(view_size)
	var card_zoom := clampf(hud_zoom, 1.0, 1.30)
	var margin := roundf(18.0 * hud_zoom)
	var clearance := Vitals.vitals_recovery_inset(view_size) + 10.0 + _vitals_reservation
	var height := 84.0 if _binding_hint.visible else 66.0
	scale = Vector2.ONE * card_zoom
	offset_left = margin
	offset_right = margin + 314.0
	offset_top = -clearance - height * card_zoom
	offset_bottom = offset_top + height

func reserve_vitals_space(pixels: float) -> void:
	if not is_equal_approx(_vitals_reservation, pixels):
		_vitals_reservation = pixels
		_fit()

func load_preferences(path: String) -> void:
	_settings_path = path
	var config := ConfigFile.new()
	if config.load(path) == OK:
		_active = not bool(config.get_value("onboarding", "guided", false))
		var saved_steps = config.get_value("onboarding", "completed_steps", [])
		if saved_steps is Array:
			for action in saved_steps:
				_completed[StringName(str(action))] = true

func set_binding_labels(movement: String, interaction: String, reload: String, inventory: String,
		jump: String = "", sprint: String = "", weapon_slots: Array[String] = []) -> void:
	_binding_labels = {&"move": movement, &"interact": interaction, &"reload": reload, &"inventory": inventory}
	_binding_context.clear()
	if not jump.is_empty() and not sprint.is_empty():
		_binding_context[&"move"] = Locale.tr_key("guide.jumping.climbing.running.bd9b09") % [jump, sprint]
	if not weapon_slots.is_empty():
		_binding_context[&"inventory"] = Locale.tr_key("guide.switch.weapon.f96bf7") % " / ".join(weapon_slots)
	if _binding_labels.has(_step):
		_key.text = _binding_labels[_step]
	_update_binding_hint()

func _update_binding_hint() -> void:
	_binding_hint.text = _binding_context.get(_step, "")
	_binding_hint.visible = not _binding_hint.text.is_empty()
	if is_inside_tree():
		_fit()

func update_context(delta: float, eligible: bool, blocked: bool, can_reload: bool) -> void:
	_eligible = eligible
	if not _active or not eligible or blocked:
		hide()
		return
	var target := _next_step(can_reload)
	if target != _step:
		if visible and _elapsed < DISPLAY_SECONDS + FADE_SECONDS:
			_elapsed = maxf(DISPLAY_SECONDS, _elapsed) + delta
			if _elapsed < DISPLAY_SECONDS + FADE_SECONDS:
				_draw_opacity()
				return
		_select_step(target)
	if target.is_empty():
		_finish()
		return
	_elapsed += delta
	_draw_opacity()

func record(action: StringName) -> void:
	if _active and _eligible and not _completed.has(action):
		_completed[action] = true
		_save_progress(false)

func note_motion(tiles: float) -> void:
	if _active and _eligible and not _completed.has(&"move"):
		_walked += tiles
		if _walked >= MOVE_TILES:
			record(&"move")

func note_look(radians: float) -> void:
	if _active and _eligible and not _completed.has(&"aim"):
		_turned += radians
		if _turned >= AIM_RADIANS:
			record(&"aim")

func toggle() -> bool:
	if not _eligible:
		return false
	if _active:
		if visible:
			_finish()
		else:
			_elapsed = -START_DELAY
	else:
		_active = true
		_completed.clear()
		_walked = 0.0
		_turned = 0.0
		_select_step(&"")
	return true

func _next_step(can_reload: bool) -> StringName:
	for row in STEPS:
		var action: StringName = row[0]
		if not _completed.has(action) and (action != &"reload" or can_reload):
			return action
	return &""

func _select_step(action: StringName) -> void:
	_step = action
	_elapsed = -START_DELAY
	hide()
	_update_binding_hint()
	for row in STEPS:
		if row[0] == action:
			_key.text = _binding_labels.get(action, row[1])
			_caption.text = row[2]
			return

func _draw_opacity() -> void:
	modulate.a = clampf(minf(_elapsed / 0.12, (DISPLAY_SECONDS + FADE_SECONDS - _elapsed) / FADE_SECONDS), 0.0, 1.0)
	visible = modulate.a > 0.0

func _finish() -> void:
	_active = false
	hide()
	_save_progress(true)

func _save_progress(completed: bool) -> void:
	if not _settings_path.is_empty():
		var config := ConfigFile.new()
		config.load(_settings_path)
		config.set_value("onboarding", "completed_steps", _completed.keys())
		if completed:
			config.set_value("onboarding", "guided", true)
		config.save(_settings_path)

func _surface(fill: Color, border: Color, padding: float) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(1)
	style.content_margin_left = padding
	style.content_margin_right = padding
	style.content_margin_top = 4
	style.content_margin_bottom = 4
	return style

func _style_label(label: Label, pixels: int, tone: Color) -> void:
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_color_override("font_color", tone)
	label.add_theme_font_size_override("font_size", pixels)
