extends Node3D

const ConfigScript = preload("res://config/client_config.gd")
const LinkScript = preload("res://connection/dev_link.gd")
const InputScript = preload("res://input/local_input.gd")
const PredictorScript = preload("res://prediction/predictor.gd")
const LocalCombatScript = preload("res://prediction/local_combat.gd")
const LocalCollisionScript = preload("res://prediction/local_collision.gd")
const ViewScript = preload("res://presentation/temporary_view.gd")
const AudioScript = preload("res://audio/temporary_audio.gd")
const MusicScript = preload("res://audio/neon_music.gd")
const ActivityMinimapScript = preload("res://ui/activity_minimap.gd")
const HudScript = preload("res://ui/temporary_hud.gd")
const HealthBarsScript = preload("res://ui/health_bars.gd")
const AimReticleScript = preload("res://ui/aim_reticle.gd")
const RtsOverlayScript = preload("res://ui/rts_overlay.gd")
const WorldActionHintScript = preload("res://ui/world_action_hint.gd")
const ActivityHitFeedback = preload("res://presentation/activity_hit_feedback.gd")
const HitFeelScript = preload("res://presentation/hit_feel.gd")
const LobbyScript = preload("res://ui/home_lobby.gd")
const SkinPickerScript = preload("res://ui/respawn_character_picker.gd")
const MenuScript = preload("res://ui/pause_menu.gd")
const ResourceGainsScript = preload("res://ui/resource_gains.gd")
## DEVELOPMENT ONLY (flat world from Dev Tools): F7 free-fly camera.
const DevFlyScript = preload("res://presentation/dev_fly_camera.gd")
const FlatLiftScript = preload("res://presentation/flat_world_lift.gd")
var _dev_fly: Node3D
var _flat_lift := FlatLiftScript.new()

var _view: TemporaryView
var _hud: CanvasLayer
var _health_bars: Control
var _reticle := AimReticleScript.new()
var _lobby: CanvasLayer
var _skin_picker: Control
var _sent_skin := -1
var _last_pose := {}
# Debug fire drill (PIXELGAME_FIRE_DRILL=1): hold the trigger at the weapon's
# real rate, reload when empty, optionally strafe, and trace every shot.
var _fire_drill := false
var _drill_strafe := false
var _drill_last_mag := -1
var _drill_seen_shots := {}
var _drill_old_launch := OS.get_environment("PIXELGAME_DRILL_OLD_LAUNCH") == "1"
var _menu
var _key_bindings: RefCounted
var _interact_key := "F"
var _reload_key := "R"
var _audio: Node
var _music: NeonMusic
var _link: DevLink
var _predictor: Predictor
var _combat := LocalCombatScript.new()
var _melee_damage := 50
var _remote_shots := {}
var _player_id := ""
var _world_id := "map_test"
var _host := "127.0.0.1"
var _port := 0
var _key := "slice-alpha"
var _authority := Vector2.ZERO
var _server_pos := Vector2.ZERO
var _server_pos_ready := false
var _hp := 0
var _gold := 0
var _command_seq := 0
var _tick := 0
var _actors := {}
var _drops := {}
var _nearby_loot := {}
var _loot_panel := preload("res://ui/loot_box_panel.gd").new()
var _resource_gains := ResourceGainsScript.new()
var _cells: Array = []
var _seen := {}
var _seen_drops := {}
var _satiety := 0
var _inside := false
var _shop_channel_active := false
var _shop_pose_sync_tick := -1
var _shop := ""
var _shops: Array = []
var _phase := ""
var _weapon := ""
var _mag := 0
var _reserve := 0
var _apple := 0
var _food: Dictionary = {}
var _wood := 0
var _grass := 0
var _using := ""
var _bag := false
var _inventory := {}
var _errors := PackedStringArray()
var _spawn_sent := false
var _map_ready := false
var _world_ready := false
var _world_sync_delayed := false
var _network_sync_status := preload("res://ui/network_sync_status.gd").new()
var _first_match_guide := preload("res://ui/first_match_guide.gd").new()
var _combat_conditions := preload("res://ui/combat_conditions.gd").new()
var _retrying := false
const RECONNECT_BACKOFF := [0.5, 1.0, 2.0, 4.0]
const RECOVERABLE_CONNECTION_ERRORS := ["connect_failed", "connect_timeout", "world_timeout", "connection_lost", "sync_timeout"]
var _recovery_timer := Timer.new()
var _recovery_attempt := 0
var _resume_player_id := ""
var _resume_shoulder := true
var _resume_top_down := false
var _spawn_confirmed := false
const NO_DEPLOYMENT_TILE := Vector2i(-1, -1)
const DEPLOYMENT_PAN_SPEED := 8.0
const DEPLOYMENT_REJECTED_MS := 900
var _deployment_tile := NO_DEPLOYMENT_TILE
var _deployment_rejected_until := 0
var _recovering_from_death := false
var _deployment_shoulder := true
var _deployment_top_down := false
var _frame_showcase_on_entry := false
var _attack := false
const FIRE_INTERVAL_MS := {
	"pistol": 1000, "rifle": 301, "smg": 100, "sniper": 2500,
	"slug_shotgun": 200, "shotgun": 200, "activity_medic_smg": 500,
	"activity_engineer_laser": 200, "activity_heavy_gatling": 250,
	"activity_technician_grenade": 1000, "activity_medic_heal_pistol": 250,
}
const FIRE_FEEDBACK_WINDOW_MS := 350
const FIRE_FEEDBACK_LIMIT := 8
var FIRE_CEASEFIRE_TEXT := Locale.tr_key("status.cannot.attack.during.map.wide.damage.immun.c09894")
var FIRE_SUPPRESSED_TEXT := Locale.tr_key("status.you.re.being.overpowered.by.the.robot.dog.ae8ede")
var _held_fire_weapon := ""
var _unsettled_fire_feedback: Array[int] = []
var _reload_weapon := ""
var _reload_mag := 0
var _reload_reserve := 0
var _reload_deadline_ms := 0
var MOUNTED_GUNS := {
	"machineGun": [Locale.tr_key("activity.controls.fixed.machine.gun.aeddd8"), 250, 10], "closeDefenseGun": [Locale.tr_key("activity.controls.ciws.7da837"), 250, 12],
	"armorPiercingCannon": [Locale.tr_key("status.armor.piercing.fixed.cannon.9efd77"), 4000, 14], "antiAirGun": [Locale.tr_key("activity.controls.anti.aircraft.gun.bd57d7"), 500, 14],
}
var _requested_mount := -1
var _mounted_gun := {}
var _turret_trigger := false
var _medic_trigger := false
var _world_input_epoch := 0
var _next_turret_shot := 0
var _last_turret_look := Vector2.ZERO
var _next_turret_aim := 0
var _build_target := -1
var _next_melee_ms := 0
var _package_target := -1
var _package_started := 0
var _use_hint := WorldActionHintScript.new()
var _next_trigger_ms := 0
var _aim := 0.0
var _move := Vector2.ZERO
var _next_input := 0
var _next_attack := 0
var _input_seq := 0
var _last_hp := -1
var _pan := Vector2(8, 8)
var _visual := Vector2.ZERO
var _visual_ready := false
var _client_pose := false
const WALK_SPEED_RATIO := 0.6
## Sprint ground speed over the base mover speed (the run clip keeps its playback rate).
const RUN_SPEED_RATIO := 1.3
## Ground-speed multiplier for this frame's step: RUN_SPEED_RATIO while sprinting, else 1.
var _gait_speed := 1.0
var _movement_scale := 1.0
var _surface_tile := Vector2i(-1, -1)
var _elevation := 0.0
var _climb_direction := 0
var _climb_elapsed := 0.0
var _walking_across := false
var _climb_origin := Vector2.ZERO
var _climb_target := Vector2.ZERO
var _climb_origin_height := 0.0
var _climb_target_height := 0.0
var _climb_entry := Vector2.ZERO
var _vault_step := Vector2i.ZERO
var _jump_elapsed := -1.0
var _stride_distance := 0.0
const WALK_STRIDE := 0.62
## Footstep sound spacing; the run spacing grows with RUN_SPEED_RATIO so the cadence still matches the run clip.
const RUN_STRIDE := 0.95 * RUN_SPEED_RATIO
var _climb_facing := Vector2.ZERO
var _camera_correction := Vector2.ZERO
## Terrain codes: the classic tile String, or a BakedWorldTiles for baked worlds.
var _terrain: Variant = ""
var _map_width := 0
var _map_height := 0
var _last_fire_damage_ms := 0
var _fire_tail_until_ms := 0
var _dog_suppressed := false
var _activity_minimap: ActivityMinimap
var _guardian_camera_focus := Vector2(-1, -1)
var _guardian_selection_start := Vector2(-1, -1)
var _selected_guardian_monsters: Array[int] = []
var _guardian_order_start := Vector2(-1, -1)
var _attack_move_armed := false
var _control_groups := {}
var _group_tap_index := -1
var _group_tap_ms := 0
var _last_monster_click_id := -1
var _last_monster_click_ms := 0
var _guardian_route_edit := {}
## RTS mode: Guardian in the top-down camera presses ` to free the cursor and
## command monsters StarCraft-style. See _handle_rts_input.
const RTS_PAN_SPEED := 1100.0
const RTS_EDGE := 6.0
const RTS_PICK_PIXELS := 30.0
var _rts_mode := false
var _rts_target := &""
var _rts_box_start := Vector2.INF
var _rts_middle_drag := false
var _rts_overlay: Control
var _building_blueprint := ""
var _displayed_placement: Dictionary = {}
var _building_quarter_turns := 0
var _building_snap := true
var _building_wheel_had_selection := false
var _next_medic_channel_ms := 0
var _activity_structure_completion := {}

# Same apex as before (about half a body height) with less extreme gravity,
# so jumps no longer snap up and down.
const JUMP_DURATION := 0.62
const SURFACE_EDGE := 0.20
const LEDGE_PROBE_DISTANCE := 0.95
const LEDGE_PROBE_STEP := 0.05
const LEDGE_FACE_ALIGNMENT := 0.85

const SNAP_DISTANCE := 0.45
const TELEPORT_DISTANCE := 2.0
const CORRECTION_SPEED := 9.0

func _ready() -> void:
	get_window().title = "PixDog"
	_recovery_timer.one_shot = true
	_recovery_timer.timeout.connect(_start_saved_retry)
	add_child(_recovery_timer)
	_lobby = LobbyScript.new()
	add_child(_lobby)
	_lobby.build()
	_lobby.start_requested.connect(_enter_from_lobby)
	_view = ViewScript.new()
	add_child(_view)
	_view.build()
	_view.marker.hide()
	_hud = HudScript.new()
	add_child(_hud)
	_health_bars = HealthBarsScript.new()
	_hud.add_child(_health_bars)
	_health_bars.build(_view)
	_hud.build()
	_hud.add_child(_combat_conditions)
	_hud.add_child(_resource_gains)
	_hud.add_child(_loot_panel)
	_loot_panel.transfer.connect(_use_item)
	_reticle.player_view = _view
	_hud.add_child(_reticle)
	_hud.add_child(_use_hint)
	_activity_minimap = ActivityMinimapScript.new()
	_hud.add_child(_activity_minimap)
	_activity_minimap.build()
	_activity_minimap.focus_requested.connect(_focus_guardian_camera)
	_rts_overlay = RtsOverlayScript.new()
	_rts_overlay.project = _view.world_to_screen
	_rts_overlay.hide()
	_hud.add_child(_rts_overlay)
	_hud.add_child(_network_sync_status)
	_hud.add_child(_first_match_guide)
	_skin_picker = SkinPickerScript.new()
	_hud.add_child(_skin_picker)
	_skin_picker.build()
	_skin_picker.visible = false
	_skin_picker.skin_chosen.connect(func(_skin: int) -> void: _audio.play_ui("menu_confirm"))
	_hud.visible = false
	_hud.connect_requested.connect(_on_connect_requested)
	_hud.reconnect_requested.connect(_reconnect)
	_hud.leave_requested.connect(_leave_match)
	_hud.buy_requested.connect(_buy)
	_hud.activity_action_requested.connect(_activity_action)
	_hud.blueprint_selected.connect(_select_building_blueprint)
	_hud.shop_exit_requested.connect(func() -> void: _send_type("shopToggle", {}))
	_hud.use_requested.connect(_use_item)
	_hud.bag.close_requested.connect(_close_bag)
	_hud.bag.select_slot_requested.connect(func(slot: int) -> void: _send_type("selectWeaponSlot", {"slot": slot}))
	_audio = AudioScript.new()
	add_child(_audio)
	_audio.build()
	_music = MusicScript.new()
	add_child(_music)
	_music.build()
	_lobby.visibility_changed.connect(_sync_music)
	_sync_music()
	_audio.set_world_impact_gate(func(point: Vector3, eye: Vector3) -> bool:
		return _view.combat_target_clear("", point + Vector3.UP * 0.9, point + Vector3.UP * 0.55, eye))
	_loot_panel.transfer_feedback.connect(_on_loot_feedback)
	_hud.bag.weapon_slot_feedback.connect(_on_weapon_slot_feedback)
	_view.monster_impact.connect(_audio.play_world_impact)
	_view.reload_beat.connect(_audio.play_combat)
	_view.combat_feedback().melee_swing.connect(_audio.play_melee_motion)
	_hud.activity_cue_requested.connect(_audio.play_ui)
	_predictor = PredictorScript.new()
	_menu = MenuScript.new()
	add_child(_menu)
	_menu.build()
	_key_bindings = _menu.key_bindings()
	_menu.bindings_changed.connect(_refresh_binding_labels)
	_refresh_binding_labels()
	_menu.apply_display_preferences()
	_first_match_guide.load_preferences(_menu.settings_path)
	_menu.leave_match_requested.connect(_leave_match)
	_menu.quit_requested.connect(_quit_game)
	_menu.cue_requested.connect(_audio.play_ui)
	_menu.settings_changed.connect(_apply_player_settings)
	_menu.mouse_sensitivity_changed.connect(_view.set_mouse_sensitivity)
	_menu.reduced_flashing_changed.connect(_set_reduced_flashing)
	_apply_player_settings(_menu.master_volume(), _menu.shake_scale())
	_view.set_mouse_sensitivity(_menu.mouse_sensitivity())
	_set_reduced_flashing(_menu.reduced_flashing())
	for panel in [_hud.bag, _loot_panel, _hud.shop_panel, _hud.activity_panel, _hud.build_wheel, _hud._diagnostics]:
		panel.visibility_changed.connect(_cancel_world_gestures)
	if _menu.has_signal("visibility_changed"):
		_menu.connect("visibility_changed", _cancel_world_gestures)
	get_window().focus_exited.connect(_on_world_focus_lost)
	get_window().focus_entered.connect(_refresh_binding_labels)
	if OS.get_environment("PIXELGAME_CANONICAL_DEV_LAUNCH") == "1":
		_enter_from_lobby.call_deferred(true)

func _enter_from_lobby(quick_preview := false) -> void:
	if _lobby == null or not _lobby.visible:
		return
	if _menu != null and _menu.visible:
		return
	if OS.get_environment("PIXELGAME_CANONICAL_DEV_LAUNCH") != "1":
		_lobby.show_entry_error(Locale.tr_key("status.please.open.the.client.from.pixelgamedevto.94b3e3"))
		return
	_lobby.visible = false
	_hud.visible = true
	_view.use_local_role(_lobby.selected_skin())
	_hud.set_player_skin(_lobby.selected_skin())
	_skin_picker.set_selected(_lobby.selected_skin())
	_sent_skin = -1
	var port_text := OS.get_environment("PIXELGAME_DEV_PORT")
	if port_text == "":
		port_text = "17660"
	var host := OS.get_environment("PIXELGAME_DEV_ADDR")
	if host == "":
		host = "127.0.0.1"
	var key := OS.get_environment("PIXELGAME_DEV_KEY")
	if key == "":
		key = _key
	var world_id := OS.get_environment("PIXELGAME_WORLD")
	if world_id == "":
		world_id = "map_20260731_121503"
	_attack = OS.get_environment("PIXELGAME_ATTACK") == "1"
	_fire_drill = OS.get_environment("PIXELGAME_FIRE_DRILL") == "1"
	_drill_strafe = OS.get_environment("PIXELGAME_DRILL_STRAFE") == "1"
	_frame_showcase_on_entry = quick_preview
	_aim = float(OS.get_environment("PIXELGAME_AIM"))
	_move = Vector2(float(OS.get_environment("PIXELGAME_MOVE_X")), float(OS.get_environment("PIXELGAME_MOVE_Y")))
	_begin(host, int(port_text), key, world_id)

func _leave_match() -> void:
	_reset_recovery()
	if _world_ready and _player_id != "" and _link != null:
		_send_type("leaveRoom", {})
	if _link != null:
		_link.close()
		_link.queue_free()
		_link = null
	_player_id = ""
	_gold = 0
	_satiety = 0
	_command_seq = 0
	_tick = 0
	_spawn_sent = false
	_map_ready = false
	_world_ready = false
	_retrying = false
	_spawn_confirmed = false
	_input_seq = 0
	_visual = Vector2.ZERO
	_clear_world_presentation()
	_hud.clear_connection_state()
	_hud.set_status(Locale.tr_key("hud.not.connected.f2f3e9"))
	_hud.visible = false
	_lobby.visible = true

func _sync_music() -> void:
	if _music != null and _lobby != null:
		_music.play(&"lobby" if _lobby.visible else &"match")

func _quit_game() -> void:
	get_tree().quit()

func _apply_player_settings(_master_volume: float, shake_scale: float) -> void:
	_view.combat_feedback().shake_scale = shake_scale

func _set_reduced_flashing(enabled: bool) -> void:
	_view.combat_feedback().reduced_flashing = enabled
	_combat_conditions.reduced_flashing = enabled
	_hud.set_reduced_flashing(enabled)

func _refresh_binding_labels() -> void:
	_interact_key = _key_bindings.label(&"interact")
	_reload_key = _key_bindings.label(&"reload")
	var inventory_key: String = _key_bindings.label(&"inventory")
	var movement: String = _key_bindings.movement_label()
	var jump: String = _key_bindings.label(&"jump")
	var sprint: String = _key_bindings.label(&"sprint")
	var slots: Array[String] = _key_bindings.weapon_slot_labels()
	_hud.set_binding_labels(movement, _interact_key, _reload_key, inventory_key, jump, sprint, slots)
	_loot_panel.set_interact_key(_interact_key)
	_first_match_guide.set_binding_labels(movement, _interact_key, _reload_key, inventory_key, jump, sprint, slots)

func _bound_action(event: InputEvent, action: StringName) -> bool:
	return event is InputEventKey and _key_bindings.matches(action, event)

