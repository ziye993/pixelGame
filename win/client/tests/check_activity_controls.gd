extends SceneTree

const Hud := preload("res://ui/temporary_hud.gd")
const DEV_LAUNCH := "PIXELGAME_CANONICAL_DEV_LAUNCH"

var _failures := 0
var _actions: Array = []
var _blueprints: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	Locale.set_locale("en-US")
	OS.unset_environment(DEV_LAUNCH)
	var viewport := SubViewport.new()
	viewport.size = Vector2i(960, 320)
	root.add_child(viewport)
	var hud := Hud.new()
	viewport.add_child(hud)
	hud.build()
	hud.activity_action_requested.connect(func(action: String, payload: Dictionary) -> void: _actions.append([action, payload]))
	hud.blueprint_selected.connect(func(structure: String) -> void: _blueprints.append(structure))
	var panel := hud.activity_panel
	var state := {"phase": "buildUp", "supply": 400, "constructionAllowed": true,
		"supplyPackages": [{"id": 21, "hp": 100}], "engineerKillCount": 49,
		"structures": [{"id": 1, "kind": "wall", "hp": 2000, "complete": true, "supplied": 200},
			{"id": 2, "kind": "wire", "hp": 42, "complete": true, "supplied": 30}],
		"guardians": [], "printer": {"queue": [], "batch": []}}
	hud.show_activity_state(state)
	_expect(not hud.toggle_activity_panel(false), "Ship service stays closed outside interaction distance.")
	_local(hud, "")
	var dev_tab: Button = panel._tab_buttons.developer
	var medic: Button = panel._role_buttons.medic
	var refill: Button = panel._buttons.refill[0]
	_expect(panel.visible and panel._roles.visible and not dev_tab.visible, "First public activity opens role choices with no development tab.")
	medic.pressed.emit()
	medic.pressed.emit()
	_expect(_actions == [["activityChooseProfession", {"profession": "medic"}]] and panel._notice.text.contains("Confirming"), "A pending role selection is sent once and does not claim completion.")
	hud.show_activity_action_error("profession_cooldown", "")
	_expect(panel._notice.text.contains("cooldown") and not medic.disabled, "Authoritative cooldown releases pending and gives a plain-language reason.")
	medic.pressed.emit()
	_local(hud, "activity_medic_smg")
	_expect(panel._notice.text.contains("taken effect") and medic.disabled and medic.text.contains("Current"), "Only the matching equipped role confirms the choice.")
	_local(hud, "rifle")
	_expect(medic.text.contains("Current"), "Leaving the loadout zone retains the previously observed activity role.")
	panel._tab_buttons.service.pressed.emit()
	_expect(panel._care.visible and not panel._technician.visible and not refill.disabled and panel._buttons.print[0].disabled, "The medic sees printing, with the empty queue explained inline.")
	_expect(panel._buttons.print[1].text.contains("No waiting"), "A disabled primary action has a visible explanation.")
	state.printer.queue = ["team"]
	hud.show_activity_state(state)
	_expect(not panel._buttons.print[0].disabled, "An authoritative print queue enables the printer.")
	state.elapsedMs = 1000
	state.printer.completesAtMs = 2000
	state.printer.batch = ["team"]
	hud.show_activity_state(state)
	_expect(panel._buttons.print[0].disabled and panel._printer.text.contains("1 person is printing"), "Authoritative printer status prevents another start.")
	panel._buttons.supply[0].pressed.emit()
	_expect(_actions.back() == ["activityClaimSupply", {"packageId": 21}], "The supply button retains its existing request payload.")
	_local(hud, "activity_engineer_laser")
	panel._buttons.repair[0].pressed.emit()
	_expect(_actions.back() == ["activityRepair", {"structureId": 2}], "Public repair targets the first repairable structure instead of a full-health first entry.")
	_local(hud, "activity_heavy_gatling")
	_expect(refill.disabled and panel._buttons.refill[1].text.contains("∞"), "Heavy ammunition shows a readable reason for the disabled refill.")
	_local(hud, "activity_technician_grenade")
	_expect(panel._technician.visible and panel._buttons.auto[0].disabled, "Technician automatic fire explains why no eligible turret can be used.")
	hud.set_diagnostics_visible(true)
	_expect(not dev_tab.visible, "Turning on diagnostics in a non-canonical process does not expose development commands.")
	OS.set_environment(DEV_LAUNCH, "1")
	hud.set_diagnostics_visible(true)
	_expect(dev_tab.visible and not panel._developer.visible, "The canonical diagnostics page adds an explicit tab without mixing in development actions.")
	dev_tab.pressed.emit()
	var damage_button: Button
	for node: Node in panel._developer.get_children():
		if node is Button and node.text == "Inflict fixed damage on the store":
			damage_button = node
			break
	_expect(damage_button != null, "The existing fixed-damage test command is retained in the developer page.")
	if damage_button != null:
		damage_button.pressed.emit()
		_expect(_actions.back() == ["activityDamageShop", {"amount": 100}], "The developer command keeps the original request.")
	hud.set_diagnostics_visible(false)
	OS.unset_environment(DEV_LAUNCH)
	_expect(panel._service.visible and not dev_tab.visible, "Leaving diagnostics returns to the ordinary service page.")
	await process_frame
	_expect(panel.get_rect().end.y <= 320.0 and panel._close.get_global_rect().end.y < 120.0,
		"A short window fits and pins the close action. Panel=%s close=%s" % [panel.get_rect(), panel._close.get_global_rect()])
	var neighbor := panel._close.get_node_or_null(panel._close.focus_previous)
	_expect(neighbor != null and panel.is_ancestor_of(neighbor), "Keyboard navigation wraps inside the visible panel.")
	panel._close.pressed.emit()
	_expect(not panel.visible, "Close returns from the activity panel.")
	state.guardians = [{"playerId": "me"}]
	state.monsters = [{"ownerId": "other", "kind": "dog", "hp": 100}]
	hud.show_activity_state(state)
	_expect(hud.toggle_activity_panel(false, true) and panel._guardian.visible and not panel._tab_buttons.roles.visible, "A guardian can open a separate control surface away from the ship.")
	_expect(panel._buttons.dog[0].disabled, "The guardian cannot use another player's machine dog.")
	state.monsters[0].ownerId = "me"
	hud.show_activity_state(state)
	_expect(not panel._buttons.dog[0].disabled, "The assigned machine dog enables its action.")
	hud.show_activity_state({"phase": "freeForAll"})
	_expect(not panel.visible and not hud.toggle_activity_panel(true), "Returning to free combat dismisses the panel and prevents stale activity entry.")
	state.guardians = []
	hud.show_activity_state(state)
	hud.clear_player_state()
	_expect(not panel.visible and panel._role.is_empty() and not hud.toggle_activity_panel(true), "Clearing session state drops role and permissions for the next connection.")
	_check_wheel(hud, state)
	print("activity_controls: ", _failures, " failures")
	quit(0 if _failures == 0 else 1)

