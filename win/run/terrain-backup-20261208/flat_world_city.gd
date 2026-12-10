extends Node3D

## Cities of the flat world (docs/37): buildings, props, viaducts, the summit
## tunnel and its round lift, drawn from the baked cities.json. Building and
## parked-car footprints are already wall in the tile grid, so collision,
## sight and shots need nothing from here. Presentation only.
##
## Everything is merged into one mesh per 256 m cell (buildings) plus one per
## cell for street props, built nearest-first a few cells per frame.

const CELL := 256.0
const PROP_RANGE := 640.0
const BUILD_BUDGET_USEC := 4000

enum {K_TOWER, K_BLOCK, K_HOUSE, K_WAREHOUSE, K_FACTORY, K_RUIN, K_GLASS, K_SHOP, K_TANK, K_CONTAINER, K_DOME, K_PILLAR, K_CAR}
enum {P_LAMP, P_TREE, P_BENCH, P_SIGN, P_ANTENNA, P_CRANE, P_STALL, P_HOLO, P_BUSH, P_BARRIER, P_LIGHTHOUSE, P_ROCKS, P_GATE}

const DOOR_GLOW := Color("#ff9a3c")
const LAMP_GLOW := Color("#bff4ff")
const NEON := [Color("#ff4fb8"), Color("#3fe6ff"), Color("#ffd23f"), Color("#a46bff"), Color("#5dff9b")]
const LEAVES := [Color("#2f6b45"), Color("#3c7a4a"), Color("#2b5c4f"), Color("#4d7d3a")]
const CONCRETE := Color("#6c6f7c")
const METAL := Color("#3a3d4a")

var elevator := {}
var _material := ShaderMaterial.new()
var _cells := {}
var _queue: Array[Vector2i] = []
var _focus := Vector2.ZERO
var _sample: Callable
var _cabin: Node3D

func setup(data: Dictionary, sample: Callable, focus: Vector2) -> void:
	_sample = sample
	_material.shader = preload("res://presentation/flat_world_city.gdshader")
	for row in data.get("buildings", []):
		_cell_at(Vector2(float(row[0]) + float(row[2]) * 0.5, float(row[1]) + float(row[3]) * 0.5)).buildings.append(row)
	for row in data.get("props", []):
		_cell_at(Vector2(float(row[1]), float(row[2]))).props.append(row)
	_build_decks(data.get("decks", []))
	elevator = data.get("elevator", {})
	if not elevator.is_empty():
		_build_lift(data.get("tunnel", {}))
	_focus = focus
	for key in _cells:
		_queue.append(key)
	_sort_queue()
	# Cells near the opening view are built at once.
	while not _queue.is_empty() and _distance(_queue[0]) < 900.0:
		_build_cell(_queue.pop_front())

func update_focus(point: Vector3) -> void:
	var focus := Vector2(point.x, point.z)
	if focus.distance_to(_focus) < CELL * 0.5:
		return
	_focus = focus
	_sort_queue()

func pending_cells() -> int:
	return _queue.size()

func _process(_delta: float) -> void:
	var started := Time.get_ticks_usec()
	while not _queue.is_empty() and Time.get_ticks_usec() - started < BUILD_BUDGET_USEC:
		_build_cell(_queue.pop_front())

## Ride height of the round lift's cabin above the chamber floor (metres).
func set_cabin_height(height: float) -> void:
	if _cabin != null:
		_cabin.position.y = height

func _cell_at(point: Vector2) -> Dictionary:
	var key := Vector2i(floori(point.x / CELL), floori(point.y / CELL))
	if not _cells.has(key):
		_cells[key] = {"buildings": [], "props": []}
	return _cells[key]

func _distance(key: Vector2i) -> float:
	return (Vector2(key) * CELL + Vector2.ONE * CELL * 0.5).distance_to(_focus)

func _sort_queue() -> void:
	_queue.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return _distance(a) < _distance(b))

func _build_cell(key: Vector2i) -> void:
	var cell: Dictionary = _cells[key]
	var origin := Vector3((key.x + 0.5) * CELL, 0.0, (key.y + 0.5) * CELL)
	if not cell.buildings.is_empty():
		var geo := Geo.new()
		for row in cell.buildings:
			_building(geo, row, origin)
		var node := geo.instance(_material, "Buildings_%d_%d" % [key.x, key.y])
		node.position = origin
		add_child(node)
	if not cell.props.is_empty():
		var geo := Geo.new()
		for row in cell.props:
			_prop(geo, row, origin)
		var node := geo.instance(_material, "Props_%d_%d" % [key.x, key.y])
		node.position = origin
		node.visibility_range_end = PROP_RANGE
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)

# ---- buildings

static func _colour(value: int) -> Color:
	return Color.hex((value << 8) | 0xFF)

