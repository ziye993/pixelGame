extends Node3D

## Top-down and third-person cameras on the sphere (P1 spike, design doc §4.4).
## Both work in a local (east, up, north) frame at the focus. The top-down frame
## is parallel-transported, never rebuilt from a global north, so it cannot flip
## at a pole; screen-up = local north (inside a site chart: chart -y, as today).

const Geo := preload("res://moon/moon_geometry.gd")

## Same values as presentation/temporary_view.gd.
const TOP_DOWN_HEIGHT := 24.0
const TOP_DOWN_FOV := 40.0
const TOP_DOWN_TILT_DEG := 22.0
const FOLLOW_FOV := 70.0
const FOLLOW_OFFSET := Vector3(0.79, 1.31, 3.6)

var target: Node3D
var world: Node3D
var top_down := true
var camera := Camera3D.new()
## Y = up at the focus, -Z = screen-up for the top-down camera.
var frame := Basis.IDENTITY

func _init() -> void:
	camera.current = true
	add_child(camera)

func reset_frame(forward_hint: Vector3) -> void:
	frame = Geo.frame(target.global_position.normalized(), forward_hint)

func _process(_delta: float) -> void:
	refresh()

func refresh() -> void:
	if target == null:
		return
	var up := target.global_position.normalized()
	frame = Geo.transport(frame, up)
	var focus := target.global_position + up * 0.9
	var desired: Vector3
	var look_at_point: Vector3
	var look_up: Vector3
	if top_down:
		var tilt := deg_to_rad(TOP_DOWN_TILT_DEG)
		desired = focus + up * TOP_DOWN_HEIGHT + frame.z * TOP_DOWN_HEIGHT * tan(tilt)
		look_at_point = focus
		look_up = -frame.z
		camera.fov = TOP_DOWN_FOV
	else:
		var body: Basis = target.frame
		desired = focus + body.x * FOLLOW_OFFSET.x + up * (FOLLOW_OFFSET.y - 0.9) + body.z * FOLLOW_OFFSET.z
		look_at_point = focus + up * 0.4 - body.z * 6.0
		look_up = up
		camera.fov = FOLLOW_FOV
		desired = _unobstructed(focus, desired)
	camera.global_position = desired
	camera.look_at(look_at_point, look_up)
	if world != null:
		var occluder: float = world.data.radius + world.data.sea_level
		var peak: float = world.data.radius + world.data.max_height
		var d := maxf(desired.length(), occluder + 0.1)
		camera.far = sqrt(d * d - occluder * occluder) + sqrt(peak * peak - occluder * occluder) + 200.0
		camera.near = 0.05

## Pulls the follow camera in front of terrain, like _follow_camera_fraction.
func _unobstructed(from: Vector3, to: Vector3) -> Vector3:
	var space := get_world_3d().direct_space_state if is_inside_tree() else null
	if space == null:
		return to
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.exclude = [target.get_rid()] if target is CollisionObject3D else []
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return to
	return from.lerp(hit.position, 0.86)
