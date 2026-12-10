extends Control

signal cue_requested(cue: String)

const BlockUI := preload("res://ui/block_ui.gd")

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
const PHASE_KEYS := {
	"globalCeasefire": "activity.hud.globalCeasefire",
	"buildUp": "activity.hud.buildUp",
	"extraction": "activity.hud.extraction",
	"invaderVictory": "activity.hud.settled",
	"guardianVictory": "activity.hud.settled",
}
# Scheduled phase ends on the server's activity clock (see server activity.rs).
const PHASE_END_MS := {
	"globalCeasefire": 60_000,
	"buildUp": 1_260_000,
	"extraction": 3_660_000,
}
const RESULT_KEYS := {
	"invaderVictory": ["activity.result.invaderVictory", "activity.result.invaderVictoryBody"],
	"guardianVictory": ["activity.result.guardianVictory", "activity.result.guardianVictoryBody"],
}

var _font := SystemFont.new()
var _stage_card: PanelContainer
var _stage_title: Label
var _stage_blurb: Label
var _phase_label: Label
var _ship_label: Label
var _supply_label: Label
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
var _defense_label: Label
var _defense_value: Label
var _time_row: HBoxContainer
var _time_label: Label
var _time_value: Label
var _elapsed_ms := 0
var _elapsed_sample_at := -1
var _phase_end_ms := 0
var _clock := Timer.new()
var _compact := false
var _stage_divider: Control

func _ready() -> void:
	name = "ACTIVITY_STATUS"
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_font.font_names = PackedStringArray(["Segoe UI", "Yu Gothic UI", "Meiryo UI", "Noto Sans CJK JP", "sans-serif"])
	_build_stage_card()
	_build_banner()
	Locale.locale_changed.connect(_refresh_locale)
	_refresh_locale()
	_banner_timer.one_shot = true
	_banner_timer.timeout.connect(_clear_banner)
	add_child(_banner_timer)
	_clock.wait_time = 0.25
	_clock.timeout.connect(_refresh_clock)
	add_child(_clock)
	_clock.start()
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
	# Short windows keep only the essentials so notices still have room.
	var compact := size.y > 0.0 and size.y < 480.0
	for node: Control in [_stage_blurb, _defense_label.get_parent(), _stage_divider]:
		node.visible = not compact
	_compact = compact
	_refresh_clock()
	_stage_card.reset_size()
	_banner.offset_top = _stage_card.position.y
	_banner.offset_bottom = _banner.offset_top

func show_state(state: Dictionary) -> void:
	var phase := str(state.get("phase", ""))
	_stage_card.visible = PHASE_KEYS.has(phase)
	if _stage_card.visible:
		_phase_label.text = Locale.tr_key(str(PHASE_KEYS[phase]))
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
		if ship_hp >= 0:
			_ship_value.text = "%d%%  %s" % [roundi(100.0 * ship_hp / SHIP_MAX_HP), _ship_value.text]
		var built := 0
		for row in state.get("structures", []):
			if row is Dictionary and bool(row.get("complete", false)) and int(row.get("hp", 0)) > 0:
				built += 1
		_defense_value.text = str(built)
		_phase_end_ms = int(PHASE_END_MS.get(phase, 0))
		if state.has("elapsedMs"):
			_elapsed_ms = int(state.get("elapsedMs", 0))
			_elapsed_sample_at = Time.get_ticks_msec()
		_refresh_clock()

	if phase == _phase:
		return
	_phase = phase
	if RESULT_KEYS.has(phase):
		var result: Array = RESULT_KEYS[phase]
		_show_timed_banner("result", Locale.tr_key(str(result[0])), Locale.tr_key(str(result[1])), MINT, 4.5)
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
				_show_timed_banner("confirm", Locale.tr_key("activity.started.title"),
					Locale.tr_key("activity.started.body"), MINT, 2.2)
		"activityPhaseAdvanced":
			if _banner_kind != "result":
				var body := _notice_text(message, "textKey", "text", _phase_args(message))
				if not body.is_empty():
					_show_timed_banner("confirm", Locale.tr_key("activity.phaseUpdated.title"), body, MINT, 2.2)
				else:
					_clear_banner()

func reset() -> void:
	_phase = ""
	_phase_end_ms = 0
	_elapsed_sample_at = -1
	_stage_card.hide()
	_clear_banner()

