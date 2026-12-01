extends Control

signal cue_requested(cue: String)

const SHIP_MAX_HP := 10000
const SUPPLY_CAP := 20000
const PAPER := Color("#f2f7ff")
const MUTED := Color("#b3c5d5")
const MINT := Color("#63ead2")
const BLUE := Color("#8dd4ff")
const AMBER := Color("#ffca69")
const DANGER := Color("#ff7480")
const EDGE := Color("#436172")
const SURFACE := Color("#0b1524f2")
const PHASES := {
	"globalCeasefire": "停伤准备",
	"buildUp": "基地防御",
	"extraction": "地核抽取",
	"invaderVictory": "已结算",
	"guardianVictory": "已结算",
}
const RESULTS := {
	"invaderVictory": ["侵略者胜利", "飞船已完成地核抽取。"],
	"guardianVictory": ["守护者胜利", "飞船已被摧毁。"],
}

var _font := SystemFont.new()
var _stage_card: PanelContainer
var _phase_label: Label
var _ship_value: Label
var _supply_value: Label
var _ship_bar: ProgressBar
var _supply_bar: ProgressBar
var _ship_fill: StyleBoxFlat
var _banner: PanelContainer
var _banner_style: StyleBoxFlat
var _banner_title: Label
var _banner_body: Label
var _banner_time: ProgressBar
var _banner_timer := Timer.new()
var _phase := ""
var _warning_key := ""
var _warning_format := ""
var _warning_waiting := ""
var _warning_until_ms := 0
var _warning_total_seconds := 0
var _displayed_seconds := -1
var _banner_kind := ""
var _diagnostic_layout := false

func _ready() -> void:
	name = "ACTIVITY_STATUS"
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_font.font_names = PackedStringArray(["Microsoft YaHei UI", "Noto Sans SC", "Microsoft YaHei"])
	_build_stage_card()
	_build_banner()
	_banner_timer.one_shot = true
	_banner_timer.timeout.connect(_clear_banner)
	add_child(_banner_timer)
	resized.connect(_fit)
	_fit()
	set_process(false)

func set_diagnostic_layout(enabled: bool) -> void:
	_diagnostic_layout = enabled
	_fit()

func _fit() -> void:
	var display_scale := 1.18 if size.x >= 1920.0 else 1.0
	_stage_card.scale = Vector2.ONE * display_scale
	_banner.scale = Vector2.ONE * display_scale
	_stage_card.position.y = 182 if _diagnostic_layout else 56
	_banner.offset_top = _stage_card.position.y
	_banner.offset_bottom = _banner.offset_top

func show_state(state: Dictionary) -> void:
	var phase := str(state.get("phase", ""))
	_stage_card.visible = PHASES.has(phase)
	if _stage_card.visible:
		_phase_label.text = PHASES[phase]
		var ship_hp := int(state.get("shipHp", -1))
		var supply := int(state.get("supply", -1))
		var ship_tint := DANGER if ship_hp >= 0 and ship_hp <= SHIP_MAX_HP / 4 else BLUE
		_ship_value.text = _value_text(ship_hp, SHIP_MAX_HP)
		if _ship_fill.bg_color != ship_tint:
			_ship_value.add_theme_color_override("font_color", ship_tint)
			_ship_fill.bg_color = ship_tint
		_ship_bar.value = maxi(ship_hp, 0)
		_supply_value.text = _value_text(supply, SUPPLY_CAP)
		_supply_bar.value = maxi(supply, 0)

	if phase == _phase:
		return
	_phase = phase
	if RESULTS.has(phase):
		var result: Array = RESULTS[phase]
		_show_timed_banner("result", str(result[0]), str(result[1]), MINT, 4.5)
		cue_requested.emit("activity_result")
	elif phase in ["", "freeForAll"] and _banner_kind == "result":
		_clear_banner()
	elif phase == "freeForAll" and _banner_kind == "warning":
		_clear_banner()

func show_notice(message: Dictionary) -> void:
	match str(message.get("type", "")):
		"activityWarning":
			_start_warning(message)
		"activityStarted":
			if _banner_kind != "result":
				_show_timed_banner("confirm", "星球防御", "未知进攻已开始", MINT, 2.2)
		"activityPhaseAdvanced":
			if _banner_kind != "result":
				var body := str(message.get("text", "")).strip_edges()
				if not body.is_empty():
					_show_timed_banner("confirm", "活动阶段已更新", body, MINT, 2.2)
				else:
					_clear_banner()

func reset() -> void:
	_phase = ""
	_stage_card.hide()
	_clear_banner()

func _start_warning(message: Dictionary) -> void:
	var seconds := maxi(0, int(message.get("seconds", 0)))
	var format := str(message.get("text", "")).strip_edges()
	var waiting := str(message.get("done", "")).strip_edges()
	var key := "%d|%s|%s" % [seconds, format, waiting]
	if _banner_kind == "warning" and key == _warning_key:
		return
	_banner_timer.stop()
	_warning_key = key
	_warning_format = format if format.contains("%d") else "活动将在 %d 秒后进入下一阶段"
	_warning_waiting = waiting if not waiting.is_empty() else "正在等待战场确认"
	_warning_total_seconds = seconds
	_displayed_seconds = -1
	_banner_kind = "warning"
	_warning_until_ms = Time.get_ticks_msec() + seconds * 1000
	set_process(seconds > 0)
	_display_warning(seconds)
	cue_requested.emit("activity_warning")

