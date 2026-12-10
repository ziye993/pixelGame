extends SkeletonModifier3D

# Targets are in metres in a shoulder-centred frame, with +Z toward the sight.
const RELOAD := {
	"pistol": Vector2(10,0.5),
	"rifle": Vector2(25,2.0),
	"smg": Vector2(40,1.0),
	"sniper": Vector2(5,5.0),
	"slug_shotgun": Vector2(2,1.0),
	"shotgun": Vector2(2,1.0),
	"activity_medic_smg": Vector2(20,2.0),
	"activity_heavy_gatling": Vector2(80,4.0),
	"activity_technician_grenade": Vector2(6,3.0),
	"activity_engineer_laser": Vector2(40,1.5),
	"activity_medic_heal_pistol": Vector2(20,2.0),
}

const MagazineReload = preload("res://presentation/magazine_reload.gd")
var magazine: Node3D
var magazine_rest := Vector3.ZERO
var actor: Node3D
var grip: Node3D
var weapon := "rifle"
var pitch := 0.0
var action := ""
var elapsed := 0.0
var limbs: Array[PackedInt32Array] = []
var library: AnimationLibrary
var upper_tracks: Dictionary = {}
var spine: int
var neck: int
## Aim point (world). The barrel is turned, by at most CONVERGE_LIMIT, to point
## from the muzzle at it, so a shot fired along the barrel goes where the player
## aims. INF: hold the barrel parallel to the view (the old behaviour).
var aim_target := Vector3.INF
## Muzzle in grip space (metres), set by the view from the held gun.
var muzzle_offset := Vector3.ZERO
const CONVERGE_LIMIT := deg_to_rad(20.0)
## Leader mode (no soldier take library): the character's own clip keeps animating
## the spine and shoulders; this places the gun from the aim and puts the right
## hand on it. hand_socket is the gun socket in the right-hand bone's frame (from
## the clip's rifle_ready pose). The support hand is SupportHandIK's (runs last).
var leader := false
var hand_socket := Transform3D.IDENTITY

func bind(model: Node3D, socket: Node3D) -> void:
	actor = model
	grip = socket
	library = model.get_meta("soldier_actions") if model.has_meta("soldier_actions") else null
	leader = library == null
	var reference: Animation = library.get_animation(&"rifle_ready") if library != null else Animation.new()
	for track in reference.get_track_count():
		var bone := str(reference.track_get_path(track).get_concatenated_subnames())
		if reference.track_get_type(track) == Animation.TYPE_ROTATION_3D and ("Spine" in bone or "Arm" in bone or "Shoulder" in bone or "Hand" in bone or "Neck" in bone or "Head" in bone):
			upper_tracks[track] = get_skeleton().find_bone(bone)
	spine = get_skeleton().find_bone("mixamorig_Spine1")
	neck = get_skeleton().find_bone("mixamorig_Neck")
	for side in ["Right", "Left"]:
		var chain := PackedInt32Array()
		for joint in ["Arm", "ForeArm", "Hand"]:
			chain.append(get_skeleton().find_bone("mixamorig_" + side + joint))
		limbs.append(chain)

func bind_magazine(prop: Node3D) -> void:
	magazine = null
	if weapon not in ["rifle","smg","sniper","activity_medic_smg"]:
		return
	for mesh in prop.find_children("*","MeshInstance3D",true,false):
		if mesh.position.distance_to(Vector3(0,-0.06,0.18)) < 0.001:
			magazine = mesh
			magazine_rest = magazine.position
			return

func reloading() -> bool:
	return action == "reload" and elapsed < 1.12

## Reload clock in [0, 1) while reloading, else -1 (read by the support hand).
func reload_progress() -> float:
	return elapsed / 1.12 if reloading() else -1.0

func start(clip: String) -> void:
	action = clip
	elapsed = 0

