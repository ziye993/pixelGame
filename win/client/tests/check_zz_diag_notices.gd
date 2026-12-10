extends SceneTree
# TEMPORARY diagnostic: prints notice placement at 960x320. Delete after use.
const HudScript := preload("res://ui/temporary_hud.gd")
const HintScript := preload("res://ui/world_action_hint.gd")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	Locale.set_locale("en-US")
	var viewport := SubViewport.new()
	viewport.size = Vector2i(960, 320)
	root.add_child(viewport)
	var hud := HudScript.new()
	viewport.add_child(hud)
	hud.build()
	var hint := HintScript.new()
	hud.add_child(hint)
	hud.show_activity_state({"phase": "extraction", "shipHp": 2230, "supply": 612})
	hud.show_player_phase("Alive", 22)
	hud.show_vitals(22, 100, "", "", 0)
	hud.show_equipment("rifle", 0, 14)
	hud.show_action_notice("Hits within the damage-free zone are invalid. This attack did not deal any damage.", &"denial", true)
	hud.show_action_notice("Magazine replaced", &"equipment")
	hud.show_shop(false, true, {"nearDoor": true}, 0)
	hud.show_activity_notice({"type": "activityWarning", "seconds": 18, "text": "The event will switch phases in %d seconds.", "done": "About to switch event phases"})
	await process_frame
	await process_frame
	hud.compass.set_process(false)
	hud.compass._hint_visible = true
	hud.compass._hint_center = Vector2(960.0 - 76.0, 160.0)
	await process_frame
	var screen := Vector2(960, 320)
	print("DIAG stage ", hud._activity_status._stage_card.get_global_rect(), " compact=", hud._activity_status._compact, " status_size=", hud._activity_status.size)
	print("DIAG banner ", hud._activity_status._banner.get_global_rect(), " vis=", hud._activity_status._banner.is_visible_in_tree())
	print("DIAG squad vis=", hud._squad.is_visible_in_tree(), " ", hud._squad.get_global_rect())
	for b in hud._notice_blockers(screen):
		print("DIAG blocker ", b)
	for label in [hud._action_notice, hud._secondary_action_notice, hud.shop_prompt]:
		print("DIAG notice ", label.name, " vis=", label.visible, " a=", label.self_modulate.a, " rect=", label.get_global_rect(), " size=", hud._notice_size(label, 278.0))
	quit(0)
