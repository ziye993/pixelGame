extends RefCounted
## Shared drawing kit for the block-built ("toy brick") HUD.
##
## Every surface is drawn as a moulded plastic brick: a flat face, a bright
## top lip, a darker extruded bottom side, a hard outline and optional studs.
## All helpers take the CanvasItem that is currently inside its _draw() call,
## so any Control can use them without changing its node structure.

# Palette sampled from the neon-night art direction.
const INK := Color("#05060f")
const FACE := Color("#161b3d")
const FACE_LIGHT := Color("#232a5c")
const SIDE := Color("#0b0e24")
const RIM := Color("#3a4488")
const PAPER := Color("#f4f7ff")
const MUTED := Color("#a9b4d8")
const DIM := Color("#6b76a6")
const MINT := Color("#4ff0c8")
const GREEN := Color("#47d96b")
const GOLD := Color("#ffc93c")
const AMBER := Color("#ffa63c")
const RED := Color("#ff4f6a")
const BLUE := Color("#4fb6ff")
const VIOLET := Color("#b06bff")
const CYAN := Color("#3fe7ff")
const KEY_FACE := Color("#e9edf7")
const KEY_SIDE := Color("#8e97b3")
const KEY_TEXT := Color("#141834")
const PANEL_ALPHA := 0.9

static var _font: SystemFont
static var _font_bold: SystemFont

static func font(bold := true) -> Font:
	if _font == null:
		_font = SystemFont.new()
		_font.font_names = PackedStringArray(["Segoe UI", "Microsoft YaHei UI", "Yu Gothic UI", "Meiryo UI", "Noto Sans CJK JP", "sans-serif"])
		_font.font_weight = 500
		_font_bold = SystemFont.new()
		_font_bold.font_names = _font.font_names
		_font_bold.font_weight = 800
	return _font_bold if bold else _font

## A plastic brick panel. `studs` draws toy-brick studs along the top edge.
static func panel(ci: CanvasItem, rect: Rect2, s: float, accent := Color(0, 0, 0, 0), studs := false, alpha := PANEL_ALPHA) -> void:
	var px := maxf(1.0, roundf(s))
	var depth := maxf(2.0, roundf(3.0 * s))
	# Soft drop shadow so panels read against bright neon scenery.
	ci.draw_rect(Rect2(rect.position + Vector2(px * 2.0, px * 3.0), rect.size), Color(0, 0, 0, 0.35 * alpha))
	# Outline, extruded side, face, top lip.
	ci.draw_rect(rect.grow(px), Color(INK, alpha))
	ci.draw_rect(rect, Color(SIDE, alpha))
	var face := Rect2(rect.position, Vector2(rect.size.x, maxf(0.0, rect.size.y - depth)))
	ci.draw_rect(face, Color(FACE, alpha))
	ci.draw_rect(Rect2(face.position, Vector2(face.size.x, px)), Color(RIM, alpha))
	ci.draw_rect(Rect2(face.position, Vector2(px, face.size.y)), Color(RIM, alpha * 0.55))
	if accent.a > 0.0:
		ci.draw_rect(Rect2(face.position, Vector2(face.size.x, px * 2.0)), accent)
	if studs:
		stud_row(ci, Vector2(rect.position.x + 10.0 * s, rect.position.y), rect.size.x - 20.0 * s, s, accent if accent.a > 0.0 else RIM)

## Row of round studs sitting on top of `left` (y is the brick's top edge).
static func stud_row(ci: CanvasItem, left: Vector2, width: float, s: float, tint: Color) -> void:
	var pitch := 18.0 * s
	var count := maxi(1, floori(width / pitch))
	var start := left.x + (width - (count - 1) * pitch) * 0.5
	for i in count:
		stud(ci, Vector2(start + i * pitch, left.y), s, tint)

static func stud(ci: CanvasItem, base_center: Vector2, s: float, tint: Color) -> void:
	var w := 10.0 * s
	var h := 3.0 * s
	var body := Rect2(base_center.x - w * 0.5, base_center.y - h, w, h)
	ci.draw_rect(body.grow(maxf(1.0, s)), INK)
	ci.draw_rect(body, tint.darkened(0.25))
	ci.draw_rect(Rect2(body.position, Vector2(w, maxf(1.0, s))), tint.lightened(0.35))