func _process(_delta: float) -> void:
	_hud.set_top_down(_view.first_person and _view.top_down_view)
	if not _hud.visible or not _world_ready or _world_sync_delayed:
		_combat_conditions.refresh(false, 0)
		_first_match_guide.update_context(0.0, false, true, false)
		return
	if _shop_pose_sync_tick >= 0:
		_combat_conditions.refresh(false, 0)
		_held_fire_weapon = ""
		_hud.shop_prompt.hide()
		_first_match_guide.update_context(0.0, false, true, false)
		_use_hint.clear_hint()
		_update_battle_indicators(false, false)
		return
	if _hud.build_wheel.visible and (not _has_engineer_build_mode() or _hp <= 0 or _inside or _player_id.is_empty() or _hud._activity_state.is_empty() or _menu.visible or not get_window().has_focus()):
		_hud.hide_build_wheel()
	# Putting the build tool away hides the preview but keeps the chosen blueprint:
	# switching back to slot 2 resumes placing it (see _active_blueprint).
	if not _has_engineer_build_mode() and not _displayed_placement.is_empty():
		_displayed_placement = {}
		_view.hide_build_preview()
	if _view.free_look and (_hp <= 0 or _player_id.is_empty() or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED or not get_window().has_focus()):
		_view.set_free_look(false)
	if _fire_drill:
		_run_fire_drill()
	if _held_fire_weapon != "" and not _fire_drill and (not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or not get_window().has_focus() or _weapon != _held_fire_weapon or _hp <= 0 or _inside or _dog_suppressed or _climb_direction != 0 or not _active_blueprint().is_empty()):
		_held_fire_weapon = ""
	var ui_open := _world_modal_open()
	var can_receive_world_input := not ui_open and _world_input_has_focus()
	_view.combat_feedback().set_numbers_visible(can_receive_world_input)
	if _view.first_person:
		var world_mouse := Input.MOUSE_MODE_CONFINED if _rts_mode else Input.MOUSE_MODE_CAPTURED
		Input.mouse_mode = world_mouse if can_receive_world_input else Input.MOUSE_MODE_VISIBLE
	var battle_hud := _phase == "Alive" and _hp > 0 and not _inside and can_receive_world_input
	_combat_conditions.refresh(battle_hud, Time.get_ticks_msec())
	_first_match_guide.reserve_vitals_space(_combat_conditions.reservation())
	var guide_allowed := _phase == "Alive" and _hp > 0 and _mounted_gun.is_empty() and not _is_local_guardian(_hud._activity_state)
	var guide_blocked: bool = not battle_hud or _dog_suppressed or _climb_direction != 0 or _hud.gameplay_notice_visible()
	guide_blocked = guide_blocked or (_combat_conditions.visible and get_viewport().get_visible_rect().size.y < 435.0)
	var magazine: Vector2 = ViewScript.SoldierPose.RELOAD.get(_weapon, Vector2.ZERO)
	_first_match_guide.update_context(_delta, guide_allowed, guide_blocked, _reserve > 0 and magazine != Vector2.ZERO)
	_hud.shop_prompt.visible = can_receive_world_input and not _first_match_guide.visible and not _rts_mode
	var interact := false
	if not can_receive_world_input:
		_view.set_free_look(false)
		_held_fire_weapon = ""
		_build_target = -1
		_package_target = -1
		_turret_trigger = false
		_medic_trigger = false
		_use_hint.clear_hint()
	elif _hp > 0:
		_tick_world_interactions()
		interact = _update_use_hint()
	else:
		_use_hint.clear_hint()
	_update_battle_indicators(battle_hud, interact)
	_view.set_build_beam(_build_target if _weapon == BUILD_TOOL and _hp > 0 else -1)
	_update_deployment_preview(_delta, can_receive_world_input)
	if _dog_suppressed:
		if _visual_ready:
			_view.set_local_player_motion(Vector2.ZERO)
		return
	if _client_pose and _link != null and _player_id != "":
		var bounds := Vector2i(_map_width, _map_height)
		var reports := _combat.step(_delta, _terrain, bounds, _actors, _cells, _shops, _player_id, _view)
		var impact_details := _combat.take_impact_details()
		if not reports.is_empty():
			var feedback_reports := reports.filter(func(report: Dictionary) -> bool: return not _is_protected_hit_feedback(report))
			var visible_impacts := {}
			for report in feedback_reports:
				var shot := str(report.get("shot", ""))
				if impact_details.has(shot):
					visible_impacts[shot] = impact_details[shot]
			var hit_damage := _view.present_hits(feedback_reports, visible_impacts)
			_view.combat_feedback().present_surface_contacts(visible_impacts, _view)
			if hit_damage > 0:
				_audio.play_combat("heavy_hit" if hit_damage >= 50 else "hit")
		for report in reports:
			_send_type("clientImpact", report)
		var owned_shots := _combat.points()
		var shots := _remote_shots.duplicate()
		shots.merge(owned_shots)
		_view.show_projectiles(shots, Time.get_ticks_msec(), _combat.velocities())
	# The build wheel is the one panel the player can walk with: movement keeps
	# running under it (aim, fire and world clicks stay with the wheel).
	var walk_under_wheel := not can_receive_world_input and _build_wheel_only_open() and _world_input_has_focus()
	if not can_receive_world_input and not walk_under_wheel:
		return
	if _link == null or _player_id == "":
		return
	if _dog_suppressed:
		_hud.set_status(Locale.tr_key("status.you.are.being.suppressed.by.the.robot.dog.5c6e59"))
		get_viewport().set_input_as_handled()
		return
	if _hp <= 0:
		return
	var now := Time.get_ticks_msec()
	if not _mounted_gun.is_empty():
		_operate_turret(now)
	var move := Vector2.ZERO if not _mounted_gun.is_empty() else _read_movement()
	var step := move
	if step.length() > 1.0:
		step = step.normalized()
	var running := step != Vector2.ZERO and InputScript.read_sprint(_key_bindings)
	var travel := step if running else step * WALK_SPEED_RATIO
	_gait_speed = RUN_SPEED_RATIO if running else 1.0
	if _visual_ready:
		var before := _visual
		_flat_lift.terrain = _view.get("_flat_terrain")
		var lift_point: Variant = _flat_lift.update(_visual, _delta) if _climb_direction == 0 and _jump_elapsed < 0.0 and not _inside else null
		if lift_point is Vector2:
			_visual = lift_point
			step = Vector2.ZERO
			travel = Vector2.ZERO
			running = false
		else:
			_move_player(travel, _delta)
		if travel != Vector2.ZERO:
			_first_match_guide.note_motion(before.distance_to(_visual))
		_advance_footsteps(before.distance_to(_visual), running)
		_camera_correction = _camera_correction.lerp(Vector2.ZERO, 1.0 - exp(-CORRECTION_SPEED * _delta))
		_view.place(_local_draw_point())
		if _climb_direction != 0 and not _walking_across:
			_view.set_local_climb(_climb_direction, _climb_facing, ViewScript.CharacterArt.climb_up_duration(absf(_climb_target_height - _climb_origin_height)))
		else:
			var pace := _movement_scale
			if not running:
				pace *= _view.local_walk_pace()
			if travel != Vector2.ZERO:
				pace *= _activity_ground_movement_factor(travel, _delta)
			_view.set_local_player_motion(step, running, pace)
	_update_guardian_camera(_delta)
	_update_rts(_delta, can_receive_world_input)
	if not walk_under_wheel:
		_aim = _mouse_aim()
		_update_build_preview()
		if _held_fire_weapon != "" and _mag > 0:
			_fire_trigger(now)
	if now >= _next_input:
		_input_seq += 1
		if _client_pose:
			_last_pose = {
				"x": _visual.x,
				"y": _visual.y,
				"aim": _aim,
				"inside": _inside,
				"running": running,
				"moving": step != Vector2.ZERO or _climb_direction != 0 or _jump_elapsed >= 0.0,
				"elevation": _elevation,
				"climb": 0 if _walking_across else _climb_direction,
				"inputSeq": _input_seq,
			}
			_send_type("clientPose", _last_pose)
		else:
			_predictor.note_input(_input_seq, travel, 0.05)
			_send_type("input", {"moveX": travel.x, "moveY": travel.y, "aim": _aim, "inputSeq": _input_seq})
		_next_input = now + 50
	if not _mounted_gun.is_empty() or _hud.build_wheel.visible:
		return
	if _attack and now >= _next_attack:
		_send_attack()
		_next_attack = now + 1000
	if _weapon == "activity_medic_heal_pistol" and _medic_trigger and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) and now >= _next_medic_channel_ms:
		_medic_heal_under_cursor()
		_next_medic_channel_ms = now + 250

## Only the build wheel is up (no menu, bag, loot, shop, activity panel or diagnostics).
func _build_wheel_only_open() -> bool:
	return _hud.build_wheel.visible and not (_menu.visible or _hud.diagnostics_visible() or _hud.activity_panel.visible or _hud.shop_panel.visible or _bag or _loot_panel.visible)

func _world_modal_open() -> bool:
	return _menu.visible or _hud.diagnostics_visible() or _hud.activity_panel.visible or _hud.shop_panel.visible or _bag or _loot_panel.visible or _hud.build_wheel.visible

func _world_input_has_focus() -> bool:
	return _fire_drill or get_window().has_focus()

func _world_pointer_is_captured() -> bool:
	return Input.mouse_mode == Input.MOUSE_MODE_CAPTURED

func _world_pointer_waits_for_capture(event: InputEvent) -> bool:
	return event is InputEventMouseButton and event.pressed and _view.first_person and not _rts_mode and not _world_pointer_is_captured()

func _cancel_world_gestures() -> void:
	_world_input_epoch += 1
	_view.combat_feedback().cancel_melee_trail()
	_combat_conditions.refresh(false, 0)
	_held_fire_weapon = ""
	_build_target = -1
	_package_target = -1
	_turret_trigger = false
	_medic_trigger = false
	_guardian_selection_start = Vector2(-1, -1)
	_guardian_order_start = Vector2(-1, -1)
	_guardian_route_edit.clear()
	_attack_move_armed = false
	_view.set_free_look(false)

func _on_world_focus_lost() -> void:
	_cancel_world_gestures()
	_key_bindings.clear_fallback_holds()
	_hud.hide_build_wheel()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _on_world_sync_delayed(delayed: bool) -> void:
	_world_sync_delayed = delayed
	_network_sync_status.visible = delayed
	if not delayed:
		_hud.show_action_notice(Locale.tr_key("status.battlefield.sync.has.been.restored.9ffde2"), &"network_sync")
		return
	_cancel_world_gestures()
	_hud.hide_build_wheel()
	_hud.activity_panel.hide()
	_close_bag()
	_loot_panel.dismiss()
	if _hud.shop_panel.visible:
		_hud.shop_panel.toggle_counter()
	_hud.shop_prompt.hide()
	_first_match_guide.update_context(0.0, false, true, false)
	_view.combat_feedback().set_numbers_visible(false)
	if _visual_ready:
		_view.set_local_player_motion(Vector2.ZERO)
	_update_battle_indicators(false, false)
	_use_hint.clear_hint()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _update_deployment_preview(delta: float, can_interact: bool) -> void:
	if _phase not in ["Selecting", "Countdown"]:
		return
	if not can_interact:
		_view.hide_spawn_preview()
		_hud.show_spawn_candidate("")
		return
	if _phase == "Countdown":
		_view.show_spawn_preview(_deployment_tile, "confirmed")
		return
	if _hud.spawn_request_pending():
		_view.show_spawn_preview(_deployment_tile, "pending")
		return
	var direction := Vector2.ZERO if _dev_flying() else InputScript.read_move(_key_bindings).limit_length(1.0)
	if direction != Vector2.ZERO:
		_pan += direction * DEPLOYMENT_PAN_SPEED * delta
		_pan = _pan.clamp(Vector2(0.5, 0.5), Vector2(_map_width - 0.5, _map_height - 0.5))
		_view.place(ConfigScript.tile_to_world(_pan.x, _pan.y))
	if Time.get_ticks_msec() < _deployment_rejected_until:
		_view.show_spawn_preview(_deployment_tile, "blocked")
		_hud.show_spawn_candidate("")
		return
	_deployment_tile = NO_DEPLOYMENT_TILE
	var tile := _view.spawn_tile_at(get_viewport().get_mouse_position())
	var state := _view.spawn_preview_status(tile, _cells, _actors, _player_id, _shops)
	_hud.show_spawn_candidate("open" if state == "valid" else state if not state.is_empty() else "unknown")
	if state.is_empty():
		_view.hide_spawn_preview()
	else:
		_view.show_spawn_preview(tile, state)

func _request_spawn(screen: Vector2) -> void:
	if not _map_ready or _phase != "Selecting" or _hud.spawn_request_pending():
		return
	var tile := _view.spawn_tile_at(screen)
	if tile.x < 0 or tile.y < 0 or tile.x >= _map_width or tile.y >= _map_height:
		_hud.show_spawn_rejected(Locale.tr_key("status.please.select.an.empty.space.within.the.ma.7f6b3d"))
		return
	_deployment_tile = tile
	_deployment_rejected_until = 0
	_errors.clear()
	_hud.show_spawn_pending()
	_view.show_spawn_preview(tile, "pending")
	# The character picked on the respawn panel travels with the spawn click.
	if _skin_picker.selected != _sent_skin:
		_sent_skin = _skin_picker.selected
		_send_type("chooseSkin", {"skin": _sent_skin})
	_view.use_local_role(_skin_picker.selected)
	_hud.set_player_skin(_skin_picker.selected)
	_send_type("selectSpawn", {"x": tile.x, "y": tile.y})

func _mark_rejected_deployment() -> void:
	if _deployment_tile != NO_DEPLOYMENT_TILE:
		_deployment_rejected_until = Time.get_ticks_msec() + DEPLOYMENT_REJECTED_MS

func _finish_deployment() -> void:
	_deployment_tile = NO_DEPLOYMENT_TILE
	_deployment_rejected_until = 0
	_view.hide_spawn_preview()

func _handle_local_down(server_pos: Vector2) -> void:
	_recovering_from_death = true
	_view.show_local_fall()
	_pan = server_pos
	_held_fire_weapon = ""
	_build_target = -1
	_package_target = -1
	_turret_trigger = false
	_guardian_selection_start = Vector2(-1, -1)
	_guardian_order_start = Vector2(-1, -1)
	_guardian_camera_focus = Vector2(-1, -1)
	_guardian_route_edit.clear()
	_attack_move_armed = false
	_building_blueprint = ""
	_displayed_placement.clear()
	_hud.hide_build_wheel()
	_view.hide_build_preview()
	_hud.activity_panel.hide()
	_close_bag()
	_loot_panel.dismiss()
	_hud.bag.clear_selection_feedback()
	_resource_gains.clear()

func _read_movement() -> Vector2:
	if _dev_flying():
		# The fly camera owns WASD; the character holds still.
		return Vector2.ZERO
	if _rts_mode:
		# RTS mode: the body stands still; A/S/H/M/P are commands, not movement.
		return Vector2.ZERO
	if _drill_strafe:
		return Vector2.RIGHT.rotated(-_view.first_person_yaw) * (1.0 if int(Time.get_ticks_msec() / 1200) % 2 == 0 else -1.0)
	var direction := InputScript.read_move(_key_bindings)
	if _view.first_person and _view.top_down_view and _view.mounted_id < 0:
		# Top-down moves along fixed screen axes (W = screen up) while the body
		# turns toward the cursor, the standard twin-stick convention.
		return direction
	if _view.first_person:
		return direction.rotated(-_view.first_person_yaw)
	return _move if direction == Vector2.ZERO else direction

## Squad roster for the HUD: activity participants who are not guardians.
## Health is only shown for players currently in this client's vision.
func _squad_rows(activity: Variant, caps: Dictionary) -> Array:
	var rows: Array = []
	if not (activity is Dictionary) or (activity as Dictionary).is_empty():
		return rows
	var guardians := {}
	for guardian in activity.get("guardians", []):
		guardians[str(guardian.get("playerId", ""))] = true
	for id in caps.keys():
		var player_id := str(id)
		if guardians.has(player_id):
			continue
		var hp := -1
		if player_id == _player_id:
			hp = _hp
		elif _actors.has(player_id):
			hp = int((_actors[player_id] as Dictionary).get("hp", -1))
		var shown := player_id
		if shown.begins_with("dev-"):
			shown = "Player-" + shown.substr(4, 4).to_upper()
		elif shown.length() > 14:
			shown = shown.substr(0, 14)
		rows.append({"id": player_id, "name": shown, "hp": hp, "maxHp": int(caps.get(id, 100)), "local": player_id == _player_id})
	return rows

func _is_local_guardian(activity: Dictionary) -> bool:
	for guardian in activity.get("guardians", []):
		if str(guardian.get("playerId", "")) == _player_id:
			return true
	return false

func _is_protected_hit_feedback(report: Dictionary) -> bool:
	var activity: Dictionary = _hud._activity_state
	if activity.get("phase", "") == "globalCeasefire":
		return true
	var target_id := str(report.get("target", ""))
	if target_id.is_empty():
		return false
	return not _is_local_guardian(activity) and ActivityHitFeedback.implies_protected_contact(
		activity, _actors.get(target_id, {}), report.get("path", [])
	)

func _camera_focus_point() -> Vector2:
	return _visual if _guardian_camera_focus.x < 0 else _guardian_camera_focus

func _focus_guardian_camera(tile: Vector2) -> void:
	if _rts_mode:
		_view.focus_rts_tile(tile)
		return
	if _view.first_person:
		return
	var activity: Dictionary = _hud._activity_state
	if activity.is_empty() or not _is_local_guardian(activity):
		return
	_guardian_camera_focus = Vector2(
		clampf(tile.x, 0.0, float(maxi(0, _map_width - 1))),
		clampf(tile.y, 0.0, float(maxi(0, _map_height - 1)))
	)
	_view.focus_camera(_guardian_camera_focus)
	_activity_minimap.show_state(Vector2i(_map_width, _map_height), activity, _visual, _guardian_camera_focus, true)

func _update_guardian_camera(delta: float) -> void:
	if _view.first_person:
		return
	var activity: Dictionary = _hud._activity_state
	if activity.is_empty() or not _is_local_guardian(activity) or _activity_minimap == null:
		return
	var pointer := get_viewport().get_mouse_position()
	if _activity_minimap.visible and _activity_minimap.get_global_rect().has_point(pointer):
		return
	var size := get_viewport().get_visible_rect().size
	# The camera looks toward +tile y, and world +x sits on the left of the
	# screen, matching WASD. Edge pan follows that screen direction.
	var direction := Vector2.ZERO
	if pointer.x <= 100.0:
		direction.x += 1.0 - pointer.x / 100.0
	elif pointer.x >= size.x - 100.0:
		direction.x -= 1.0 - (size.x - pointer.x) / 100.0
	if pointer.y <= 100.0:
		direction.y += 1.0 - pointer.y / 100.0
	elif pointer.y >= size.y - 100.0:
		direction.y -= 1.0 - (size.y - pointer.y) / 100.0
	if direction == Vector2.ZERO:
		return
	var origin := _visual if _guardian_camera_focus.x < 0 else _guardian_camera_focus
	_focus_guardian_camera(origin + direction.normalized() * 12.0 * delta)

func _selected_or_owned_monsters(activity: Dictionary) -> Array:
	var owned := []
	for monster in activity.get("monsters", []):
		if str(monster.get("ownerId", "")) == _player_id and int(monster.get("hp", 0)) > 0:
			owned.append(int(monster.get("id", 0)))
	if _selected_guardian_monsters.is_empty():
		return owned
	var selected := []
	for id in owned:
		if _selected_guardian_monsters.has(id):
			selected.append(id)
	return selected if not selected.is_empty() else owned

func _sync_guardian_selection() -> void:
	_view.set_selected_monsters(_selected_guardian_monsters)
	if not _hud._activity_state.is_empty():
		_view.show_activity(_hud._activity_state)

func _report_guardian_selection() -> void:
	_sync_guardian_selection()
	if _selected_guardian_monsters.is_empty():
		_hud.set_status(Locale.tr_key("status.no.allied.monsters.selected.the.command.wi.d2d12a"))
	else:
		_hud.set_status(Locale.tr_key("status.of.your.own.monsters.have.been.selected.fb41e0") % _selected_guardian_monsters.size())

func _monster_on_screen(monster: Dictionary) -> bool:
	var camera := _view.get_node_or_null("TEMPORARY_CAMERA") as Camera3D
	if camera == null:
		return true
	var world: Vector3 = _view.monster_world(int(monster.get("id", -1)), Vector3(float(monster.get("x", 0)) + 0.5, 1.0, float(monster.get("y", 0)) + 0.5))
	if camera.is_position_behind(world):
		return false
	return get_viewport().get_visible_rect().has_point(camera.unproject_position(world))

func _monster_at(screen: Vector2) -> Dictionary:
	var activity: Dictionary = _hud._activity_state
	var ground: Vector3 = _view.ground_point(screen)
	var best := {}
	var best_distance := 1.25
	for monster in activity.get("monsters", []):
		if str(monster.get("ownerId", "")) != _player_id or int(monster.get("hp", 0)) <= 0:
			continue
		var point: Vector3 = _view.monster_world(int(monster.get("id", -1)), Vector3(float(monster.get("x", 0)) + 0.5, 1.0, float(monster.get("y", 0)) + 0.5))
		var distance := Vector2(ground.x, ground.z).distance_to(Vector2(point.x, point.z))
		if distance < best_distance:
			best_distance = distance
			best = monster
	return best

func _enemy_at(tile: Vector2i) -> String:
	for actor_id in _actors.keys():
		if str(actor_id) == _player_id or _is_local_guardian_id(str(actor_id)):
			continue
		var actor: Dictionary = _actors[actor_id]
		if int(actor.get("hp", 0)) <= 0:
			continue
		if int(floor(float(actor.get("x", 0.0)))) == tile.x and int(floor(float(actor.get("y", 0.0)))) == tile.y:
			return str(actor_id)
	return ""

func _is_local_guardian_id(player_id: String) -> bool:
	for guardian in _hud._activity_state.get("guardians", []):
		if str(guardian.get("playerId", "")) == player_id:
			return true
	return false

func _structure_at(tile: Vector2i) -> int:
	for structure in _hud._activity_state.get("structures", []):
		if int(structure.get("hp", 0)) <= 0:
			continue
		var kind := str(structure.get("kind", ""))
		var span := 2 if kind in ["closeDefenseGun", "armorPiercingCannon"] else 1
		var x := int(structure.get("x", -999))
		var y := int(structure.get("y", -999))
		if tile.x >= x and tile.x < x + span and tile.y >= y and tile.y < y + span:
			return int(structure.get("id", -1))
	return -1

func _click_hits_ship(tile: Vector2i) -> bool:
	var activity: Dictionary = _hud._activity_state
	return absi(tile.x - int(activity.get("shipX", -999))) <= 1 and absi(tile.y - int(activity.get("shipY", -999))) <= 1

func _select_guardian_monsters(from_screen: Vector2, to_screen: Vector2, additive := false) -> void:
	var activity: Dictionary = _hud._activity_state
	if activity.is_empty() or not _is_local_guardian(activity):
		return
	var a: Vector2i = _view.tile_at(from_screen)
	var b: Vector2i = _view.tile_at(to_screen)
	var left := mini(a.x, b.x)
	var right := maxi(a.x, b.x)
	var top := mini(a.y, b.y)
	var bottom := maxi(a.y, b.y)
	if not additive:
		_selected_guardian_monsters.clear()
	for monster in activity.get("monsters", []):
		if str(monster.get("ownerId", "")) != _player_id or int(monster.get("hp", 0)) <= 0:
			continue
		var point: Vector3 = _view.monster_world(int(monster.get("id", -1)), Vector3(float(monster.get("x", 0)) + 0.5, 1.0, float(monster.get("y", 0)) + 0.5))
		var x := int(floor(point.x))
		var y := int(floor(point.z))
		if x >= left and x <= right and y >= top and y <= bottom:
			var id := int(monster.get("id", 0))
			if not _selected_guardian_monsters.has(id):
				_selected_guardian_monsters.append(id)
	_report_guardian_selection()

func _toggle_guardian_monster(id: int) -> void:
	if _selected_guardian_monsters.has(id):
		_selected_guardian_monsters.erase(id)
	else:
		_selected_guardian_monsters.append(id)
	_report_guardian_selection()

func _select_visible_kind(kind: String) -> void:
	var activity: Dictionary = _hud._activity_state
	_selected_guardian_monsters.clear()
	for monster in activity.get("monsters", []):
		if str(monster.get("ownerId", "")) != _player_id or int(monster.get("hp", 0)) <= 0:
			continue
		if str(monster.get("kind", "")) != kind or not _monster_on_screen(monster):
			continue
		_selected_guardian_monsters.append(int(monster.get("id", 0)))
	_report_guardian_selection()

func _apply_guardian_click(from_screen: Vector2, to_screen: Vector2, additive: bool) -> bool:
	if from_screen.distance_to(to_screen) >= 8.0:
		_select_guardian_monsters(from_screen, to_screen, additive)
		return true
	var monster := _monster_at(to_screen)
	if monster.is_empty():
		_last_monster_click_id = -1
		if additive:
			return true
		_selected_guardian_monsters.clear()
		_sync_guardian_selection()
		return false
	var id := int(monster.get("id", 0))
	var now := Time.get_ticks_msec()
	if not additive and id == _last_monster_click_id and now - _last_monster_click_ms <= 350:
		_select_visible_kind(str(monster.get("kind", "")))
	elif additive:
		_toggle_guardian_monster(id)
	else:
		_selected_guardian_monsters = [id] as Array[int]
		_report_guardian_selection()
	_last_monster_click_id = id
	_last_monster_click_ms = now
	return true

