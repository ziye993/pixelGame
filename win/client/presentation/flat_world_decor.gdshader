shader_type spatial;
render_mode cull_disabled;

// Ground dressing of the flat world (docs/37): COLOR is the vertex shade
// times the MultiMesh instance colour; `glow` lets night flowers shine.
uniform float glow = 0.0;

void fragment() {
	vec3 c = COLOR.rgb;
	vec3 linear = mix(pow((c + vec3(0.055)) / vec3(1.055), vec3(2.4)), c / vec3(12.92), lessThan(c, vec3(0.04045)));
	ALBEDO = linear;
	ROUGHNESS = 0.92;
	EMISSION = linear * glow;
}
