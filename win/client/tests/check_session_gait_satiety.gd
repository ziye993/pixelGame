extends SceneTree

const Lobby := preload("res://ui/home_lobby.gd")
const View := preload("res://presentation/temporary_view.gd")
const PlayerHud := preload("res://ui/player_hud.gd")
const Gains := preload("res://ui/resource_gains.gd")

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_check_identity()
	_check_rates()
	_check_satiety()
	await _check_motion_and_gains()
	if _failures == 0:
		print("SESSION_GAIT_SATIETY_OK")
	quit(0 if _failures == 0 else 1)


func _check_identity() -> void:
	var empty := Lobby.identity_lines("  ")
	_check(empty[0] == "本地战场" and empty[1] == "未提供玩家名", "An absent name still promised a pending profile.")
	var named := Lobby.identity_lines(" 阿宁 ")
	_check(named[0] == "阿宁" and named[1] == "已确认", "A supplied name was not shown as confirmed.")
	var long := Lobby.identity_lines("甲".repeat(30))
	_check(long[0].length() == 24 and long[1] == "已确认", "A long name was not limited to one line.")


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


func _check(passed: bool, message: String) -> void:
	if not passed:
		_failures += 1
		push_error(message)
