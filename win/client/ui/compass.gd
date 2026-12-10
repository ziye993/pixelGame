extends Control

const BlockUI := preload("res://ui/block_ui.gd")
const DIRECTIONS := ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
const ACCENT := Color("#ffc93c")
const TEXT := Color("#edf6ff")
const MUTED := Color("#aebfd0")
const PANEL := Color("#0b1524eb")
const EDGE := Color("#426273")
const OBJECTIVE := Color("#8dd4ff")
const ANGLE_RESPONSE := 17.0
const OBJECTIVE_HIDE_DISTANCE := 3.0

var heading := 0.0
var _enabled := true
var _heading_initialized := false
var _source_camera: Camera3D
var _target: Node3D
var _range_origin: Node3D
var _anchor_offset := Vector3.ZERO
var _target_name := ""
var _hint_visible := false
var _hint_center := Vector2.ZERO
var _hint_direction := Vector2.ZERO
var _hint_edge := -1
var _hint_heading := -1
var _hint_distance := -1

func _ready() -> void:
	name = "DIRECTION_HUD"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(queue_redraw)
	process_priority = 10
	hide()

func set_enabled(enabled: bool) -> void:
	if enabled == _enabled:
		return
	_enabled = enabled
	if not enabled:
		_hide_direction_hud()

func set_target(target: Node3D, display_name: String = "", range_origin: Node3D = null, anchor_offset: Vector3 = Vector3.ZERO) -> void:
	if display_name.is_empty():
		display_name = Locale.tr_key("hud.compass.target.941f08")
	if target == _target and display_name == _target_name and range_origin == _range_origin and anchor_offset == _anchor_offset:
		return
	_target = target
	_target_name = display_name
	_range_origin = range_origin
	_anchor_offset = anchor_offset
	_hide_hint()

## Top-down view: the camera looks straight down with a fixed screen
## orientation, so a heading strip would be frozen and meaningless. Only the
## objective pointer is drawn, and it no longer waits for a level heading.
var top_down := false

func set_top_down(enabled: bool) -> void:
	if top_down != enabled:
		top_down = enabled
		# Re-snap the strip to the real heading when it comes back.
		_heading_initialized = false
		queue_redraw()

func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if not _enabled or camera == null or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		_hide_direction_hud()
		return
	_present(camera, delta)

func _hide_direction_hud() -> void:
	_heading_initialized = false
	_source_camera = null
	_hide_hint()
	hide()

func _present(camera: Camera3D, delta: float) -> void:
	if top_down:
		_heading_initialized = true
		_source_camera = camera
		show()
		_update_hint(camera, delta)
		return
	var forward := -camera.global_basis.z
	if Vector2(forward.x, forward.z).length_squared() < 0.000001:
		if _heading_initialized:
			_update_hint(camera, delta)
		return
	var observed := _bearing(forward)
	var previous := heading
	var source_changed := not _heading_initialized or camera != _source_camera
	if source_changed:
		heading = observed
	else:
		heading = smooth_heading(heading, observed, delta)
	_heading_initialized = true
	_source_camera = camera
	show()
	if source_changed or not is_equal_approx(previous, heading):
		queue_redraw()
	_update_hint(camera, delta)

static func smooth_heading(from: float, to: float, delta: float) -> float:
	var error := wrapf(to - from, -180.0, 180.0)
	if absf(error) < 0.12 or absf(error) > 95.0:
		return fposmod(to, 360.0)
	return fposmod(from + error * (1.0 - exp(-ANGLE_RESPONSE * maxf(delta, 0.0))), 360.0)

static func _bearing(vector: Vector3) -> float:
	return fposmod(rad_to_deg(atan2(vector.x, -vector.z)), 360.0)

func _update_hint(camera: Camera3D, delta: float) -> void:
	if not is_instance_valid(_target) or not _target.is_visible_in_tree() or size.x < 480.0 or size.y < 320.0:
		_hide_hint()
		return
	var origin := _range_origin.global_position if is_instance_valid(_range_origin) and _range_origin.is_inside_tree() else camera.global_position
	var to_target := _target.global_position - origin
	var distance := Vector2(to_target.x, to_target.z).length()
	if distance <= OBJECTIVE_HIDE_DISTANCE:
		_hide_hint()
		return
	var anchor := _target.global_position + _anchor_offset
	var direction := _offscreen_direction(camera, anchor)
	if direction.is_zero_approx():
		_hide_hint()
		return
	_place_hint(direction, posmod(roundi(_bearing(to_target)), 360), roundi(distance), delta)

func _offscreen_direction(camera: Camera3D, anchor: Vector3) -> Vector2:
	if camera.is_position_behind(anchor):
		var relative := camera.to_local(anchor)
		if absf(relative.x) < maxf(0.35, absf(relative.z) * 0.10):
			return Vector2.DOWN
		return Vector2.LEFT if relative.x < 0.0 else Vector2.RIGHT
	var projected := camera.unproject_position(anchor)
	var visible_area := Rect2(Vector2.ZERO, size).grow(-5.0 if _hint_visible else 5.0)
	if not projected.is_finite() or visible_area.has_point(projected):
		return Vector2.ZERO
	return (projected - size * 0.5).normalized()

