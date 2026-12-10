shader_type sky;

// Original neon night sky: indigo gradient, a sparse twinkling star field,
// a low magenta/cyan city haze on the horizon, and the system's other worlds:
// one large ringed gas giant, two lesser planets and two moons. Bodies are
// lit by an unseen sun, posterised and finely pixelated to match the voxel
// art, with neon rims. Horizon and zenith colours match the previous
// procedural sky so fog and ambient light keep the measured night exposure.
uniform vec3 top_color : source_color = vec3(0.008, 0.024, 0.090);
uniform vec3 horizon_color : source_color = vec3(0.090, 0.176, 0.361);
uniform vec3 ground_color : source_color = vec3(0.016, 0.031, 0.090);
uniform vec3 haze_pink : source_color = vec3(1.0, 0.333, 0.792);
uniform vec3 haze_cyan : source_color = vec3(0.224, 0.875, 1.0);
uniform vec3 moon_direction = vec3(-0.50, 0.33, -0.80);
uniform vec3 moon2_direction = vec3(-0.33, 0.24, -0.91);
uniform vec3 planet_direction = vec3(0.50, 0.20, -0.84);
uniform vec3 minor_a_direction = vec3(0.10, 0.36, -0.93);
uniform vec3 minor_b_direction = vec3(0.88, 0.30, -0.37);
uniform vec3 sun_direction = vec3(-0.89, 0.22, -0.05);
uniform float planet_radius = 0.22;
uniform float body_brightness = 0.55;
uniform float star_density = 0.0035;
uniform float haze_strength = 0.22;

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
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
	return mix(mix(hash12(i), hash12(i + vec2(1.0, 0.0)), u.x), mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p) {
	return 0.55 * vnoise(p) + 0.3 * vnoise(p * 2.1 + 3.7) + 0.15 * vnoise(p * 4.3 + 9.1);
}

float stars(vec3 dir) {
	// Cube-cell stars keep a stable pattern without a texture.
	vec3 cell = floor(dir * 180.0);
	float pick = hash13(cell);
	if (pick > 1.0 - star_density) {
		vec3 centre = (cell + 0.5) / 180.0;
		float d = length(normalize(centre) - dir) * 180.0;
		float twinkle = 0.65 + 0.35 * sin(TIME * (1.3 + pick * 3.0) + pick * 40.0);
		return smoothstep(0.55, 0.0, d) * twinkle;
	}
	return 0.0;
}

// Disc coordinates of `dir` around a body at `centre` with angular radius
// `radius`: p is in body radii (x right, y up as seen from the ground).
vec2 body_plane(vec3 dir, vec3 centre, float radius, out vec3 right, out vec3 up) {
	right = normalize(cross(centre, vec3(0.0, 1.0, 0.0)));
	up = cross(right, centre);
	if (dot(dir, centre) <= 0.0) {
		return vec2(9.0);
	}
	return vec2(dot(dir, right), dot(dir, up)) / sin(radius);
}

// Sphere normal at disc point p (world space) and the posterised sunlight on it.
float body_light(vec2 p, vec3 centre, vec3 right, vec3 up, out vec3 n_local) {
	float z = sqrt(max(1.0 - dot(p, p), 0.0));
	n_local = vec3(p, z);
	vec3 n = right * p.x + up * p.y - centre * z;
	float lambert = dot(n, normalize(sun_direction));
	float lit = smoothstep(-0.08, 0.35, lambert);
	return floor(lit * 4.0 + 0.5) / 4.0;
}

vec2 pixelate(vec2 p, float grid) {
	return (floor(p * grid) + 0.5) / grid;
}