func _building(geo: Geo, row: Array, origin: Vector3) -> void:
	var w := float(row[2])
	var d := float(row[3])
	var h := float(row[4])
	var base := Vector3(float(row[0]) + w * 0.5, float(row[5]), float(row[1]) + d * 0.5) - origin
	var kind := int(row[6])
	var col := _colour(int(row[7]))
	var windows := float(int(row[8]) + 1) + clampf(float(row[9]), 0.0, 0.95)
	var seed := int(row[10])
	var door := int(row[11])
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var u0 := float(seed % 97) * 2.6
	match kind:
		K_TOWER:
			geo.box(base, Vector3(w, h, d), 0.0, col, 0.0, windows, u0)
			var top := base + Vector3(0, h, 0)
			var tw := w * rng.randf_range(0.45, 0.75)
			var td := d * rng.randf_range(0.45, 0.75)
			for k in rng.randi_range(1, 3):
				var th := rng.randf_range(1.6, 4.5)
				geo.box(top + Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)), Vector3(tw, th, td), 0.0, col.darkened(0.12 + 0.08 * k))
				top.y += th
				tw *= 0.7
				td *= 0.7
			geo.box(base + Vector3(0, h, 0), Vector3(w + 0.3, 0.5, d + 0.3), 0.0, col.lightened(0.15))
			_door(geo, base, w, d, door, DOOR_GLOW)
		K_BLOCK:
			geo.box(base, Vector3(w, h, d), 0.0, col, 0.0, windows, u0)
			_parapet(geo, base + Vector3(0, h, 0), w, d, col.darkened(0.2))
			geo.box(base + Vector3(rng.randf_range(-w, w) * 0.2, h, rng.randf_range(-d, d) * 0.2), Vector3(2.2, 1.4, 1.6), 0.0, METAL)
			_door(geo, base, w, d, door, DOOR_GLOW)
		K_HOUSE:
			var wall := maxf(3.0, h * 0.62)
			geo.box(base, Vector3(w, wall, d), 0.0, col, 0.0, windows, u0, 2.4)
			var roof := Color("#a4553b") if seed % 3 else Color("#55606e")
			geo.prism(base + Vector3(0, wall, 0), Vector3(w + 0.8, h - wall + 0.6, d + 0.8), w < d, roof)
			geo.box(base + Vector3(w * 0.25, wall, d * 0.2), Vector3(0.8, h - wall + 1.6, 0.8), 0.0, roof.darkened(0.3))
			_door(geo, base, w, d, door, Color("#ffbf6b"))
		K_WAREHOUSE:
			geo.box(base, Vector3(w, h, d), 0.0, col, 0.0, windows, u0, 0.0)
			var along_x := w >= d
			var ribs := int((w if along_x else d) / 3.0)
			for k in ribs:
				var t := -0.5 + (k + 0.5) / ribs
				var offset := Vector3(t * w, h, 0) if along_x else Vector3(0, h, t * d)
				geo.box(base + offset, Vector3(0.5, 0.7, d + 0.4) if along_x else Vector3(w + 0.4, 0.7, 0.5), 0.0, col.darkened(0.25))
			_door(geo, base, w, d, door, Color("#ffcf6b"), 6.0, 4.5)
		K_FACTORY:
			geo.box(base, Vector3(w, h, d), 0.0, col, 0.0, windows, u0)
			var teeth := maxi(2, int(w / 7.0))
			for k in teeth:
				var t := -0.5 + (k + 0.5) / teeth
				geo.prism(base + Vector3(t * w, h, 0), Vector3(w / teeth, 3.2, d), false, col.darkened(0.15))
			var stack := base + Vector3(w * 0.38, 0, -d * 0.3)
			geo.cylinder(stack, 1.3, h * 2.1, 8, Color("#8a5a48"))
			geo.cylinder(stack + Vector3(0, h * 2.1 - 1.0, 0), 1.45, 0.6, 8, Color("#ff3b30"), 3.0)
			_door(geo, base, w, d, door, Color("#ffcf6b"), 6.0, 4.5)
		K_RUIN:
			geo.box(base, Vector3(w, h, d), 0.0, col, 0.0, windows, u0)
			for k in rng.randi_range(3, 6):
				var cw := rng.randf_range(1.2, w * 0.45)
				var cd := rng.randf_range(1.2, d * 0.45)
				var corner := Vector3(rng.randf_range(-0.5, 0.5) * (w - cw), h, rng.randf_range(-0.5, 0.5) * (d - cd))
				geo.box(base + corner, Vector3(cw, rng.randf_range(0.8, 5.0), cd), rng.randf_range(-0.1, 0.1), col.darkened(rng.randf_range(0.0, 0.25)))
			for k in 4:
				geo.box(base + Vector3(rng.randf_range(-0.7, 0.7) * w, 0, rng.randf_range(-0.7, 0.7) * d), Vector3(rng.randf_range(1, 2.6), rng.randf_range(0.4, 1.2), rng.randf_range(1, 2.6)), rng.randf() * TAU, col.darkened(0.3))
		K_GLASS:
			var glass := col.lerp(Color("#1c2a4a"), 0.55)
			geo.box(base, Vector3(w, h, d), 0.0, glass, 0.0, windows, u0)
			var edge: Color = NEON[seed % NEON.size()]
			for sx in [-0.5, 0.5]:
				for sz in [-0.5, 0.5]:
					geo.box(base + Vector3(sx * w, 0, sz * d), Vector3(0.35, h + 0.6, 0.35), 0.0, edge, 2.4)
			geo.box(base + Vector3(0, h, 0), Vector3(w * 0.7, 2.4, d * 0.7), 0.0, glass.darkened(0.2))
			_parapet(geo, base + Vector3(0, h + 2.4, 0), w * 0.72, d * 0.72, edge, 1.6)
			_door(geo, base, w, d, door, edge)
		K_SHOP:
			geo.box(base, Vector3(w, h, d), 0.0, col, 0.0, windows, u0, 2.0)
			_parapet(geo, base + Vector3(0, h, 0), w, d, col.darkened(0.25))
			var neon: Color = NEON[seed % NEON.size()]
			_awning(geo, base, w, d, door, neon, h)
			_door(geo, base, w, d, door, DOOR_GLOW)
		K_TANK:
			var r := minf(w, d) * 0.5
			geo.cylinder(base, r, h, 14, col)
			geo.cylinder(base + Vector3(0, h, 0), r * 0.85, 0.8, 14, col.darkened(0.15))
			for k in 3:
				geo.cylinder(base + Vector3(0, h * (k + 1) / 4.0, 0), r + 0.08, 0.3, 14, col.darkened(0.3))
		K_CONTAINER:
			var levels := maxi(1, int(round(h / 2.6)))
			var tint := col
			for k in levels:
				geo.box(base + Vector3(0, k * 2.6, 0), Vector3(w, 2.5, d), 0.0, tint)
				tint = Color.from_hsv(fmod(tint.h + 0.27, 1.0), tint.s, tint.v)
		K_DOME:
			var r := minf(w, d) * 0.5
			geo.cylinder(base, r, h * 0.45, 14, col, 0.0, windows, u0)
			geo.dome(base + Vector3(0, h * 0.45, 0), r, col.lightened(0.1))
			geo.box(base + Vector3(0, h * 0.45 + r * 0.55, 0), Vector3(0.6, 0.3, r * 1.9), 0.4, Color("#9fe8ff"), 2.5)
		K_PILLAR:
			geo.box(base, Vector3(w, h, d), 0.0, CONCRETE)
			geo.box(base + Vector3(0, h - 0.8, 0), Vector3(w + 1.2, 0.8, d + 1.2), 0.0, CONCRETE.lightened(0.1))
		K_CAR:
			geo.box(base + Vector3(0, 0.25, 0), Vector3(w * 0.95, 0.75, d * 0.85), 0.0, col)
			geo.box(base + Vector3(-w * 0.05, 1.0, 0), Vector3(w * 0.55, 0.55, d * 0.75), 0.0, col.darkened(0.45))
			for sz in [-0.3, 0.3]:
				geo.box(base + Vector3(w * 0.48, 0.55, sz * d), Vector3(0.1, 0.22, 0.4), 0.0, Color("#fff4cc"), 3.0)
				geo.box(base + Vector3(-w * 0.48, 0.55, sz * d), Vector3(0.1, 0.2, 0.4), 0.0, Color("#ff3040"), 2.5)
		_:
			geo.box(base, Vector3(w, h, d), 0.0, col, 0.0, windows, u0)

