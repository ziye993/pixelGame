shader_type spatial;
render_mode cull_disabled;

// Terrain of the flat world (docs/37), every level of detail.
// Coarse geometry (the whole-map horizon mesh and the 32 m chunks): detailed
// chunks draw inside [hole_min, hole_max] and the horizon mesh discards there
// so the two never fight. Rivers are narrower than that geometry's vertex
// spacing, so water is painted from a mask texture: the high byte of the
// baked int16 heights (>= 128 means below zero, i.e. river bed or sea).
// Ground paint (all levels): surface.png gives the ground finish per 2 m
// block (pavement, plaza, park, dirt, field, sand, rocky) and roads.png the
// road coverage; open turf is varied with world-space noise. Relief keeps
// the vertex colours. Presentation only.
uniform vec2 hole_min = vec2(0.0);
uniform vec2 hole_max = vec2(0.0);
uniform sampler2D water_mask : filter_linear, repeat_disable;
uniform bool water_mask_enabled = true;
uniform float mask_points = 2501.0;
uniform float grid_m = 4.0;
uniform vec3 water_color : source_color = vec3(0.13, 0.33, 0.42);
uniform sampler2D surface_cls : filter_nearest, repeat_disable;
uniform sampler2D surface_road : filter_linear_mipmap, repeat_disable;
uniform bool surface_enabled = false;
uniform float surface_span = 10000.0;
uniform vec3 road_glow : source_color = vec3(0.21, 0.88, 1.0);
varying vec3 world_pos;
varying float local_y;

vec3 to_linear(vec3 c) {
	return mix(pow((c + vec3(0.055)) / vec3(1.055), vec3(2.4)), c / vec3(12.92), lessThan(c, vec3(0.04045)));
}

float hash12(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash12(i);
	float b = hash12(i + vec2(1.0, 0.0));
	float c = hash12(i + vec2(0.0, 1.0));
	float d = hash12(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

vec3 turf(vec2 p) {
	vec3 moss = to_linear(vec3(0.176, 0.271, 0.208));
	vec3 meadow = to_linear(vec3(0.235, 0.353, 0.255));
	vec3 dry = to_linear(vec3(0.337, 0.337, 0.220));
	vec3 teal = to_linear(vec3(0.200, 0.314, 0.290));
	vec3 c = mix(moss, meadow, smoothstep(0.3, 0.72, vnoise(p / 230.0)));
	c = mix(c, dry, smoothstep(0.62, 0.86, vnoise(p / 64.0 + 7.3)) * 0.85);
	c = mix(c, teal, smoothstep(0.66, 0.9, vnoise(p / 150.0 + 17.0)) * 0.7);
	return c * (0.86 + 0.26 * vnoise(p / 7.0));
}

vec3 finish(int cls, vec2 p) {
	float grain = vnoise(p / 3.0);
	if (cls == 1) {
		vec2 f = fract(p / 3.0);
		float seam = max(step(f.x, 0.04), step(f.y, 0.04));
		vec3 c = to_linear(vec3(0.306, 0.322, 0.400)) * (0.9 + 0.12 * hash12(floor(p / 3.0)));
		return c * (1.0 - 0.22 * seam);
	}
	if (cls == 2) {
		vec2 cell = floor(p / 2.0);
		float checker = mod(cell.x + cell.y, 2.0);
		return to_linear(vec3(0.482, 0.471, 0.580)) * (0.9 + 0.1 * checker);
	}
	if (cls == 3) {
		return to_linear(vec3(0.231, 0.388, 0.251)) * (0.85 + 0.3 * grain);
	}
	if (cls == 4) {
		return to_linear(vec3(0.329, 0.278, 0.227)) * (0.82 + 0.3 * grain);
	}
	if (cls == 5) {
		float row = step(0.5, fract(p.x / 2.2));
		return mix(to_linear(vec3(0.294, 0.353, 0.173)), to_linear(vec3(0.400, 0.376, 0.227)), row) * (0.9 + 0.15 * grain);
	}
	if (cls == 6) {
		return to_linear(vec3(0.608, 0.561, 0.439)) * (0.88 + 0.18 * vnoise(p / 1.3));
	}
	if (cls == 8) {
		vec3 deep = to_linear(vec3(0.145, 0.255, 0.118));
		vec3 moss = to_linear(vec3(0.235, 0.380, 0.165));
		vec3 shade = to_linear(vec3(0.085, 0.130, 0.070));
		vec3 c = mix(deep, moss, vnoise(p / 16.0));
		c = mix(c, shade, smoothstep(0.55, 0.92, vnoise(p / 6.5)) * 0.6);
		return c * (0.88 + 0.22 * grain);
	}
	return to_linear(vec3(0.341, 0.329, 0.369)) * (0.75 + 0.45 * vnoise(p / 1.7));
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	local_y = VERTEX.y;
}

void fragment() {
	if (world_pos.x > hole_min.x && world_pos.x < hole_max.x && world_pos.z > hole_min.y && world_pos.z < hole_max.y) {
		discard;
	}
	vec3 albedo = to_linear(COLOR.rgb);
	float rough = 0.95;
	vec3 glow = vec3(0.0);
	if (surface_enabled) {
		vec2 uv = world_pos.xz / surface_span;
		float near = 1.0 - smoothstep(600.0, 1100.0, length(world_pos - CAMERA_POSITION_WORLD));
		int cls = int(texture(surface_cls, uv).r * 255.0 + 0.5);
		bool plane = abs(local_y) < 0.08;
		if (plane && cls == 0) {
			albedo = turf(world_pos.xz);
		} else if (cls != 0) {
			albedo = mix(albedo, finish(cls, world_pos.xz), mix(0.75, 1.0, near));
		}
		float road = texture(surface_road, uv).r;
		if (road > 0.01 && local_y > -0.3) {
			float cover = smoothstep(0.22, 0.62, road);
			albedo = mix(albedo, to_linear(vec3(0.118, 0.122, 0.153)) * (0.9 + 0.15 * vnoise(world_pos.xz / 1.5)), cover);
			rough = mix(rough, 0.55, cover);
			float edge = 1.0 - smoothstep(0.0, 0.17, abs(road - 0.5));
			glow += road_glow * edge * mix(0.35, 0.6, near);
		}
	}
	if (water_mask_enabled) {
		vec2 uv = (world_pos.xz / grid_m + 0.5) / mask_points;
		float water = smoothstep(0.45, 0.55, texture(water_mask, uv).g);
		albedo = mix(albedo, water_color, water);
		rough = mix(rough, 0.15, water);
		glow *= 1.0 - water;
	}
	ALBEDO = albedo;
	ROUGHNESS = rough;
	EMISSION = glow;
}
