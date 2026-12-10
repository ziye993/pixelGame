extends CharacterBody3D

## Radial-gravity test walker (P1 spike, design doc §4.3).
## up = normalize(position); the body frame is parallel-transported onto the new
## up every physics frame, so there is no pole or cube-corner singularity.
## Speeds match the flat game (LocalCollision.SPEED 2.5, run x1.3).

const Geo := preload("res://moon/moon_geometry.gd")

const WALK_SPEED := 2.5
const RUN_SPEED := 2.5 * 1.3
const GRAVITY := 9.8
const TURN_SPEED := 2.4

var world: Node3D
## x = strafe right, y = forward. Set by the dev scene or a check.
var input_vector := Vector2.ZERO
var turn_input := 0.0
var running := false
## Y = up, -Z = facing.
var frame := Basis.IDENTITY

func _init() -> void:
	floor_max_angle = deg_to_rad(46.0)
	floor_snap_length = 0.6
	motion_mode = CharacterBody3D.MOTION_MODE_GROUNDED
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.32
	capsule.height = 1.7
	shape.shape = capsule
	shape.position = Vector3(0, 0.85, 0)
	add_child(shape)
	_add_block_body()

## Places the walker standing on the surface at `dir`, facing along `forward_hint`.
func spawn(dir: Vector3, forward_hint: Vector3, lift := 0.3) -> void:
	var unit := dir.normalized()
	frame = Geo.frame(unit, forward_hint)
	global_transform = Transform3D(frame, world.data.surface_point(unit) + unit * lift)
	velocity = Vector3.ZERO

func up() -> Vector3:
	return global_position.normalized()

func forward() -> Vector3:
	return -frame.z

func _physics_process(delta: float) -> void:
	var up_now := up()
	if world != null:
		world.ensure_collision_around(global_position)
	frame = Geo.transport(frame, up_now)
	if turn_input != 0.0:
		frame = Basis(up_now, -turn_input * TURN_SPEED * delta) * frame
	global_basis = frame
	up_direction = up_now
	var move := frame.x * input_vector.x - frame.z * input_vector.y
	if move.length() > 1.0:
		move = move.normalized()
	var fall := velocity.dot(up_now)
	fall = 0.0 if is_on_floor() and fall < 0.0 else fall - GRAVITY * delta
	velocity = move * (RUN_SPEED if running else WALK_SPEED) + up_now * fall
	move_and_slide()

## Height of the feet above the baked surface directly below.
func clearance() -> float:
	return global_position.length() - (world.data.radius + world.data.height_at_dir(global_position))

func _add_block_body() -> void:
	# Stand-in in PixDog's block style: legs, torso, head and a visor showing facing.
	var parts := [
		[Vector3(0.24, 0.8, 0.26), Vector3(-0.13, 0.4, 0), Color("#2b3b5a")],
		[Vector3(0.24, 0.8, 0.26), Vector3(0.13, 0.4, 0), Color("#2b3b5a")],
		[Vector3(0.62, 0.62, 0.34), Vector3(0, 1.11, 0), Color("#3c78d8")],
		[Vector3(0.44, 0.44, 0.44), Vector3(0, 1.64, 0), Color("#f0c8a0")],
		[Vector3(0.36, 0.12, 0.06), Vector3(0, 1.68, -0.23), Color("#20e0ff")],
	]
	for part in parts:
		var mesh := BoxMesh.new()
		mesh.size = part[0]
		var material := StandardMaterial3D.new()
		material.albedo_color = part[2]
		mesh.material = material
		var node := MeshInstance3D.new()
		node.mesh = mesh
		node.position = part[1]
		add_child(node)
