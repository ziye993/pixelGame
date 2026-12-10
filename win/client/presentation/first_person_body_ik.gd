extends SkeletonModifier3D

## Drives the real character's arms onto the first-person weapon rig.
##
## The first-person rig (a camera-relative shoulder and weapon socket) keeps
## all its tuned motion: reload beats, recoil, hammer swings. This modifier
## runs after the body animation and solves both arms with two-bone IK so the
## right hand holds the grip and the left hand supports the barrel. The block
## arm meshes that the rig used to show are hidden while this is active.

var grip: Node3D
var weapon := ""
var _arms: Array[PackedInt32Array] = []
var _spine := -1

func bind(socket: Node3D) -> void:
	grip = socket
	var skeleton := get_skeleton()
	_arms.clear()
	for side in ["Right", "Left"]:
		var chain := PackedInt32Array()
		for joint in ["Arm", "ForeArm", "Hand"]:
			chain.append(skeleton.find_bone("mixamorig_" + side + joint))
		_arms.append(chain)
	_spine = skeleton.find_bone("mixamorig_Spine2")

func ready_to_solve() -> bool:
	if _arms.size() != 2 or not is_instance_valid(grip):
		return false
	for chain in _arms:
		for bone in chain:
			if bone < 0:
				return false
	return true

func _process_modification_with_delta(_delta: float) -> void:
	if support_only:
		_support_pass(_delta)
		return
	if not ready_to_solve() or not grip.is_visible_in_tree():
		_restore_arms()
		return
	var skeleton := get_skeleton()
	_lengthen_arms(skeleton)
	_bring_shoulders_forward(skeleton)
	var hold := grip.global_transform.orthonormalized()
	_track_reach(skeleton, hold.origin, _delta)
	var barrel := hold.basis.y.normalized()
	var under := hold.basis.z.normalized()
	var melee := weapon == "hammer"
	var body := skeleton.global_basis.orthonormalized()
	_reach(skeleton, _arms[0], hold.origin, GRIP_REACH_MAX)
	_solve(skeleton, _arms[0], hold.origin, body * Vector3(-0.85, -0.8, -0.35))
	# Two-handed weapons: the left hand rides the barrel, slightly below it.
	var support := hold.origin + barrel * 0.10 + under * 0.03
	if not melee:
		support = _reachable_handguard(skeleton, hold)
		_reach_support(skeleton, support)
	var forward_grip := grip.find_child("HammerForwardGrip", true, false) as Node3D
	if forward_grip != null:
		support = forward_grip.global_position
	_solve(skeleton, _arms[1], support, body * Vector3(0.85, -0.8, -0.35))
	_align_hand(skeleton, _arms[0][2], hold.basis)
	if not melee:
		_align_support_hand(skeleton, _arms[1][2], hold.basis)
	_curl_fingers(skeleton, 1.0)

## The first-person rig is placed relative to the camera, but the arms hang
## from the body's shoulders. Held at a fixed spot ahead of the eye, the grip
## sat ~0.6 m from these short arms: they locked straight at their stretch
## limit, the hand stopped short of the weapon and, at a sprint, followed the
## shoulder's run bob instead of the weapon (a periodic shake); looking down,
## the rig swung back into the chest and folded the elbows.  Instead the view
## shifts the rig (camera space, `reach_shift`) so the grip stays inside a
## natural band of this body's own reach.  The shift eases in, freezes while a
## weapon action plays (strikes keep their full travel), and the view removes
## it again from the melee hit sweep, so hit geometry is unchanged.
var reach_shift := Vector3.ZERO
## The space `reach_shift` is expressed in (the first-person camera).
var rig_frame: Node3D
var track_reach := true
## Band for the shoulder-to-grip distance. The far edge keeps headroom below
## the stretch limit (GRIP_REACH_MAX) for the run bob, so the hand never hits
## it; the near edge (a share of the unstretched first-person reach) keeps the
## elbow from folding shut when looking down.
const GRIP_HEADROOM := 0.9
const GRIP_CLOSEST := 0.7
const REACH_SHIFT_RATE := 12.0
## On the move the shoulders bounce every step; the shift then eases slowly,
## so it settles on the stride's average reach instead of copying the bounce
## into the hands.
const REACH_SHIFT_MOVING_RATE := 2.5
var moving := false

func _arm_reach(sk: Skeleton3D, chain: PackedInt32Array) -> float:
	var upper := sk.get_bone_rest(chain[1]).origin
	var lower := sk.get_bone_rest(chain[2]).origin
	return ((sk.global_basis * upper).length() + (sk.global_basis * lower).length()) * ARM_REACH * 0.94