func _issue_guardian_order(kind: String, from_screen: Vector2, to_screen: Vector2 = Vector2(-1, -1), target_id := "", structure_id := -1) -> void:
	var activity: Dictionary = _hud._activity_state
	var ids := _selected_or_owned_monsters(activity)
	if ids.is_empty():
		_hud.set_status(Locale.tr_key("status.there.are.currently.no.friendly.monsters.t.41f780"))
		return
	var start_tile: Vector2i = _view.tile_at(from_screen)
	var end_tile: Vector2i = start_tile if to_screen.x < 0 else _view.tile_at(to_screen)
	var payload := {"monsterIds": ids, "x": end_tile.x, "y": end_tile.y}
	match kind:
		"waypoint":
			payload["x"] = start_tile.x
			payload["y"] = start_tile.y
			payload["holdMs"] = 0
			_send_type("activityMonsterWaypoint", payload)
			_hud.set_status(Locale.tr_key("status.waypoint.added.95b83b"))
		"area":
			payload["x"] = int((start_tile.x + end_tile.x) / 2)
			payload["y"] = int((start_tile.y + end_tile.y) / 2)
			payload["halfExtent"] = clampi(maxi(absi(start_tile.x - end_tile.x), absi(start_tile.y - end_tile.y)) / 2, 1, 10)
			_send_type("activityMonsterAttackArea", payload)
			_hud.set_status(Locale.tr_key("status.attack.zone.has.been.set.da06df"))
		"attackMove":
			payload["order"] = "attackMove"
			_send_type("activityMonsterCommand", payload)
			_hud.set_status(Locale.tr_key("status.attack.and.advance.to.ee07ab") % [end_tile.x, end_tile.y])
		"attackPlayer":
			payload["order"] = "attackPlayer"
			payload["targetId"] = target_id
			_send_type("activityMonsterCommand", payload)
			_hud.set_status(Locale.tr_key("status.an.order.has.been.given.to.attack.this.ene.1ccd67"))
		"attackStructure":
			payload["order"] = "attackStructure"
			payload["structureId"] = structure_id
			_send_type("activityMonsterCommand", payload)
			_hud.set_status(Locale.tr_key("status.an.order.has.been.given.to.attack.this.for.f425fe"))
		"stop":
			payload["order"] = "stop"
			_send_type("activityMonsterCommand", payload)
			_hud.set_status(Locale.tr_key("status.stopped.nearby.enemies.will.be.pursued.2c91ab"))
		"hold":
			payload["order"] = "hold"
			_send_type("activityMonsterCommand", payload)
			_hud.set_status(Locale.tr_key("status.stand.your.ground.and.only.attack.enemies.786bee"))
		_:
			payload["order"] = "move"
			_send_type("activityMonsterCommand", payload)
			_hud.set_status(Locale.tr_key("status.ordered.to.move.to.6d7dcf") % [end_tile.x, end_tile.y])

func _order_at_cursor(kind_screen: Vector2) -> void:
	var tile: Vector2i = _view.tile_at(kind_screen)
	var enemy := _enemy_at(tile)
	var structure := _structure_at(tile)
	if enemy != "":
		_issue_guardian_order("attackPlayer", kind_screen, kind_screen, enemy)
	elif structure >= 0:
		_issue_guardian_order("attackStructure", kind_screen, kind_screen, "", structure)
	elif _click_hits_ship(tile):
		_issue_guardian_order("move", kind_screen, kind_screen)
		_hud.set_status(Locale.tr_key("status.an.attack.on.the.starship.has.been.ordered.ffa55a"))
	else:
		_issue_guardian_order("move", kind_screen, kind_screen)

func _assign_control_group(index: int) -> void:
	if _selected_guardian_monsters.is_empty():
		_hud.set_status(Locale.tr_key("status.first.select.your.own.monsters.then.press.410b2f"))
		return
	_control_groups[index] = _selected_guardian_monsters.duplicate()
	_hud.set_status(Locale.tr_key("status.group.has.been.saved.with.a.total.of.items.5f0d7c") % [index, _selected_guardian_monsters.size()])

func _recall_control_group(index: int) -> void:
	var activity: Dictionary = _hud._activity_state
	var stored: Array = _control_groups.get(index, [])
	var alive: Array[int] = []
	var sum := Vector2.ZERO
	for monster in activity.get("monsters", []):
		var id := int(monster.get("id", 0))
		if not stored.has(id) or str(monster.get("ownerId", "")) != _player_id or int(monster.get("hp", 0)) <= 0:
			continue
		alive.append(id)
		sum += Vector2(float(monster.get("x", 0)), float(monster.get("y", 0)))
	_selected_guardian_monsters = alive
	_report_guardian_selection()
	var now := Time.get_ticks_msec()
	if _group_tap_index == index and now - _group_tap_ms <= 400 and not alive.is_empty():
		_focus_guardian_camera(sum / float(alive.size()))
	_group_tap_index = index
	_group_tap_ms = now

## Guardian commands (select, order, A/S/H, groups, Space to re-centre) belong to
## the released cursor. With the cursor locked the guardian is an ordinary player:
## WASD, Space, LMB and RMB drive the body and the weapon (Leader 03 by default).
func _guardian_commands_active(activity: Dictionary) -> bool:
	return not activity.is_empty() and _is_local_guardian(activity) and not _world_pointer_is_captured()

func _guardian_command_key(key: InputEventKey) -> bool:
	var activity: Dictionary = _hud._activity_state
	if not _guardian_commands_active(activity):
		return false
	if key.keycode == KEY_ESCAPE and _attack_move_armed:
		_attack_move_armed = false
		_hud.set_status(Locale.tr_key("status.attack.advance.canceled.690057"))
		return true
	if key.keycode == KEY_A and not key.ctrl_pressed and not key.alt_pressed:
		_attack_move_armed = not _attack_move_armed
		if _attack_move_armed:
			_hud.set_status(Locale.tr_key("status.attack.and.advance.left.click.on.the.groun.6c59df"))
		else:
			_hud.set_status(Locale.tr_key("status.attack.advance.canceled.690057"))
		return true
	if key.keycode == KEY_S and not key.ctrl_pressed:
		_attack_move_armed = false
		_issue_guardian_order("stop", get_viewport().get_mouse_position())
		return true
	if key.keycode == KEY_H and not key.ctrl_pressed:
		_attack_move_armed = false
		_issue_guardian_order("hold", get_viewport().get_mouse_position())
		return true
	var index: int = _key_bindings.guardian_group_number(key)
	if index > 0:
		if key.ctrl_pressed:
			_assign_control_group(index)
			return true
		if _control_groups.has(index):
			_recall_control_group(index)
			return true
	return false

## --- RTS mode -------------------------------------------------------------
## A Guardian in the top-down camera presses ` (backquote) to release the cursor
## and command monsters the StarCraft way; ` again restores mouse-locked play.
## The body stands still meanwhile. Camera switching (F5/F6) is untouched and
## still needs the locked cursor, so it works once ` has been pressed again.
##   LMB click / drag box: select (Shift add/toggle, Ctrl or double-click: same kind on screen)
##   RMB: smart order (enemy / structure: attack, ground: move; Shift+RMB: queue a move)
##   A / M / P then LMB: attack(-move) / move / patrol (Shift keeps the command armed; RMB or Esc cancels)
##   S stop, H hold, F2 whole army, Ctrl+# set group, # select, ## centre, Shift+# add, Alt+# steal
##   Camera: screen edge, arrow keys, middle-drag, minimap click; Space / Backspace centre on the body
func _rts_allowed() -> bool:
	return _view != null and _view._top_down_active() and _hp > 0 and not _inside and _is_local_guardian(_hud._activity_state)

func _set_rts_mode(enabled: bool) -> void:
	if enabled == _rts_mode:
		return
	if not enabled:
		# Hand the aim cursor back at the spot the OS cursor was left at.
		var resume := get_viewport().get_mouse_position()
		_view.set_rts_mode(false)
		_view._top_down_cursor = resume
	_rts_mode = enabled
	_rts_target = &""
	_rts_box_start = Vector2.INF
	_rts_middle_drag = false
	_held_fire_weapon = ""
	_attack_move_armed = false
	# Releasing the cursor stops everything the body was doing at once.
	_build_target = -1
	_package_target = -1
	_medic_trigger = false
	_turret_trigger = false
	_guardian_selection_start = Vector2(-1, -1)
	_guardian_order_start = Vector2(-1, -1)
	_rts_overlay.clear_all()
	_rts_overlay.visible = enabled
	if enabled:
		var cursor: Vector2 = _view.reticle_position(get_viewport().get_visible_rect().size * 0.5)
		_view.set_rts_mode(true)
		Input.mouse_mode = Input.MOUSE_MODE_CONFINED
		Input.warp_mouse(cursor)
		_hud.set_status(Locale.tr_key("rts.status.on"))
	else:
		_hud.set_status(Locale.tr_key("rts.status.off"))
	_rts_refresh_banner()

func _rts_refresh_banner() -> void:
	if _rts_overlay == null:
		return
	_rts_overlay.banner = "" if not _rts_mode else Locale.tr_key("rts.banner" if _rts_target == &"" else "rts.armed." + String(_rts_target))
	_rts_overlay.queue_redraw()

func _update_rts(delta: float, has_world_input: bool) -> void:
	if not _rts_mode:
		return
	if not _rts_allowed():
		_set_rts_mode(false)
		return
	if not has_world_input or _rts_middle_drag:
		return
	var size := get_viewport().get_visible_rect().size
	var pointer := get_viewport().get_mouse_position()
	var pan := Vector2.ZERO
	var over_minimap := _activity_minimap != null and _activity_minimap.visible and _activity_minimap.get_global_rect().has_point(pointer)
	if not over_minimap and Rect2(Vector2.ZERO, size).has_point(pointer):
		if pointer.x <= RTS_EDGE:
			pan.x -= 1.0
		elif pointer.x >= size.x - RTS_EDGE:
			pan.x += 1.0
		if pointer.y <= RTS_EDGE:
			pan.y -= 1.0
		elif pointer.y >= size.y - RTS_EDGE:
			pan.y += 1.0
	if Input.is_physical_key_pressed(KEY_LEFT):
		pan.x -= 1.0
	if Input.is_physical_key_pressed(KEY_RIGHT):
		pan.x += 1.0
	if Input.is_physical_key_pressed(KEY_UP):
		pan.y -= 1.0
	if Input.is_physical_key_pressed(KEY_DOWN):
		pan.y += 1.0
	if pan != Vector2.ZERO:
		_view.pan_rts(pan.normalized() * RTS_PAN_SPEED * delta)

## Returns true when the event belongs to RTS mode (the caller marks it handled).
func _handle_rts_input(event: InputEvent) -> bool:
	if event is InputEventKey and event.pressed and not event.echo and (event.physical_keycode == KEY_QUOTELEFT or event.keycode == KEY_QUOTELEFT):
		if _rts_mode:
			_set_rts_mode(false)
		elif _view == null or not _view._top_down_active():
			_hud.set_status(Locale.tr_key("rts.status.need.top.down"))
		elif not _rts_allowed():
			_hud.set_status(Locale.tr_key("rts.status.need.guardian"))
		else:
			_set_rts_mode(true)
		return true
	if not _rts_mode:
		return false
	if event is InputEventMouseButton:
		return _rts_mouse_button(event)
	if event is InputEventMouseMotion:
		if _rts_middle_drag:
			_view.pan_rts(-event.relative)
		if _rts_box_start.is_finite():
			_rts_overlay.set_box(_rts_box_start, event.position)
		return true
	if event is InputEventKey:
		return _rts_key(event)
	return false

func _rts_mouse_button(event: InputEventMouseButton) -> bool:
	if event.button_index == MOUSE_BUTTON_MIDDLE:
		_rts_middle_drag = event.pressed
		return true
	var over_minimap := _activity_minimap != null and _activity_minimap.visible and _activity_minimap.get_global_rect().has_point(event.position)
	if over_minimap and not _rts_box_start.is_finite():
		return false # The minimap's own click-to-focus.
	match event.button_index:
		MOUSE_BUTTON_RIGHT:
			if not event.pressed:
				return true
			if _rts_target != &"":
				_rts_target = &""
				_rts_refresh_banner()
			else:
				_rts_smart_order(event.position, event.shift_pressed)
		MOUSE_BUTTON_LEFT:
			if event.pressed:
				if _rts_target != &"":
					_rts_targeted_order(event.position, event.shift_pressed)
					if not event.shift_pressed:
						_rts_target = &""
						_rts_refresh_banner()
				else:
					_rts_box_start = event.position
					_rts_overlay.set_box(event.position, event.position)
			elif _rts_box_start.is_finite():
				var from := _rts_box_start
				_rts_box_start = Vector2.INF
				_rts_overlay.clear_box()
				_rts_select(from, event.position, event.shift_pressed, event.ctrl_pressed)
	return true

func _rts_key(key: InputEventKey) -> bool:
	if key.physical_keycode in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN]:
		return true # Held arrows pan in _update_rts.
	if not key.pressed or key.echo:
		return false
	var plain := not key.ctrl_pressed and not key.alt_pressed and not key.meta_pressed
	var code := key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode
	if code == KEY_ESCAPE:
		if _rts_target == &"":
			return false # Pause menu, as usual.
		_rts_target = &""
		_rts_refresh_banner()
		return true
	if plain and code in [KEY_A, KEY_M, KEY_P]:
		if _rts_selection().is_empty():
			_hud.set_status(Locale.tr_key("rts.status.no.selection"))
		else:
			_rts_target = {KEY_A: &"attack", KEY_M: &"move", KEY_P: &"patrol"}[code]
			_rts_refresh_banner()
		return true
	if plain and code == KEY_S:
		_rts_order("stop", Vector2.INF, &"")
		return true
	if plain and code == KEY_H:
		_rts_order("hold", Vector2.INF, &"")
		return true
	if code == KEY_F2:
		_selected_guardian_monsters.clear()
		for monster in _rts_owned():
			_selected_guardian_monsters.append(int(monster.get("id", 0)))
		_report_guardian_selection()
		return true
	if code == KEY_SPACE or code == KEY_BACKSPACE:
		_view.focus_rts_tile(_visual)
		return true
	var group: int = _key_bindings.guardian_group_number(key)
	if group > 0:
		_rts_control_group(group, key)
		return true
	return false

func _rts_control_group(index: int, key: InputEventKey) -> void:
	if key.ctrl_pressed:
		_assign_control_group(index)
		return
	if key.shift_pressed or key.alt_pressed:
		if _selected_guardian_monsters.is_empty():
			_hud.set_status(Locale.tr_key("status.first.select.your.own.monsters.then.press.410b2f"))
			return
		if key.alt_pressed:
			# Steal: the selection leaves every other group and becomes this one.
			for other in _control_groups.keys():
				var kept: Array = (_control_groups[other] as Array).filter(func(id): return not _selected_guardian_monsters.has(int(id)))
				_control_groups[other] = kept
			_control_groups[index] = _selected_guardian_monsters.duplicate()
		else:
			var merged: Array = (_control_groups.get(index, []) as Array).duplicate()
			for id in _selected_guardian_monsters:
				if not merged.has(id):
					merged.append(id)
			_control_groups[index] = merged
		_hud.set_status(Locale.tr_key("status.group.has.been.saved.with.a.total.of.items.5f0d7c") % [index, (_control_groups[index] as Array).size()])
		return
	if not (_control_groups.get(index, []) as Array).is_empty():
		_recall_control_group(index)

func _rts_owned() -> Array:
	var owned := []
	for monster in _hud._activity_state.get("monsters", []):
		if str(monster.get("ownerId", "")) == _player_id and int(monster.get("hp", 0)) > 0:
			owned.append(monster)
	return owned

## The selected monsters that are still alive and ours. Unlike the legacy
## Guardian orders there is no fallback to the whole army: no selection, no order.
func _rts_selection() -> Array:
	var ids := []
	for monster in _rts_owned():
		var id := int(monster.get("id", 0))
		if _selected_guardian_monsters.has(id):
			ids.append(id)
	return ids

func _rts_screen_of(monster: Dictionary) -> Vector2:
	var fallback := Vector3(float(monster.get("x", 0)) + 0.5, 0.5, float(monster.get("y", 0)) + 0.5)
	return _view.world_to_screen(_view.monster_world(int(monster.get("id", -1)), fallback))

func _rts_monster_at(screen: Vector2) -> Dictionary:
	var best := {}
	var best_distance := RTS_PICK_PIXELS
	for monster in _rts_owned():
		var at := _rts_screen_of(monster)
		if at.is_finite() and at.distance_to(screen) < best_distance:
			best_distance = at.distance_to(screen)
			best = monster
	return best

func _rts_select(from: Vector2, to: Vector2, shift: bool, ctrl: bool) -> void:
	if from.distance_to(to) >= 8.0:
		var box := Rect2(from, Vector2.ZERO).expand(to).grow(4.0)
		if not shift:
			_selected_guardian_monsters.clear()
		for monster in _rts_owned():
			var id := int(monster.get("id", 0))
			if box.has_point(_rts_screen_of(monster)) and not _selected_guardian_monsters.has(id):
				_selected_guardian_monsters.append(id)
		_report_guardian_selection()
		return
	var monster := _rts_monster_at(to)
	if monster.is_empty():
		_last_monster_click_id = -1
		if not shift and not _selected_guardian_monsters.is_empty():
			_selected_guardian_monsters.clear()
			_sync_guardian_selection()
		return
	var id := int(monster.get("id", 0))
	var now := Time.get_ticks_msec()
	if ctrl or (id == _last_monster_click_id and now - _last_monster_click_ms <= 350):
		var kind := str(monster.get("kind", ""))
		var screen := get_viewport().get_visible_rect()
		if not shift:
			_selected_guardian_monsters.clear()
		for other in _rts_owned():
			var other_id := int(other.get("id", 0))
			if str(other.get("kind", "")) == kind and screen.has_point(_rts_screen_of(other)) and not _selected_guardian_monsters.has(other_id):
				_selected_guardian_monsters.append(other_id)
	elif shift:
		if _selected_guardian_monsters.has(id):
			_selected_guardian_monsters.erase(id)
		else:
			_selected_guardian_monsters.append(id)
	else:
		_selected_guardian_monsters = [id] as Array[int]
	_report_guardian_selection()
	_last_monster_click_id = id
	_last_monster_click_ms = now

## Right click: attack what is under the cursor, otherwise move there and stop.
func _rts_smart_order(screen: Vector2, shift: bool) -> void:
	var tile: Vector2i = _view.tile_at(screen)
	var enemy := _enemy_at(tile)
	var structure := _structure_at(tile)
	if enemy != "":
		_rts_order("attackPlayer", screen, &"attack", {"targetId": enemy})
	elif structure >= 0:
		_rts_order("attackStructure", screen, &"attack", {"structureId": structure})
	elif _click_hits_ship(tile):
		_rts_order("move", screen, &"attack")
	elif shift:
		_rts_order("queueMove", screen, &"move")
	else:
		_rts_order("move", screen, &"move", {"idle": true})

func _rts_targeted_order(screen: Vector2, shift: bool) -> void:
	match _rts_target:
		&"attack":
			var tile: Vector2i = _view.tile_at(screen)
			var enemy := _enemy_at(tile)
			var structure := _structure_at(tile)
			if enemy != "":
				_rts_order("attackPlayer", screen, &"attack", {"targetId": enemy})
			elif structure >= 0:
				_rts_order("attackStructure", screen, &"attack", {"structureId": structure})
			else:
				_rts_order("attackMove", screen, &"attack")
		&"move":
			if shift:
				_rts_order("queueMove", screen, &"move")
			else:
				_rts_order("move", screen, &"move", {"idle": true})
		&"patrol":
			_rts_order("patrol", screen, &"patrol")

func _rts_order(order: String, screen: Vector2, marker: StringName, extra := {}) -> void:
	var ids := _rts_selection()
	if ids.is_empty():
		_hud.set_status(Locale.tr_key("rts.status.no.selection"))
		return
	var tile := Vector2i(_visual.floor()) if not screen.is_finite() else _view.tile_at(screen)
	var payload := {"monsterIds": ids, "x": tile.x, "y": tile.y, "order": order}
	payload.merge(extra)
	_send_type("activityMonsterCommand", payload)
	if screen.is_finite() and marker != &"":
		_rts_overlay.add_marker(_view.rts_ground_point(screen), marker)
	match order:
		"stop":
			_hud.set_status(Locale.tr_key("status.stopped.nearby.enemies.will.be.pursued.2c91ab"))
		"hold":
			_hud.set_status(Locale.tr_key("status.stand.your.ground.and.only.attack.enemies.786bee"))
		"attackPlayer":
			_hud.set_status(Locale.tr_key("status.an.order.has.been.given.to.attack.this.ene.1ccd67"))
		"attackStructure":
			_hud.set_status(Locale.tr_key("status.an.order.has.been.given.to.attack.this.for.f425fe"))
		"attackMove":
			_hud.set_status(Locale.tr_key("status.attack.and.advance.to.ee07ab") % [tile.x, tile.y])
		"queueMove":
			_hud.set_status(Locale.tr_key("rts.status.queued") % [tile.x, tile.y])
		"patrol":
			_hud.set_status(Locale.tr_key("rts.status.patrol") % [tile.x, tile.y])
		_:
			_hud.set_status(Locale.tr_key("status.ordered.to.move.to.6d7dcf") % [tile.x, tile.y])


func _select_building_blueprint(structure: String) -> void:
	if not _has_engineer_build_mode():
		return
	_building_blueprint = structure
	_building_quarter_turns = 0
	_update_build_preview()
	_hud.set_status(Locale.tr_key("status.blueprint.selected.left.click.to.place.to.da5614") % [structure, _reload_key])

func _has_engineer_build_mode() -> bool:
	return _weapon == BUILD_TOOL

## The blueprint being placed: the chosen one, but only while the build tool is in hand.
func _active_blueprint() -> String:
	return _building_blueprint if _has_engineer_build_mode() else ""

func _is_activity_primary_weapon() -> bool:
	return _weapon in ["activity_engineer_laser", "activity_medic_smg", "activity_heavy_gatling", "activity_technician_grenade"]

