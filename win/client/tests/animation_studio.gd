extends Node3D
## Animation desk. Leader 03 keeps the in-game weapon mount. The flying dragon
## is the same body the match uses, plus tests/flyer_studio_overrides.gd.
## Overrides are preview-only: they are not loaded by the game. Copy them into
## presentation/voxel_creature_art.gd only when the user explicitly asks.
## Launch: win/tools/run-animation-studio.bat
##
## LMB orbit · RMB pan · Wheel zoom · Space play/pause · [ ] speed · ← → seek · R restart · Esc quit

const CharacterArt = preload("res://presentation/voxel_character_art.gd")
const CreatureArt = preload("res://presentation/voxel_creature_art.gd")
const FlyerStudio = preload("res://tests/flyer_studio_overrides.gd")
const View = preload("res://presentation/temporary_view.gd")

const LEADER := CharacterArt.HAMMER_SKIN
const SPEEDS := [0.1, 0.25, 0.5, 1.0, 1.5, 2.0]
const DEFAULT_SPEED := 0.25
## Weapons Leader 03 / Engineer actually carries or can equip in play.
const WEAPONS := [
	{"id": "hammer", "label": "hammer (melee)"},
	{"id": "activity_engineer_laser", "label": "engineer laser"},
	{"id": "activity_engineer_builder", "label": "build tool"},
	{"id": "rifle", "label": "rifle"},
	{"id": "pistol", "label": "pistol"},
	{"id": "", "label": "(empty hands)"},
]

var _view: View
var _actor: Node3D
var _subject := ""
var _authored_loop := {}
var _studio_world: WorldEnvironment
var _studio_env: Environment
var _studio_sun: DirectionalLight3D
var _animator: AnimationPlayer
var _clips: PackedStringArray = PackedStringArray()
var _clip_index := 0
var _weapon_id := "hammer"
var _playing := true
var _loop := true
var _speed := DEFAULT_SPEED
var _yaw := 35.0
var _pitch := -16.0
var _distance := 3.4
var _pan := Vector3.ZERO
var _focus := Vector3(0, 0.9, 0)
var _dragging_orbit := false
var _dragging_pan := false
var _scrubbing := false

var _camera: Camera3D
var _title: Label
var _note: Label
var _subject_list: ItemList
var _weapon_caption: Label
var _clip_list: ItemList
var _weapon_list: ItemList
var _status: Label
var _time_label: Label
var _speed_slider: HSlider
var _speed_label: Label
var _timeline: HSlider
var _play_button: Button
var _loop_button: Button
var _hammer_panel: PanelContainer
var _hammer_value_label: Label
var _hammer_sliders: Dictionary = {}
## Additive pose on top of the live game mount (StudioHammerTune node).
var _hammer_pos := Vector3.ZERO
var _hammer_rot := Vector3.ZERO
var _socket_offset := Vector3.ZERO
var _tune: Node3D

func _ready() -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(Vector2i(1600, 900))
	get_viewport().msaa_3d = Viewport.MSAA_2X
	_build_stage()
	_build_ui()
	_fill_weapons()
	_fill_subjects()

func _process(_delta: float) -> void:
	_update_camera()
	# Poll sliders every frame so pose stays live even if a remount or signal misses.
	_read_hammer_sliders()
	_apply_hammer_pose()
	if _animator == null or _timeline == null:
		return
	if _playing and not _scrubbing and _animator.is_playing():
		_timeline.set_value_no_signal(_animator.current_animation_position)
		_refresh_time_label()
	elif _playing and not _animator.is_playing() and not _clips.is_empty():
		_timeline.set_value_no_signal(_animator.current_animation_length)
		_refresh_time_label()
		_playing = false
		_play_button.text = "Play"