## The nearest point to `point` the right hand can hold without hitting its
## stretch limit (the same headroom the reach band keeps). A first-person
## action that moves the grip uses it, as the soldier pose clamps its grip to
## the arm's span, so the hand never lets go of the weapon mid-swing.
func within_reach(point: Vector3) -> Vector3:
	if not ready_to_solve():
		return point
	var sk := get_skeleton()
	var shoulder := sk.to_global(sk.get_bone_global_pose(_arms[0][0]).origin)
	var limit := _arm_reach(sk, _arms[0]) / ARM_REACH * GRIP_REACH_MAX * GRIP_HEADROOM
	return shoulder + (point - shoulder).limit_length(limit)

var _reach_frame := -1
var _reach_weapon := ""

func _track_reach(sk: Skeleton3D, grip_world: Vector3, _pass_delta: float) -> void:
	# The modifier pass can run with a zero delta, or more than once a frame:
	# ease once per rendered frame on the frame's own time step.
	if not track_reach or not is_instance_valid(rig_frame) or _reach_frame == Engine.get_process_frames():
		return
	_reach_frame = Engine.get_process_frames()
	if weapon != _reach_weapon:
		# Each weapon starts from its own tuned rig placement.
		_reach_weapon = weapon
		reach_shift = Vector3.ZERO
	var delta := get_process_delta_time()
	var shoulder := sk.to_global(sk.get_bone_global_pose(_arms[0][0]).origin)
	var reach := _arm_reach(sk, _arms[0])
	var frame := rig_frame.global_basis.orthonormalized()
	# Work from the tuned (unshifted) grip, so the shift is a function of the
	# current pose only and relaxes back to zero whenever the tuned spot is fine.
	var offset := grip_world - frame * reach_shift - shoulder
	var distance := offset.length()
	if distance < 0.0001 or reach < 0.0001:
		return
	var wanted := clampf(distance, reach * GRIP_CLOSEST, reach / ARM_REACH * GRIP_REACH_MAX * GRIP_HEADROOM)
	var target := frame.inverse() * (offset / distance * (wanted - distance))
	reach_shift = reach_shift.lerp(target, 1.0 - exp(-(REACH_SHIFT_MOVING_RATE if moving else REACH_SHIFT_RATE) * delta))

## First person: the support hand closes on the handguard where this body's
## own left arm reaches it with a moderate stretch, sliding back along the
## barrel toward the receiver instead of pulling the arm into a straight rod.
const SUPPORT_COMFORT_STRETCH := 1.6
## The hand never slides back more than this share of the way to the grip.
const SUPPORT_SLIDE_MAX := 0.85

func _reachable_handguard(sk: Skeleton3D, hold: Transform3D) -> Vector3:
	var full := _handguard(hold)
	var shoulder := sk.to_global(sk.get_bone_global_pose(_arms[1][0]).origin)
	var rest := _arm_reach(sk, _arms[1]) / ARM_REACH
	var receiver := hold.origin + hold.basis.z.normalized() * 0.035
	# Prefer a moderate stretch; failing that, never closer than headroom to
	# the stretch limit, where the hand would stop short and track the shoulder.
	for limit in [rest * SUPPORT_COMFORT_STRETCH, rest * SUPPORT_REACH_MAX * GRIP_HEADROOM]:
		for step in 21:
			var point := full.lerp(receiver, SUPPORT_SLIDE_MAX * step / 20.0)
			if shoulder.distance_to(point) <= limit:
				return point
	return full.lerp(receiver, SUPPORT_SLIDE_MAX)

## Third-person body: only the left (support) hand is solved, onto the held
## gun's handguard, after every animation and pose layer has run; the right arm
## keeps its animation.  The motion-captured aim poses and the soldier pose put
## the left hand where their own gun was, which left it closing on air beside
## ours.  Releases (eases out) for reloads, which move the hand themselves.
var support_only := false
var _support_weight := 0.0
var _released := 0.0
const SUPPORT_BLEND := 0.15
## The third-person arm may stretch only slightly; past that the hand stops short.
const TP_SUPPORT_REACH_MAX := 1.2
## Third person grips the rear of the handguard, nearer the receiver: the
## stylised arms are short, and a fully stretched arm reads badly from outside.
const TP_HANDGUARD_SHARE := 0.3
const ONE_HANDED := ["", "hammer", "activity_technician_grenade"]

## Lets the animation own the support hand for `seconds` (a reload).
func release_for(seconds: float) -> void:
	_released = maxf(_released, seconds)

