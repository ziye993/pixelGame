extends CanvasLayer
class_name HomeLobby

## Picture of the previous home screen, drawn with this client's controls.
## Start opens the current connect screen. The editor control is only the same picture.

signal start_requested

const HERO := preload("res://ui/home/hero.png")
const STAGE_SIZE := Vector2(1920, 1080)

var _stage: Control
var _bold: Font
var _medium: Font
var _regular: Font

func build() -> void:
	name = "HOME_LOBBY"
	layer = 20
	_bold = _font(700)
	_medium = _font(500)
	_regular = _font(400)
	var backdrop := ColorRect.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color.html("#04060f")
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(backdrop)
	_stage = Control.new()
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.size = STAGE_SIZE
	add_child(_stage)
	_hero()
	_chrome()
	_copy()
	_actions()
	_mode()
	_intel()
	_facts()
	get_viewport().size_changed.connect(_fit)
	_fit.call_deferred()

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ENTER:
		start_requested.emit()
		get_viewport().set_input_as_handled()

func _fit() -> void:
	var view := get_viewport().get_visible_rect().size
	if view.x < 1.0 or view.y < 1.0:
		return
	var fitted := minf(view.x / STAGE_SIZE.x, view.y / STAGE_SIZE.y)
	_stage.scale = Vector2(fitted, fitted)
	_stage.position = (view - STAGE_SIZE * fitted) / 2.0

func _hero() -> void:
	var picture := TextureRect.new()
	picture.texture = HERO
	picture.position = Vector2.ZERO
	picture.size = STAGE_SIZE
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_SCALE
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(picture)
	_dim(Vector2.ZERO, STAGE_SIZE, Color(4.0 / 255.0, 6.0 / 255.0, 15.0 / 255.0, 0.24))
	_dim(Vector2.ZERO, Vector2(850, 1080), Color(4.0 / 255.0, 6.0 / 255.0, 15.0 / 255.0, 0.78))
	_dim(Vector2.ZERO, Vector2(1920, 154), Color(4.0 / 255.0, 6.0 / 255.0, 15.0 / 255.0, 0.72))
	_dim(Vector2(0, 900), Vector2(1920, 180), Color(4.0 / 255.0, 6.0 / 255.0, 15.0 / 255.0, 0.56))

func _chrome() -> void:
	_bar(Vector2(52, 104), Vector2(1816, 1), Color(46.0 / 255.0, 227.0 / 255.0, 255.0 / 255.0, 0.3))
	var mark := Panel.new()
	mark.position = Vector2(56, 36)
	mark.size = Vector2(42, 42)
	mark.pivot_offset = Vector2(21, 21)
	mark.rotation = PI / 4.0
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var diamond := StyleBoxFlat.new()
	diamond.bg_color = Color(1.0, 46.0 / 255.0, 148.0 / 255.0, 0.95)
	diamond.set_border_width_all(2)
	diamond.border_color = Color(1.0, 227.0 / 255.0, 20.0 / 255.0, 0.82)
	mark.add_theme_stylebox_override("panel", diamond)
	_stage.add_child(mark)
	_text("SPLASH", Vector2(118, 36), Vector2(175, 42), 33, Color.html("#ffe314"), _bold)
	_text("\u50cf\u7d20\u5927\u4e71\u6597", Vector2(120, 73), Vector2(170, 22), 14, Color.html("#f0f7ff"), _bold)
	_text("\u9996\u9875", Vector2(420, 53), Vector2(70, 24), 16, Color.html("#f0f7ff"), _bold)
	_bar(Vector2(420, 88), Vector2(42, 3), Color.html("#2ee3ff"))
	var nav := ["\u6218\u6597", "\u6b66\u5668", "\u89d2\u8272", "\u5546\u5e97"]
	var nav_x := [512.0, 604.0, 696.0, 788.0]
	for index in nav.size():
		_text(nav[index], Vector2(nav_x[index], 53), Vector2(70, 24), 16, Color.html("#a1b2cc"), _medium)
	_bar(Vector2(1480, 53), Vector2(8, 8), Color.html("#3dff78"))
	_text("\u670d\u52a1\u5668\u5728\u7ebf", Vector2(1498, 47), Vector2(140, 24), 14, Color.html("#3dff78"), _bold)
	_text("LOCAL // PILOT", Vector2(1652, 46), Vector2(220, 24), 15, Color.html("#f0f7ff"), _bold)
	_text("\u7b49\u7ea7 01  \u00b7  \u65b0\u5175", Vector2(1652, 70), Vector2(220, 20), 12, Color.html("#a1b2cc"), _regular)
	_corner(Vector2(42, 150), Color.html("#ff2e94"))
	_corner(Vector2(1848, 150), Color.html("#2ee3ff"))
	_corner(Vector2(42, 922), Color.html("#2ee3ff"))
	_corner(Vector2(1848, 922), Color.html("#ff2e94"))

