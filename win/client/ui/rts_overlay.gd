extends Control
## RTS-mode screen overlay (Guardian, top-down camera, cursor released with `):
## the drag-selection box, short-lived order markers on the ground (green move,
## red attack, yellow patrol) and a one-line mode banner with the armed command.
## Drawing only: it never takes input (mouse_filter = IGNORE).

const MARKER_LIFE := 0.7
const COLORS := {
	&"move": Color(0.35, 1.0, 0.45),
	&"attack": Color(1.0, 0.3, 0.25),
	&"patrol": Color(1.0, 0.85, 0.2),
}

## Callable(world: Vector3) -> Vector2 (Vector2.INF when off camera).
var project: Callable
var banner := ""
var _box_from := Vector2.INF
var _box_to := Vector2.INF
var _markers: Array = []

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)

func set_box(from: Vector2, to: Vector2) -> void:
	_box_from = from
	_box_to = to
	queue_redraw()

func clear_box() -> void:
	_box_from = Vector2.INF
	queue_redraw()

func add_marker(world: Vector3, kind: StringName) -> void:
	_markers.append({"world": world, "kind": kind, "age": 0.0})

func clear_all() -> void:
	_box_from = Vector2.INF
	_markers.clear()
	banner = ""
	queue_redraw()

func _process(delta: float) -> void:
	if not visible:
		return
	for marker in _markers:
		marker.age += delta
	_markers = _markers.filter(func(m): return m.age < MARKER_LIFE)
	queue_redraw()

func _draw() -> void:
	if _box_from.is_finite() and _box_to.is_finite():
		var rect := Rect2(_box_from, Vector2.ZERO).expand(_box_to)
		draw_rect(rect, Color(0.35, 1.0, 0.45, 0.12), true)
		draw_rect(rect, Color(0.35, 1.0, 0.45, 0.9), false, 1.5)
	if project.is_valid():
		for marker in _markers:
			var screen: Vector2 = project.call(marker.world)
			if not screen.is_finite():
				continue
			var t: float = marker.age / MARKER_LIFE
			var color: Color = COLORS.get(marker.kind, Color.WHITE)
			color.a = 1.0 - t
			var radius := lerpf(18.0, 6.0, t)
			draw_arc(screen, radius, 0.0, TAU, 24, color, 2.0)
			draw_line(screen + Vector2(-radius, 0) * 0.5, screen + Vector2(radius, 0) * 0.5, color, 2.0)
			draw_line(screen + Vector2(0, -radius) * 0.5, screen + Vector2(0, radius) * 0.5, color, 2.0)
	if not banner.is_empty():
		var font := get_theme_default_font()
		var at := Vector2(size.x * 0.5, 34.0)
		var width := font.get_string_size(banner, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
		draw_rect(Rect2(at - Vector2(width * 0.5 + 10, 18), Vector2(width + 20, 26)), Color(0, 0, 0, 0.55), true)
		draw_string(font, at - Vector2(width * 0.5, 0), banner, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.35, 1.0, 0.45))