func _check_wheel(hud: CanvasLayer, state: Dictionary) -> void:
	hud.show_activity_state(state)
	var wheel: Control = hud.build_wheel
	for index in range(6):
		hud.show_build_wheel(Vector2(480, 160))
		var point := _wheel_point(wheel, index, 111)
		_expect(wheel.index_at(point) == index, "Each sector is acquired in the same position where it is drawn.")
		var choice: String = hud.choose_build_wheel_at(point)
		_expect((choice == wheel.IDS[index]) == (index < 3), "Locked sectors do not emit a blueprint selection.")
	_expect(_blueprints.size() == 3, "Only the three unlocked wheel sectors were emitted.")
	hud.show_build_wheel(Vector2(960, 320))
	_expect(wheel.position.x + wheel.OUTER * wheel.scale.x <= 960.0 and wheel.position.y + wheel.OUTER * wheel.scale.y <= 320.0, "Wheel bounds are clamped even when opened at the edge of a short viewport.")
	_expect(wheel.index_at(wheel.position) == -1 and wheel.index_at(_wheel_point(wheel, 0, 166)) == -1, "Inner and outer dead zones cancel instead of choosing a sector.")
	var gap := wheel.position + Vector2.from_angle(-PI / 3.0) * 111.0 * wheel.scale
	_expect(wheel.index_at(gap) == -1, "The visual gap between segments is non-selectable.")
	state.engineerKillCount = 50
	hud.show_activity_state(state)
	_expect(wheel.unavailable_reason_at(_wheel_point(wheel, 3, 111)).is_empty(), "The live authoritative kill count unlocks the expected sector.")
	state.constructionAllowed = false
	hud.show_activity_state(state)
	_expect(not wheel.unavailable_reason_at(_wheel_point(wheel, 0, 111)).is_empty(), "The authoritative construction lock supersedes kills.")
	hud.hide_build_wheel()
	OS.set_environment(DEV_LAUNCH, "1")
	state.constructionAllowed = true
	hud.show_activity_state(state)
	hud.show_build_wheel(Vector2(480, 160))
	_expect(hud.choose_build_wheel_at(_wheel_point(wheel, 5, 111)) == "antiAirGun", "Canonical development retains its existing blueprint bypass.")
	OS.unset_environment(DEV_LAUNCH)

func _wheel_point(wheel: Control, index: int, radius: float) -> Vector2:
	return wheel.position + Vector2.from_angle(index * TAU / 6.0 - PI / 2.0) * radius * wheel.scale

func _local(hud: CanvasLayer, primary: String) -> void:
	hud.show_weapon_slots(1, primary, "")
	hud.show_equipment(primary, 0, 0)
	hud.show_player_phase("Alive", 100, hud._activity_state, "me")

func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr(message)