func _aimed_activity_monster_id() -> int:
	var reach := float({
		"activity_engineer_laser": 12.0,
		"activity_medic_smg": 8.0,
		"activity_heavy_gatling": 10.0,
		"activity_technician_grenade": 12.0,
	}.get(_weapon, 0.0))
	if reach <= 0.0 or _hud._activity_state.is_empty():
		return -1
	var aim := _mouse_aim()
	var best_id := -1
	var best_distance := reach + 0.75
	for monster in _hud._activity_state.get("monsters", []):
		if int(monster.get("hp", 0)) <= 0:
			continue
		if _view.first_person:
			var monster_id := int(monster.get("id",-1))
			var hit_distance: float = _view.aimed_monster_distance(monster_id,reach)
			if hit_distance >= 0 and hit_distance < best_distance:
				best_distance = hit_distance
				best_id = monster_id
			continue
		var center := Vector2(float(monster.get("x", 0)) + 0.5, float(monster.get("y", 0)) + 0.5)
		var offset := center - _visual
		var distance := offset.length()
		if distance > best_distance or distance < 0.05:
			continue
		if absf(angle_difference(aim, offset.angle())) > 0.35:
			continue
		best_distance = distance
		best_id = int(monster.get("id", -1))
	return best_id

func _aimed_activity_id(packages: bool) -> int:
	var best_id := -1
	var best_distance := INF
	var state: Dictionary = _hud._activity_state
	for row in state.get("supplyPackages" if packages else "structures", []):
		if int(row.get("hp", 0)) <= 0:
			continue
		var id := int(row["id"])
		var distance: float = _view.activity_use_distance(("supply-" if packages else "structure-") + str(id), _visual)
		if distance >= 0 and distance < best_distance:
			best_distance = distance
			best_id = id if packages or not bool(row.get("complete", false)) else -1
	return best_id

## One pulse of the engineer's build tool: while the beam holds on an
## unfinished blueprint it feeds it the same 20 supply per 0.85 s the hammer
## strikes did. The tool never deals damage and never reports an attack.
const BUILD_TOOL := "activity_engineer_builder"
const BUILD_PULSE_MS := 850
func _build_pulse() -> void:
	if int(_hud._activity_state.get("supply", 0)) <= 0:
		_hud.set_status(Locale.tr_key("status.the.starship.is.running.low.on.supplies.ap.f5ed79") % _interact_key)
		_build_target = -1
		return
	var now := Time.get_ticks_msec()
	if now < _next_melee_ms:
		return
	_next_melee_ms = now + BUILD_PULSE_MS
	for row in _hud._activity_state.get("structures", []):
		if int(row.id) == _build_target and int(row.hp) > 0 and not row.complete:
			_activity_action("activityConstruct", {"structureId": _build_target, "amount": 20})
			_view.pulse_build_beam()
			_audio.play_build_pulse()
			return

## The Leader's hammer: the overhead smash, struck against players, blocks
## and structures alike.
func _start_melee() -> void:
	var now := Time.get_ticks_msec()
	if now < _next_melee_ms:
		return
	var weapon := _weapon
	_next_melee_ms = now + 850
	var connection := _link
	var input_epoch := _world_input_epoch
	_view.play_local_weapon_fire(weapon, _mouse_aim())
	var motion: Tween = _view._weapon_action
	var previous := _view.melee_points()
	while input_epoch == _world_input_epoch and is_instance_valid(connection) and _link == connection and _hp > 0 and not _inside and _weapon == weapon and _climb_direction == 0 and not _dog_suppressed and _mounted_gun.is_empty() and not _world_modal_open() and motion == _view._weapon_action and motion.is_valid():
		var current := _view.melee_points()
		var structure_hit := _view.melee_structure_contact(previous, current, true)
		if not structure_hit.is_empty():
			_present_melee_contact(weapon, structure_hit, structure_hit["body"], structure_hit["material"])
			return
		var aim := _mouse_aim()
		var hit := _combat.melee(_visual,aim,_actors,_cells,_player_id,_melee_damage)
		var actor: Node3D = _view._others.get(hit.get("target",""))
		var cell: Node3D
		if hit.has("cell"):
			cell = _view._cells.get("%d,%d" % hit.cell)
		var actor_contact := _view.melee_body_contact(actor, previous, current, 0.017)
		var cell_contact := _view.melee_body_contact(cell, previous, current, 0.017)
		if actor_contact.is_empty():
			hit.erase("target")
		if cell_contact.is_empty():
			hit.erase("cell")
		if hit.has("target") or hit.has("cell"):
			if not _is_protected_hit_feedback(hit):
				if hit.has("target"):
					_present_melee_contact(weapon, actor_contact, actor, "actor")
				else:
					_present_melee_contact(weapon, cell_contact, cell, str(cell.get_meta("contact_material", "solid")))
			_report_weapon_attack(aim,true,hit)
			return
		if motion.get_total_elapsed_time() >= 0.39:
			_report_weapon_attack(_mouse_aim(),true,{"aim":_mouse_aim(),"damage":0})
			return
		previous = current
		await get_tree().process_frame

func _present_melee_contact(weapon: String, contact: Dictionary, body: Node3D, material: String) -> void:
	contact["material"] = material
	_view.combat_feedback().present_melee_contact(weapon, _view, contact, body)
	_audio.play_melee_contact(weapon, material)

func _update_battle_indicators(enabled: bool, interact: bool) -> void:
	_view.set_health_bars_suppressed(not enabled)
	_hud.compass.set_enabled(enabled)
	if not enabled or _rts_mode:
		_reticle.set_aim_state(false)
		return
	var mode := &"firearm"
	var status := &""
	if not _mounted_gun.is_empty():
		mode = &"mounted"
		if int(_mounted_gun.get("reloadingUntilMs", 0)) > int(_hud._activity_state.get("elapsedMs", 0)):
			status = &"reload"
		elif str(_mounted_gun.get("kind", "")) == "armorPiercingCannon":
			if int(_hud._activity_state.get("supply", 0)) < 10:
				status = &"empty"
		elif int(_mounted_gun.get("ammo", 0)) == 0:
			status = &"empty"
	elif interact or not _active_blueprint().is_empty():
		mode = &"interact"
	elif _weapon == "activity_medic_heal_pistol":
		mode = &"support"
	elif _weapon == "hammer":
		mode = &"melee"
	elif FIRE_INTERVAL_MS.has(_weapon):
		if not _firearm_block_reason().is_empty():
			status = &"blocked"
		elif _reload_weapon == _weapon:
			status = &"reload"
		elif _mag == 0:
			status = &"empty"
	if _dog_suppressed or _climb_direction != 0:
		status = &"blocked"
	_reticle.set_aim_state(true, mode, status)

func _update_use_hint() -> bool:
	if _hp <= 0 or _inside or _dog_suppressed or _climb_direction != 0 or not _hud.visible or _view.free_look or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		_use_hint.clear_hint()
		return false
	if not _mounted_gun.is_empty():
		var ammo := Locale.tr_key("status.pieces.24344b") % int(_mounted_gun.ammo) if _mounted_gun.kind != "armorPiercingCannon" else Locale.tr_key("status.10.supplies.per.shot.5cf03d")
		if int(_mounted_gun.get("reloadingUntilMs", 0)) > int(_hud._activity_state.get("elapsedMs", 0)):
			ammo = Locale.tr_key("status.reloading.6a8d4d")
		_use_hint.show_hint(Locale.tr_key("status.exit.5915df") % [MOUNTED_GUNS[_mounted_gun.kind][0], ammo], _interact_key)
		return false
	if not _view.aimed_loot(_nearby_loot).is_empty():
		_use_hint.show_hint(Locale.tr_key("status.open.the.equipment.box.eace3c"), _interact_key)
		return true
	if _hud._activity_state.is_empty():
		_use_hint.clear_hint()
		return false
	if _package_target >= 0:
		_use_hint.show_hint(Locale.tr_key("status.dismantling.supply.crate.1f.sec.e698cc") % (maxi(0, 5000 - (Time.get_ticks_msec() - _package_started)) / 1000.0), Locale.tr_key("status.long.press.f61ea2") % _interact_key)
		return true
	if _aimed_activity_id(true) >= 0:
		_use_hint.show_hint(Locale.tr_key("status.dismantle.supply.crate.5.sec.de047b"), Locale.tr_key("status.long.press.f61ea2") % _interact_key)
		return true
	var turret := _interaction_structure()
	if not turret.is_empty() and turret.complete and MOUNTED_GUNS.has(turret.kind):
		var operator_id: String = _hud._activity_state.get("turretOperators", {}).get(str(int(turret.id)), "")
		if not operator_id.is_empty() and operator_id != _player_id:
			_use_hint.show_hint(Locale.tr_key("status.the.turret.is.being.operated.by.someone.ef52fa"), "", true)
			return false
		_use_hint.show_hint(Locale.tr_key("status.control.8c88a2") % MOUNTED_GUNS[turret.kind][0], _interact_key)
		return true
	elif _weapon == BUILD_TOOL:
		var target := _aimed_activity_id(false)
		if target >= 0:
			for row in _hud._activity_state.get("structures", []):
				if int(row["id"]) == target:
					var has_supply := int(_hud._activity_state.get("supply", 0)) > 0
					if not has_supply:
						_use_hint.show_hint(Locale.tr_key("status.insufficient.base.supplies.a1d0ac"), "", true)
						return false
					_use_hint.show_hint(Locale.tr_key("status.construction.supplies.have.been.used.da8914") % int(row.get("supplied", 0)), Locale.tr_key("status.press.and.hold.the.left.button.4760db"))
					return true
	_use_hint.clear_hint()
	return false

func _tick_world_interactions() -> void:
	if _build_target < 0 and _package_target < 0:
		return
	if _hp <= 0 or _inside or _dog_suppressed or _climb_direction != 0 or not get_window().has_focus() or _link == null or _bag or _loot_panel.visible or _menu.visible or _hud.shop_panel.visible or _hud.activity_panel.visible or _hud.build_wheel.visible:
		_build_target = -1
		_package_target = -1
		return
	if _build_target >= 0:
		if _weapon != BUILD_TOOL or not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or _aimed_activity_id(false) != _build_target:
			_build_target = -1
		elif Time.get_ticks_msec() >= _next_melee_ms:
			_build_pulse()
	if _package_target >= 0:
		if not _key_bindings.is_pressed(&"interact") or _aimed_activity_id(true) != _package_target:
			_package_target = -1
			_hud.set_status(Locale.tr_key("status.unpacking.canceled.1d7d39"))
			return
		var remaining := 5000 - (Time.get_ticks_msec() - _package_started)
		if remaining <= 0:
			_activity_action("activityClaimSupply", {"packageId": _package_target})
			_package_target = -1
			_hud.set_status(Locale.tr_key("status.unpacking.completed.warehousing.requested.3041f9"))


func _interaction_structure() -> Dictionary:
	var nearest := {}
	var adjacent := {}
	var best := INF
	var gap := 0.85
	for row in _hud._activity_state.get("structures", []):
		if int(row.hp) <= 0:
			continue
		var distance: float = _view.activity_use_distance("structure-%d" % int(row.id), _visual)
		if distance >= 0 and distance < best:
			best = distance
			nearest = row
		var span := 2.0 if row.kind in ["closeDefenseGun", "armorPiercingCannon"] else 1.0
		var corner := Vector2(row.x, row.y)
		var separation := _visual.distance_to(_visual.clamp(corner, corner + Vector2.ONE * span))
		if separation < gap and absf(_elevation - float(row.get("z", 0))) <= 1.0:
			gap = separation
			adjacent = row
	return adjacent if best == INF else nearest

func _exit_turret(notify_server: bool) -> void:
	if _requested_mount < 0 and _mounted_gun.is_empty():
		return
	if notify_server and not _mounted_gun.is_empty() and _link != null and _player_id != "" and _view.mounted_look != _last_turret_look:
		_send_type("activityMountedAim", {"structureId": _requested_mount, "yaw": snappedf(rad_to_deg(_view.mounted_look.x), 0.01), "pitch": snappedf(rad_to_deg(_view.mounted_look.y), 0.01)})
	_requested_mount = -1
	_mounted_gun = {}
	_turret_trigger = false
	if _view.mounted_id >= 0:
		_view.release_mount_view()
	if notify_server and _link != null and _player_id != "":
		_send_type("activityLeaveTurret", {})

func _sync_turret(state: Dictionary) -> void:
	if _requested_mount < 0:
		return
	var operators: Dictionary = state.get("turretOperators", {})
	if str(operators.get(str(_requested_mount), "")) == _player_id:
		for row in state.get("structures", []):
			if int(row.id) != _requested_mount or int(row.hp) <= 0 or not row.complete:
				continue
			if _mounted_gun.is_empty():
				_view.mount_view(row, state.get("turretAim", {}).get(str(_requested_mount), []))
				_last_turret_look = _view.mounted_look
				_next_turret_shot = 0
			elif int(row.lastAutoFireMs) > int(_mounted_gun.lastAutoFireMs):
				_view.mounted_shot_effect(int(row.ammo))
				_audio.play_firearm(str(row.kind))
			_mounted_gun = row
			return
	if not _mounted_gun.is_empty():
		_exit_turret(true)

func _operate_turret(now: int) -> void:
	var profile: Array = MOUNTED_GUNS[_mounted_gun.kind]
	var payload := {"structureId": _requested_mount, "yaw": snappedf(rad_to_deg(_view.mounted_look.x), 0.01), "pitch": snappedf(rad_to_deg(_view.mounted_look.y), 0.01)}
	if now >= _next_turret_aim and _last_turret_look != _view.mounted_look:
		_next_turret_aim = now + 100
		_last_turret_look = _view.mounted_look
		_send_type("activityMountedAim", payload)
	if not get_window().has_focus() or not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_turret_trigger = false
	if not _turret_trigger or now < _next_turret_shot:
		return
	_next_turret_shot = now + int(profile[1]) + 50
	var reach := float(profile[2])
	# Server weapon range is measured in map tiles. Ray length must also
	# cover altitude, the diagonal of the square range, and model extent.
	var nearest := INF
	for monster in _hud._activity_state.get("monsters", []):
		if int(monster.hp) <= 0 or maxi(absi(int(monster.x)-int(_mounted_gun.x)), absi(int(monster.y)-int(_mounted_gun.y))) > reach:
			continue
		var ray_length := _view.mounted_eye.distance_to(_view.monster_world(int(monster.id), Vector3(monster.x, 0, monster.y))) + 5.0
		var distance: float = _view.aimed_monster_distance(int(monster.id), ray_length)
		if distance >= 0 and distance < nearest:
			nearest = distance
			payload.erase("monsterId")
			if _mounted_gun.kind != "antiAirGun" or monster.kind == "flying":
				payload["monsterId"] = int(monster.id)
	if payload.has("monsterId") and _view.turret_cover_distance(_mounted_gun, nearest) < nearest:
		payload.erase("monsterId")
	_send_type("activityMountedShot", payload)

func _medic_target_under_cursor() -> String:
	var cursor_tile: Vector2i = _view.tile_at(get_viewport().get_mouse_position())
	var cursor_world := Vector2(float(cursor_tile.x) + 0.5, float(cursor_tile.y) + 0.5)
	var closest := ""
	var distance := 1.5
	for actor_id in _actors:
		if str(actor_id) == _player_id:
			continue
		var actor: Dictionary = _actors[actor_id]
		if int(actor.get("hp", 0)) <= 0:
			continue
		var candidate := Vector2(float(actor.get("x", 0.0)), float(actor.get("y", 0.0)))
		var current := candidate.distance_to(cursor_world)
		if current < distance:
			distance = current
			closest = str(actor_id)
	return closest

func _medic_left_click() -> void:
	var target := _medic_target_under_cursor()
	if not target.is_empty():
		_activity_action("activityMedicHeal", {"targetId": target})
	else:
		_activity_action("activityProfessionAttack", {})

func _medic_heal_under_cursor() -> void:
	var target := _medic_target_under_cursor()
	if not target.is_empty() and _visual.distance_to(Vector2(float((_actors[target] as Dictionary).get("x", 0.0)), float((_actors[target] as Dictionary).get("y", 0.0)))) <= 1.5:
		_activity_action("activityMedicHeal", {"targetId": target})

func _blueprint_target() -> Dictionary:
	var target := _view.blueprint_target(_building_blueprint, _hud._activity_state, _building_snap)
	# Model forward is +Z for the ordinary emplacements, +X for CIWS.
	var model_offset := -PI/2 if _building_blueprint == "closeDefenseGun" else 0.0
	var base_yaw := 0.0 if _building_snap else _view.marker.rotation.y
	var yaw := base_yaw - _building_quarter_turns * PI/2 + model_offset
	target.heading = posmod(roundi(rad_to_deg(yaw) * 100), 36000)
	return target

func _update_build_preview() -> void:
	var activity: Dictionary = _hud._activity_state
	if _active_blueprint().is_empty() or activity.is_empty() or _hp <= 0:
		_displayed_placement = {}
		_view.hide_build_preview()
		return
	var target := _blueprint_target()
	_view.show_build_preview(_building_blueprint, target.origin, target.height, target.valid, deg_to_rad(float(target.heading)/100.0))
	target.kind = _building_blueprint
	_displayed_placement = target

func _route_point_at(screen_point: Vector2) -> Dictionary:
	var activity: Dictionary = _hud._activity_state
	var tile: Vector2i = _view.tile_at(screen_point)
	var best := {}
	var best_distance := 2
	for monster in activity.get("monsters", []):
		if str(monster.get("ownerId", "")) != _player_id:
			continue
		var route: Array = monster.get("route", [])
		for index in route.size():
			var point: Dictionary = route[index]
			var distance := absi(int(point.get("x", 0)) - tile.x) + absi(int(point.get("y", 0)) - tile.y)
			if distance < best_distance:
				best_distance = distance
				best = {"monsterId": int(monster.get("id", 0)), "waypointIndex": index, "holdMs": int(point.get("holdMs", 0))}
	return best

func _update_selected_route_point(screen_point: Vector2 = Vector2(-1, -1), hold_delta_ms := 0) -> void:
	if _guardian_route_edit.is_empty():
		return
	var activity: Dictionary = _hud._activity_state
	var monster_id := int(_guardian_route_edit.get("monsterId", 0))
	var waypoint_index := int(_guardian_route_edit.get("waypointIndex", -1))
	var hold_ms := clampi(int(_guardian_route_edit.get("holdMs", 0)) + hold_delta_ms, 0, 60_000)
	var x := -1
	var y := -1
	for monster in activity.get("monsters", []):
		if int(monster.get("id", 0)) != monster_id:
			continue
		var route: Array = monster.get("route", [])
		if waypoint_index < 0 or waypoint_index >= route.size():
			return
		var point: Dictionary = route[waypoint_index]
		x = int(point.get("x", 0))
		y = int(point.get("y", 0))
		break
	if screen_point.x >= 0:
		var tile: Vector2i = _view.tile_at(screen_point)
		x = tile.x
		y = tile.y
	if x < 0:
		return
	_guardian_route_edit["holdMs"] = hold_ms
	_send_type("activityUpdateMonsterWaypoint", {"monsterId": monster_id, "waypointIndex": waypoint_index, "x": x, "y": y, "holdMs": hold_ms})
	_hud.set_status(Locale.tr_key("status.waypoint.updated.stop.for.1f.seconds.1323a3") % (float(hold_ms) / 1000.0))

func _advance_footsteps(distance: float, running: bool) -> void:
	if _jump_elapsed >= 0.0 or _climb_direction != 0 or distance <= 0.0 or distance > 2.0:
		_stride_distance = 0.0
		return
	_stride_distance += distance
	var stride := RUN_STRIDE if running else WALK_STRIDE
	if _stride_distance >= stride:
		_stride_distance = fmod(_stride_distance, stride)
		_audio.play_footstep(running)

func _move_player(step: Vector2, delta: float) -> void:
	if _jump_elapsed >= 0.0:
		_jump_elapsed += delta
		var t := minf(_jump_elapsed / JUMP_DURATION, 1.0)
		_elevation = _view.player_height() * 2.0 * t * (1.0 - t)
		if t >= 1.0:
			_jump_elapsed = -1.0
			_next_input = 0
			_view.play_local_pose("land")
			_audio.play_land()
			_stride_distance = 0.0
		_move_on_ground(step, delta)
		return
	if _elevation > 0.0 or _climb_direction > 0:
		if _climb_direction >= 0 and _view.obstacle_top(_surface_tile) <= 0.0:
			_vault_step = Vector2i.ZERO
			_begin_climb(-1, _visual, 0.0, _climb_facing)
	if _climb_direction != 0:
		var rise := absf(_climb_target_height - _climb_origin_height)
		# Mantles scale with the ledge and follow the climb take's own hip curve;
		# drops step off the edge and then fall under gravity.
		var duration := ViewScript.CharacterArt.climb_up_duration(rise) if _climb_direction > 0 else ViewScript.CharacterArt.drop_duration(rise)
		if _walking_across:
			duration = maxf(0.1, _climb_origin.distance_to(_climb_target) / LocalCollisionScript.SPEED)
		_climb_elapsed += delta
		var t := minf(_climb_elapsed / duration, 1.0)
		var travel := smoothstep(0.45, 1.0, t) if _climb_direction > 0 else smoothstep(0.0, 0.7, t)
		var height := ViewScript.CharacterArt.climb_rise(t) if _climb_direction > 0 else 1.0 - ViewScript.CharacterArt.drop_remaining(t, rise)
		_visual = _climb_origin.lerp(_climb_target, t if _walking_across else travel)
		_elevation = lerpf(_climb_origin_height, _climb_target_height, t if _walking_across else height)
		if t >= 1.0:
			if _climb_target_height == 0.0:
				_surface_tile = Vector2i(-1, -1)
			if _climb_direction < 0 and not _walking_across and _vault_step == Vector2i.ZERO:
				_view.play_local_pose("land")
				_audio.play_land()
				_stride_distance = 0.0
			_climb_direction = 0
			_walking_across = false
			_next_input = 0
			if _vault_step != Vector2i.ZERO:
				var step_off := _vault_step
				_vault_step = Vector2i.ZERO
				_finish_vault(step_off)
		return
	if _elevation > 0.0:
		_move_on_surface(step, delta)
		return
	_move_on_ground(step, delta)

func _move_on_ground(step: Vector2, delta: float) -> void:
	var activity_factor := _activity_ground_movement_factor(step, delta)
	if activity_factor <= 0.0:
		return
	_visual = LocalCollisionScript.move(_visual, step, delta * _movement_scale * _gait_speed * activity_factor, _terrain, _map_width, _map_height, _visible_cells(), _actors, _player_id, _inside, _shop, _shops, _view.obstacle_footprints, _view)

