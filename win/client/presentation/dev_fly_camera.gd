extends Node3D

## DEVELOPMENT ONLY: free-fly camera for looking over the baked flat world
## (docs/37). Not part of the game: main.gd creates it only for a flat world
## opened from Dev Tools (PIXELGAME_CANONICAL_DEV_LAUNCH=1).
##
## F7 (or L, for keyboards whose F-row needs Fn) toggles it. While flying, the character stays where it stood and takes
## no input; nothing is sent to the server. Release the camera with F7 to
## return to the character.
##   WASD        fly (relative to where the camera looks)
##   Space / C   up / down (Ctrl also goes down)
##   Shift       4x faster
##   Mouse       look;  wheel: base speed
## Hovering is the default: with no key held the camera stays in the air.

const SPEEDS := [5.0, 10.0, 20.0, 40.0, 80.0, 160.0, 320.0]
const FAST := 4.0
const LOOK := 0.0025
const FLY_FOG_DENSITY := 0.0002

var active := false
var view: Node3D
var terrain: Node
var _camera := Camera3D.new()
var _yaw := 0.0
var _pitch := -0.3
var _speed_index := 3
var _saved_mouse := Input.MOUSE_MODE_VISIBLE
var _saved_fog := -1.0
var _saved_camera: Camera3D
var _hud := CanvasLayer.new()
var _label := Label.new()

func _ready() -> void:
	# After the game view, so this camera wins every frame while active.
	process_priority = 1000
	_camera.name = "DevFlyCamera"
	_camera.fov = 70.0
	_camera.near = 0.2
	_camera.far = 9000.0
	add_child(_camera)
	_hud.layer = 120
	_hud.visible = false
	add_child(_hud)
	_label.position = Vector2(16, 120)
	_label.add_theme_font_size_override("font_size", 16)
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 6)
	_hud.add_child(_label)

func toggle() -> void:
	set_active(not active)

func set_active(on: bool) -> void:
	if on == active:
		return
	active = on
	_hud.visible = on
	var environment: Environment = view.get("_environment") if view != null else null
	if on:
		var from := get_viewport().get_camera_3d()
		_saved_camera = from
		var start: Transform3D = from.global_transform if from != null else Transform3D(Basis(), Vector3(5000, 40, 5000))
		_camera.global_transform = start
		var forward := -start.basis.z
		_yaw = atan2(-forward.x, -forward.z)
		_pitch = clampf(asin(clampf(forward.y, -1.0, 1.0)), -1.5, 1.5)
		_camera.global_position = start.origin + Vector3.UP * 2.0
		_saved_mouse = Input.mouse_mode
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		if environment != null:
			_saved_fog = environment.fog_density
			environment.fog_density = FLY_FOG_DENSITY
		_camera.make_current()
	else:
		Input.mouse_mode = _saved_mouse
		if environment != null and _saved_fog >= 0.0:
			environment.fog_density = _saved_fog
		if terrain != null:
			terrain.set("focus_override", null)
		_camera.current = false
		if is_instance_valid(_saved_camera):
			_saved_camera.make_current()

func _input(event: InputEvent) -> void:
	if not active:
		return
	if event is InputEventMouseMotion:
		_yaw -= event.relative.x * LOOK
		_pitch = clampf(_pitch - event.relative.y * LOOK, -1.55, 1.55)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_speed_index = mini(_speed_index + 1, SPEEDS.size() - 1)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_speed_index = maxi(_speed_index - 1, 0)

func _process(delta: float) -> void:
	if not active:
		return
	_camera.global_basis = Basis.from_euler(Vector3(_pitch, _yaw, 0.0))
	var input := Vector3.ZERO
	if Input.is_physical_key_pressed(KEY_W):
		input.z -= 1.0
	if Input.is_physical_key_pressed(KEY_S):
		input.z += 1.0
	if Input.is_physical_key_pressed(KEY_A):
		input.x -= 1.0
	if Input.is_physical_key_pressed(KEY_D):
		input.x += 1.0
	var lift := 0.0
	if Input.is_physical_key_pressed(KEY_SPACE):
		lift += 1.0
	if Input.is_physical_key_pressed(KEY_C) or Input.is_physical_key_pressed(KEY_CTRL):
		lift -= 1.0
	var speed: float = SPEEDS[_speed_index] * (FAST if Input.is_physical_key_pressed(KEY_SHIFT) else 1.0)
	var motion := _camera.global_basis * input.limit_length(1.0) + Vector3.UP * lift
	var position := _camera.global_position + motion * speed * delta
	position.x = clampf(position.x, -2000.0, 12000.0)
	position.z = clampf(position.z, -2000.0, 12000.0)
	position.y = clampf(position.y, 0.3, 3000.0)
	_camera.global_position = position
	if not _camera.current:
		_camera.make_current()
	if terrain != null:
		terrain.set("focus_override", position)
	_label.text = "DEV FLY (F7 or L to return)   x %d  y %d   height %d m   speed %d m/s\nWASD fly  Space/C up/down  Shift x4  wheel speed" % [
		roundi(position.x), roundi(position.z), roundi(position.y), roundi(speed)]