func _gui_blocks_camera() -> bool:
	var hovered := get_viewport().gui_get_hovered_control()
	return hovered != null

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		if mouse.button_index == MOUSE_BUTTON_LEFT:
			_dragging_orbit = mouse.pressed and not _gui_blocks_camera()
			if not mouse.pressed:
				_dragging_orbit = false
		elif mouse.button_index == MOUSE_BUTTON_RIGHT:
			_dragging_pan = mouse.pressed and not _gui_blocks_camera()
			if not mouse.pressed:
				_dragging_pan = false
		elif mouse.button_index == MOUSE_BUTTON_WHEEL_UP and mouse.pressed and not _gui_blocks_camera():
			_distance = clampf(_distance * 0.9, 0.8, 18.0)
		elif mouse.button_index == MOUSE_BUTTON_WHEEL_DOWN and mouse.pressed and not _gui_blocks_camera():
			_distance = clampf(_distance * 1.1, 0.8, 18.0)
	elif event is InputEventMouseMotion:
		var motion := event as InputEventMouseMotion
		if _dragging_orbit:
			_yaw -= motion.relative.x * 0.35
			_pitch = clampf(_pitch - motion.relative.y * 0.35, -85.0, 85.0)
		elif _dragging_pan:
			var right := _camera.global_transform.basis.x
			var up := _camera.global_transform.basis.y
			_pan -= (right * motion.relative.x + up * -motion.relative.y) * (_distance * 0.0018)
	elif event is InputEventKey and event.pressed and not event.echo:
		match (event as InputEventKey).keycode:
			KEY_SPACE:
				_toggle_play()
			KEY_BRACKETLEFT:
				_nudge_speed(-1)
			KEY_BRACKETRIGHT:
				_nudge_speed(1)
			KEY_LEFT:
				_seek_by(-0.05)
			KEY_RIGHT:
				_seek_by(0.05)
			KEY_R:
				_restart_clip()
			KEY_1, KEY_2, KEY_3, KEY_4:
				_set_speed(SPEEDS[(event as InputEventKey).keycode - KEY_1])
			KEY_ESCAPE:
				get_tree().quit()

func _build_stage() -> void:
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(16, 16)
	floor_mesh.mesh = plane
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color("#1c2233")
	floor_mesh.material_override = floor_mat
	add_child(floor_mesh)
	_camera = Camera3D.new()
	_camera.fov = 38
	_camera.current = true
	add_child(_camera)
	_studio_env = Environment.new()
	_studio_env.background_mode = Environment.BG_COLOR
	_studio_env.background_color = Color("#12151d")
	_studio_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_studio_env.ambient_light_color = Color("#9eb6ee")
	_studio_env.ambient_light_energy = 0.5
	_studio_world = WorldEnvironment.new()
	add_child(_studio_world)
	_studio_sun = DirectionalLight3D.new()
	_studio_sun.rotation_degrees = Vector3(-48, -35, 0)
	_studio_sun.light_color = Color("#fff0dc")
	_studio_sun.light_energy = 1.15
	add_child(_studio_sun)
	_use_studio_light(false)

