extends SkeletonModifier3D
## Leader 03: the head looks where the player aims, every frame, whatever the body clip does
## (gait nods, the idle glance, a shooting take's chin-down). Runs after the body animation and
## the soldier pose, before the support hand. The aim pitch comes from the view; the yaw is the
## body's (the body faces the aim). Only a jump adds a slight nod down (JUMP_TILT).
##   Check: tests/check_leader03_head.gd

## A small, readable nod while airborne (the take's own drop was ~45 degrees below its idle).
const JUMP_TILT := deg_to_rad(8.0)
## The head follows the aim this far up or down; past it the spine pose carries the rest.
const PITCH_LIMIT := deg_to_rad(40.0)
const TILT_EASE := 0.12

var actor: Node3D
var animator: AnimationPlayer
## Aim pitch, radians, positive up (the view's first_person_pitch).
var pitch := 0.0
var _head := -1
var _rest_in_actor := Basis.IDENTITY
var _tilt := 0.0

func bind(model: Node3D, head_bone: int, player: AnimationPlayer) -> void:
	actor = model
	animator = player
	_head = head_bone
	var sk := get_skeleton()
	_rest_in_actor = (model.global_basis.orthonormalized().inverse() * sk.global_basis.orthonormalized() * sk.get_bone_global_rest(head_bone).basis.orthonormalized()).orthonormalized()

## How far into the jump nod the current clip is, 0..1.
func _airborne() -> float:
	if not is_instance_valid(animator) or animator.current_animation.is_empty():
		return 0.0
	var clip := str(animator.current_animation)
	var length := maxf(animator.current_animation_length, 0.001)
	var at := clampf(animator.current_animation_position / length, 0.0, 1.0)
	if clip.ends_with("jump"):
		return smoothstep(0.0, 0.35, at)
	if clip.ends_with("fall"):
		return 1.0
	if clip.ends_with("land"):
		return 1.0 - smoothstep(0.0, 0.6, at)
	return 0.0

func _process_modification_with_delta(delta: float) -> void:
	var sk := get_skeleton()
	if sk == null or _head < 0 or not is_instance_valid(actor):
		return
	_tilt = lerpf(_tilt, JUMP_TILT * _airborne(), 1.0 - exp(-delta / TILT_EASE))
	var look := clampf(pitch, -PITCH_LIMIT, PITCH_LIMIT) - _tilt
	var want := actor.global_basis.orthonormalized() * Basis(Vector3.RIGHT, -look) * _rest_in_actor
	var pose := sk.get_bone_global_pose(_head)
	pose.basis = (sk.global_basis.orthonormalized().inverse() * want).orthonormalized().scaled_local(pose.basis.get_scale())
	sk.set_bone_global_pose(_head, pose)
