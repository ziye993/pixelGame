extends RefCounted

const GroundMarks := preload("res://presentation/activity_ground_marks.gd")

# This predicate only controls local effects. The hit report still goes to the
# server with its original target and path.
static func implies_protected_contact(activity: Dictionary, actor: Dictionary, path: Array) -> bool:
	var half := _active_immunity_extent(activity)
	if half <= 0.0:
		return false
	var center := _ship_center(activity)
	if actor.has("x") and actor.has("y"):
		if _within_square(Vector2(float(actor.x), float(actor.y)), center, half):
			return true
	if path.size() != 4:
		return false

	var start := Vector2(float(path[0]), float(path[1])) - center
	var finish := Vector2(float(path[2]), float(path[3])) - center
	var travel := finish - start
	var enter := 0.0
	var leave := 1.0
	for axis in 2:
		if is_zero_approx(travel[axis]):
			if absf(start[axis]) > half:
				return false
			continue
		var first := (-half - start[axis]) / travel[axis]
		var second := (half - start[axis]) / travel[axis]
		enter = maxf(enter, minf(first, second))
		leave = minf(leave, maxf(first, second))
		if enter > leave:
			return false
	return true

static func inside_immunity_zone(activity: Dictionary, position: Vector2) -> bool:
	var half := _active_immunity_extent(activity)
	return half > 0.0 and _within_square(position, _ship_center(activity), half)

static func _active_immunity_extent(activity: Dictionary) -> float:
	if activity.get("phase", "") in ["buildUp", "extraction"] and activity.has_all(["shipX", "shipY", "buildHalfExtent"]):
		return GroundMarks.immunity_half_extent(activity)
	return -1.0

static func _ship_center(activity: Dictionary) -> Vector2:
	return Vector2(float(activity.shipX) + 0.5, float(activity.shipY) + 0.5)

static func _within_square(position: Vector2, center: Vector2, half: float) -> bool:
	var offset := (position - center).abs()
	return offset.x <= half and offset.y <= half
