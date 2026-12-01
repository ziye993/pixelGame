extends Control
class_name ActivityMinimap

signal focus_requested(tile: Vector2)

var _map_size := Vector2i(1, 1)
var _activity: Dictionary = {}
var _player := Vector2(-1, -1)
var _focus := Vector2(-1, -1)
var _dragging := false

func build() -> void:
	name = "ACTIVITY_MINIMAP"
	custom_minimum_size = Vector2(180, 180)
	set_anchors_preset(Control.PRESET_TOP_RIGHT)
	offset_left = -196.0
	offset_top = 58.0
	offset_right = -16.0
	offset_bottom = 238.0
	mouse_filter = Control.MOUSE_FILTER_STOP
	hide()

func show_state(map_size: Vector2i, activity: Dictionary, player: Vector2, focus: Vector2, visible := true) -> void:
	_map_size = Vector2i(maxi(1, map_size.x), maxi(1, map_size.y))
	_activity = activity.duplicate(true)
	_player = player
	_focus = focus
	if visible and not activity.is_empty():
		show()
	else:
		hide()
	queue_redraw()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_dragging = event.pressed
		if event.pressed:
			_emit_focus(event.position)
		accept_event()
	elif event is InputEventMouseMotion and _dragging:
		_emit_focus(event.position)
		accept_event()

func _emit_focus(local: Vector2) -> void:
	var rect := _content_rect()
	var point := local.clamp(rect.position, rect.end)
	var normalized := (point - rect.position) / rect.size
	focus_requested.emit(Vector2(normalized.x * _map_size.x, normalized.y * _map_size.y))

func _draw() -> void:
	var rect := _content_rect()
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.015, 0.035, 0.08, 0.88), true)
	draw_rect(Rect2(Vector2.ZERO, size), Color("6f9dcc"), false, 2.0)
	draw_string(ThemeDB.fallback_font, Vector2(8, 16), "地图", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("d7ecff"))
	if _activity.is_empty():
		return
	var ship := Vector2(float(_activity.get("shipX", 0)) + 0.5, float(_activity.get("shipY", 0)) + 0.5)
	_dot(_to_map(ship, rect), Color("61c5ff"), 4.5)
	for row in _activity.get("structures", []):
		if int(row.get("hp", 0)) > 0:
			_dot(_to_map(Vector2(float(row.get("x", 0)) + 0.5, float(row.get("y", 0)) + 0.5), rect), Color("c4ceda"), 1.6)
	for row in _activity.get("monsters", []):
		if int(row.get("hp", 0)) <= 0:
			continue
		var kind := str(row.get("kind", "dog"))
		var tint := Color("9c72ff") if kind == "flying" else (Color("63bd71") if kind == "heavy" else Color("f2f2f2"))
		_dot(_to_map(Vector2(float(row.get("x", 0)) + 0.5, float(row.get("y", 0)) + 0.5), rect), tint, 2.5)
	if _player.x >= 0:
		_dot(_to_map(_player, rect), Color("ffd654"), 3.5)
	if _focus.x >= 0:
		var focus_point := _to_map(_focus, rect)
		draw_rect(Rect2(focus_point - Vector2(5, 5), Vector2(10, 10)), Color("ffffff"), false, 1.3)

func _content_rect() -> Rect2:
	return Rect2(Vector2(7, 25), size - Vector2(14, 32))

func _to_map(tile: Vector2, rect: Rect2) -> Vector2:
	return rect.position + Vector2(tile.x / _map_size.x, tile.y / _map_size.y) * rect.size

func _dot(point: Vector2, color: Color, radius: float) -> void:
	draw_circle(point, radius, color)