func _parapet(geo: Geo, top: Vector3, w: float, d: float, col: Color, glow := 0.0) -> void:
	var tall := 0.9 if glow == 0.0 else 0.25
	geo.box(top + Vector3(0, 0, -d * 0.5 + 0.2), Vector3(w, tall, 0.4), 0.0, col, glow)
	geo.box(top + Vector3(0, 0, d * 0.5 - 0.2), Vector3(w, tall, 0.4), 0.0, col, glow)
	geo.box(top + Vector3(-w * 0.5 + 0.2, 0, 0), Vector3(0.4, tall, d), 0.0, col, glow)
	geo.box(top + Vector3(w * 0.5 - 0.2, 0, 0), Vector3(0.4, tall, d), 0.0, col, glow)

## Doors face the street: 0 north (-y), 1 east, 2 south (+y), 3 west.
static func _face(door: int, w: float, d: float) -> Array:
	match door:
		0: return [Vector3(0, 0, -d * 0.5), 0.0]
		1: return [Vector3(w * 0.5, 0, 0), PI * 0.5]
		3: return [Vector3(-w * 0.5, 0, 0), PI * 0.5]
		_: return [Vector3(0, 0, d * 0.5), 0.0]

func _door(geo: Geo, base: Vector3, w: float, d: float, door: int, glow: Color, width := 2.6, height := 2.8) -> void:
	var face: Array = _face(door, w, d)
	var span := w if door % 2 == 0 else d
	geo.box(base + face[0], Vector3(minf(width, span - 1.0), height, 0.25), face[1], glow, 1.3)

