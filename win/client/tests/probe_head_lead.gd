extends SceneTree
## Probe: how far the rendered head runs ahead of the character's position (marker), per view.
const View = preload("res://presentation/temporary_view.gd")
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	var view := View.new()
	root.add_child(view)
	view.build()
	for role in [0, 3, 4, 5]:
		view.use_local_role(role)
		for mode in ["shoulder", "first_person"]:
			view.set_first_person(false)
			view.set_first_person(true, mode == "shoulder", false)
			for weapon in ["rifle", "pistol"]:
				view.set_local_weapon(weapon, false)
				view._finish_weapon_swap()
				for moving in [false, true]:
					view.set_local_player_motion(Vector2(0, 1) if moving else Vector2.ZERO)
					var worst := 0.0
					for f in 40:
						await process_frame
						var sk := view._find_skeleton(view.marker)
						var head := sk.global_transform * sk.get_bone_global_pose(view._head_bone(sk)).origin
						var d := head - view.marker.global_position
						worst = maxf(worst, Vector2(d.x, d.z).length())
					print("HEADLEAD r%d %s %s %s max_horizontal %.2f m" % [role, mode, weapon, "move" if moving else "still", worst])
	quit(0)
