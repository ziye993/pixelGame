extends Control
class_name ActivityMinimap

signal focus_requested(tile: Vector2)

var _map_size := Vector2i(1, 1)
var _activity: Dictionary = {}
var _player := Vector2(-1, -1)
var _focus := Vector2(-1, -1)
var _dragging := false
var _interactive := true
var _heading := 0.0
## Top-down camera shows world +Z at screen top and +X at screen left, i.e.
## the map turned 180 degrees. The minimap turns with it so both agree.
var screen_flip := false

const BlockUI := preload("res://ui/block_ui.gd")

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

func show_state(map_size: Vector2i, activity: Dictionary, player: Vector2, focus: Vector2, visible := true, interactive := true) -> void:
	_map_size = Vector2i(maxi(1, map_size.x), maxi(1, map_size.y))
	_activity = activity.duplicate(true)
	_player = player
	_focus = focus
	_interactive = interactive
	# Only guardians steer the camera from the map; everyone else clicks through.
	mouse_filter = Control.MOUSE_FILTER_STOP if interactive else Control.MOUSE_FILTER_IGNORE
	if visible and not activity.is_empty():
		show()
	else:
		hide()
	queue_redraw()

func set_heading(degrees: float) -> void:
	if absf(degrees - _heading) > 1.0:
		_heading = degrees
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
	if screen_flip:
		normalized = Vector2.ONE - normalized
	focus_requested.emit(Vector2(normalized.x * _map_size.x, normalized.y * _map_size.y))

func _draw() -> void:
	var frame := Rect2(Vector2.ZERO, size)
	BlockUI.panel(self, frame, 1.0, BlockUI.CYAN, true)
	BlockUI.text(self, Locale.tr_key("activity.minimap.map"), Vector2(10, 18), 13, BlockUI.PAPER)
	var rect := _content_rect()
	draw_rect(rect, Color("#0a1030"))
	# Faint brick grid.
	var step := rect.size.x / 12.0
	for i in range(1, 12):
		var x := rect.position.x + step * i
		var y := rect.position.y + rect.size.y / 12.0 * i
		draw_line(Vector2(x, rect.position.y), Vector2(x, rect.end.y), Color(BlockUI.RIM, 0.25))
		draw_line(Vector2(rect.position.x, y), Vector2(rect.end.x, y), Color(BlockUI.RIM, 0.25))
	draw_rect(rect, BlockUI.INK, false, 2.0)
	if _activity.is_empty():
		return
	var ship_tile := Vector2(float(_activity.get("shipX", 0)) + 0.5, float(_activity.get("shipY", 0)) + 0.5)
	var ship := _to_map(ship_tile, rect)
	var extent := float(_activity.get("buildHalfExtent", 0))
	if extent > 0.0:
		var a := _to_map(ship_tile - Vector2(extent, extent), rect)
		var b := _to_map(ship_tile + Vector2(extent, extent), rect)
		draw_rect(Rect2(a, b - a), Color(BlockUI.CYAN, 0.08))
		draw_rect(Rect2(a, b - a), Color(BlockUI.CYAN, 0.55), false, 1.0)
	for row in _activity.get("structures", []):
		if int(row.get("hp", 0)) > 0:
			var p := _to_map(Vector2(float(row.get("x", 0)) + 0.5, float(row.get("y", 0)) + 0.5), rect)
			draw_rect(Rect2(p - Vector2(1.5, 1.5), Vector2(3, 3)), Color("c4ceda"))
	if _interactive:
		for row in _activity.get("monsters", []):
			if int(row.get("hp", 0)) <= 0:
				continue
			var kind := str(row.get("kind", "dog"))
			var tint := Color("b06bff") if kind == "flying" else (Color("63bd71") if kind == "heavy" else Color("ff6a7a"))
			_dot(_to_map(Vector2(float(row.get("x", 0)) + 0.5, float(row.get("y", 0)) + 0.5), rect), tint, 2.5)
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 260.0)
	draw_circle(ship, 6.0 + pulse * 2.0, Color(BlockUI.BLUE, 0.25))
	BlockUI.glyph(self, "ship", Rect2(ship - Vector2(5, 5), Vector2(10, 10)), BlockUI.BLUE)
	if _player.x >= 0:
		var me := _to_map(_player, rect)
		var forward := Vector2.UP.rotated(deg_to_rad(_heading + (180.0 if screen_flip else 0.0)))
		var side := forward.orthogonal()
		var cone := PackedVector2Array([me, me + (forward * 26.0 + side * 13.0), me + (forward * 26.0 - side * 13.0)])
		draw_colored_polygon(cone, Color(BlockUI.GOLD, 0.18))
		var arrow := PackedVector2Array([me + forward * 6.0, me - forward * 4.0 + side * 4.5, me - forward * 2.0, me - forward * 4.0 - side * 4.5])
		draw_colored_polygon(arrow, BlockUI.GOLD)
		draw_polyline(arrow + PackedVector2Array([arrow[0]]), BlockUI.INK, 1.0)
	if _focus.x >= 0 and _interactive:
		var focus_point := _to_map(_focus, rect)
		draw_rect(Rect2(focus_point - Vector2(5, 5), Vector2(10, 10)), Color("ffffff"), false, 1.3)

func _content_rect() -> Rect2:
	return Rect2(Vector2(9, 26), size - Vector2(18, 38))

func _to_map(tile: Vector2, rect: Rect2) -> Vector2:
	var normalized := Vector2(tile.x / _map_size.x, tile.y / _map_size.y)
	if screen_flip:
		normalized = Vector2.ONE - normalized
	return rect.position + normalized * rect.size

func _dot(point: Vector2, color: Color, radius: float) -> void:
	draw_circle(point, radius, color)
