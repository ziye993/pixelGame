extends SceneTree
## Probe: the mesh parts of each held gun on Leader 03 (grip space), to find a detachable magazine.
const View = preload("res://presentation/temporary_view.gd")
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	var view := View.new()
	root.add_child(view)
	view.build()
	view.use_local_role(View.CharacterArt.SKINS.find("hero2"))
	view.set_first_person(true, true, false)
	for gun in ["rifle", "smg", "sniper", "pistol", "shotgun", "slug_shotgun", "activity_engineer_laser", "activity_medic_smg", "activity_heavy_gatling", "activity_medic_heal_pistol"]:
		view.set_local_weapon(gun, false)
		view._finish_weapon_swap()
		await process_frame
		var held: Node3D = view._held_weapon
		print("GUN %s path %s" % [gun, held.get_meta("model_path", "?")])
		var to := view._weapon_pivot.global_transform.affine_inverse()
		for m in held.find_children("*", "MeshInstance3D", true, false):
			var mi := m as MeshInstance3D
			var box: AABB = (to * mi.global_transform) * mi.get_aabb()
			print("  PART %s vis %s surfaces %d centre %s size %s" % [mi.name, mi.visible, mi.mesh.get_surface_count() if mi.mesh else 0, box.get_center().snapped(Vector3.ONE * 0.001), box.size.snapped(Vector3.ONE * 0.001)])
	quit(0)