// rgb premultiplied by coverage in .rgb, coverage in .a
vec4 gas_giant(vec3 dir) {
	vec3 centre = normalize(planet_direction);
	vec3 right;
	vec3 up;
	vec2 p = body_plane(dir, centre, planet_radius, right, up);
	float r = length(p);
	vec4 out_c = vec4(0.0);
	// Ring, tilted; its far half hides behind the planet.
	float tilt = 0.38;
	vec2 q = vec2(p.x * cos(tilt) + p.y * sin(tilt), -p.x * sin(tilt) + p.y * cos(tilt));
	vec2 qe = vec2(q.x, q.y / 0.24);
	float rr = length(qe);
	float ring = smoothstep(1.32, 1.36, rr) * smoothstep(2.15, 2.1, rr);
	ring *= 0.55 + 0.45 * step(0.35, fract(rr * 7.0)) * (0.6 + 0.4 * vnoise(vec2(rr * 30.0, 0.0)));
	ring *= 1.0 - step(1.74, rr) * step(rr, 1.8);
	vec3 ring_col = mix(vec3(0.85, 0.66, 0.55), vec3(0.55, 0.62, 0.9), smoothstep(1.4, 2.1, rr)) * 0.75;
	bool front = q.y < 0.0;
	if (ring > 0.0 && (!front && r > 1.0)) {
		out_c = vec4(ring_col * ring, ring * 0.85);
	}
	// Atmosphere halo.
	float halo = exp(-max(r - 1.0, 0.0) * 22.0) * step(1.0, r);
	vec3 halo_col = mix(vec3(0.3, 0.85, 1.0), vec3(1.0, 0.4, 0.8), 0.5 + 0.5 * p.y);
	out_c.rgb += halo_col * halo * 0.35;
	if (r < 1.0) {
		vec2 pp = pixelate(p, 56.0);
		if (dot(pp, pp) >= 1.0) {
			pp = p;
		}
		vec3 nl;
		float light = body_light(pp, centre, right, up, nl);
		// Bands follow a tilted latitude, swirled by noise.
		float lat = nl.y * cos(0.25) + nl.x * sin(0.25);
		float lon = atan(nl.x, nl.z);
		float swirl = fbm(vec2(lon * 2.0, lat * 6.0)) * 1.6;
		float band = sin(lat * 15.0 + swirl * 2.2);
		vec3 deep = vec3(0.17, 0.19, 0.42);
		vec3 teal = vec3(0.22, 0.52, 0.58);
		vec3 peach = vec3(0.86, 0.58, 0.45);
		vec3 cream = vec3(0.93, 0.82, 0.66);
		vec3 col = mix(deep, teal, smoothstep(-0.6, 0.0, band));
		col = mix(col, peach, smoothstep(0.1, 0.6, band));
		col = mix(col, cream, smoothstep(0.75, 0.95, band) * 0.7);
		// A storm eye.
		col = mix(col, vec3(0.95, 0.45, 0.35), smoothstep(0.12, 0.06, length(pp - vec2(0.32, -0.28))) * 0.8);
		vec3 shade = col * (0.08 + 0.92 * light);
		float rim = pow(1.0 - nl.z, 3.0);
		shade += halo_col * rim * 0.45;
		float cover = smoothstep(1.0, 0.985, r);
		out_c = vec4(mix(out_c.rgb, shade, cover), max(out_c.a, cover));
	}
	if (ring > 0.0 && front) {
		float a = ring * 0.85;
		out_c = vec4(mix(out_c.rgb, ring_col * ring / max(ring, 0.001), a), max(out_c.a, a));
	}
	return out_c;
}

