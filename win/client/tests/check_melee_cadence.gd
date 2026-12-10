extends SceneTree

## Leader 03's hammer swings once per heavy recovery and reports one result per
## swing; the engineer's build laser feeds a blueprint on the same cadence the
## hammer strikes used to, never attacks, and a hammer blow on a structure is
## an impact only (construction belongs to the build laser).

class RecordingLink extends DevLink:
	var sent := []
	func send_line(line: String) -> void:
		sent.append(JSON.parse_string(line))

func _init() -> void:
	call_deferred("run")

func _fail(message: String) -> bool:
	push_error(message)
	quit(1)
	return false

func run():
	var game := preload("res://main.gd").new()
	root.add_child(game)
	game.set_process(false)
	var link := RecordingLink.new()
	game.add_child(link)
	game._link = link
	game._player_id = "builder"
	game._hp = 100
	game._client_pose = true
	game._view.first_person_body_hold = false  # covers the separate first-person rig
	game._view.set_first_person(true)
	game._weapon = "hammer"
	game._view.set_local_weapon("hammer")
	for i in 8: game._begin_trigger()
	if not link.sent.is_empty():
		return _fail("Hammer hit before the strike")
	if game._next_melee_ms - Time.get_ticks_msec() < 800:
		return _fail("The hammer lost its heavy recovery")
	while game._view._weapon_action.get_total_elapsed_time() < 0.41:
		await process_frame
	await process_frame
	if link.sent.size() != 1 or link.sent[0].type != "clientAttack":
		return _fail("Repeated hammer clicks must emit one result (%s)" % [link.sent])
	# The build laser: one supply pulse per 0.85 s, never an attack.
	while Time.get_ticks_msec() <= game._next_melee_ms:
		await process_frame
	game._weapon = "activity_engineer_builder"
	game._view.set_local_weapon("activity_engineer_builder")
	game._hud._activity_state = {"supply": 200, "structures": [{"id": 7, "hp": 200, "complete": false}]}
	game._build_target = 7
	game._build_pulse()
	game._build_pulse()
	game._send_attack()
	var built := link.sent.filter(func(row: Dictionary) -> bool: return row.type == "activityConstruct")
	if link.sent.size() != 2 or built.size() != 1 or int(built[0].structureId) != 7 or int(built[0].amount) != 20:
		return _fail("The build laser must feed one 20-supply pulse and never attack (%s)" % [link.sent])
	if game._next_melee_ms - Time.get_ticks_msec() < 800:
		return _fail("The build laser lost the construction cadence")
	while Time.get_ticks_msec() <= game._next_melee_ms:
		await process_frame
	game._build_pulse()
	if link.sent.size() != 3 or link.sent[-1].type != "activityConstruct":
		return _fail("The build laser stopped feeding the blueprint")
	game._hud._activity_state.supply = 0
	while Time.get_ticks_msec() <= game._next_melee_ms:
		await process_frame
	game._build_pulse()
	if link.sent.size() != 3 or game._build_target != -1:
		return _fail("The build laser fed a blueprint without supply")
	# Start with the hammer head already touching a building. The contact must
	# land in the input frame, before the windup advances, and build nothing.
	game._weapon = "hammer"
	game._view.look_first_person(Vector2(0,110))
	game._view.set_local_weapon("hammer")
	var head: Vector3 = game._view.melee_points()[0]
	game._view._show_activity_box("structure-7",head,Vector3.ONE*0.20,Color.WHITE)
	game._hud._activity_state = {"supply": 200, "structures": [{"id":7,"hp":200,"complete":false}]}
	var voice: int = game._audio._combat_plays
	game._send_attack()
	if link.sent.size() != 3 or game._audio._combat_plays == voice or not game._view.combat_feedback().screen_offset().is_zero_approx():
		return _fail("Initial contact did not apply a single immediate hammer impact (or it built)")
	var swing: Tween = game._view._weapon_action
	var joint: Node3D = game._view._weapon_action_joint
	var rest := joint.position
	swing.pause()
	swing.custom_step(0.24)
	var raised := joint.position.y
	swing.custom_step(0.15)
	var lowered := joint.position.y
	swing.custom_step(0.40)
	if raised <= rest.y or lowered >= rest.y or not joint.position.is_equal_approx(rest) or link.sent.size() != 3:
		return _fail("Early contact interrupted hammer follow-through")
	await create_timer(0.25).timeout
	game.queue_free()
	await process_frame
	print("MELEE_CADENCE_OK")
	quit()
