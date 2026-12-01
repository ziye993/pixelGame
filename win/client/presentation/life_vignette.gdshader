shader_type canvas_item;
render_mode unshaded;

uniform vec4 tint : source_color = vec4(0.19, 0.13, 0.19, 1.0);
uniform float inner_radius : hint_range(0.0, 1.0) = 0.52;
uniform float opacity : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 edge = abs(UV * 2.0 - 1.0);
	float radius = pow(dot(edge * edge, edge), 1.0 / 3.0);
	float weight = smoothstep(inner_radius, 1.16, radius);
	COLOR = vec4(tint.rgb, weight * opacity);
}
