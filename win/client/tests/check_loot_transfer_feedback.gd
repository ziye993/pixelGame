extends SceneTree

const LootPanel = preload("res://ui/loot_box_panel.gd")
var _sent: Array[String] = []
var _receipts: Array = []


func _initialize() -> void:
	call_deferred("run")


func _fail(message: String) -> void:
	push_error(message)
	quit(1)


func _payload(box: String, source: String, revision: int, key: String, id: String) -> Dictionary:
	return {"box": box, "from": source, "revision": revision, "key": key, "id": id}


func run() -> void:
	Locale.set_locale("en-US")
	var viewport := SubViewport.new()
	viewport.size = Vector2i(960, 540)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var panel := LootPanel.new()
	viewport.add_child(panel)
	panel.transfer.connect(func(action: String) -> void: _sent.append(action))
	panel.transfer_feedback.connect(func(message: String, succeeded: bool) -> void: _receipts.append([message, succeeded]))
	var proof := OS.get_cmdline_user_args()
	var carried := {"primary": "smg", "primaryAmmo": [7, 30], "secondary": "pistol", "secondaryAmmo": [4, 10], "head": "head_1", "body": "", "spare": {"revision": 2, "guns": [["pistol", 3, 5]], "items": {}}, "slot": 1, "mag": 7, "reserve": 30, "apple": 3, "gold": 2}
	var box := {"revision": 7, "guns": [["rifle", 6, 40]], "items": {"apple": 2, "head_2": 1}}
	var gun := _payload("box-a", "box", 7, "#0", "rifle")
	panel.present("box-a", box, carried)
	panel._drop(Vector2.ZERO, gun, "secondary")
	panel._drop(Vector2.ZERO, gun, "primary")
	panel._drop(Vector2.ZERO, gun, "primary")
	if _sent != ["loot:box-a:7:#0"] or not _receipts.is_empty() or not panel._status.text.begins_with("Waiting for server confirmation"):
		_fail("A valid drag must create only one pending request without claiming success")
		return
	if not proof.is_empty() and not await _capture(viewport, proof[0], "loot-pending.png"):
		_fail("Could not capture pending loot transfer")
		return
	panel.sync_snapshot(box, carried, 20)
	if panel.resolve_failure("move_blocked") or panel._pending.is_empty():
		_fail("An unchanged snapshot or unrelated command error cannot settle the transfer")
		return
	var updated: Dictionary = JSON.parse_string('{"revision":8,"guns":[["smg",7,30]],"items":{"head_2":1,"apple":2}}')
	var equipped := carried.duplicate(true)
	equipped.merge({"primary": "rifle", "primaryAmmo": [6.0, 40.0], "mag": 6, "reserve": 40}, true)
	panel.sync_snapshot(updated, equipped, 19)
	if panel._pending.is_empty():
		_fail("An out-of-order server view confirmed the transfer")
		return
	panel.sync_snapshot(updated, equipped, 21)
	panel.sync_snapshot(updated, equipped, 21)
	if _receipts.size() != 1 or _receipts[0] != ["Equipped · Rifle", true] or not panel._pending.is_empty():
		_fail("Only an exact updated source and equipped contents should confirm the swap once")
		return
	if not proof.is_empty() and not await _capture(viewport, proof[0], "loot-confirmed.png"):
		_fail("Could not capture confirmed loot transfer")
		return
	panel.present("box-conflict", box, carried)
	gun.box = "box-conflict"
	panel._drop(Vector2.ZERO, gun, "primary")
	panel.sync_snapshot(updated, carried, 22)
	if _receipts.size() != 2 or _receipts[1][1] or not panel._status.text.contains("Unable to verify"):
		_fail("An updated shared box with unchanged inventory is a conflict, not confirmation")
		return
	if not proof.is_empty() and not await _capture(viewport, proof[0], "loot-conflict.png"):
		_fail("Could not capture the loot conflict")
		return
	panel.present("box-gone", box, carried)
	gun.box = "box-gone"
	panel._drop(Vector2.ZERO, gun, "primary")
	panel.sync_snapshot(null, equipped, 23)
	if panel.visible or not panel._pending.is_empty() or _receipts.size() != 3 or _receipts[2][1]:
		_fail("A missing or expired box must close without implying the transfer succeeded")
		return
	panel.present("box-stow", box, carried)
	var helmet := _payload("box-stow", "box", 7, "head_2", "head_2")
	panel._drop(Vector2.ZERO, helmet, "pack")
	var stowed := carried.duplicate(true)
	stowed.spare = {"revision": 3, "guns": [["pistol", 3, 5]], "items": {"head_2": 1}}
	var after_stow := {"revision": 8, "guns": [["rifle", 6, 40]], "items": {"apple": 2}}
	panel.sync_snapshot(after_stow, stowed, 24)
	if _sent[-1] != "loot:box-stow:7:stow/head_2" or _receipts[-1] != ["Collected · Level 2 Helmet", true]:
		_fail("Stow must verify the authoritative spare inventory and accept the original command")
		return
	var spare := _payload("box-stow", "spare", 3, "head_2", "head_2")
	panel._drop(Vector2.ZERO, spare, "head")
	var reserved := stowed.duplicate(true)
	reserved.head = "head_2"
	reserved.spare = {"revision": 4, "guns": [["pistol", 3, 5]], "items": {"head_1": 1}}
	panel.sync_snapshot(after_stow, reserved, 25)
	if _sent[-1] != "equipSpare:3:head_2" or _receipts[-1] != ["Equipped · Level 2 Helmet", true]:
		_fail("Equipping from private spare must use the spare rather than public box revision")
		return
	var apple := _payload("box-stow", "box", 8, "apple", "apple")
	panel._drop(Vector2.ZERO, apple, "pack")
	if not panel.resolve_failure("loot_changed") or panel._valid(apple, "pack"):
		_fail("A rejected source revision could be sent again before authoritative data updates")
		return
	var at_nine := after_stow.duplicate(true)
	at_nine.revision = 9
	panel.sync_snapshot(at_nine, reserved, 26)
	apple.revision = 9
	panel._drop(Vector2.ZERO, apple, "pack")
	panel._wait_until_ms = Time.get_ticks_msec() - 1
	panel._process(0.0)
	if panel._pending.is_empty() or panel._valid(apple, "pack") or not panel._status.text.begins_with("Not yet received"):
		_fail("Timeout should give feedback while preserving the no-repeat lock")
		return
	var after_food := {"revision": 10, "guns": [["rifle", 6, 40]], "items": {}}
	var received_food := reserved.duplicate(true)
	received_food.apple = 5
	var receipt_count := _receipts.size()
	panel.sync_snapshot(after_food, received_food, 27)
	if not panel._pending.is_empty() or _receipts.size() != receipt_count or not panel._status.text.begins_with("Backpack synced"):
		_fail("Fungible quantities must reconcile the inventory without attributing an ambiguous receipt")
		return
	panel.dismiss()
	if not panel._pending.is_empty() or not panel._stale_revisions.is_empty() or panel._last_sequence != 0:
		_fail("Dismissing the box must reset transfer state for the next world or box")
		return
	print("LOOT_TRANSFER_FEEDBACK_CHECK_OK")
	quit()


func _capture(viewport: SubViewport, directory: String, name: String) -> bool:
	DirAccess.make_dir_recursive_absolute(directory)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	return viewport.get_texture().get_image().save_png(directory.path_join(name)) == OK
