shader_type spatial;

varying vec3 world_point;
varying float top_face;

void vertex() {
	world_point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	top_face = sign(NORMAL.y);
}

void fragment() {
	vec2 pixel = floor(world_point.xz * 20.0) / 20.0;
	float t = floor(TIME * 12.0) / 12.0;
	float wave = sin(pow(abs(pixel.x) * 0.04, 1.18) * 88.0 + pixel.y * 5.0 + t * 1.8);
	wave += sin(pixel.y * 14.0 - pixel.x * 6.0 + sin(pixel.x * 2.4 + pixel.y * 1.5) * 2.4 + t * 1.1);
	float flecks = smoothstep(0.95, 1.87, wave);
	float shoal = 0.5 + 0.5 * sin(pixel.x * 2.1 + sin(pixel.y * 2.1 + t * 0.4));
	vec3 deep = vec3(0.012, 0.085, 0.16);
	vec3 shallow = vec3(0.020, 0.19, 0.29);
	vec3 ripple = vec3(0.052, 0.36, 0.48);
	ALBEDO = mix(deep, shallow, shoal) + ripple * flecks * 0.16;
	EMISSION = (shallow * 0.07 + ripple * flecks * 0.12) * max(top_face, 0.0);
	ROUGHNESS = 0.63;
	SPECULAR = 0.25;
}
