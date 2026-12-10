shader_type spatial;
render_mode cull_disabled;

// Merged city meshes of the flat world (docs/37). One material for every
// building and prop: COLOR is the albedo, UV2.x an emission strength
// (lamps, signs, door strips) and UV2.y the window code of a facade:
// floor(code) picks the light colour, fract(code) the share of lit windows.
// UV holds facade metres (along, up); each building offsets `along` by its
// seed so neighbouring towers light different windows.
// `underside_only` (tunnel roof): drawn only for a camera below the surface,
// so a follow camera above the tunnel still sees the player inside.
uniform float window_floor = 3.2;
uniform float window_bay = 2.6;
uniform bool underside_only = false;
varying vec3 world_pos;

vec3 to_linear(vec3 c) {
	return mix(pow((c + vec3(0.055)) / vec3(1.055), vec3(2.4)), c / vec3(12.92), lessThan(c, vec3(0.04045)));
}

float hash12(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

vec3 window_colour(float style) {
	if (style < 1.5) return vec3(0.30, 0.92, 1.00);
	if (style < 2.5) return vec3(1.00, 0.70, 0.36);
	if (style < 3.5) return vec3(0.82, 0.90, 1.00);
	if (style < 4.5) return vec3(1.00, 0.42, 0.82);
	return vec3(0.55, 0.52, 0.42);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (underside_only && CAMERA_POSITION_WORLD.y > world_pos.y - 0.05) {
		discard;
	}
	vec3 base = to_linear(COLOR.rgb);
	vec3 emit = base * UV2.x;
	float rough = 0.82;
	float code = UV2.y;
	if (code > 0.5) {
		float style = floor(code);
		float lit = fract(code);
		vec2 f = UV;
		float level = floor(f.y / window_floor);
		float bay = floor(f.x / window_bay);
		vec2 cell = vec2(fract(f.x / window_bay), fract(f.y / window_floor));
		float pane = step(0.2, cell.x) * step(cell.x, 0.8) * step(0.32, cell.y) * step(cell.y, 0.86) * step(0.5, level);
		float on = step(hash12(vec2(bay, level) * 1.37 + 0.5), lit);
		float flicker = 0.75 + 0.5 * hash12(vec2(bay * 3.1, level * 1.7));
		base = mix(base, vec3(0.02, 0.025, 0.045), pane * 0.88);
		rough = mix(rough, 0.25, pane);
		emit += window_colour(style) * pane * on * 1.7 * flicker;
	}
	ALBEDO = base;
	ROUGHNESS = rough;
	EMISSION = emit;
}