func _activity_ground_movement_factor(step: Vector2, delta: float) -> float:
	var activity: Dictionary = _hud._activity_state
	if _inside or activity.is_empty() or step == Vector2.ZERO:
		return 1.0
	var target := _visual + step * (LocalCollisionScript.SPEED * _movement_scale * _gait_speed * delta)
	var slowed := false
	for structure in activity.get("structures", []):
		if not bool(structure.get("complete", false)) or int(structure.get("hp", 0)) <= 0:
			continue
		var span := _view.BuildPlacement.footprint(structure.kind)
		var rect := Rect2(Vector2(structure.x,structure.y),Vector2.ONE * span)
		var covered := rect.has_point(target)
		var standing_on := rect.has_point(_visual)
		if str(structure.get("kind", "")) == "wire":
			slowed = slowed or covered or standing_on
		elif covered:
			return 0.0
	return 0.5 if slowed else 1.0

func _resolve_completed_activity_structures(activity: Dictionary) -> void:
	if activity.is_empty():
		_activity_structure_completion.clear()
		return
	var live := {}
	for structure in activity.get("structures", []):
		var id := str(int(structure.id))
		var complete := bool(structure.get("complete", false)) and int(structure.get("hp", 0)) > 0
		live[id] = complete
		if not complete or bool(_activity_structure_completion.get(id, false)):
			continue
		var view_id := "structure-" + id
		if _activity_structure_completion.has(id) and _world_ready and _hp > 0 and not _inside:
			var span: float = _view.BuildPlacement.footprint(structure.kind)
			var roof := Vector3(structure.x + span * 0.5, structure.z + _view.activity_structure_height(view_id) + 0.06, structure.y + span * 0.5)
			if _local_draw_point().distance_squared_to(roof) <= 49.0 and _view.combat_feedback().present_construction_ready(_view, roof, _view.visual_for_actor(view_id)):
				_audio.play_combat("construction_ready")
		_eject_or_lift_from_completed_structure(structure, view_id)
	_activity_structure_completion = live

func _eject_or_lift_from_completed_structure(structure: Dictionary, view_id: String) -> void:
	if not _visual_ready or _inside:
		return
	var origin := Vector2(structure.x,structure.y)
	var span := _view.BuildPlacement.footprint(structure.kind)
	var player_tile := _tile_at_position(_visual)
	if not Rect2(origin,Vector2.ONE * span).has_point(_visual):
		return
	var height := float(structure.z) + _view.activity_structure_height(view_id)
	if _view.can_climb_height(height):
		# A completion can happen while the engineer is standing in its blueprint.
		# Treat the current tile as the top surface and use the normal climb motion
		# so the player is visibly lifted rather than becoming embedded in the mesh.
		_reset_climb()
		_surface_tile = player_tile
		_begin_climb(1, _tile_center(player_tile), height, Vector2.ZERO)
		_hud.set_status(Locale.tr_key("status.building.completed.automatically.ascend.to.f09d81"))
		return
	# Tall constructions are not climbable. Move the player to the nearest
	# adjacent tile so their next movement input is never trapped by the new wall.
	var candidates: Array[Vector2] = [
		Vector2(origin.x - 0.5, clampf(_visual.y, origin.y + 0.5, origin.y + span - 0.5)),
		Vector2(origin.x + span + 0.5, clampf(_visual.y, origin.y + 0.5, origin.y + span - 0.5)),
		Vector2(clampf(_visual.x, origin.x + 0.5, origin.x + span - 0.5), origin.y - 0.5),
		Vector2(clampf(_visual.x, origin.x + 0.5, origin.x + span - 0.5), origin.y + span + 0.5),
	]
	candidates.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.distance_squared_to(_visual) < b.distance_squared_to(_visual))
	for candidate in candidates:
		if _climb_path_clear(candidate, []):
			_reset_climb()
			_visual = candidate
			_next_input = 0
			_hud.set_status(Locale.tr_key("status.building.too.high.automatically.moved.next.496f72"))
			return

func _move_on_surface(step: Vector2, delta: float) -> void:
	if step == Vector2.ZERO or _movement_scale <= 0.0:
		return
	var center := Vector2(_surface_tile) + Vector2(0.5, 0.5)
	var edge := Vector2.ONE * SURFACE_EDGE
	var target := _visual + step * (LocalCollisionScript.SPEED * _movement_scale * _gait_speed * delta)
	var on_top := target.clamp(center - edge, center + edge)
	if _climb_path_clear(on_top, [_surface_tile]):
		_visual = on_top
	if not target.is_equal_approx(on_top):
		_try_step_off(target - on_top)

func _try_jump_or_climb(vault := false, jump_only := false) -> void:
	if not _client_pose or not _map_ready or _movement_scale <= 0.0 or _climb_direction != 0 or _jump_elapsed >= 0.0:
		return
	if _inside:
		_begin_jump()
		return
	var direction := _read_movement()
	if _elevation > 0.0:
		_try_step_off(direction if direction != Vector2.ZERO else -_climb_entry)
		return
	if jump_only:
		_begin_jump()
		return
	if direction == Vector2.ZERO:
		direction = Vector2.from_angle(_mouse_aim())
	direction = direction.normalized()
	var origin := _tile_at_position(_visual)
	var tile := _ledge_ahead(origin, direction)
	if tile == origin:
		_begin_jump()
		return
	var target := _tile_center(tile)
	var step := tile - origin
	if vault:
		var landing := tile + step
		if _view.obstacle_top(landing) <= 0.0 and _climb_path_clear(_tile_center(landing), [tile], target):
			_vault_step = step
	_surface_tile = tile
	_climb_entry = Vector2(step)
	_begin_climb(1, target, _view.obstacle_top(tile), _climb_entry)

func _ledge_ahead(origin: Vector2i, forward: Vector2) -> Vector2i:
	# A side obstacle must not be selected when the player's forward path is open.
	if _climb_path_clear(_visual + forward * LEDGE_PROBE_DISTANCE, []):
		return origin
	for sample in range(1, ceili(LEDGE_PROBE_DISTANCE / LEDGE_PROBE_STEP) + 1):
		var tile := _tile_at_position(_visual + forward * (sample * LEDGE_PROBE_STEP))
		if tile == origin:
			continue
		var offset := tile - origin
		if absi(offset.x) + absi(offset.y) != 1 or forward.dot(Vector2(offset)) < LEDGE_FACE_ALIGNMENT:
			return origin
		var target := _tile_center(tile)
		if forward.dot((target - _visual).normalized()) < LEDGE_FACE_ALIGNMENT:
			return origin
		if _view.can_climb_height(_view.obstacle_top(tile)) and _climb_path_clear(target, [tile]):
			return tile
		return origin
	return origin

func _finish_vault(direction: Vector2i) -> void:
	var landing := _surface_tile + direction
	var target := _tile_center(landing)
	if _view.obstacle_top(landing) <= 0.0 and _climb_path_clear(target, [_surface_tile]):
		_begin_climb(-1, target, 0.0, -Vector2(direction))

func _tile_at_position(point: Vector2) -> Vector2i:
	return Vector2i(floori(point.x), floori(point.y))

func _tile_center(tile: Vector2i) -> Vector2:
	return Vector2(tile) + Vector2(0.5, 0.5)

func _begin_jump() -> void:
	_jump_elapsed = 0.0
	_next_input = 0
	_view.play_local_pose("jump")

func _try_step_off(direction: Vector2) -> void:
	if direction == Vector2.ZERO or _movement_scale <= 0.0:
		return
	var step := _cardinal(direction)
	var tile := _surface_tile + step
	var target := Vector2(tile) + Vector2(0.5, 0.5)
	var height: float = _view.obstacle_top(tile)
	var surfaces: Array[Vector2i] = [_surface_tile]
	if height > 0.0:
		var gap := _surface_gap(_surface_tile, tile, step)
		if gap >= LocalCollisionScript.CORNER_MARGIN * 2.0 - 0.0001:
			var landing := _surface_gap_center(_surface_tile, tile, step)
			if _climb_path_clear(landing, [], landing) and _climb_path_clear(landing, [_surface_tile]):
				_begin_climb(-1, landing, 0.0, -Vector2(step))
			return
		if not _view.can_climb_height(height):
			return
		surfaces.append(tile)
	if not _climb_path_clear(target, surfaces):
		return
	if height > 0.0:
		_surface_tile = tile
	var ascending := height >= _elevation
	_begin_climb(1 if ascending else -1, target, height, Vector2(step) if ascending else -Vector2(step))
	_walking_across = height > 0.0 and absf(height - _elevation) <= 0.10

func _surface_edges(source: Vector2i, target: Vector2i, step: Vector2i) -> Vector2:
	var left: Rect2 = _view.obstacle_footprint(source)
	var right: Rect2 = _view.obstacle_footprint(target)
	if step.x > 0:
		return Vector2(left.end.x, right.position.x)
	if step.x < 0:
		return Vector2(left.position.x, right.end.x)
	if step.y > 0:
		return Vector2(left.end.y, right.position.y)
	return Vector2(left.position.y, right.end.y)

func _surface_gap(source: Vector2i, target: Vector2i, step: Vector2i) -> float:
	var edges := _surface_edges(source, target, step)
	return (edges.y - edges.x) * float(step.x + step.y)

func _surface_gap_center(source: Vector2i, target: Vector2i, step: Vector2i) -> Vector2:
	var edges := _surface_edges(source, target, step)
	var midpoint := (edges.x + edges.y) * 0.5
	return Vector2(midpoint, _visual.y) if step.x != 0 else Vector2(_visual.x, midpoint)

func _cardinal(direction: Vector2) -> Vector2i:
	if absf(direction.x) >= absf(direction.y):
		return Vector2i(int(signf(direction.x)), 0)
	return Vector2i(0, int(signf(direction.y)))

func _climb_path_clear(target: Vector2, surfaces: Array[Vector2i], origin := Vector2.INF) -> bool:
	var start := _visual if origin == Vector2.INF else origin
	return LocalCollisionScript.can_climb_between(start, target, surfaces, _terrain, Vector2i(_map_width, _map_height), _cells, _actors, _player_id, _shops, _view.obstacle_footprints, _view)

func _begin_climb(direction: int, target: Vector2, height: float, facing: Vector2) -> void:
	_climb_direction = direction
	_walking_across = false
	_climb_elapsed = 0.0
	_climb_origin = _visual
	_climb_target = target
	_climb_origin_height = _elevation
	_climb_target_height = height
	_climb_facing = facing
	_next_input = 0

func _reset_climb() -> void:
	_jump_elapsed = -1.0
	_vault_step = Vector2i.ZERO
	_walking_across = false
	_climb_direction = 0
	_elevation = 0.0
	_surface_tile = Vector2i(-1, -1)

func _close_bag() -> void:
	_bag = false
	_hud.hide_bag()

func _open_pause_menu() -> void:
	_cancel_world_gestures()
	_menu.set_lobby(_lobby.visible)
	_menu.open()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _captured_mouse_motion(event: InputEventMouseMotion) -> Vector2:
	return event.screen_relative if event.screen_relative != Vector2.ZERO else event.relative

func _input(event: InputEvent) -> void:
	if not _world_input_has_focus():
		return
	if _dev_flying() and not (event is InputEventKey and event.keycode in [KEY_F7, KEY_L, KEY_ESCAPE, KEY_F11, KEY_F3]):
		# The fly camera reads its own input; the character takes none.
		return
	if event is InputEventKey:
		_key_bindings.observe_key(event)
	if _menu.consume_binding_input(event):
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and not event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		_medic_trigger = false
	if event is InputEventKey and event.pressed and not event.echo:
		# F7, or L for keyboards whose F-row sends media keys without Fn.
		if event.keycode in [KEY_F7, KEY_L] and _dev_fly != null and _world_ready and not _menu.visible:
			_cancel_world_gestures()
			_dev_fly.toggle()
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_F11:
			_cancel_world_gestures()
			_hud.hide_build_wheel()
			_menu.set_lobby(_lobby.visible)
			_menu.preview_next_display_mode()
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_F1 and not _world_modal_open() and not _world_sync_delayed and _first_match_guide.toggle():
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_F3 and _hud.visible and _world_ready and (_hud.diagnostics_visible() or _hud.activity_panel.visible or not _world_modal_open()) and OS.get_environment("PIXELGAME_CANONICAL_DEV_LAUNCH") == "1":
			_hud.toggle_diagnostics()
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_ESCAPE and _menu.visible:
			_cancel_world_gestures()
			_menu.handle_escape()
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_ESCAPE and _hud.visible and not _world_ready:
			_leave_match()
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_ESCAPE and _hud.visible and _hud.diagnostics_visible():
			_hud.set_diagnostics_visible(false)
			get_viewport().set_input_as_handled()
			return
		if _bound_action(event, &"interact") and _hud.activity_panel.visible and not _menu.visible:
			_hud.activity_panel.hide()
			get_viewport().set_input_as_handled()
			return
	if _menu.visible:
		return
	if _hud.visible and (not _world_ready or _hud.diagnostics_visible()):
		return
	if _world_sync_delayed:
		if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
			_open_pause_menu()
		get_viewport().set_input_as_handled()
		return
	if _hud.build_wheel.visible:
		var wheel_slot: int = _key_bindings.weapon_slot(event, _is_local_guardian(_hud._activity_state)) if event is InputEventKey and event.pressed and not event.echo and _hp > 0 else 0
		if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
			_hud.hide_build_wheel()
		elif wheel_slot > 0:
			# Switching weapons closes the wheel; the choice it showed is dropped.
			_hud.hide_build_wheel()
			_hud.bag.request_weapon_slot(wheel_slot)
		else:
			_handle_build_input(event)
		get_viewport().set_input_as_handled()
		return
	if _bound_action(event, &"interact") and not event.pressed:
		_package_target = -1
	if _loot_panel.is_visible_in_tree():
		if event is InputEventKey and event.pressed and not event.echo and (event.keycode == KEY_ESCAPE or _bound_action(event, &"interact") or _bound_action(event, &"inventory")):
			_loot_panel.dismiss()
			get_viewport().set_input_as_handled()
		return
	if _bag:
		if event is InputEventKey and event.pressed and not event.echo and (event.keycode == KEY_ESCAPE or _bound_action(event, &"inventory")):
			_close_bag()
			get_viewport().set_input_as_handled()
		return
	if _inside and _shop_pose_sync_tick < 0 and not _menu.visible and event is InputEventKey and event.pressed and not event.echo:
		if _bound_action(event, &"interact") or (event.keycode == KEY_ESCAPE and _hud.shop_panel.visible):
			_hud.shop_panel.toggle_counter()
			if _hud.shop_panel.visible:
				_first_match_guide.record(&"interact")
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_P:
			_send_type("shopToggle", {})
			get_viewport().set_input_as_handled()
			return
	if _hud != null and _hud.shop_panel.visible:
		return
	if _hud.activity_panel.visible:
		if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
			_hud.activity_panel.hide()
			get_viewport().set_input_as_handled()
		return
	if _handle_rts_input(event):
		get_viewport().set_input_as_handled()
		return
	if _world_pointer_waits_for_capture(event):
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.physical_keycode == KEY_ALT and event.location == KEY_LOCATION_LEFT and _view != null:
		if not event.pressed:
			_view.set_free_look(false)
		elif not event.echo and _hp > 0 and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			_view.set_free_look(true)
		if _view.free_look:
			get_viewport().set_input_as_handled()
		return
	if not _mounted_gun.is_empty():
		if event is InputEventKey and event.pressed and not event.echo and (event.keycode == KEY_ESCAPE or _bound_action(event, &"interact")):
			_exit_turret(true)
		elif event is InputEventMouseMotion:
			_view.look_mounted(_captured_mouse_motion(event))
		elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			_turret_trigger = event.pressed
		get_viewport().set_input_as_handled()
		return
	if _hp > 0 and not _inside and not _rts_mode and _shop_pose_sync_tick < 0 and _bound_action(event, &"interact") and event.pressed and not event.echo and not _nearby_loot.is_empty():
		var target: String = _view.aimed_loot(_nearby_loot)
		if not target.is_empty():
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			_hud.move_child(_loot_panel, -1)
			_loot_panel.present(target,_nearby_loot[target],_inventory)
			_first_match_guide.record(&"interact")
			get_viewport().set_input_as_handled()
			return
	if _bound_action(event, &"inventory") and event.pressed and not event.echo and _hp > 0 and _link != null and not _player_id.is_empty() and not _menu.visible and not _hud.build_wheel.visible:
		_bag = true
		_held_fire_weapon = ""
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_hud.move_child(_hud.bag, -1)
		_hud.bag.present(_inventory)
		_first_match_guide.record(&"inventory")
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		_build_target = -1
		_held_fire_weapon = ""
	if _view != null and _view.first_person and event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var before := Vector2(_view.first_person_yaw, _view.first_person_pitch)
		_view.look_first_person(_captured_mouse_motion(event))
		if not _view.free_look:
			_first_match_guide.note_look(before.distance_to(Vector2(_view.first_person_yaw, _view.first_person_pitch)))
		get_viewport().set_input_as_handled()
		return
	if _handle_build_input(event):
		return
	if not (event is InputEventKey):
		return
	var key := event as InputEventKey
	if key.pressed and not key.echo and key.keycode == KEY_ESCAPE:
		_open_pause_menu()
		get_viewport().set_input_as_handled()
		return
	if key.pressed and not key.echo and key.keycode == KEY_F5 and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_view.toggle_follow_view()
		_deployment_shoulder = _view.third_person_view
		_deployment_top_down = _view.top_down_view
		get_viewport().set_input_as_handled()
	if key.pressed and not key.echo and key.keycode == KEY_F6 and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_view.toggle_top_down()
		_deployment_top_down = _view.top_down_view
		if not _view.top_down_view:
			_deployment_shoulder = _view.third_person_view
		get_viewport().set_input_as_handled()

func _handle_build_input(event: InputEvent) -> bool:
	if _inside or _rts_mode or (_menu != null and _menu.visible):
		return false
	if _link == null or _player_id == "" or _hp <= 0:
		return false
	var activity: Dictionary = _hud._activity_state
	if activity.is_empty():
		return false
	if not _has_engineer_build_mode() or _hud.activity_panel.visible:
		return false
	if _bound_action(event, &"reload") and not _building_blueprint.is_empty() and not _hud.build_wheel.visible:
		if event.pressed and not event.echo:
			_building_quarter_turns = (_building_quarter_turns + 1) % 4
			_update_build_preview()
		get_viewport().set_input_as_handled()
		return true
	if event is InputEventKey and event.keycode == KEY_B and event.pressed and not event.echo and not _building_blueprint.is_empty() and not _hud.build_wheel.visible:
		_building_snap = not _building_snap
		_hud.set_status((Locale.tr_key("status.snap.placement.align.with.the.map.rotate.21295c") if _building_snap else Locale.tr_key("status.free.placement.orientation.follows.the.cha.5410c4")) % _reload_key)
		_update_build_preview()
		get_viewport().set_input_as_handled()
		return true
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		if event.pressed:
			_building_wheel_had_selection = not _building_blueprint.is_empty()
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			var wheel_center := get_viewport().get_visible_rect().size * 0.5
			Input.warp_mouse(wheel_center)
			_hud.show_build_wheel(wheel_center)
		else:
			if not _hud.build_wheel.visible:
				return false
			var locked: bool = not _hud.build_wheel.unavailable_reason_at(event.position).is_empty()
			var picked: String = _hud.choose_build_wheel_at(event.position)
			if picked.is_empty() and not locked and _building_wheel_had_selection:
				_building_blueprint = ""
				_displayed_placement = {}
				_view.hide_build_preview()
				_hud.set_status(Locale.tr_key("status.continuous.construction.has.been.canceled.f42d99"))
		get_viewport().set_input_as_handled()
		return true
	if event is InputEventMouseMotion and _hud.build_wheel.visible:
		_hud.preview_build_wheel_at(event.position)
		get_viewport().set_input_as_handled()
		return true
	return false