func _process(_delta: float) -> void:
	var remaining := maxi(0, ceili(float(_warning_until_ms - Time.get_ticks_msec()) / 1000.0))
	_display_warning(remaining)
	if remaining == 0:
		set_process(false)

func _display_warning(remaining: int) -> void:
	if remaining == _displayed_seconds:
		return
	_displayed_seconds = remaining
	var text := _warning_format.replace("%d", str(remaining)) if remaining > 0 else _warning_waiting
	_render_banner("活动预警" if remaining > 0 else "等待确认", text, AMBER)
	_banner_time.visible = remaining > 0
	if remaining > 0:
		_banner_time.max_value = _warning_total_seconds
		_banner_time.value = remaining

func _show_timed_banner(kind: String, title: String, body: String, tint: Color, seconds: float) -> void:
	set_process(false)
	_warning_until_ms = 0
	_banner_kind = kind
	_render_banner(title, body, tint)
	_banner_time.hide()
	_banner_timer.start(seconds)

func _render_banner(title: String, body: String, tint: Color) -> void:
	_banner_style.border_color = tint
	_banner_title.text = title
	_banner_title.add_theme_color_override("font_color", tint)
	_banner_body.text = body
	_banner.show()

func _clear_banner() -> void:
	set_process(false)
	_banner_timer.stop()
	_banner_kind = ""
	_warning_until_ms = 0
	_banner.hide()

func _build_stage_card() -> void:
	_stage_card = PanelContainer.new()
	_stage_card.name = "STAGE_CARD"
	_stage_card.custom_minimum_size.x = 292
	_stage_card.position = Vector2(16, 56)
	_stage_card.mouse_filter = MOUSE_FILTER_IGNORE
	_stage_card.add_theme_stylebox_override("panel", _panel_style(EDGE, 11, 7))
	add_child(_stage_card)
	var rows := _column(_stage_card, 4)
	var heading := _row(rows)
	var title := _label(heading, "飞船降落活动", 15, PAPER)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	_phase_label = _label(heading, "", 14, MINT)
	_label(rows, "保护采集飞船，完成地核能量抽取。", 13, MUTED)

	var hull := _row(rows)
	_label(hull, "防御飞船", 13, MUTED).size_flags_horizontal = SIZE_EXPAND_FILL
	_ship_value = _label(hull, "", 14, BLUE)
	_ship_fill = _bar_fill(BLUE)
	_ship_bar = _bar(rows, SHIP_MAX_HP, _ship_fill)

	var supplies := _row(rows)
	_label(supplies, "地核能量", 13, MUTED).size_flags_horizontal = SIZE_EXPAND_FILL
	_supply_value = _label(supplies, "", 14, AMBER)
	_supply_bar = _bar(rows, SUPPLY_CAP, _bar_fill(AMBER))
	_stage_card.hide()

func _build_banner() -> void:
	_banner = PanelContainer.new()
	_banner.name = "ACTIVITY_BANNER"
	_banner.mouse_filter = MOUSE_FILTER_IGNORE
	_banner.set_anchors_preset(PRESET_CENTER_TOP)
	_banner.offset_left = -178
	_banner.offset_right = 178
	_banner.offset_top = 56
	_banner.offset_bottom = 56
	_banner.pivot_offset = Vector2(178, 0)
	_banner_style = _panel_style(AMBER, 16, 6)
	_banner_style.border_width_top = 3
	_banner.add_theme_stylebox_override("panel", _banner_style)
	add_child(_banner)
	var rows := _column(_banner, 3)
	_banner_title = _label(rows, "", 16, AMBER)
	_banner_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_body = _label(rows, "", 18, PAPER)
	_banner_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_banner_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_time = _bar(rows, 1.0, _bar_fill(AMBER))
	_banner.hide()

func _panel_style(tint: Color, inset_x: int, inset_y: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = SURFACE
	style.border_color = tint
	style.set_border_width_all(1)
	style.content_margin_left = inset_x
	style.content_margin_right = inset_x
	style.content_margin_top = inset_y
	style.content_margin_bottom = inset_y
	return style

func _column(parent: Control, separation: int) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.mouse_filter = MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", separation)
	parent.add_child(column)
	return column

func _row(parent: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = MOUSE_FILTER_IGNORE
	parent.add_child(row)
	return row

func _label(parent: Control, text: String, pixels: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", _font)
	label.add_theme_font_size_override("font_size", pixels)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label

func _bar(parent: Control, capacity: float, fill: StyleBoxFlat) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.max_value = capacity
	bar.show_percentage = false
	bar.mouse_filter = MOUSE_FILTER_IGNORE
	bar.custom_minimum_size.y = 5
	bar.add_theme_stylebox_override("background", _bar_fill(Color("#243849")))
	bar.add_theme_stylebox_override("fill", fill)
	parent.add_child(bar)
	return bar

func _bar_fill(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	return style

func _value_text(value: int, capacity: int) -> String:
	return "%d / %d" % [value, capacity] if value >= 0 else "—"
