extends SceneTree

## Flat 10 km world check (docs/37-FLAT-WORLD-10KM-MAP.md).
##   PIXELGAME_CHECK=res://tests/check_flat_world.gd godot --headless --path . --script res://tests/run_check.gd
## - the baked files match their manifest hashes
## - the tile grid answers like the classic terrain String (48/49/50)
## - spawn is walkable ground, the border is water, every resource type is near spawn
## - local collision refuses water and relief and walks over a bridge deck
## - the terrain renderer builds its first rings and draws walkable ground at
##   the baked ground height, which ClientConfig serves to gameplay
## - the land rolls: walkable ground is mostly not flat, flat at the arena

const FlatTerrain := preload("res://presentation/flat_world_terrain.gd")
const Collision := preload("res://prediction/local_collision.gd")

var failures: Array[String] = []

func _initialize() -> void:
	var started := Time.get_ticks_msec()
	var problem := []
	var world := BakedWorldTiles.open("world_flat10k", "", problem)
	if world == null:
		failures.append("open: %s" % [problem])
		_finish()
		return
	var load_ms := Time.get_ticks_msec() - started
	_hashes(world)
	_grid(world)
	_collision(world)
	_renderer(world)
	print("FLAT_WORLD load_ms=", load_ms)
	_finish(world)

func _finish(world: BakedWorldTiles = null) -> void:
	if failures.is_empty():
		print("FLAT_WORLD_OK world=", world.world_hash.substr(0, 16))
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)

func _hashes(world: BakedWorldTiles) -> void:
	var files: Dictionary = world.manifest.get("files", {})
	for name in ["tiles.png", "heights.bin", "ground.bin", "decor.bin", "forest.bin", "surface.png", "roads.png", "cities.json"]:
		var want := str((files.get(name, {}) as Dictionary).get("sha256", ""))
		var got := FileAccess.get_sha256(world.dir + "/" + name)
		if want != got:
			failures.append("%s hash %s != manifest %s" % [name, got.substr(0, 12), want.substr(0, 12)])

func _grid(world: BakedWorldTiles) -> void:
	if world.length() != 10_000 * 10_000:
		failures.append("length %d" % world.length())
	var spawn: Array = world.manifest.spawn
	var sx := int(spawn[0])
	var sy := int(spawn[1])
	if world.unicode_at(sy * world.width + sx) != 48:
		failures.append("spawn is not ground")
	for edge in [Vector2i(0, 0), Vector2i(9999, 0), Vector2i(0, 9999), Vector2i(5000, 9999), Vector2i(9999, 5000)]:
		if world.unicode_at(edge.y * world.width + edge.x) != 50:
			failures.append("border %s is not water" % edge)
	var near := {}
	for y in range(sy - 25, sy + 26):
		for x in range(sx - 25, sx + 26):
			var code := world.code(x, y)
			if code >= 3:
				near[code] = true
	for code in [3, 4, 5, 6, 7]:
		if not near.has(code):
			failures.append("resource code %d not within 25 m of spawn" % code)

func _collision(world: BakedWorldTiles) -> void:
	# Walk east from the spawn: never onto a wall or water tile.
	var spawn: Array = world.manifest.spawn
	var at := Vector2(float(spawn[0]) + 0.5, float(spawn[1]) + 0.5)
	for _k in 600:
		at = Collision.move(at, Vector2(1, 0.15), 0.1, world, world.width, world.height, [], {}, "me", false, "", [])
		var code := world.unicode_at(floori(at.y) * world.width + floori(at.x))
		if code != 48:
			failures.append("walked onto code %d at %s" % [code, at])
			return
	# A bridge deck is walkable; the water beside it is not.
	var bridges: Array = world.manifest.bridges
	var crossed := 0
	for bridge in bridges:
		var centre := Vector2(float(bridge.x), float(bridge.y))
		var normal := Vector2(float(bridge.dx), float(bridge.dy)).normalized()
		var half := float(bridge.length) * 0.5 + 3.0
		var start := centre - normal * half
		var target := centre + normal * half
		var pos := start
		for _k in 1000 + int(half * 20.0):
			pos = Collision.move(pos, (target - pos).normalized(), 0.05, world, world.width, world.height, [], {}, "me", false, "", [])
			if pos.distance_to(target) < 0.3:
				break
		if pos.distance_to(target) < 1.0:
			crossed += 1
		else:
			print("FLAT_WORLD bridge at %s stopped %.1f m short at %s" % [centre, pos.distance_to(target), pos])
	if crossed < bridges.size() * 9 / 10:
		failures.append("only %d of %d bridges walkable end to end" % [crossed, bridges.size()])
	print("FLAT_WORLD bridges_crossed=", crossed, "/", bridges.size())

