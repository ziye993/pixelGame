extends SceneTree

class RecordingLink extends DevLink:
	var attacks := 0

	func send_line(line: String) -> void:
		if JSON.parse_string(line).get("type", "") == "clientAttack":
			attacks += 1

class CombatAudioProbe extends Node:
	var cues: Array[String] = []

	func play_firearm(weapon_id: String) -> void:
		cues.append(weapon_id)

	func play_combat(cue: String) -> void:
		cues.append(cue)

var _failures := 0

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var game = preload("res://main.gd").new()
	root.add_child(game)
	game.set_process(false)
	game._view.set_process(false)
	var link := RecordingLink.new()
	game.add_child(link)
	game._link = link
	var audio := CombatAudioProbe.new()
	game.add_child(audio)
	game._audio = audio
	game._client_pose = true
	game._player_id = "fire-check"
	game._phase = "Alive"
	game._hp = 100
	game._weapon = "smg"
	game._mag = 1
	game._reserve = 5
	game._hud.show()
	game._view.set_first_person(true, false)
	game._view.set_local_weapon("smg")

	game._hud.show_activity_state({"phase": "globalCeasefire"})
	game._update_battle_indicators(true, false)
	game._send_attack()
	expect(game._view._weapon_action == null and game._unsettled_fire_feedback.is_empty(), "Known ceasefire created a local shot.")
	expect(game._reticle._status == &"blocked" and game._hud._action_notice.text == game._display_error("global_ceasefire"), "Ceasefire has no visible reason.")
	game._on_command_failed("global_ceasefire")
	expect(not game._hud._secondary_action_notice.visible, "The same reason should not appear twice after the server reply.")

	game._hud.show_activity_state({})
	game._hud.bag.pending_slot = 2
	game._send_attack()
	expect(game._view._weapon_action == null and game._unsettled_fire_feedback.is_empty(), "A pending switch played the old gun's shot.")
	game._hud.bag.pending_slot = 0
	game._reload_weapon = "smg"
	game._send_attack()
	expect(game._view._weapon_action == null and game._unsettled_fire_feedback.is_empty(), "Pending reload played a shot.")
	game._reload_weapon = ""

	game._send_attack()
	var last_shot: Tween = game._view._weapon_action
	expect(last_shot != null and last_shot.is_running() and game._unsettled_fire_feedback.size() == 1, "The last visible round did not play immediately.")
	game._send_attack()
	expect(game._view._weapon_action == last_shot and game._unsettled_fire_feedback.size() == 1, "A second trigger repeated the last round's recoil before a snapshot.")
	expect(link.attacks == 5, "The presentation guard changed the existing attack requests.")
	expect(audio.cues == ["smg"], "Blocked and unresolved triggers should not play a gunshot or an empty click.")

	game._sync_fire_feedback("smg", 0, 1)
	game._mag = 0
	game._send_attack()
	expect(game._view._weapon_action == last_shot and game._unsettled_fire_feedback.is_empty(), "Known empty chamber played a shot.")
	expect(link.attacks == 6 and game._hud._secondary_action_notice.text == "Press R to reload", "Known empty chamber lost its reload prompt or request.")
	expect(audio.cues == ["smg", "dry"], "An authoritative empty chamber should play only the dry cue.")

	game._mag = 2
	var now := Time.get_ticks_msec()
	game._present_firearm_trigger(0.0, now)
	game._present_firearm_trigger(0.0, now + 1)
	game._expire_fire_feedback(now + game.FIRE_FEEDBACK_WINDOW_MS)
	expect(game._unsettled_fire_feedback.size() == 1, "Only the expired visual allowance should clear.")
	game._sync_fire_feedback("rifle", 20, 2)
	expect(game._unsettled_fire_feedback.is_empty(), "Changing weapon carried predictions over to the new magazine.")

	game.queue_free()
	await process_frame
	if _failures == 0:
		print("FIRE_FEEDBACK_CHECK_OK")
	quit(0 if _failures == 0 else 1)

func expect(condition: bool, detail: String) -> void:
	if not condition:
		_failures += 1
		push_error(detail)
