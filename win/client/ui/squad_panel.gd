extends Control
## Squad roster: every non-guardian activity participant, with live health
## when the player is in view. Rows come from main.gd's vision handling.

const BlockUI := preload("res://ui/block_ui.gd")
const MAX_ROWS := 4
const ROW_HEIGHT := 30.0
const HEAD_COLORS := [Color("#e8323c"), Color("#3f8cff"), Color("#ffc93c"), Color("#37c95a"), Color("#b06bff")]

var _rows: Array[Dictionary] = []
var _extra := 0

func _ready() -> void:
	name = "SQUAD_PANEL"
	mouse_filter = MOUSE_FILTER_IGNORE
	size = Vector2(236, 40)
	hide()

## rows: [{id, name, hp, maxHp, local}] — hp < 0 means out of view.
func show_rows(rows: Array) -> void:
	_rows.clear()
	for row in rows:
		if row is Dictionary:
			_rows.append(row)
	_rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if bool(a.get("local", false)) != bool(b.get("local", false)):
			return bool(a.get("local", false))
		return str(a.get("id", "")) < str(b.get("id", "")))
	_extra = maxi(0, _rows.size() - MAX_ROWS)
	if _rows.size() > MAX_ROWS:
		_rows.resize(MAX_ROWS)
	size = Vector2(236, 34.0 + ROW_HEIGHT * _rows.size() + (16.0 if _extra > 0 else 0.0) + 8.0)
	visible = not _rows.is_empty()
	queue_redraw()

func clear() -> void:
	show_rows([])

func _draw() -> void:
	if _rows.is_empty():
		return
	var frame := Rect2(Vector2.ZERO, size)
	BlockUI.panel(self, frame, 1.0, BlockUI.CYAN, true)
	BlockUI.text(self, "%s (%d)" % [Locale.tr_key("hud.squad"), _rows.size() + _extra], Vector2(12, 22), 14, BlockUI.PAPER)
	var y := 32.0
	for index in _rows.size():
		var row := _rows[index]
		var local := bool(row.get("local", false))
		var line := Rect2(6, y, size.x - 12, ROW_HEIGHT - 3)
		if local:
			draw_rect(line, Color(BlockUI.CYAN, 0.12))
		var head := Rect2(line.position + Vector2(5, 3), Vector2(20, 20))
		var tint: Color = HEAD_COLORS[_color_index(str(row.get("id", "")))]
		_draw_head(head, tint)
		var badge := Rect2(head.end.x + 5, head.position.y + 3, 15, 15)
		BlockUI.tile(self, badge, 1.0, Color("#2b9a4a") if index == 0 else Color("#3a4488"), Color.TRANSPARENT)
		BlockUI.text_center(self, str(index + 1), Rect2(badge.position, badge.size - Vector2(0, 2)), 10, BlockUI.PAPER, false)
		var name_x := badge.end.x + 7
		BlockUI.text(self, str(row.get("name", "")), Vector2(name_x, line.position.y + 12), 12, BlockUI.PAPER if local else BlockUI.MUTED, line.end.x - name_x - 4)
		var hp := int(row.get("hp", -1))
		var cap := maxi(1, int(row.get("maxHp", 100)))
		var bar := Rect2(name_x, line.position.y + 17, line.end.x - name_x - 10, 5)
		if hp >= 0:
			var fill := clampf(float(hp) / float(cap), 0.0, 1.0)
			var color := BlockUI.GREEN if fill > 0.3 else BlockUI.RED
			if hp == 0:
				color = BlockUI.DIM
			BlockUI.meter(self, bar, fill, color, 1.0)
		else:
			BlockUI.meter(self, bar, 0.0, BlockUI.DIM, 1.0)
			BlockUI.text(self, "—", Vector2(bar.end.x - 10, line.position.y + 12), 11, BlockUI.DIM)
		y += ROW_HEIGHT
	if _extra > 0:
		BlockUI.text(self, "+%d" % _extra, Vector2(12, y + 10), 11, BlockUI.MUTED)

func _draw_head(rect: Rect2, tint: Color) -> void:
	BlockUI.tile(self, rect, 1.0, Color("#232a5c"), Color.TRANSPARENT)
	var c := rect.size.x / 5.0
	var o := rect.position
	draw_rect(Rect2(o + Vector2(1, 0.5) * c, Vector2(3, 1.2) * c), tint)
	draw_rect(Rect2(o + Vector2(1, 1.7) * c, Vector2(3, 1.6) * c), Color("#f1c39a"))
	draw_rect(Rect2(o + Vector2(1.6, 2.2) * c, Vector2(0.5, 0.5) * c), BlockUI.INK)
	draw_rect(Rect2(o + Vector2(2.9, 2.2) * c, Vector2(0.5, 0.5) * c), BlockUI.INK)

func _color_index(id: String) -> int:
	return posmod(hash(id), HEAD_COLORS.size())
