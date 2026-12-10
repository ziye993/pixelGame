extends MeshInstance3D

signal sweep_started(weapon_id: String)

const MAX_SAMPLES := 8
const SAMPLE_SPACING := 0.021
const MAX_SAMPLE_JUMP := 1.25

var _ribbon := ImmediateMesh.new()
var _samples: Array[Dictionary] = []
var _motion: Tween
var _read_points: Callable
var _weapon_id := ""
var _hammer := false
var _entered_sweep := false
var _time := 0.0


func _ready() -> void:
	name = "LocalMeleeTrail"
	top_level = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ink := StandardMaterial3D.new()
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.cull_mode = BaseMaterial3D.CULL_DISABLED
	ink.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ink.vertex_color_use_as_albedo = true
	ink.vertex_color_is_srgb = RenderingServer.get_current_rendering_method() != "gl_compatibility"
	material_override = ink
	mesh = _ribbon
	hide()


func begin(weapon_id: String, motion: Tween, read_points: Callable) -> void:
	cancel()
	_weapon_id = weapon_id
	_hammer = weapon_id == "hammer"
	_motion = motion
	_read_points = read_points


func cancel() -> void:
	_motion = null
	_read_points = Callable()
	_samples.clear()
	_entered_sweep = false
	_time = 0.0
	hide()


func advance(delta: float, reduced: bool) -> void:
	if _motion == null and _samples.is_empty():
		return
	_time += delta
	var lifetime := 0.115 if _hammer else 0.095
	while not _samples.is_empty() and _time - float(_samples[0]["time"]) >= lifetime:
		_samples.pop_front()
	if _motion != null and _motion.is_valid() and _read_points.is_valid():
		var elapsed := _motion.get_total_elapsed_time()
		var enter := 0.240 if _hammer else 0.065
		var exit := 0.390 if _hammer else 0.175
		if elapsed >= enter:
			if not _entered_sweep and elapsed <= exit + 0.044:
				_entered_sweep = true
				sweep_started.emit(_weapon_id)
			if elapsed <= exit:
				_sample(_read_points.call())
		if elapsed > exit:
			_motion = null
	else:
		_motion = null
	if _samples.size() < 2:
		hide()
		return
	_draw_ribbon(lifetime, reduced)


func _sample(points: PackedVector3Array) -> void:
	if points.size() < 3:
		return
	var edge := points[0] if _hammer else points[points.size() - 1]
	var inside := edge.move_toward(points[2] if _hammer else points[1], 0.066 if _hammer else 0.035)
	if not _samples.is_empty():
		var separation := edge.distance_squared_to(_samples[-1]["edge"])
		if separation < SAMPLE_SPACING * SAMPLE_SPACING:
			return
		if separation > MAX_SAMPLE_JUMP * MAX_SAMPLE_JUMP:
			_samples.clear()
	_samples.append({"edge": edge, "inside": inside, "time": _time})
	if _samples.size() > MAX_SAMPLES:
		_samples.pop_front()


func _draw_ribbon(lifetime: float, reduced: bool) -> void:
	var tint := Color("#f5c484") if _hammer else Color("#b8f3f3")
	var opacity := (0.42 if _hammer else 0.52) * (0.4 if reduced else 1.0)
	_ribbon.clear_surfaces()
	_ribbon.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for sample in _samples:
		tint.a = opacity * (1.0 - clampf((_time - float(sample["time"])) / lifetime, 0.0, 1.0))
		_ribbon.surface_set_color(tint)
		_ribbon.surface_add_vertex(sample["edge"])
		tint.a *= 0.42
		_ribbon.surface_set_color(tint)
		_ribbon.surface_add_vertex(sample["inside"])
	_ribbon.surface_end()
	show()
