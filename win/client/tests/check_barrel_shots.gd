extends SceneTree
## Shots follow the barrel (Client-Trusted Architecture, records/leader03/phase4/HOLD-AND-BARREL.md).
##   PIXELGAME_CHECK=res://tests/check_barrel_shots.gd godot --path client --script res://tests/run_check.gd -- [outdir]
## 1. local_combat.gd SHOT_PATTERN equals the server weapon table (server/src/slice.rs).
## 2. Pellets: centred on the barrel; single-pellet spread inside spread_deg; the shotgun fan
##    keeps its 60 deg width around the barrel at any barrel pitch.
## 3. On the real mount, every role / gun / view: shot_solution() is exactly the held gun's
##    barrel axis, the drawn gun mesh is parallel to that axis, and the barrel's deviation from
##    the aim line is measured (FAIL above MAX_AIM_ERROR_DEG). Prints BARREL_* lines.

const View = preload("res://presentation/temporary_view.gd")
const Combat = preload("res://prediction/local_combat.gd")
const GUNS := ["rifle", "pistol", "smg", "sniper", "shotgun", "slug_shotgun", "activity_engineer_laser", "activity_medic_smg", "activity_heavy_gatling"]
const MAX_AIM_ERROR_DEG := 4.0

var _fails := 0

func _initialize() -> void:
	call_deferred("_run")

func _fail(msg: String) -> void:
	_fails += 1
	printerr("BARREL FAIL ", msg)

func _run() -> void:
	_check_table()
	_check_pellets()
	await _check_mount()
	print("BARREL_DONE ", "PASS" if _fails == 0 else "FAIL (%d)" % _fails)
	quit(0 if _fails == 0 else 1)

func _check_table() -> void:
	var src := FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://../server/src/slice.rs"))
	if src.is_empty():
		_fail("cannot read server/src/slice.rs"); return
	var re := RegEx.create_from_string('id: "([a-z_]+)",[^}]*?spread_deg: ([0-9.]+),\\s*pellets: (\\d+),\\s*fan_deg: ([0-9.]+)')
	var seen := 0
	for m in re.search_all(src):
		var id := m.get_string(1)
		if not Combat.SHOT_PATTERN.has(id):
			continue
		seen += 1
		var p: Array = Combat.SHOT_PATTERN[id]
		if not (is_equal_approx(float(p[0]), m.get_string(2).to_float()) and int(p[1]) == m.get_string(3).to_int() and is_equal_approx(float(p[2]), m.get_string(4).to_float())):
			_fail("SHOT_PATTERN %s %s differs from server %s/%s/%s" % [id, p, m.get_string(2), m.get_string(3), m.get_string(4)])
	if seen != Combat.SHOT_PATTERN.size():
		_fail("only %d of %d SHOT_PATTERN weapons found in the server table" % [seen, Combat.SHOT_PATTERN.size()])
	print("BARREL_TABLE checked ", seen)

func _check_pellets() -> void:
	var rng := RandomNumberGenerator.new(); rng.seed = 7
	for barrel: Vector3 in [Vector3(1, 0, 0), Vector3(0.3, -0.4, -0.8).normalized(), Vector3(-0.2, 0.6, 0.5).normalized()]:
		for weapon in Combat.SHOT_PATTERN:
			var p: Array = Combat.SHOT_PATTERN[weapon]
			var sum := Vector3.ZERO; var worst := 0.0; var n := 0
			for trial in 300:
				var dirs := Combat.pellet_directions(barrel, weapon, rng)
				if dirs.size() != int(p[1]):
					_fail("%s gave %d pellets" % [weapon, dirs.size()]); return
				for d in dirs:
					sum += d; n += 1
					worst = maxf(worst, rad_to_deg(d.angle_to(barrel)))
			var centre := rad_to_deg((sum / n).angle_to(barrel))
			var limit := float(p[0]) if int(p[1]) == 1 else float(p[2]) * 0.5 * 1.02
			if centre > maxf(0.6, limit * 0.08) or worst > limit + 0.01:
				_fail("%s barrel %s: centre off %.2f deg, worst %.2f (limit %.2f)" % [weapon, barrel, centre, worst, limit])
			if int(p[1]) == 1 and is_zero_approx(float(p[0])) and worst > 1e-4:
				_fail("%s has no spread but left %.4f deg off the barrel" % [weapon, worst])
	# yaw/pitch encoding round trip (what the server rebuilds the pellet from)
	for d: Vector3 in [Vector3(1, 0.2, -0.3).normalized(), Vector3(-0.1, -0.5, 0.8).normalized()]:
		var yp := Combat.yaw_pitch(d)
		var back := Vector3(cos(yp[0]) * cos(yp[1]), sin(yp[1]), sin(yp[0]) * cos(yp[1]))
		if back.distance_to(d) > 1e-5:
			_fail("yaw_pitch round trip %s -> %s" % [d, back])
	print("BARREL_PELLETS checked")