func _support_pass(delta: float) -> void:
	_released = maxf(0.0, _released - delta)
	var reload_t := -1.0
	if is_instance_valid(magazine) and is_instance_valid(pose):
		reload_t = pose.reload_progress()
	var wanted := 1.0 if ready_to_solve() and grip.is_visible_in_tree() and not weapon in ONE_HANDED and (_released <= 0.0 or reload_t >= 0.0) else 0.0
	_support_weight = move_toward(_support_weight, wanted, delta / SUPPORT_BLEND)
	if _arms.size() != 2:
		return
	var sk := get_skeleton()
	var chain := _arms[1]
	if _support_weight <= 0.0:
		if _lengthened:
			for joint in [chain[1], chain[2]]:
				sk.set_bone_pose_position(joint, sk.get_bone_rest(joint).origin)
			_lengthened = false
		return
	var before := [sk.get_bone_pose_rotation(chain[0]), sk.get_bone_pose_rotation(chain[1]), sk.get_bone_pose_rotation(chain[2])]
	var hold := grip.global_transform.orthonormalized()
	var wrap := _wrap_grip(sk, hold) if not "pistol" in weapon else {}
	var target: Vector3 = wrap.get("wrist", _handguard(hold))
	var reload := _reload_hand(sk, hold, wrap, reload_t) if reload_t >= 0.0 else {}
	if not reload.is_empty():
		wrap = {"wrist": reload.hand.origin, "basis": reload.hand.basis}
		target = reload.hand.origin
	_lengthened = true
	_reach(sk, chain, target, TP_SUPPORT_REACH_MAX, 1.0)
	_solve(sk, chain, target, sk.global_basis.orthonormalized() * Vector3(0.85, -0.8, -0.35))
	if wrap.has("basis"):
		var pose := sk.get_bone_global_pose(chain[2])
		pose.basis = (sk.global_basis.orthonormalized().inverse() * (wrap["basis"] as Basis)).scaled_local(pose.basis.get_scale())
		sk.set_bone_global_pose(chain[2], pose)
	else:
		_align_support_hand(sk, chain[2], hold.basis)
	var blend := smoothstep(0.0, 1.0, _support_weight)
	for index in 3:
		sk.set_bone_pose_rotation(chain[index], (before[index] as Quaternion).slerp(sk.get_bone_pose_rotation(chain[index]), blend))
	_curl_fingers(sk, blend, "Left")
	_place_magazine(sk, chain[2], reload, reload_t)

## Magazine reload (records/leader03/phase4/RELOAD.md). The view sets these for a gun whose
## magazine MagazineReload cut out; pose (SoldierPose) gives the reload clock.
const MagazineReload = preload("res://presentation/magazine_reload.gd")
var magazine: MeshInstance3D
var pose: Node
var _dropped := false
## Left hip pouch, skeleton frame (+X the character's left, +Z forward), metres.
const POUCH := Vector3(0.15, -0.02, 0.10)

## Hand stops for the reload as world transforms (basis = hand bone, origin = wrist):
## wrap (the handguard hold), mag (palm on the magazine's near side, fingers forward and
## down along it), out (mag drawn DRAW out of the well), pouch (at the left hip).
func _reload_stops(sk: Skeleton3D, hold: Transform3D, wrap: Dictionary) -> Dictionary:
	var held := magazine.get_parent() as Node3D
	var frame := _left_hand_frame(sk)
	if held == null or frame.is_empty():
		return {}
	var hb := held.global_basis
	var scale := hb.get_scale().x
	var left := hb.x.normalized()
	var insert := (hb * (magazine.get_meta("insert") as Vector3)).normalized()
	var centre := held.global_transform * (magazine.get_meta("centre") as Vector3)
	var palm := -left
	var fingers := (hb.y.normalized() - insert * 0.6).slide(left).normalized()
	var want := Basis(fingers, palm, fingers.cross(palm)).orthonormalized()
	var have := Basis(frame.fingers, frame.palm, (frame.fingers as Vector3).cross(frame.palm)).orthonormalized()
	var hand_basis := want * have.inverse()
	var sk_scale := sk.global_basis.get_scale().x
	var point := centre + left * (float(magazine.get_meta("half_width")) * scale + 0.01)
	var wrist := point - fingers * (float(frame.palm_length) * sk_scale * 0.5) - palm * (0.012 * sk_scale)
	var on_mag := Transform3D(hand_basis, wrist)
	var out := on_mag.translated(-insert * MagazineReload.DRAW * scale + left * 0.02)
	var hips := sk.find_bone("mixamorig_Hips")
	var body := sk.global_basis.orthonormalized()
	var pouch_at := sk.to_global(sk.get_bone_global_pose(hips).origin) + body * POUCH if hips >= 0 else out.origin
	var stops := {
		"mag": on_mag,
		"out": out,
		"pouch": Transform3D(hand_basis, pouch_at),
		"wrap": Transform3D(wrap.basis, wrap.wrist) if wrap.has("wrist") else Transform3D(hand_basis, _handguard(hold)),
	}
	return stops

