extends SceneTree
## Probe: side (y = barrel, z = down) and top (y, x) vertex plots of each held gun body in the
## held weapon's own local space, with a 5 cm grid, to author magazine boxes.
##   PIXELGAME_CHECK=res://tests/probe_gun_profile.gd godot --path client --script res://tests/run_check.gd -- <outdir>
const View = preload("res://presentation/temporary_view.gd")
const PX := 1400.0  # pixels per metre
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	var out := str(OS.get_cmdline_user_args()[0])
	DirAccess.make_dir_recursive_absolute(out)
	var view := View.new()
	root.add_child(view)
	view.build()
	view.use_local_role(View.CharacterArt.SKINS.find("hero2"))
	view.set_first_person(true, true, false)
	for gun in ["rifle", "smg", "sniper", "pistol", "activity_engineer_laser", "activity_medic_smg", "activity_heavy_gatling", "activity_medic_heal_pistol", "shotgun"]:
		view.set_local_weapon(gun, false)
		view._finish_weapon_swap()
		await process_frame
		var held: Node3D = view._held_weapon
		var body := held.find_child("geometry_0", true, false) as MeshInstance3D
		if body == null:
			print("PROFILE %s no geometry_0" % gun); continue
		var to := held.global_transform.affine_inverse() * body.global_transform
		var pts := PackedVector3Array()
		var arrays := body.mesh.surface_get_arrays(0)
		for v: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
			pts.append(to * v)
		var tris: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var box := AABB(pts[0], Vector3.ZERO)
		for p in pts:
			box = box.expand(p)
		print("PROFILE %s held-local bounds %s .. %s" % [gun, box.position.snapped(Vector3.ONE * 0.001), box.end.snapped(Vector3.ONE * 0.001)])
		for plane in [["side", 1, 2], ["top", 1, 0]]:
			var a: int = plane[1]; var b: int = plane[2]
			var w := int((box.end[a] - box.position[a]) * PX) + 80
			var h := int((box.end[b] - box.position[b]) * PX) + 80
			var img := Image.create(w, h, false, Image.FORMAT_RGB8)
			img.fill(Color(1, 1, 1))
			# grid every 5 cm, darker every 10 cm, axis lines through 0
			for gx in range(int(floor(box.position[a] / 0.05)), int(ceil(box.end[a] / 0.05)) + 1):
				var x := int((gx * 0.05 - box.position[a]) * PX) + 40
				for y in h:
					if x >= 0 and x < w:
						img.set_pixel(x, y, Color(1, 0.4, 0.4) if gx == 0 else (Color(0.6, 0.6, 0.6) if gx % 2 == 0 else Color(0.85, 0.85, 0.85)))
			for gy in range(int(floor(box.position[b] / 0.05)), int(ceil(box.end[b] / 0.05)) + 1):
				var y := int((gy * 0.05 - box.position[b]) * PX) + 40
				for x in w:
					if y >= 0 and y < h:
						img.set_pixel(x, y, Color(1, 0.4, 0.4) if gy == 0 else (Color(0.6, 0.6, 0.6) if gy % 2 == 0 else Color(0.85, 0.85, 0.85)))
			# Filled triangles, darker where more surfaces overlap (depth hint).
			var ink := Color(0.15, 0.3, 0.55, 0.35)
			for t in range(0, tris.size() - 2, 3):
				var q := [pts[tris[t]], pts[tris[t + 1]], pts[tris[t + 2]]]
				var p2: Array[Vector2] = []
				for v: Vector3 in q:
					p2.append(Vector2((v[a] - box.position[a]) * PX + 40, (v[b] - box.position[b]) * PX + 40))
				var lo := p2[0].min(p2[1]).min(p2[2]); var hi := p2[0].max(p2[1]).max(p2[2])
				var area := (p2[1] - p2[0]).cross(p2[2] - p2[0])
				if absf(area) < 0.01:
					continue
				for y in range(maxi(0, int(lo.y)), mini(h - 1, int(hi.y)) + 1):
					for x in range(maxi(0, int(lo.x)), mini(w - 1, int(hi.x)) + 1):
						var c := Vector2(x + 0.5, y + 0.5)
						var w0 := (p2[1] - c).cross(p2[2] - c) / area
						var w1 := (p2[2] - c).cross(p2[0] - c) / area
						if w0 >= 0 and w1 >= 0 and w0 + w1 <= 1:
							img.set_pixel(x, y, img.get_pixel(x, y).blend(ink))
			img.save_png(out.path_join("%s_%s.png" % [gun, plane[0]]))
	quit(0)