func _unhandled_input(event: InputEvent) -> void:
	if _dev_flying():
		return
	if not _world_ready or _world_sync_delayed or _shop_pose_sync_tick >= 0 or _world_modal_open() or not _world_input_has_focus() or _world_pointer_waits_for_capture(event):
		return
	if _inside and event is InputEventMouseButton:
		return
	if _link == null or _player_id == "":
		return
	# Released cursor (RTS control): _input already took the commands it wants.
	# The body does nothing: no attack, jump, reload, interact or weapon swap.
	if _rts_mode and _phase not in ["Selecting", "Countdown"]:
		return
	if _phase in ["Selecting", "Countdown"]:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			_request_spawn(event.position)
			get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		var order_activity: Dictionary = _hud._activity_state
		if _weapon == "activity_medic_heal_pistol":
			_medic_trigger = event.pressed and _hp > 0
			if _medic_trigger:
				_medic_heal_under_cursor()
				_next_medic_channel_ms = Time.get_ticks_msec() + 250
			get_viewport().set_input_as_handled()
			return
		if _hp > 0 and _guardian_commands_active(order_activity) and not _has_engineer_build_mode():
			if event.pressed:
				_attack_move_armed = false
				_guardian_order_start = event.position
				if event.shift_pressed:
					_issue_guardian_order("waypoint", event.position)
					_guardian_order_start = Vector2(-1, -1)
			else:
				if _guardian_order_start.x >= 0:
					if _guardian_order_start.distance_to(event.position) >= 8.0:
						_issue_guardian_order("area", _guardian_order_start, event.position)
					else:
						_order_at_cursor(event.position)
				_guardian_order_start = Vector2(-1, -1)
			get_viewport().set_input_as_handled()
			return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var activity: Dictionary = _hud._activity_state
		if event.pressed and _hp > 0 and not activity.is_empty():
			if _weapon == BUILD_TOOL:
				_build_target = _aimed_activity_id(false)
				if _build_target >= 0:
					_build_pulse()
					get_viewport().set_input_as_handled()
					return
			if not _active_blueprint().is_empty():
				_activity_action("activityBlueprint", {"structure": _building_blueprint})
				get_viewport().set_input_as_handled()
				return
			if _weapon == "activity_medic_heal_pistol":
				_begin_trigger()
				get_viewport().set_input_as_handled()
				return
		# Guardians select with the left button even while holding a profession
		# gun. A click that hits no monster still fires that gun.
		if _hp > 0 and _guardian_commands_active(activity) and not _has_engineer_build_mode():
			if event.pressed:
				_guardian_selection_start = event.position
				_guardian_route_edit = {} if _attack_move_armed else _route_point_at(event.position)
				if not _guardian_route_edit.is_empty():
					_hud.set_status(Locale.tr_key("status.selected.waypoint.drag.to.move.pageup.page.50e0a3"))
			else:
				if _guardian_selection_start.x >= 0:
					if _attack_move_armed:
						var attack_tile: Vector2i = _view.tile_at(event.position)
						var attack_enemy := _enemy_at(attack_tile)
						var attack_structure := _structure_at(attack_tile)
						if attack_enemy != "":
							_issue_guardian_order("attackPlayer", event.position, event.position, attack_enemy)
						elif attack_structure >= 0:
							_issue_guardian_order("attackStructure", event.position, event.position, "", attack_structure)
						else:
							_issue_guardian_order("attackMove", _guardian_selection_start, event.position)
						_attack_move_armed = false
					elif not _guardian_route_edit.is_empty():
						if _guardian_selection_start.distance_to(event.position) >= 8.0:
							_update_selected_route_point(event.position)
					elif not _apply_guardian_click(_guardian_selection_start, event.position, event.shift_pressed):
						_send_attack()
				_guardian_selection_start = Vector2(-1, -1)
			get_viewport().set_input_as_handled()
			return
		if not event.pressed:
			return
		if _hp > 0:
			_begin_trigger()
		return
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var key := event as InputEventKey
	if _hp <= 0:
		return
	var guardian := _guardian_commands_active(_hud._activity_state)
	var guardian_role := _is_local_guardian(_hud._activity_state)
	var slot: int = _key_bindings.weapon_slot(key, guardian)
	if guardian and (key.physical_keycode == KEY_SPACE or key.keycode == KEY_SPACE):
		_guardian_camera_focus = Vector2(-1, -1)
		_view.follow_local_player()
		_hud.set_status(Locale.tr_key("status.positioned.to.the.character.26081b"))
		get_viewport().set_input_as_handled()
	elif not guardian and _bound_action(key, &"jump"):
		_try_jump_or_climb(key.shift_pressed, key.ctrl_pressed)
		get_viewport().set_input_as_handled()
	elif _guardian_command_key(key):
		get_viewport().set_input_as_handled()
	elif _bound_action(key, &"interact"):
		var activity: Dictionary = _hud._activity_state
		if not activity.is_empty():
			_package_target = _aimed_activity_id(true)
			if _package_target >= 0:
				_package_started = Time.get_ticks_msec()
				get_viewport().set_input_as_handled()
				return
			var turret := _interaction_structure()
			if not turret.is_empty():
				if not turret.complete or not MOUNTED_GUNS.has(turret.kind):
					get_viewport().set_input_as_handled()
					return
				_requested_mount = int(turret.id)
				_held_fire_weapon = ""
				_build_target = -1
				_send_type("activityMountTurret", {"structureId": _requested_mount})
				get_viewport().set_input_as_handled()
				return
			var ship := Vector2(float(activity.get("shipX", -1000)) + 0.5, float(activity.get("shipY", -1000)) + 0.5)
			if _hud.toggle_activity_panel(_visual.distance_to(ship) <= 1.75, guardian_role):
				_first_match_guide.record(&"interact")
				get_viewport().set_input_as_handled()
				return
			if _visual.distance_to(ship) <= 1.75:
				get_viewport().set_input_as_handled()
				return
		var shop_id := "shop_0"
		if not _shops.is_empty():
			shop_id = str(_shops[0].get("id", "shop_0"))
		_send_type("shopDoorEnter", {"shopId": shop_id})
	elif key.keycode == KEY_P:
		_send_type("shopToggle", {})
	elif _bound_action(key, &"reload"):
		_request_reload()
	elif slot > 0:
		_hud.bag.request_weapon_slot(slot)
	elif key.keycode == KEY_V:
		_guardian_camera_focus = Vector2(-1, -1)
		_view.follow_local_player()
		_hud.set_status(Locale.tr_key("status.returned.to.the.character.s.point.of.view.908b8c"))
	elif key.keycode == KEY_DELETE:
		var activity: Dictionary = _hud._activity_state
		if not activity.is_empty() and _is_local_guardian(activity):
			if not _guardian_route_edit.is_empty():
				_send_type("activityRemoveMonsterWaypoint", {"monsterId": int(_guardian_route_edit.get("monsterId", 0)), "waypointIndex": int(_guardian_route_edit.get("waypointIndex", -1))})
				_guardian_route_edit = {}
				_hud.set_status(Locale.tr_key("status.the.selected.waypoint.has.been.deleted.fc2d14"))
			else:
				_send_type("activityClearMonsterOrders", {"monsterIds": _selected_or_owned_monsters(activity)})
				_hud.set_status(Locale.tr_key("status.the.path.and.attack.area.of.the.selected.m.196c98"))
	elif key.keycode == KEY_PAGEUP:
		_update_selected_route_point(Vector2(-1, -1), 1_000)
	elif key.keycode == KEY_PAGEDOWN:
		_update_selected_route_point(Vector2(-1, -1), -1_000)

func _on_connect_requested(host: String, port_text: String, key: String, world_id: String) -> void:
	if port_text == "" or world_id == "":
		_hud.set_status(Locale.tr_key("status.port.and.world.cannot.be.empty.559ee7"))
		return
	if key == "":
		key = _key
	_begin(host, int(port_text), key, world_id)

func _reconnect() -> void:
	_recovery_timer.stop()
	_recovery_attempt = 0
	_start_saved_retry()

func _start_saved_retry() -> void:
	if _port != 0 and _hud.visible and not _world_ready:
		_begin(_host, _port, _key, _world_id, true)

func _reset_recovery() -> void:
	_recovery_timer.stop()
	_recovery_attempt = 0
	_resume_player_id = ""

func _connection_stage(title: String, detail: String) -> void:
	if _recovery_attempt > 0:
		detail += Locale.tr_key("status.retry.time.s.b5bae7") % [_recovery_attempt, RECONNECT_BACKOFF.size()]
	_hud.show_connection_state(title, detail, false, true, Locale.tr_key("status.cancel.reconnection.fe95f9") if _retrying else Locale.tr_key("settings.back.525f89"))

func _begin(host: String, port: int, key: String, world_id: String, retrying := false) -> void:
	if not retrying:
		_reset_recovery()
	_map_ready = false
	_world_ready = false
	_retrying = retrying
	_spawn_sent = false
	_spawn_confirmed = false
	_player_id = ""
	_clear_world_presentation()
	if not _resume_player_id.is_empty():
		_deployment_shoulder = _resume_shoulder
		_deployment_top_down = _resume_top_down
	_host = host
	_port = port
	_key = key
	_world_id = world_id
	if _link != null:
		_link.close()
		_link.queue_free()
	var link := LinkScript.new()
	add_child(link)
	_link = link
	link.session_ready.connect(_on_session)
	link.map_ready.connect(_on_map)
	link.vision_ready.connect(_on_vision)
	link.command_failed.connect(_on_command_failed)
	link.shop_receipt.connect(_on_shop_receipt)
	link.activity_notice.connect(_hud.show_activity_notice)
	link.dev_camera.connect(_on_dev_camera)
	link.world_sync_delayed.connect(_on_world_sync_delayed)
	link.failed.connect(_on_failed)
	_hud.set_status(Locale.tr_key("status.connecting.world.9c75bf") % [host, port, world_id])
	_connection_stage(Locale.tr_key("status.reconnecting.981c7a") if retrying else Locale.tr_key("status.connecting.50d957"), Locale.tr_key("status.waiting.for.server.response.4366ec"))
	var quick_play := _resume_player_id.is_empty() and OS.get_environment("PIXELGAME_CANONICAL_DEV_LAUNCH") == "1"
	link.start(host, port, key, world_id, quick_play)

func _on_dev_camera(settings: Dictionary) -> void:
	_view.set_camera(
		float(settings.get("height", 14.0)),
		float(settings.get("pitch", -30.0)),
		float(settings.get("horizontal", 0.0)),
		float(settings.get("depth", 16.0)),
	)

func _on_session(session: Dictionary) -> void:
	_player_id = str(session.get("playerId", ""))
	if bool(session.get("secure", false)):
		_on_failed("not_a_security_scheme")
		return
	if _player_id.is_empty():
		_on_failed("missing_actor")
		return
	_hud.set_status(Locale.tr_key("status.connected.to.loading.map.a9363e") % _player_id)
	_connection_stage(Locale.tr_key("status.loading.battlefield.a0a35a"), Locale.tr_key("status.receiving.map.a681e7"))
	if _spawn_sent:
		return
	if OS.get_environment("PIXELGAME_CANONICAL_DEV_LAUNCH") == "1":
		_spawn_sent = true
		return
	var spawn_x := OS.get_environment("PIXELGAME_SPAWN_X")
	var spawn_y := OS.get_environment("PIXELGAME_SPAWN_Y")
	if spawn_x == "" or spawn_y == "":
		return
	_spawn_sent = true
	_send({
		"protocolVersion": 1,
		"worldId": _world_id,
		"tick": 0,
		"eventSeq": 1,
		"type": "selectSpawn",
		"x": int(spawn_x),
		"y": int(spawn_y),
	})
	if OS.get_environment("PIXELGAME_PROBE") == "1":
		_send({
			"protocolVersion": 1,
			"worldId": _world_id,
			"tick": 0,
			"eventSeq": 1,
			"type": "input",
			"moveX": 1.0,
			"moveY": 0.0,
			"aim": 0.0,
			"x": 99,
		})
		_send({
			"protocolVersion": 1,
			"worldId": _world_id,
			"tick": 0,
			"eventSeq": 1,
			"type": "attack",
			"weaponId": "hammer",
		})

func _on_map(map_data: Dictionary) -> void:
	_map_width = int(map_data.get("width", 0))
	_map_height = int(map_data.get("height", 0))
	var baked: Dictionary = map_data.get("world", {}) if typeof(map_data.get("world")) == TYPE_DICTIONARY else {}
	if baked.is_empty():
		_terrain = str(map_data.get("tiles", ""))
	else:
		# Baked large world (docs/37): the client reads its own copy of the files.
		var problem := []
		_terrain = BakedWorldTiles.open(str(baked.get("id", "")), str(baked.get("hash", "")), problem)
		if _terrain == null:
			_terrain = ""
			_map_ready = false
			_on_failed(str(problem[0]) if not problem.is_empty() else "bad_map")
			return
	_map_ready = _map_width > 0 and _map_height > 0 and _terrain.length() == _map_width * _map_height
	if not _map_ready:
		_on_failed("bad_map")
		return
	_hud.shop_panel.set_catalog(map_data.get("shopCatalog", []))
	_view.show_map(_map_width, _map_height, _terrain)
	_setup_dev_fly(not baked.is_empty())
	_pan = Vector2(float(_map_width if _map_width > 0 else 16) * 0.5, float(_map_height if _map_height > 0 else 16) * 0.5)
	# The default arena sits south of the shop footprint.
	if str(map_data.get("mapId", "")) == "map_20260731_121503" and _map_width == 100 and _map_height == 100:
		_pan = Vector2(50, 64)
	if not baked.is_empty():
		var spawn: Array = baked.get("spawn", [])
		if spawn.size() == 2:
			_pan = Vector2(float(spawn[0]) + 0.5, float(spawn[1]) + 0.5)
	_view.place(ConfigScript.tile_to_world(_pan.x, _pan.y))
	_hud.set_status(Locale.tr_key("status.map.loaded.syncing.battlefield.6e4575"))
	_connection_stage(Locale.tr_key("status.syncing.battlefield.8ed255"), Locale.tr_key("status.waiting.for.the.first.battlefield.status.80349b"))

## Development-only free-fly camera, offered for the flat world opened from
## Dev Tools. It never reaches the server and is absent from normal play.
func _setup_dev_fly(flat_world: bool) -> void:
	var wanted := flat_world and OS.get_environment("PIXELGAME_CANONICAL_DEV_LAUNCH") == "1"
	if not wanted:
		if _dev_fly != null:
			_dev_fly.set_active(false)
			_dev_fly.queue_free()
			_dev_fly = null
		return
	if _dev_fly == null:
		_dev_fly = DevFlyScript.new()
		_dev_fly.name = "DevFlyCamera"
		add_child(_dev_fly)
	_dev_fly.view = _view
	_dev_fly.terrain = _view.get("_flat_terrain")

func _dev_flying() -> bool:
	return _dev_fly != null and _dev_fly.active

func _on_vision(vision: Dictionary) -> void:
	if not _map_ready or _player_id.is_empty():
		return
	if bool(vision.get("full", false)):
		_actors = {}
		_drops = {}
	_sync_projectile_snapshot(vision)
	for gone in vision.get("dropLeaves", []):
		_drops.erase(str(gone))
	for drop in vision.get("drops", []):
		var drop_id := str(drop.get("id", ""))
		_drops[drop_id] = drop
		_seen_drops[drop_id] = true
	for gone in vision.get("actorLeaves", []):
		_actors.erase(str(gone))
	var own_actor_updated := false
	for actor in vision.get("actors", []):
		var actor_id := str(actor.get("id", ""))
		own_actor_updated = own_actor_updated or actor_id == _player_id
		if actor_id != _player_id and _actors.has(actor_id) and int(actor.hp) > 0 and int(actor.hp) < int(_actors[actor_id].hp):
			_view.show_actor_hit(actor_id)
		actor["protectedUntil"] = Time.get_ticks_msec() + int(actor.get("protectionMs", 0))
		_actors[actor_id] = actor
		_seen[actor_id] = true
	if not _actors.has(_player_id):
		if _world_ready and bool(vision.get("full", false)):
			_on_failed("missing_actor")
		return
	var actor: Dictionary = _actors[_player_id]
	var server_pos := Vector2(float(actor["x"]), float(actor["y"]))
	var previous_inside := _inside
	var previous_shop := _shop
	var previous_phase := _phase
	var reported_inside := bool(vision.get("viewerInside", false))
	var vision_tick := int(vision.get("tick", 0))
	if _world_ready and reported_inside != _inside and not own_actor_updated:
		# Shop membership can be acknowledged before the next motion tick.
		# Never send a pose with coordinates from the other side of that boundary.
		if _shop_pose_sync_tick < 0:
			_shop_pose_sync_tick = vision_tick
		if vision_tick < _shop_pose_sync_tick + 2:
			_view.show_projectiles({}, Time.get_ticks_msec())
			return
	_shop_pose_sync_tick = -1
	_inside = reported_inside
	_shop = str(vision.get("viewerShop", ""))
	_shops = vision.get("shops", [])
	_phase = str(vision.get("viewerPhase", ""))
	var activity_state = vision.get("activity", {})
	# A newer vision in the same network batch carries a fresher full activity
	# snapshot (DevLink coalesces them); keep the applied one until it lands.
	var activity_superseded := bool(vision.get("activitySuperseded", false))
	if activity_superseded:
		activity_state = _hud._activity_state
	if activity_state is Dictionary and not activity_superseded:
		for row in activity_state.get("structures", []):
			if row.has("placement"):
				var placement: Dictionary = row.placement
				row.stackLevel = row.z
				row.x = float(placement.origin[0])/1000.0
				row.y = float(placement.origin[1])/1000.0
				row.z = float(placement.base)/1000.0
		_hud.show_activity_state(activity_state)
		_view.show_activity(activity_state)
		var ship_anchor: Node3D = _view.activity_ship_anchor() if activity_state.has_all(["shipX", "shipY"]) else null
		_hud.compass.set_target(ship_anchor, Locale.tr_key("status.spaceship.3deb18"), _view.marker, Vector3.UP * 5.0)
		_sync_turret(activity_state)
		_resolve_completed_activity_structures(activity_state)
		_activity_minimap.show_state(Vector2i(_map_width, _map_height), activity_state, _visual, _camera_focus_point(), true, _is_local_guardian(activity_state))
		_activity_minimap.set_heading(_view.facing_bearing() if _hud.top_down else _hud.compass.heading)
	var equipped_weapon := str(vision.get("viewerWeapon", ""))
	var mag := int(vision.get("viewerMag", 0))
	_sync_fire_feedback(equipped_weapon, mag, int(vision.get("viewerSlot", 3)))
	if equipped_weapon != _weapon:
		_medic_trigger = false
	_weapon = equipped_weapon
	_mag = mag
	_reserve = int(vision.get("viewerReserve", 0))
	var near_activity_ship := false
	if activity_state is Dictionary and not activity_state.is_empty():
		var ship = Vector2(float(activity_state.get("shipX", -10000)) + 0.5, float(activity_state.get("shipY", -10000)) + 0.5)
		near_activity_ship = server_pos.distance_to(ship) <= 2.0
	_hud.show_equipment(_weapon, _mag, _reserve, near_activity_ship)
	_dog_suppressed = bool(vision.get("viewerDogSuppressed", false))
	_apple = int(vision.get("viewerApple", 0))
	_food = vision.get("viewerFood", {"apple": _apple})
	_wood = int(vision.get("viewerWood", 0))
	_grass = int(vision.get("viewerGrass", 0))
	_using = str(vision.get("viewerUse", ""))
	_report_activity_fire_damage(activity_state, server_pos)
	_predictor.confirm(server_pos, int(vision.get("ackInput", 0)))
	var next_hp := int(vision.get("viewerHp", actor.get("hp", 0)))
	# Client pose is trusted in the local development mode. While traversing a
	# climb/jump, ignore a delayed zero-HP snapshot: the server replay can still
	# show this player as Alive with 100 HP, and showing the stale packet as a
	# death incorrectly sends the player back to map-click respawn.
	var airborne := _climb_direction != 0 or _jump_elapsed >= 0.0 or _elevation > 0.01
	if next_hp <= 0 and _hp > 0 and airborne and _phase == "Alive":
		next_hp = _hp
		_hud.set_status(Locale.tr_key("status.expired.life.status.during.climbing.has.be.b3bee3"))
	# A delayed zero-HP snapshot while the room still says Alive is the former
	# climb/reconnect regression. A real death changes viewerPhase to Selecting,
	# so it must pass through for activity printing and normal respawn handling.
	if next_hp > 0:
		_spawn_confirmed = true
	elif _spawn_confirmed and _phase == "Alive":
		next_hp = maxi(_hp, 1)
		_hud.set_status(Locale.tr_key("status.expired.vital.status.with.no.death.event.h.0fed37"))
	var downed := previous_phase == "Alive" and _last_hp > 0 and _phase == "Selecting" and next_hp <= 0
	var alive := next_hp > 0
	var redeployed := alive and _phase == "Alive" and _recovering_from_death
	if downed:
		_handle_local_down(server_pos)
	if _phase == "Countdown":
		_pan = server_pos
		_deployment_tile = Vector2i(floori(server_pos.x), floori(server_pos.y))
		_deployment_rejected_until = 0
	elif _phase == "Selecting" and previous_phase == "Countdown":
		_mark_rejected_deployment()
	elif alive and previous_phase != "Alive":
		_finish_deployment()
	_view.set_first_person(alive, _deployment_shoulder, _deployment_top_down)
	var animate_swap := _world_ready and previous_phase == "Alive" and _phase == "Alive" and alive and not _inside and not previous_inside and _view.mounted_id < 0
	_view.set_local_weapon(_weapon, animate_swap)
	_client_pose = vision.has("viewerMoveScale")
	_melee_damage = int(vision.get("viewerMeleeDamage", 50))
	_movement_scale = float(vision.get("viewerMoveScale", 1.0))
	var correction := _visual - server_pos
	# A trusted client already moves every frame. Pull it to the snapshot only
	# when the server itself jumped (a teleport), not when this snapshot is a
	# position from a few steps ago.
	var server_jump := server_pos.distance_to(_server_pos) if _server_pos_ready else correction.length()
	var relocated := next_hp <= 0 or not _visual_ready or previous_inside != _inside or previous_shop != _shop
	if _client_pose:
		relocated = relocated or server_jump >= TELEPORT_DISTANCE
	else:
		relocated = relocated or correction.length() >= TELEPORT_DISTANCE
	if relocated:
		_visual = server_pos
		_reset_climb()
		_visual_ready = next_hp > 0
		_camera_correction = Vector2.ZERO
	elif not _client_pose and correction.length() > SNAP_DISTANCE:
		_visual = server_pos
		_camera_correction = (_camera_correction + correction).limit_length(TELEPORT_DISTANCE)
	_server_pos = server_pos
	_server_pos_ready = true
	var shown := _visual
	var now := Time.get_ticks_msec()
	var others := {}
	var running_by_actor := {}
	var climbing := {}
	var skins := {}
	var aiming := {}
	var fallen := {}
	for id in vision.get("fallenActors", []):
		fallen[str(id)] = true
	for actor_id in _actors.keys():
		if str(actor_id) == _player_id:
			continue
		var other: Dictionary = _actors[actor_id]
		if int(other.get("hp", 0)) <= 0:
			fallen[str(actor_id)] = true
			continue
		var point := _draw_point(float(other["x"]), float(other["y"]))
		point.y += float(other.get("elevation", 0.0))
		others[str(actor_id)] = point
		running_by_actor[str(actor_id)] = other.get("running", false) if not str(actor_id).begins_with("bot-") else true
		climbing[str(actor_id)] = int(other.get("climb", 0))
		if other.has("skin"):
			skins[str(actor_id)] = int(other["skin"])
		if other.has("aim") and not str(actor_id).begins_with("bot-"):
			aiming[str(actor_id)] = float(other["aim"])
	var drop_points := {}
	for drop_id in _drops.keys():
		var drop: Dictionary = _drops[drop_id]
		drop_points[str(drop_id)] = ConfigScript.tile_to_world(float(drop["x"]), float(drop["y"]))
	_nearby_loot = vision.get("lootBoxes", {})
	_view.show_drops(drop_points)
	_cells = vision.get("cells", [])
	_view.show_cells(_cells)
	_view.show_bombs(vision.get("resourceBombs", []))
	_view.show_shops(_shops)
	var shots := _remote_shots
	if _client_pose:
		shots = shots.duplicate()
		shots.merge(_combat.points())
	_view.show_projectiles(shots, now, _combat.velocities())
	if alive:
		if _phase == "Alive" and previous_phase != "Alive" and not _inside and (_resume_player_id.is_empty() or _player_id != _resume_player_id):
			var showcase_direction := Vector2.ZERO
			if _frame_showcase_on_entry and activity_state is Dictionary:
				for monster in activity_state.get("monsters", []):
					if monster.get("kind") == "flying" and monster.get("ownerId") == "developer-showcase" and int(monster.get("hp", 0)) > 0:
						showcase_direction = Vector2(float(monster["posXMilli"]), float(monster["posYMilli"])) / 1000.0 - shown
						break
			_frame_showcase_on_entry = false
			_view.frame_deployment(_local_draw_point(), showcase_direction)
		_view.show_actors(others, _local_draw_point(), now, climbing, aiming, fallen, running_by_actor, skins)
	else:
		_view.show_actors(others, ConfigScript.tile_to_world(_pan.x, _pan.y), now, climbing, aiming, fallen, running_by_actor, skins)
	_authority = shown
	if downed or redeployed:
		if not _world_modal_open() and get_window().has_focus():
			_view.combat_feedback().set_numbers_visible(true)
			_view.combat_feedback().present_life_transition(downed)
	if downed:
		_audio.play_combat("downed")
	elif alive and _last_hp > 0 and next_hp < _last_hp:
		# The snapshot has no attacker bearing. Fire also stays directionless.
		var hurt_direction := HitFeelScript.permitted_hurt_direction(Vector2.ZERO, activity_state, server_pos)
		_view.present_local_damage(_last_hp - next_hp, hurt_direction)
		_audio.play_combat("hurt")
	elif _last_hp > 0 and next_hp - _last_hp >= 12:
		_audio.play_combat("recover")
	if redeployed or (alive and previous_phase == "Countdown"):
		_audio.play_ui("deploy_ready")
	_recovering_from_death = _recovering_from_death and not alive
	_last_hp = next_hp
	_hp = next_hp
	_sync_combat_conditions(actor, activity_state, server_pos, now)
	_sync_reload_feedback()
	if _hp <= 0 or _inside or _dog_suppressed or not (activity_state is Dictionary) or activity_state.is_empty():
		_exit_turret(true)
	# First person keeps the (head-trimmed) body: its arms hold the weapon and it
	# casts the player's full shadow.  Hiding it here every snapshot used to
	# undo the view's full-body first person in the running game.
	_view.marker.visible = alive and _view.mounted_id < 0 and _view.local_body_shown()
	_sync_health_bars(activity_state)
	if _dog_suppressed:
		_hud.set_status(Locale.tr_key("status.you.are.being.suppressed.by.the.robot.dog.5c6e59"))
	elif _phase == "Countdown":
		_view.set_local_player_motion(Vector2.ZERO)
	_gold = int(vision.get("viewerGold", 0))
	_satiety = int(vision.get("viewerSatiety", 0))
	var shop_state = vision.get("shopView", {})
	if not (shop_state is Dictionary):
		shop_state = {}
	_hud.show_shop(_inside, _hp > 0, shop_state, _gold)
	_sync_shop_feedback(shop_state, previous_inside, previous_phase)
	_view.show_merchants(shop_state.get("merchants", []) if _inside else [])
	_command_seq = int(vision.get("commandSeq", 0))
	_tick = int(vision.get("tick", 0))
	var note := ""
	if _errors.size() > 0:
		note = _errors[_errors.size() - 1]
	_skin_picker.visible = _phase == "Selecting" and _map_ready
	if _phase == "Countdown":
		_hud.set_status(Locale.tr_key("status.about.to.be.born.can.be.moved.after.the.co.b88b12"))
	elif _phase == "Selecting" and _map_ready:
		_hud.set_status(Locale.tr_key("status.you.cannot.spawn.in.this.location.please.c.2ed453") if note == "invalid_spawn" else Locale.tr_key("status.tap.an.empty.spot.on.the.map.to.select.you.8cc241"))
	else:
		_hud.show_authority(_player_id, shown.x, shown.y, _tick, _hp, _gold, _satiety, _shop, _inside, _display_error(note), _phase, _weapon, _mag, _reserve)
	var previous_inventory := _inventory
	_inventory = vision.get("viewerInventory", {}).duplicate()
	_inventory["slot"] = int(vision.get("viewerSlot", 3))
	_inventory.merge(_food, true)
	_inventory.merge({"wood": _wood, "grass": _grass, "weapon": _weapon, "mag": _mag, "reserve": _reserve, "hp": _hp, "satiety": _satiety, "gold": _gold, "using": _using}, true)
	if alive:
		_hud.bag.observe_weapon_slots(_inventory)
	if _world_ready and previous_phase == "Alive" and _phase == "Alive" and alive and not _inside and not previous_inside and not _loot_panel.visible:
		if _resource_gains.report(previous_inventory, _inventory):
			_audio.play_ui("resource_gain")
	var caps: Dictionary = activity_state.get("playerMaxHp", {})
	_hud.show_vitals(_hp, maxi(int(caps.get(_player_id, 100)), _hp), _equipped_item("head"), _equipped_item("body"), _satiety)
	var carried := {"apple": _apple, "wood": _wood, "grass": _grass}
	if _food is Dictionary:
		for key in ["food", "pie", "wine", "bakedApple", "baked_apple"]:
			carried[key] = int(_food.get(key, 0))
		if int(carried.get("bakedApple", 0)) == 0:
			carried["bakedApple"] = int(carried.get("baked_apple", 0))
	_hud.show_pack(carried)
	_hud.show_weapon_slots(int(_inventory["slot"]), _equipped_item("primary"), _equipped_item("secondary"))
	_hud.show_player_phase(_phase, _hp, activity_state, _player_id)
	_hud.show_squad(_squad_rows(activity_state, caps))
	if _loot_panel.visible:
		var id := _loot_panel.box_id
		if _hp <= 0:
			_loot_panel.dismiss()
		else:
			_loot_panel.sync_snapshot(_nearby_loot.get(id), _inventory, int(vision.get("eventSeq", 0)))
	if _bag:
		if _hp <= 0:
			_close_bag()
		else:
			_hud.bag.present(_inventory)
	if not _world_ready:
		_world_ready = true
		_link.mark_world_ready()
		_hud.clear_connection_state()
		# Quick play spawns without the respawn panel, so the chosen character
		# (Leader 03 by default) is announced here; the server arms it to match.
		if OS.get_environment("PIXELGAME_CANONICAL_DEV_LAUNCH") == "1" and _skin_picker.selected != _sent_skin and _skin_picker.selected >= 0:
			_sent_skin = _skin_picker.selected
			_send_type("chooseSkin", {"skin": _sent_skin})
		if _retrying:
			var resumed := _player_id == _resume_player_id and _phase == "Alive" and _hp > 0
			_hud.show_action_notice(Locale.tr_key("status.original.role.restored.5082aa") if resumed else Locale.tr_key("status.connection.restored.7d14e0"))
		_reset_recovery()
		_retrying = false
	if _link != null:
		_link.note_world_state(int(vision.get("viewSeq", 0)))
	_write_proof()