func _awning(geo: Geo, base: Vector3, w: float, d: float, door: int, neon: Color, h: float) -> void:
	var face: Array = _face(door, w, d)
	var span := w if door % 2 == 0 else d
	var out: Vector3 = (face[0] as Vector3).normalized() * 1.1
	geo.box(base + face[0] + out + Vector3(0, 3.0, 0), Vector3(span * 0.9, 0.25, 2.2), face[1], neon.darkened(0.35), 0.35)
	geo.box(base + face[0] + out * 0.3 + Vector3(0, minf(h - 1.2, 3.6), 0), Vector3(span * 0.7, 1.1, 0.2), face[1], neon, 2.2)

# ---- props

func _prop(geo: Geo, row: Array, origin: Vector3) -> void:
	var kind := int(row[0])
	var at := Vector3(float(row[1]), float(row[3]), float(row[2])) - origin
	var yaw := float(row[4])
	var s := float(row[5])
	var pick := absi(int(float(row[1]) * 31.0) ^ int(float(row[2]) * 17.0))
	match kind:
		P_LAMP:
			geo.box(at, Vector3(0.2, 6.0, 0.2), 0.0, METAL)
			geo.box(at + Vector3(0, 5.8, 0), Vector3(1.6, 0.14, 0.14), yaw, METAL)
			geo.box(at + Vector3(0, 5.55, 0), Vector3(0.7, 0.22, 0.34), yaw, LAMP_GLOW, 4.0)
		P_TREE:
			var leaf: Color = LEAVES[pick % LEAVES.size()]
			geo.box(at, Vector3(0.45, 2.2, 0.45) * s, yaw, Color("#5b4636"))
			geo.box(at + Vector3(0, 2.0, 0) * s, Vector3(2.8, 2.2, 2.8) * s, yaw, leaf)
			geo.box(at + Vector3(0, 4.1, 0) * s, Vector3(1.8, 1.5, 1.8) * s, yaw + 0.4, leaf.lightened(0.12))
		P_BENCH:
			geo.box(at + Vector3(0, 0.42, 0), Vector3(1.8, 0.1, 0.5), yaw, Color("#8a6a4a"))
			geo.box(at + Vector3(0, 0.0, 0), Vector3(1.5, 0.42, 0.12), yaw, METAL)
		P_SIGN:
			var neon: Color = NEON[pick % NEON.size()]
			geo.box(at, Vector3(0.3, 2.6, 0.3), yaw, METAL)
			geo.box(at + Vector3(0, 2.6, 0), Vector3(6.0 * s, 2.8 * s, 0.3), yaw, neon, 2.4)
			geo.box(at + Vector3(0, 2.45, 0), Vector3(6.4 * s, 0.2, 0.4), yaw, METAL)
		P_ANTENNA:
			geo.box(at, Vector3(0.3, 12.0 * s, 0.3), 0.0, Color("#9aa0ad"))
			geo.box(at + Vector3(0, 7.0 * s, 0), Vector3(2.4, 0.15, 0.15), yaw, Color("#9aa0ad"))
			geo.box(at + Vector3(0, 12.0 * s, 0), Vector3(0.5, 0.5, 0.5), 0.0, Color("#ff2b2b"), 6.0)
		P_CRANE:
			var yellow := Color("#e0a422")
			geo.box(at, Vector3(1.8, 30.0, 1.8), 0.0, yellow)
			var jib := Vector3(cos(yaw), 0, -sin(yaw))
			geo.box(at + Vector3(0, 30.0, 0) + jib * 9.0, Vector3(32.0, 1.3, 1.3), yaw, yellow)
			geo.box(at + Vector3(0, 28.6, 0) - jib * 6.0, Vector3(3.5, 2.6, 2.6), yaw, CONCRETE)
			geo.box(at + Vector3(0, 28.0, 0), Vector3(2.2, 2.0, 2.2), yaw, Color("#3a5a7a"), 0.4)
			geo.box(at + jib * 20.0 + Vector3(0, 14.0, 0), Vector3(0.12, 16.0, 0.12), 0.0, METAL)
			geo.box(at + Vector3(0, 31.4, 0), Vector3(0.5, 0.5, 0.5), 0.0, Color("#ff2b2b"), 6.0)
		P_STALL:
			var neon: Color = NEON[pick % NEON.size()]
			for sx in [-1.3, 1.3]:
				for sz in [-1.0, 1.0]:
					geo.box(at + Vector3(sx, 0, sz).rotated(Vector3.UP, yaw), Vector3(0.12, 2.5, 0.12), 0.0, METAL)
			geo.box(at + Vector3(0, 2.5, 0), Vector3(3.2, 0.25, 2.6), yaw, neon.darkened(0.3), 0.5)
			geo.box(at, Vector3(2.6, 1.0, 0.8), yaw, Color("#7a5a3e"))
			geo.box(at + Vector3(0, 2.3, 0), Vector3(3.0, 0.08, 0.08), yaw, Color("#ffe08a"), 4.0)
		P_HOLO:
			geo.cylinder(at, 3.2 * s, 0.6, 16, Color("#2a2f45"))
			geo.cylinder(at + Vector3(0, 0.6, 0), 2.6 * s, 0.12, 16, Color("#3fe6ff"), 3.0)
			for k in 3:
				geo.cylinder(at + Vector3(0, (2.5 + k * 2.2) * s, 0), (2.2 - k * 0.5) * s, 0.15, 16, Color("#3fe6ff"), 2.5)
			geo.box(at + Vector3(0, 9.0 * s, 0), Vector3(2.2, 2.2, 2.2) * s, PI * 0.25, Color("#ff4fb8"), 2.8)
		P_BUSH:
			var leaf: Color = LEAVES[pick % LEAVES.size()]
			geo.box(at, Vector3(1.2, 0.8, 1.0) * s, yaw, leaf.darkened(0.1))
			geo.box(at + Vector3(0.4, 0, 0.3) * s, Vector3(0.8, 1.0, 0.8) * s, yaw + 0.7, leaf)
		P_BARRIER:
			geo.box(at, Vector3(2.0, 0.9, 0.6), yaw, Color("#8d8f99"))
			geo.box(at + Vector3(0, 0.6, 0), Vector3(2.02, 0.12, 0.62), yaw, Color("#ff5a3a"), 1.2)
		P_LIGHTHOUSE:
			geo.cylinder(at, 2.6, 22.0, 12, Color("#e8e8ee"))
			for k in 3:
				geo.cylinder(at + Vector3(0, 4.0 + k * 6.0, 0), 2.65, 2.0, 12, Color("#c0392b"))
			geo.cylinder(at + Vector3(0, 22.0, 0), 3.2, 0.5, 12, METAL)
			geo.cylinder(at + Vector3(0, 22.5, 0), 1.6, 2.2, 10, Color("#fff1a8"), 5.0)
			geo.dome(at + Vector3(0, 24.7, 0), 1.8, Color("#c0392b"))
		P_ROCKS:
			for k in 4:
				var angle := float(k) * 1.7 + yaw
				geo.box(at + Vector3(cos(angle), 0, sin(angle)) * 1.2 * s, Vector3(1.4, 0.9, 1.1) * s * (0.6 + 0.15 * k), angle, Color("#6a6670"))
		P_GATE:
			var neon: Color = NEON[0]
			var side := Vector3(cos(yaw), 0, -sin(yaw))
			for sgn in [-1.0, 1.0]:
				geo.box(at + side * 7.0 * sgn, Vector3(1.4, 9.0, 1.4), yaw, Color("#2a2f45"))
				geo.box(at + side * 7.0 * sgn + Vector3(0, 0.5, 0), Vector3(0.3, 8.0, 1.5), yaw, neon, 2.5)
			geo.box(at + Vector3(0, 9.0, 0), Vector3(15.4, 1.4, 1.4), yaw, Color("#2a2f45"))
			geo.box(at + Vector3(0, 8.6, 0), Vector3(14.0, 0.3, 1.5), yaw, Color("#3fe6ff"), 2.5)

