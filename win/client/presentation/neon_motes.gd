extends CPUParticles3D
class_name NeonMotes

# Slow, dim specks of cyan, magenta and amber light drifting through the night
# air around the player.  They are small and translucent so they never compete
# with hazard rings, build lines or characters for brightness.
const AREA := Vector3(11.0, 2.6, 11.0)

func _init() -> void:
	name = "NeonMotes"
	amount = 70
	lifetime = 9.0
	preprocess = 9.0
	randomness = 1.0
	local_coords = false
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	emission_box_extents = AREA
	direction = Vector3.UP
	spread = 35.0
	gravity = Vector3(0.0, 0.035, 0.0)
	initial_velocity_min = 0.05
	initial_velocity_max = 0.22
	angular_velocity_min = -20.0
	angular_velocity_max = 20.0
	scale_amount_min = 0.55
	scale_amount_max = 1.25
	var fade := Curve.new()
	fade.add_point(Vector2(0.0, 0.0))
	fade.add_point(Vector2(0.2, 1.0))
	fade.add_point(Vector2(0.8, 1.0))
	fade.add_point(Vector2(1.0, 0.0))
	scale_amount_curve = fade
	var palette := Gradient.new()
	palette.set_color(0, Color(0.22, 0.88, 1.0, 0.55))
	palette.set_color(1, Color(1.0, 0.33, 0.79, 0.55))
	palette.add_point(0.5, Color(1.0, 0.74, 0.35, 0.45))
	color_initial_ramp = palette
	var quad := QuadMesh.new()
	quad.size = Vector2(0.045, 0.045)
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	glow.vertex_color_use_as_albedo = true
	glow.vertex_color_is_srgb = RenderingServer.get_current_rendering_method() != "gl_compatibility"
	glow.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	glow.no_depth_test = false
	quad.material = glow
	mesh = quad

func follow(point: Vector3) -> void:
	global_position = point + Vector3.UP * 2.2