func _copy() -> void:
	_text("LIVE ARENA  /  \u8054\u673a\u7ade\u6280", Vector2(72, 220), Vector2(420, 24), 16, Color.html("#2ee3ff"), _bold)
	_text("\u50cf\u7d20\u5927\u4e71\u6597", Vector2(70, 258), Vector2(560, 84), 68, Color.html("#f0f7ff"), _bold)
	_text("PAINT THE BATTLEFIELD", Vector2(76, 337), Vector2(620, 40), 29, Color.html("#ffe314"), _bold)
	var lead := _text("\u7834\u574f\u5730\u5f62\uff0c\u593a\u53d6\u8d44\u6e90\uff0c\u5e26\u7740\u4f60\u7684\u6b66\u5668\u6d3b\u5230\u6700\u540e\u3002\n\u6bcf\u4e00\u5c40\u90fd\u662f\u7531\u73a9\u5bb6\u521b\u9020\u7684\u6218\u573a\u3002", Vector2(74, 391), Vector2(520, 70), 19, Color.html("#f0f7ff"), _medium)
	lead.autowrap_mode = TextServer.AUTOWRAP_OFF
	_bar(Vector2(74, 472), Vector2(112, 4), Color.html("#ff2e94"))
	_bar(Vector2(194, 472), Vector2(44, 4), Color.html("#2ee3ff"))

func _actions() -> void:
	var primary := _button(Vector2(72, 510), Vector2(312, 74), Color.html("#ffe314"), Color(240.0 / 255.0, 247.0 / 255.0, 255.0 / 255.0, 0.82), 2, Color(1.0, 191.0 / 255.0, 5.0 / 255.0, 0.44), 20, Vector2(0, 10))
	_text_on(primary, "\u5f00\u59cb\u6218\u6597", Vector2(42, 17), Vector2(180, 40), 27, Color.html("#050d1a"), _bold)
	_text_on(primary, "\u2192", Vector2(260, 14), Vector2(36, 42), 30, Color.html("#050d1a"), _bold)
	primary.pressed.connect(func() -> void: start_requested.emit())
	var secondary := _button(Vector2(72, 602), Vector2(312, 52), Color(13.0 / 255.0, 20.0 / 255.0, 38.0 / 255.0, 0.78), Color(46.0 / 255.0, 227.0 / 255.0, 255.0 / 255.0, 0.82), 1, Color(0, 0, 0, 0), 0, Vector2.ZERO)
	_text_on(secondary, "\u5730\u56fe\u7f16\u8f91\u5668", Vector2(32, 14), Vector2(180, 28), 18, Color.html("#f0f7ff"), _bold)
	_text_on(secondary, "\u25c7", Vector2(262, 11), Vector2(30, 30), 21, Color.html("#2ee3ff"), _bold)
	_text("\u5f00\u59cb\u6218\u6597 \u2192 \u9009\u62e9\u5730\u56fe \u2192 \u8fdb\u5165\u8054\u673a\u5bf9\u5c40", Vector2(74, 674), Vector2(420, 24), 14, Color.html("#a1b2cc"), _regular)