# ---- viaducts and the summit lift

func _build_decks(decks: Array) -> void:
	for index in decks.size():
		var deck: Dictionary = decks[index]
		var pts: Array = deck.pts
		if pts.size() < 2:
			continue
		var geo := Geo.new()
		var half := float(deck.get("w", 9.0)) * 0.5
		var glow: Color = Color("#3fe6ff") if str(deck.get("style", "")) == "neon_core" else Color("#ffb347")
		var solid_pillars := str(deck.get("style", "")) == "neon_core"
		for k in pts.size() - 1:
			var a := Vector3(float(pts[k][0]), float(pts[k][2]), float(pts[k][1]))
			var b := Vector3(float(pts[k + 1][0]), float(pts[k + 1][2]), float(pts[k + 1][1]))
			geo.slab(a, b, half, 0.9, Color("#4a4d5c"), Color("#232530"))
			geo.slab(a + Vector3(0, 0.02, 0), b + Vector3(0, 0.02, 0), half * 0.08, 0.0, glow, Color.BLACK, 1.2, 0.0)
			for sgn in [-1.0, 1.0]:
				var side: Vector3 = Vector3(b.z - a.z, 0, a.x - b.x).normalized() * (half - 0.25) * sgn
				geo.slab(a + side + Vector3(0, 0.9, 0), b + side + Vector3(0, 0.9, 0), 0.18, 0.9, CONCRETE, CONCRETE)
				geo.slab(a + side + Vector3(0, 0.95, 0), b + side + Vector3(0, 0.95, 0), 0.08, 0.0, glow, Color.BLACK, 1.6, 0.0)
			if not solid_pillars and k % 2 == 1:
				var ground := maxf(0.0, _sample.call(a.x, a.z))
				if a.y - ground > 2.5:
					geo.box(Vector3(a.x, ground - 1.0, a.z), Vector3(1.8, a.y - ground + 0.2, 1.8), 0.0, CONCRETE.darkened(0.15))
		add_child(geo.instance(_material, "Deck_%d" % index))