func _process_modification_with_delta(delta: float) -> void:
	if not is_instance_valid(grip) or limbs.size() != 2 or not actor.is_visible_in_tree():
		return
	elapsed += delta * (1.12 / RELOAD.get(weapon, Vector2(0,1.12)).y if action == "reload" else 1.0)
	var sk := get_skeleton()
	var body := actor.global_basis.orthonormalized()
	var frame := body * Basis(Vector3.RIGHT, -pitch)
	var palm := Vector3(-0.085, -0.085, 0.16)
	var tilt := PI / 2
	var yaw := 0.0
	var roll := 0.0
	var support := Vector3(0.05, -0.15, 0.40)
	var reload_reach := 0.0
	var torso_pitch := -0.2 * pitch
	var torso_yaw := 0.0
	var gaze_down := 0.0
	if weapon == "hammer":
		var lift := _pulse(0.0, 0.24, 0.39) if action == "hammer" else 0.0
		var blow := _pulse(0.24, 0.39, 0.75) if action == "hammer" else 0.0
		palm += Vector3(0.02, -0.13, 0) + Vector3(-0.07, 0.28, 0.08) * lift + Vector3(0, -0.13, 0.17) * blow
		torso_pitch += -0.13*lift + 0.31*blow
		torso_yaw += -0.10*lift + 0.07*blow
		tilt = 0.26 - 0.40 * lift + 1.32 * blow
	elif action == "reload":
		# Leaders: the gun comes in and cants for the whole magazine change and settles
		# back as the hand returns (MagazineReload's clock); soldiers keep their take.
		var tuck := MagazineReload.tuck(elapsed / 1.12) if leader else _pulse(0, 0.27, 1.12)
		reload_reach = _pulse(0.16, 0.47, 0.86)
		palm += Vector3(0.08,-0.07,-0.05)*tuck
		gaze_down = 0.18*tuck
		torso_yaw = 0.12*tuck
		roll = -0.56*tuck
		tilt -= 0.28*tuck
	elif action == "rifle_fire":
		var recoil := _pulse(0, 0.035, 0.18)
		torso_pitch -= 0.06*recoil
		palm.z -= 0.055*recoil
		tilt -= 0.09*recoil
	# Retarget the upper body independently of the active eight-way foot cycle.
	var family := "rifle"
	if "pistol" in weapon:
		family = "pistol"
	elif weapon == "sniper":
		family = "long_rifle"
	var take: Animation
	var time := 0.0
	var weight := 1.0
	if weapon == "hammer":
		var duration := .75 if weapon == "hammer" else .42
		if action in ["hammer", "melee_swing"] and elapsed < duration:
			take = library.get_animation("hammer" if action == "hammer" else "slash")
			time = elapsed / duration * take.length
			weight = smoothstep(0,.08,elapsed/duration) * (1.0-smoothstep(.80,1,elapsed/duration))
	elif library != null and weapon in ["rifle","sniper","pistol","smg","activity_medic_smg","activity_engineer_laser","activity_medic_heal_pistol"]:
		var ready := library.get_animation(family + "_ready")
		take = ready
		time = 0.0
		if reloading():
			take = library.get_animation(family + "_reload")
			time = elapsed / 1.12 * take.length
		elif action == "rifle_fire" and elapsed < .18:
			take = library.get_animation(family + "_fire")
			time = elapsed / .18 * take.length
		palm += (_wrist(take, true, time) - _wrist(ready, true, 0)) * .82
	if take:
		for track: int in upper_tracks:
			var joint: int = upper_tracks[track]
			var rotation := take.rotation_track_interpolate(track,time)
			var blend := weight * (.65 if weapon == "hammer" else .90)
			sk.set_bone_pose_rotation(joint,sk.get_bone_pose_rotation(joint).slerp(rotation,blend))
		if weapon == "hammer":
			var offset := _wrist(take,true,time) - _wrist(take,true,0)
			# Keep the hammer on its vertical arc.
			var correction := Vector3(0,offset.y*.34,offset.z*.22)
			palm += correction * weight
	_rotate_joint(sk,spine,body,torso_pitch,torso_yaw)
	_rotate_joint(sk,neck,body,gaze_down-torso_pitch*0.50,-torso_yaw*0.68)
	var chest := Vector3.ZERO
	for chain in limbs:
		chest += sk.to_global(sk.get_bone_global_pose(chain[0]).origin) * 0.5
	var orientation := Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, roll) * Basis(Vector3.RIGHT, tilt)
	var right := chest + frame*palm
	var arm := limbs[0]
	var shoulder := sk.to_global(sk.get_bone_global_pose(arm[0]).origin)
	var elbow := sk.to_global(sk.get_bone_global_pose(arm[1]).origin)
	var wrist := sk.to_global(sk.get_bone_global_pose(arm[2]).origin)
	var span := shoulder.distance_to(elbow) + elbow.distance_to(wrist) - .001
	right = shoulder + (right-shoulder).limit_length(span)
	palm = frame.inverse() * (right-chest)
	if weapon == "hammer":
		orientation *= Basis(Vector3.UP,-PI/2)
		support = palm + orientation.y*0.17
	else:
		var reach := 0.14 if not "pistol" in weapon else 0.045
		support = palm + orientation.y*reach + Vector3(0.06,-0.012,0)
		support = support.lerp(Vector3(0.17,-0.38,0.11), reload_reach)
	if take and reloading() and weapon != "hammer":
		var ready := library.get_animation(family + "_ready")
		var recorded := _wrist(take,false,time) - _wrist(ready,false,0)
		support = palm + orientation.y*(.045 if family == "pistol" else .14) + Vector3(.06,-.012,0) + recorded*.82
	var weapon_basis := frame*orientation
	# Converge: turn the gun about the grip so the barrel points at the aim point.
	var converge := Basis.IDENTITY
	if aim_target.is_finite() and weapon != "hammer" and not reloading():
		# Turning about the grip moves the muzzle, so a near aim point needs a
		# few passes to settle (each re-aims from where the muzzle now is).
		var base := weapon_basis
		for i in 3:
			var turned := converge*base
			var muzzle := right + turned*muzzle_offset
			if muzzle.distance_to(aim_target) <= 0.5:
				break
			var want := muzzle.direction_to(aim_target)
			var angle := base.y.normalized().angle_to(want)
			var axis := base.y.normalized().cross(want)
			if angle <= 0.0001 or axis.length_squared() <= 1e-10:
				converge = Basis.IDENTITY
				break
			converge = Basis(axis.normalized(), minf(angle, CONVERGE_LIMIT))
	weapon_basis = converge*weapon_basis
	support = frame.inverse()*(converge*(frame*(support-palm))) + palm
	grip.global_transform = Transform3D(weapon_basis, right)
	if leader and weapon != "hammer":
		_hold_leader(sk, weapon_basis, right, body)
		return
	if is_instance_valid(magazine):
		magazine.position = magazine_rest
		if action == "reload":
			var socket := magazine.global_position
			var detach := _pulse(0.25,0.50,0.84)
			var displaced := socket.lerp(chest + frame*support,detach)
			magazine.global_position = displaced
			var grasp := smoothstep(0.04,0.24,elapsed)*(1.0-smoothstep(0.84,1.09,elapsed))
			support = support.lerp(frame.inverse()*(displaced-chest),grasp)
	_solve(sk, limbs[0], right, body*Vector3(-0.85,-0.8,-0.35))
	_solve(sk, limbs[1], chest + frame*support, body*Vector3(0.85,-0.8,-0.35))


