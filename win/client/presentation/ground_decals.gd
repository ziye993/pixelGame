extends RefCounted
## Pixel-art ground decal atlas, generated once from fixed seeds so every
## client draws identical marks with no imported art. 4 x 4 cells of 32 px,
## one cell per metre of ground: chunky "voxel pixel" marks that match the
## block world instead of photographic decals.

const CELL := 32
const CELLS := 4

enum Kind { CRACK_A, CRACK_B, CRACK_C, PUDDLE_A, PUDDLE_B, LANE_DASH, DRAIN, DEBRIS_A, DEBRIS_B, SCORCH, PETALS, MOSS }

## Kinds whose bright pixels glow faintly (neon reflected in standing water).
const GLOSSY := [Kind.PUDDLE_A, Kind.PUDDLE_B]

static var _atlas: ImageTexture

static func atlas() -> ImageTexture:
	if _atlas == null:
		_atlas = ImageTexture.create_from_image(build_image())
	return _atlas

static func cell_of(kind: int) -> Vector2i:
	return Vector2i(kind % CELLS, kind / CELLS)

static func build_image() -> Image:
	var image := Image.create(CELL * CELLS, CELL * CELLS, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	for kind in Kind.size():
		var rng := RandomNumberGenerator.new()
		rng.seed = 7919 * (kind + 3)
		var origin := cell_of(kind) * CELL
		match kind:
			Kind.CRACK_A, Kind.CRACK_B, Kind.CRACK_C:
				_crack(image, origin, rng, 2 + kind)
			Kind.PUDDLE_A, Kind.PUDDLE_B:
				_puddle(image, origin, rng)
			Kind.LANE_DASH:
				_lane_dash(image, origin, rng)
			Kind.DRAIN:
				_drain(image, origin)
			Kind.DEBRIS_A, Kind.DEBRIS_B:
				_debris(image, origin, rng)
			Kind.SCORCH:
				_scorch(image, origin, rng)
			Kind.PETALS:
				_petals(image, origin, rng)
			Kind.MOSS:
				_moss(image, origin, rng)
	return image

static func _put(image: Image, origin: Vector2i, p: Vector2i, color: Color) -> void:
	# Keep a one-pixel clear border so nearest sampling never bleeds cells.
	if p.x < 1 or p.y < 1 or p.x >= CELL - 1 or p.y >= CELL - 1:
		return
	var at := origin + p
	var under := image.get_pixelv(at)
	if under.a > color.a:
		return
	image.set_pixelv(at, color)

const DIRS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1), Vector2i(-1, 1), Vector2i(-1, 0), Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1)]

static func _crack(image: Image, origin: Vector2i, rng: RandomNumberGenerator, branches: int) -> void:
	var ink := Color("#121822", 0.85)
	var chip := Color("#6c7a8c", 0.35)
	for branch in branches:
		var p := Vector2i(rng.randi_range(9, 22), rng.randi_range(9, 22))
		var heading := rng.randi_range(0, 7)
		for step in rng.randi_range(9, 15):
			_put(image, origin, p, ink)
			_put(image, origin, p + Vector2i(1, -1), chip)
			if rng.randf() < 0.35:
				heading = (heading + (1 if rng.randf() < 0.5 else 7)) % 8
			p += DIRS[heading]

static func _puddle(image: Image, origin: Vector2i, rng: RandomNumberGenerator) -> void:
	var blobs: Array = []
	for i in rng.randi_range(3, 4):
		blobs.append([Vector2(rng.randf_range(11, 21), rng.randf_range(11, 21)), rng.randf_range(4.5, 8.5)])
	var water := Color("#284a6a", 0.5)
	var rim := Color("#18293c", 0.38)
	for y in CELL:
		for x in CELL:
			var inside := false
			var near := false
			for blob in blobs:
				var d := Vector2(x, y).distance_to(blob[0])
				inside = inside or d < float(blob[1])
				near = near or d < float(blob[1]) + 1.2
			if inside:
				_put(image, origin, Vector2i(x, y), water)
			elif near:
				_put(image, origin, Vector2i(x, y), rim)
	# Neon reflections: short horizontal streaks inside the water.
	for streak in 4:
		var tint := Color("#5ee6ff", 0.9) if streak % 2 == 0 else Color("#ff6bd6", 0.85)
		var start := Vector2i(rng.randi_range(9, 19), rng.randi_range(11, 21))
		for dx in rng.randi_range(2, 4):
			var p := start + Vector2i(dx, 0)
			if image.get_pixelv(origin + p).a > 0.45:
				image.set_pixelv(origin + p, tint)