func _reload_hand(sk: Skeleton3D, hold: Transform3D, wrap: Dictionary, t: float) -> Dictionary:
	var stops := _reload_stops(sk, hold, wrap)
	if stops.is_empty():
		return {}
	var stage := MagazineReload.hand_stage(t)
	var a: Transform3D = stops[stage[0]]
	var b: Transform3D = stops[stage[1]]
	var w := float(stage[2])
	var turn := Quaternion(a.basis.orthonormalized()).slerp(Quaternion(b.basis.orthonormalized()), w)
	return {"hand": Transform3D(Basis(turn), a.origin.lerp(b.origin, w)), "mag": stops["mag"]}

## Seated on the gun, carried in the hand (keeping its grip on it), or gone between the drop
## and the fresh one coming out of the pouch.
func _place_magazine(sk: Skeleton3D, hand_bone: int, reload: Dictionary, t: float) -> void:
	if not is_instance_valid(magazine):
		return
	var state := MagazineReload.magazine_state(t) if not reload.is_empty() else "gun"
	if t < MagazineReload.RELEASE:
		_dropped = false
	if state == "gun":
		magazine.transform = magazine.get_meta("rest")
		magazine.visible = true
		return
	if state == "none":
		if not _dropped:
			_dropped = true
			_drop_magazine(sk)
		magazine.visible = false
		return
	var held := magazine.get_parent() as Node3D
	var rest_world := held.global_transform * (magazine.get_meta("rest") as Transform3D)
	var on_mag: Transform3D = reload.mag
	var rel := on_mag.affine_inverse() * rest_world
	var bone := sk.global_transform * sk.get_bone_global_pose(hand_bone)
	magazine.global_transform = Transform3D(bone.basis.orthonormalized(), bone.origin) * rel
	magazine.visible = true

## The spent magazine falls from where the hand let go, tumbles and lies on the ground briefly.
func _drop_magazine(sk: Skeleton3D) -> void:
	var held := magazine.get_parent() as Node3D
	var copy := MeshInstance3D.new()
	copy.name = "DroppedMagazine"
	copy.mesh = magazine.mesh
	copy.top_level = true
	held.add_child(copy)
	var start := magazine.global_transform
	copy.global_transform = start
	var ground := sk.global_position.y + 0.03
	var spin := held.global_basis.y.normalized()
	var drift := -held.global_basis.x.normalized() * 0.25
	var tween := copy.create_tween()
	tween.tween_method(func(s: float) -> void:
		if not is_instance_valid(copy):
			return
		var at := start.origin + drift * s + Vector3.DOWN * 4.9 * s * s
		at.y = maxf(at.y, ground)
		copy.global_transform = Transform3D(start.basis.rotated(spin, minf(s, 0.45) * 3.0), at)
		, 0.0, 1.1, 1.1)
	tween.tween_callback(copy.queue_free)

## Third-person long guns: the support palm lies flat under the handguard, at
## its slimmest underside between 28% and 48% of the gun's forward length (clear
## of magazines and fore-grips), fingers pointing across to the gun's right side
## so the curl wraps its far side and the thumb lies along the near side. The
## hand's own finger and palm directions are measured from this skeleton (palm =
## the side the finger curl bends toward), so it holds on any rig.
var _hand_frame := {}
var _contact_for := 0
var _contact := Vector3.INF

## Where the support wrist is sent for this hold: the measured handguard wrap
## when the rig and gun allow it, else the fixed handguard share.
func support_target(hold: Transform3D) -> Vector3:
	var sk := get_skeleton()
	if sk != null and not "pistol" in weapon:
		var wrap := _wrap_grip(sk, hold)
		if wrap.has("wrist"):
			return wrap.wrist
	return _handguard(hold)

func _wrap_grip(sk: Skeleton3D, hold: Transform3D) -> Dictionary:
	var frame := _left_hand_frame(sk)
	var contact := _underside_contact()
	if frame.is_empty() or not contact.is_finite():
		return {}
	# Palm against the lower near-side corner, rolled about the barrel so the
	# fingers close up the far side instead of over the top (which the shoulder
	# camera sees as fingers sticking up).
	var roll := Basis(hold.basis.y.normalized(), WRAP_ROLL)
	var fingers_world := roll * -hold.basis.x.normalized()
	var palm_world := roll * -hold.basis.z.normalized()
	var want := Basis(fingers_world, palm_world, fingers_world.cross(palm_world)).orthonormalized()
	var have := Basis(frame.fingers, frame.palm, (frame.fingers as Vector3).cross(frame.palm)).orthonormalized()
	var hand_basis := want * have.inverse()
	var scale := sk.global_basis.get_scale().x
	var point := hold * contact + hold.basis.x.normalized() * WRAP_SIDE
	var wrist := point - fingers_world * (float(frame.palm_length) * scale * 0.5) - palm_world * (0.012 * scale)
	return {"wrist": wrist, "basis": hand_basis}

