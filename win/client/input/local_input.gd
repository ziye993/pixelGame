extends RefCounted
class_name LocalInput

## Screen-relative keys. The camera looks toward +tile y, so W increases y.
## That look turns the camera around, so world +x is on the left. A increases x.
## These values are sent to the server.
static func read_move(bindings: RefCounted = null) -> Vector2:
	if bindings != null:
		return Vector2(
			float(bindings.is_pressed(&"move_left")) - float(bindings.is_pressed(&"move_right")),
			float(bindings.is_pressed(&"move_up")) - float(bindings.is_pressed(&"move_down"))
		)
	var move := Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		move.x += 1.0
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		move.x -= 1.0
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		move.y += 1.0
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		move.y -= 1.0
	return move

static func read_sprint(bindings: RefCounted = null) -> bool:
	return bindings.is_pressed(&"sprint") if bindings != null else Input.is_physical_key_pressed(KEY_SHIFT)
