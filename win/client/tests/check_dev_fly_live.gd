extends SceneTree

## Live check of the F7 development fly camera through the real game scene.
## Needs the flat-world server (Dev Tools "Open Flat World Server", port 17661)
## and the same environment Dev Tools gives the flat client:
##   PIXELGAME_CANONICAL_DEV_LAUNCH=1 PIXELGAME_DEV_PORT=17661 PIXELGAME_WORLD=world_flat10k
##   PIXELGAME_CHECK=res://tests/check_dev_fly_live.gd godot --path . --script res://tests/run_check.gd

var main: Node

func _initialize() -> void:
	create_timer(120).timeout.connect(func() -> void:
		push_error("timeout: world never became ready")
		quit(3))
	change_scene_to_file("res://main.tscn")
	_run.call_deferred()

func _key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)

func _run() -> void:
	while current_scene == null or current_scene.get("_world_ready") == null:
		await process_frame
	main = current_scene
	print("DEV_FLY_LIVE scene=", main.name)
	while not bool(main.get("_world_ready")):
		await process_frame
	for i in 30:
		await process_frame
	print("DEV_FLY_LIVE world_ready dev_fly=", main.get("_dev_fly") != null, " has_focus=", main.call("_world_input_has_focus"))
	var toggle_key: Key = KEY_L if OS.get_environment("PIXELGAME_FLY_KEY") == "L" else KEY_F7
	_key(toggle_key, true)
	await process_frame
	_key(toggle_key, false)
	await process_frame
	var fly: Node = main.get("_dev_fly")
	var active := fly != null and bool(fly.get("active"))
	print("DEV_FLY_LIVE after_toggle active=", active)
	if not active:
		push_error("F7 did not start the fly camera")
		quit(1)
		return
	_key(KEY_SPACE, true)
	var cam: Camera3D = fly.get("_camera")
	var start := cam.global_position
	var began := Time.get_ticks_msec()
	while Time.get_ticks_msec() - began < 1500:
		await process_frame
	_key(KEY_SPACE, false)
	await process_frame
	print("DEV_FLY_LIVE climbed=%.1fm" % (cam.global_position.y - start.y))
	quit(0 if cam.global_position.y - start.y > 5.0 else 1)
