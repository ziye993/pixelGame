extends SceneTree

const Lobby := preload("res://ui/home_lobby.gd")
const View := preload("res://presentation/temporary_view.gd")
const Marks := preload("res://presentation/activity_ground_marks.gd")

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	Locale.set_locale("en-US")
	_check_appear_and_bombs()
	_check_attack_tints()
	_check_lobby_cues()
	if _failures == 0:
		print("BATCH_CUES_OK")
	quit(0 if _failures == 0 else 1)


func _check_appear_and_bombs() -> void:
	_check(is_equal_approx(View.appear_scale(0), 0.92), "A newly visible actor started at full scale.")
	_check(is_equal_approx(View.appear_scale(View.ACTOR_APPEAR_MS), 1.0), "The appear fade did not finish at 100 ms.")
	_check(is_equal_approx(View.appear_scale(View.ACTOR_APPEAR_MS + 400), 1.0), "An established actor stayed shrunk.")
	_check(not View.bomb_leave_presents_burst(), "A bomb leaving the visible list was treated as a detonation.")


func _check_attack_tints() -> void:
	_check(Marks.attack_tint("flying").is_equal_approx(Color("#ff993d")), "Flying attacks did not use the breath color.")
	_check(Marks.attack_tint("heavy").is_equal_approx(Color("#f8ca70")), "Heavy attacks did not use the stomp color.")
	_check(Marks.attack_tint("dog").is_equal_approx(Color("#7ad7ff")), "Dog attacks did not use their own color.")
	_check(not Marks.attack_tint("flying").is_equal_approx(Marks.attack_tint("dog")), "Monster families still shared one attack color.")


func _check_lobby_cues() -> void:
	var lobby := Lobby.new()
	root.add_child(lobby)
	lobby.build()
	_check(lobby._footer_hint.text.is_empty(), "The home footer repeated the planet call to action.")
	var copy := _texts(lobby)
	_check(copy.has("09:00 AM– 10:00 AM") and copy.has("Current stage unknown"), "The activity panel presented a local clock as the live phase.")
	var upcoming := 0
	var playable := 0
	for panel in _panels(lobby):
		if bool(panel.get_meta("playable", false)):
			playable += 1
		elif str(_texts(panel)).contains("Coming Soon"):
			upcoming += 1
			_check(panel.mouse_filter == Control.MOUSE_FILTER_IGNORE and panel.mouse_default_cursor_shape == Control.CURSOR_ARROW, "An unreleased planet card looked clickable.")
	_check(playable == 1 and upcoming == 2, "Planet cards did not keep one playable map and two previews.")
	var focused := false
	for node in _buttons(lobby):
		var box: StyleBox = node.get_theme_stylebox("focus")
		if box is StyleBoxFlat and (box as StyleBoxFlat).get_border_width(SIDE_LEFT) == 2:
			focused = true
			break
	_check(focused, "Flat buttons had no visible focus ring.")
	lobby.queue_free()


func _texts(node: Node) -> PackedStringArray:
	var found := PackedStringArray()
	if node is Label:
		found.append((node as Label).text)
	for child in node.get_children():
		found.append_array(_texts(child))
	return found


func _panels(node: Node) -> Array:
	var found: Array = []
	if node is Panel and node.has_meta("playable"):
		found.append(node)
	for child in node.get_children():
		found.append_array(_panels(child))
	return found


func _buttons(node: Node) -> Array:
	var found: Array = []
	if node is Button:
		found.append(node)
	for child in node.get_children():
		found.append_array(_buttons(child))
	return found


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failures += 1
		push_error(message)
