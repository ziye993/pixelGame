extends CanvasLayer
class_name PauseMenu

signal leave_match_requested
signal quit_requested
signal settings_changed(master_volume: float, shake_scale: float)
signal mouse_sensitivity_changed(multiplier: float)
signal reduced_flashing_changed(enabled: bool)
signal bindings_changed
signal cue_requested(cue: String)

const DisplayTrialScript := preload("res://ui/display_mode_trial.gd")
const KeyBindingsScript := preload("res://input/key_bindings.gd")
const SETTINGS_PATH := "user://pixdog-player-settings.cfg"
const MOUSE_MIN := 25.0
const MOUSE_MAX := 300.0
const KEY_CAPTURE_MS := 5000
const BINDING_DIALOGS := ["binding_capture", "binding_swap", "binding_reset"]
var BINDING_HELP := {
	&"jump": Locale.tr_key("settings.guardians.can.still.press.the.spacebar.to.59eff3"),
	&"sprint": Locale.tr_key("settings.shift.can.still.be.used.for.vaulting.and.g.49ae70"),
	&"weapon_slot_1": Locale.tr_key("settings.the.numbers.in.the.main.key.area.prioritiz.fd8116"),
	&"weapon_slot_2": Locale.tr_key("settings.the.numbers.in.the.main.key.area.prioritiz.ecb33f"),
	&"weapon_slot_3": Locale.tr_key("settings.the.numbers.in.the.main.key.area.prioritiz.e991eb"),
}
const PAPER := Color("#f2f7ff")
const MUTED := Color("#b6c7d7")
const MINT := Color("#63ead2")
const YELLOW := Color("#ffe334")
const PANEL := Color("#0b1524")
const EDGE := Color("#436172")
const DANGER := Color("#ff7480")

var _font := SystemFont.new()
var _page := "menu"
var _in_lobby := false
var _master_gain := 1.0
var _camera_shake := 1.0
var _mouse_sensitivity := 1.0
var _reduced_flashing := false
var settings_path := SETTINGS_PATH
var _confirmed_display_mode := Window.MODE_FULLSCREEN
var _saved_window_bounds := Rect2i()
var _display_trial: DisplayTrialScript
var _display_available := false
var _trial_return_page := ""
var _display_feedback := ""
var _bindings := KeyBindingsScript.new()
var _binding_action := &""
var _binding_deadline := 0
var _binding_conflict_key := KEY_NONE
var _binding_message := ""
var _binding_issue := ""
var _keyboard_layout := -1
var _channel_gains := {
	TemporaryAudio.WEAPON_BUS: 1.0,
	TemporaryAudio.IMPACT_BUS: 1.0,
	TemporaryAudio.INTERFACE_BUS: 1.0,
	NeonMusic.MUSIC_BUS: 0.8,
}
var _save_timer := Timer.new()
var _panel: PanelContainer
var _content: VBoxContainer
var _menu_rows: VBoxContainer
var _settings_page: VBoxContainer
var _settings_scroll: ScrollContainer
var _settings_rows: VBoxContainer
var _settings_focus: Array[Control] = []
var _settings_categories: HBoxContainer
var _display_rows: VBoxContainer
var _control_rows: VBoxContainer
var _binding_page: VBoxContainer
var _binding_scroll: ScrollContainer
var _binding_rows: VBoxContainer
var _binding_buttons: Dictionary = {}
var _binding_footer: HBoxContainer
var _binding_reset: Button
var _binding_back: Button
var _confirmation_rows: VBoxContainer
var _heading: Label
var _detail: Label
var _resume: Button
var _leave: Button
var _quit: Button
var _settings: Button
var _settings_back: Button
var _language_caption: Label
var _language_options: OptionButton
var _cancel: Button
var _confirm: Button
var _volume_slider: HSlider
var _shake_slider: HSlider
var _reduce_flashing: CheckButton
var _display_entry: Button
var _control_entry: Button
var _binding_entry: Button
var _display_current: Label
var _display_modes: OptionButton
var _preview_display: Button
var _display_back: Button
var _mouse_slider: HSlider
var _reset_mouse: Button
var _control_back: Button