func _mode() -> void:
	var panel := _panel(Vector2(72, 752), Vector2(440, 158), Color(46.0 / 255.0, 227.0 / 255.0, 255.0 / 255.0, 0.82), Color(46.0 / 255.0, 227.0 / 255.0, 255.0 / 255.0, 0.3))
	_bar_on(panel, Vector2.ZERO, Vector2(6, 158), Color.html("#2ee3ff"))
	_text_on(panel, "\u5f53\u524d\u6218\u533a", Vector2(22, 22), Vector2(180, 22), 13, Color.html("#2ee3ff"), _bold)
	_text_on(panel, "\u81ea\u5efa\u5730\u56fe \u00b7 \u5b9e\u65f6\u6df7\u6218", Vector2(22, 50), Vector2(380, 34), 24, Color.html("#f0f7ff"), _bold)
	_text_on(panel, "\u4fef\u89c6\u89d2\u7834\u574f\u6218\u573a  /  \u4eba\u673a\u8865\u4f4d  /  \u7269\u8d44\u8f70\u70b8", Vector2(22, 86), Vector2(400, 24), 14, Color.html("#a1b2cc"), _regular)
	_bar_on(panel, Vector2(22, 133), Vector2(94, 5), Color.html("#2ee3ff"))
	_bar_on(panel, Vector2(124, 133), Vector2(52, 5), Color.html("#ff2e94"))
	_bar_on(panel, Vector2(184, 133), Vector2(24, 5), Color.html("#ffe314"))

func _intel() -> void:
	_text("\u6218\u533a\u60c5\u62a5", Vector2(1420, 206), Vector2(290, 26), 17, Color.html("#f0f7ff"), _bold)
	_text("HOW TO DOMINATE", Vector2(1420, 232), Vector2(290, 22), 13, Color.html("#ff2e94"), _bold)
	_card(270, Color(46.0 / 255.0, 227.0 / 255.0, 255.0 / 255.0, 0.82), Color(46.0 / 255.0, 227.0 / 255.0, 255.0 / 255.0, 0.3), Color.html("#2ee3ff"), "01", "\u7834\u574f\u5730\u5f62", "\u7816\u3001\u8349\u3001\u6811\u3001\u6728\u7bb1\u90fd\u53ef\u80fd\u6389\u843d\u8d44\u6e90", 270)
	_card(398, Color(1.0, 46.0 / 255.0, 148.0 / 255.0, 0.82), Color(1.0, 46.0 / 255.0, 148.0 / 255.0, 0.3), Color.html("#ff2e94"), "02", "\u5546\u5e97\u8d2d\u67aa", "\u8fdb\u5165\u5206\u533a\u8d2d\u4e70\u67aa\u68b0\u3001\u5f39\u836f\u4e0e\u8865\u7ed9", 270)
	_card(526, Color(1.0, 227.0 / 255.0, 20.0 / 255.0, 0.82), Color(1.0, 227.0 / 255.0, 20.0 / 255.0, 0.3), Color.html("#ffe314"), "03", "\u70ed\u8840\u8fde\u6740", "\u8fde\u7eed\u51fb\u6740\u53e0\u52a0\u589e\u76ca\uff0c\u6ee1\u5c42\u8fdb\u5165\u8d70\u706b\u5165\u9b54", 278)