func _renderer(world: BakedWorldTiles) -> void:
	var started := Time.get_ticks_msec()
	var terrain := FlatTerrain.new()
	root.add_child(terrain)
	terrain.setup(world)
	var setup_ms := Time.get_ticks_msec() - started
	var chunks := 0
	var low := INF
	var high := -INF
	for child in terrain.get_children():
		if child is MeshInstance3D and str(child.name).begins_with("Chunk_"):
			chunks += 1
			var aabb := (child as MeshInstance3D).mesh.get_aabb()
			low = minf(low, aabb.position.y)
			high = maxf(high, aabb.end.y)
	if chunks < 60:
		failures.append("only %d chunks built" % chunks)
	# The activity arena stays at y = 0 (server bots and monsters live there).
	var spawn: Array = world.manifest.spawn
	var sx := int(spawn[0])
	var sy := int(spawn[1])
	for offset in [Vector2i(0, 0), Vector2i(10, 0), Vector2i(-6, 8), Vector2i(40, -40)]:
		var x: int = sx + offset.x
		var y: int = sy + offset.y
		if world.code(x, y) != 1 and world.code(x - 1, y - 1) != 1 and absf(terrain._vertex_height(x, y, [])) > 0.001:
			failures.append("arena vertex (%d,%d) drawn at %.2f" % [x, y, terrain._vertex_height(x, y, [])])
	# Elsewhere walkable vertices sit on the rolling ground gameplay uses, and
	# that ground is mostly sloped.
	if not ClientConfig.has_ground():
		failures.append("terrain did not install the ground height")
	var rng := RandomNumberGenerator.new()
	rng.seed = 37
	var walked := 0
	var sloped := 0
	var raised := 0
	for _k in 40000:
		if walked >= 400:
			break
		var x := rng.randi_range(400, 9600)
		var y := rng.randi_range(400, 9600)
		if maxi(absi(x - sx), absi(y - sy)) < 400:
			continue
		var all_walk := true
		for n in [Vector2i(x - 1, y - 1), Vector2i(x, y - 1), Vector2i(x - 1, y), Vector2i(x, y)]:
			all_walk = all_walk and world.code(n.x, n.y) == 0
		if not all_walk or terrain.lift_height_at(x, y) > 0.0:
			continue
		walked += 1
		var g: float = terrain.ground(x, y)
		if absf(terrain._vertex_height(x, y, []) - g) > 0.001 or absf(ClientConfig.ground_at(x, y) - g) > 0.001:
			failures.append("walkable vertex (%d,%d) drawn at %.2f, ground %.2f" % [x, y, terrain._vertex_height(x, y, []), g])
			break
		var slope := Vector2(terrain.ground(x + 2, y) - terrain.ground(x - 2, y), terrain.ground(x, y + 2) - terrain.ground(x, y - 2)).length() / 4.0
		sloped += int(slope >= 0.02)
		raised += int(g > 0.5)
	if walked < 300 or sloped < walked * 0.85 or raised < walked * 0.8:
		failures.append("rolling ground: %d sampled, %d sloped, %d raised" % [walked, sloped, raised])
	if float(world.manifest.get("flat_share", 1.0)) > 0.10:
		failures.append("baked flat share %.3f" % float(world.manifest.get("flat_share", 1.0)))
	print("FLAT_WORLD ground sampled=", walked, " sloped=", sloped, " raised=", raised)
	# The summit city is walkable ground drawn at its lift height; cities are built.
	if terrain.city == null:
		failures.append("cities.json not drawn")
	for zone in terrain.lift_zones:
		var c: Vector2 = zone.c
		var lifted := -1.0
		for k in 40:
			var x := int(c.x) + k
			if world.code(x, int(c.y)) == 0 and world.code(x - 1, int(c.y) - 1) == 0:
				lifted = terrain._vertex_height(x, int(c.y), [])
				break
		if absf(lifted - float(zone.h)) > 0.001:
			failures.append("lift zone at %s drawn at %.2f, want %.1f" % [c, lifted, zone.h])
	print("FLAT_WORLD setup_ms=", setup_ms, " chunks=", chunks, " y_range=", snappedf(low, 0.1), "..", snappedf(high, 0.1))
	root.remove_child(terrain)
	if ClientConfig.has_ground():
		failures.append("ground height still installed after the terrain left the tree")
	terrain.queue_free()
