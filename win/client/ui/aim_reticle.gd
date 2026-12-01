extends Control

const LIGHT_MARK := Color("#e1f4ff")
const HEAVY_MARK := Color("#ffd385")
const MARK_EDGE := Color("#07101c")
const ACTION_MARK := Color("#a9f5e5")
const SUPPORT_MARK := Color("#b3ecff")
const BLOCKED_MARK := Color("#ffaab0")
const HURT_EDGE := Color("#de554a")

const FIREARM_LINES := [
	Vector4(-13, 0, -5, 0), Vector4(13, 0, 5, 0),
	Vector4(0, -13, 0, -5), Vector4(0, 13, 0, 5),
]
const MELEE_LINES := [
	Vector4(-11, -5, -11, 5), Vector4(-11, -5, -7, -5), Vector4(-11, 5, -7, 5),
	Vector4(11, -5, 11, 5), Vector4(11, -5, 7, -5), Vector4(11, 5, 7, 5),
]
const ACTION_LINES := [
	Vector4(-9, -9, -4, -9), Vector4(-9, -9, -9, -4),
	Vector4(9, -9, 4, -9), Vector4(9, -9, 9, -4),
	Vector4(-9, 9, -4, 9), Vector4(-9, 9, -9, 4),
	Vector4(9, 9, 4, 9), Vector4(9, 9, 9, 4),
]
const MOUNTED_LINES := [
	Vector4(-17, 0, -7, 0), Vector4(17, 0, 7, 0),
	Vector4(0, -16, 0, -7), Vector4(0, 16, 0, 7),
	Vector4(-16, -3, -16, 3), Vector4(16, -3, 16, 3),
]
const EMPTY_LINES := [Vector4(-4, 18, 4, 18)]
const RELOAD_LINES := [Vector4(-6, 18, -2, 18), Vector4(2, 18, 6, 18)]
const BLOCKED_LINES := [Vector4(-4, 21, 4, 15)]

var player_view: TemporaryView
var _aim_enabled := false
var _mode: StringName = &"firearm"
var _status: StringName = &""

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func set_aim_state(enabled: bool, mode: StringName = &"firearm", status: StringName = &"") -> void:
	if _aim_enabled == enabled and _mode == mode and _status == status:
		return
	_aim_enabled = enabled
	_mode = mode
	_status = status
	queue_redraw()

func _aim_is_visible(mouse_captured: bool) -> bool:
	return _aim_enabled and mouse_captured and is_instance_valid(player_view) and not player_view.free_look

func _process(_delta: float) -> void:
	var feedback := player_view.combat_feedback() if is_instance_valid(player_view) else null
	visible = _aim_is_visible(Input.mouse_mode == Input.MOUSE_MODE_CAPTURED) or (feedback != null and feedback.hurt_alpha() > 0.0)
	if visible:
		queue_redraw()

func _draw() -> void:
	var feedback := player_view.combat_feedback() if is_instance_valid(player_view) else null
	if feedback != null:
		var edge: Dictionary = feedback.hurt_edge()
		if float(edge.get("alpha", 0.0)) > 0.0:
			_draw_hurt_edges(edge)
	if not _aim_is_visible(Input.mouse_mode == Input.MOUSE_MODE_CAPTURED):
		return
	var center := _aim_point()
	var zoom := _aim_zoom()
	_draw_aim_glyph(center, zoom)
	if feedback != null and feedback.hit_mark_alpha() > 0.0:
		_draw_hit_mark(center, zoom, feedback.hit_mark_alpha(), feedback.hit_mark_heavy())

func _aim_point() -> Vector2:
	return player_view.reticle_position(size * 0.5)

func _aim_zoom() -> float:
	return clampf(size.y / 1080.0, 0.82, 1.42)

func _draw_aim_glyph(center: Vector2, zoom: float) -> void:
	var lines := FIREARM_LINES
	var ink := LIGHT_MARK
	match _mode:
		&"melee": lines = MELEE_LINES
		&"mounted": lines = MOUNTED_LINES
		&"interact", &"support":
			lines = ACTION_LINES
			ink = ACTION_MARK if _mode == &"interact" else SUPPORT_MARK
	_draw_strokes(lines, center, zoom, ink)
	var status_center := center + Vector2.DOWN * (3.0 * zoom if _mode == &"mounted" else 0.0)
	match _status:
		&"empty": _draw_strokes(EMPTY_LINES, status_center, zoom, HEAVY_MARK)
		&"reload": _draw_strokes(RELOAD_LINES, status_center, zoom, HEAVY_MARK)
		&"blocked": _draw_strokes(BLOCKED_LINES, status_center, zoom, BLOCKED_MARK)

