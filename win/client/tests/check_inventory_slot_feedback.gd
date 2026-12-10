extends SceneTree

const InventoryPanel = preload("res://ui/inventory_panel.gd")

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(960, 540)
	root.add_child(viewport)
	var bag := InventoryPanel.new()
	viewport.add_child(bag)
	var sent: Array[int] = []
	var using: Array[String] = []
	var feedback: Array[String] = []
	bag.select_slot_requested.connect(func(slot: int) -> void: sent.append(slot))
	bag.use_requested.connect(func(item: String) -> void: using.append(item))
	bag.weapon_slot_feedback.connect(func(_slot: int, state: String, _detail: String) -> void: feedback.append(state))
	# Leader 03 carries the hammer in slot 3.
	bag.melee_id = "hammer"
	var inventory := {"slot": 3, "primary": "rifle", "secondary": "", "weapon": "hammer", "apple": 1}
	bag.present(inventory)
	_click(bag, bag._slot_rect(2).get_center())
	if not sent.is_empty() or feedback != ["empty"]:
		fail("An empty row must show feedback without sending a weapon request.")
		return
	_click(bag, bag._slot_rect(1).get_center())
	bag.request_weapon_slot(1)
	bag.observe_weapon_slots(inventory)
	if sent != [1] or bag.pending_slot != 1 or bag._equipped_slot != 3 or feedback[-1] != "pending":
		fail("Pending selection must send once and leave the equipped slot unchanged.")
		return
	bag._advance_slot_feedback()
	bag.hide()
	if bag.pending_slot != 1 or not bag._show_waiting:
		fail("Closing the inventory cancelled an unresolved switch.")
		return
	inventory["slot"] = 1
	inventory["weapon"] = "rifle"
	bag.observe_weapon_slots(inventory)
	if bag.visible or bag.pending_slot != 0 or bag._equipped_slot != 1 or feedback[-1] != "confirmed":
		fail("The authoritative slot did not reconcile while the bag was hidden.")
		return
	bag.present(inventory)
	bag.request_weapon_slot(1)
	bag.request_weapon_slot(3)
	bag.reject_weapon_slot("bad_weapon_slot")
	if sent != [1, 3] or bag.pending_slot != 0 or bag._equipped_slot != 1 or feedback[-1] != "denied":
		fail("An explicit denial must unwind the request and keep the authoritative slot.")
		return
	bag.request_weapon_slot(3)
	bag._advance_slot_feedback()
	bag._advance_slot_feedback()
	if sent != [1, 3, 3] or bag.pending_slot != 0 or bag._equipped_slot != 1 or feedback[-1] != "timeout":
		fail("Expiry must allow retry without claiming the switch succeeded.")
		return
	inventory["slot"] = 3
	inventory["weapon"] = "hammer"
	bag.present(inventory)
	_click(bag, Vector2(750.0, bag.LIST_TOP + bag.ROW_HEIGHT * 0.5))
	if bag._equipped_slot != 3 or feedback[-1] != "idle" or using != ["apple"]:
		fail("A late authoritative switch or an existing item action did not reconcile.")
		return
	viewport.queue_free()
	await process_frame
	print("INVENTORY_SLOT_FEEDBACK_OK")
	quit()

func _click(bag: Control, point: Vector2) -> void:
	var button := InputEventMouseButton.new()
	button.button_index = MOUSE_BUTTON_LEFT
	button.pressed = true
	button.position = (bag.size - bag.PANEL * bag._zoom()) * 0.5 + point * bag._zoom()
	bag._gui_input(button)

func fail(message: String) -> void:
	push_error(message)
	quit(1)
