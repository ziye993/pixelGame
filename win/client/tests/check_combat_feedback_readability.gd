extends SceneTree

const View = preload("res://presentation/temporary_view.gd")
const HitFeel = preload("res://presentation/hit_feel.gd")
const HealthBars = preload("res://ui/health_bars.gd")

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 720)
	root.add_child(viewport)
	var view := View.new()
	viewport.add_child(view)
	view.build()
	view.set_process(false)
	view.set_first_person(true)
	var eye := Vector3(9.5, 0.0, 9.5)
	var point := Vector3(9.5, 0.0, 13.0)
	view.show_actors({"target": point}, eye, 100)
	view.set_health_roster("local", 100, {"target": {"hp": 61}}, {"phase": "baseDefense"})
	var feel := view.combat_feedback() as HitFeel
	var first := {"target": "target", "damage": 20, "path": [9.5, 12.4, 9.5, 12.65]}
	if not _check_local_and_observed(view, feel, first):
		quit(1)
		return
	if not _check_number_budget(view, feel, first):
		quit(1)
		return
	view.show_actors({}, eye, 200)
	feel.advance(0.0)
	if feel._numbers.any(func(number: Dictionary) -> bool: return number["target"] == "target"):
		fail("Leaving the visible actor set kept a tracked number in view.")
		return
	feel.set_numbers_visible(false)
	view.present_hits([first])
	if not feel._numbers.is_empty() or feel.hit_mark_alpha() > 0.0:
		fail("Combat over a modal queued a stale HUD indicator.")
		return
	feel.clear_combat_feedback()
	if not feel._sparks.is_empty() or not feel._tints.is_empty() or not feel.screen_offset().is_zero_approx():
		fail("Combat feedback survived a world teardown.")
		return
	viewport.queue_free()
	await process_frame
	print("COMBAT_FEEDBACK_READABILITY_OK")
	quit()

func _check_local_and_observed(view: TemporaryView, feel: HitFeel, first: Dictionary) -> bool:
	view.present_hits([first, first])
	feel.advance(0.0)
	var number := feel._numbers[0]
	var label := number["label"] as Label
	var baseline: Vector3 = number["head"]
	var initial_y := label.position.y
	if feel._numbers.size() != 1 or label.text != "40" or not label.visible or feel.hit_mark_heavy():
		push_error("Local pellets did not produce one clear ordinary result.")
		return false
	var bar_world: Vector3 = view.health_bars()[0]["world"]
	var bar_screen := view._sight_camera().unproject_position(bar_world)
	var bar_rect := HealthBars.bar_screen_rect(bar_screen)
	var drawn_size := label.size * label.scale
	var label_rect := Rect2(label.position + label.pivot_offset - drawn_size * 0.5, drawn_size)
	if label_rect.intersects(bar_rect):
		push_error("Damage text painted over the target's health bar.")
		return false
	feel.advance(0.08)
	view.present_hits([first])
	feel.advance(0.012)
	if feel._numbers.size() != 1 or label.text != "60" or baseline != number["head"] or label.position.y >= initial_y or not label.visible:
		push_error("A short burst did not merge without restarting the rise.")
		return false
	view.present_hits([first, first, first])
	if not feel.hit_mark_heavy():
		push_error("A strong local result did not supersede the ordinary marker.")
		return false
	feel.advance(0.07)
	var strong_alpha := feel.hit_mark_alpha()
	view.present_hits([first])
	if not feel.hit_mark_heavy() or not is_equal_approx(feel.hit_mark_alpha(), strong_alpha):
		push_error("A weak follow-up overwrote a stronger marker still on screen.")
		return false
	feel.advance(0.2)
	feel.present_world_hit("target", 8, view)
	feel.advance(0.0)
	if feel.hit_mark_alpha() > 0.0:
		push_error("An unattributed snapshot HP change was shown as the local player's hit.")
		return false
	for row in feel._numbers:
		if row["source"] == HitFeel.NumberSource.OBSERVED and (row["label"] as Label).text == "−8":
			return true
	push_error("Observed HP loss did not keep its own display value and style.")
	return false

func _check_number_budget(view: TemporaryView, feel: HitFeel, first: Dictionary) -> bool:
	feel.clear_combat_feedback()
	for _index in 12:
		view.present_hits([first])
		feel.advance(0.0)
		feel.advance(0.10)
	if feel._numbers.size() > 2:
		push_error("A single local automatic weapon target accumulated too many labels.")
		return false
	for index in 32:
		feel._spawn_number({"target": "crowd-%d" % index, "damage": 4, "path": first["path"]}, view)
	feel.advance(0.0)
	var visible := feel._numbers.filter(func(row: Dictionary) -> bool: return (row["label"] as Label).visible)
	if feel._numbers.size() > HitFeel.NUMBER_LIMIT or visible.size() > HitFeel.VISIBLE_NUMBER_LIMIT or not feel._numbers.any(func(row: Dictionary) -> bool: return row["source"] == HitFeel.NumberSource.LOCAL):
		push_error("Crowd feedback exceeded its budget or evicted every local hit.")
		return false
	return true

func fail(message: String) -> void:
	push_error(message)
	quit(1)