func _left_hand_frame(sk: Skeleton3D) -> Dictionary:
	return _hand_frame_for(sk, "Left")

## A hand's finger direction, palm direction (hand-rest frame) and palm length,
## measured on this skeleton. Palm = the side the clip's authored grip closes
## toward (the middle fingertip's travel from rest to the grip pose); without an
## authored grip, the side the procedural curl bends toward.
func _hand_frame_for(sk: Skeleton3D, side: String) -> Dictionary:
	if _hand_frame.has(side):
		return _hand_frame[side]
	var hand := sk.find_bone("mixamorig_%sHand" % side)
	var m1 := sk.find_bone("mixamorig_%sHandMiddle1" % side)
	var m2 := sk.find_bone("mixamorig_%sHandMiddle2" % side)
	var m3 := sk.find_bone("mixamorig_%sHandMiddle3" % side)
	if hand < 0 or m1 < 0 or m2 < 0 or m3 < 0:
		return {}
	var hand_rest := sk.get_bone_global_rest(hand).orthonormalized()
	var m1_rest := sk.get_bone_global_rest(m1)
	var tip := sk.get_bone_global_rest(m3).origin
	var fingers := (hand_rest.basis.inverse() * (m1_rest.origin - hand_rest.origin)).normalized()
	var at := sk.get_bone_global_rest(sk.get_bone_parent(m1))
	for bone in [m1, m2]:
		var local := sk.get_bone_rest(bone)
		var turn: Quaternion = grip_fingers.get(bone, Quaternion.IDENTITY)
		if not grip_fingers.has(bone):
			for entry in _finger_bones(sk):
				if entry[0] == bone:
					turn = local.basis.get_rotation_quaternion() * Quaternion(CURL_AXIS, float(entry[1]))
		at = at * Transform3D(Basis(turn).scaled(local.basis.get_scale()), local.origin)
	var palm := (hand_rest.basis.inverse() * (at * sk.get_bone_rest(m3).origin - tip)).slide(fingers)
	if palm.length_squared() < 1e-10:
		return {}
	_hand_frame[side] = {"fingers": fingers, "palm": palm.normalized(), "palm_length": (m1_rest.origin - hand_rest.origin).length()}
	return _hand_frame[side]

## The handguard underside in grip space (cached per held model).
func _underside_contact() -> Vector3:
	var held: Node3D = null
	for child in grip.find_children("HeldWeapon_*", "Node3D", true, false):
		held = child
	if held == null:
		return Vector3.INF
	if held.get_instance_id() == _contact_for:
		return _contact
	_contact_for = held.get_instance_id()
	_contact = Vector3.INF
	var to_grip := grip.global_transform.orthonormalized().affine_inverse()
	var reach := 0.0
	var points: Array[Vector3] = []
	for mesh in held.find_children("*", "MeshInstance3D", true, false):
		var mi := mesh as MeshInstance3D
		if mi.mesh == null or not _shown_under(mi, held):
			continue
		var into := to_grip * mi.global_transform
		for surface in mi.mesh.get_surface_count():
			for v: Vector3 in mi.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]:
				var q := into * v
				points.append(q)
				reach = maxf(reach, q.y)
	if reach <= 0.0:
		return Vector3.INF
	var bins := {}
	for q in points:
		var f := q.y / reach
		if f < 0.22 or f > 0.48 or absf(q.x) > 0.12 * reach:
			continue
		var bin := int(f * 40.0)
		bins[bin] = maxf(float(bins.get(bin, -INF)), q.z)
	if bins.is_empty():
		return _contact
	# The rearmost bin whose underside is within 2 cm of the slimmest: the back of
	# the handguard, just ahead of the magazine, nearest the short support arm.
	var authored := float(SUPPORT_AT.get(str(held.name).trim_prefix("HeldWeapon_"), -1.0))
	if authored > 0.0:
		var best := -1
		for bin in bins:
			if best < 0 or absi(bin - int(authored * 40.0)) < absi(best - int(authored * 40.0)):
				best = bin
		_contact = Vector3(0.0, (float(best) + 0.5) / 40.0 * reach, float(bins[best]))
		return _contact
	var slim := INF
	for bin in bins:
		slim = minf(slim, float(bins[bin]))
	var keys := bins.keys()
	keys.sort()
	for bin in keys:
		if float(bins[bin]) <= slim + 0.02:
			_contact = Vector3(0.0, (float(bin) + 0.5) / 40.0 * reach, float(bins[bin]))
			break
	return _contact

