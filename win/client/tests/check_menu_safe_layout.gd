extends SceneTree

const PauseScript := preload("res://ui/pause_menu.gd")
const SIZES: Array[Vector2i] = [
	Vector2i(960, 540), Vector2i(1280, 720), Vector2i(3440, 1440), Vector2i(960, 320),
]

var _failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var viewport := SubViewport.new()
	viewport.size = SIZES[0]
	root.add_child(viewport)
	var menu := PauseScript.new()
	viewport.add_child(menu)
	menu.build()
	menu.set_lobby(false)
	menu.open()
	_check(menu._resume.has_focus(), "Pause must initially focus Continue.")
	menu._settings.pressed.emit()

	for bounds in SIZES:
		viewport.size = bounds
		await process_frame
		await process_frame
		await process_frame
		var safe := Rect2(Vector2.ZERO, Vector2(bounds)).grow(-15.0)
		var card := menu._panel.get_global_rect()
		var return_button := menu._settings_back.get_global_rect()
		var body_height := menu._settings_rows.get_combined_minimum_size().y
		_check(safe.encloses(card) and card.encloses(return_button), "Settings or Return clipped at %s." % bounds)
		_check((menu._settings_scroll.size.y < body_height) == (bounds.y == 320), "Settings scroll budget incorrect at %s." % bounds)
		_check(menu._settings_back.find_next_valid_focus() == menu._settings_focus[0]
			and menu._settings_focus[0].find_prev_valid_focus() == menu._settings_back
			and menu._settings_focus[0].find_valid_focus_neighbor(SIDE_TOP) == menu._settings_back,
			"Keyboard traversal left Settings at %s." % bounds)

	var pinned_button := menu._settings_back.global_position
	menu._shake_slider.grab_focus()
	await process_frame
	await process_frame
	_check(menu._settings_scroll.scroll_vertical > 0
		and menu._settings_scroll.get_global_rect().encloses(menu._shake_slider.get_global_rect()),
		"Keyboard focus did not bring the last slider into view in the short window.")
	_check(menu._settings_back.global_position == pinned_button, "Return moved with the scrollable options.")

	menu.handle_escape()
	_check(menu._settings.has_focus() and menu._quit.find_next_valid_focus() == menu._resume,
		"Returning to Pause did not restore Settings or contain keyboard focus.")
	menu._leave.pressed.emit()
	_check(menu._cancel.has_focus() and menu._confirm.find_next_valid_focus() == menu._cancel,
		"Confirmation must initially focus Cancel and keep focus in the dialog.")
	menu.handle_escape()
	_check(menu._leave.has_focus(), "Cancel did not restore the action that opened confirmation.")

	if _failures == 0:
		print("MENU_SAFE_LAYOUT_CHECK_OK")
	quit(0 if _failures == 0 else 1)

func _check(passed: bool, message: String) -> void:
	if not passed:
		_failures += 1
		push_error(message)