// A small rocky or icy body; `kind` 0 rock, 1 ice, 2 moon.
vec4 small_body(vec3 dir, vec3 centre, float radius, vec3 base, vec3 dark, vec3 rim_col, float kind, float grid) {
	centre = normalize(centre);
	vec3 right;
	vec3 up;
	vec2 p = body_plane(dir, centre, radius, right, up);
	float r = length(p);
	vec4 out_c = vec4(rim_col * exp(-max(r - 1.0, 0.0) * 16.0) * step(1.0, r) * 0.22, 0.0);
	if (r < 1.0) {
		vec2 pp = pixelate(p, grid);
		if (dot(pp, pp) >= 1.0) {
			pp = p;
		}
		vec3 nl;
		float light = body_light(pp, centre, right, up, nl);
		vec2 uv = nl.xy / (1.0 + nl.z) * 2.0;
		vec3 col;
		if (kind < 0.5) {
			col = mix(base, dark, smoothstep(0.45, 0.62, fbm(uv * 2.3 + 4.0)));
		} else if (kind < 1.5) {
			col = mix(base, dark, 0.5 + 0.5 * sin(nl.y * 9.0 + fbm(uv * 3.0) * 3.0));
		} else {
			float crater = smoothstep(0.62, 0.7, vnoise(uv * 4.0 + 1.3)) + smoothstep(0.7, 0.78, vnoise(uv * 9.0 + 7.0)) * 0.6;
			col = mix(base, dark, clamp(crater, 0.0, 1.0) * 0.7 + fbm(uv * 1.5) * 0.25);
		}
		vec3 shade = col * (0.06 + 0.94 * light) + rim_col * pow(1.0 - nl.z, 3.0) * 0.35;
		float cover = smoothstep(1.0, 0.96, r);
		out_c = vec4(mix(out_c.rgb, shade, cover), cover);
	}
	return out_c;
}

vec3 over(vec3 colour, vec4 body) {
	return mix(colour + body.rgb * (1.0 - body.a) * body_brightness, body.rgb * body_brightness, body.a);
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	float up = dir.y;
	vec3 colour;
	if (up >= 0.0) {
		colour = mix(horizon_color, top_color, pow(clamp(up, 0.0, 1.0), 0.55));
		// Neon city glow: pink to the west, cyan to the east, only near the horizon.
		float band = exp(-up * 9.0);
		float side = 0.5 + 0.5 * dir.x;
		vec3 haze = mix(haze_pink, haze_cyan, side) * band * haze_strength;
		vec4 giant = gas_giant(dir);
		vec4 rock = small_body(dir, minor_a_direction, 0.055, vec3(0.78, 0.38, 0.24), vec3(0.42, 0.16, 0.14), vec3(1.0, 0.5, 0.3), 0.0, 22.0);
		vec4 ice = small_body(dir, minor_b_direction, 0.04, vec3(0.55, 0.85, 0.88), vec3(0.28, 0.5, 0.62), vec3(0.4, 0.9, 1.0), 1.0, 18.0);
		vec4 moon = small_body(dir, moon_direction, 0.042, vec3(0.86, 0.9, 1.0), vec3(0.45, 0.5, 0.66), vec3(0.6, 0.75, 1.0), 2.0, 20.0);
		vec4 moon2 = small_body(dir, moon2_direction, 0.026, vec3(0.92, 0.72, 0.9), vec3(0.55, 0.4, 0.62), vec3(1.0, 0.5, 0.85), 2.0, 14.0);
		float cover = max(max(max(giant.a, rock.a), max(ice.a, moon.a)), moon2.a);
		if (!AT_CUBEMAP_PASS) {
			float fade = smoothstep(0.04, 0.32, up);
			colour += vec3(0.80, 0.88, 1.0) * stars(dir) * fade * 0.85 * (1.0 - cover);
		}
		colour = over(colour, rock);
		colour = over(colour, ice);
		colour = over(colour, giant);
		colour = over(colour, moon2);
		colour = over(colour, moon);
		// The moon's soft glow.
		float m = dot(dir, normalize(moon_direction));
		colour += vec3(0.35, 0.45, 0.85) * pow(max(m, 0.0), 220.0) * 0.3;
		// City haze sits in front of everything near the horizon.
		colour += haze;
	} else {
		colour = mix(horizon_color, ground_color, clamp(-up * 4.0, 0.0, 1.0));
	}
	COLOR = colour;
}
