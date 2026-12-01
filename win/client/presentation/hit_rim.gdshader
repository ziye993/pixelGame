shader_type spatial;
render_mode unshaded, blend_mix, shadows_disabled;

uniform vec4 tint : source_color = vec4(1.0, 0.94, 0.8, 1.0);
uniform float strength : hint_range(0.0, 1.0) = 0.58;

void fragment() {
	float facing = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float rim = pow(1.0 - facing, 1.8);
	ALBEDO = tint.rgb;
	ALPHA = strength * mix(0.14, 0.88, rim);
}
