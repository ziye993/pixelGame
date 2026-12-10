extends MultiMeshInstance3D

const PIECES := 36
const LIFETIME := 5.0
const COLORS := [Color("#10dfff"), Color("#fc35a4"), Color("#ffce39")]

var age := LIFETIME
var _paint := StandardMaterial3D.new()

func _ready() -> void:
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_paint.vertex_color_use_as_albedo = true
	_paint.vertex_color_is_srgb = RenderingServer.get_current_rendering_method() != "gl_compatibility"
	_paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_paint.no_depth_test = false
	var cube := BoxMesh.new()
	cube.size = Vector3.ONE
	cube.material = _paint
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = cube
	multimesh.instance_count = PIECES
	visible = false

func stamp(point: Vector3, amount: int, view: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(point * 100.0))
	age = 0.0
	visible = true
	position = Vector3(point.x, 0.0, point.z)
	_paint.albedo_color = Color(1, 1, 1, 0.91)
	var tint: Color = COLORS[rng.randi_range(0, COLORS.size() - 1)]
	var radius := clampf(sqrt(float(amount)) * 0.14, 0.43, 1.24)
	for index in PIECES:
		var angle := rng.randf_range(0, TAU)
		var spread := radius * sqrt(rng.randf())
		var offset := Vector2(cos(angle), sin(angle)) * spread
		offset = offset.snapped(Vector2.ONE * 0.075)
		var tile := Vector2i(floori(point.x + offset.x), floori(point.z + offset.y))
		var surface: float = view.obstacle_top(tile)
		var size := lerpf(0.075, 0.27, pow(1.0 - spread / radius, 0.65))
		var block := Vector3(size, 0.006, size * rng.randf_range(0.6, 1.25))
		multimesh.set_instance_transform(index, Transform3D(Basis.from_scale(block), Vector3(offset.x, surface + 0.025 + index * 0.0001, offset.y)))
		multimesh.set_instance_color(index, tint.lightened(rng.randf_range(0, 0.21)))
	# Include elevated surfaces sampled during the stamp.
	multimesh.custom_aabb = AABB(Vector3(-1.5, -0.08, -1.5), Vector3(3, 7, 3))

func _process(delta: float) -> void:
	if not visible:
		return
	age += delta
	if age >= LIFETIME:
		hide()
	elif age > LIFETIME - 1.0:
		_paint.albedo_color.a = (LIFETIME - age) * 0.91
