extends PanelContainer

func _ready() -> void:
	name = "NETWORK_SYNC_STATUS"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(PRESET_TOP_RIGHT)
	offset_left = -256
	offset_right = -16
	offset_top = 64
	offset_bottom = 122
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color("#0b1524f2")
	panel.border_color = Color("#d6a558")
	panel.set_border_width_all(1)
	panel.border_width_left = 3
	panel.content_margin_left = 13
	panel.content_margin_right = 12
	panel.content_margin_top = 7
	panel.content_margin_bottom = 7
	add_theme_stylebox_override("panel", panel)
	var copy := VBoxContainer.new()
	copy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	copy.add_theme_constant_override("separation", 2)
	add_child(copy)
	var heading := Label.new()
	heading.text = Locale.tr_key("status.network.battlefield.sync.delay.db757f")
	heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heading.add_theme_color_override("font_color", Color("#ffce78"))
	heading.add_theme_font_size_override("font_size", 16)
	copy.add_child(heading)
	var detail := Label.new()
	detail.text = Locale.tr_key("status.network.waiting.for.server.update.esc.menu.69bcfd")
	detail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	detail.add_theme_color_override("font_color", Color("#cbd9e9"))
	detail.add_theme_font_size_override("font_size", 13)
	copy.add_child(detail)
	hide()