## Drawn as part of the held gun (the hidden muzzle flash's parts are not).
func _shown_under(node: Node, top: Node) -> bool:
	var at := node
	while at != null and at != top:
		if at is Node3D and not (at as Node3D).visible:
			return false
		at = at.get_parent()
	return true

## The skins' rest hands are open, so without this the fingers splay out
## through the receiver. Curl is set from the rest pose every frame (never
## compounded) and only while the first-person grip is live.
const FINGERS := ["Index", "Middle", "Ring", "Pinky"]
const FINGER_CURL := [1.05, 1.25, 0.95]
# The thumb stays straight: it lies along the receiver like a real grip,
# where any curl about the finger axis folds it into a spike.
const THUMB_CURL := [0.0, 0.0, 0.0]
const CURL_AXIS := Vector3(0, 0, 1)
var _finger_chains: Array = []

func _finger_bones(sk: Skeleton3D) -> Array:
	if _finger_chains.is_empty():
		for side in ["Right", "Left"]:
			var sign := 1.0 if side == "Right" else -1.0
			for finger in FINGERS + ["Thumb"]:
				for joint in 3:
					var bone := sk.find_bone("mixamorig_%sHand%s%d" % [side, finger, joint + 1])
					if bone >= 0:
						var angle: float = (THUMB_CURL if finger == "Thumb" else FINGER_CURL)[joint]
						_finger_chains.append([bone, angle * sign])
	return _finger_chains

## The clip's own authored grip (bone -> local rotation, from combat/rifle_ready;
## set by the view). It decides which side of each hand is the palm; the thumbs
## take its pose as they are.
var grip_fingers := {}
## Wrap curl per finger joint (radians), sized to close around a 3-4 cm handguard
## or pistol grip. The fixed CURL_AXIS turned out to bend the fingers sideways or
## backwards on every shipped rig (records/leader03/phase4/HOLD-AND-BARREL.md), so
## the axis is measured per rig: it turns the finger toward the measured palm.
## Support-hand spot as a share of the gun's forward reach, for guns whose slimmest
## underside is not where the hand belongs: the pump gun's slim receiver would win
## over its pump (profile in records/leader03/phase4/HOLD-AND-BARREL.md).
const SUPPORT_AT := {"shotgun": 0.31}
const WRAP_CURL := [0.7, 0.8, 0.6]
## Support palm roll about the barrel (toward the gun from the near side), and how
## far the palm sits toward that side of the handguard's centre line (m).
const WRAP_ROLL := deg_to_rad(35.0)
const WRAP_SIDE := 0.012
var _wrap := {}

func _wrap_entries(sk: Skeleton3D) -> Array:
	if _wrap.has("entries"):
		return _wrap["entries"]
	var entries := []
	for side in ["Right", "Left"]:
		var frame := _hand_frame_for(sk, side)
		var hand := sk.find_bone("mixamorig_%sHand" % side)
		if frame.is_empty() or hand < 0:
			continue
		var hand_rest := sk.get_bone_global_rest(hand).basis.orthonormalized()
		var axis_hand := (frame.fingers as Vector3).cross(frame.palm).normalized()
		for finger in FINGERS:
			for joint in 3:
				var bone := sk.find_bone("mixamorig_%sHand%s%d" % [side, finger, joint + 1])
				if bone < 0:
					continue
				var bone_rest := sk.get_bone_global_rest(bone).basis.orthonormalized()
				var axis_bone := (bone_rest.inverse() * hand_rest * axis_hand).normalized()
				entries.append([bone, axis_bone, float(WRAP_CURL[joint])])
	_wrap["entries"] = entries
	return entries

func _curl_fingers(sk: Skeleton3D, amount: float, only := "") -> void:
	var entries := _wrap_entries(sk)
	if entries.is_empty():
		for entry in _finger_bones(sk):
			var bone: int = entry[0]
			if not only.is_empty() and not sk.get_bone_name(bone).contains(only):
				continue
			var rest := sk.get_bone_rest(bone).basis.get_rotation_quaternion()
			sk.set_bone_pose_rotation(bone, rest * Quaternion(CURL_AXIS, float(entry[1]) * amount))
		return
	for entry in entries:
		var bone: int = entry[0]
		if not only.is_empty() and not sk.get_bone_name(bone).contains(only):
			continue
		var rest := sk.get_bone_rest(bone).basis.get_rotation_quaternion()
		var wrapped := rest * Quaternion(entry[1] as Vector3, float(entry[2]))
		sk.set_bone_pose_rotation(bone, sk.get_bone_pose_rotation(bone).slerp(wrapped, amount) if amount < 1.0 else wrapped)
	for bone: int in grip_fingers:
		var name := sk.get_bone_name(bone)
		if "Thumb" in name and (only.is_empty() or name.contains(only)):
			sk.set_bone_pose_rotation(bone, sk.get_bone_pose_rotation(bone).slerp(grip_fingers[bone], amount))

