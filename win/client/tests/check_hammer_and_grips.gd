extends SceneTree

## Melee contact with every breakable cell, the Leader 03 hammer's shape (a
## long handle held a quarter of the way down from the head) in every view,
## hands that actually hold the weapon, empty hands for everyone else, and the
## engineer's build laser beam.

const View := preload("res://presentation/temporary_view.gd")

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _check_batched_cells()
	await _check_hammer_shape()
	await _check_melee_carry()
	await _check_empty_hands()
	await _check_build_beam()
	await _check_run_sway()
	await _check_support_hand()
	if _failures == 0:
		print("HAMMER_AND_GRIPS_OK")
	quit(0 if _failures == 0 else 1)


## Brick, grass and tree cells are batched (MultiMeshInstance3D) props; a melee
## sweep passing through one must register contact, as a bullet does.
func _check_batched_cells() -> void:
	var view := View.new()
	view.first_person_body_hold = false  # covers the separate first-person rig
	root.add_child(view)
	view.build()
	for kind in ["brick", "grass", "tree"]:
		view.show_cells([{"x": 4, "y": 4, "kind": kind, "hp": 3}])
		await process_frame
		var cell: Node3D = view._cells["4,4"]
		var height := 0.2
		var through := PackedVector3Array([Vector3(3.6, height, 4.5)])
		var past := PackedVector3Array([Vector3(5.4, height, 4.5)])
		_check(not view.melee_body_contact(cell, through, past, 0.017).is_empty(), "A melee sweep through a %s cell did not touch it." % kind)
		view.show_cells([])
		await process_frame
	view.queue_free()
	await process_frame


## The imported hammer's handle showed 0.59 model units below the head; it now
## shows 2.5 times that, and the hand (the model origin) holds it a quarter of
## that length below the head, in first person, the shoulder view and top-down.
const OLD_HANDLE_SHOWN := 0.59
func _check_hammer_shape() -> void:
	var leader := View.CharacterArt.HAMMER_SKIN
	for mode in ["first", "shoulder", "top"]:
		var view := _view(leader, "hammer", mode == "shoulder")
		if mode == "top":
			view.set_first_person(true, false, true)
		await _settle()
		var hammer: Node3D = view._held_weapon
		var handle: MeshInstance3D
		var head_floor := INF
		for node in hammer.find_children("*", "MeshInstance3D", false, false):
			var part := node as MeshInstance3D
			var size := part.get_aabb().size
			if size.y > size.x * 2.5 and (handle == null or size.y > handle.get_aabb().size.y):
				handle = part
		for node in hammer.find_children("*", "MeshInstance3D", false, false):
			if node != handle:
				head_floor = minf(head_floor, (node.transform * (node as MeshInstance3D).get_aabb()).position.y)
		var box := handle.transform * handle.get_aabb()
		var shown := head_floor - box.position.y
		var stretch: float = View.HAMMER_HANDLE_STRETCH
		_check(absf(shown / OLD_HANDLE_SHOWN - stretch) < 0.05, "%s: the hammer handle is %.2fx its old length, not %.1fx." % [mode, shown / OLD_HANDLE_SHOWN, stretch])
		# The grip stays where it was on the 2.5x handle; the extra length runs past the hands.
		var grip: float = View.HAMMER_GRIP_FROM_HEAD * View.HAMMER_GRIP_STRETCH / stretch
		_check(absf(head_floor / shown - grip) < 0.02, "%s: the hand holds the handle %.0f%% of the way from the head, not %.0f%%." % [mode, head_floor / shown * 100.0, grip * 100.0])
		_check(box.end.y > head_floor, "%s: the handle no longer seats in the head." % mode)
		view.queue_free()
		await process_frame


## First person: the hammer is carried where it was tuned (the head stays well
## ahead of the face, the strike keeps its geometry), and the body's right hand
## closes on the handle at the new grip, a quarter of the way down from the head.
func _check_melee_carry() -> void:
	root.size = Vector2i(1280, 720)
	var role := View.CharacterArt.HAMMER_SKIN
	var view := _view(role, "hammer", false)
	view.first_person_pitch = -0.08
	var probe := await _hands(view)
	for frame in 30:
		await process_frame
	var camera: Transform3D = view._render_camera.global_transform.affine_inverse()
	_check(probe.hands[0].distance_to(view._held_weapon.global_position) < 0.06, "The right hand is %.2f m off the hammer grip." % probe.hands[0].distance_to(view._held_weapon.global_position))
	var strike: Vector3 = camera * view.melee_points()[2]
	for part in view._held_weapon.find_children("*", "MeshInstance3D", true, false):
		var mesh := part as MeshInstance3D
		if mesh.visible and mesh.get_aabb().size.x > 0.5:
			var head: Vector3 = camera * (mesh.global_transform * mesh.get_aabb().get_center())
			_check(-head.z > 0.35, "The hammer head sits %.2f m from the eye." % -head.z)
	_check(strike.distance_to(Vector3(0.13, 0.04, -0.90)) < 0.03, "The hammer's strike moved (%s)." % strike)
	var forward_grip := view._held_weapon.find_child("HammerForwardGrip", true, false) as Node3D
	_check(forward_grip != null and forward_grip.position.y < -0.3, "The left hand does not hold the handle below the right.")
	view.queue_free()
	await process_frame


