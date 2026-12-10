shader_type spatial;
render_mode unshaded, cull_back;

// Skyline neon: billboards hum, rooftop beacons blink. Each instance gets its
// own phase from its world position so the city never pulses in lockstep.
// INSTANCE_CUSTOM.r picks the mode: 0 = steady hum, 1 = beacon blink, 2 = flicker.
uniform float hum_depth = 0.18;
uniform float beacon_floor = 0.12;

#include "res://presentation/authored_color.gdshaderinc"

varying vec4 tint;
varying float phase;
varying float mode;

void vertex() {
	tint = vec4(authored_color(COLOR.rgb), COLOR.a);
	vec3 origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	phase = fract(sin(dot(origin.xz, vec2(12.9898, 78.233))) * 43758.5453) * 6.2831;
	mode = INSTANCE_CUSTOM.r;
}

void fragment() {
	float level = 1.0 - hum_depth * (0.5 + 0.5 * sin(TIME * 1.7 + phase));
	if (mode > 0.5 && mode < 1.5) {
		float pulse = fract(TIME * 0.45 + phase / 6.2831);
		level = mix(beacon_floor, 1.0, smoothstep(0.18, 0.0, pulse));
	} else if (mode >= 1.5) {
		float t = floor(TIME * 12.0 + phase * 7.0);
		float r = fract(sin(t * 91.17 + phase) * 1735.13);
		level = r > 0.94 ? 0.25 : 1.0;
	}
	ALBEDO = tint.rgb * level;
}
