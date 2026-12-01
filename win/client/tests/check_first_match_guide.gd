extends SceneTree

const Guide = preload("res://ui/first_match_guide.gd")
const Vitals = preload("res://ui/player_hud.gd")
var _failures := 0

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var path := OS.get_temp_dir().path_join("pixdog-first-match-%d-%d.cfg" % [OS.get_process_id(), Time.get_ticks_usec()])
	var baseline := ConfigFile.new()
	baseline.set_value("audio", "master", 0.54)
	if baseline.save(path) != OK:
		push_error("Unable to initialize isolated guide preferences.")
		quit(1)
		return
	var guide := Guide.new()
	var viewport := SubViewport.new()
	viewport.size = Vector2i(960, 540)
	root.add_child(viewport)
	viewport.add_child(guide)
	guide.load_preferences(path)
	guide.update_context(1.0, false, false, true)
	expect(not guide.visible and guide._step.is_empty(), "Guide started before the player could act.")
	guide.update_context(0.44, true, false, true)
	expect(not guide.visible, "The first tip skipped its arrival delay.")
	guide.update_context(0.09, true, false, true)
	expect(guide.visible and guide._step == &"move", "The first guide step should be movement.")
	expect(guide.get_global_rect().end.y < 540.0 - Vitals.vitals_recovery_inset(Vector2(960, 540)),
		"The guide should leave the vitals and recovery region clear at 960×540.")
	viewport.size = Vector2i(2560, 1440)
	await process_frame
	expect(guide.get_global_rect().end.y < 1440.0 - Vitals.vitals_recovery_inset(Vector2(2560, 1440)),
		"The guide should stay above the scaled vitals and recovery region at 2560×1440.")
	guide.note_motion(0.15)
	expect(not guide._completed.has(&"move"), "Walking progress should require meaningful displacement.")
	guide.note_motion(0.31)
	guide.update_context(0.05, true, false, true)
	expect(guide.visible and guide.modulate.a < 1.0, "The completed movement tip should briefly fade out.")
	guide.update_context(0.20, true, false, true)
	guide.update_context(0.40, true, false, true)
	expect(guide.visible and guide._step == &"aim", "Movement completion did not progress to the aim tip.")
	guide.update_context(0.8, true, true, true)
	expect(not guide.visible, "A higher priority banner must suppress the guide.")
	guide.update_context(0.05, true, false, true)
	expect(guide.visible, "The interrupted guide did not return when the battle view cleared.")
	guide.note_look(0.21)
	guide.update_context(0.16, true, false, true)
	guide.update_context(3.4, true, false, true)
	expect(not guide.visible and guide._step == &"interact", "The interactive tip should expire without inventing completion.")
	expect(guide.toggle(), "The guide shortcut should be available after a tip expires.")
	guide.update_context(0.58, true, false, true)
	expect(guide.visible and guide._step == &"interact", "Reviewing an expired tip should show it again without advancing.")

	var reloaded := Guide.new()
	viewport.add_child(reloaded)
	reloaded.load_preferences(path)
	reloaded.update_context(0.58, true, false, true)
	expect(reloaded.visible and reloaded._step == &"interact", "A new session should preserve only completed steps.")
	reloaded.record(&"interact")
	reloaded.record(&"inventory")
	reloaded.update_context(0.21, true, false, true)
	reloaded.update_context(0.51, true, false, true)
	expect(reloaded.visible and reloaded._step == &"reload", "A reloadable weapon should receive an independent reload tip.")
	reloaded.record(&"reload")
	reloaded.update_context(0.21, true, false, true)
	expect(not reloaded._active and not reloaded.visible, "Confirmed final action did not finish the guide.")
	baseline.load(path)
	expect(bool(baseline.get_value("onboarding", "guided", false)) and is_equal_approx(float(baseline.get_value("audio", "master", 0)), 0.54),
		"Guide progress should persist without replacing existing player preferences.")
	reloaded.update_context(1.0, true, false, true)
	expect(reloaded.toggle(), "Experienced players should be able to review the guide.")
	reloaded.update_context(0.60, true, false, false)
	expect(reloaded._step == &"move" and reloaded.visible, "An explicit review must restart from movement.")
	expect(reloaded.toggle() and not reloaded.visible, "An explicit skip did not close the guide.")
	DirAccess.remove_absolute(path)
	viewport.queue_free()
	await process_frame
	if _failures == 0:
		print("FIRST_MATCH_GUIDE_OK")
	quit(0 if _failures == 0 else 1)

func expect(condition: bool, detail: String) -> void:
	if not condition:
		_failures += 1
		push_error(detail)
