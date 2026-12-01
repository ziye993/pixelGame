extends Control

const PAPER := Color("#f2f7ff")
const MUTED := Color("#b3c5d5")
const MINT := Color("#63ead2")
const AMBER := Color("#ffca69")
const DANGER := Color("#ff7480")
const EDGE := Color("#426273")
const SURFACE := Color("#0b1524f2")
const PRESENTATION := {
	"select": ["选择部署位置", "左键点击地图上的空地。", MINT],
	"downed": ["你已倒地", "左键点击空地选择重生点。", DANGER],
	"pending": ["正在申请部署", "等待服务器确认此落点。", AMBER],
	"countdown": ["正在部署", "部署完成后即可移动。", MINT],
	"cooldown": ["等待重新部署", "战场尚未开放部署。", AMBER],
	"rejected": ["无法部署", "请重新选择空地。", DANGER],
	"interrupted": ["部署已中断", "原落点已不可用，请另选空地。", DANGER],
	"print_queue": ["已加入打印队列", "等待飞船启动下一批打印。", MINT],
	"printing": ["飞船正在打印", "等待飞船完成复活。", MINT],
	"guardian": ["守护者已倒地", "等待传送阵复活。", DANGER],
}

var _shell: PanelContainer
var _style: StyleBoxFlat
var _mark := DeploymentMark.new()
var _title: Label
var _detail: Label
var _candidate: Label
var _font := SystemFont.new()
var _timer := Timer.new()
var _transition: Tween
var _phase := ""
var _confirmed_alive := false
var _base_mode := ""
var _base_detail := ""
var _feedback := ""
var _rejection_detail := ""
var _candidate_state := ""
var _mode := ""

func _ready() -> void:
	name = "DEPLOYMENT_STATUS"
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_font.font_names = PackedStringArray(["Microsoft YaHei UI", "Noto Sans SC", "Microsoft YaHei"])
	_build_card()
	_timer.one_shot = true
	_timer.timeout.connect(_finish_feedback)
	add_child(_timer)
	resized.connect(_fit)
	_fit()

func show_phase(phase: String, hp: int, activity: Dictionary, player_id: String) -> void:
	var previous := _phase
	_phase = phase
	if phase == "Alive" and hp > 0:
		_confirmed_alive = true
	if phase != "Selecting":
		_clear_feedback()
		_candidate_state = ""
	_base_detail = ""
	match phase:
		"Selecting":
			_base_mode = _selection_mode(activity, player_id)
			if previous == "Countdown":
				_feedback = "interrupted"
				_timer.start(2.2)
		"Countdown":
			_base_mode = "countdown"
		"Cooldown":
			_base_mode = "cooldown"
		_:
			_base_mode = ""
	_update_card()

func show_spawn_pending() -> void:
	if _phase != "Selecting" or spawn_request_pending():
		return
	_feedback = "pending"
	_timer.start(1.8)
	_update_card()

func show_spawn_rejected(message: String) -> void:
	if _phase != "Selecting":
		return
	_rejection_detail = message.strip_edges()
	_feedback = "rejected"
	_timer.start(2.2)
	_update_card()

func spawn_request_pending() -> bool:
	return _feedback == "pending"

func show_spawn_candidate(state: String) -> void:
	if state == _candidate_state:
		return
	_candidate_state = state
	_update_candidate()

func reset() -> void:
	_phase = ""
	_confirmed_alive = false
	_base_mode = ""
	_base_detail = ""
	_candidate_state = ""
	_clear_feedback()
	_update_card()

func _selection_mode(activity: Dictionary, player_id: String) -> String:
	var ordinary := "downed" if _confirmed_alive else "select"
	if player_id.is_empty() or str(activity.get("phase", "")) not in ["buildUp", "extraction"]:
		return ordinary
	var printer: Dictionary = activity.get("printer", {})
	if player_id in printer.get("batch", []):
		var completes := int(printer.get("completesAtMs", -1))
		var elapsed := int(activity.get("elapsedMs", -1))
		if completes > 0 and elapsed >= 0:
			var remaining := ceili((completes - elapsed) / 1000.0)
			_base_detail = "约 %d 秒后完成打印。" % remaining if remaining > 0 else "正在等待飞船确认复活。"
		return "printing"
	if player_id in printer.get("queue", []):
		return "print_queue"
	for assignment in activity.get("guardians", []):
		if str(assignment.get("playerId", "")) == player_id:
			return "guardian"
	return ordinary

func _clear_feedback() -> void:
	_timer.stop()
	_feedback = ""
	_rejection_detail = ""