func build() -> void:
	name = "PAUSE_MENU"
	layer = 30
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)
	_display_available = DisplayServer.get_name() != "headless"
	_display_trial = DisplayTrialScript.new(get_window())
	_keyboard_layout = KeyBindingsScript.layout_index()
	_font.font_names = PackedStringArray(["Segoe UI", "Yu Gothic UI", "Meiryo UI", "Noto Sans CJK JP", "sans-serif"])
	var dim := ColorRect.new()
	dim.color = Color("#060d18bd")
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.add_child(center)
	_panel = PanelContainer.new()
	var shell := _style(PANEL, EDGE)
	shell.border_width_top = 3
	shell.border_color = MINT
	shell.content_margin_left = 26
	shell.content_margin_right = 26
	shell.content_margin_top = 22
	shell.content_margin_bottom = 22
	_panel.add_theme_stylebox_override("panel", shell)
	center.add_child(_panel)
	_content = VBoxContainer.new()
	_content.add_theme_constant_override("separation", 12)
	_panel.add_child(_content)
	_heading = _label(_content, Locale.tr_key("settings.text.708245"), 26, PAPER)
	_detail = _label(_content, "", 15, MUTED)
	_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	_menu_rows = _rows(_content)
	_resume = _button(_menu_rows, Locale.tr_key("settings.continue.0f3f4d"), true)
	_resume.pressed.connect(close)
	_settings = _button(_menu_rows, Locale.tr_key("settings.settings.ini.7debf9"))
	_settings.pressed.connect(_show_page.bind("settings"))
	_leave = _button(_menu_rows, Locale.tr_key("settings.back.525f89"))
	_leave.pressed.connect(_show_page.bind("leave"))
	_quit = _button(_menu_rows, Locale.tr_key("settings.exit.game.2db86d"))
	_quit.pressed.connect(_show_page.bind("quit"))

	_settings_page = _rows(_content)
	_settings_categories = HBoxContainer.new()
	_settings_categories.add_theme_constant_override("separation", 8)
	_settings_page.add_child(_settings_categories)
	_display_entry = _button(_settings_categories, Locale.tr_key("settings.display.71b677"))
	_display_entry.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_display_entry.disabled = not _display_available
	_display_entry.pressed.connect(_show_page.bind("display"))
	_control_entry = _button(_settings_categories, Locale.tr_key("settings.mouse.dec974"))
	_control_entry.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_control_entry.pressed.connect(_show_page.bind("controls"))
	_binding_entry = _button(_settings_categories, Locale.tr_key("settings.keystroke.02eafa"))
	_binding_entry.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_binding_entry.pressed.connect(_show_page.bind("bindings"))
	_settings_scroll = ScrollContainer.new()
	_settings_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_settings_scroll.follow_focus = true
	_settings_page.add_child(_settings_scroll)
	_settings_rows = _rows(_settings_scroll)
	_settings_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# Six audio rows plus language, shake and flashing must fit 540p unscrolled.
	_settings_rows.add_theme_constant_override("separation", 3)
	_read_settings()
	_build_language_setting()
	_volume_slider = _setting(_settings_rows, Locale.tr_key("settings.master.volume.5b292b"), _master_gain, 1.0)
	_volume_slider.value_changed.connect(_update_volume)
	_add_channel_setting(Locale.tr_key("settings.weapon.sound.effects.aff564"), TemporaryAudio.WEAPON_BUS)
	_add_channel_setting(Locale.tr_key("settings.hits.and.injuries.69cd86"), TemporaryAudio.IMPACT_BUS)
	_add_channel_setting(Locale.tr_key("settings.interface.and.alerts.880fab"), TemporaryAudio.INTERFACE_BUS)
	_add_channel_setting(Locale.tr_key("settings.music.4f1c2a"), NeonMusic.MUSIC_BUS)
	_shake_slider = _setting(_settings_rows, Locale.tr_key("settings.camera.shake.334b3f"), _camera_shake, 5.0)
	_shake_slider.value_changed.connect(_update_shake)
	_reduce_flashing = CheckButton.new()
	_reduce_flashing.text = Locale.tr_key("settings.reduce.hit.and.deployment.effects.bc81ae")
	_reduce_flashing.add_theme_font_override("font", _font)
	_reduce_flashing.add_theme_font_size_override("font_size", 16)
	_reduce_flashing.custom_minimum_size.y = 32.0
	_reduce_flashing.button_pressed = _reduced_flashing
	_reduce_flashing.toggled.connect(_update_flashing)
	_settings_rows.add_child(_reduce_flashing)
	_settings_focus.append(_reduce_flashing)
	if _display_available:
		_settings_focus.append(_display_entry)
	_settings_focus.append(_control_entry)
	_settings_focus.append(_binding_entry)
	_settings_back = _button(_settings_page, Locale.tr_key("settings.back.to.menu.3c119f"))
	_settings_back.pressed.connect(_show_page.bind("menu"))
	_settings_focus.append(_settings_back)
	_build_display_options()
	_build_control_options()
	_build_binding_options()

	_confirmation_rows = _rows(_content)
	_cancel = _button(_confirmation_rows, Locale.tr_key("settings.cancel.4d0b46"), true)
	_cancel.pressed.connect(_cancel_confirmation)
	_confirm = _button(_confirmation_rows, Locale.tr_key("settings.confirmation.b56d9a"))
	_confirm.add_theme_color_override("font_color", DANGER)
	_confirm.pressed.connect(_accept_confirmation)
	_bind_focus_cycle(_settings_focus)
	_bind_focus_cycle([_cancel, _confirm])

	_save_timer.one_shot = true
	_save_timer.wait_time = 0.25
	_save_timer.timeout.connect(_save_settings)
	add_child(_save_timer)
	Locale.locale_changed.connect(_refresh_language_setting)
	_apply_volume(&"Master", _master_gain)
	for bus in _channel_gains:
		_apply_volume(bus, _channel_gains[bus])
	get_viewport().size_changed.connect(_fit, CONNECT_DEFERRED)
	_detail.minimum_size_changed.connect(_fit, CONNECT_DEFERRED)
	_settings_rows.minimum_size_changed.connect(_fit, CONNECT_DEFERRED)
	_binding_rows.minimum_size_changed.connect(_fit, CONNECT_DEFERRED)
	get_window().focus_exited.connect(_on_binding_focus_lost)
	get_window().focus_entered.connect(_refresh_keyboard_layout)
	_show_page("menu")