func _align_hand(skeleton: Skeleton3D, hand: int, weapon_basis: Basis) -> void:
	# Turn the palm so the fingers wrap the grip: the hand's own +Y (toward the
	# fingers) follows the weapon's under side, its +Z the barrel.
	var pose := skeleton.get_bone_global_pose(hand)
	var local := skeleton.global_basis.orthonormalized().inverse() * weapon_basis.orthonormalized()
	var target := Basis(local.x, local.z, -local.y).orthonormalized()
	pose.basis = pose.basis.slerp(target.scaled(pose.basis.get_scale()), 0.55)
	skeleton.set_bone_global_pose(hand, pose)

func _solve(sk: Skeleton3D, chain: PackedInt32Array, world_target: Vector3, pole: Vector3) -> void:
	var a := sk.get_bone_global_pose(chain[0]).origin
	var b := sk.get_bone_global_pose(chain[1]).origin
	var c := sk.get_bone_global_pose(chain[2]).origin
	var target := sk.to_local(world_target)
	var axis := a.direction_to(target)
	var upper := a.distance_to(b)
	var lower := b.distance_to(c)
	var span := clampf(a.distance_to(target), absf(upper - lower) + 0.0001, upper + lower - 0.0001)
	var along := (upper * upper - lower * lower + span * span) / (2.0 * span)
	var bend := (sk.global_basis.inverse() * pole).slide(axis).normalized()
	var elbow := a + axis * along + bend * sqrt(maxf(0.0, upper * upper - along * along))
	_aim_segment(sk, chain[0], b - a, elbow - a)
	var fore := sk.get_bone_global_pose(chain[1]).origin
	_aim_segment(sk, chain[1], sk.get_bone_global_pose(chain[2]).origin - fore, target - fore)

func _aim_segment(sk: Skeleton3D, bone: int, current: Vector3, desired: Vector3) -> void:
	if current.length_squared() < 0.000001 or desired.length_squared() < 0.000001:
		return
	var pose := sk.get_bone_global_pose(bone)
	pose.basis = Basis(Quaternion(current.normalized(), desired.normalized())) * pose.basis
	sk.set_bone_global_pose(bone, pose)

## Where the support hand closes: on the handguard, a fixed share of the
## weapon's measured length ahead of the grip, just under the barrel line.
## Pistols take a cupped two-hand hold right at the grip instead.
const HANDGUARD_SHARE := 0.42
const PISTOL_SUPPORT := 0.035
var _bounds_for: int = 0
var _bounds := AABB()

func _handguard(hold: Transform3D) -> Vector3:
	var bounds := _weapon_bounds()
	var barrel := hold.basis.y.normalized()
	var under := hold.basis.z.normalized()
	if "pistol" in weapon or bounds.size == Vector3.ZERO:
		return hold.origin + barrel * PISTOL_SUPPORT + under * 0.045 - hold.basis.x.normalized() * 0.03
	return hold.origin + barrel * bounds.end.y * (TP_HANDGUARD_SHARE if support_only else HANDGUARD_SHARE) + under * 0.035

## Held weapon bounds in grip space, re-measured only when the model changes.
func _weapon_bounds() -> AABB:
	var held: Node3D = null
	# The shoulder-view socket holds the gun one node deeper than the first-person one.
	for child in grip.find_children("HeldWeapon_*", "Node3D", true, false):
		held = child
	if held == null:
		return AABB()
	if held.get_instance_id() == _bounds_for:
		return _bounds
	_bounds_for = held.get_instance_id()
	_bounds = AABB()
	var first := true
	var to_grip := grip.global_transform.affine_inverse()
	for mesh in held.find_children("*", "MeshInstance3D", true, false):
		var box: AABB = (to_grip * (mesh as MeshInstance3D).global_transform) * (mesh as MeshInstance3D).get_aabb()
		_bounds = box if first else _bounds.merge(box)
		first = false
	# Bounds are in grip-local units; convert the forward reach to world units.
	var grip_scale := grip.global_basis.get_scale()
	_bounds = AABB(_bounds.position * grip_scale, _bounds.size * grip_scale)
	return _bounds