func _place_hint(direction: Vector2, bearing: int, distance: int, delta: float) -> void:
	var zoom := _hint_scale()
	var center := size * 0.5
	var vertical_inset := minf(size.y * 0.40, maxf(210.0, size.y * 0.26))
	var extent := Vector2(center.x - (62.0 * zoom + 14.0), center.y - vertical_inset)
	var ray_x := extent.x / maxf(absf(direction.x), 0.0001)
	var ray_y := extent.y / maxf(absf(direction.y), 0.0001)
	var edge: int
	if ray_x < ray_y:
		edge = 0 if direction.x < 0.0 else 1
	else:
		edge = 2 if direction.y < 0.0 else 3
	var point := center + direction * minf(ray_x, ray_y)
	if _hint_visible and _hint_edge == edge:
		point = _hint_center.lerp(point, 1.0 - exp(-20.0 * maxf(delta, 0.0)))
		if _hint_center.distance_squared_to(point) < 0.01:
			point = _hint_center
	if _hint_visible and _hint_center.is_equal_approx(point) and _hint_direction.is_equal_approx(direction) and _hint_heading == bearing and _hint_distance == distance:
		return
	_hint_visible = true
	_hint_center = point
	_hint_direction = direction
	_hint_edge = edge
	_hint_heading = bearing
	_hint_distance = distance
	queue_redraw()

func _hide_hint() -> void:
	if _hint_visible:
		_hint_visible = false
		_hint_edge = -1
		queue_redraw()

func _draw() -> void:
	if not _heading_initialized:
		return
	if not top_down:
		_draw_compass()
	if _hint_visible:
		_draw_target_hint()

func _draw_compass() -> void:
	var center_x := roundf(size.x * 0.5)
	var half_width := minf(280.0 * _hint_scale(), size.x * 0.42)
	var spacing := (half_width - 15.0) / 60.0
	var shell := Rect2(center_x - half_width, 6.0, half_width * 2.0, 34.0)
	BlockUI.panel(self, shell, 1.0, Color.TRANSPARENT, false, 0.82)
	var from := floori((heading - 60.0) / 15.0) * 15
	var to := ceili((heading + 60.0) / 15.0) * 15
	for tick in range(from, to + 1, 15):
		var angle_offset := float(tick) - heading
		if absf(angle_offset) > 60.0:
			continue
		var degree := posmod(tick, 360)
		var x := roundf(center_x + angle_offset * spacing)
		var cardinal := degree % 45 == 0
		var strength := 1.0 - smoothstep(44.0, 60.0, absf(angle_offset)) * 0.75
		var tick_color := Color(TEXT if cardinal else MUTED, strength)
		draw_rect(Rect2(x - 1.0, 27.0, 2.0, 7.0 if cardinal else 4.0), tick_color)
		if cardinal:
			_text(DIRECTIONS[degree / 45], Vector2(x, 23), 15, Color(ACCENT if degree == 0 else TEXT, strength))
		elif degree % 30 == 0 and absf(angle_offset) > 9.0:
			_text(str(degree), Vector2(x, 22), 11, tick_color)
	# Heading readout hangs below the strip like a brick tab.
	var shown := posmod(roundi(heading), 360)
	var tab := Rect2(center_x - 30.0, 38.0, 60.0, 18.0)
	BlockUI.tile(self, tab, 1.0, Color("#232a5c"), Color.TRANSPARENT)
	draw_colored_polygon(PackedVector2Array([Vector2(center_x - 5, 38), Vector2(center_x + 5, 38), Vector2(center_x, 33)]), ACCENT)
	_text("%03d°" % shown, Vector2(center_x, 52), 13, ACCENT, 60.0)

func _draw_target_hint() -> void:
	var zoom := _hint_scale()
	var dimensions := Vector2(124, 42) * zoom
	var panel := Rect2((_hint_center - dimensions * 0.5).round(), dimensions.round())
	BlockUI.panel(self, panel, zoom, OBJECTIVE, false)
	var point := panel.position + Vector2(16, 20) * zoom
	var tip := point + _hint_direction * 7.0 * zoom
	var base := point - _hint_direction * 4.0 * zoom
	var cross := _hint_direction.orthogonal() * 5.0 * zoom
	draw_colored_polygon(PackedVector2Array([tip, base + cross, base - cross]), OBJECTIVE)
	var text_x := panel.position.x + 73.0 * zoom
	_text(_target_name, Vector2(text_x, panel.position.y + 17.0 * zoom), roundi(14.0 * zoom), TEXT, 84.0 * zoom)
	_text(Locale.tr_key("hud.compass.03d.slots.a2d0a8") % [_hint_heading, _hint_distance], Vector2(text_x, panel.position.y + 31.0 * zoom), roundi(12.0 * zoom), MUTED, 84.0 * zoom)

func _hint_scale() -> float:
	return clampf(size.y / 980.0, 0.92, 1.24)

func _text(value: String, at: Vector2, pixels: int, color: Color, width := 48.0) -> void:
	BlockUI.text(self, value, Vector2(at.x - width * 0.5, at.y), pixels, color, width, HORIZONTAL_ALIGNMENT_CENTER)
