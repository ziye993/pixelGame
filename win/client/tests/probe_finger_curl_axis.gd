extends SceneTree
## Probe: for each hand, does FirstPersonBodyIK's curl (CURL_AXIS, sign per side) bend the fingers
## the same way the clip's own authored grip (rifle_ready) does? Prints AXIS lines. Diagnostic only.
const CharacterArt = preload("res://presentation/voxel_character_art.gd")
const Catalog = preload("res://presentation/model_catalog.gd")
const IK = preload("res://presentation/first_person_body_ik.gd")
func _initialize() -> void:
	for role in [0, 3, 4, 5]:
		var model := CharacterArt.instantiate(role, Catalog.new())
		root.add_child(model)
		var sk := model.find_child("Skeleton3D", true, false) as Skeleton3D
		var ap := model.find_child("AnimationPlayer", true, false) as AnimationPlayer
		ap.play(&"combat/rifle_ready"); ap.seek(0.0, true)
		sk.force_update_all_bone_transforms()
		for side in ["Left", "Right"]:
			var hand := sk.find_bone("mixamorig_%sHand" % side)
			var m1 := sk.find_bone("mixamorig_%sHandMiddle1" % side)
			var m3 := sk.find_bone("mixamorig_%sHandMiddle3" % side)
			var hb := sk.get_bone_global_pose(hand)
			# authored: tip in hand frame, clip pose vs straight (rest-relative) finger
			var tip_clip := hb.affine_inverse() * sk.get_bone_global_pose(m3).origin
			var hr := sk.get_bone_global_rest(hand)
			var tip_rest := hr.affine_inverse() * sk.get_bone_global_rest(m3).origin
			var fingers := (hr.affine_inverse() * sk.get_bone_global_rest(m1).origin).normalized()
			var authored := (tip_clip - tip_rest).slide(fingers)
			# IK curl: rotate middle1 about CURL_AXIS by sign*1.0
			var sign := 1.0 if side == "Right" else -1.0
			var parent := sk.get_bone_global_rest(sk.get_bone_parent(m1))
			var local := sk.get_bone_rest(m1)
			var curled := parent * Transform3D(Basis(local.basis.get_rotation_quaternion() * Quaternion(IK.CURL_AXIS, sign)), local.origin)
			var tip_ik := hr.affine_inverse() * (curled * (sk.get_bone_global_rest(m1).affine_inverse() * sk.get_bone_global_rest(m3).origin))
			var ik_dir := (tip_ik - tip_rest).slide(fingers)
			print("AXIS role %d %-5s authored %s  ik %s  agree %.2f  authored_curl_mm %.1f" % [role, side, authored.normalized(), ik_dir.normalized(), authored.normalized().dot(ik_dir.normalized()), authored.length() * 1000])
		model.queue_free()
	quit(0)
