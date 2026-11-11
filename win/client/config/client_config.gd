extends RefCounted
class_name ClientConfig

## Presentation only. One logic tile is one 3D unit.
## Tile x becomes 3D X, tile y becomes 3D Z, and 3D Y is up.
const TEMPORARY_PRESENTATION := true

static func tile_to_world(tile_x: float, tile_y: float) -> Vector3:
	return Vector3(tile_x, 0.0, tile_y)