func _finish_feedback() -> void:
	_clear_feedback()
	_update_card()

func _update_card() -> void:
	var mode := _feedback if not _feedback.is_empty() else _base_mode
	if mode.is_empty():
		if _transition != null:
			_transition.kill()
		_shell.hide()
		_mode = mode
		return
	var state: Array = PRESENTATION[mode]
	var changed := mode != _mode
	if changed:
		_mode = mode
		_title.text = state[0]
		_mark.set_tone(state[2], mode)
		_style.border_color = state[2]
	var body: String = state[1]
	if mode == "rejected" and not _rejection_detail.is_empty():
		body = _rejection_detail
	elif mode == "printing" and not _base_detail.is_empty():
		body = _base_detail
	_detail.text = body
	_update_candidate()
	if not _shell.visible or changed:
		if _transition != null:
			_transition.kill()
		_shell.modulate.a = 0.78
		_shell.show()
		_transition = create_tween()
		_transition.tween_property(_shell, "modulate:a", 1.0, 0.13).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

func _update_candidate() -> void:
	var can_show := _mode in ["select", "downed"]
	var message := ""
	var tint := MUTED
	if can_show:
		match _candidate_state:
			"open":
				message = "候选落点 · 以服务器确认结果为准"
				tint = MINT
			"blocked":
				message = "当前指向不可用 · 移向空地"
				tint = AMBER
			"unknown":
				message = "移向可见地面以选择落点"
	if _candidate.text == message:
		return
	_candidate.visible = not message.is_empty()
	_candidate.text = message
	_candidate.add_theme_color_override("font_color", tint)

func _build_card() -> void:
	_shell = PanelContainer.new()
	_shell.mouse_filter = MOUSE_FILTER_IGNORE
	_shell.set_anchors_preset(PRESET_CENTER_BOTTOM)
	_shell.offset_left = -208.0
	_shell.offset_right = 208.0
	_shell.offset_top = -145.0
	_shell.offset_bottom = -55.0
	_style = StyleBoxFlat.new()
	_style.bg_color = SURFACE
	_style.border_color = EDGE
	_style.set_border_width_all(1)
	_style.border_width_left = 3
	_style.content_margin_left = 15
	_style.content_margin_right = 15
	_style.content_margin_top = 10
	_style.content_margin_bottom = 12
	_shell.add_theme_stylebox_override("panel", _style)
	add_child(_shell)
	var layout := HBoxContainer.new()
	layout.mouse_filter = MOUSE_FILTER_IGNORE
	layout.add_theme_constant_override("separation", 13)
	_shell.add_child(layout)
	_mark.mouse_filter = MOUSE_FILTER_IGNORE
	_mark.custom_minimum_size = Vector2(38, 38)
	_mark.size_flags_vertical = SIZE_SHRINK_CENTER
	layout.add_child(_mark)
	var copy := VBoxContainer.new()
	copy.mouse_filter = MOUSE_FILTER_IGNORE
	copy.size_flags_horizontal = SIZE_EXPAND_FILL
	copy.add_theme_constant_override("separation", 2)
	layout.add_child(copy)
	_title = _label(copy, 23, PAPER)
	_detail = _label(copy, 17, MUTED)
	_candidate = _label(copy, 14, MUTED)
	_candidate.hide()
	_shell.hide()

func _fit() -> void:
	var display_scale := 1.18 if size.x >= 1920.0 else 1.0
	_shell.scale = Vector2.ONE * display_scale
	_shell.pivot_offset = Vector2(208, 20)

func _label(parent: Control, pixels: int, tint: Color) -> Label:
	var label := Label.new()
	label.mouse_filter = MOUSE_FILTER_IGNORE
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_override("font", _font)
	label.add_theme_font_size_override("font_size", pixels)
	label.add_theme_color_override("font_color", tint)
	parent.add_child(label)
	return label

class DeploymentMark extends Control:
	var _tone := MINT
	var _mode := ""

	func set_tone(tone: Color, mode: String) -> void:
		_tone = tone
		_mode = mode
		queue_redraw()

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color("#1a3140"))
		var center := size * 0.5
		if _mode in ["downed", "guardian", "rejected", "interrupted"]:
			draw_rect(Rect2(center - Vector2(1.5, 8), Vector2(3, 11)), _tone)
			draw_rect(Rect2(center + Vector2(-1.5, 6), Vector2(3, 3)), _tone)
			return
		draw_rect(Rect2(center - Vector2(8, 8), Vector2(16, 16)), _tone, false, 2.0)
		draw_rect(Rect2(center - Vector2(2, 2), Vector2(4, 4)), _tone)