func set_lobby(enabled: bool) -> void:
	_in_lobby = enabled
	_leave.visible = not enabled
	_resume.text = Locale.tr_key("settings.back.525f89") if enabled else Locale.tr_key("settings.continue.0f3f4d")
	_bind_menu_focus()

func open() -> void:
	_refresh_keyboard_layout()
	show()
	_page = "menu"
	_show_page("menu")
	cue_requested.emit("menu_open")

func close() -> void:
	if _display_trial.is_active():
		_display_trial.cancel()
		set_process(false)
		_trial_return_page = ""
	if _page in BINDING_DIALOGS:
		_binding_action = &""
		set_process(false)
	_flush_settings()
	hide()

func handle_escape() -> void:
	if not visible:
		open()
	elif _page == "display_trial":
		_finish_display_trial(false)
	elif _page in BINDING_DIALOGS:
		_return_to_bindings(Locale.tr_key("settings.changes.have.been.canceled.60c60a"))
	elif _page in ["display", "controls", "bindings"]:
		_show_page("settings")
	elif _page != "menu":
		_show_page("menu")
	else:
		close()

func master_volume() -> float:
	return _master_gain

func shake_scale() -> float:
	return _camera_shake

func mouse_sensitivity() -> float:
	return _mouse_sensitivity

func reduced_flashing() -> bool:
	return _reduced_flashing

func key_bindings() -> KeyBindingsScript:
	return _bindings

func consume_binding_input(event: InputEvent) -> bool:
	if not event is InputEventKey:
		return false
	if _bindings.consume_suppressed(event):
		return true
	if not visible or _page != "binding_capture":
		return false
	if not event.pressed or event.echo:
		return true
	var key := KeyBindingsScript.physical_for(event)
	var additional_modifier: bool = ((event.ctrl_pressed and key != KEY_CTRL)
		or (event.alt_pressed and key != KEY_ALT)
		or (event.shift_pressed and key != KEY_SHIFT)
		or (event.meta_pressed and key != KEY_META))
	_bindings.suppress_until_release(key)
	if key == KEY_ESCAPE:
		_return_to_bindings(Locale.tr_key("settings.changes.have.been.canceled.60c60a"))
	elif Time.get_ticks_msec() >= _binding_deadline:
		_return_to_bindings(Locale.tr_key("settings.waiting.for.the.button.to.time.out.7af170"))
	elif additional_modifier:
		_binding_issue = Locale.tr_key("settings.please.press.a.single.key.without.using.an.753fdf")
		_refresh_binding_capture()
	else:
		_propose_key(event)
	return true

func apply_display_preferences() -> void:
	if _display_available:
		_display_trial.apply_saved(_confirmed_display_mode, _saved_window_bounds)

func preview_next_display_mode() -> bool:
	if not _display_available:
		return false
	if _display_trial.is_active():
		_finish_display_trial(false)
		return true
	var mode := Window.MODE_WINDOWED if _display_trial.current_mode() == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN
	return _begin_display_trial(mode)

