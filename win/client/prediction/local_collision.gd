extends RefCounted
class_name LocalCollision

## Mirrors the authoritative movement shape for responsive local prediction.
## The server remains the final result; this only prevents presentation from
## walking through a known collider and then being pulled back by a snapshot.
const SPEED := 2.5
const CORNER_MARGIN := 0.28
const COLLISION_RADIUS := 0.32

static func move(position: Vector2, input: Vector2, dt: float, terrain, map_width: int, map_height: int, cells: Array, actors: Dictionary, self_id: String, inside: bool, shop_id: String, shops: Array, footprints := {}, solids = null) -> Vector2:
	var direction := input
	if direction.length() > 1.0:
		direction = direction.normalized()
	if direction == Vector2.ZERO or dt <= 0.0:
		return position
	var distance := SPEED * dt
	var steps := clampi(ceili(distance / 0.2), 1, 16)
	var delta := direction * distance / float(steps)
	var result := position
	for _index in steps:
		var try_x := result.x + delta.x
		if _can_occupy(Vector2(try_x, result.y), terrain, map_width, map_height, cells, actors, self_id, inside, shop_id, shops, [], footprints, solids):
			result.x = try_x
		var try_y := result.y + delta.y
		if _can_occupy(Vector2(result.x, try_y), terrain, map_width, map_height, cells, actors, self_id, inside, shop_id, shops, [], footprints, solids):
			result.y = try_y
	return result

static func can_climb_between(origin: Vector2, destination: Vector2, surfaces: Array[Vector2i], terrain, bounds: Vector2i, cells: Array, actors: Dictionary, self_id: String, shops: Array, footprints := {}, solids = null) -> bool:
	var samples := maxi(1, ceili(origin.distance_to(destination) / 0.16))
	for index in range(1, samples + 1):
		var point := origin.lerp(destination, float(index) / samples)
		if not _can_occupy(point, terrain, bounds.x, bounds.y, cells, actors, self_id, false, "", shops, surfaces, footprints, solids):
			return false
	return true

static func _can_occupy(position: Vector2, terrain, map_width: int, map_height: int, cells: Array, actors: Dictionary, self_id: String, inside: bool, shop_id: String, shops: Array, surfaces: Array[Vector2i] = [], footprints := {}, solids = null) -> bool:
	if inside:
		var shop := _find_shop(shop_id, shops)
		if shop.is_empty() or not _inside_shop(position, int(shop.get("w", 0)), int(shop.get("h", 0))):
			return false
	else:
		for point in _corners(position):
			if _blocked_tile(floori(point.x), floori(point.y), terrain, map_width, map_height, cells, shops, surfaces, footprints, position):
				return false
		# Forest trunks and crowns are client volumes (the same scatter as the
		# meshes). The pose the client reports is what the server keeps.
		# The tile grid does not know about them; the view does.
		var blocker = solids if solids != null else terrain
		if blocker is Object and (blocker as Object).has_method("tree_blocks") and bool((blocker as Object).call("tree_blocks", position, CORNER_MARGIN * sqrt(2.0))):
			return false
	for actor_id in actors:
		if str(actor_id) == self_id:
			continue
		var actor: Dictionary = actors[actor_id]
		if int(actor.get("hp", 0)) <= 0:
			continue
		var actor_shop := str(actor.get("shopId", ""))
		# ActorPose represents an interior actor by a non-empty shopId; it does
		# not expose a separate inside flag.
		var actor_inside := not actor_shop.is_empty()
		if actor_inside != inside or (inside and actor_shop != shop_id):
			continue
		var actor_pos := Vector2(float(actor.get("x", 0.0)), float(actor.get("y", 0.0)))
		if actor_pos.distance_to(position) < COLLISION_RADIUS * 2.0:
			return false
	return true

static func _corners(position: Vector2) -> Array[Vector2]:
	return [
		Vector2(position.x - CORNER_MARGIN, position.y - CORNER_MARGIN),
		Vector2(position.x + CORNER_MARGIN, position.y - CORNER_MARGIN),
		Vector2(position.x - CORNER_MARGIN, position.y + CORNER_MARGIN),
		Vector2(position.x + CORNER_MARGIN, position.y + CORNER_MARGIN),
	]

static func _blocked_tile(x: int, y: int, terrain, map_width: int, map_height: int, cells: Array, shops: Array, surfaces: Array[Vector2i], footprints: Dictionary, position: Vector2) -> bool:
	if x < 0 or y < 0 or x >= map_width or y >= map_height:
		return true
	var index := y * map_width + x
	if index >= terrain.length() or terrain.unicode_at(index) == 50:
		return true
	if Vector2i(x, y) in surfaces:
		return false
	if terrain.unicode_at(index) != 48:
		return true
	for shop in shops:
		var sx := int(shop.get("x", 0))
		var sy := int(shop.get("y", 0))
		if x >= sx and y >= sy and x < sx + int(shop.get("w", 0)) and y < sy + int(shop.get("h", 0)):
			return true
	for cell in cells:
		if int(cell.get("x", -1)) != x or int(cell.get("y", -1)) != y:
			continue
		var kind := str(cell.get("kind", ""))
		if kind == "water":
			return true
		if int(cell.get("hp", 0)) > 0 and kind in ["crate", "iron", "brick", "grass", "tree"]:
			var tile := Vector2i(x, y)
			if not footprints.has(tile):
				return true
			var margin := Vector2.ONE * CORNER_MARGIN
			var body := Rect2(position - margin, margin * 2.0)
			if body.intersects(footprints[tile]):
				return true
	return false

static func _inside_shop(position: Vector2, width: int, height: int) -> bool:
	if width <= 1 or height <= 1:
		return false
	for point in _corners(position):
		var x := floori(point.x)
		var y := floori(point.y)
		if point.x < 0.0 or point.y < 0.0 or point.x >= float(width) or point.y >= float(height):
			return false
		if x <= 0 or y <= 0 or x >= width - 1 or y >= height - 1:
			return false
	return true

static func _find_shop(id: String, shops: Array) -> Dictionary:
	for shop in shops:
		if str(shop.get("id", "")) == id:
			return shop
	return {}