func _facts() -> void:
	var panel := Panel.new()
	panel.position = Vector2(558, 942)
	panel.size = Vector2(1240, 78)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := StyleBoxFlat.new()
	box.bg_color = Color(4.0 / 255.0, 8.0 / 255.0, 20.0 / 255.0, 0.84)
	box.set_border_width_all(1)
	box.border_color = Color(46.0 / 255.0, 227.0 / 255.0, 255.0 / 255.0, 0.82)
	panel.add_theme_stylebox_override("panel", box)
	_stage.add_child(panel)
	_bar_on(panel, Vector2(282, 16), Vector2(1, 44), Color(46.0 / 255.0, 227.0 / 255.0, 255.0 / 255.0, 0.35))
	_bar_on(panel, Vector2(522, 16), Vector2(1, 44), Color(46.0 / 255.0, 227.0 / 255.0, 255.0 / 255.0, 0.35))
	_bar_on(panel, Vector2(842, 16), Vector2(1, 44), Color(46.0 / 255.0, 227.0 / 255.0, 255.0 / 255.0, 0.35))
	_fact(panel, 32, "\u81ea\u5efa\u5730\u56fe", "100 / 300 / 500 / 1000", Color.html("#f0f7ff"))
	_fact(panel, 312, "\u6218\u6597\u6b66\u5668", "6 \u67aa\u68b0 + \u5200", Color.html("#f0f7ff"))
	_fact(panel, 552, "\u6838\u5fc3\u64cd\u4f5c", "WASD \u00b7 \u9f20\u6807 \u00b7 TAB", Color.html("#f0f7ff"))
	_fact(panel, 872, "\u5feb\u6377\u5f00\u59cb", "[ ENTER ] \u5f00\u59cb", Color.html("#ffe314"))

func _card(top: float, border: Color, glow: Color, accent: Color, number: String, title: String, body: String, body_width: float) -> void:
	var panel := _panel(Vector2(1412, top), Vector2(386, 110), border, glow)
	_bar_on(panel, Vector2.ZERO, Vector2(6, 110), accent)
	_text_on(panel, number, Vector2(26, 20), Vector2(50, 28), 20, accent, _bold)
	_text_on(panel, title, Vector2(86, 18), Vector2(220, 30), 20, Color.html("#f0f7ff"), _bold)
	_text_on(panel, body, Vector2(86, 50), Vector2(body_width, 40), 13, Color.html("#a1b2cc"), _regular)

func _fact(panel: Control, x: float, label: String, value: String, value_color: Color) -> void:
	_text_on(panel, label, Vector2(x, 18), Vector2(280, 20), 13, Color.html("#a1b2cc"), _medium)
	_text_on(panel, value, Vector2(x, 39), Vector2(320, 28), 18, value_color, _bold)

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

func _dim(at: Vector2, size: Vector2, color: Color) -> void:
	var rect := ColorRect.new()
	rect.position = at
	rect.size = size
	rect.color = color
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(rect)

func _bar(at: Vector2, size: Vector2, color: Color) -> void:
	_bar_on(_stage, at, size, color)

func _bar_on(parent: Control, at: Vector2, size: Vector2, color: Color) -> void:
	var rect := ColorRect.new()
	rect.position = at
	rect.size = size
	rect.color = color
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(rect)

func _corner(at: Vector2, color: Color) -> void:
	_bar(at, Vector2(34, 3), color)
	_bar(at, Vector2(3, 34), color)

func _panel(at: Vector2, size: Vector2, border: Color, glow: Color) -> Panel:
	var panel := Panel.new()
	panel.position = at
	panel.size = size
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := StyleBoxFlat.new()
	box.bg_color = Color(5.0 / 255.0, 10.0 / 255.0, 26.0 / 255.0, 0.8)
	box.set_border_width_all(1)
	box.border_color = border
	box.shadow_color = glow
	box.shadow_size = 18
	panel.add_theme_stylebox_override("panel", box)
	_stage.add_child(panel)
	return panel

func _button(at: Vector2, size: Vector2, fill: Color, border: Color, border_width: int, shadow: Color, shadow_size: int, shadow_offset: Vector2) -> Button:
	var button := Button.new()
	button.position = at
	button.size = size
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.set_border_width_all(border_width)
	box.border_color = border
	box.shadow_color = shadow
	box.shadow_size = shadow_size
	box.shadow_offset = shadow_offset
	for state in ["normal", "hover", "pressed", "focus"]:
		button.add_theme_stylebox_override(state, box)
	_stage.add_child(button)
	return button

func _text(value: String, at: Vector2, size: Vector2, px: int, color: Color, font: Font) -> Label:
	return _text_on(_stage, value, at, size, px, color, font)

func _text_on(parent: Control, value: String, at: Vector2, size: Vector2, px: int, color: Color, font: Font) -> Label:
	var label := Label.new()
	label.text = value
	label.position = at
	label.size = size
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", px)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label