## Leader hold: the right wrist goes where the clip's own rifle_ready hand sat
## relative to the gun, and the hand turns with the gun.
func _hold_leader(sk: Skeleton3D, weapon_basis: Basis, grip_at: Vector3, body: Basis) -> void:
	var scale := sk.global_basis.get_scale().x
	var hand_basis := weapon_basis*hand_socket.basis.inverse()
	var wrist := grip_at - hand_basis*(hand_socket.origin*scale)
	_solve(sk, limbs[0], wrist, body*Vector3(-0.85,-0.8,-0.35))
	_set_hand(sk, limbs[0][2], hand_basis)

func _set_hand(sk: Skeleton3D, bone: int, world_basis: Basis) -> void:
	var pose := sk.get_bone_global_pose(bone)
	var keep := pose.basis.get_scale()
	pose.basis = (sk.global_basis.orthonormalized().inverse()*world_basis.orthonormalized()).scaled_local(keep)
	sk.set_bone_global_pose(bone, pose)

func _wrist(take: Animation, right: bool, time: float) -> Vector3:
	var track := take.find_track(NodePath("RightGrip" if right else "LeftGrip"), Animation.TYPE_POSITION_3D)
	return take.position_track_interpolate(track, time)

func _pulse(begin: float, peak: float, end: float) -> float:
	return smoothstep(begin,peak,elapsed) * (1.0-smoothstep(peak,end,elapsed))

## A blow: speeds up into `peak` with no easing out, holds until `hold`, then
## eases away by `end`.
func _strike(begin: float, peak: float, hold: float, end: float) -> float:
	if elapsed <= peak:
		return pow(clampf((elapsed - begin) / (peak - begin), 0.0, 1.0), 2.0)
	return 1.0 - smoothstep(hold, end, elapsed)

func _rotate_joint(sk: Skeleton3D, joint: int, body: Basis, nod: float, twist: float) -> void:
	if joint < 0:
		return
	var axes := sk.global_basis.orthonormalized().inverse()*body
	var pose := sk.get_bone_global_pose(joint)
	pose.basis = Basis(axes.y.normalized(),twist)*Basis(axes.x.normalized(),nod)*pose.basis
	sk.set_bone_global_pose(joint,pose)

func _solve(sk: Skeleton3D, chain: PackedInt32Array, world_target: Vector3, pole: Vector3) -> void:
	var a := sk.get_bone_global_pose(chain[0]).origin
	var b := sk.get_bone_global_pose(chain[1]).origin
	var c := sk.get_bone_global_pose(chain[2]).origin
	var target := sk.to_local(world_target)
	var axis := a.direction_to(target)
	var upper := a.distance_to(b)
	var lower := b.distance_to(c)
	var span := clampf(a.distance_to(target), absf(upper-lower)+0.0001, upper+lower-0.0001)
	var along := (upper*upper-lower*lower+span*span)/(2*span)
	var bend := (sk.global_basis.inverse()*pole).slide(axis).normalized()
	var elbow := a + axis*along + bend*sqrt(maxf(0,upper*upper-along*along))
	_aim_segment(sk,chain[0],b-a,elbow-a)
	var fore := sk.get_bone_global_pose(chain[1]).origin
	_aim_segment(sk,chain[1],sk.get_bone_global_pose(chain[2]).origin-fore,target-fore)

func _aim_segment(sk: Skeleton3D, bone: int, current: Vector3, desired: Vector3) -> void:
	if current.length_squared() < 0.000001 or desired.length_squared() < 0.000001:
		return
	var pose := sk.get_bone_global_pose(bone)
	pose.basis = Basis(Quaternion(current.normalized(),desired.normalized())) * pose.basis
	sk.set_bone_global_pose(bone,pose)
