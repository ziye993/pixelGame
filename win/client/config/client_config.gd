extends RefCounted
class_name ClientConfig

## Presentation only. One logic tile is one 3D unit.
## Tile x becomes 3D X, tile y becomes 3D Z, and 3D Y is up.
const TEMPORARY_PRESENTATION := true

## Walkable ground height under a tile point (Callable(x, z) -> float), set by
## a baked world with rolling land (flat_world_terrain.gd). Unset: the plane y = 0.
static var _ground := Callable()

static func set_ground(provider: Callable) -> void:
	_ground = provider

static func has_ground() -> bool:
	return _ground.is_valid()

static func ground_at(tile_x: float, tile_y: float) -> float:
	return float(_ground.call(tile_x, tile_y)) if _ground.is_valid() else 0.0

static func tile_to_world(tile_x: float, tile_y: float) -> Vector3:
	return Vector3(tile_x, ground_at(tile_x, tile_y), tile_y)

## Distance along a unit ray to the walkable ground, or -1.0 when it is not
## met (within `reach` on rolling ground; the y = 0 plane has no limit).
static func ray_ground(origin: Vector3, direction: Vector3, reach := 400.0) -> float:
	if not _ground.is_valid():
		if direction.y >= -0.0001:
			return -1.0
		var travel := -origin.y / direction.y
		return travel if travel >= 0.0 else -1.0
	var step := 1.0
	var previous := 0.0
	var t := 0.0
	if origin.y - ground_at(origin.x, origin.z) <= 0.0:
		return 0.0
	while t < reach:
		previous = t
		t = minf(t + step, reach)
		var point := origin + direction * t
		if point.y - ground_at(point.x, point.z) <= 0.0:
			var lo := previous
			var hi := t
			for _i in 12:
				var mid := (lo + hi) * 0.5
				var probe := origin + direction * mid
				if probe.y - ground_at(probe.x, probe.z) <= 0.0:
					hi = mid
				else:
					lo = mid
			return hi
		step = minf(step * 1.15, 6.0)
	return -1.0