func _show_page(page: String) -> void:
	var previous := _page
	_page = page
	_menu_rows.visible = page == "menu"
	_settings_page.visible = page == "settings"
	_display_rows.visible = page == "display"
	_control_rows.visible = page == "controls"
	_binding_page.visible = page == "bindings"
	_confirmation_rows.visible = page in ["leave", "quit", "display_trial"] or page in BINDING_DIALOGS
	_confirm.visible = page != "binding_capture"
	if _confirm.visible:
		_bind_focus_cycle([_cancel, _confirm])
	else:
		_bind_focus_cycle([_cancel])
	_cancel.text = Locale.tr_key("settings.restore.original.mode.b79456") if page == "display_trial" else Locale.tr_key("settings.cancel.4d0b46")
	_confirm.add_theme_color_override("font_color", DANGER if page in ["leave", "quit"] else PAPER)
	match page:
		"menu":
			_heading.text = Locale.tr_key("settings.text.708245")
			_detail.text = Locale.tr_key("settings.the.game.is.still.in.progress.833a09") if not _in_lobby else ""
			_bind_menu_focus()
			var return_focus := {"settings": _settings, "leave": _leave, "quit": _quit}
			_focus(return_focus.get(previous, _resume))
		"settings":
			_heading.text = Locale.tr_key("settings.settings.ini.7debf9")
			_detail.text = Locale.tr_key("settings.volume.and.comfort.options.take.effect.imm.9477ae")
			_settings_scroll.scroll_vertical = 0
			var return_focus := {"display": _display_entry, "controls": _control_entry, "bindings": _binding_entry}
			_focus(return_focus.get(previous, _volume_slider))
		"display":
			_heading.text = Locale.tr_key("settings.display.71b677")
			_detail.text = _display_feedback
			_display_feedback = ""
			_sync_display_options()
			_focus(_display_modes)
		"controls":
			_heading.text = Locale.tr_key("settings.mouse.dec974")
			_detail.text = Locale.tr_key("settings.adjust.the.turning.speed.of.the.first.pers.a5c83c")
			_focus(_mouse_slider)
		"bindings":
			_heading.text = Locale.tr_key("settings.keystroke.02eafa")
			_detail.text = _binding_message if not _binding_message.is_empty() else Locale.tr_key("settings.use.the.arrow.keys.to.move.and.the.number.c8b3a7")
			_binding_message = ""
			_sync_binding_rows()
			_focus_binding_button(_binding_buttons.get(_binding_action, _binding_buttons[&"move_up"]))
		"binding_capture":
			_heading.text = Locale.tr_key("settings.change.keybindings.4593a0")
			_refresh_binding_capture()
			_focus(_cancel)
		"binding_swap":
			_heading.text = Locale.tr_key("settings.swap.keys.5504fa")
			_confirm.text = Locale.tr_key("settings.swap.keys.30f770")
			var other := _bindings.conflict_for(_binding_action, _binding_conflict_key)
			_detail.text = Locale.tr_key("settings.will.be.replaced.by.will.be.replaced.by.244505") % [
				KeyBindingsScript.title(_binding_action), KeyBindingsScript.key_label(_binding_conflict_key),
				KeyBindingsScript.title(other), _bindings.label(_binding_action),
			]
			_focus(_cancel)
		"binding_reset":
			_heading.text = Locale.tr_key("settings.restore.default.keys.34e810")
			_detail.text = Locale.tr_key("settings.keys.will.be.restored.to.default.a0cf54") % KeyBindingsScript.ACTIONS.size()
			_confirm.text = Locale.tr_key("settings.kembalikan.ke.default.a19193")
			_focus(_cancel)
		"display_trial":
			_heading.text = Locale.tr_key("settings.keep.display.mode.363c7d")
			_confirm.text = Locale.tr_key("settings.retain.display.mode.54ca8c")
			_refresh_display_trial()
			_focus(_cancel)
		"leave":
			_heading.text = Locale.tr_key("settings.back.525f89")
			_detail.text = Locale.tr_key("settings.are.you.sure.you.want.to.leave.the.current.0cb464")
			_confirm.text = Locale.tr_key("settings.leave.the.game.41b4ff")
			_focus(_cancel)
		"quit":
			_heading.text = Locale.tr_key("settings.exit.game.2db86d")
			_detail.text = Locale.tr_key("settings.are.you.sure.you.want.to.close.pixdog.44c79b")
			_confirm.text = Locale.tr_key("settings.exit.pixdog.d927b3")
			_focus(_cancel)
	_detail.visible = not _detail.text.is_empty()
	_fit()

func _fit() -> void:
	var viewport_size := get_viewport().get_visible_rect().size
	_panel.custom_minimum_size.x = maxf(0.0, minf(420.0, viewport_size.x - 32.0))
	var chrome := _panel.get_theme_stylebox("panel").get_minimum_size().y
	chrome += _heading.get_combined_minimum_size().y + _settings_back.get_combined_minimum_size().y
	chrome += _settings_categories.get_combined_minimum_size().y
	chrome += 2 * _settings_page.get_theme_constant("separation") + _content.get_theme_constant("separation")
	if _detail.visible:
		chrome += _detail.get_combined_minimum_size().y + _content.get_theme_constant("separation")
	var body_height := _settings_rows.get_combined_minimum_size().y
	_settings_scroll.custom_minimum_size.y = minf(body_height, maxf(48.0, viewport_size.y - 32.0 - chrome))
	var binding_chrome := _panel.get_theme_stylebox("panel").get_minimum_size().y
	binding_chrome += _heading.get_combined_minimum_size().y + _binding_footer.get_combined_minimum_size().y
	binding_chrome += _binding_page.get_theme_constant("separation") + _content.get_theme_constant("separation")
	if _detail.visible:
		binding_chrome += _detail.get_combined_minimum_size().y + _content.get_theme_constant("separation")
	_binding_scroll.custom_minimum_size.y = minf(_binding_rows.get_combined_minimum_size().y, maxf(48.0, viewport_size.y - 32.0 - binding_chrome))