func _mesh_axis_error(view: View) -> float:
	# The gun GLBs are authored barrel along their own +Y (client/tests/align_weapon.gd; measured
	# straight in records/leader03/phase4/HOLD-AND-BARREL.md). Every drawn mesh must keep +Y parallel
	# to the shot axis.
	# Measured on the drawn vertices in world space: the gun's longest extent must lie along the
	# shot axis (a mis-rotated mount shows up as ~90 deg), and the shot axis must be the held
	# weapon's own +Y, the axis the barrels were measured straight along.
	var axis := view.barrel_direction()
	var flash: Node = view._weapon_flash if is_instance_valid(view._weapon_flash) else null
	var pts: Array[Vector3] = []
	for mesh in view._held_weapon.find_children("*", "MeshInstance3D", true, false):
		var mi := mesh as MeshInstance3D
		if not mi.visible or mi.mesh == null or (flash != null and (mi == flash or flash.is_ancestor_of(mi))):
			continue
		for s in mi.mesh.get_surface_count():
			for v: Vector3 in mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
				pts.append(mi.global_transform * v)
	if pts.is_empty():
		return 0.0
	var frame := view._held_weapon.global_basis.orthonormalized()
	var ext := [Vector2(INF, -INF), Vector2(INF, -INF), Vector2(INF, -INF)]
	for p in pts:
		var l := frame.transposed() * p
		for i in 3:
			ext[i] = Vector2(minf(ext[i].x, l[i]), maxf(ext[i].y, l[i]))
	var len := [ext[0].y - ext[0].x, ext[1].y - ext[1].x, ext[2].y - ext[2].x]
	var long_axis_err := 0.0 if len[1] >= maxf(len[0], len[2]) else 90.0
	return maxf(long_axis_err, rad_to_deg(frame.y.angle_to(axis)))

func _check_mount() -> void:
	var view := View.new()
	root.add_child(view)
	view.build()
	var stats := {}
	for role in [0, 1, 2, 3, 4, 5]:
		view.use_local_role(role)
		for mode in ["first_person", "shoulder", "top_down"]:
			view.set_first_person(false)
			view.set_first_person(true, mode == "shoulder", mode == "top_down")
			for gun in GUNS:
				view.set_local_weapon(gun, false)
				view._finish_weapon_swap()
				for moving in [false, true]:
					view.set_local_player_motion(Vector2(0.0, 1.0) if moving else Vector2.ZERO)
					for pitch: float in [-0.35, 0.0, 0.3]:
						view.first_person_pitch = pitch
						view._aim(view.marker.position)
						for f in 8:
							await process_frame
						if not is_instance_valid(view._weapon_muzzle):
							_fail("role %d %s %s: no muzzle" % [role, mode, gun]); continue
						var barrel := view.barrel_direction()
						var sol := view.shot_solution()
						var launch: Array = sol.sight
						var shot := Vector3(cos(sol.aim) * cos(launch[3]), sin(launch[3]), sin(sol.aim) * cos(launch[3]))
						if shot.angle_to(barrel) > deg_to_rad(0.01):
							_fail("role %d %s %s: shot leaves %.3f deg off the barrel" % [role, mode, gun, rad_to_deg(shot.angle_to(barrel))])
						var mesh_err := _mesh_axis_error(view)
						if mesh_err > 0.5:
							_fail("role %d %s %s: drawn gun %.2f deg off the shot axis" % [role, mode, gun, mesh_err])
						var err := view.barrel_aim_error_deg()
						var key := "r%d %s|%s" % [role, mode, "move" if moving else "still"]
						var s: Array = stats.get(key, [0.0, 0.0, 0, ""])
						s[0] = float(s[0]) + err; s[2] = int(s[2]) + 1
						if err > float(s[1]):
							s[1] = err; s[3] = "role %d %s pitch %.2f" % [role, gun, pitch]
						stats[key] = s
						if err > MAX_AIM_ERROR_DEG:
							_fail("role %d %s %s %s pitch %.2f: barrel %.2f deg from the aim line" % [role, mode, gun, key, pitch, err])
	view.set_local_player_motion(Vector2.ZERO)
	for key in stats:
		var s: Array = stats[key]
		print("BARREL_AIM %-18s mean %.2f deg  max %.2f deg (%s)  n=%d" % [key, float(s[0]) / int(s[2]), s[1], s[3], s[2]])