func _start_warning(message: Dictionary) -> void:
	var seconds := maxi(0, int(message.get("seconds", 0)))
	var args := _phase_args(message)
	var format := _notice_text(message, "textKey", "text", args)
	var waiting := _notice_text(message, "doneKey", "done", args)
	var key := "%d|%s|%s" % [seconds, format, waiting]
	if _banner_kind == "warning" and key == _warning_key:
		return
	_banner_timer.stop()
	_warning_key = key
	_warning_format = format if format.contains("%d") else Locale.tr_key("activity.warning.fallbackFormat")
	_warning_waiting = waiting if not waiting.is_empty() else Locale.tr_key("activity.warning.waitConfirm")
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
	var title := Locale.tr_key("activity.warning.title") if remaining > 0 else Locale.tr_key("activity.warning.waitConfirm")
	_render_banner(title, text, AMBER)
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
	_banner.queue_redraw()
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
	_stage_card.custom_minimum_size.x = 300
	_stage_card.position = Vector2(16, 56)
	_stage_card.mouse_filter = MOUSE_FILTER_IGNORE
	var inset := StyleBoxEmpty.new()
	inset.content_margin_left = 14
	inset.content_margin_right = 14
	inset.content_margin_top = 11
	inset.content_margin_bottom = 13
	_stage_card.add_theme_stylebox_override("panel", inset)
	_stage_card.draw.connect(func() -> void:
		BlockUI.panel(_stage_card, Rect2(Vector2.ZERO, _stage_card.size), 1.0, BlockUI.VIOLET, true))
	add_child(_stage_card)
	var rows := _column(_stage_card, 5)
	var heading := _row(rows)
	heading.add_theme_constant_override("separation", 8)
	heading.add_child(_glyph_well("planet", BlockUI.VIOLET, 22))
	_stage_title = _label(heading, "", 16, PAPER)
	_stage_title.size_flags_horizontal = SIZE_EXPAND_FILL
	_phase_label = _label(heading, "", 12, BlockUI.GREEN)
	var tag := StyleBoxFlat.new()
	tag.bg_color = Color(BlockUI.GREEN, 0.16)
	tag.border_color = Color(BlockUI.GREEN, 0.85)
	tag.set_border_width_all(1)
	tag.content_margin_left = 6
	tag.content_margin_right = 6
	tag.content_margin_top = 1
	tag.content_margin_bottom = 1
	_phase_label.add_theme_stylebox_override("normal", tag)
	_phase_label.size_flags_vertical = SIZE_SHRINK_CENTER
	_stage_blurb = _label(rows, "", 12, BlockUI.GOLD)
	_stage_blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_stage_blurb.custom_minimum_size.x = 272
	_stage_divider = _divider()
	rows.add_child(_stage_divider)

	var defenses := _row(rows)
	defenses.add_theme_constant_override("separation", 8)
	defenses.add_child(_glyph_well("build", Color("#7fa7ff"), 16))
	_defense_label = _label(defenses, "", 13, MUTED)
	_defense_label.size_flags_horizontal = SIZE_EXPAND_FILL
	_defense_value = _label(defenses, "", 13, PAPER)

	var hull := _row(rows)
	hull.add_theme_constant_override("separation", 8)
	hull.add_child(_glyph_well("ship", BLUE, 16))
	_ship_label = _label(hull, "", 13, MUTED)
	_ship_label.size_flags_horizontal = SIZE_EXPAND_FILL
	_ship_value = _label(hull, "", 13, BLUE)
	_ship_fill = _bar_fill(BLUE)
	_ship_bar = _bar(rows, SHIP_MAX_HP, _ship_fill)

	var supplies := _row(rows)
	supplies.add_theme_constant_override("separation", 8)
	supplies.add_child(_glyph_well("core", AMBER, 16))
	_supply_label = _label(supplies, "", 13, MUTED)
	_supply_label.size_flags_horizontal = SIZE_EXPAND_FILL
	_supply_value = _label(supplies, "", 13, AMBER)
	_supply_bar = _bar(rows, SUPPLY_CAP, _bar_fill(AMBER))

	_time_row = _row(rows)
	_time_row.add_theme_constant_override("separation", 8)
	_time_row.add_child(_glyph_well("clock", BlockUI.GOLD, 16))
	_time_label = _label(_time_row, "", 13, MUTED)
	_time_label.size_flags_horizontal = SIZE_EXPAND_FILL
	_time_value = _label(_time_row, "", 20, BlockUI.GOLD)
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
	# Kept as a StyleBoxFlat so callers can retint the border; the brick body
	# itself is painted by the draw hook below.
	_banner_style = _panel_style(AMBER, 16, 8)
	_banner_style.bg_color = Color(0, 0, 0, 0)
	_banner_style.set_border_width_all(0)
	_banner.add_theme_stylebox_override("panel", _banner_style)
	_banner.draw.connect(func() -> void:
		BlockUI.panel(_banner, Rect2(Vector2.ZERO, _banner.size), 1.0, _banner_style.border_color, true, 0.94))
	add_child(_banner)
	var rows := _column(_banner, 4)
	_banner_title = _label(rows, "", 15, AMBER)
	_banner_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_body = _label(rows, "", 20, PAPER)
	_banner_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_banner_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_time = _bar(rows, 1.0, _bar_fill(AMBER))
	_banner.hide()