func _bind_menu_focus() -> void:
	if _in_lobby:
		_bind_focus_cycle([_resume, _settings, _quit])
	else:
		_bind_focus_cycle([_resume, _settings, _leave, _quit])

func _bind_focus_cycle(controls: Array[Control]) -> void:
	for index in controls.size():
		var current := controls[index]
		var next := controls[(index + 1) % controls.size()]
		var previous := controls[posmod(index - 1, controls.size())]
		current.focus_next = current.get_path_to(next)
		current.focus_previous = current.get_path_to(previous)
		current.focus_neighbor_bottom = current.focus_next
		current.focus_neighbor_top = current.focus_previous

func _focus(control: Control) -> void:
	if control.is_visible_in_tree():
		control.grab_focus()

func _accept_confirmation() -> void:
	if _page == "display_trial":
		_finish_display_trial(true)
		return
	if _page == "binding_swap":
		if _bindings.bind(_binding_action, _binding_conflict_key, true):
			_finish_binding_change(Locale.tr_key("settings.keys.have.been.swapped.aaed06"))
		else:
			_return_to_bindings(Locale.tr_key("settings.the.key.mapping.has.changed.please.reconfi.d6fb2a"))
		return
	if _page == "binding_reset":
		_bindings.reset()
		_finish_binding_change(Locale.tr_key("settings.default.keys.have.been.restored.b5d375"))
		return
	var leaving_match := _page == "leave"
	close()
	if leaving_match:
		leave_match_requested.emit()
		cue_requested.emit("menu_confirm")
	else:
		quit_requested.emit()

func _cancel_confirmation() -> void:
	if _page == "display_trial":
		_finish_display_trial(false)
	elif _page in BINDING_DIALOGS:
		_return_to_bindings(Locale.tr_key("settings.changes.have.been.canceled.60c60a"))
	else:
		_show_page("menu")

func _build_display_options() -> void:
	_display_rows = _rows(_content)
	_display_current = _label(_display_rows, "", 16, MUTED)
	_display_modes = OptionButton.new()
	_display_modes.custom_minimum_size.y = 43.0
	_display_modes.accessibility_name = Locale.tr_key("settings.display.mode.4a8bb8")
	_display_modes.add_theme_font_override("font", _font)
	_display_modes.add_theme_font_size_override("font_size", 17)
	_display_modes.add_theme_stylebox_override("normal", _style(Color("#162437"), EDGE))
	_display_modes.add_item(Locale.tr_key("settings.window.a70a15"), Window.MODE_WINDOWED)
	_display_modes.add_item(Locale.tr_key("settings.full.screen.borderless.96029b"), Window.MODE_FULLSCREEN)
	_display_modes.item_selected.connect(func(_index: int) -> void: _refresh_display_apply())
	_display_rows.add_child(_display_modes)
	_preview_display = _button(_display_rows, Locale.tr_key("settings.trial.display.mode.2c339f"))
	_preview_display.pressed.connect(func() -> void: _begin_display_trial(_display_modes.get_selected_id()))
	_display_back = _button(_display_rows, Locale.tr_key("settings.go.to.bricks.settings.f3b154"))
	_display_back.pressed.connect(_show_page.bind("settings"))

func _build_control_options() -> void:
	_control_rows = _rows(_content)
	_mouse_slider = _setting(_control_rows, Locale.tr_key("settings.mouse.sensitivity.dbc9d6"), _mouse_sensitivity, 5.0, MOUSE_MIN, MOUSE_MAX, false)
	_mouse_slider.value_changed.connect(_update_mouse)
	_reset_mouse = _button(_control_rows, Locale.tr_key("settings.restore.to.default.100.a7fa2e"))
	_reset_mouse.pressed.connect(func() -> void: _mouse_slider.value = 100.0)
	_control_back = _button(_control_rows, Locale.tr_key("settings.go.to.bricks.settings.f3b154"))
	_control_back.pressed.connect(_show_page.bind("settings"))
	_bind_focus_cycle([_mouse_slider, _reset_mouse, _control_back])

func _build_language_setting() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	_settings_rows.add_child(row)
	_language_caption = _label(row, "", 17, PAPER)
	_language_caption.custom_minimum_size.x = 108
	_language_options = OptionButton.new()
	_language_options.custom_minimum_size.y = 36
	_language_options.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_language_options.add_theme_font_override("font", _font)
	_language_options.add_theme_font_size_override("font_size", 16)
	row.add_child(_language_options)
	_language_options.item_selected.connect(_select_language)
	_settings_focus.append(_language_options)
	_refresh_language_setting()

func _select_language(index: int) -> void:
	if index >= 0 and index < GameLocale.SUPPORTED.size():
		Locale.set_locale(GameLocale.SUPPORTED[index])

