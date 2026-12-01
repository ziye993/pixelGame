extends SceneTree

class MountedGame extends "res://main.gd":
	func _world_pointer_is_captured() -> bool:
		# The headless display cannot acquire native mouse capture.
		return true

class RecordingLink extends DevLink:
	var commands: Array = []
	func send_line(line: String) -> void:
		commands.append(JSON.parse_string(line))

func _init() -> void:
	call_deferred("run")

func run() -> void:
	var game := MountedGame.new()
	root.add_child(game)
	game.set_process(false)
	game._view.set_process(false)
	game._lobby.hide()
	game._hud.show()
	var link := RecordingLink.new()
	game.add_child(link)
	game._link = link
	game._hp = 100
	game._player_id = "operator"
	game._world_ready = true
	game._view.set_first_person(true)
	game._visual = Vector2(5.5, 6.2)
	var row := {"id":7,"kind":"wall","x":5,"y":5,"z":0,"hp":100,"complete":true,"lastAutoFireMs":0,"ammo":10}
	var state := {"structures":[row],"turretOperators":{},"turretAim":{}}
	var event := InputEventKey.new()
	event.keycode = KEY_F
	event.pressed = true
	for kind in ["wall","wire","machineGun"]:
		row.kind = kind
		var snapshot: Dictionary = JSON.parse_string(JSON.stringify(state))
		game._hud.show_activity_state(snapshot)
		game._view.show_activity(snapshot)
		game._unhandled_input(event)
		if kind != "machineGun" and not link.commands.is_empty():
			push_error("Passive structure consumed F with a game action")
			quit(1)
			return
	if link.commands.size() != 1 or link.commands[0].type != "activityMountTurret":
		push_error("Completed machine gun did not request its seat")
		quit(1)
		return
	state.turretOperators["7"] = "operator"
	state.turretAim["7"] = [0,0]
	game._view.show_activity(state)
	game._sync_turret(state)
	var motion := InputEventMouseMotion.new()
	var view := game._view
	view.set_mouse_sensitivity(2.0)
	motion.relative = Vector2(60,0)
	motion.screen_relative = Vector2(12,0)
	game._input(motion)
	if not is_equal_approx(view.mounted_look.x, -24.0 * view.MOUSE_LOOK_RADIANS_PER_PIXEL):
		push_error("Mounted camera should use physical mouse delta at the chosen sensitivity.")
		quit(1)
		return
	view.set_mouse_sensitivity(1.0)
	motion.relative = Vector2(9000,-9000)
	motion.screen_relative = Vector2.ZERO
	game._input(motion)
	var cam := view.get_node("TEMPORARY_CAMERA") as Camera3D
	if view.mounted_id != 7 or not cam.position.is_equal_approx(view.mounted_eye) or not view.mounted_look.is_equal_approx(Vector2(-PI/3,deg_to_rad(15))):
		push_error("Seat camera position or aim stops incorrect")
		quit(1)
		return
	# Fire down the authored +Z barrel at a monster from a decoded snapshot.
	state["monsters"] = [{"id":3,"kind":"heavy","x":5,"y":9,"hp":500}]
	var wire_state: Dictionary = JSON.parse_string(JSON.stringify(state))
	game._view.show_activity(wire_state)
	game._hud.show_activity_state(wire_state)
	view.look_mounted(view.mounted_look / view.MOUSE_LOOK_RADIANS_PER_PIXEL)
	var target := view._activity_objects["monster-3"] as Node3D
	var target_box: AABB = target.global_transform * (target.get_meta("hit_bounds") as AABB)
	var delta := target_box.get_center() - view.mounted_eye
	var pitch := atan2(delta.y, Vector2(delta.x, delta.z).length())
	view.look_mounted(Vector2(0, -pitch / view.MOUSE_LOOK_RADIANS_PER_PIXEL))
	var trigger := InputEventMouseButton.new()
	trigger.button_index = MOUSE_BUTTON_LEFT
	trigger.pressed = true
	Input.parse_input_event(trigger)
	Input.flush_buffered_events()
	game._operate_turret(Time.get_ticks_msec())
	if link.commands[-1].type != "activityMountedShot" or link.commands[-1].get("monsterId") != 3:
		push_error("Shot did not select the monster in the mounted sight")
		quit(1)
		return
	var release := trigger.duplicate() as InputEventMouseButton
	release.pressed = false
	Input.parse_input_event(release)
	Input.flush_buffered_events()
	game._input(event)
	if view.mounted_id >= 0 or link.commands[-1].type != "activityLeaveTurret" or cam.position.is_equal_approx(view.mounted_eye):
		push_error("Leaving did not restore player camera")
		quit(1)
		return
	for kind in ["machineGun", "armorPiercingCannon"]:
		row.kind = kind
		view.show_activity(state)
		view.mount_view(row, [0, 4500])
		if not is_equal_approx(view.mounted_look.y, deg_to_rad(15)):
			push_error("Mounted pitch above +15 degrees")
			quit(1)
			return
		view.look_mounted(Vector2(-10000, 10000))
		if not view.mounted_look.is_equal_approx(Vector2(PI / 3, deg_to_rad(-15))):
			push_error("Mounted lower pitch or horizontal stop incorrect")
			quit(1)
			return
		view.release_mount_view()
	for kind in ["machineGun", "armorPiercingCannon", "antiAirGun"]:
		row.kind = kind
		state.turretOperators = {}
		state.turretAim["7"] = [-3450, 1225]
		view.show_activity(state)
		var body: Node3D = view._activity_objects["structure-7"]
		var pivot: Node3D = body.get_meta("manual_pivot")
		var observed := pivot.global_basis.z.normalized()
		view.mount_view(row, state.turretAim["7"])
		if pivot.get_child_count() == 0 or not observed.is_equal_approx(-cam.global_basis.z.normalized()):
			push_error("Saved observer and mounted direction disagree for " + kind)
			quit(1)
			return
		view.release_mount_view()
	state.turretAim["7"] = [0,0]
	row.kind = "closeDefenseGun"
	view.show_activity(state)
	view.mount_view(row)
	var housing: Node3D = view._activity_objects["structure-7"]
	var original_gun := housing.find_child("CIWS_GunAssembly*", true, false) as MeshInstance3D
	var cradle := housing.find_child("CIWS_Turret_UserModel*", true, false) as MeshInstance3D
	for index in 12:
		view.look_mounted(Vector2(PI / 4 / view.MOUSE_LOOK_RADIANS_PER_PIXEL, -10000))
		var yaw: float = view.mounted_center_yaw - (index + 1) * PI / 4
		var bore := original_gun.global_basis * Vector3(0.337, 0.0555, 0)
		if not bore.normalized().is_equal_approx(Vector3.UP) or not cradle.global_basis.y.normalized().is_equal_approx(Vector3.UP):
			push_error("Original gun must elevate while its cradle stays level")
			quit(1)
			return
		if absf(angle_difference(cam.rotation.y, yaw)) > 0.001 or not (-cam.global_basis.z).is_equal_approx(Vector3.UP) or not housing.visible or not housing.is_ancestor_of(view._ciws_muzzles[0]):
			push_error("CIWS failed to traverse the zenith in first person")
			quit(1)
			return
		view.look_mounted(Vector2(0, 10000))
		if absf(cam.global_basis.z.y) > 0.001:
			push_error("CIWS failed to return to the horizon")
			quit(1)
			return
	game._requested_mount = int(row.id)
	game._mounted_gun = row
	for offset: Vector2i in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
		var tile := Vector2i(row.x, row.y) + offset * 8
		var air_id := 20 + (offset.x + 1) * 3 + offset.y
		state.monsters = [{"id":air_id, "kind":"flying", "x":tile.x,"y":tile.y,"hp":500,"ownerId":"developer-showcase"}]
		var air_state: Dictionary = JSON.parse_string(JSON.stringify(state))
		view.show_activity(air_state)
		game._hud.show_activity_state(air_state)
		var dragon: Node3D = view._activity_objects["monster-%d" % air_id]
		# Rotating the real mount moves the sight around the yaw axis.
		for adjustment in 4:
			var aim := dragon.global_position + Vector3.UP * 0.77 - view.mounted_eye
			var yaw := atan2(-aim.x, -aim.z) - view.mounted_center_yaw
			var elevation := atan2(aim.y, Vector2(aim.x, aim.z).length())
			view.look_mounted((view.mounted_look - Vector2(yaw,elevation)) / view.MOUSE_LOOK_RADIANS_PER_PIXEL)
		var shot := trigger.duplicate() as InputEventMouseButton
		Input.parse_input_event(shot)
		Input.flush_buffered_events()
		game._next_turret_shot = 0
		game._operate_turret(Time.get_ticks_msec())
		if link.commands[-1].get("monsterId") != air_id:
			push_error("CIWS missed airborne target at %s" % offset)
			quit(1)
			return
		Input.parse_input_event(release.duplicate())
		Input.flush_buffered_events()
	view.mounted_shot_effect(119)
	if view.combat_feedback().screen_offset().is_zero_approx():
		push_error("Mounted fire missed operator recoil")
		quit(1)
		return
	view.mounted_shot_effect(118)
	if view._ciws_muzzles[0].get_child_count() != 1 or view._ciws_muzzles[1].get_child_count() != 1:
		push_error("Consecutive shots must flash opposite barrels")
		quit(1)
		return
	view.release_mount_view()
	# The observer receives the saved orientation even with an empty seat.
	state.turretOperators = {}
	state.turretAim["7"] = [7300, 4100]
	view.show_activity(state)
	var hinge: Node3D = housing.get_meta("barrel_hinge")
	var observer_direction := hinge.global_basis.x.normalized()
	view.mount_view(row, state.turretAim["7"])
	if not observer_direction.is_equal_approx(-cam.global_basis.z.normalized()) or not view.mounted_look.is_equal_approx(Vector2(deg_to_rad(73), deg_to_rad(41))):
		push_error("Observer barrel and next operator sight disagree")
		quit(1)
		return
	view.release_mount_view()
	if not housing.visible:
		push_error("CIWS housing stayed hidden after leaving")
		quit(1)
		return
	print("TURRET_CONTROL_OK")
	quit()
