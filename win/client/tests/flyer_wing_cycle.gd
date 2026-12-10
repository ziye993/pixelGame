extends Node
## Preview-only wing pose sampled from the Sakura dragon clips.
## The shoulder follows the upper arm. The next joint is the elbow, and the
## wrist bend is shared by the forearm and hand so both outer panels move.
## The match never loads this file.

const Keys = preload("res://tests/flyer_sakura_wing_keys.gd")
const WRIST_ON_FORE := 0.45

var _arm: Node3D
var _fore: Node3D
var _hand: Node3D
var _wing: Node3D
var _player: AnimationPlayer
var _side := 1.0


func _ready() -> void:
	# The animation player writes the shoulder during its own step. Run after it.
	process_priority = 100
	set_process_internal(true)
	_wing = get_parent() as Node3D
	if _wing == null:
		return
	_side = -1.0 if str(_wing.name) == "LWing" else 1.0
	_arm = _wing.get_node_or_null("WingArm") as Node3D
	_fore = _arm.get_node_or_null("WingFore") as Node3D if _arm != null else null
	_hand = _fore.get_node_or_null("WingHand") as Node3D if _fore != null else null
	var cursor: Node = _wing
	while cursor != null and _player == null:
		_player = cursor.get_node_or_null("AnimationPlayer") as AnimationPlayer
		cursor = cursor.get_parent()
	_silence_authored_wings()


func _notification(what: int) -> void:
	if what == NOTIFICATION_INTERNAL_PROCESS:
		_apply()


func _silence_authored_wings() -> void:
	if _player == null:
		return
	for clip_name in _player.get_animation_list():
		var clip := _player.get_animation(clip_name)
		if clip == null:
			continue
		for track in clip.get_track_count():
			var path := str(clip.track_get_path(track))
			if path.begins_with("Rig/LWing") or path.begins_with("Rig/RWing"):
				clip.track_set_enabled(track, false)


func _process(_delta: float) -> void:
	_apply()


func _apply() -> void:
	if _wing == null or _arm == null or _fore == null or _hand == null:
		return
	var clip := "idle"
	var along := 0.0
	if _player != null:
		var clip_name := str(_player.assigned_animation)
		if clip_name != "" and Keys.CLIPS.has(clip_name):
			clip = clip_name
		var length := _player.current_animation_length
		if length > 0.001:
			along = _player.current_animation_position / length
	var pose := Keys.sample(clip, along, _side)
	_set_bone(_wing, pose[0], pose[3], true)
	_set_bone(_arm, pose[0] - pose[1], pose[4] - pose[3], false)
	var wrist_droop := pose[1] - pose[2]
	var wrist_sweep := pose[5] - pose[4]
	_set_bone(_fore, wrist_droop * WRIST_ON_FORE, wrist_sweep * WRIST_ON_FORE, false)
	_set_bone(_hand, wrist_droop * (1.0 - WRIST_ON_FORE), wrist_sweep * (1.0 - WRIST_ON_FORE), false)


func _set_bone(bone: Node3D, droop_or_elev: float, sweep: float, shoulder: bool) -> void:
	var flap := droop_or_elev if shoulder else -droop_or_elev
	bone.rotation = Vector3(0.0, -_side * deg_to_rad(sweep), _side * deg_to_rad(flap))