func _refresh_language_setting(_code := "") -> void:
	if _language_options == null:
		return
	_language_caption.text = Locale.tr_key("settings.language")
	_language_options.clear()
	_language_options.add_item(Locale.tr_key("settings.language.enUS"))
	_language_options.add_item(Locale.tr_key("settings.language.jaJP"))
	var selected := GameLocale.SUPPORTED.find(Locale.current())
	_language_options.select(maxi(0, selected))
	_language_options.accessibility_name = _language_caption.text

func _build_binding_options() -> void:
	_binding_page = _rows(_content)
	_binding_scroll = ScrollContainer.new()
	_binding_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_binding_scroll.follow_focus = true
	_binding_page.add_child(_binding_scroll)
	_binding_rows = _rows(_binding_scroll)
	_binding_rows.add_theme_constant_override("separation", 6)
	_binding_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var focus: Array[Control] = []
	for action in KeyBindingsScript.ACTIONS:
		if action == &"move_up":
			_label(_binding_rows, Locale.tr_key("settings.move.591f3a"), 13, MINT)
		elif action == &"interact":
			_label(_binding_rows, Locale.tr_key("settings.interaction.and.equipment.af7929"), 13, MINT)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		_binding_rows.add_child(row)
		var caption := _label(row, KeyBindingsScript.title(action), 17, PAPER)
		caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		var key := _button(row, "")
		key.custom_minimum_size = Vector2(106, 38)
		key.accessibility_name = KeyBindingsScript.title(action)
		key.tooltip_text = str(BINDING_HELP.get(action, ""))
		key.pressed.connect(_begin_binding_capture.bind(action))
		_binding_buttons[action] = key
		focus.append(key)
	_binding_footer = HBoxContainer.new()
	_binding_footer.add_theme_constant_override("separation", 8)
	_binding_page.add_child(_binding_footer)
	_binding_reset = _button(_binding_footer, Locale.tr_key("settings.kembalikan.ke.default.a19193"))
	_binding_reset.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_binding_reset.pressed.connect(_show_page.bind("binding_reset"))
	_binding_back = _button(_binding_footer, Locale.tr_key("settings.go.to.bricks.settings.f3b154"))
	_binding_back.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_binding_back.pressed.connect(_show_page.bind("settings"))
	focus.append_array([_binding_reset, _binding_back])
	_bind_focus_cycle(focus)
	_sync_binding_rows()

func _sync_binding_rows() -> void:
	for action in KeyBindingsScript.ACTIONS:
		var button: Button = _binding_buttons[action]
		button.text = _bindings.label(action)
		button.accessibility_description = Locale.tr_key("settings.current.key.binding.274ccb") % button.text
		if not button.tooltip_text.is_empty():
			button.accessibility_description += "。" + button.tooltip_text

func _focus_binding_button(button: Control) -> void:
	_focus(button)
	await get_tree().process_frame
	if _page == "bindings" and button.has_focus():
		_binding_scroll.ensure_control_visible(button)

func _begin_binding_capture(action: StringName) -> void:
	if _page != "bindings":
		return
	_binding_action = action
	_binding_deadline = Time.get_ticks_msec() + KEY_CAPTURE_MS
	_binding_issue = ""
	_show_page("binding_capture")
	set_process(true)

func _propose_key(event: InputEventKey) -> void:
	var key := KeyBindingsScript.physical_for(event)
	_binding_issue = _bindings.capture_blocked_reason(_binding_action, event)
	if not _binding_issue.is_empty():
		_refresh_binding_capture()
		return
	if key == _bindings.key_for(_binding_action):
		_return_to_bindings(Locale.tr_key("settings.the.current.key.binding.has.been.reserved.35ea16"))
		return
	var other := _bindings.conflict_for(_binding_action, key)
	if other != &"":
		if not _bindings.blocked_reason(other, _bindings.key_for(_binding_action)).is_empty():
			_binding_issue = Locale.tr_key("settings.is.already.used.for.please.change.the.key.b6d96e") % [KeyBindingsScript.key_label(key), KeyBindingsScript.title(other)]
			_refresh_binding_capture()
			return
		_binding_conflict_key = key
		set_process(false)
		_show_page("binding_swap")
		return
	if _bindings.bind(_binding_action, key):
		_finish_binding_change(Locale.tr_key("settings.has.been.changed.to.dbd786") % [KeyBindingsScript.title(_binding_action), _bindings.label(_binding_action)])

func _refresh_binding_capture() -> void:
	var seconds := ceili(maxi(0, _binding_deadline - Time.get_ticks_msec()) / 1000.0)
	var instruction := _binding_issue if not _binding_issue.is_empty() else Locale.tr_key("settings.press.the.new.key.esc.to.cancel.f9a58b")
	var caption := Locale.tr_key("settings.current.seconds.9ef82c") % [KeyBindingsScript.title(_binding_action), _bindings.label(_binding_action), instruction, seconds]
	if _detail.text != caption:
		_detail.text = caption

