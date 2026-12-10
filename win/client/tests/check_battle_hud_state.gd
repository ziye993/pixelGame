extends SceneTree

var _failures := 0

func _init() -> void:
	call_deferred("run")

func run() -> void:
	var game = preload("res://main.gd").new()
	root.add_child(game)
	game.set_process(false)
	game._hud.show()
	game._hp = 100
	game._weapon = "rifle"
	game._mag = 0
	game._update_battle_indicators(true, false)
	expect(glyph(game, &"firearm", &"empty"), "An empty rifle must show the firearm glyph and empty-magazine mark.")
	game._reload_weapon = "rifle"
	game._update_battle_indicators(true, false)
	expect(glyph(game, &"firearm", &"reload"), "Reloading must take precedence over an empty magazine.")

	game._weapon = "hammer"
	game._update_battle_indicators(true, false)
	expect(glyph(game, &"melee", &""), "An equipped hammer must use the quiet melee glyph.")
	game._update_battle_indicators(true, true)
	expect(glyph(game, &"interact", &""), "An available contextual action must use the interaction brackets.")
	game._weapon = "activity_medic_heal_pistol"
	game._update_battle_indicators(true, false)
	expect(glyph(game, &"support", &""), "The heal pistol must use the support glyph.")

	game._mounted_gun = {"kind": "closeDefenseGun", "ammo": 0}
	game._update_battle_indicators(true, true)
	expect(glyph(game, &"mounted", &"empty"), "Mounted aiming must take priority over a nearby interaction.")
	game._dog_suppressed = true
	game._update_battle_indicators(true, false)
	expect(glyph(game, &"mounted", &"blocked"), "A real control lock must override a weapon's ammunition cue.")

	game._use_hint.show_hint("Open the equipment box", "F")
	expect(game._use_hint._key_panel.visible and game._use_hint._caption.text == "Open the equipment box", "The available action must have its actual keycap.")
	game._update_use_hint()
	expect(not game._use_hint.visible, "The active control lock must dismiss use instructions.")
	game._update_battle_indicators(false, false)
	expect(not game._reticle._aim_enabled and not game._hud.compass._enabled, "Blocking the battlefield HUD must remove both aim and navigation presentation.")

	game.queue_free()
	await process_frame
	if _failures == 0:
		print("BATTLE_HUD_STATE_CHECK_OK")
	quit(0 if _failures == 0 else 1)

func glyph(game, mode: StringName, status: StringName) -> bool:
	return game._reticle._aim_enabled and game._reticle._mode == mode and game._reticle._status == status

func expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)