func _equipped_item(key: String) -> String:
	var item = _inventory.get(key)
	return item if item is String else ""

func _sync_combat_conditions(actor: Dictionary, activity: Dictionary, position: Vector2, now: int) -> void:
	if _phase != "Alive" or _hp <= 0 or _inside:
		_combat_conditions.clear()
		return
	var ceasefire: bool = activity.get("phase", "") == "globalCeasefire"
	var protected_area := not _is_local_guardian(activity) and ActivityHitFeedback.inside_immunity_zone(activity, position)
	var can_signal_recovery := _world_ready and not _world_sync_delayed and not _world_modal_open() and _world_input_has_focus()
	_combat_conditions.present_snapshot(_dog_suppressed, ceasefire, protected_area,
		int(actor.get("protectedUntil", 0)), can_signal_recovery, now)

func _report_activity_fire_damage(activity_state: Dictionary, player_position: Vector2) -> void:
	# Guardians are immune to fire; the server would only reject the report.
	if activity_state.is_empty() or _player_id.is_empty() or _phase != "Alive" or _is_local_guardian(activity_state):
		return
	var now := Time.get_ticks_msec()
	var inside_fire :=HitFeelScript.inside_fire_zone(activity_state, player_position)
	if inside_fire:
		_fire_tail_until_ms = now + 2_000
	if not inside_fire and now >= _fire_tail_until_ms:
		return
	if now - _last_fire_damage_ms < 1_000:
		return
	_last_fire_damage_ms = now
	_send_type("activityFireDamage", {"targetId": _player_id, "amount": 20 if inside_fire else 10})

func _local_draw_point() -> Vector3:
	var displayed := _visual + _camera_correction
	return _draw_point(displayed.x, displayed.y) + Vector3.UP * _elevation

func _visible_cells() -> Array:
	# Cells are only delivered with the latest vision packet. Keep this cache
	# separate from terrain because cells can be destroyed while the map does not.
	return _cells

func _sync_projectile_snapshot(vision: Dictionary) -> void:
	# AOI projectiles are a delta. Owned shots are a separate full snapshot.
	var owned: Array = vision.get("ownedShots", [])
	_combat.sync_shots(owned)
	if _fire_drill:
		for shot in owned:
			var shot_id := str(shot.get("id", ""))
			if shot.has("clientLaunch") and not _drill_seen_shots.has(shot_id):
				_drill_seen_shots[shot_id] = true
				var launch: Array = shot.clientLaunch
				print("FIRE_TRACE client launch t=%d x=%.3f z=%.3f" % [Time.get_ticks_msec(), float(launch[0]), float(launch[1])])
	if bool(vision.get("full", false)):
		_remote_shots.clear()
	for shot in owned:
		_remote_shots.erase(str(shot.id))
	for gone in vision.get("projectileLeaves", []):
		_remote_shots.erase(str(gone))
	for shot in vision.get("projectiles", []):
		var id := str(shot.get("id", ""))
		if id.is_empty():
			continue
		if _combat.owns(id):
			_remote_shots.erase(id)
			continue
		var shot_x := float(shot.get("x", 0))
		var shot_y := float(shot.get("y", 0))
		# A client-launched shot's elevation is its world height (launch height
		# plus climb); a server bullet without one flies 0.45 m over the ground.
		if shot.has("elevation"):
			_remote_shots[id] = Vector3(shot_x, float(shot.elevation), shot_y)
		else:
			_remote_shots[id] = ConfigScript.tile_to_world(shot_x, shot_y) + Vector3.UP * 0.45

func _on_command_failed(code: String) -> void:
	if code in ["turret_occupied", "turret_not_near", "turret_not_mounted", "turret_required"]:
		_exit_turret(false)
	if not _errors.has(code):
		_errors.append(code)
	var detail := _display_error(code)
	_hud.set_status(Locale.tr_key("status.server.message.072888") % detail)
	_hud.show_activity_action_error(code, detail)
	if _loot_panel.resolve_failure(code):
		_write_proof()
		return
	var show_trade_notice: bool = not _hud.shop_panel.pending_feedback_visible()
	if _hud.shop_panel.failure(code):
		if show_trade_notice and _hp > 0:
			_hud.show_action_notice(detail, &"trade_error", true)
		if _hp > 0:
			_audio.play_ui("ui_denied")
		_write_proof()
		return
	if code in ["empty_weapon_slot", "bad_weapon_slot"]:
		_hud.bag.reject_weapon_slot(code)
		_write_proof()
		return
	if code in ["invalid_spawn", "spawn_not_allowed", "spawn_blocked"]:
		if _phase == "Selecting":
			_mark_rejected_deployment()
			_hud.show_spawn_rejected(detail)
			_audio.play_ui("ui_denied")
	elif not _combat_conditions.covers_rejection(code):
		if code in ["global_ceasefire", "attack_blocked", "dog_suppressed"]:
			_hud.show_action_notice(detail, &"fire_denied", true, true)
		elif detail != code and code not in ["move_blocked", "turret_cooldown", "profession_weapon_cooldown"]:
			_hud.show_action_notice(detail, StringName(code), true)
	if code in ["not_enough_gold", "not_enough_materials", "blueprint_locked", "turret_occupied", "shop_not_still", "shop_full", "not_near_door"]:
		_audio.play_ui("ui_denied")
	_write_proof()

func _display_error(code: String) -> String:
	var labels := {
		"": "",
		"invalid_spawn": Locale.tr_key("status.cannot.spawn.at.this.location.2ff74e"),
		"spawn_not_allowed": Locale.tr_key("status.cannot.be.born.at.this.time.742658"),
		"spawn_blocked": Locale.tr_key("status.the.deployment.point.is.already.occupied.p.57644d"),
		"move_blocked": Locale.tr_key("status.cannot.move.here.a98e17"),
		"global_ceasefire": FIRE_CEASEFIRE_TEXT,
		"attack_blocked": Locale.tr_key("status.attacks.are.not.allowed.in.this.area.e675d3"),
		"immunity_zone": Locale.tr_key("status.hits.within.the.damage.free.zone.are.inval.67d89c"),
		"dog_suppressed": FIRE_SUPPRESSED_TEXT,
		"monsters_not_active": Locale.tr_key("status.the.monster.has.not.yet.entered.the.contro.3c4a1c"),
		"monster_control_required": Locale.tr_key("status.please.select.the.monster.you.want.to.cont.2ff36d"),
		"guardian_required": Locale.tr_key("status.only.guardians.can.perform.this.action.6a8154"),
		"builder_required": Locale.tr_key("status.only.engineers.can.build.construct.maintai.8dca24"),
		"engineer_required": Locale.tr_key("status.only.engineers.can.build.construct.maintai.8dca24"),
		"technician_required": Locale.tr_key("status.only.technicians.can.operate.fortification.5f0e27"),
		"medic_required": Locale.tr_key("status.treatment.functions.are.for.physician.use.cd98a9"),
		"profession_required": Locale.tr_key("activity.controls.please.select.a.profession.first.84ef2e"),
		"profession_cooldown": Locale.tr_key("status.class.change.is.still.on.cooldown.6d0f2d"),
		"construction_locked": Locale.tr_key("structures.cannot.be.built.at.this.stage.8beb48"),
		"outside_build_area": Locale.tr_key("status.outside.the.starship.construction.area.8b8b94"),
		"build_height_limit": Locale.tr_key("status.a.maximum.of.five.floors.can.be.built.822861"),
		"structure_occupied": Locale.tr_key("status.there.is.already.a.fortification.at.this.l.7f7cff"),
		"unsupported_blueprint": Locale.tr_key("status.the.blueprint.can.t.be.placed.here.06b156"),
		"blueprint_locked": Locale.tr_key("status.this.blueprint.has.not.been.unlocked.yet.49555c"),
		"insufficient_supply": Locale.tr_key("activity.controls.insufficient.starship.supplies.b14203"),
		"supply_store_too_full": Locale.tr_key("status.insufficient.space.in.the.supply.depot.una.4518cb"),
		"structure_destroyed": Locale.tr_key("status.the.fortification.has.been.destroyed.352359"),
		"structure_not_buildable": Locale.tr_key("status.this.structure.cannot.continue.to.be.built.4415fa"),
		"repair_not_needed": Locale.tr_key("status.this.fortification.does.not.need.to.be.rep.84f4ce"),
		"turret_occupied": Locale.tr_key("status.the.turret.is.being.controlled.by.another.06e79c"),
		"turret_not_near": Locale.tr_key("status.please.approach.the.turret.a524f5"),
		"turret_not_mounted": Locale.tr_key("status.left.the.turret.befc10"),
		"turret_required": Locale.tr_key("status.please.select.an.operable.turret.484979"),
		"turret_target_out_of_range": Locale.tr_key("status.target.is.out.of.turret.range.0d2ef8"),
		"turret_cooldown": Locale.tr_key("status.turret.cooling.down.32ed8a"),
		"turret_reloading": Locale.tr_key("status.the.turret.is.reloading.f77c63"),
		"printer_locked": Locale.tr_key("status.the.printer.cannot.be.used.at.this.time.30afbc"),
		"printer_busy": Locale.tr_key("status.printer.busy.ff4e3c"),
		"printer_empty": Locale.tr_key("status.no.players.waiting.to.respawn.6e105a"),
		"healing_locked": Locale.tr_key("status.cannot.be.treated.at.this.time.04c43d"),
		"burst_heal_cooldown": Locale.tr_key("status.healing.skill.is.on.cooldown.9b37f4"),
		"not_enough_gold": Locale.tr_key("shop.gold.tidak.cukup.768ce2"),
		"not_enough_materials": Locale.tr_key("shop.insufficient.material.8efcd4"),
		"shop_not_still": Locale.tr_key("status.after.standing.still.for.3.seconds.you.can.95e6f0"),
		"shop_full": Locale.tr_key("status.the.store.is.full.please.try.again.later.c432a7"),
		"shop_not_alive": Locale.tr_key("status.unable.to.access.the.store.at.this.time.4d5b95"),
		"not_near_door": Locale.tr_key("status.please.move.closer.to.the.store.entrance.f.4e889e"),
		"not_in_shop": Locale.tr_key("status.transaction.not.completed.please.go.to.the.87bc28"),
		"not_near_merchant": Locale.tr_key("status.transaction.incomplete.please.approach.the.0b4a7e"),
		"need_weapon": Locale.tr_key("status.please.purchase.the.corresponding.weapon.f.03cc2c"),
		"craft_full": Locale.tr_key("status.the.item.has.reached.the.carrying.limit.d75b35"),
		"unknown_item": Locale.tr_key("status.the.current.item.is.unavailable.2dad9b"),
		"unknown_weapon": Locale.tr_key("status.current.weapon.unavailable.648f92"),
		"unknown_armor": Locale.tr_key("status.current.armor.is.unavailable.911e28"),
		"unknown_craft": Locale.tr_key("status.current.recipe.is.unavailable.25d543"),
		"knife_not_sold": Locale.tr_key("status.this.weapon.is.not.sold.over.the.counter.e6e2b6"),
		"buy_failed": Locale.tr_key("shop.transaction.incomplete.13c1ce"),
		"loot_changed": Locale.tr_key("status.the.equipment.list.has.changed.please.try.eac8bc"),
		"loot_unavailable": Locale.tr_key("status.equipment.box.is.no.longer.available.9364e6"),
		"cannot_use": Locale.tr_key("status.this.item.cannot.be.used.at.this.time.eea778"),
		"bad_weapon_slot": Locale.tr_key("status.invalid.weapon.slot.cece93"),
		"empty_weapon_slot": Locale.tr_key("status.the.weapon.slot.is.empty.695b61"),
	}
	return str(labels.get(code, code))

func _on_failed(code: String) -> void:
	var was_ready := _world_ready
	if was_ready:
		_resume_player_id = _player_id
		_resume_shoulder = _deployment_shoulder
		_resume_top_down = _deployment_top_down
	_recovery_timer.stop()
	_world_ready = false
	_map_ready = false
	_player_id = ""
	if _link != null:
		_link.close()
	_clear_world_presentation()
	_errors.append(code)
	_hud.set_status(Locale.tr_key("status.connection.failed.784d76") % code)
	var detail := str({
		"connect_failed": Locale.tr_key("status.the.server.is.temporarily.unreachable.conf.d1149e"),
		"connection_lost": Locale.tr_key("status.the.connection.to.the.server.has.been.inte.4ec2aa"),
		"connect_timeout": Locale.tr_key("status.the.server.did.not.respond.within.the.spec.e7c68d"),
		"world_timeout": Locale.tr_key("status.failed.to.load.the.battlefield.within.the.7e229e"),
		"sync_timeout": Locale.tr_key("status.the.server.is.temporarily.not.sending.new.e16c13"),
	}.get(code, Locale.tr_key("status.the.battlefield.failed.to.load.please.try.1eba31")))
	_write_proof()
	if OS.get_environment("PIXELGAME_PROOF") != "":
		get_tree().quit(0)
		return
	if not _resume_player_id.is_empty() and code in RECOVERABLE_CONNECTION_ERRORS and _recovery_attempt < RECONNECT_BACKOFF.size():
		var delay: float = RECONNECT_BACKOFF[_recovery_attempt]
		_recovery_attempt += 1
		_retrying = true
		_hud.show_connection_state(Locale.tr_key("status.connection.was.interrupted.a5a635"), Locale.tr_key("status.retry.in.1f.seconds.time.s.cfaaa2") % [delay, _recovery_attempt, RECONNECT_BACKOFF.size()], false, true, Locale.tr_key("status.cancel.reconnection.fe95f9"))
		_recovery_timer.start(delay)
		return
	_hud.show_connection_state(Locale.tr_key("status.failed.to.restore.connection.fc8526") if not _resume_player_id.is_empty() else Locale.tr_key("status.failed.to.enter.the.battlefield.6c53c4"), detail, true, true)
	_audio.play_ui("ui_denied")

func _clear_world_presentation() -> void:
	_world_sync_delayed = false
	_network_sync_status.hide()
	_combat_conditions.clear()
	_first_match_guide.update_context(0.0, false, true, false)
	_exit_turret(false)
	_reset_climb()
	_finish_deployment()
	_recovering_from_death = false
	_deployment_shoulder = true
	_view.set_first_person(false)
	_view.marker.hide()
	_view.set_health_roster("", 0, {}, {})
	_view.combat_feedback().clear_combat_feedback()
	_view.show_actors({}, _view.marker.position, Time.get_ticks_msec())
	_view.show_drops({})
	_view.show_projectiles({}, Time.get_ticks_msec())
	_view.show_cells([])
	_view.show_bombs([])
	_view.show_activity({})
	_hud.compass.set_target(null)
	_update_battle_indicators(false, false)
	_view.show_merchants([])
	_view.hide_build_preview()
	_activity_minimap.hide()
	_audio.stop_all()
	_use_hint.clear_hint()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_menu.close()
	_close_bag()
	_loot_panel.dismiss()
	_resource_gains.clear()
	_hud.hide_build_wheel()
	_hud.show_shop(false, false, {}, 0)
	_hud.shop_panel.reset_transactions()
	_hud.bag.clear_selection_feedback()
	_hud.clear_player_state()
	_actors.clear()
	_drops.clear()
	_cells.clear()
	_shops.clear()
	_nearby_loot.clear()
	_inventory.clear()
	_errors = PackedStringArray()
	_combat.reset()
	_remote_shots.clear()
	_predictor = PredictorScript.new()
	_movement_scale = 1.0
	_client_pose = false
	_server_pos_ready = false
	_visual_ready = false
	_camera_correction = Vector2.ZERO
	_hp = 0
	_last_hp = -1
	_dog_suppressed = false
	_inside = false
	_shop_channel_active = false
	_shop_pose_sync_tick = -1
	_shop = ""
	_phase = ""
	_held_fire_weapon = ""
	_unsettled_fire_feedback.clear()
	_reload_weapon = ""
	_build_target = -1
	_package_target = -1
	_building_blueprint = ""
	_displayed_placement.clear()
	_activity_structure_completion.clear()