## The stylized arms are short: rather than parking the support hand where
## it stops short, the local first-person left arm stretches just enough to
## close on the handguard. Its upper arm is trimmed from the first-person mesh,
## so the player sees a forearm reaching in from the lower left.
const SUPPORT_REACH_MAX := 2.3

func _reach_support(sk: Skeleton3D, target: Vector3) -> void:
	_reach(sk, _arms[1], target, SUPPORT_REACH_MAX)

## The hammer rides further out than a gun; without this the right
## hand stopped about 0.35 m short and the blade floated free of it.  Like the
## support arm, the grip arm stretches only as far as the grip needs.
const GRIP_REACH_MAX := 1.9

func _reach(sk: Skeleton3D, chain: PackedInt32Array, target: Vector3, limit: float, least := ARM_REACH) -> void:
	var shoulder := sk.to_global(sk.get_bone_global_pose(chain[0]).origin)
	var upper := sk.get_bone_rest(chain[1]).origin
	var lower := sk.get_bone_rest(chain[2]).origin
	var rest_reach := (sk.global_basis * upper).length() + (sk.global_basis * lower).length()
	if rest_reach < 0.0001:
		return
	# 0.94: keep a little bend so the elbow reads instead of a locked rod.
	var needed := clampf(shoulder.distance_to(target) / (rest_reach * 0.94), least, limit)
	sk.set_bone_pose_position(chain[1], upper * needed)
	sk.set_bone_pose_position(chain[2], lower * needed)

## Support palm faces up under the handguard with the fingers wrapping across
## it, toward the weapon's right side.
func _align_support_hand(skeleton: Skeleton3D, hand: int, weapon_basis: Basis) -> void:
	var pose := skeleton.get_bone_global_pose(hand)
	var local := skeleton.global_basis.orthonormalized().inverse() * weapon_basis.orthonormalized()
	var target := Basis(local.y, local.x, -local.z).orthonormalized()
	pose.basis = pose.basis.slerp(target.scaled(pose.basis.get_scale()), 0.6)
	skeleton.set_bone_global_pose(hand, pose)

## Stylized short arms cannot reach a weapon held at sight height, so in the
## local first-person body the forearm and hand bones sit further along their
## parent bone. Only bone offsets change: the arms get longer, not thicker.
const ARM_REACH := 1.35

var _lengthened := false

func _restore_arms() -> void:
	if not _lengthened or _arms.size() != 2:
		return
	var sk := get_skeleton()
	for chain in _arms:
		if chain[0] >= 0:
			sk.set_bone_pose_position(chain[0], sk.get_bone_rest(chain[0]).origin)
		for joint in [chain[1], chain[2]]:
			if joint >= 0:
				sk.set_bone_pose_position(joint, sk.get_bone_rest(joint).origin)
	_curl_fingers(sk, 0.0)
	_lengthened = false

func _lengthen_arms(sk: Skeleton3D) -> void:
	_lengthened = true
	for chain in _arms:
		for joint in [chain[1], chain[2]]:
			sk.set_bone_pose_position(joint, sk.get_bone_rest(joint).origin * ARM_REACH)

## First person puts the eye ahead of the head, so this body's shoulders sit
## behind the camera and its short arms cannot reach a melee weapon held at a
## natural distance (the reach band then dragged the hammer into the
## face). For melee the arm roots move forward under the camera instead, by
## `shoulder_forward` metres along the view: out of sight while looking ahead,
## faded out as the view tips down to look at the body, so the torso still
## reads naturally there. Guns keep 0 and are unchanged.
var shoulder_forward := 0.0
const SHOULDER_FORWARD_FADE := Vector2(0.45, 1.1)

func _bring_shoulders_forward(sk: Skeleton3D) -> void:
	if shoulder_forward <= 0.0 or not is_instance_valid(rig_frame):
		for chain in _arms:
			if chain[0] >= 0:
				sk.set_bone_pose_position(chain[0], sk.get_bone_rest(chain[0]).origin)
		return
	var view := rig_frame.global_basis.orthonormalized()
	var look_down := asin(clampf(-(-view.z).y, -1.0, 1.0))
	var amount := shoulder_forward * (1.0 - smoothstep(SHOULDER_FORWARD_FADE.x, SHOULDER_FORWARD_FADE.y, look_down))
	var flat := Vector3(-view.z.x, 0.0, -view.z.z).normalized()
	var offset := sk.global_basis.inverse() * (flat * amount)
	for chain in _arms:
		var parent := sk.get_bone_parent(chain[0])
		if parent < 0:
			continue
		var parent_basis := sk.get_bone_global_pose(parent).basis
		sk.set_bone_pose_position(chain[0], sk.get_bone_rest(chain[0]).origin + parent_basis.inverse() * offset)
