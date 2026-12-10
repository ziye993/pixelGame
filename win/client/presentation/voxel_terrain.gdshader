shader_type spatial;

// Shared voxel terrain material. All three perspectives see this surface, so
// detail is layered by scale: macro patches (read from the 24 m top-down
// camera), tile-scale wear (third person) and 21 px/m grain (first person).

varying vec3 world_point;
varying float top_face;

float hash_pixel(vec3 p) {
	return fract(sin(dot(p, vec3(19.19, 73.51, 51.13))) * 43758.5453);
}

float hash2(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// Value noise on a coarse grid; blocky steps are snapped to the 1/21 m voxel
// pixel so the variation never looks like a smooth photographic gradient.
float macro_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = floor(f * 6.0) / 6.0;
	f = f * f * (3.0 - 2.0 * f);
	float a = hash2(i);
	float b = hash2(i + vec2(1.0, 0.0));
	float c = hash2(i + vec2(0.0, 1.0));
	float d = hash2(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

#include "res://presentation/authored_color.gdshaderinc"

void vertex() {
	world_point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	top_face = sign(NORMAL.y);
}

void fragment() {
	vec3 pixel = floor(world_point * 21.0 + 0.0001);
	float patch = hash_pixel(floor(pixel / 3.0));
	float grain = hash_pixel(pixel);
	float weather = mix(0.83, 1.13, patch) + (grain - 0.5) * 0.09;
	float border = min(min(UV.x, 1.0 - UV.x), min(UV.y, 1.0 - UV.y));
	float upward = max(top_face, 0.0);
	// Top faces catch a lighter chamfer like a moulded block; sides darken.
	float edge = 1.0 - smoothstep(0.0, 0.05, border);
	float beveled = mix(mix(0.87, 1.0, upward), 1.0, smoothstep(0.0, 0.035, border));
	beveled *= 1.0 + edge * upward * 0.07;
	float weathered = mix(weather, 1.0, upward * 0.52);
	vec3 base = authored_color(COLOR.rgb) * weathered * beveled * mix(0.89, 0.99, upward);

	// Macro variation only on ground-level tops: two octaves of patchy wear,
	// pulling some areas toward damp moss and others toward dry warm dust.
	float ground = upward * (1.0 - smoothstep(0.05, 0.35, world_point.y));
	vec2 snapped = pixel.xz / 21.0;
	float large = macro_noise(snapped / 9.0);
	float medium = macro_noise(snapped / 3.2 + 17.0);
	float wear = large * 0.65 + medium * 0.35;
	vec3 moss = base * vec3(0.86, 1.08, 0.92);
	vec3 dust = base * vec3(1.12, 1.04, 0.92);
	vec3 varied = mix(moss, dust, smoothstep(0.3, 0.72, wear));
	varied *= mix(0.9, 1.08, medium);
	// Sparse lighter grit flecks read as texture in first person close-ups.
	float fleck = step(0.985, grain) * 0.025;
	varied += fleck * ground;
	ALBEDO = mix(base, varied, ground);
	ROUGHNESS = 0.96;
}
