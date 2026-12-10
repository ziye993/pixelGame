extends SceneTree

## Contact shadows contract:
## - every map cell and every built activity structure has one, sized to its
##   footprint (a 2x2 defence gun gets a 2x shadow);
## - holographic blueprints have none;
## - shadows never live under the prop (hit flashes and the break-apart effect
##   walk a prop's meshes), and they leave when the prop leaves.

func _initialize() -> void:
	call_deferred("run")

func _fail(message: String) -> void:
	push_error(message)
	quit(1)

func run() -> void:
	var view = load("res://presentation/temporary_view.gd").new()
	root.add_child(view)
	view.build()
	view.show_map(12, 12, "0".repeat(144))
	view.show_cells([{"x": 1, "y": 1, "kind": "crate"}, {"x": 2, "y": 1, "kind": "grass"}])
	var state := {"phase": "build", "shipX": 9, "shipY": 9, "structures": [
		{"id": 1, "kind": "wall", "x": 3, "y": 3, "z": 0, "complete": true, "hp": 100},
		{"id": 2, "kind": "closeDefenseGun", "x": 5, "y": 5, "z": 0, "complete": true, "hp": 100},
		{"id": 3, "kind": "machineGun", "x": 2, "y": 6, "z": 0, "complete": false, "hp": 100}]}
	view.show_activity(state)
	await process_frame
	for id in view._cells:
		var cell: Node3D = view._cells[id]
		var shadow: MeshInstance3D = view.contact_shadow_for(cell)
		if shadow == null:
			return _fail("Cell %s has no contact shadow" % id)
		if cell.is_ancestor_of(shadow):
			return _fail("Cell %s carries its shadow as a child" % id)
	var wall: Node3D = view._activity_objects["structure-1"]
	var gun: Node3D = view._activity_objects["structure-2"]
	var blueprint: Node3D = view._activity_objects["structure-3"]
	var wall_shadow: MeshInstance3D = view.contact_shadow_for(wall)
	var gun_shadow: MeshInstance3D = view.contact_shadow_for(gun)
	if wall_shadow == null or gun_shadow == null:
		return _fail("A built structure has no contact shadow")
	if wall.is_ancestor_of(wall_shadow) or gun.is_ancestor_of(gun_shadow):
		return _fail("A structure carries its shadow as a child")
	if wall_shadow.position.distance_to(Vector3(3.5, 0.02, 3.5)) > 0.001:
		return _fail("Wall shadow is not under the wall: %s" % wall_shadow.position)
	if absf(gun_shadow.scale.x - 2.0) > 0.001 or gun_shadow.position.distance_to(Vector3(6.0, 0.02, 6.0)) > 0.001:
		return _fail("2x2 gun shadow is not footprint-sized and centred")
	if view.contact_shadow_for(blueprint) != null:
		return _fail("A holographic blueprint got a contact shadow")
	state.structures = [state.structures[0]]
	view.show_activity(state)
	view.show_cells([])
	await process_frame
	if view._contacts.size() != 1 or not is_instance_valid(view.contact_shadow_for(wall)):
		return _fail("Shadows did not leave with their props (%d left)" % view._contacts.size())
	print("CONTACT_SHADOWS_OK")
	quit(0)