## Small toy-brick tile (hotbar slot, icon well).
static func tile(ci: CanvasItem, rect: Rect2, s: float, base: Color, edge: Color, edge_width := 0.0) -> void:
	var px := maxf(1.0, roundf(s))
	var depth := maxf(2.0, roundf(3.0 * s))
	ci.draw_rect(rect.grow(px), INK)
	ci.draw_rect(rect, base.darkened(0.45))
	ci.draw_rect(Rect2(rect.position, Vector2(rect.size.x, rect.size.y - depth)), base)
	ci.draw_rect(Rect2(rect.position, Vector2(rect.size.x, px)), base.lightened(0.28))
	if edge_width > 0.0:
		ci.draw_rect(rect.grow(px), edge, false, edge_width * s)

## Keyboard key cap with a label, e.g. "E", "Tab", "RMB".
static func keycap(ci: CanvasItem, rect: Rect2, label: String, s: float, face := KEY_FACE, text := KEY_TEXT) -> void:
	var px := maxf(1.0, roundf(s))
	var depth := maxf(2.0, roundf(2.5 * s))
	ci.draw_rect(rect.grow(px), INK)
	ci.draw_rect(rect, face.darkened(0.38))
	var top := Rect2(rect.position, Vector2(rect.size.x, rect.size.y - depth))
	ci.draw_rect(top, face)
	ci.draw_rect(Rect2(top.position, Vector2(top.size.x, px)), face.lightened(0.4))
	var pixels := roundi(minf(top.size.y * 0.72, 14.0 * s))
	if label.length() > 2:
		pixels = roundi(pixels * 0.78)
	text_center(ci, label, Rect2(top.position, top.size), pixels, text, false)

static func keycap_width(label: String, s: float) -> float:
	return maxf(20.0 * s, font().get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(11.0 * s)).x + 12.0 * s)

## Chunky meter with a glossy fill, optional ghost trail and segment ticks.
static func meter(ci: CanvasItem, rect: Rect2, fill: float, tint: Color, s: float, trail := 0.0, trail_tint := Color("#ff8a7a"), segments := 0) -> void:
	var px := maxf(1.0, roundf(s))
	ci.draw_rect(rect.grow(px), INK)
	ci.draw_rect(rect, Color("#0a0c1e"))
	ci.draw_rect(Rect2(rect.position, Vector2(rect.size.x, px)), Color(0, 0, 0, 0.6))
	fill = clampf(fill, 0.0, 1.0)
	trail = clampf(trail, 0.0, 1.0)
	if trail > fill:
		ci.draw_rect(Rect2(rect.position, Vector2(rect.size.x * trail, rect.size.y)), trail_tint)
	if fill > 0.0:
		var bar := Rect2(rect.position, Vector2(maxf(px, rect.size.x * fill), rect.size.y))
		ci.draw_rect(bar, tint.darkened(0.18))
		ci.draw_rect(Rect2(bar.position, Vector2(bar.size.x, ceilf(bar.size.y * 0.45))), tint)
		ci.draw_rect(Rect2(bar.position + Vector2(0, px), Vector2(bar.size.x, px)), tint.lightened(0.45))
	if segments > 1:
		for i in range(1, segments):
			var x := roundf(rect.position.x + rect.size.x * float(i) / float(segments))
			ci.draw_rect(Rect2(x, rect.position.y, px, rect.size.y), Color(INK, 0.75))

## Square checkbox drawn as a tiny brick.
static func checkbox(ci: CanvasItem, rect: Rect2, done: bool, s: float) -> void:
	ci.draw_rect(rect.grow(maxf(1.0, s)), INK)
	ci.draw_rect(rect, Color("#0d1030"))
	ci.draw_rect(rect, MUTED, false, maxf(1.0, s))
	if done:
		var p := rect.position
		var w := rect.size.x
		ci.draw_polyline(PackedVector2Array([p + Vector2(0.2, 0.52) * w, p + Vector2(0.42, 0.74) * w, p + Vector2(0.82, 0.24) * w]), GREEN, maxf(2.0, 2.2 * s))

## Rounded pill tag, e.g. "IN PROGRESS".
static func tag(ci: CanvasItem, at: Vector2, label: String, pixels: int, tint: Color, s: float) -> Rect2:
	var width := font().get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x + 12.0 * s
	var rect := Rect2(at, Vector2(width, pixels + 6.0 * s))
	ci.draw_rect(rect, Color(tint, 0.18))
	ci.draw_rect(rect, Color(tint, 0.85), false, maxf(1.0, s))
	text_center(ci, label, rect, pixels, tint, false)
	return rect

## Text with a 1px ink outline so it stays readable over any scenery.
static func text(ci: CanvasItem, value: String, at: Vector2, pixels: int, tint: Color, width := -1.0, align := HORIZONTAL_ALIGNMENT_LEFT, bold := true, outline := true) -> void:
	if value.is_empty():
		return
	var f := font(bold)
	at = at.round()
	if outline:
		ci.draw_string_outline(f, at, value, align, width, pixels, maxi(2, roundi(pixels / 6.0)), Color(INK, 0.9 * tint.a))
	ci.draw_string(f, at, value, align, width, pixels, tint)

