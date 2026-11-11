extends CanvasLayer
class_name PauseMenu

## In-match menu. Settings is drawn and does not open a page yet.

signal leave_match_requested
signal quit_requested

var _bold: Font

func build() -> void:
	name = "PAUSE_MENU"
	layer = 30
	visible = false
	_bold = _font(700)
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(4.0 / 255.0, 6.0 / 255.0, 15.0 / 255.0, 0.72)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	var panel := Panel.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -220
	panel.offset_top = -190
	panel.offset_right = 220
	panel.offset_bottom = 190
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var box := StyleBoxFlat.new()
	box.bg_color = Color(5.0 / 255.0, 10.0 / 255.0, 26.0 / 255.0, 0.94)
	box.set_border_width_all(1)
	box.border_color = Color(46.0 / 255.0, 227.0 / 255.0, 255.0 / 255.0, 0.82)
	box.shadow_color = Color(46.0 / 255.0, 227.0 / 255.0, 255.0 / 255.0, 0.3)
	box.shadow_size = 18
	panel.add_theme_stylebox_override("panel", box)
	add_child(panel)
	_text(panel, "\u83dc\u5355", Vector2(40, 28), Vector2(340, 40), 28, Color.html("#f0f7ff"))
	var leave := _button(panel, Vector2(40, 96), Color.html("#ffe314"), Color(240.0 / 255.0, 247.0 / 255.0, 255.0 / 255.0, 0.82))
	_text(leave, "\u9000\u51fa\u672c\u5c40", Vector2(24, 14), Vector2(300, 36), 22, Color.html("#050d1a"))
	leave.pressed.connect(func() -> void: leave_match_requested.emit())
	var settings := _button(panel, Vector2(40, 176), Color(13.0 / 255.0, 20.0 / 255.0, 38.0 / 255.0, 0.78), Color(46.0 / 255.0, 227.0 / 255.0, 255.0 / 255.0, 0.82))
	_text(settings, "\u8bbe\u7f6e", Vector2(24, 14), Vector2(300, 36), 22, Color.html("#f0f7ff"))
	var quit := _button(panel, Vector2(40, 256), Color(13.0 / 255.0, 20.0 / 255.0, 38.0 / 255.0, 0.78), Color(1.0, 46.0 / 255.0, 148.0 / 255.0, 0.82))
	_text(quit, "\u9000\u51fa\u6e38\u620f", Vector2(24, 14), Vector2(300, 36), 22, Color.html("#f0f7ff"))
	quit.pressed.connect(func() -> void: quit_requested.emit())

func _font(weight: int) -> Font:
	var latin := SystemFont.new()
	latin.font_names = PackedStringArray(["Chakra Petch", "Bahnschrift", "Segoe UI"])
	latin.font_weight = weight
	var cjk := SystemFont.new()
	cjk.font_names = PackedStringArray(["Microsoft YaHei", "Microsoft YaHei UI"])
	cjk.font_weight = weight
	var chain: Array[Font] = [cjk]
	latin.fallbacks = chain
	return latin

func _button(parent: Control, at: Vector2, fill: Color, border: Color) -> Button:
	var button := Button.new()
	button.position = at
	button.size = Vector2(360, 60)
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.set_border_width_all(1)
	box.border_color = border
	for state in ["normal", "hover", "pressed", "focus"]:
		button.add_theme_stylebox_override(state, box)
	parent.add_child(button)
	return button

func _text(parent: Control, value: String, at: Vector2, size: Vector2, px: int, color: Color) -> void:
	var label := Label.new()
	label.text = value
	label.position = at
	label.size = size
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", _bold)
	label.add_theme_font_size_override("font_size", px)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
