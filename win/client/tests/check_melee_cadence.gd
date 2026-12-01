extends SceneTree

class RecordingLink extends DevLink:
	var sent := []
	func send_line(line: String) -> void:
		sent.append(JSON.parse_string(line))

func _init() -> void:
	call_deferred("run")

func run() -> void:
	var game := preload("res://main.gd").new()
	root.add_child(game)
	game.set_process(false)
	var link := RecordingLink.new()
	game.add_child(link)
	game._link = link
	game._player_id = "builder"
	game._hp = 100
	game._weapon = "knife"
	game._client_pose = true
	for i in 8: game._begin_trigger()
	if not link.sent.is_empty():
		push_error("Knife hit before the strike")
		quit(1)
		return
	while game._view._weapon_action.get_total_elapsed_time() < 0.20:
		await process_frame
	await process_frame
	if link.sent.size() != 1:
		push_error("Repeated knife clicks must emit one hit")
		quit(1)
		return
	game._weapon = "activity_engineer_hammer"
	game._hud._activity_state = {"supply":200}
	game._hammer_target = 7
	game._hammer_strike()
	if game._view._local_weapon_id != "knife":
		push_error("Switching to construction bypassed melee recovery")
		quit(1)
		return
	while Time.get_ticks_msec() <= game._next_melee_ms:
		await process_frame
	var silent_voice: int = game._audio._combat_plays
	game._hammer_strike()
	var first_deadline := game._next_melee_ms
	game._hammer_strike()
	game._send_attack()
	if game._next_melee_ms != first_deadline or first_deadline - Time.get_ticks_msec() < 800:
		push_error("Hammer attack and construction must share heavy recovery")
		quit(1)
		return
	await create_timer(0.42).timeout
	if link.sent.size() != 1 or silent_voice != game._audio._combat_plays:
		push_error("Hammer miss emitted construction or impact sound")
		quit(1)
		return
	# Start with the head already touching a building. The contact must be
	# reported in the input frame even before the windup tween advances.
	while Time.get_ticks_msec() <= game._next_melee_ms:
		await process_frame
	game._view.set_first_person(true)
	game._view.look_first_person(Vector2(0,110))
	game._view.set_local_weapon("activity_engineer_hammer")
	var head: Vector3 = game._view.melee_points()[0]
	game._view._show_activity_box("structure-7",head,Vector3.ONE*0.20,Color.WHITE)
	game._hud._activity_state.structures = [{"id":7,"hp":200,"complete":false}]
	var voice: int = game._audio._combat_plays
	game._hammer_strike()
	if link.sent.size() != 2 or link.sent[-1].type != "activityConstruct" or game._audio._combat_plays == voice or not game._view.combat_feedback().screen_offset().is_zero_approx():
		push_error("Initial contact did not apply a single immediate hammer impact")
		quit(1)
		return
	var swing: Tween = game._view._weapon_action
	var joint: Node3D = game._view._weapon_action_joint
	var rest := joint.position
	swing.pause()
	swing.custom_step(0.24)
	var raised := joint.position.y
	swing.custom_step(0.15)
	var lowered := joint.position.y
	swing.custom_step(0.40)
	if raised <= rest.y or lowered >= rest.y or not joint.position.is_equal_approx(rest) or link.sent.size() != 2:
		push_error("Early contact interrupted hammer follow-through or repeated construction")
		quit(1)
		return
	await create_timer(0.25).timeout
	game.queue_free()
	await process_frame
	print("MELEE_CADENCE_OK")
	quit()