## Text centred inside `rect` both ways.
static func text_center(ci: CanvasItem, value: String, rect: Rect2, pixels: int, tint: Color, outline := true) -> void:
	var f := font()
	var ascent := f.get_ascent(pixels)
	var descent := f.get_descent(pixels)
	var baseline := rect.position.y + (rect.size.y + ascent - descent) * 0.5
	text(ci, value, Vector2(rect.position.x, baseline), pixels, tint, rect.size.x, HORIZONTAL_ALIGNMENT_CENTER, true, outline)

static func text_width(value: String, pixels: int) -> float:
	return font().get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x

## Simple pixel glyphs used by HUD rows. Drawn into a square `rect`.
static func glyph(ci: CanvasItem, kind: String, rect: Rect2, tint: Color) -> void:
	var o := rect.position
	var w := rect.size.x
	var r := func(x: float, y: float, ww: float, hh: float, c: Color) -> void:
		ci.draw_rect(Rect2(o + Vector2(x, y) * w, Vector2(ww, hh) * w), c)
	match kind:
		"cross":
			r.call(0.36, 0.1, 0.28, 0.8, tint)
			r.call(0.1, 0.36, 0.8, 0.28, tint)
		"wrench":
			r.call(0.12, 0.12, 0.36, 0.14, tint)
			r.call(0.12, 0.12, 0.14, 0.36, tint)
			r.call(0.3, 0.3, 0.16, 0.16, tint)
			r.call(0.44, 0.44, 0.16, 0.16, tint)
			r.call(0.58, 0.58, 0.3, 0.3, tint)
		"ammo":
			for i in 3:
				r.call(0.12 + i * 0.28, 0.3, 0.2, 0.6, tint)
				r.call(0.14 + i * 0.28, 0.14, 0.16, 0.18, tint.lightened(0.35))
		"shield":
			r.call(0.15, 0.1, 0.7, 0.45, tint)
			r.call(0.25, 0.55, 0.5, 0.18, tint)
			r.call(0.38, 0.73, 0.24, 0.15, tint)
		"grenade":
			r.call(0.22, 0.3, 0.56, 0.6, tint)
			r.call(0.36, 0.12, 0.28, 0.18, tint.lightened(0.3))
			r.call(0.6, 0.06, 0.24, 0.1, tint.lightened(0.3))
		"ship":
			r.call(0.4, 0.05, 0.2, 0.55, tint)
			r.call(0.2, 0.4, 0.6, 0.25, tint)
			r.call(0.1, 0.65, 0.2, 0.25, tint)
			r.call(0.7, 0.65, 0.2, 0.25, tint)
		"core":
			r.call(0.3, 0.1, 0.4, 0.8, tint)
			r.call(0.1, 0.3, 0.8, 0.4, tint)
			r.call(0.38, 0.38, 0.24, 0.24, PAPER)
		"clock":
			ci.draw_circle(o + Vector2(0.5, 0.5) * w, 0.42 * w, tint)
			ci.draw_circle(o + Vector2(0.5, 0.5) * w, 0.3 * w, FACE)
			r.call(0.46, 0.22, 0.08, 0.3, tint)
			r.call(0.46, 0.46, 0.24, 0.08, tint)
		"hammer":
			r.call(0.1, 0.1, 0.6, 0.26, tint)
			r.call(0.36, 0.36, 0.16, 0.56, tint.darkened(0.2))
		"bag":
			r.call(0.15, 0.32, 0.7, 0.58, tint)
			r.call(0.3, 0.12, 0.4, 0.22, tint.darkened(0.25))
			r.call(0.3, 0.5, 0.4, 0.1, tint.darkened(0.3))
		"shop":
			r.call(0.08, 0.14, 0.84, 0.22, GOLD)
			r.call(0.16, 0.42, 0.68, 0.48, tint)
			r.call(0.4, 0.58, 0.2, 0.32, tint.darkened(0.4))
		"build":
			r.call(0.08, 0.5, 0.84, 0.42, tint)
			r.call(0.2, 0.36, 0.2, 0.14, tint.lightened(0.3))
			r.call(0.6, 0.36, 0.2, 0.14, tint.lightened(0.3))
		"planet":
			ci.draw_circle(o + Vector2(0.5, 0.5) * w, 0.36 * w, tint)
			r.call(0.0, 0.46, 1.0, 0.08, tint.lightened(0.3))
		_:
			r.call(0.2, 0.2, 0.6, 0.6, tint)