static func _lane_dash(image: Image, origin: Vector2i, rng: RandomNumberGenerator) -> void:
	var paint := Color("#ffc24a", 0.72)
	for y in range(13, 19):
		for x in range(3, 29):
			var wear := rng.randf()
			if wear < 0.14:
				continue
			_put(image, origin, Vector2i(x, y), paint if wear > 0.3 else Color(paint, 0.4))

static func _drain(image: Image, origin: Vector2i) -> void:
	var rim := Color("#4a5466", 0.95)
	var plate := Color("#232a36", 0.95)
	var slot := Color("#0b0f16", 0.95)
	var center := Vector2(15.5, 15.5)
	for y in CELL:
		for x in CELL:
			var d := Vector2(x, y).distance_to(center)
			if d < 9.0:
				_put(image, origin, Vector2i(x, y), slot if (x % 3 == 0 and absf(y - 15.5) < 6.0) else plate)
			elif d < 10.6:
				_put(image, origin, Vector2i(x, y), rim)

static func _debris(image: Image, origin: Vector2i, rng: RandomNumberGenerator) -> void:
	var stones := [Color("#6b6470"), Color("#4e4852"), Color("#7d6a5a"), Color("#8a8f9c")]
	for i in rng.randi_range(10, 15):
		var p := Vector2i(rng.randi_range(4, 27), rng.randi_range(4, 27))
		var color: Color = stones[rng.randi_range(0, stones.size() - 1)]
		_put(image, origin, p, color)
		if rng.randf() < 0.55:
			_put(image, origin, p + Vector2i(1, 0), color.darkened(0.15))
		if rng.randf() < 0.3:
			_put(image, origin, p + Vector2i(0, 1), color.darkened(0.3))

static func _scorch(image: Image, origin: Vector2i, rng: RandomNumberGenerator) -> void:
	var center := Vector2(15.5 + rng.randf_range(-1, 1), 15.5 + rng.randf_range(-1, 1))
	for y in CELL:
		for x in CELL:
			var d := Vector2(x, y).distance_to(center) + rng.randf_range(-1.2, 1.2)
			# Four stepped rings, so the burn stays pixel-crisp.
			var level := 3 - clampi(int(d / 3.4), 0, 4)
			if level >= 0:
				_put(image, origin, Vector2i(x, y), Color("#120d10", 0.18 + level * 0.17))

static func _petals(image: Image, origin: Vector2i, rng: RandomNumberGenerator) -> void:
	var tints := [Color("#ff8ccf"), Color("#f06aa8"), Color("#ffd1ea")]
	for i in rng.randi_range(11, 16):
		var p := Vector2i(rng.randi_range(4, 27), rng.randi_range(4, 27))
		var tint: Color = tints[rng.randi_range(0, tints.size() - 1)]
		_put(image, origin, p, tint)
		if rng.randf() < 0.5:
			_put(image, origin, p + Vector2i(1, 0), tint.darkened(0.12))

static func _moss(image: Image, origin: Vector2i, rng: RandomNumberGenerator) -> void:
	var center := Vector2(15.5, 15.5)
	var greens := [Color("#3f6e4c", 0.62), Color("#4f8a5a", 0.62), Color("#355e43", 0.55)]
	for y in CELL:
		for x in CELL:
			var d := Vector2(x, y).distance_to(center) + rng.randf_range(-2.5, 2.5)
			# Solid core, ragged edge: a few missing pixels, never a regular grid.
			if d < 7.5 or (d < 10.0 and rng.randf() < 0.45):
				_put(image, origin, Vector2i(x, y), greens[rng.randi_range(0, greens.size() - 1)])