func _glyph_well(kind: String, tint: Color, pixels: int) -> Control:
	var well := Control.new()
	well.mouse_filter = MOUSE_FILTER_IGNORE
	well.custom_minimum_size = Vector2(pixels, pixels)
	well.size_flags_vertical = SIZE_SHRINK_CENTER
	well.draw.connect(func() -> void:
		BlockUI.tile(well, Rect2(Vector2.ZERO, well.size), 1.0, tint.darkened(0.45), Color.TRANSPARENT)
		BlockUI.glyph(well, kind, Rect2(Vector2(2, 2), well.size - Vector2(4, 5)), tint.lightened(0.2)))
	return well

func _divider() -> Control:
	var line := ColorRect.new()
	line.mouse_filter = MOUSE_FILTER_IGNORE
	line.color = Color(BlockUI.RIM, 0.7)
	line.custom_minimum_size.y = 1
	return line

## Server-clocked remaining time for the current phase, advanced locally
## between snapshots. Returns -1 when the phase has no scheduled end.
func phase_remaining_ms() -> int:
	if _phase_end_ms <= 0 or _elapsed_sample_at < 0:
		return -1
	var elapsed := _elapsed_ms + (Time.get_ticks_msec() - _elapsed_sample_at)
	return maxi(0, _phase_end_ms - elapsed)

func _refresh_clock() -> void:
	if _time_row == null:
		return
	var remaining := phase_remaining_ms()
	var show_time := remaining >= 0 and not _compact
	if _time_row.visible != show_time:
		_time_row.visible = show_time
		_stage_card.reset_size()
	if remaining < 0:
		return
	var seconds := ceili(remaining / 1000.0)
	var text := "%02d:%02d" % [seconds / 60, seconds % 60]
	if _time_value.text != text:
		_time_value.text = text
		var urgent := seconds <= 60
		_time_value.add_theme_color_override("font_color", DANGER if urgent else BlockUI.GOLD)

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
	label.add_theme_font_override("font", BlockUI.font(pixels >= 15))
	label.add_theme_constant_override("outline_size", 3)
	label.add_theme_color_override("font_outline_color", Color(BlockUI.INK, 0.85))
	label.add_theme_font_size_override("font_size", pixels)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label

func _bar(parent: Control, capacity: float, fill: StyleBoxFlat) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.max_value = capacity
	bar.show_percentage = false
	bar.mouse_filter = MOUSE_FILTER_IGNORE
	bar.custom_minimum_size.y = 9
	var trough := _bar_fill(Color("#0a0c1e"))
	trough.border_color = BlockUI.INK
	trough.set_border_width_all(1)
	bar.add_theme_stylebox_override("background", trough)
	bar.add_theme_stylebox_override("fill", fill)
	parent.add_child(bar)
	return bar

func _bar_fill(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	# A darker lower lip reads as a moulded plastic bar.
	style.border_color = color.darkened(0.3)
	style.border_width_bottom = 3
	return style

func _value_text(value: int, capacity: int) -> String:
	return "%d / %d" % [value, capacity] if value >= 0 else "—"

func _phase_args(message: Dictionary) -> Dictionary:
	var phase_key := str(message.get("phaseKey", "")).strip_edges()
	if phase_key.is_empty():
		return {}
	return {"phase": Locale.tr_phase(phase_key)}

func _notice_text(message: Dictionary, key_field: String, legacy_field: String, args: Dictionary) -> String:
	var text_key := str(message.get(key_field, "")).strip_edges()
	if not text_key.is_empty():
		return Locale.tr_key(text_key, args)
	var legacy := str(message.get(legacy_field, "")).strip_edges()
	if legacy.begins_with("activity.") or legacy.begins_with("phase."):
		return Locale.tr_key(legacy, args)
	var rendered := legacy
	for name in args:
		rendered = rendered.replace("{%s}" % str(name), str(args[name]))
	return rendered

func _refresh_locale(_code := "") -> void:
	if _stage_title == null:
		return
	_stage_title.text = Locale.tr_key("activity.hud.title")
	_stage_blurb.text = Locale.tr_key("activity.hud.blurb")
	_ship_label.text = Locale.tr_key("activity.hud.ship")
	_defense_label.text = Locale.tr_key("activity.hud.defenses")
	_time_label.text = Locale.tr_key("activity.hud.timeLeft")
	_supply_label.text = Locale.tr_key("activity.hud.supply")
	if PHASE_KEYS.has(_phase):
		_phase_label.text = Locale.tr_key(str(PHASE_KEYS[_phase]))
