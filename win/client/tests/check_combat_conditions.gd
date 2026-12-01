extends SceneTree

const Conditions := preload("res://ui/combat_conditions.gd")
const Row := Conditions.Row

class FocusGame extends "res://main.gd":
	func _world_input_has_focus() -> bool:
		return true


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(960, 540)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var game := FocusGame.new()
	viewport.add_child(game)
	game.set_process(false)
	game._view.set_process(false)
	game._world_ready = true
	game._hp = 100
	game._phase = "Alive"
	game._player_id = "conditions-check"
	game._lobby.hide()
	game._hud.show()
	game._hud.show_vitals(100, 100, "", "", 0)
	await process_frame
	var conditions: Conditions = game._combat_conditions
	var activity := {"phase": "buildUp", "shipX": 50, "shipY": 50, "buildHalfExtent": 10}
	var boundary := Vector2(74.5, 50.5)
	game._sync_combat_conditions({"protectedUntil": 4000}, activity, boundary, 1000)
	conditions.refresh(true, 1000)
	var protected_zone := (1 << Row.SAFE_ZONE) | (1 << Row.PROTECTION)
	if conditions._mask != protected_zone or conditions._seconds != 3:
		_fail("The closed ship boundary or accepted protection time was translated incorrectly")
		return
	game._sync_combat_conditions({"protectedUntil": 4000}, activity, boundary + Vector2(0.001, 0), 2001)
	conditions.refresh(true, 2001)
	if conditions._mask != (1 << Row.PROTECTION) or conditions._seconds != 2:
		_fail("Crossing the boundary should keep independent protection and count down monotonically")
		return
	conditions.refresh(true, 4000)
	if conditions.visible:
		_fail("Expired protection remained visible without a new snapshot")
		return
	game._dog_suppressed = true
	game._sync_combat_conditions({}, activity, boundary, 4100)
	conditions.refresh(true, 4100)
	for index in range(10):
		game._sync_combat_conditions({}, activity, boundary, 4101 + index)
		game._on_command_failed("dog_suppressed")
		game._on_command_failed("immunity_zone")
	if not conditions.covers_rejection("dog_suppressed") or not conditions.covers_rejection("immunity_zone") or not game._hud._action_notices.visible_entries().is_empty():
		_fail("Repeated input rejections raced the persistent states or filled the transient queue")
		return
	game._dog_suppressed = false
	game._sync_combat_conditions({}, activity, boundary, 4200)
	conditions.refresh(true, 4200)
	var recovery_deadline: int = conditions._recovered_until
	game._sync_combat_conditions({}, activity, boundary, 4400)
	conditions.refresh(true, 4400)
	if (conditions._mask & (1 << Row.RECOVERED)) == 0 or conditions._recovered_until != recovery_deadline:
		_fail("Recovery was missing or extended by duplicate snapshots")
		return
	game._menu.open()
	game._dog_suppressed = true
	game._sync_combat_conditions({}, activity, boundary, 4500)
	game._dog_suppressed = false
	game._sync_combat_conditions({}, activity, boundary, 4600)
	game._menu.close()
	conditions.refresh(true, 4700)
	if (conditions._mask & (1 << Row.RECOVERED)) != 0:
		_fail("A transition behind a modal was replayed when gameplay resumed")
		return
	activity["guardians"] = [{"playerId": game._player_id}]
	game._sync_combat_conditions({}, activity, boundary, 4800)
	conditions.refresh(true, 4800)
	if conditions.visible:
		_fail("Guardians were shown a player damage zone that does not apply to them")
		return
	activity["phase"] = "globalCeasefire"
	game._sync_combat_conditions({}, activity, boundary, 4900)
	conditions.refresh(true, 4900)
	if conditions._mask != (1 << Row.CEASEFIRE) or not conditions.covers_rejection("global_ceasefire"):
		_fail("A confirmed global ceasefire must have its own persistent state")
		return
	game._phase = "Selecting"
	game._sync_combat_conditions({}, activity, boundary, 5000)
	if conditions.visible or conditions.reservation() != 0.0:
		_fail("Combat conditions leaked into deployment")
		return
	viewport.size = Vector2i(960, 320)
	await process_frame
	conditions.reduced_flashing = true
	conditions.present_snapshot(true, false, true, 9000, false, 6200)
	conditions.refresh(true, 6250)
	var occupied := Conditions.ROW_WIDTH * Conditions.Vitals.hud_scale(conditions.size) * conditions.reservation()
	if conditions._accent_mix != 0.0 or occupied > conditions.size.x * conditions.size.y * 0.08:
		_fail("Compact condition layout exceeded its area budget or animated with reduced flashes")
		return
	var output := OS.get_cmdline_user_args()
	if not output.is_empty():
		viewport.size = Vector2i(960, 540)
		await process_frame
		var background := ColorRect.new()
		background.color = Color("#e6f2e5")
		background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		game._hud.add_child(background)
		game._hud.move_child(background, 0)
		conditions.present_snapshot(true, false, true, 9000, false, 6250)
		conditions.refresh(true, 6250)
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		if viewport.get_texture().get_image().save_png(output[0]) != OK:
			_fail("Unable to save the condition HUD fixture")
			return
	print("COMBAT_CONDITIONS_OK")
	quit()


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