func _finish_binding_change(message: String) -> void:
	_save_timer.stop()
	var saved := _save_settings() == OK
	bindings_changed.emit()
	_return_to_bindings(message if saved else Locale.tr_key("settings.applied.this.time.saving.failed.745d2d") % message)

func _return_to_bindings(message: String) -> void:
	set_process(false)
	_binding_issue = ""
	_binding_message = message
	_show_page("bindings")
	_binding_action = &""
	_binding_conflict_key = KEY_NONE

func _on_binding_focus_lost() -> void:
	if visible and _page in BINDING_DIALOGS:
		_return_to_bindings(Locale.tr_key("settings.window.lost.focus.changes.canceled.a4b713"))

func _refresh_keyboard_layout() -> void:
	var layout := KeyBindingsScript.layout_index()
	if layout != _keyboard_layout:
		_keyboard_layout = layout
		_sync_binding_rows()
		bindings_changed.emit()

func _sync_display_options() -> void:
	var mode := _display_trial.current_mode()
	_display_current.text = Locale.tr_key("settings.current.mode.27ef09") % (Locale.tr_key("settings.window.a70a15") if mode == Window.MODE_WINDOWED else Locale.tr_key("settings.full.screen.borderless.96029b"))
	_display_modes.select(_display_modes.get_item_index(mode))
	_refresh_display_apply()

func _refresh_display_apply() -> void:
	_preview_display.disabled = _display_modes.get_selected_id() == _display_trial.current_mode()
	var focus: Array[Control] = [_display_modes, _display_back]
	if not _preview_display.disabled:
		focus.insert(1, _preview_display)
	_bind_focus_cycle(focus)

func _begin_display_trial(mode: Window.Mode) -> bool:
	if not _display_available or not _display_trial.begin(mode, Time.get_ticks_msec()):
		return false
	_trial_return_page = _page if visible else ""
	show()
	_show_page("display_trial")
	set_process(true)
	return true

func _process(_delta: float) -> void:
	if _page == "binding_capture":
		if Time.get_ticks_msec() >= _binding_deadline:
			_return_to_bindings(Locale.tr_key("settings.waiting.for.the.button.to.time.out.7af170"))
		else:
			_refresh_binding_capture()
	elif _display_trial.remaining_ms(Time.get_ticks_msec()) == 0:
		_finish_display_trial(false, true)
	else:
		_refresh_display_trial()

func _refresh_display_trial() -> void:
	var seconds := ceili(_display_trial.remaining_ms(Time.get_ticks_msec()) / 1000.0)
	var caption := Locale.tr_key("settings.the.original.display.mode.will.be.automati.c42de3") % seconds
	if _detail.text != caption:
		_detail.text = caption

func _finish_display_trial(keep: bool, timed_out := false) -> void:
	if not _display_trial.is_active():
		return
	set_process(false)
	if keep and _display_trial.confirm(Time.get_ticks_msec()):
		_confirmed_display_mode = _display_trial.current_mode()
		_saved_window_bounds = _display_trial.windowed_bounds()
		_save_timer.stop()
		if _save_settings() == OK:
			_display_feedback = Locale.tr_key("settings.display.mode.retained.56d305")
		else:
			_display_feedback = Locale.tr_key("settings.this.display.mode.has.been.reserved.and.ca.f180ac")
	else:
		_display_trial.cancel()
		_display_feedback = Locale.tr_key("settings.the.trial.period.has.ended.the.original.di.0a1eb4") if timed_out else Locale.tr_key("settings.the.original.display.mode.has.been.restore.0a9975")
	var return_page := _trial_return_page
	_trial_return_page = ""
	if return_page.is_empty():
		_display_feedback = ""
		close()
	else:
		_show_page(return_page)

func _rows(parent: Control) -> VBoxContainer:
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 8)
	parent.add_child(rows)
	return rows

