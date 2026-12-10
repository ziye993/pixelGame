extends Control

const ITEMS := preload("res://ui/loot_items.gd")
const PlayerHud := preload("res://ui/player_hud.gd")
const KEYS := ["gold", "apple", "wood", "grass", "brick", "iron", "food"]
const MINT := Color("#63ead2")

var _card := PanelContainer.new()
var _expiry := Timer.new()
var _rows := {}
var _amounts := {}

func _ready() -> void:
	name = "RESOURCE_GAINS"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	_card.mouse_filter = MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#0b1524f0")
	style.border_color = Color("#436172")
	style.set_border_width_all(1)
	style.border_width_left = 3
	style.set_content_margin_all(8)
	_card.add_theme_stylebox_override("panel", style)
	add_child(_card)
	var stack := VBoxContainer.new()
	stack.mouse_filter = MOUSE_FILTER_IGNORE
	stack.add_theme_constant_override("separation", 3)
	_card.add_child(stack)
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Segoe UI", "Yu Gothic UI", "Meiryo UI", "Microsoft YaHei UI", "Noto Sans CJK JP"])
	var title := _label(Locale.tr_key("hud.resources.material.entry.6c8fb8"), MINT, font, 13)
	stack.add_child(title)
	for key in KEYS:
		var row := HBoxContainer.new()
		row.mouse_filter = MOUSE_FILTER_IGNORE
		var icon := TextureRect.new()
		icon.mouse_filter = MOUSE_FILTER_IGNORE
		icon.custom_minimum_size = Vector2(28, 16)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.texture = ITEMS.icon(key)
		row.add_child(icon)
		var caption := _label("", Color("#f2f7ff"), font, 15)
		row.add_child(caption)
		stack.add_child(row)
		_rows[key] = {"row": row, "caption": caption}
	_expiry.one_shot = true
	_expiry.timeout.connect(clear)
	add_child(_expiry)
	resized.connect(_position_card)
	_card.resized.connect(_position_card)
	clear()

func report(previous: Dictionary, current: Dictionary) -> bool:
	var new_group := not _card.visible
	var changed := false
	for key in KEYS:
		if not previous.has(key) or not current.has(key):
			continue
		var increase := int(current[key]) - int(previous[key])
		if increase <= 0:
			continue
		changed = true
		_amounts[key] = int(_amounts.get(key, 0)) + increase
		_rows[key].caption.text = "%s  +%d" % [ITEMS.title(key), _amounts[key]]
		_rows[key].row.show()
	if changed:
		_card.show()
		_expiry.start(1.9)
	return changed and new_group

func clear() -> void:
	_amounts.clear()
	for entry in _rows.values():
		entry.row.hide()
	_card.hide()
	_expiry.stop()

func _position_card() -> void:
	var zoom := PlayerHud.hud_scale(size)
	var bottom := size.y - PlayerHud.vitals_recovery_inset(size)
	_card.position = Vector2(18.0 * zoom, bottom - _card.size.y).round()

func _label(value: String, tint: Color, font: Font, pixels: int) -> Label:
	var label := Label.new()
	label.text = value
	label.mouse_filter = MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", font)
	label.add_theme_color_override("font_color", tint)
	label.add_theme_font_size_override("font_size", pixels)
	return label
