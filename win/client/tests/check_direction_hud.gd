extends SceneTree

const DirectionHud := preload("res://ui/compass.gd")

var _failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	Locale.set_locale("en-US")
	var clockwise: float = DirectionHud.smooth_heading(359.0, 1.0, 0.07)
	var counterclockwise: float = DirectionHud.smooth_heading(1.0, 359.0, 0.07)
	_check(clockwise >= 0.0 and clockwise <= 1.0, "Heading took the long route across north.")
	_check(counterclockwise >= 359.0 and counterclockwise < 360.0, "Reverse heading took the long route across north.")

	var viewport := SubViewport.new()
	viewport.size = Vector2i(960, 540)
	root.add_child(viewport)
	var camera := Camera3D.new()
	viewport.add_child(camera)
	camera.make_current()
	var origin := Node3D.new()
	viewport.add_child(origin)
	origin.position = Vector3(0, 0, 1)
	var ship := Node3D.new()
	viewport.add_child(ship)
	var hud := DirectionHud.new()
	viewport.add_child(hud)
	hud.set_process(false)
	await process_frame

	ship.position = Vector3(24, 0, -12)
	hud._present(camera, 0.016)
	_check(hud.visible and not hud._hint_visible, "A world node became a target without explicit assignment.")
	hud.set_target(ship, "Spaceship", origin)
	hud._present(camera, 0.016)
	_check(hud._hint_visible and hud._hint_edge == 1 and hud._hint_heading == 62 and hud._hint_distance == 27,
		"The offscreen target did not report its projected direction and planar distance.")
	ship.position = Vector3(0, 0, -20)
	hud._present(camera, 0.016)
	_check(not hud._hint_visible, "An onscreen target was duplicated by an edge marker.")
	ship.position = Vector3(0, 0, 20)
	hud._present(camera, 0.016)
	_check(hud._hint_visible and hud._hint_direction == Vector2.DOWN, "A target directly behind did not use the rear marker.")
	ship.position.x = 0.2
	hud._present(camera, 0.016)
	_check(hud._hint_direction == Vector2.DOWN, "Small rear motion moved the marker to a different edge.")

	ship.hide()
	hud._present(camera, 0.016)
	_check(not hud._hint_visible, "A hidden target still showed a marker.")
	ship.show()
	ship.position = Vector3(0, 5, 2)
	hud._present(camera, 0.016)
	_check(not hud._hint_visible, "A nearby target had an edge marker.")
	ship.position = Vector3(-24, 0, -12)
	hud._present(camera, 0.016)
	hud.set_target(null)
	_check(not hud._hint_visible, "Clearing the explicit target left a stale marker.")
	hud.set_target(ship, "Spaceship", origin)
	hud._present(camera, 0.016)
	hud.set_enabled(false)
	_check(not hud.visible and not hud._hint_visible, "Disabling the HUD left directions visible.")

	if _failures == 0:
		print("DIRECTION_HUD_CHECK_OK")
	quit(0 if _failures == 0 else 1)

func _check(passed: bool, message: String) -> void:
	if not passed:
		_failures += 1
		push_error(message)