func _style(fill: Color, stroke: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = stroke
	box.set_border_width_all(1)
	return box

func _button(parent: Control, title: String, primary := false) -> Button:
	var button := Button.new()
	button.text = title
	button.custom_minimum_size.y = 43
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_override("font", _font)
	button.add_theme_font_size_override("font_size", 17)
	button.add_theme_stylebox_override("normal", _style(YELLOW if primary else Color("#162437"), YELLOW if primary else EDGE))
	button.add_theme_stylebox_override("hover", _style(Color("#fff07c") if primary else Color("#203847"), MINT))
	button.add_theme_stylebox_override("pressed", _style(Color("#d5b528") if primary else Color("#10232e"), MINT))
	var focus := _style(Color.TRANSPARENT, Color.WHITE)
	focus.draw_center = false
	focus.set_border_width_all(2)
	button.add_theme_stylebox_override("focus", focus)
	if primary:
		for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			button.add_theme_color_override(state, PANEL)
	parent.add_child(button)
	return button

func _label(parent: Control, text: String, size: int, tint: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_override("font", _font)
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", tint)
	parent.add_child(label)
	return label

func _setting(parent: VBoxContainer, title: String, value: float, step: float, minimum := 0.0, maximum := 100.0, collect_focus := true) -> HSlider:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	parent.add_child(row)
	var caption := _label(row, title, 17, PAPER)
	caption.custom_minimum_size.x = 108
	var slider := HSlider.new()
	slider.min_value = minimum
	slider.max_value = maximum
	slider.step = step
	slider.value = value * 100.0
	slider.custom_minimum_size.y = 28
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.accessibility_name = title
	row.add_child(slider)
	var amount := _label(row, "%d%%" % roundi(value * 100.0), 17, MINT)
	amount.custom_minimum_size.x = 48
	amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	slider.value_changed.connect(func(changed: float) -> void: amount.text = "%d%%" % roundi(changed))
	if collect_focus:
		_settings_focus.append(slider)
	return slider

func _add_channel_setting(title: String, bus: StringName) -> void:
	var slider := _setting(_settings_rows, title, _channel_gains[bus], 1.0)
	slider.value_changed.connect(_update_channel.bind(bus))

func _update_volume(percent: float) -> void:
	_master_gain = percent / 100.0
	_apply_volume(&"Master", _master_gain)
	_settings_updated()

func _update_channel(percent: float, bus: StringName) -> void:
	var gain := percent / 100.0
	_channel_gains[bus] = gain
	_apply_volume(bus, gain)
	_settings_updated()

func _update_shake(percent: float) -> void:
	_camera_shake = percent / 100.0
	_settings_updated()

func _update_mouse(percent: float) -> void:
	_mouse_sensitivity = percent / 100.0
	_save_timer.start()
	mouse_sensitivity_changed.emit(_mouse_sensitivity)

func _update_flashing(enabled: bool) -> void:
	_reduced_flashing = enabled
	_save_timer.start()
	reduced_flashing_changed.emit(enabled)

func _settings_updated() -> void:
	_save_timer.start()
	settings_changed.emit(_master_gain, _camera_shake)

func _apply_volume(bus: StringName, gain: float) -> void:
	var index := AudioServer.get_bus_index(bus)
	if index >= 0:
		AudioServer.set_bus_volume_db(index, linear_to_db(maxf(gain, 0.0001)))
		AudioServer.set_bus_mute(index, gain <= 0.0)

func _read_settings() -> void:
	var config := ConfigFile.new()
	if config.load(settings_path) == OK:
		_bindings.load_config(config)
		_master_gain = clampf(float(config.get_value("audio", "master", 1.0)), 0.0, 1.0)
		for bus in _channel_gains:
			_channel_gains[bus] = clampf(float(config.get_value("audio", str(bus).to_lower(), 1.0)), 0.0, 1.0)
		_camera_shake = clampf(float(config.get_value("accessibility", "camera_shake", 1.0)), 0.0, 1.0)
		_reduced_flashing = config.get_value("accessibility", "reduce_flashing", false) == true
		var saved_mouse: Variant = config.get_value("controls", "mouse_sensitivity", 1.0)
		if (saved_mouse is float or saved_mouse is int) and is_finite(float(saved_mouse)):
			_mouse_sensitivity = snappedf(clampf(float(saved_mouse), MOUSE_MIN / 100.0, MOUSE_MAX / 100.0), 0.05)
		if config.get_value("display", "window_mode", "fullscreen") == "windowed":
			_confirmed_display_mode = Window.MODE_WINDOWED
		var geometry: Variant = config.get_value("display", "windowed_bounds", Rect2i())
		if geometry is Rect2i:
			_saved_window_bounds = geometry

func _save_settings() -> Error:
	var config := ConfigFile.new()
	config.load(settings_path)
	config.set_value("audio", "master", _master_gain)
	for bus in _channel_gains:
		config.set_value("audio", str(bus).to_lower(), _channel_gains[bus])
	config.set_value("accessibility", "camera_shake", _camera_shake)
	config.set_value("accessibility", "reduce_flashing", _reduced_flashing)
	config.set_value("controls", "mouse_sensitivity", _mouse_sensitivity)
	config.set_value("display", "window_mode", "windowed" if _confirmed_display_mode == Window.MODE_WINDOWED else "fullscreen")
	config.set_value("display", "windowed_bounds", _saved_window_bounds)
	_bindings.save_config(config)
	var result := config.save(settings_path)
	if result != OK:
		push_warning("Unable to save PixDog player settings (%s)." % error_string(result))
	return result

func _flush_settings() -> void:
	if not _save_timer.is_stopped():
		_save_timer.stop()
		_save_settings()

func _exit_tree() -> void:
	if is_instance_valid(_display_trial) and _display_trial.is_active():
		_display_trial.cancel()
	_flush_settings()
