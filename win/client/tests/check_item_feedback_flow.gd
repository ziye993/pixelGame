extends SceneTree

class RecordingLink extends DevLink:
	var commands: Array[Dictionary] = []

	func send_line(line: String) -> void:
		commands.append(JSON.parse_string(line))

class RecordingAudio extends TemporaryAudio:
	var cues: Array[String] = []

	func play_ui(cue: String) -> void:
		cues.append(cue)

	func play_firearm(weapon_id: String) -> void:
		cues.append("fire:" + weapon_id)

var _failures := 0

func _init() -> void:
	call_deferred("run")

func run() -> void:
	var game = preload("res://main.gd").new()
	root.add_child(game)
	game.set_process(false)
	game._lobby.hide()
	game._hud.show()
	game._player_id = "items-check"
	var link := RecordingLink.new()
	game.add_child(link)
	game._link = link
	var audio := RecordingAudio.new()
	game.add_child(audio)
	game._audio = audio
	game._on_map({"width": 16, "height": 16, "tiles": "0".repeat(256)})
	game._hud.set_player_skin(4) # Leader 03 carries the hammer in slot 3.

	game._on_vision(snapshot(4, 1, 3))
	var gains = game._resource_gains
	expect(not gains._card.visible, "Initial inventory is a baseline and must not report gains.")
	game._on_vision(snapshot(4, 1, 3))
	expect(not gains._card.visible, "Receiving the same totals again must not report a gain.")
	game._on_vision(snapshot(6, 3, 3))
	game._on_vision(snapshot(6, 4, 3))
	expect(gains._amounts == {"gold": 2, "apple": 3} and audio.cues.count("resource_gain") == 1, "Positive deltas should be grouped with one sound.")
	game._on_vision(snapshot(6, 3, 3))
	expect(gains._amounts.apple == 3, "A spent item is not a gain.")
	gains.clear()

	game._hud.bag.request_weapon_slot(1)
	expect(link.commands.size() == 1 and link.commands[0].type == "selectWeaponSlot", "Slot selection must preserve its wire command.")
	expect(game._hud._player_status._slot == 3 and game._hud._player_status._pending_slot == 1, "The combat HUD keeps the server's equipped slot while a request is pending.")
	expect(game._view._local_weapon_id == "hammer" and not is_instance_valid(game._view._weapon_swap), "A pending request cannot change the visible weapon.")
	game._on_vision(snapshot(6, 3, 1))
	expect(game._hud._player_status._slot == 1 and game._hud._player_status._pending_slot == 0, "Snapshot confirmation clears pending and selects the real slot.")
	expect(audio.cues.count("switch_ready") == 1, "Slot confirmation plays one cue with the bag closed.")
	var confirmed_swap: Node3D = game._view._weapon_swap
	expect(game._view._local_weapon_id == "rifle" and is_instance_valid(confirmed_swap), "The authoritative snapshot must commit the live rifle and start its visual-only transition.")
	game._on_vision(snapshot(6, 3, 1))
	expect(game._view._weapon_swap == confirmed_swap and audio.cues.count("switch_ready") == 1, "A repeated snapshot must not replay the equip animation or sound.")
	game._send_attack()
	expect(link.commands.size() == 2 and link.commands[-1].type == "attack" and audio.cues.has("fire:rifle") and not is_instance_valid(game._view._weapon_swap), "The new rifle must be able to fire as soon as authority changes.")

	game._on_vision(snapshot(6, 3, 1, false, 650))
	game._on_vision(snapshot(6, 3, 1))
	expect(game._hud._action_notice.text == "In-store guidance has been interrupted", "An interrupted shop channel should report its final outcome.")
	game._on_vision(snapshot(7, 3, 1, true))
	expect(game._hud._action_notice.text == "Entered the store" and not gains._card.visible, "Entering a shop should not produce a world gain.")
	var early_exit := snapshot(8, 3, 1)
	early_exit["full"] = false
	early_exit["actors"] = []
	early_exit["tick"] = 41
	game._on_vision(early_exit)
	expect(game._inside and game._shop_pose_sync_tick >= 0, "An early shop exit flag cannot move the player with cached shop-local coordinates.")
	var exit_pose := snapshot(8, 3, 1)
	exit_pose["tick"] = 42
	exit_pose["actors"][0].x = 12.5
	game._on_vision(exit_pose)
	expect(game._hud._action_notice.text == "Returned to the battlefield" and not gains._card.visible, "Shop exit should reset the world-gain baseline.")
	expect(not game._inside and game._shop_pose_sync_tick < 0 and game._visual == Vector2(12.5, 8.5), "Shop exit must use the fresh world coordinates.")
	expect(not game._hud.bag.request_weapon_slot(2) and link.commands.size() == 2 and not is_instance_valid(game._view._weapon_swap), "An empty slot must send no request and play no equip animation.")
	game._hud.bag.request_weapon_slot(3)
	game._on_command_failed("bad_weapon_slot")
	expect(link.commands.size() == 3 and not is_instance_valid(game._view._weapon_swap) and game._view._local_weapon_id == "rifle" and game._hud.bag.pending_slot == 0, "A rejected request must stop pending without inventing an equip animation.")
	game._clear_world_presentation()
	expect(not gains._card.visible and not game._shop_channel_active, "Reconnect must clear resource and shop presentation.")

	game.queue_free()
	await process_frame
	if _failures == 0:
		print("ITEM_FEEDBACK_FLOW_CHECK_OK")
	quit(0 if _failures == 0 else 1)

func snapshot(gold: int, apples: int, slot: int, inside := false, channel_ms := 0) -> Dictionary:
	return {
		"full": true,
		"actors": [{"id": "items-check", "hp": 100, "x": 8.5, "y": 8.5}],
		"viewerHp": 100,
		"viewerPhase": "Alive",
		"viewerGold": gold,
		"viewerFood": {"apple": apples},
		"viewerInventory": {"primary": "rifle"},
		"viewerSlot": slot,
		"viewerWeapon": "rifle" if slot == 1 else "hammer",
		"viewerMag": 5 if slot == 1 else 0,
		"viewerReserve": 9 if slot == 1 else 0,
		"viewerInside": inside,
		"shopView": {"channelMs": channel_ms},
	}

func expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)