func _sync_health_bars(activity_state) -> void:
	var activity: Dictionary = activity_state if activity_state is Dictionary else {}
	var caps: Dictionary = activity.get("playerMaxHp", {})
	var actors := {}
	for actor_id in _actors.keys():
		var actor: Dictionary = _actors[actor_id]
		var hp := int(actor.get("hp", 0))
		var max_hp := int(caps.get(str(actor_id), 100))
		actors[str(actor_id)] = {"hp": hp, "max": maxi(max_hp, hp)}
	_view.set_health_roster(_player_id, _hp, actors, activity)

func _draw_point(x: float, y: float) -> Vector3:
	if _inside:
		for shop in _shops:
			if str(shop.get("id", "")) == _shop:
				x += float(shop.get("x", 0))
				y += float(shop.get("y", 0))
				break
	return ConfigScript.tile_to_world(x, y)

func _mouse_aim() -> float:
	if _view.first_person:
		return PI / 2.0 - _view.first_person_yaw
	var ground: Vector3 = _view.ground_point(get_viewport().get_mouse_position())
	var origin := _local_draw_point()
	return atan2(ground.z - origin.z, ground.x - origin.x)

func _begin_trigger() -> void:
	if not FIRE_INTERVAL_MS.has(_weapon):
		_send_attack()
		return
	_held_fire_weapon = _weapon
	_fire_trigger(Time.get_ticks_msec())

func _fire_trigger(now: int) -> void:
	if now < _next_trigger_ms:
		return
	_next_trigger_ms = now + int(FIRE_INTERVAL_MS[_weapon])
	if _weapon == "activity_medic_heal_pistol":
		_medic_left_click()
	else:
		_send_attack()

func _red_soldier_reloading() -> bool:
	var pose := _view._soldier_pose
	return is_instance_valid(pose) and pose.active and pose.reloading()

func _request_reload() -> void:
	_send_type("reload", {})
	var profile: Vector2 = ViewScript.SoldierPose.RELOAD.get(_weapon, Vector2.ZERO)
	var now := Time.get_ticks_msec()
	if profile == Vector2.ZERO or _red_soldier_reloading() or (_reload_weapon == _weapon and now < _reload_deadline_ms):
		return
	if _mag >= int(profile.x):
		_hud.show_action_notice(Locale.tr_key("status.magazine.is.full.311fed"), &"reload", false, true)
		return
	if _reserve <= 0:
		_hud.show_action_notice(Locale.tr_key("status.no.spare.ammunition.691925"), &"reload", true, true)
		return
	_reload_weapon = _weapon
	_reload_mag = _mag
	_reload_reserve = _reserve
	_reload_deadline_ms = now + int(profile.y * 1000.0) + 1_000
	_view.play_local_pose("reload")
	_audio.play_combat("reload_start")
	_hud.show_reload_status(Locale.tr_key("status.reloading.6a8d4d"))

func _sync_reload_feedback() -> void:
	if _reload_weapon.is_empty():
		return
	if _weapon != _reload_weapon or _hp <= 0 or _inside:
		_reload_weapon = ""
	elif _mag > _reload_mag and _reserve < _reload_reserve:
		_reload_weapon = ""
		_first_match_guide.record(&"reload")
		_audio.play_combat("reload_ready")
		_hud.show_action_notice(Locale.tr_key("status.reload.complete.13de8d"), &"reload", false, true)
	elif Time.get_ticks_msec() >= _reload_deadline_ms:
		_reload_weapon = ""
		_hud.show_action_notice(Locale.tr_key("status.reloading.not.completed.c57000"), &"reload", true, true)
	if _reload_weapon.is_empty():
		_hud.show_reload_status("")

func _firearm_block_reason() -> String:
	if _hud._activity_state.get("phase", "") == "globalCeasefire":
		return FIRE_CEASEFIRE_TEXT
	if _dog_suppressed:
		return FIRE_SUPPRESSED_TEXT
	if _hud.bag.pending_slot != 0:
		return Locale.tr_key("status.switching.weapons.89cdc1")
	return ""

func _expire_fire_feedback(now: int) -> void:
	while not _unsettled_fire_feedback.is_empty() and _unsettled_fire_feedback[0] <= now:
		_unsettled_fire_feedback.pop_front()

func _sync_fire_feedback(weapon: String, mag: int, slot: int) -> void:
	if weapon != _weapon or slot != int(_inventory.get("slot", slot)) or mag > _mag or _phase != "Alive":
		_unsettled_fire_feedback.clear()
		return
	_expire_fire_feedback(Time.get_ticks_msec())
	# A magazine decrease bounds outstanding visuals. It does not identify a
	# specific trigger, and no success feedback is emitted from this delta.
	for index in mini(maxi(0, _mag - mag), _unsettled_fire_feedback.size()):
		_unsettled_fire_feedback.pop_front()

func _send_attack() -> void:
	if _inside or _climb_direction != 0 or _red_soldier_reloading():
		return
	# Empty hands and the build tool never attack.
	if _weapon.is_empty() or _weapon == BUILD_TOOL:
		return
	var weapon_aim := _mouse_aim()
	var melee := _weapon == "hammer"
	if melee:
		_start_melee()
		return
	_present_firearm_trigger(weapon_aim, Time.get_ticks_msec())
	_report_weapon_attack(weapon_aim, false)

func _present_firearm_trigger(weapon_aim: float, now: int) -> void:
	var blocked := _firearm_block_reason()
	if not blocked.is_empty():
		if not (_combat_conditions.covers_rejection("global_ceasefire") or _combat_conditions.covers_rejection("dog_suppressed")):
			_hud.show_action_notice(blocked, &"fire_denied", true, true)
		return
	if _reload_weapon == _weapon:
		return
	_expire_fire_feedback(now)
	if _mag > _unsettled_fire_feedback.size() and _unsettled_fire_feedback.size() < FIRE_FEEDBACK_LIMIT:
		_unsettled_fire_feedback.append(now + FIRE_FEEDBACK_WINDOW_MS)
		_view.play_local_weapon_fire(_weapon, weapon_aim)
		if _fire_drill:
			var muzzle := _view._weapon_muzzle.global_position if is_instance_valid(_view._weapon_muzzle) else Vector3.INF
			print("FIRE_TRACE client visual t=%d weapon=%s mag=%d muzzle_x=%.3f muzzle_z=%.3f path=%s marker=%s" % [now, _weapon, _mag, muzzle.x, muzzle.z, _view._weapon_muzzle.get_path() if is_instance_valid(_view._weapon_muzzle) else "none", _view.marker.global_position])
		_audio.play_firearm(_weapon)
	elif _mag <= 0:
		_audio.play_combat("dry")
		_hud.show_action_notice(Locale.tr_key("status.press.to.reload.d43299") % _reload_key if _reserve > 0 else Locale.tr_key("hud.out.of.ammo.00aa54"), &"reload", true, true)

func _report_weapon_attack(weapon_aim: float, melee: bool, contact := {}) -> void:
	# Keep the normal projectile path for every weapon. An activity primary also
	# reports the monster under the crosshair, and only that monster.
	var aimed_monster := _aimed_activity_monster_id() if _is_activity_primary_weapon() else -1
	if _client_pose:
		var result := {"aim": weapon_aim, "damage": 0}
		if _weapon == "hammer":
			result = contact
		if _view.first_person and not melee:
			result.merge(_view.shot_solution(), true)
			# Client-Trusted: every pellet's direction is computed here around the barrel.
			result["shots"] = _view.pellet_shots()
			if not _drill_old_launch:
				_anchor_sight_to_reported_pose(result)
			# The server launches the bullet from its copy of our position plus
			# this offset; refresh that copy first so a strafing player's shot
			# does not leave from beside the gun.
			if not _drill_old_launch:
				_send_fresh_pose()
		_send_type("clientAttack", result)
		if aimed_monster >= 0:
			_activity_action("activityProfessionAttack", {"monsterId": aimed_monster})
		return
	_send({
		"protocolVersion": 1,
		"worldId": _world_id,
		"tick": 0,
		"eventSeq": 1,
		"type": "attack",
		"aim": weapon_aim,
	})
	if aimed_monster >= 0:
		_activity_action("activityProfessionAttack", {"monsterId": aimed_monster})

## Re-sends the latest pose with the current position, so the server places
## the next shot from where the player actually is this frame.
func _run_fire_drill() -> void:
	if Engine.get_process_frames() % 60 == 0:
		print("FIRE_TRACE client pos t=%d visual=%s move=%s scale=%.2f ready=%s pose=%s climb=%d" % [Time.get_ticks_msec(), _visual, _read_movement(), _movement_scale, _visual_ready, _client_pose, _climb_direction])
		var cam := _view.get_viewport().get_camera_3d()
		print("FIRE_TRACE client view fp=%s tp=%s marker=%s cam=%s muzzle=%s parent=%s" % [_view.first_person, _view.third_person_view, _view.marker.global_position, cam.global_position if cam else Vector3.ZERO, _view._weapon_muzzle.global_position if is_instance_valid(_view._weapon_muzzle) else Vector3.INF, _view._weapon_pivot.get_path() if is_instance_valid(_view._weapon_pivot) else "none"])
	if _phase != "Alive" or _hp <= 0 or _weapon == "hammer" or _weapon.is_empty():
		return
	if _mag != _drill_last_mag:
		print("FIRE_TRACE client server_mag t=%d weapon=%s mag=%d reserve=%d" % [Time.get_ticks_msec(), _weapon, _mag, _reserve])
		_drill_last_mag = _mag
	if _mag <= 0:
		_held_fire_weapon = ""
		if _reserve > 0 and _reload_weapon.is_empty():
			_request_reload()
		return
	_held_fire_weapon = _weapon

func _send_fresh_pose() -> void:
	if _last_pose.is_empty() or not _client_pose:
		return
	var pose := _last_pose.duplicate()
	pose["x"] = _visual.x
	pose["y"] = _visual.y
	pose["aim"] = _aim
	pose["elevation"] = _elevation
	_send_type("clientPose", pose)

## The view measures the muzzle from the drawn (smoothed) body; the server adds
## the offset to the position we report. Re-base it on that reported position.
func _anchor_sight_to_reported_pose(result: Dictionary) -> void:
	var sight: Variant = result.get("sight")
	if not sight is Array or (sight as Array).size() != 4:
		return
	var drawn := _local_draw_point()
	var reported := _draw_point(_visual.x, _visual.y)
	sight[0] = float(sight[0]) + drawn.x - reported.x
	sight[2] = float(sight[2]) + drawn.z - reported.z

func _send_type(kind: String, extra: Dictionary) -> void:
	var body := {
		"protocolVersion": 1,
		"worldId": _world_id,
		"tick": 0,
		"eventSeq": 1,
		"type": kind,
	}
	for key in extra.keys():
		body[key] = extra[key]
	_send(body)

func _buy(item_id: String) -> void:
	if not _inside or _hp <= 0:
		return
	_send_type("shopBuy", {"itemId": item_id})

func _on_shop_receipt(item_id: String) -> void:
	var show_notice: bool = not _hud.shop_panel.pending_feedback_visible()
	if not _hud.shop_panel.receipt(item_id) or _hp <= 0:
		return
	if show_notice:
		_hud.show_action_notice(_hud.shop_panel.receipt_notice(item_id))
	_audio.play_ui("transaction_ok")

func _sync_shop_feedback(state: Dictionary, previous_inside: bool, previous_phase: String) -> void:
	var channel_active := int(state.get("channelMs", 0)) > 0
	if _world_ready and _hp > 0 and _phase == "Alive" and previous_phase == "Alive":
		if previous_inside != _inside:
			_hud.show_action_notice(Locale.tr_key("status.entered.the.store.1508d7") if _inside else Locale.tr_key("status.returned.to.the.battlefield.a49ef4"), &"shop_travel", false, true)
			_audio.play_ui("menu_confirm")
		elif _shop_channel_active and not channel_active:
			_hud.show_action_notice(Locale.tr_key("status.in.store.guidance.has.been.interrupted.3a6851"), &"shop_travel", false, true)
	_shop_channel_active = channel_active

func _on_loot_feedback(message: String, succeeded: bool) -> void:
	if not _loot_panel.is_visible_in_tree():
		_hud.show_action_notice(message)
	_audio.play_ui("transaction_ok" if succeeded else "ui_denied")

func _on_weapon_slot_feedback(slot: int, state: String, detail: String) -> void:
	_hud.show_pending_weapon(slot if state == "pending" else 0)
	if state == "confirmed":
		_audio.play_ui("switch_ready")
	elif state in ["denied", "empty"]:
		_audio.play_ui("ui_denied")
	if state in ["denied", "empty", "timeout"] and not _bag:
		_hud.show_action_notice(detail)

func _activity_action(action: String, payload: Dictionary) -> void:
	if _link == null or _player_id == "":
		return
	var body := payload.duplicate(true)
	if action == "activityBlueprint":
		# Commit exactly the pose shown in the preceding preview update. Input
		# can arrive after a turn but before the next rendered frame.
		var target := _displayed_placement
		if target.get("kind", "") != body.get("structure") or not target.get("valid", false):
			_hud.set_status(Locale.tr_key("status.cannot.be.placed.here.please.check.the.sup.7a47bc"))
			return
		var origin: Vector2 = target.origin
		body["x"] = floori(origin.x)
		body["y"] = floori(origin.y)
		body["z"] = target.level
		body["attached"] = target.attached
		body["placement"] = {"heading":target.heading, "origin":[roundi(origin.x*1000),roundi(origin.y*1000)], "base":roundi(target.height*1000), "pads":target.pads, "supports":target.supports}
	elif action == "activityQueuePrint":
		for actor_id in _actors.keys():
			if str(actor_id) != _player_id and int((_actors[actor_id] as Dictionary).get("hp", 0)) <= 0:
				body["targetId"] = str(actor_id)
				break
		if not body.has("targetId"):
			_hud.set_status(Locale.tr_key("status.there.are.no.dead.players.to.add.to.the.pr.0b8a51"))
			return
	elif action == "activityMedicHeal" or action == "activityMedicBurstHeal":
		for actor_id in _actors.keys():
			var actor: Dictionary = _actors[actor_id]
			var close_enough := action != "activityMedicBurstHeal" or _visual.distance_to(Vector2(float(actor.get("x", 0.0)), float(actor.get("y", 0.0)))) <= 1.0
			if str(actor_id) != _player_id and int(actor.get("hp", 0)) > 0 and int(actor.get("hp", 0)) < 200 and close_enough:
				body["targetId"] = str(actor_id)
				break
		if not body.has("targetId"):
			_hud.set_status(Locale.tr_key("status.there.are.no.injured.teammates.to.heal.01f00e"))
			return
	elif action == "activityProfessionAttack":
		if not body.has("monsterId"):
			var activity: Dictionary = _hud._activity_state
			var closest := {}
			var closest_distance := INF
			for monster in activity.get("monsters", []):
				if int(monster.get("hp", 0)) <= 0:
					continue
				var distance := _visual.distance_to(Vector2(float(monster.get("x", 0)), float(monster.get("y", 0))))
				if distance < closest_distance:
					closest_distance = distance
					closest = monster
			if closest.is_empty():
				_hud.set_status(Locale.tr_key("status.there.are.currently.no.active.monsters.to.03923e"))
				return
			body["monsterId"] = int(closest.get("id", 0))
	elif action == "activityMonsterCommand":
		var activity: Dictionary = _hud._activity_state
		var ids := _selected_or_owned_monsters(activity)
		var tile: Vector2i = _view.tile_at(get_viewport().get_mouse_position())
		body["monsterIds"] = ids
		body["x"] = tile.x
		body["y"] = tile.y
	elif action == "activityMonsterWaypoint" or action == "activityMonsterAttackArea" or action == "activityClearMonsterOrders":
		var activity: Dictionary = _hud._activity_state
		var ids := _selected_or_owned_monsters(activity)
		if ids.is_empty():
			_hud.set_status(Locale.tr_key("status.there.are.currently.no.friendly.monsters.t.41f780"))
			return
		body["monsterIds"] = ids
		if action != "activityClearMonsterOrders":
			var tile: Vector2i = _view.tile_at(get_viewport().get_mouse_position())
			body["x"] = tile.x
			body["y"] = tile.y
	elif action == "activityTurretFire":
		var activity: Dictionary = _hud._activity_state
		var selected_structure := {}
		for structure in activity.get("structures", []):
			if bool(structure.get("complete", false)) and str(structure.get("kind", "")) in ["machineGun", "closeDefenseGun", "armorPiercingCannon", "antiAirGun"]:
				body["structureId"] = int(structure.get("id", 0))
				selected_structure = structure
				break
		var selected_monster := {}
		var selected_distance := INF
		for monster in activity.get("monsters", []):
			if int(monster.get("hp", 0)) <= 0:
				continue
			if str(selected_structure.get("kind", "")) == "antiAirGun" and str(monster.get("kind", "")) != "flying":
				continue
			var distance := Vector2(float(selected_structure.get("x", 0)), float(selected_structure.get("y", 0))).distance_to(Vector2(float(monster.get("x", 0)), float(monster.get("y", 0))))
			if distance < selected_distance:
				selected_distance = distance
				selected_monster = monster
		if not body.has("structureId") or selected_monster.is_empty():
			_hud.set_status(Locale.tr_key("status.there.are.no.operational.completed.turrets.3a9a41"))
			return
		body["monsterId"] = int(selected_monster.get("id", 0))
	elif action == "activityDogPounce":
		var activity: Dictionary = _hud._activity_state
		for monster in activity.get("monsters", []):
			if str(monster.get("ownerId", "")) == _player_id and str(monster.get("kind", "")) == "dog":
				body["monsterId"] = int(monster.get("id", 0))
				break
		for actor_id in _actors.keys():
			if str(actor_id) != _player_id and int((_actors[actor_id] as Dictionary).get("hp", 0)) > 0:
				body["targetId"] = str(actor_id)
				break
		if not body.has("monsterId") or not body.has("targetId"):
			_hud.set_status(Locale.tr_key("status.there.are.no.targets.or.robotic.dogs.to.ta.bc3ba6"))
			return
	elif action == "activityFlyingFire":
		var activity: Dictionary = _hud._activity_state
		for monster in activity.get("monsters", []):
			if str(monster.get("ownerId", "")) == _player_id and str(monster.get("kind", "")) == "flying" and int(monster.get("hp", 0)) > 0:
				body["monsterId"] = int(monster.get("id", 0))
				break
		if not body.has("monsterId"):
			_hud.set_status(Locale.tr_key("status.there.are.currently.no.allied.flying.monst.720926"))
			return
		var fire_tile: Vector2i = _view.tile_at(get_viewport().get_mouse_position())
		body["x"] = fire_tile.x
		body["y"] = fire_tile.y
	elif action == "activityHeavyStomp":
		var activity: Dictionary = _hud._activity_state
		for monster in activity.get("monsters", []):
			if str(monster.get("ownerId", "")) == _player_id and str(monster.get("kind", "")) == "heavy" and int(monster.get("hp", 0)) > 0:
				body["monsterId"] = int(monster.get("id", 0))
				break
		for actor_id in _actors.keys():
			if str(actor_id) != _player_id and int((_actors[actor_id] as Dictionary).get("hp", 0)) > 0:
				body["targetId"] = str(actor_id)
				break
		# This development HUD selects the nearest listed enemy as the inner
		# ring; normal trusted-client hit feedback supplies its measured range.
		body["distanceMilli"] = 1000
		if not body.has("monsterId") or not body.has("targetId"):
			_hud.set_status(Locale.tr_key("status.there.are.no.targets.to.stomp.on.or.monste.949585"))
			return
	elif action == "activityMonsterDamageShip":
		var activity: Dictionary = _hud._activity_state
		for monster in activity.get("monsters", []):
			if str(monster.get("ownerId", "")) == _player_id and int(monster.get("hp", 0)) > 0:
				body["monsterId"] = int(monster.get("id", 0))
				body["amount"] = 100
				break
		if not body.has("monsterId"):
			_hud.set_status(Locale.tr_key("status.there.are.currently.no.allied.monsters.tha.c28360"))
			return
	_send_type(action, body)

func _use_item(item_id: String) -> void:
	_send_type("useItem", {"itemType": item_id})

func _send(body: Dictionary) -> void:
	if _link == null or (_world_sync_delayed and body.get("type", "") != "leaveRoom"):
		return
	_link.send_line(JSON.stringify(body))

func _write_proof() -> void:
	var path := OS.get_environment("PIXELGAME_PROOF")
	if path == "":
		return
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return
	var seen := PackedStringArray()
	var seen_hp := PackedStringArray()
	var seen_drops := PackedStringArray()
	var current := PackedStringArray()
	for actor_id in _seen.keys():
		if str(actor_id) == _player_id:
			continue
		seen.append(str(actor_id))
		if _actors.has(actor_id):
			seen_hp.append("%s:%s" % [str(actor_id), int(_actors[actor_id].get("hp", 0))])
	for drop_id in _seen_drops.keys():
		seen_drops.append(str(drop_id))
	for actor_id in _actors.keys():
		if str(actor_id) != _player_id:
			current.append(str(actor_id))
	seen.sort()
	seen_hp.sort()
	seen_drops.sort()
	current.sort()
	file.store_string("playerId=%s\nx=%s\ny=%s\nhp=%s\ngold=%s\nsatiety=%s\ninside=%s\nshop=%s\ntick=%s\ncommandSeq=%s\nseen=%s\ncurrent=%s\nseenHp=%s\nseenDrops=%s\nerrors=%s\n" % [
		_player_id, _authority.x, _authority.y, _hp, _gold, _satiety, _inside, _shop, _tick, _command_seq, ",".join(seen), ",".join(current), ",".join(seen_hp), ",".join(seen_drops), ",".join(_errors)
	])
	file.close()
