extends SceneTree

const PlayerHud := preload("res://ui/player_hud.gd")

var _failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	Locale.set_locale("en-US")
	var hud := PlayerHud.new()
	root.add_child(hud)
	hud.show_vitals(20, 100, "", "", 0)
	_check(hud._recovery_alpha == 0.0, "First life snapshot looked like healing.")
	hud.show_vitals(50, 100, "", "", 0)
	_check(hud._hp == 50 and hud._health_trail == 50.0 and hud._recovery_from == 20
		and hud._recovery_amount == 30 and hud._recovery_alpha > 0.0, "Recovery did not show the real positive health delta.")
	var recovery_at := hud._recovery_at_ms
	hud.show_vitals(50, 100, "head_1", "", 1)
	_check(hud._recovery_at_ms == recovery_at and hud._recovery_amount == 30, "An unrelated snapshot restarted healing feedback.")
	hud.show_vitals(58, 100, "head_1", "", 1)
	_check(hud._recovery_from == 20 and hud._recovery_amount == 38, "Adjacent recovery updates were not merged.")
	hud.show_vitals(30, 100, "head_1", "", 1)
	_check(hud._recovery_alpha == 0.0 and hud._health_trail >= 58.0 and hud._hp == 30,
		"Damage did not replace recovery with the existing damage trail.")
	hud.show_vitals(180, 200, "", "", 1)
	_check(hud._recovery_alpha == 0.0, "A change in maximum health was announced as healing.")
	hud.show_vitals(0, 200, "", "", 1)
	hud.show_vitals(200, 200, "", "", 1)
	_check(hud._recovery_alpha == 0.0, "New life was announced as healing.")

	hud.show_equipment("rifle", 12, 0)
	_check(hud._equipment_status() == "No spare ammo" and hud._mag == 12, "No reserve was confused with an empty magazine.")
	hud.show_equipment("rifle", 0, 21)
	_check(hud._equipment_status() == "R Reload", "An empty magazine with reserve lost its reload hint.")
	hud.show_equipment("rifle", 0, 0)
	_check(hud._equipment_status() == "Out of ammo", "Fully exhausted ammunition lost its distinct status.")
	hud.show_equipment("activity_engineer_laser", 38, 180)
	_check(hud._equipment_status().is_empty(), "Loaded activity firearm showed an ammunition warning.")
	hud.show_pending_weapon(2)
	hud.show_reload_status("Reloading")
	_check(hud._equipment_status() == "Reloading", "Awaiting a weapon switch replaced the verified reload status.")
	hud.show_reload_status("")
	_check(hud._equipment_status() == "zapping", "The switch-in-progress feedback was lost.")
	hud.show_equipment("hammer", 0, 0)
	hud.show_pending_weapon(0)
	_check(hud._equipment_status() == "Melee", "Melee showed an ammunition warning.")
	hud.show_vitals(210, 200, "", "", 0)
	hud.clear()
	_check(hud._recovery_alpha == 0.0 and hud._hp == 0 and hud._weapon.is_empty(),
		"Clearing player state retained health feedback or ammunition.")

	if _failures == 0:
		print("PLAYER_VITALS_AMMO_CHECK_OK")
	quit(0 if _failures == 0 else 1)

func _check(passed: bool, message: String) -> void:
	if not passed:
		_failures += 1
		push_error(message)
