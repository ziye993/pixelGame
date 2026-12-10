extends SceneTree

const Lobby := preload("res://ui/home_lobby.gd")
const View := preload("res://presentation/temporary_view.gd")
const PlayerHud := preload("res://ui/player_hud.gd")
const Gains := preload("res://ui/resource_gains.gd")
const Legs := preload("res://presentation/legacy_leg_pose.gd")

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	Locale.set_locale("en-US")
	_check_identity()
	_check_rates()
	_check_satiety()
	await _check_motion_and_gains()
	await _check_strafing_aim()
	await _check_hammer_strike()
	_check_calm_idle()
	if _failures == 0:
		print("SESSION_GAIT_SATIETY_OK")
	quit(0 if _failures == 0 else 1)


func _check_identity() -> void:
	var empty := Lobby.identity_lines("  ")
	_check(empty[0] == "Local Battlefield" and empty[1] == "Player name not provided", "An absent name still promised a pending profile.")
	var named := Lobby.identity_lines("A'Ning")
	_check(named[0] == "A'Ning" and named[1] == "Confirmed", "A supplied name was not shown as confirmed.")
	var long := Lobby.identity_lines("(Class A medical insurance medicine),".repeat(30))
	_check(long[0].length() == 24 and long[1] == "Confirmed", "A long name was not limited to one line.")


func _check_rates() -> void:
	_check(is_equal_approx(View.gait_playback_rate(1.0), 1.0), "The authored pace left 1.0.")
	_check(is_equal_approx(View.gait_playback_rate(0.0), 1.0), "A stopped body received a gait rate.")
	_check(is_equal_approx(View.gait_playback_rate(0.5), View.GAIT_RATE_MIN), "A slow pace fell below the minimum rate.")
	_check(is_equal_approx(View.gait_playback_rate(3.0), View.GAIT_RATE_MAX), "A fast pace exceeded the maximum rate.")


func _check_satiety() -> void:
	var hud := PlayerHud.new()
	root.add_child(hud)
	hud.show_vitals(80, 100, "", "", 0)
	_check(is_equal_approx(hud.satiety_fill(), 0.0), "Empty satiety filled the track.")
	hud.show_vitals(80, 100, "", "", 50)
	_check(is_equal_approx(hud.satiety_fill(), PlayerHud.SATIETY_TRACK.x * 0.5), "Satiety did not follow the real 0–100 value.")
	hud.show_vitals(80, 100, "", "", 180)
	_check(is_equal_approx(hud.satiety_fill(), PlayerHud.SATIETY_TRACK.x), "Satiety above the cap overflowed the track.")
	_check(PlayerHud.SATIETY_TRACK.y <= 5.0, "The satiety track competed with the health bar.")
	hud.queue_free()


func _check_motion_and_gains() -> void:
	var view := View.new()
	root.add_child(view)
	view.build()
	view.set_first_person(true)
	view.use_local_role(View.CharacterArt.RED)
	view.set_local_weapon("rifle")
	view.first_person_yaw = 0.7
	var heading := view.first_person_yaw
	var strafe := Vector2(1, 0).rotated(-heading)
	view.set_local_player_motion(strafe, false, 1.0)
	var animator := view._find_animation_player(view.marker)
	var clip := str(view.marker.get_meta("player_animation", ""))
	_check(clip.contains("strafe"), "Strafing did not select a side gait: %s first=%s role=%s" % [clip, view.first_person, view._local_role])
	view.set_local_player_motion(strafe, false, 1.2)
	_check(is_equal_approx(animator.speed_scale, 1.2), "Ground pace did not reach the leg cycle: %s" % animator.speed_scale)
	var before := animator.current_animation_position
	view.play_local_pose("hurt")
	animator.advance(0.22)
	_check(str(view.marker.get_meta("player_animation", "")) == clip, "Hurt replaced the walking clip.")
	_check(animator.is_playing() and not is_equal_approx(animator.current_animation_position, before), "Hurt stopped the leg cycle.")
	view.queue_free()
	_check_remodel_gaits()


