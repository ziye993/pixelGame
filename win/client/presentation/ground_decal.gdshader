shader_type spatial;
// Flat pixel-art ground marks from the generated atlas (ground_decals.gd).
// Lit like the ground so they sit in shadow and fog; glossy kinds (puddles)
// get low roughness and a faint glow on their neon reflection pixels.
// INSTANCE_CUSTOM: x, y = atlas cell, z = gloss (0..1).
render_mode blend_mix, depth_draw_never, cull_back, specular_schlick_ggx;

uniform sampler2D atlas : source_color, filter_nearest;
uniform float cells = 4.0;
uniform float cell_pixels = 32.0;

varying vec3 decal;

void vertex() {
	decal = INSTANCE_CUSTOM.xyz;
}

void fragment() {
	// Stay half a texel inside the cell so nearest sampling never bleeds.
	vec2 inset = clamp(UV, vec2(0.5 / cell_pixels), vec2(1.0 - 0.5 / cell_pixels));
	vec4 texel = texture(atlas, (decal.xy + inset) / cells);
	if (texel.a < 0.02) {
		discard;
	}
	ALBEDO = texel.rgb;
	ALPHA = texel.a;
	ROUGHNESS = mix(0.92, 0.12, decal.z);
	float neon = smoothstep(0.55, 0.85, max(texel.g, texel.b)) * step(0.8, texel.a);
	EMISSION = texel.rgb * neon * decal.z * 0.9;
}