func _draw_strokes(lines: Array, center: Vector2, zoom: float, ink: Color) -> void:
	var fine_width := maxf(1.5, 1.75 * zoom)
	var coarse_width := fine_width + 2.25 * zoom
	for line: Vector4 in lines:
		var start := center + Vector2(line.x, line.y) * zoom
		var finish := center + Vector2(line.z, line.w) * zoom
		draw_line(start, finish, MARK_EDGE, coarse_width, true)
	for line: Vector4 in lines:
		var start := center + Vector2(line.x, line.y) * zoom
		var finish := center + Vector2(line.z, line.w) * zoom
		draw_line(start, finish, ink, fine_width, true)

static func hurt_polygons(view_size: Vector2, edge: Dictionary) -> Array[PackedVector2Array]:
	var polygons: Array[PackedVector2Array] = []
	if float(edge.get("alpha", 0.0)) <= 0.0:
		return polygons
	var thickness := view_size.y * float(edge.get("band", 0.075))
	if bool(edge.get("neutral", true)):
		var middle := view_size.y - thickness * 2.0
		polygons.append(_rect_polygon(Rect2(0.0, 0.0, view_size.x, thickness)))
		polygons.append(_rect_polygon(Rect2(0.0, view_size.y - thickness, view_size.x, thickness)))
		polygons.append(_rect_polygon(Rect2(0.0, thickness, thickness, middle)))
		polygons.append(_rect_polygon(Rect2(view_size.x - thickness, thickness, thickness, middle)))
		return polygons
	for sector in edge.get("sectors", []):
		polygons.append(_sector_polygon(view_size, int(sector), thickness))
	return polygons

static func _rect_polygon(rect: Rect2) -> PackedVector2Array:
	return PackedVector2Array([
		rect.position,
		Vector2(rect.end.x, rect.position.y),
		rect.end,
		Vector2(rect.position.x, rect.end.y),
	])

static func _sector_polygon(view_size: Vector2, sector: int, thickness: float) -> PackedVector2Array:
	var center := view_size * 0.5
	var angle := float(sector) * TAU / 8.0
	var outer := PackedVector2Array()
	var inner := PackedVector2Array()
	for step in 5:
		var direction := Vector2.from_angle(lerpf(angle - TAU / 16.0, angle + TAU / 16.0, float(step) / 4.0))
		var hit := _ray_border(view_size, center, direction)
		outer.append(hit)
		var inward := center - hit
		if inward.length_squared() <= 0.01:
			inward = -direction
		inner.append(hit + inward.normalized() * thickness)
	var polygon := PackedVector2Array()
	polygon.append_array(outer)
	inner.reverse()
	polygon.append_array(inner)
	return polygon

static func _ray_border(view_size: Vector2, origin: Vector2, direction: Vector2) -> Vector2:
	var limit := INF
	if absf(direction.x) > 0.0001:
		var edge_x := view_size.x if direction.x > 0.0 else 0.0
		limit = minf(limit, (edge_x - origin.x) / direction.x)
	if absf(direction.y) > 0.0001:
		var edge_y := view_size.y if direction.y > 0.0 else 0.0
		limit = minf(limit, (edge_y - origin.y) / direction.y)
	return origin + direction * maxf(limit, 0.0)

func _draw_hurt_edges(edge: Dictionary) -> void:
	var color := Color(HURT_EDGE, float(edge.alpha))
	for polygon in hurt_polygons(size, edge):
		draw_colored_polygon(polygon, color)

func _draw_hit_mark(center: Vector2, zoom: float, alpha: float, heavy: bool) -> void:
	var ink := HEAVY_MARK if heavy else LIGHT_MARK
	ink.a = alpha
	var outline := Color(MARK_EDGE, alpha * 0.88)
	var color_width := (2.2 if heavy else 1.7) * zoom
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var direction := corner.normalized() * zoom
		var inner := center + direction * 11.0
		var outer := center + direction * (18.0 if heavy else 16.5)
		draw_line(inner, outer, outline, color_width + 2.0 * zoom, true)
		draw_line(inner, outer, ink, color_width, true)
		if heavy:
			var accent_start := center + direction * 21.0
			var accent_end := center + direction * 24.0
			draw_line(accent_start, accent_end, outline, color_width + 2.0 * zoom, true)
			draw_line(accent_start, accent_end, ink, color_width, true)