## No melee weapon (every character but Leader 03): nothing is held and the
## first-person rig stands down, in every view.
func _check_empty_hands() -> void:
	for shoulder in [false, true]:
		var view := _view(1, "", shoulder)
		await _settle()
		_check(view._held_weapon == null, "Empty hands still hold a %s." % (view._held_weapon.name if view._held_weapon != null else ""))
		_check(not is_instance_valid(view._first_person_arm) or not view._first_person_arm.visible, "The first-person weapon rig shows with empty hands.")
		var ik = view._find_skeleton(view.marker).get_node_or_null("SupportHandIK")
		if ik != null:
			_check(ik._support_weight <= 0.0, "The left hand reaches for a weapon that is not there.")
		view.queue_free()
		await process_frame


## The build laser: held like a sidearm with its lens as the muzzle; the beam
## runs from the lens onto the blueprint while held and fades when let go.
func _check_build_beam() -> void:
	for shoulder in [false, true]:
		var view := _view(View.CharacterArt.HAMMER_SKIN, View.BUILD_TOOL, shoulder)
		await _settle()
		_check(view._weapon_muzzle != null and view._weapon_muzzle.name == "BuildEmitter", "The build laser has no lens to fire its beam from.")
		var blueprint := Node3D.new()
		var mesh := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(1, 1, 1)
		mesh.mesh = box
		mesh.position.y = 0.5
		blueprint.add_child(mesh)
		view.add_child(blueprint)
		blueprint.global_position = view.marker.global_position + view.marker.global_basis.z * -2.0
		view._activity_objects["structure-7"] = blueprint
		view.set_build_beam(7)
		for frame in 12:
			await process_frame
		var beam: Node3D = view._build_beam
		_check(beam != null and beam.visible, "The build beam does not show on the blueprint.")
		if beam != null:
			var from: Vector3 = view._weapon_muzzle.global_position
			_check(beam._from.distance_to(from) < 0.01, "The beam does not leave the tool's lens.")
			_check(AABB(blueprint.global_position + Vector3(-0.55, -0.05, -0.55), Vector3(1.1, 1.1, 1.1)).has_point(beam._to), "The beam does not land on the blueprint (%s)." % beam._to)
			beam.pulse()
			view.set_build_beam(-1)
			await create_timer(0.8).timeout
			await process_frame
			_check(not beam.visible, "The build beam stays on after it is let go.")
		view.queue_free()
		await process_frame


## Shoulder view: the left hand closes on the gun's handguard.
func _check_support_hand() -> void:
	for role in [View.CharacterArt.SKINS.find("hero2"), View.CharacterArt.HERO, 0]:
		var view := _view(role, "rifle", true)
		var probe := await _hands(view)
		var ik = view._find_skeleton(view.marker).get_node_or_null("SupportHandIK")
		_check(ik != null, "Skin %d has no support hand in the shoulder view." % role)
		if ik != null:
			var guard: Vector3 = ik.support_target(view._weapon_pivot.global_transform.orthonormalized())
			var gap: float = probe.hands[1].distance_to(guard)
			_check(gap < 0.15, "Skin %d: the left hand is %.2f m off the handguard." % [role, gap])
		view.queue_free()
		await process_frame


func _view(role: int, weapon: String, shoulder: bool) -> View:
	var view := View.new()
	view.first_person_body_hold = false  # covers the separate first-person rig
	root.add_child(view)
	view.build()
	view.use_local_role(role)
	view.marker.show()
	view.place(Vector3(5, 0, 5))
	view.set_local_weapon(weapon)
	view.set_local_player_motion(Vector2.ZERO)
	view.set_process(true)
	view.first_person_pitch = -0.1
	view.set_first_person(true, shoulder)
	return view


func _settle() -> void:
	for frame in 10:
		await process_frame


func _hands(view: Node3D) -> HandProbe:
	await _settle()
	var probe := HandProbe.new()
	view._find_skeleton(view.marker).add_child(probe)
	for frame in 3:
		await process_frame
	return probe


class HandProbe extends SkeletonModifier3D:
	var hands := [Vector3.ZERO, Vector3.ZERO]

	func _process_modification_with_delta(_delta: float) -> void:
		var skeleton := get_skeleton()
		hands[0] = skeleton.to_global(skeleton.get_bone_global_pose(skeleton.find_bone("mixamorig_RightHand")).origin)
		hands[1] = skeleton.to_global(skeleton.get_bone_global_pose(skeleton.find_bone("mixamorig_LeftHand")).origin)


func _check(passed: bool, message: String) -> void:
	if not passed:
		_failures += 1
		push_error(message)


## Running: the held weapon only trails the head's own gait motion (no fixed
## rhythm of its own), so with a still head the hands are still.
func _check_run_sway() -> void:
	var view := _view(1, "rifle", false)
	await _settle()
	view.set_process(false)
	view._eye_bob = Vector3(0, 0.01, 0)
	view._held_bob = view._eye_bob
	_check(view._viewmodel_sway().length() < 0.001, "The held weapon sways with a still head.")
	view._eye_bob = Vector3(0, -0.02, 0)
	var trail: Vector3 = view._viewmodel_sway()
	_check(trail.y > 0.0, "The held weapon does not trail a head dip.")
	view.queue_free()
	await process_frame
