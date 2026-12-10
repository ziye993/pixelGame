extends RefCounted

## The round lift to the summit city of the flat world (docs/37).
## The summit is walkable ground of its own, enclosed by the parapet, drawn
## SUMMIT_H metres up. Stepping onto the cabin at the end of the tunnel (or
## the gangway at the top) starts a ride: input is held, the world is lowered
## while the cabin rises with the player, and the player is carried across to
## the far landing. Client-trusted like all player movement: the client moves
## the player and keeps reporting its pose; the server only stores it.

const DURATION := 7.0
const BOARD := 0.12
const ARRIVE := 0.82
const TRIGGER_R := 2.2
const REARM_R := 5.0

var terrain: Node3D
var _from := Vector2.ZERO
var _cabin := Vector2.ZERO
var _to := Vector2.ZERO
var _up := true
var _t := -1.0
var _armed := true

func riding() -> bool:
	return _t >= 0.0

## Advances the lift for the local player at `point` (tiles). Returns where
## the player must be this frame while riding, or null when walking freely.
func update(point: Vector2, delta: float) -> Variant:
	if terrain == null or terrain.elevator.is_empty():
		return null
	var height: float = terrain.elevator.height
	var bottom := _vec(terrain.elevator.bottom)
	var top := _vec(terrain.elevator.top)
	if _t < 0.0:
		var near_bottom := point.distance_to(bottom) <= TRIGGER_R
		var near_top := point.distance_to(top) <= TRIGGER_R
		if not _armed:
			_armed = point.distance_to(bottom) > REARM_R and point.distance_to(top) > REARM_R
		if not _armed or not (near_bottom or near_top):
			_settle(terrain.lift_height_at(point.x, point.y))
			return null
		_up = near_bottom
		_from = point
		_cabin = bottom
		_to = _vec(terrain.elevator.top_exit) if _up else _vec(terrain.elevator.bottom_exit)
		_t = 0.0
	_t = minf(_t + delta / DURATION, 1.0)
	var rise := smoothstep(BOARD, ARRIVE, _t)
	_settle(height * (rise if _up else 1.0 - rise))
	# Board the cabin, ride, then step off (along the gangway at the top).
	var at := _from.lerp(_cabin, smoothstep(0.0, BOARD, _t))
	if _t >= ARRIVE:
		at = _cabin.lerp(_to, smoothstep(ARRIVE, 1.0, _t))
	if _t >= 1.0:
		_t = -1.0
		_armed = false
		_settle(terrain.lift_height_at(_to.x, _to.y))
	return at

func cancel() -> void:
	_t = -1.0

func _settle(lift: float) -> void:
	if not is_equal_approx(terrain.view_lift, lift):
		terrain.set_view_lift(lift)
	terrain.set_cabin_height(lift)

static func _vec(value: Variant) -> Vector2:
	return Vector2(float(value[0]), float(value[1]))
