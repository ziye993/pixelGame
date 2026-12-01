shader_type spatial;
render_mode unshaded, shadows_disabled, depth_prepass_alpha;
uniform vec4 tint : source_color = vec4(0.10,0.91,0.94,1.0);
varying float world_height;
void vertex() {
	world_height = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}
void fragment() {
	float rim = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 2.0);
	float band = smoothstep(0.82, 0.99, sin(world_height * 65.0 - TIME * 3.0));
	ALBEDO = tint.rgb * (0.70 + rim * 0.8 + band * 0.34);
	ALPHA = 0.33 + 0.42 * rim + 0.15 * band;
}