func _use_studio_light(on: bool) -> void:
	if _studio_world != null:
		_studio_world.environment = _studio_env if on else null
	if _studio_sun != null:
		_studio_sun.visible = on

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)

	var left := PanelContainer.new()
	left.position = Vector2(12, 12)
	left.custom_minimum_size = Vector2(280, 620)
	left.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(left)
	var left_box := VBoxContainer.new()
	left_box.add_theme_constant_override("separation", 6)
	left.add_child(left_box)

	_title = Label.new()
	_title.text = "Animation desk"
	_title.add_theme_font_size_override("font_size", 18)
	left_box.add_child(_title)
	_note = Label.new()
	_note.text = "Pick a subject. Dragon edits stay in the preview."
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.modulate = Color(0.75, 0.8, 0.9)
	left_box.add_child(_note)
	var subject_caption := Label.new()
	subject_caption.text = "Subject"
	left_box.add_child(subject_caption)
	_subject_list = ItemList.new()
	_subject_list.custom_minimum_size = Vector2(260, 64)
	_subject_list.item_selected.connect(_on_subject_selected)
	left_box.add_child(_subject_list)

	_weapon_caption = Label.new()
	_weapon_caption.text = "Weapon"
	left_box.add_child(_weapon_caption)
	_weapon_list = ItemList.new()
	_weapon_list.custom_minimum_size = Vector2(260, 130)
	_weapon_list.item_selected.connect(_on_weapon_selected)
	left_box.add_child(_weapon_list)

	var clip_caption := Label.new()
	clip_caption.text = "Animation"
	left_box.add_child(clip_caption)
	_clip_list = ItemList.new()
	_clip_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_clip_list.custom_minimum_size = Vector2(260, 380)
	_clip_list.item_selected.connect(_on_clip_selected)
	left_box.add_child(_clip_list)

	_build_hammer_panel(root)

	var bottom := PanelContainer.new()
	bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.offset_left = 320
	bottom.offset_top = -150
	bottom.offset_right = -12
	bottom.offset_bottom = -12
	bottom.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(bottom)
	var bottom_box := VBoxContainer.new()
	bottom_box.add_theme_constant_override("separation", 6)
	bottom.add_child(bottom_box)

	_status = Label.new()
	_status.text = "Leader 03"
	bottom_box.add_child(_status)

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 6)
	bottom_box.add_child(buttons)
	_play_button = Button.new()
	_play_button.text = "Pause"
	_play_button.pressed.connect(_toggle_play)
	buttons.add_child(_play_button)
	var restart := Button.new()
	restart.text = "Restart"
	restart.pressed.connect(_restart_clip)
	buttons.add_child(restart)
	_loop_button = Button.new()
	_loop_button.text = "Loop: On"
	_loop_button.toggle_mode = true
	_loop_button.button_pressed = true
	_loop_button.toggled.connect(_on_loop_toggled)
	buttons.add_child(_loop_button)
	_time_label = Label.new()
	_time_label.text = "0.00 / 0.00"
	buttons.add_child(_time_label)

	var speed_row := HBoxContainer.new()
	speed_row.add_theme_constant_override("separation", 8)
	bottom_box.add_child(speed_row)
	var speed_caption := Label.new()
	speed_caption.text = "Speed"
	speed_row.add_child(speed_caption)
	_speed_slider = HSlider.new()
	_speed_slider.min_value = 0.05
	_speed_slider.max_value = 2.0
	_speed_slider.step = 0.05
	_speed_slider.value = DEFAULT_SPEED
	_speed_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_speed_slider.value_changed.connect(_on_speed_changed)
	speed_row.add_child(_speed_slider)
	_speed_label = Label.new()
	_speed_label.custom_minimum_size = Vector2(56, 0)
	_speed_label.text = "%.2fx" % DEFAULT_SPEED
	speed_row.add_child(_speed_label)
	for preset in [0.1, 0.25, 0.5, 1.0]:
		var chip := Button.new()
		chip.text = str(preset) + "x"
		chip.pressed.connect(_set_speed.bind(preset))
		speed_row.add_child(chip)

	var time_row := HBoxContainer.new()
	time_row.add_theme_constant_override("separation", 8)
	bottom_box.add_child(time_row)
	var time_caption := Label.new()
	time_caption.text = "Time"
	time_row.add_child(time_caption)
	_timeline = HSlider.new()
	_timeline.min_value = 0.0
	_timeline.max_value = 1.0
	_timeline.step = 0.01
	_timeline.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_timeline.value_changed.connect(_on_timeline_changed)
	_timeline.drag_started.connect(func() -> void: _scrubbing = true)
	_timeline.drag_ended.connect(func(_ok: bool) -> void: _scrubbing = false)
	time_row.add_child(_timeline)

	var help := Label.new()
	help.text = "LMB orbit · RMB pan · Wheel zoom · Space play/pause · [ ] speed · ← → seek · R restart · Esc quit · hammer sliders on the right"
	help.modulate = Color(0.7, 0.75, 0.85)
	bottom_box.add_child(help)