## The Meshy engineer has real eight-way takes: diagonals must not fall back to
## the forward run (it reads as sliding), and the arms follow the held weapon.
func _check_remodel_gaits() -> void:
	var engineer := View.CharacterArt.SKINS.find("hero2")
	if not View.CharacterArt.has_directional_gaits("hero2"):
		return
	var view := View.new()
	root.add_child(view)
	view.build()
	view.set_first_person(true)
	view.use_local_role(engineer)
	view.first_person_yaw = 0.0
	var look := Vector2(0.0, 1.0)
	var cases := [
		["hammer", look.rotated(-PI / 4.0), true, "forward_"],
		["hammer", look.rotated(PI / 2.0), true, "strafe_"],
		["hammer", look.rotated(PI / 2.0), false, "walk_strafe_"],
		["hammer", look.rotated(PI * 0.75), true, "back_"],
		["rifle", look.rotated(-PI / 2.0), true, "armed_strafe_"],
		["rifle", look.rotated(PI / 4.0), false, "armed_walk_forward_"],
	]
	for case in cases:
		view.set_local_weapon(case[0])
		view.marker.set_meta("player_action_until", 0)
		view.set_local_player_motion(case[1], case[2], 1.0)
		var clip := str(view._find_animation_player(view.marker).assigned_animation)
		_check(clip.begins_with("combat/" + str(case[3])), "Engineer %s moving %s (run=%s) played %s, wanted %s*" % [case[0], case[1], case[2], clip, case[3]])
	# Shoulder view: the hammer rides the hand bone through its swing clip; the
	# old view-model tween must not push its socket off the hand and snap it back.
	view.set_first_person(false)
	view.set_first_person(true, true)
	view.marker.set_meta("player_action_until", 0)
	view.set_local_weapon("hammer")
	var socket: Node3D = view._weapon_pivot
	var rest := socket.transform
	var animator := view._find_animation_player(view.marker)
	view.play_local_weapon_fire("hammer", 0.0)
	_check(view._weapon_action_joint == null, "A hammer swing tweened the hand socket on a skinned rig.")
	_check(socket.transform.is_equal_approx(rest), "The hammer socket left the hand during a swing.")
	_check(str(animator.assigned_animation) == "combat/hammer_swing", "The hammer reused another attack: %s" % animator.assigned_animation)
	view.queue_free()

	var gains := Gains.new()
	root.add_child(gains)
	gains.set_anchors_preset(Control.PRESET_TOP_LEFT)
	gains.size = Vector2(1920, 1080)
	gains.report({"gold": 1, "apple": 0, "wood": 0, "grass": 0, "brick": 0, "iron": 0, "food": 0}, {"gold": 4, "apple": 0, "wood": 0, "grass": 0, "brick": 0, "iron": 0, "food": 0})
	await process_frame
	gains._position_card()
	var vitals := PlayerHud.life_panel_rect(gains.size)
	var card := Rect2(gains._card.position, gains._card.size)
	_check(not card.intersects(vitals.grow(8.0)), "A gold gain covered the life panel.")
	gains.queue_free()


## Engineer hammer in the shoulder view: by the contact frame (inside the hit
## sweep's 0.39 s) the head is down past the hips with its working face (+X)
## toward the ground, not the side of the head; the lift is slower than the drop.
func _check_hammer_strike() -> void:
	var engineer := View.CharacterArt.SKINS.find("hero2")
	if not View.CharacterArt.has_directional_gaits("hero2"):
		return
	var view := View.new()
	root.add_child(view)
	view.build()
	view.use_local_role(engineer)
	view.set_first_person(true, true)
	view.set_local_weapon("hammer")
	view.play_local_weapon_fire("hammer", 0.0)
	var animator := view._find_animation_player(view.marker)
	var skeleton := view._find_skeleton(view.marker)
	_check(View.CharacterArt.MESHY_HAMMER_IMPACT <= 0.39, "The hammer blow lands after the hit sweep stops sampling.")
	animator.play(&"combat/hammer_swing", 0.0)
	animator.pause()
	var heights := {}
	for moment in [0.0, 0.22, 0.30, View.CharacterArt.MESHY_HAMMER_IMPACT]:
		animator.seek(moment, true)
		for frame in 2:
			await process_frame
		heights[moment] = view._held_weapon.to_global(view._melee_probes[0]).y
	var hips := (skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone("mixamorig_Hips"))).origin.y
	var face := (view._held_weapon.global_basis * Vector3.RIGHT).normalized()
	_check(heights[View.CharacterArt.MESHY_HAMMER_IMPACT] < hips, "The hammer stopped above the hips: %.2f vs %.2f." % [heights[View.CharacterArt.MESHY_HAMMER_IMPACT], hips])
	_check(face.y < -0.5, "The hammer struck with the side of its head: face %s." % face)
	var lift: float = (heights[0.22] - heights[0.0]) / 0.22
	var drop: float = (heights[0.30] - heights[View.CharacterArt.MESHY_HAMMER_IMPACT]) / (View.CharacterArt.MESHY_HAMMER_IMPACT - 0.30)
	_check(drop > lift * 2.5, "The drop is not much faster than the lift: %.1f vs %.1f m/s." % [drop, lift])
	view.queue_free()


