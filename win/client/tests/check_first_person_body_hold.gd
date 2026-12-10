extends SceneTree
## First person under FIRST_PERSON_BODY_HOLD (the default): the weapon is held exactly as in the
## shoulder view, the camera sees no head, and the ground shadow still has the head.
##   PIXELGAME_CHECK=res://tests/check_first_person_body_hold.gd godot --path client --script res://tests/run_check.gd
## Per role and weapon (Leader 03 also the hammer):
## - the mount (pivot node and whether the soldier aim pose drives it) equals the shoulder view's;
## - no drawn (non shadow-only) triangle of the local body belongs to the head;
## - every trimmed body mesh has a visible shadow-only twin carrying the full mesh, and the
##   trimmed mesh itself casts no shadow (so the shadow is the whole character, once).

const View = preload("res://presentation/temporary_view.gd")
const Capture = preload("res://tests/capture_first_person.gd")

var _fails := 0

func _initialize() -> void:
	call_deferred("_run")

func _fail(msg: String) -> void:
	_fails += 1
	push_error(msg)

func _mount(view: View) -> String:
	var pose := is_instance_valid(view._soldier_pose) and view._soldier_pose.active
	return "%s pose=%s" % [view._weapon_pivot.name if is_instance_valid(view._weapon_pivot) else "none", pose]

func _run() -> void:
	var view := View.new()
	root.add_child(view)
	view.build()
	if not view.first_person_body_hold:
		_fail("FIRST_PERSON_BODY_HOLD is off; this check covers the body hold")
	for role in [0, 3, 4, 5]:
		view.use_local_role(role)
		var weapons := ["rifle", "pistol", "shotgun"]
		if View.CharacterArt.SKINS[role] == "hero2":
			weapons.append("hammer")
		for weapon in weapons:
			view.set_first_person(false)
			view.set_first_person(true, true, false)
			view.set_local_weapon(weapon, false)
			view._finish_weapon_swap()
			for f in 4:
				await process_frame
			var shoulder := _mount(view)
			view.toggle_follow_view()
			for f in 4:
				await process_frame
			var eye := _mount(view)
			var tag := "role %d %s" % [role, weapon]
			if view.third_person_view or view._viewmodel_active():
				_fail("%s: not in body-hold first person" % tag)
			if eye != shoulder:
				_fail("%s: first-person mount %s differs from the shoulder view's %s" % [tag, eye, shoulder])
			if is_instance_valid(view._first_person_arm) and view._first_person_arm.visible:
				_fail("%s: the separate first-person rig is showing" % tag)
			var head_tris: int = Capture.drawn_head_tris(view)
			if head_tris != 0:
				_fail("%s: the camera can draw %d head triangles" % [tag, head_tris])
			var trimmed := 0
			for node in view.marker.find_children("*", "MeshInstance3D", true, false):
				var mi := node as MeshInstance3D
				if not mi.has_meta("full_body_mesh") or mi.mesh == mi.get_meta("full_body_mesh"):
					continue
				trimmed += 1
				var proxy: MeshInstance3D = mi.get_meta("shadow_proxy_node") if mi.has_meta("shadow_proxy_node") else null
				if proxy == null or not proxy.is_visible_in_tree() or proxy.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY or proxy.mesh != mi.get_meta("full_body_mesh"):
					_fail("%s: %s has no full shadow-only twin (the shadow would lose the head)" % [tag, mi.name])
				elif mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
					_fail("%s: trimmed %s still casts its own shadow" % [tag, mi.name])
			if trimmed == 0:
				_fail("%s: no body mesh was trimmed in first person" % tag)
			print("FPHOLD %s mount %s trimmed %d" % [tag, eye, trimmed])
	print("FPHOLD_DONE ", "PASS" if _fails == 0 else "FAIL (%d)" % _fails)
	quit(0 if _fails == 0 else 1)