func _build_lift(tunnel: Dictionary) -> void:
	var height := float(elevator.get("height", 120.0))
	var chamber := Vector3(float(elevator.bottom[0]), 0.0, float(elevator.bottom[1]))
	var top := Vector3(float(elevator.top[0]), height, float(elevator.top[1]))
	var geo := Geo.new()
	var cyan := Color("#3fe6ff")
	# Tunnel from the portal to the chamber: ribs with light strips, floor guides.
	if not tunnel.is_empty():
		var from := Vector3(float(tunnel.from[0]), 0.0, float(tunnel.from[1]))
		var to := chamber
		var half := float(tunnel.get("half", 4.0))
		var axis := (to - from).normalized()
		var yaw := atan2(axis.x, axis.z)
		var length := from.distance_to(to) - float(tunnel.get("chamber_r", 9.0))
		var side := Vector3(axis.z, 0, -axis.x)
		var k := 0.0
		while k <= length:
			var at := from + axis * k
			for sgn in [-1.0, 1.0]:
				geo.box(at + side * (half + 0.1) * sgn, Vector3(0.7, 6.4, 0.9), yaw, CONCRETE)
			geo.box(at + Vector3(0, 6.4, 0), Vector3(half * 2.0 + 1.6, 0.8, 0.9), yaw, CONCRETE)
			geo.box(at + Vector3(0, 6.25, 0), Vector3(half * 2.0 - 0.6, 0.12, 0.3), yaw, Color("#e8f6ff"), 3.5)
			k += 7.0
		for sgn in [-1.0, 1.0]:
			geo.slab(from + side * (half - 0.4) * sgn + Vector3(0, 0.03, 0), from + axis * length + side * (half - 0.4) * sgn + Vector3(0, 0.03, 0), 0.12, 0.0, cyan, Color.BLACK, 1.8, 0.0)
		# Portal frame with a pink "lift" panel.
		for sgn in [-1.0, 1.0]:
			geo.box(from + side * (half + 1.0) * sgn, Vector3(2.0, 10.0, 2.0), yaw, Color("#2a2f45"))
		geo.box(from + Vector3(0, 10.0, 0), Vector3(half * 2.0 + 4.0, 2.0, 2.0), yaw, Color("#2a2f45"))
		geo.box(from + Vector3(0, 7.6, 0) - axis * 1.05, Vector3(half * 1.6, 1.6, 0.2), yaw, NEON[0], 2.6)
		var roof := Geo.new()
		var mid := from + axis * length * 0.5
		roof.box(mid + Vector3(0, 7.2, 0), Vector3(half * 2.0 + 1.6, 0.3, length), yaw, Color("#3b3e4a"))
		var roof_material := _material.duplicate() as ShaderMaterial
		roof_material.set_shader_parameter("underside_only", true)
		add_child(roof.instance(roof_material, "TunnelRoof"))
	# Shaft frame: posts and light rings from the chamber floor to the summit.
	var ring_r := 6.5
	for k in 10:
		var angle := TAU * k / 10.0
		geo.box(chamber + Vector3(cos(angle), 0, sin(angle)) * ring_r, Vector3(0.45, height + 9.0, 0.45), angle, METAL)
	var level := 0.0
	while level <= height + 8.0:
		geo.ring(chamber + Vector3(0, level, 0), ring_r, 0.25, 24, cyan, 2.2)
		level += 10.0
	geo.cylinder(chamber, 3.4, 0.12, 20, cyan, 1.4)
	geo.cylinder(chamber + Vector3(0, height + 9.0, 0), ring_r + 0.6, 0.5, 20, METAL)
	# Upper landing: a platform round the shaft and a gangway to the summit.
	geo.ring(chamber + Vector3(0, height - 0.3, 0), 4.2, 0.3, 20, CONCRETE, 0.0)
	var gang := Vector3(top.x, height, top.z)
	geo.slab(chamber + Vector3(0, height, 0), gang, 2.0, 0.5, Color("#4a4d5c"), Color("#232530"))
	var axis2 := (gang - chamber).normalized()
	var side2 := Vector3(axis2.z, 0, -axis2.x)
	for sgn in [-1.0, 1.0]:
		geo.slab(chamber + side2 * 1.9 * sgn + Vector3(0, height + 1.0, 0), gang + side2 * 1.9 * sgn + Vector3(0, 1.0, 0), 0.08, 0.1, cyan, cyan, 2.0, 2.0)
	geo.box(gang + Vector3(0, 0, 0), Vector3(5.0, 0.12, 5.0), 0.0, cyan, 1.0)
	add_child(geo.instance(_material, "SummitLift"))
	# The cabin: an open cage so the rider stays visible from a follow camera.
	var cabin := Geo.new()
	cabin.cylinder(Vector3.ZERO, 3.0, 0.3, 20, Color("#2a2f45"))
	cabin.ring(Vector3(0, 0.3, 0), 3.0, 0.1, 24, cyan, 2.5)
	cabin.ring(Vector3(0, 1.1, 0), 3.0, 0.12, 24, Color("#9fd8ff"), 1.0)
	for k in 6:
		var angle := TAU * k / 6.0
		cabin.box(Vector3(cos(angle), 0, sin(angle)) * 2.9, Vector3(0.18, 3.4, 0.18), angle, cyan, 1.6)
	cabin.ring(Vector3(0, 3.4, 0), 3.2, 0.5, 24, Color("#2a2f45"), 0.0)
	cabin.ring(Vector3(0, 3.35, 0), 3.15, 0.12, 24, Color("#ff4fb8"), 3.0)
	_cabin = cabin.instance(_material, "LiftCabin")
	_cabin.position = chamber
	add_child(_cabin)

