shader_type spatial;
render_mode shadows_disabled;

varying vec3 fire_color;
varying float hot_layer;

void vertex() {
	fire_color = COLOR.rgb;
	hot_layer = INSTANCE_CUSTOM.g;
	float tick = floor(TIME * 8.0);
	float phase = tick * 0.58 + INSTANCE_CUSTOM.r * 6.283185;
	float wave = sin(phase) * 0.5 + 0.5;
	// Anchor the animation at the bottom of each voxel, leaving the ground
	// perimeter stationary even when nearby fire volumes overlap.
	VERTEX.y = (VERTEX.y + 0.5) * (1.0 + wave * hot_layer * 0.34) - 0.5;
}

void fragment() {
	ALBEDO = fire_color * 0.68;
	EMISSION = fire_color * mix(0.10, 0.61, hot_layer);
	ROUGHNESS = 1.0;
}
