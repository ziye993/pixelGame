shader_type spatial;
render_mode shadows_disabled;

// Voxel flame cubes: each cube keeps its square shape and hops up and down in
// whole steps, with brightness flickering in steps, so the fire reads as
// stacked blocks rather than a stretched smooth flame.
#include "res://presentation/authored_color.gdshaderinc"

varying vec3 fire_color;
varying float hot_layer;
varying float flicker;

void vertex() {
	fire_color = authored_color(COLOR.rgb);
	hot_layer = INSTANCE_CUSTOM.g;
	float tick = floor(TIME * 7.0);
	float phase = tick * 0.61 + INSTANCE_CUSTOM.r * 6.283185;
	float wave = sin(phase) * 0.5 + 0.5;
	float steps = floor(wave * 3.0) / 3.0;
	flicker = 0.75 + 0.25 * floor(fract(sin(tick * 12.9898 + INSTANCE_CUSTOM.r * 78.233) * 43758.5453) * 3.0) / 2.0;
	VERTEX.y += steps * 0.09 * hot_layer / max(MODEL_MATRIX[1].y, 0.001);
}

void fragment() {
	ALBEDO = fire_color * 0.7;
	EMISSION = fire_color * mix(0.15, 0.95, hot_layer) * flicker;
	ROUGHNESS = 1.0;
}
