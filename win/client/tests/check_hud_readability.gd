extends SceneTree

const HudScript := preload("res://ui/temporary_hud.gd")
const HintScript := preload("res://ui/world_action_hint.gd")
const VIEWPORTS: Array[Vector2i] = [Vector2i(960, 320), Vector2i(960, 540), Vector2i(2560, 1440), Vector2i(3440, 1440)]

var _failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	Locale.set_locale("en-US")
	var viewport := SubViewport.new()
	viewport.size = VIEWPORTS[0]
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
	for bounds in VIEWPORTS:
		viewport.size = bounds
		hud.show_activity_notice({"type": "activityWarning", "seconds": 18, "text": "The event will switch phases in %d seconds.", "done": "About to switch event phases"})
		await process_frame
		await process_frame
		hud.compass.set_process(false)
		hud.compass._hint_visible = true
		hud.compass._hint_center = Vector2(float(bounds.x) - 76.0, float(bounds.y) / 2.0)
		await process_frame
		_check_geometry(hud, Vector2(bounds))
		hud._activity_status._clear_banner()
		await process_frame
		await process_frame
		_check_geometry(hud, Vector2(bounds))
	var style := hud._action_notice.get_theme_stylebox("normal") as StyleBoxFlat
	_expect(style.bg_color.a >= 0.85 and style.content_margin_left >= 10.0, "Essential text has an inset and a sufficiently dark surface.")
	_expect(hud._secondary_action_notice.get_theme_color("font_color") == HudScript.NOTICE_MUTED, "The second notice retains distinct lower visual weight.")
	var previous_shop_text := hud.shop_prompt.text
	hint.show_hint("Open the equipment box", "F")
	await process_frame
	await process_frame
	_expect(hud.shop_prompt.self_modulate.a == 0.0 and hud.shop_prompt.text == previous_shop_text,
		"The contextual hint displaces the shop strip without discarding its route state.")
	hint.clear_hint()
	await process_frame
	await process_frame
	_expect(hud.shop_prompt.self_modulate.a > 0.0, "The shop strip returns when the interaction hint ends.")
	viewport.queue_free()
	await process_frame
	if _failures == 0:
		print("HUD_READABILITY_CHECK_OK")
	quit(0 if _failures == 0 else 1)

func _check_geometry(hud: HudScript, dimensions: Vector2) -> void:
	var elements := hud.transient_notice_rects()
	_expect(elements.size() == 3, "At %s both notices and the available shop route fit." % dimensions)
	var screen := Rect2(Vector2.ZERO, dimensions)
	var aiming_aperture := Rect2(dimensions.x * 0.35, dimensions.y * 0.43, dimensions.x * 0.30, dimensions.y * 0.14)
	var occupied_area := 0.0
	for index in elements.size():
		var element := elements[index]
		_expect(screen.encloses(element) and not aiming_aperture.intersects(element), "At %s no notice crosses the aiming aperture or viewport edge." % dimensions)
		for other in range(index + 1, elements.size()):
			_expect(not element.intersects(elements[other]), "At %s the message surfaces do not intersect." % dimensions)
		if hud._activity_status._banner.is_visible_in_tree():
			_expect(not element.intersects(hud._activity_status._banner.get_global_rect()), "At %s the warning does not overlap the action or shop notice." % dimensions)
		var target_half := Vector2(62.0, 21.0) * hud.compass._hint_scale()
		var target := Rect2(hud.compass._hint_center - target_half, target_half * 2.0)
		_expect(not element.intersects(target), "At %s the public objective tag has its own lane." % dimensions)
		occupied_area += element.get_area()
	_expect(occupied_area / screen.get_area() < 0.12, "At %s these transient surfaces cover less than twelve percent of the screen." % dimensions)

func _expect(passed: bool, message: String) -> void:
	if not passed:
		_failures += 1
		push_error(message)
