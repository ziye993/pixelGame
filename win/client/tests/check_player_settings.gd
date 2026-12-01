extends SceneTree

const MenuScript := preload("res://ui/pause_menu.gd")
const ViewScript := preload("res://presentation/temporary_view.gd")

var _failures := 0
var _mouse_values: Array[float] = []
var _flash_values: Array[bool] = []
var _settings_file := ""

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_settings_file = "user://pixdog-settings-test-%d.cfg" % OS.get_process_id()
	var old := ConfigFile.new()
	old.set_value("audio", "master", 0.42)
	old.set_value("accessibility", "camera_shake", 0.5)
	old.set_value("display", "window_mode", "unknown-mode")
	old.set_value("other", "untouched", "keep")
	_expect(old.save(_settings_file) == OK, "Isolated settings fixture creation")
	var viewport := SubViewport.new()
	viewport.size = Vector2i(960, 320)
	root.add_child(viewport)
	var menu := _create_menu(viewport)
	_expect(is_equal_approx(menu.master_volume(), 0.42) and is_equal_approx(menu.shake_scale(), 0.5), "Existing audio and shake preferences load")
	_expect(menu.mouse_sensitivity() == 1.0 and not menu.reduced_flashing(), "New settings have neutral defaults")
	_expect(menu._confirmed_display_mode == Window.MODE_FULLSCREEN, "Unknown modes choose the original valid default")
	menu.mouse_sensitivity_changed.connect(func(value: float) -> void: _mouse_values.append(value))
	menu.reduced_flashing_changed.connect(func(value: bool) -> void: _flash_values.append(value))
	menu.set_lobby(true)
	menu.open()
	menu._settings.pressed.emit()
	menu._reduce_flashing.button_pressed = true
	menu._control_entry.pressed.emit()
	_expect(menu._page == "controls" and menu._mouse_slider.has_focus(), "Mouse settings open from the lobby with contained focus")
	menu._mouse_slider.value = 350.0
	menu._mouse_slider.value = 20.0
	menu._reset_mouse.pressed.emit()
	_expect(_mouse_values == [3.0, 0.25, 1.0], "Mouse sensitivity has bounds and an immediate 100 percent reset")
	_expect(_flash_values == [true], "Reduced flashing emits the new preference once")
	menu._mouse_slider.value = 175.0
	await process_frame
	await process_frame
	var card := menu._panel.get_global_rect()
	_expect(Rect2(16, 16, 928, 288).encloses(card) and card.encloses(menu._control_back.get_global_rect()), "Control settings and Return fit the short viewport")
	menu.handle_escape()
	_expect(menu._page == "settings" and menu._control_entry.has_focus(), "Escape returns one page and restores focus to Mouse")
	menu.close()
	menu.queue_free()
	await process_frame
	var reopened := _create_menu(viewport)
	_expect(reopened.mouse_sensitivity() == 1.75 and reopened.reduced_flashing(), "Mouse sensitivity and reduced flashing survive preference reload")
	var result := ConfigFile.new()
	_expect(result.load(_settings_file) == OK and result.get_value("other", "untouched", "") == "keep", "Saving preserves unrelated preferences")
	_check_display_trial(result)
	_check_look_and_comfort()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_settings_file))
	if _failures == 0:
		print("PLAYER_SETTINGS_CHECK_OK")
	quit(0 if _failures == 0 else 1)

func _check_display_trial(config: ConfigFile) -> void:
	config.set_value("display", "window_mode", "windowed")
	_expect(config.save(_settings_file) == OK, "Isolated committed Window mode fixture")
	# A hidden Window tracks its requested modes even on the headless backend.
	# Native resize and recovery are exercised separately on Windows.
	var window := Window.new()
	window.visible = false
	root.add_child(window)
	var menu := _create_menu(window)
	menu._display_available = true
	menu.apply_display_preferences()
	_expect(window.mode == Window.MODE_WINDOWED, "Startup applies the saved Window preference")
	_expect(menu.preview_next_display_mode() and menu._page == "display_trial", "F11 starts a display confirmation")
	_expect(config.load(_settings_file) == OK and config.get_value("display", "window_mode") == "windowed", "The pending mode is absent from player preferences")
	menu.handle_escape()
	_expect(not menu.visible and window.mode == Window.MODE_WINDOWED, "Escape restores Window and returns to the game")
	menu.preview_next_display_mode()
	menu._display_trial._deadline_ms = Time.get_ticks_msec()
	menu._process(0.0)
	_expect(not menu.visible and window.mode == Window.MODE_WINDOWED, "The expired trial restores Window and closes its modal")
	menu.preview_next_display_mode()
	menu._confirm.pressed.emit()
	_expect(window.mode == Window.MODE_FULLSCREEN and not menu.visible, "An in-time confirmation keeps the requested mode")
	_expect(config.load(_settings_file) == OK and config.get_value("display", "window_mode") == "fullscreen", "Keeping the mode updates player preferences immediately")
	window.queue_free()

func _create_menu(viewport: Viewport) -> MenuScript:
	var menu := MenuScript.new()
	menu.settings_path = _settings_file
	viewport.add_child(menu)
	menu.build()
	return menu

func _check_look_and_comfort() -> void:
	var view := ViewScript.new()
	root.add_child(view)
	view.build()
	view.set_first_person(true)
	view.set_mouse_sensitivity(1.0)
	var radians := view.MOUSE_LOOK_RADIANS_PER_PIXEL * 100.0
	var start := view.first_person_yaw
	view.look_first_person(Vector2(100, 0))
	_expect(is_equal_approx(view.first_person_yaw, start - radians), "100 percent preserves the old first-person turn per physical mouse pixel")
	view.set_mouse_sensitivity(1.75)
	view.look_first_person(Vector2(100, 0))
	_expect(is_equal_approx(view.first_person_yaw, start - radians * 2.75), "First-person turning uses the updated sensitivity")
	view.toggle_follow_view()
	view.set_free_look(true)
	var aim := view.first_person_yaw
	view.look_first_person(Vector2(100, 0))
	_expect(is_equal_approx(view._orbit_angles.x, -radians * 1.75) and is_equal_approx(view.first_person_yaw, aim), "Free look scales independently of body aim")
	view.set_free_look(false)
	view.look_mounted(Vector2(100, 0))
	_expect(is_equal_approx(view.mounted_look.x, -radians * 1.75), "Mounted turning uses the same preference")
	var feedback := view.combat_feedback()
	feedback.hurt(55)
	var regular_hurt: float = feedback.hurt_alpha()
	feedback.reduced_flashing = true
	_expect(is_equal_approx(feedback.hurt_alpha(), regular_hurt * 0.35), "Reduced mode leaves a readable but dimmer hurt edge")
	feedback._show_local_hit_mark(true)
	_expect(feedback.hit_mark_heavy() and feedback.hit_mark_alpha() > 0.0, "Reduced flashing retains the hit marker")
	view.queue_free()

func _expect(passed: bool, message: String) -> void:
	if not passed:
		_failures += 1
		push_error(message)
