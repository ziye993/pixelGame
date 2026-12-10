shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_back;

// Soft neon edge light for characters, as if lit by the city signs behind
// them.  Additive and only on grazing angles, so faces and faction colours keep
// their own albedo while the silhouette separates from the dark background.
uniform vec4 rim_color : source_color = vec4(0.22, 0.88, 1.0, 1.0);
uniform float strength : hint_range(0.0, 1.0) = 0.55;
uniform float sharpness = 3.2;

void fragment() {
	float facing = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float rim = pow(1.0 - facing, sharpness);
	// Light falls from above: keep the rim stronger on the upper body.
	float from_above = 0.65 + 0.35 * clamp((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y + 0.4, 0.0, 1.0);
	ALBEDO = rim_color.rgb * rim * strength * from_above;
}
