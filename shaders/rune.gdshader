shader_type spatial;
render_mode blend_add, cull_disabled, unshaded, depth_draw_never;

// Glowing rune disc for the Highland gate and the monument.
uniform vec3 color : source_color = vec3(0.35, 0.85, 1.0);
uniform float energy = 0.4;
uniform float open_amount = 0.0;

global uniform float night;

void fragment() {
	vec2 c = UV - vec2(0.5);
	float r = length(c) * 2.0;
	float a = atan(c.y, c.x);
	float rings = (1.0 - smoothstep(0.0, 0.03, abs(r - 0.92))) + (1.0 - smoothstep(0.0, 0.025, abs(r - 0.62)));
	float spokes = (1.0 - smoothstep(0.0, 0.04, abs(sin(a * 3.0 + TIME * 0.3)))) * step(0.62, r) * step(r, 0.92);
	float glyph = (1.0 - smoothstep(0.0, 0.035, abs(r - 0.3 - 0.05 * sin(a * 6.0 - TIME))));
	float swirl = (0.5 + 0.5 * sin(a * 2.0 + r * 10.0 - TIME * 3.0)) * smoothstep(0.6, 0.0, r) * open_amount;
	float mask = step(r, 1.0);
	ALBEDO = color * (rings + spokes * 0.6 + glyph + swirl * 1.5) * energy * mask * (1.0 + night * 1.2);
}
