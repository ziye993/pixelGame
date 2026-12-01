shader_type spatial;

varying vec3 world_point;
varying float top_face;

float hash_pixel(vec3 p) {
	return fract(sin(dot(p, vec3(19.19, 73.51, 51.13))) * 43758.5453);
}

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
	float beveled = mix(mix(0.87, 0.93, upward), 1.0, smoothstep(0.0, 0.035, border));
	float weathered = mix(weather, 1.0, upward * 0.52);
	ALBEDO = COLOR.rgb * weathered * beveled * mix(0.89, 0.99, upward);
	ROUGHNESS = 0.96;
}