## Standing still breathes and only rarely looks around: outside the one glance
## per loop the head stays within a few degrees, and the glance itself is small.
func _check_calm_idle() -> void:
	for skin in [View.CharacterArt.SKINS.find("hero2"), View.CharacterArt.HERO]:
		var model: Node3D = View.CharacterArt.instantiate(skin, ModelCatalog.new())
		var clip := (model.find_child("AnimationPlayer", true, false) as AnimationPlayer).get_animation(&"combat/idle")
		var head := -1
		for track in clip.get_track_count():
			if clip.track_get_type(track) == Animation.TYPE_ROTATION_3D and str(clip.track_get_path(track)).ends_with("mixamorig_Head"):
				head = track
		var rest := clip.rotation_track_interpolate(head, 0.0)
		var calm := 0.0
		var glance := 0.0
		var moment := 0.0
		while moment < clip.length:
			var angle := rad_to_deg(rest.angle_to(clip.rotation_track_interpolate(head, moment)))
			var start := View.CharacterArt.IDLE_GLANCE_AT * clip.length
			if moment > start and moment < start + View.CharacterArt.IDLE_GLANCE_LENGTH:
				glance = maxf(glance, angle)
			else:
				calm = maxf(calm, angle)
			moment += 0.1
		_check(clip.length >= 12.0, "Skin %d idle loops every %.1f s; the look-around comes too often." % [skin, clip.length])
		_check(calm <= 3.0, "Skin %d head moves %.0f degrees while just breathing." % [skin, calm])
		_check(glance <= 15.0, "Skin %d idle glance turns the head %.0f degrees." % [skin, glance])
		model.free()

## Records the chest after the stride layer has run.
class ChestProbe extends SkeletonModifier3D:
	var chest := Basis()
	func _process_modification_with_delta(_delta: float) -> void:
		var skeleton := get_skeleton()
		chest = skeleton.get_bone_global_pose(skeleton.find_bone("mixamorig_Spine2")).basis


## Firing over a stride: the gaits turn the pelvis toward the travel direction,
## but the chest and the gun must keep the shot's heading on every side.
func _check_strafing_aim() -> void:
	var engineer := View.CharacterArt.SKINS.find("hero2")
	if not View.CharacterArt.has_directional_gaits("hero2"):
		return
	var model: Node3D = View.CharacterArt.instantiate(engineer, ModelCatalog.new())
	root.add_child(model)
	var animator: AnimationPlayer = model.find_child("AnimationPlayer", true, false)
	var skeleton: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	var headings := {}
	for gait in ["", "combat/armed_strafe_left", "combat/armed_strafe_right", "combat/armed_forward_left"]:
		var legs := Legs.new()
		skeleton.add_child(legs)
		var probe := ChestProbe.new()
		skeleton.add_child(probe)
		animator.play(&"combat/rifle_fire")
		if gait != "":
			legs.cover(animator.get_animation(gait), 0.0)
		for frame in 8:
			await process_frame
		var forward := probe.chest * Vector3(0, 0, 1)
		headings[gait] = rad_to_deg(atan2(forward.x, forward.z))
		probe.queue_free()
		legs.queue_free()
		await process_frame
	for gait in headings:
		var drift := absf(angle_difference(deg_to_rad(float(headings[gait])), deg_to_rad(float(headings[""]))))
		_check(rad_to_deg(drift) < 4.0, "Firing over %s turned the gun %.0f degrees off the shot." % [gait, rad_to_deg(drift)])
	model.queue_free()


func _check(passed: bool, message: String) -> void:
	if not passed:
		_failures += 1
		push_error(message)