func _build_hammer_panel(root: Control) -> void:
	_hammer_panel = PanelContainer.new()
	_hammer_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_hammer_panel.offset_left = -318
	_hammer_panel.offset_right = -12
	_hammer_panel.offset_top = 12
	_hammer_panel.offset_bottom = 540
	_hammer_panel.custom_minimum_size = Vector2(300, 520)
	_hammer_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(_hammer_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	_hammer_panel.add_child(box)
	var title := Label.new()
	title.text = "Hammer bind (3rd person)"
	title.add_theme_font_size_override("font_size", 16)
	box.add_child(title)
	var hint := Label.new()
	hint.text = "Drag sliders to preview.\nClick Apply to game to write temporary_view.gd and use it in-game."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.modulate = Color(0.75, 0.8, 0.9)
	box.add_child(hint)
	_add_axis_sliders(box, "Extra pos m", "pos", -0.40, 0.40, 0.005, _hammer_pos)
	_add_axis_sliders(box, "Extra rot deg", "rot", -180.0, 180.0, 1.0, _hammer_rot)
	_add_axis_sliders(box, "Socket offset m", "socket", -0.40, 0.40, 0.005, _socket_offset)
	_hammer_value_label = Label.new()
	_hammer_value_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hammer_value_label.modulate = Color(0.85, 0.9, 1.0)
	box.add_child(_hammer_value_label)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	box.add_child(row)
	var reset := Button.new()
	reset.text = "Reset defaults"
	reset.pressed.connect(_reset_hammer_pose)
	row.add_child(reset)
	var apply := Button.new()
	apply.text = "Apply to game"
	apply.pressed.connect(_apply_hammer_to_game)
	row.add_child(apply)
	_refresh_hammer_value_label()

func _add_axis_sliders(parent: Control, caption: String, key: String, minimum: float, maximum: float, step: float, initial: Vector3) -> void:
	var label := Label.new()
	label.text = caption
	parent.add_child(label)
	_hammer_sliders[key] = {}
	var axes: Array[String] = ["x", "y", "z"]
	var values := [initial.x, initial.y, initial.z]
	for i in 3:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		parent.add_child(row)
		var name := Label.new()
		name.text = axes[i].to_upper()
		name.custom_minimum_size = Vector2(18, 0)
		row.add_child(name)
		var slider := HSlider.new()
		slider.min_value = minimum
		slider.max_value = maximum
		slider.step = step
		slider.value = values[i]
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var axis_i := i
		var group := key
		slider.value_changed.connect(func(value: float) -> void:
			(_hammer_sliders[group][axes[axis_i]]["label"] as Label).text = "%.3f" % value
			_read_hammer_sliders()
			_apply_hammer_pose()
			_refresh_hammer_value_label()
			_status.text = "Hammer tune live · %s %s=%.3f" % [group, axes[axis_i], value]
		)
		row.add_child(slider)
		var readout := Label.new()
		readout.custom_minimum_size = Vector2(52, 0)
		readout.text = "%.3f" % values[i]
		row.add_child(readout)
		_hammer_sliders[key][axes[i]] = {"slider": slider, "label": readout}

func _read_hammer_sliders() -> void:
	if _hammer_sliders.is_empty():
		return
	for key in ["pos", "rot", "socket"]:
		if not _hammer_sliders.has(key):
			continue
		var vec := Vector3.ZERO
		for axis_i in 3:
			var axis: String = ["x", "y", "z"][axis_i]
			vec[axis_i] = float((_hammer_sliders[key][axis]["slider"] as HSlider).value)
		match key:
			"pos":
				_hammer_pos = vec
			"rot":
				_hammer_rot = vec
			"socket":
				_socket_offset = vec

func _reset_hammer_pose() -> void:
	_hammer_pos = Vector3.ZERO
	_hammer_rot = Vector3.ZERO
	_socket_offset = Vector3.ZERO
	_sync_hammer_sliders()
	_apply_hammer_pose()
	_refresh_hammer_value_label()
	_status.text = "Hammer tune reset (additive zero on game mount)"

func _sync_hammer_sliders() -> void:
	var packs := {
		"pos": _hammer_pos,
		"rot": _hammer_rot,
		"socket": _socket_offset,
	}
	for key in packs:
		var vec: Vector3 = packs[key]
		for axis_i in 3:
			var axis: String = ["x", "y", "z"][axis_i]
			var slider: HSlider = _hammer_sliders[key][axis]["slider"]
			var label: Label = _hammer_sliders[key][axis]["label"]
			slider.set_value_no_signal(vec[axis_i])
			label.text = "%.3f" % vec[axis_i]

func _ensure_hammer_tune() -> Node3D:
	if _weapon_id != "hammer":
		return null
	if not is_instance_valid(_view) or not is_instance_valid(_view._weapon_pivot) or not is_instance_valid(_view._held_weapon):
		return null
	var socket: Node3D = _view._weapon_pivot
	var weapon: Node3D = _view._held_weapon
	var tune := socket.get_node_or_null("StudioHammerTune") as Node3D
	if tune == null:
		tune = Node3D.new()
		tune.name = "StudioHammerTune"
		socket.add_child(tune)
	# Keep the game's hammer local transform; studio offsets live only on Tune.
	if weapon.get_parent() != tune:
		var keep := weapon.transform
		var parent := weapon.get_parent()
		if parent != null:
			parent.remove_child(weapon)
		tune.add_child(weapon)
		weapon.transform = keep
		weapon.show()
	_tune = tune
	return tune

func _apply_hammer_pose() -> void:
	if _hammer_panel != null:
		_hammer_panel.modulate = Color.WHITE if _weapon_id == "hammer" else Color(1, 1, 1, 0.45)
	if _weapon_id != "hammer":
		return
	var tune := _ensure_hammer_tune()
	if tune == null:
		return
	# Socket offset + held pos are both bone-socket local metres; rot is additive degrees.
	tune.position = _socket_offset + _hammer_pos
	tune.rotation_degrees = _hammer_rot

func _refresh_hammer_value_label() -> void:
	if _hammer_value_label == null:
		return
	var game_face := CharacterArt.hammer_face_turn(_animator)
	_hammer_value_label.text = "Additive on game mount\ngame face_turn Y=%.1f\nextra pos=%s\nextra rot=%s\nsocket +%s\nbaked face_turn would be %.1f" % [
		game_face,
		str(_hammer_pos),
		str(_hammer_rot),
		str(_socket_offset),
		game_face + _hammer_rot.y,
	]

func _format_vec3(value: Vector3) -> String:
	return "Vector3(%.3f, %.3f, %.3f)" % [value.x, value.y, value.z]

func _write_hammer_constants(pos: Vector3, rot: Vector3) -> bool:
	var path := ProjectSettings.globalize_path("res://presentation/temporary_view.gd")
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return false
	var text := file.get_as_text()
	file.close()
	var pos_re := RegEx.new()
	pos_re.compile("const HAMMER_THIRD_PERSON_EXTRA_POS := Vector3\\([^\\)]*\\)")
	var rot_re := RegEx.new()
	rot_re.compile("const HAMMER_THIRD_PERSON_EXTRA_ROT_DEG := Vector3\\([^\\)]*\\)")
	if pos_re.search(text) == null or rot_re.search(text) == null:
		return false
	text = pos_re.sub(text, "const HAMMER_THIRD_PERSON_EXTRA_POS := %s" % _format_vec3(pos), false)
	text = rot_re.sub(text, "const HAMMER_THIRD_PERSON_EXTRA_ROT_DEG := %s" % _format_vec3(rot), false)
	file = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(text)
	file.close()
	return true

func _apply_hammer_to_game() -> void:
	_read_hammer_sliders()
	var studio_pos := _socket_offset + _hammer_pos
	var studio_xf := Transform3D(Basis.from_euler(_hammer_rot * (PI / 180.0)), studio_pos)
	var current_xf := Transform3D(
		Basis.from_euler(View.hammer_third_person_extra_rot_deg * (PI / 180.0)),
		View.hammer_third_person_extra_pos
	)
	var baked := studio_xf * current_xf
	var new_pos := baked.origin
	var new_rot := baked.basis.get_euler() * (180.0 / PI)
	View.hammer_third_person_extra_pos = new_pos
	View.hammer_third_person_extra_rot_deg = new_rot
	if not _write_hammer_constants(new_pos, new_rot):
		_status.text = "Apply failed: could not write presentation/temporary_view.gd"
		return
	# Studio offsets are now inside the game bake; clear the additive layer.
	_hammer_pos = Vector3.ZERO
	_hammer_rot = Vector3.ZERO
	_socket_offset = Vector3.ZERO
	_sync_hammer_sliders()
	_refresh_hammer_value_label()
	if is_instance_valid(_view) and is_instance_valid(_view._weapon_pivot):
		var tune := _view._weapon_pivot.get_node_or_null("StudioHammerTune")
		if tune != null:
			tune.queue_free()
		_tune = null
	_apply_weapon("hammer")
	if _clip_index >= 0 and _clip_index < _clips.size():
		_play_clip(_clips[_clip_index])
	_status.text = "Applied to game · pos=%s · rot=%s" % [_format_vec3(new_pos), _format_vec3(new_rot)]
	print("HAMMER_POSE_APPLIED ", _format_vec3(new_pos), " ", _format_vec3(new_rot))

func _fill_subjects() -> void:
	_subject_list.clear()
	_subject_list.add_item("Flying dragon")
	_subject_list.add_item("Leader 03")
	_subject_list.select(0)
	if _subject != "flying":
		_mount_subject("flying")

func _on_subject_selected(index: int) -> void:
	var subject := "flying" if index == 0 else "leader"
	if subject == _subject and _animator != null:
		return
	_mount_subject(subject)

func _mount_subject(subject: String) -> void:
	_release_actor()
	_subject = subject
	_pan = Vector3.ZERO
	if subject == "flying":
		_mount_dragon()
	else:
		_mount_leader()
	_refresh_subject_chrome()
	_fill_clips()
	_play_preferred_clip()

func _release_actor() -> void:
	if is_instance_valid(_actor):
		_actor.queue_free()
	_actor = null
	if is_instance_valid(_view):
		_view.queue_free()
	_view = null
	_animator = null
	_tune = null
	_authored_loop.clear()

func _mount_dragon() -> void:
	_use_studio_light(true)
	_actor = CreatureArt.compose("flying")
	_actor.name = "StudioFlyer"
	# Preview pose only. Game files are not touched.
	FlyerStudio.apply(_actor)
	add_child(_actor)
	_animator = _actor.find_child("AnimationPlayer", true, false) as AnimationPlayer
	_capture_authored_loops()
	_yaw = 48.0
	_pitch = -14.0
	_distance = 5.2
	_focus = Vector3(0, 0.85, 0)
	_camera.current = true

func _refresh_subject_chrome() -> void:
	var dragon := _subject == "flying"
	_title.text = "Flying dragon" if dragon else "Leader 03 Animation"
	_note.text = "Preview only. Nothing here is written into the game until you ask." if dragon else "skin hero2 / engineer-meshy\nRight panel tunes hammer bind."
	_weapon_caption.visible = not dragon
	_weapon_list.visible = not dragon
	if _hammer_panel != null:
		_hammer_panel.visible = not dragon

func _capture_authored_loops() -> void:
	_authored_loop.clear()
	if _animator == null:
		return
	for name in _animator.get_animation_list():
		var clip := _animator.get_animation(StringName(name))
		_authored_loop[String(name)] = clip.loop_mode != Animation.LOOP_NONE

func _mount_leader() -> void:
	_view = View.new()
	add_child(_view)
	_view.build()
	# Studio owns lighting/camera; keep the game view's systems quiet.
	_view.set_process(false)
	var game_camera := _view.get_node_or_null("TEMPORARY_CAMERA") as Camera3D
	if game_camera != null:
		game_camera.current = false
	_view.use_local_role(LEADER)
	_view.marker.show()
	_view.place(Vector3(0, 0, 0))
	_view.marker.rotation.y = 0.0
	_view.set_local_player_motion(Vector2.ZERO)
	# Keep the normal third-person body so weapons bind to mixamorig_RightHand
	# the same way remote Leader 03 does in a match. Do not enter first-person:
	# that captures the mouse and hides the review UI.
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_view.set_process(false)
	if game_camera != null:
		game_camera.current = false
	_camera.current = true
	_animator = _view.marker.find_child("AnimationPlayer", true, false) as AnimationPlayer
	_focus = Vector3(0, 0.95, 0)
	_distance = 3.4

func _fill_weapons() -> void:
	_weapon_list.clear()
	for entry in WEAPONS:
		_weapon_list.add_item(str(entry["label"]))
	_weapon_list.select(0)

func _fill_clips() -> void:
	_clip_list.clear()
	_clips = PackedStringArray()
	if _animator == null:
		return
	var names := Array(_animator.get_animation_list())
	names.sort()
	# Dragon clips stay in play order. Leader keeps combat/* ahead of raw takes.
	var ordered: Array = []
	if _subject == "flying":
		var present := {}
		for name in names:
			present[String(name)] = true
		for clip in ["idle", "run", "attack", "hurt", "death"]:
			if present.has(clip):
				ordered.append(clip)
				present.erase(clip)
		for name in names:
			if present.has(String(name)):
				ordered.append(String(name))
	else:
		var combat: Array = []
		var other: Array = []
		for name in names:
			var clip := String(name)
			if clip.begins_with("combat/"):
				combat.append(clip)
			else:
				other.append(clip)
		ordered = combat + other
	for clip in ordered:
		_clips.append(clip)
		_clip_list.add_item(clip)

func _play_preferred_clip() -> void:
	var preferred_names: Array = ["idle", "run", "attack"] if _subject == "flying" else ["combat/idle", "combat/hammer_swing", "combat/rifle_ready"]
	for preferred in preferred_names:
		var at := _clips.find(preferred)
		if at >= 0:
			_clip_list.select(at)
			_play_clip(_clips[at])
			return
	if not _clips.is_empty():
		_clip_list.select(0)
		_play_clip(_clips[0])

func _on_weapon_selected(index: int) -> void:
	if index < 0 or index >= WEAPONS.size():
		return
	_apply_weapon(str(WEAPONS[index]["id"]))
	# Keep the current clip playing with the new mount.
	if _clip_index >= 0 and _clip_index < _clips.size():
		_play_clip(_clips[_clip_index])

func _apply_weapon(weapon_id: String) -> void:
	if _subject != "leader" or not is_instance_valid(_view):
		return
	_weapon_id = weapon_id
	_tune = null
	# TemporaryView's swap tween hides the live mesh; force an immediate mount.
	_view.set_process(false)
	_view.set_local_weapon(weapon_id, false)
	if is_instance_valid(_view._weapon_swap):
		_view._finish_weapon_swap()
	if is_instance_valid(_view._held_weapon):
		_view._held_weapon.show()
	var game_camera := _view.get_node_or_null("TEMPORARY_CAMERA") as Camera3D
	if game_camera != null:
		game_camera.current = false
	_camera.current = true
	# Keep current slider values; they are additive on whatever the game just mounted.
	_ensure_hammer_tune()
	_apply_hammer_pose()
	_refresh_hammer_value_label()
	_refresh_status()

func _on_clip_selected(index: int) -> void:
	if index < 0 or index >= _clips.size():
		return
	_clip_index = index
	_auto_pick_weapon_for_clip(_clips[index])
	_play_clip(_clips[index])

func _auto_pick_weapon_for_clip(clip_name: String) -> void:
	if _subject != "leader":
		return
	var want := _weapon_id
	if clip_name.contains("hammer") or clip_name.ends_with("melee_swing"):
		want = "hammer"
	elif clip_name.contains("rifle") or clip_name.contains("reload") or clip_name.contains("armed") or clip_name.contains("aim"):
		if _weapon_id in ["", "hammer"]:
			want = "activity_engineer_laser"
	elif clip_name == "combat/idle" or clip_name.ends_with("/idle"):
		# Keep whatever the user chose for idle review.
		want = _weapon_id
	if want == _weapon_id:
		return
	for index in WEAPONS.size():
		if str(WEAPONS[index]["id"]) == want:
			_weapon_list.select(index)
			_apply_weapon(want)
			return

func _play_clip(clip_name: String) -> void:
	if _animator == null or not _animator.has_animation(StringName(clip_name)):
		return
	var clip := _animator.get_animation(StringName(clip_name))
	if _subject == "flying" and _authored_loop.has(clip_name):
		_loop = bool(_authored_loop[clip_name])
		_loop_button.set_pressed_no_signal(_loop)
		_loop_button.text = "Loop: On" if _loop else "Loop: Off"
	if _loop:
		clip.loop_mode = Animation.LOOP_LINEAR
	else:
		clip.loop_mode = Animation.LOOP_NONE
	_animator.speed_scale = _speed
	_animator.play(StringName(clip_name))
	_animator.seek(0.0, true)
	_playing = true
	_play_button.text = "Pause"
	_timeline.max_value = maxf(clip.length, 0.01)
	_timeline.set_value_no_signal(0.0)
	_refresh_time_label()
	_refresh_status()

func _refresh_status() -> void:
	var clip_name := _clips[_clip_index] if _clip_index >= 0 and _clip_index < _clips.size() else "—"
	var length := _animator.current_animation_length if _animator != null else 0.0
	if _subject == "flying":
		_status.text = "Flying dragon · preview only · %s (%.2fs)" % [clip_name, length]
		return
	var weapon_label := _weapon_id if not _weapon_id.is_empty() else "empty"
	_status.text = "Leader 03 · weapon %s · %s (%.2fs)" % [weapon_label, clip_name, length]

func _toggle_play() -> void:
	if _animator == null or _clips.is_empty():
		return
	if _playing:
		_animator.pause()
		_playing = false
		_play_button.text = "Play"
	else:
		if _animator.current_animation_position >= _animator.current_animation_length - 0.001:
			_animator.seek(0.0, true)
		_animator.play()
		_animator.speed_scale = _speed
		_playing = true
		_play_button.text = "Pause"

func _restart_clip() -> void:
	if _clip_index >= 0 and _clip_index < _clips.size():
		_play_clip(_clips[_clip_index])

func _on_loop_toggled(pressed: bool) -> void:
	_loop = pressed
	_loop_button.text = "Loop: On" if pressed else "Loop: Off"
	if _animator == null or _clips.is_empty():
		return
	var clip := _animator.get_animation(StringName(_clips[_clip_index]))
	clip.loop_mode = Animation.LOOP_LINEAR if pressed else Animation.LOOP_NONE

func _on_speed_changed(value: float) -> void:
	_set_speed(value, false)

func _set_speed(value: float, sync_slider := true) -> void:
	_speed = clampf(value, 0.05, 2.0)
	if sync_slider:
		_speed_slider.set_value_no_signal(_speed)
	_speed_label.text = "%.2fx" % _speed
	if _animator != null:
		_animator.speed_scale = _speed

func _nudge_speed(step: int) -> void:
	var best := 0
	var best_distance := 999.0
	for index in SPEEDS.size():
		var distance := absf(SPEEDS[index] - _speed)
		if distance < best_distance:
			best_distance = distance
			best = index
	_set_speed(SPEEDS[clampi(best + step, 0, SPEEDS.size() - 1)])

func _on_timeline_changed(value: float) -> void:
	if _animator == null:
		return
	_animator.seek(value, true)
	if not _playing:
		_animator.pause()
	_refresh_time_label()

func _seek_by(delta: float) -> void:
	if _animator == null:
		return
	_timeline.value = clampf(_animator.current_animation_position + delta, 0.0, _animator.current_animation_length)

func _refresh_time_label() -> void:
	if _animator == null:
		_time_label.text = "—"
		return
	_time_label.text = "%.2f / %.2f" % [_animator.current_animation_position, _animator.current_animation_length]

func _update_camera() -> void:
	var yaw := deg_to_rad(_yaw)
	var pitch := deg_to_rad(_pitch)
	var offset := Vector3(
		_distance * cos(pitch) * sin(yaw),
		_distance * -sin(pitch),
		_distance * cos(pitch) * cos(yaw)
	)
	var target := _focus + _pan
	if _subject == "leader" and is_instance_valid(_view) and is_instance_valid(_view.marker):
		target = _view.marker.global_position + Vector3(0, 0.95, 0) + _pan
	elif _subject == "flying" and is_instance_valid(_actor):
		target = _actor.global_position + Vector3(0, 0.85, 0) + _pan
	_camera.look_at_from_position(target + offset, target)