## Merged geometry: boxes, cylinders, roofs and slabs in one surface.
class Geo:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var idx := PackedInt32Array()

	func instance(material: Material, label: String) -> MeshInstance3D:
		var node := MeshInstance3D.new()
		node.name = label
		if v.is_empty():
			return node
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = v
		arrays[Mesh.ARRAY_NORMAL] = n
		arrays[Mesh.ARRAY_COLOR] = c
		arrays[Mesh.ARRAY_TEX_UV] = uv
		arrays[Mesh.ARRAY_TEX_UV2] = uv2
		arrays[Mesh.ARRAY_INDEX] = idx
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		node.mesh = mesh
		node.material_override = material
		return node

	func quad(p: Array, normal: Vector3, col: Color, glow: float, windows: float, uvs: Array) -> void:
		var start := v.size()
		for k in 4:
			v.append(p[k])
			n.append(normal)
			c.append(col)
			uv.append(uvs[k])
			uv2.append(Vector2(glow, windows))
		idx.append_array([start, start + 1, start + 2, start, start + 2, start + 3])

	## Box standing on `base` (bottom centre), rotated by `yaw` about +Y.
	## Side faces carry facade metres for windows; `v0` lifts the first floor line.
	func box(base: Vector3, size: Vector3, yaw: float, col: Color, glow := 0.0, windows := 0.0, u0 := 0.0, v0 := 0.0) -> void:
		var right := Vector3(cos(yaw), 0, -sin(yaw)) * size.x * 0.5
		var fwd := Vector3(sin(yaw), 0, cos(yaw)) * size.z * 0.5
		var up := Vector3(0, size.y, 0)
		var corners := [base - right - fwd, base + right - fwd, base + right + fwd, base - right + fwd]
		var lengths := [size.x, size.z, size.x, size.z]
		var u := u0
		for k in 4:
			var a: Vector3 = corners[k]
			var b: Vector3 = corners[(k + 1) % 4]
			var normal := Vector3.UP.cross(b - a).normalized()
			var span: float = lengths[k]
			quad([a, b, b + up, a + up], normal, col, glow, windows,
				[Vector2(u, v0), Vector2(u + span, v0), Vector2(u + span, v0 + size.y), Vector2(u, v0 + size.y)])
			u += span
		quad([corners[0] + up, corners[3] + up, corners[2] + up, corners[1] + up], Vector3.UP, col.lightened(0.06), glow, 0.0,
			[Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])

	func cylinder(base: Vector3, radius: float, height: float, segments: int, col: Color, glow := 0.0, windows := 0.0, u0 := 0.0) -> void:
		var up := Vector3(0, height, 0)
		var step := TAU / segments
		var arc := radius * step
		var centre := v.size()
		for k in segments:
			var a := base + Vector3(cos(k * step), 0, sin(k * step)) * radius
			var b := base + Vector3(cos((k + 1) * step), 0, sin((k + 1) * step)) * radius
			var normal := Vector3(cos((k + 0.5) * step), 0, sin((k + 0.5) * step))
			var u := u0 + k * arc
			quad([a, b, b + up, a + up], normal, col, glow, windows,
				[Vector2(u, 0), Vector2(u + arc, 0), Vector2(u + arc, height), Vector2(u, height)])
		centre = v.size()
		v.append(base + up)
		n.append(Vector3.UP)
		c.append(col.lightened(0.06))
		uv.append(Vector2.ZERO)
		uv2.append(Vector2(glow, 0.0))
		for k in segments:
			v.append(base + up + Vector3(cos(k * step), 0, sin(k * step)) * radius)
			n.append(Vector3.UP)
			c.append(col.lightened(0.06))
			uv.append(Vector2.ZERO)
			uv2.append(Vector2(glow, 0.0))
		for k in segments:
			idx.append_array([centre, centre + 1 + k, centre + 1 + (k + 1) % segments])

	## Thin open band (a light ring or railing hoop) of `height` at `base`.
	func ring(base: Vector3, radius: float, height: float, segments: int, col: Color, glow: float) -> void:
		var up := Vector3(0, height, 0)
		var step := TAU / segments
		for k in segments:
			var a := base + Vector3(cos(k * step), 0, sin(k * step)) * radius
			var b := base + Vector3(cos((k + 1) * step), 0, sin((k + 1) * step)) * radius
			var normal := Vector3(cos((k + 0.5) * step), 0, sin((k + 0.5) * step))
			quad([a, b, b + up, a + up], normal, col, glow, 0.0, [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])

	## Gabled roof on `base`; the ridge runs along x unless `ridge_z`.
	func prism(base: Vector3, size: Vector3, ridge_z: bool, col: Color) -> void:
		var hx := size.x * 0.5
		var hz := size.z * 0.5
		var top := base + Vector3(0, size.y, 0)
		var zero := [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
		if not ridge_z:
			var r0 := top + Vector3(-hx, 0, 0)
			var r1 := top + Vector3(hx, 0, 0)
			quad([base + Vector3(-hx, 0, -hz), base + Vector3(hx, 0, -hz), r1, r0], Vector3(0, hz, -size.y).normalized(), col, 0.0, 0.0, zero)
			quad([base + Vector3(hx, 0, hz), base + Vector3(-hx, 0, hz), r0, r1], Vector3(0, hz, size.y).normalized(), col, 0.0, 0.0, zero)
			_tri(base + Vector3(-hx, 0, -hz), r0, base + Vector3(-hx, 0, hz), Vector3.LEFT, col.darkened(0.15))
			_tri(base + Vector3(hx, 0, hz), r1, base + Vector3(hx, 0, -hz), Vector3.RIGHT, col.darkened(0.15))
		else:
			var r0 := top + Vector3(0, 0, -hz)
			var r1 := top + Vector3(0, 0, hz)
			quad([base + Vector3(-hx, 0, hz), base + Vector3(-hx, 0, -hz), r0, r1], Vector3(-size.y, hx, 0).normalized(), col, 0.0, 0.0, zero)
			quad([base + Vector3(hx, 0, -hz), base + Vector3(hx, 0, hz), r1, r0], Vector3(size.y, hx, 0).normalized(), col, 0.0, 0.0, zero)
			_tri(base + Vector3(hx, 0, -hz), r0, base + Vector3(-hx, 0, -hz), Vector3.FORWARD, col.darkened(0.15))
			_tri(base + Vector3(-hx, 0, hz), r1, base + Vector3(hx, 0, hz), Vector3.BACK, col.darkened(0.15))

	func _tri(a: Vector3, b: Vector3, d: Vector3, normal: Vector3, col: Color) -> void:
		var start := v.size()
		for p in [a, b, d]:
			v.append(p)
			n.append(normal)
			c.append(col)
			uv.append(Vector2.ZERO)
			uv2.append(Vector2.ZERO)
		idx.append_array([start, start + 1, start + 2])

	func dome(base: Vector3, radius: float, col: Color) -> void:
		var rings := 4
		var segments := 14
		for r in rings:
			var a0 := PI * 0.5 * r / rings
			var a1 := PI * 0.5 * (r + 1) / rings
			for k in segments:
				var t0 := TAU * k / segments
				var t1 := TAU * (k + 1) / segments
				var p := [
					base + Vector3(cos(t0) * cos(a0), sin(a0), sin(t0) * cos(a0)) * radius,
					base + Vector3(cos(t1) * cos(a0), sin(a0), sin(t1) * cos(a0)) * radius,
					base + Vector3(cos(t1) * cos(a1), sin(a1), sin(t1) * cos(a1)) * radius,
					base + Vector3(cos(t0) * cos(a1), sin(a1), sin(t0) * cos(a1)) * radius,
				]
				var mid: Vector3 = ((p[0] + p[2]) * 0.5 - base).normalized()
				quad(p, mid, col, 0.0, 0.0, [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])

	## A sloped slab from `a` to `b` (top surface at their heights), half width
	## `half`, `thick` deep below. Thickness 0 draws only the top strip.
	func slab(a: Vector3, b: Vector3, half: float, thick: float, top_col: Color, side_col: Color, glow := 0.0, side_glow := 0.0) -> void:
		var along := Vector3(b.x - a.x, 0, b.z - a.z)
		if along.length() < 0.01:
			return
		var side := Vector3(along.z, 0, -along.x).normalized() * half
		var zero := [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
		quad([a - side, b - side, b + side, a + side], Vector3.UP, top_col, glow, 0.0, zero)
		if thick <= 0.0:
			return
		var down := Vector3(0, -thick, 0)
		quad([a + side + down, b + side + down, b - side + down, a - side + down], Vector3.DOWN, side_col, side_glow, 0.0, zero)
		quad([a + side, b + side, b + side + down, a + side + down], side.normalized(), side_col, side_glow, 0.0, zero)
		quad([b - side, a - side, a - side + down, b - side + down], -side.normalized(), side_col, side_glow, 0.0, zero)
