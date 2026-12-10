extends CenterContainer

const TEXT := Color("#f2f7ff")
const ACTION := Color("#9de9dc")
const CAUTION := Color("#ffce78")

var _caption := Label.new()
var _key := Label.new()
var _panel := StyleBoxFlat.new()
var _key_panel := PanelContainer.new()
var _warning := false

func _ready() -> void:
	name = "WORLD_ACTION_HINT"
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_CENTER)
	offset_left = -220
	offset_right = 220
	offset_top = 45
	offset_bottom = 85
	var surface := PanelContainer.new()
	surface.mouse_filter = MOUSE_FILTER_IGNORE
	_panel.bg_color = Color("#161b3df0")
	_panel.border_color = ACTION.darkened(0.48)
	_panel.set_border_width_all(2)
	_panel.border_width_bottom = 4
	_panel.shadow_color = Color(0, 0, 0, 0.35)
	_panel.shadow_size = 1
	_panel.shadow_offset = Vector2(2, 3)
	_panel.content_margin_left = 9
	_panel.content_margin_right = 12
	_panel.content_margin_top = 5
	_panel.content_margin_bottom = 5
	surface.add_theme_stylebox_override("panel", _panel)
	add_child(surface)
	var row := HBoxContainer.new()
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	surface.add_child(row)
	_key_panel.mouse_filter = MOUSE_FILTER_IGNORE
	var key_style := StyleBoxFlat.new()
	# Light plastic key cap with a darker lower side.
	key_style.bg_color = Color("#e9edf7")
	key_style.border_color = Color("#8e97b3")
	key_style.set_border_width_all(1)
	key_style.border_width_bottom = 3
	key_style.content_margin_left = 6
	key_style.content_margin_right = 6
	_key_panel.add_theme_stylebox_override("panel", key_style)
	row.add_child(_key_panel)
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei UI", "Noto Sans SC", "Microsoft YaHei"])
	for label in [_caption, _key]:
		label.mouse_filter = MOUSE_FILTER_IGNORE
		label.add_theme_font_override("font", font)
	_key.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_key.add_theme_color_override("font_color", Color("#141834"))
	_key.add_theme_font_size_override("font_size", 14)
	_key_panel.add_child(_key)
	_caption.add_theme_color_override("font_color", TEXT)
	_caption.add_theme_constant_override("outline_size", 3)
	_caption.add_theme_color_override("font_outline_color", Color("#05060fcc"))
	_caption.add_theme_font_size_override("font_size", 16)
	row.add_child(_caption)
	hide()

func show_hint(detail: String, key := "", warning := false) -> void:
	if _caption.text != detail:
		_caption.text = detail
	if _key.text != key:
		_key.text = key
	_key_panel.visible = not key.is_empty()
	if _warning != warning:
		_warning = warning
		_panel.border_color = (CAUTION if warning else ACTION).darkened(0.48)
		_caption.add_theme_color_override("font_color", CAUTION if warning else TEXT)
	show()

func clear_hint() -> void:
	hide()
