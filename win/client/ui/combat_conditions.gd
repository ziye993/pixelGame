extends Control

const Vitals := preload("res://ui/player_hud.gd")
const BlockUI := preload("res://ui/block_ui.gd")
const INK := Color("#0b1524f4")
const PAPER := Color("#f2f7ff")
const MUTED := Color("#b3c5d5")
const ROW_WIDTH := 263.0
# Two lines per row: the condition, then what it means for the player.
const ROW_HEIGHT := 40.0
const ROW_GAP := 4.0
const REGAIN_MS := 1050
const ACCENT_MS := 140

enum Row { SUPPRESSED, CEASEFIRE, SAFE_ZONE, PROTECTION, RECOVERED }
var ROWS := [
	[Locale.tr_key("status.combat.robot.dog.suppression.850394"), Locale.tr_key("status.combat.actions.and.attacks.are.locked.a0448e"), Color("#ff8790")],
	[Locale.tr_key("status.combat.global.ceasefire.3c8a98"), Locale.tr_key("status.combat.unable.to.attack.at.this.time.18b34b"), Color("#ffce78")],
	[Locale.tr_key("status.combat.spaceship.protection.zone.c3283a"), Locale.tr_key("status.combat.player.damage.is.limited.357756"), Color("#80dce9")],
	[Locale.tr_key("status.combat.temporary.protection.bedef8"), "", Color("#91ebd4")],
	[Locale.tr_key("status.combat.suppression.lifted.6c31d5"), Locale.tr_key("status.combat.operations.resumed.0adbda"), Color("#a8f3b1")],
]

var _font := SystemFont.new()
var _suppressed := false
var _ceasefire := false
var _safe_zone := false
var _protected_until := 0
var _recovered_until := 0
var _mask := 0
var _seconds := 0
var _row_count := 0
var _accent_until := 0
var _accent_mix := 0.0
var reduced_flashing := false


func _ready() -> void:
	name = "COMBAT_CONDITIONS"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_font.font_names = PackedStringArray(["Segoe UI", "Yu Gothic UI", "Meiryo UI", "Microsoft YaHei UI", "Noto Sans CJK JP"])
	resized.connect(queue_redraw)
	hide()


func present_snapshot(suppressed: bool, ceasefire: bool, safe_zone: bool, protected_until: int,
		allow_transition: bool, now: int) -> void:
	if _suppressed and not suppressed and allow_transition and not ceasefire:
		_recovered_until = now + REGAIN_MS
	elif suppressed or ceasefire:
		_recovered_until = 0
	_suppressed = suppressed
	_ceasefire = ceasefire
	_safe_zone = safe_zone
	_protected_until = protected_until


func refresh(presentable: bool, now: int) -> void:
	if not presentable:
		_recovered_until = 0
		_accent_until = 0
		hide()
		return
	var seconds := ceili(maxi(0, _protected_until - now) / 1000.0)
	var next := int(_suppressed) << Row.SUPPRESSED
	next |= int(_ceasefire) << Row.CEASEFIRE
	next |= int(_safe_zone) << Row.SAFE_ZONE
	next |= int(seconds > 0) << Row.PROTECTION
	next |= int(_recovered_until > now) << Row.RECOVERED
	var changed := next != _mask or seconds != _seconds
	if next != _mask:
		_accent_until = now + ACCENT_MS
		_mask = next
		_row_count = 0
		for row in ROWS.size():
			_row_count += int((_mask & (1 << row)) != 0)
	_seconds = seconds
	var mix := clampf(float(_accent_until - now) / ACCENT_MS, 0.0, 1.0) if not reduced_flashing else 0.0
	if changed or not is_equal_approx(mix, _accent_mix):
		_accent_mix = mix
		queue_redraw()
	visible = _mask != 0


func reservation() -> float:
	if not visible:
		return 0.0
	return (ROW_HEIGHT + ROW_GAP) * float(_row_count) * Vitals.hud_scale(size) + 6.0


func covers_rejection(code: String) -> bool:
	if not visible:
		return false
	match code:
		"dog_suppressed": return _suppressed
		"global_ceasefire": return _ceasefire
		"immunity_zone": return _safe_zone
	return false


func clear() -> void:
	_suppressed = false
	_ceasefire = false
	_safe_zone = false
	_protected_until = 0
	_mask = 0
	_row_count = 0
	refresh(false, 0)


func _draw() -> void:
	if _row_count == 0:
		return
	var zoom := Vitals.hud_scale(size)
	var margin := roundf(18.0 * zoom)
	var y := size.y - Vitals.vitals_recovery_inset(size) - reservation()
	draw_set_transform(Vector2(margin, roundf(y)), 0.0, Vector2.ONE * zoom)
	var height := 0.0
	for row in ROWS.size():
		if (_mask & (1 << row)) == 0:
			continue
		var style: Array = ROWS[row]
		var tint: Color = style[2]
		var caption: String = style[1]
		if row == Row.PROTECTION:
			caption = Locale.tr_key("status.combat.num.seconds.79b727", {"num": _seconds, "seconds": _seconds})
		var rect := Rect2(0.0, height, ROW_WIDTH, ROW_HEIGHT)
		BlockUI.panel(self, rect, 1.0, Color(tint, 0.6 + _accent_mix * 0.4), false, 0.92)
		_draw_icon(row, Vector2(16.0, height + 19.0), tint)
		BlockUI.text(self, str(style[0]), Vector2(33.0, height + 17.0), 14, PAPER, ROW_WIDTH - 40.0)
		BlockUI.text(self, caption, Vector2(33.0, height + 32.0), 12, Color(tint.lightened(0.35), 0.95), ROW_WIDTH - 40.0, HORIZONTAL_ALIGNMENT_LEFT, false)
		height += ROW_HEIGHT + ROW_GAP


func _draw_icon(row: int, at: Vector2, tint: Color) -> void:
	match row:
		Row.SUPPRESSED:
			draw_polyline(_offset(at, [Vector2(-4, 1), Vector2(-4, -5), Vector2(4, -5), Vector2(4, 1)]), tint, 1.5, true)
			draw_rect(Rect2(at + Vector2(-7, -1), Vector2(14, 8)), tint, false, 1.5)
		Row.CEASEFIRE:
			draw_circle(at, 7.0, tint, false, 1.5, true)
			draw_line(at + Vector2(-4.5, 4.5), at + Vector2(4.5, -4.5), tint, 1.5, true)
		Row.SAFE_ZONE:
			draw_rect(Rect2(at - Vector2(7, 6), Vector2(14, 12)), tint, false, 1.5)
			draw_circle(at, 2.0, tint)
		Row.PROTECTION:
			draw_polyline(_offset(at, [Vector2(-6, -6), Vector2(6, -6), Vector2(5, 3), Vector2(0, 7), Vector2(-5, 3), Vector2(-6, -6)]), tint, 1.5, true)
		Row.RECOVERED:
			draw_polyline(_offset(at, [Vector2(-6, 0), Vector2(-2, 4), Vector2(6, -5)]), tint, 2.0, true)


func _offset(origin: Vector2, points: Array[Vector2]) -> PackedVector2Array:
	var result := PackedVector2Array()
	for point in points:
		result.append(origin + point)
	return result
