extends SceneTree
## Respawn character picker: six choices (three squad soldiers, three
## leaders), mouse and 1-6 key selection, a signal per change, and portraits.

const Picker = preload("res://ui/respawn_character_picker.gd")
var _failures := 0

func _initialize() -> void:
	var picker: Control = Picker.new()
	get_root().add_child(picker)
	picker.build()
	var chosen: Array[int] = []
	picker.skin_chosen.connect(func(skin: int) -> void: chosen.append(skin))
	_check(picker._cards.size() == 6, "Six character cards (3 squad, 3 leaders).")
	for card in picker._cards:
		_check((card.portrait as TextureRect).texture != null, "Card %d has a portrait." % card.index)
	picker.set_selected(1)
	_check(chosen.is_empty(), "Carrying the lobby choice over does not announce a change.")
	(picker._cards[4].card as Button).pressed.emit()
	_check(picker.selected == 4 and chosen == [4], "Clicking a leader card selects it once.")
	var key := InputEventKey.new()
	key.keycode = KEY_1
	key.pressed = true
	picker._unhandled_key_input(key)
	_check(picker.selected == 0 and chosen == [4, 0], "Key 1 selects the first squad soldier.")
	picker.choose(0)
	_check(chosen.size() == 2, "Re-selecting the same card does not repeat the signal.")
	_check((picker._cards[0].style as StyleBoxFlat).border_color == Picker.CYAN and (picker._cards[4].style as StyleBoxFlat).border_color != Picker.CYAN, "Only the selected card is highlighted.")
	if _failures == 0:
		print("RESPAWN_CHARACTER_PICKER_OK")
	quit(0 if _failures == 0 else 1)

func _check(passed: bool, message: String) -> void:
	if not passed:
		_failures += 1
		push_error(message)
