extends SceneTree

## Ground marks contract:
## - the generated atlas has every decal kind drawn, with a clear border so
##   nearest sampling never bleeds between cells;
## - placement is deterministic (same map -> same marks on every client);
## - streets get centre-line dashes on the lane seam, never in junctions;
## - marks only sit on ground tiles, never on water or wall tiles;
## - marks cast no shadows.

const Terrain = preload("res://presentation/arena_terrain.gd")
const Decals = preload("res://presentation/ground_decals.gd")

func _initialize() -> void:
	call_deferred("run")

func _fail(message: String) -> void:
	push_error(message)
	quit(1)

func _map(width: int, height: int) -> String:
	var tiles := ""
	for z in height:
		for x in width:
			var code := "0"
			if x == 3 and z > 2 and z < 12:
				code = "1"
			elif x >= 11 and x <= 13 and z >= 2 and z <= 5:
				code = "2"
			tiles += code
	return tiles

func _marks(terrain: Node) -> Array:
	var found: Array = []
	for child in terrain.get_children():
		if child is MultiMeshInstance3D and str(child.name).ends_with("Marks"):
			found.append(child)
	return found

func run() -> void:
	var image := Decals.build_image()
	if image.get_size() != Vector2i(Decals.CELL * Decals.CELLS, Decals.CELL * Decals.CELLS):
		return _fail("Decal atlas has the wrong size: %s" % image.get_size())
	for kind in Decals.Kind.size():
		var origin := Decals.cell_of(kind) * Decals.CELL
		var drawn := 0
		for y in Decals.CELL:
			for x in Decals.CELL:
				var alpha := image.get_pixel(origin.x + x, origin.y + y).a
				var edge := x == 0 or y == 0 or x == Decals.CELL - 1 or y == Decals.CELL - 1
				if edge and alpha > 0.0:
					return _fail("Decal kind %d bleeds into its cell border" % kind)
				if alpha > 0.0:
					drawn += 1
		if drawn < 8:
			return _fail("Decal kind %d is empty (%d pixels)" % [kind, drawn])
	var width := 32
	var height := 32
	var tiles := _map(width, height)
	var first := Terrain.new()
	root.add_child(first)
	first.build(width, height, tiles)
	var second := Terrain.new()
	root.add_child(second)
	second.build(width, height, tiles)
	var batches := _marks(first)
	if batches.is_empty():
		return _fail("Terrain built no ground marks")
	for batch: MultiMeshInstance3D in batches:
		if batch.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			return _fail("Ground marks must not cast shadows")
	var log: Array = first.mark_log
	var dashes := 0
	for entry in log:
		var kind: int = entry[0]
		var at: Vector3 = entry[1]
		var is_dash := kind == Decals.Kind.LANE_DASH
		# Dashes sit on the lane seam (a tile edge); everything else on a tile.
		var tile := Vector2i(floori(at.x - (0.25 if is_dash else 0.0)), floori(at.z - (0.25 if is_dash else 0.0)))
		var code := tiles[tile.y * width + tile.x]
		if code != "0":
			return _fail("Ground mark %d on a non-ground tile %s (code %s)" % [kind, tile, code])
		if is_dash:
			dashes += 1
			var vertical: bool = tile.x % 16 in [7, 8]
			var horizontal: bool = tile.y % 16 in [7, 8]
			if vertical and horizontal:
				return _fail("Lane dash inside a junction at %s" % tile)
	if dashes == 0:
		return _fail("Streets got no centre-line dashes")
	if log != second.mark_log:
		return _fail("Ground marks are not deterministic: %d vs %d" % [log.size(), second.mark_log.size()])
	var kinds := {}
	for entry in log:
		kinds[entry[0]] = true
	if kinds.size() < 6:
		return _fail("Too few mark kinds placed on the test map: %s" % kinds.keys())
	print("GROUND_MARKS_OK marks=%d dashes=%d kinds=%d" % [log.size(), dashes, kinds.size()])
	quit(0)
