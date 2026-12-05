shader_type spatial;
render_mode blend_mix, unshaded, cull_disabled, depth_draw_never, shadows_disabled;

// Churning white water where a waterfall lands: foam spreading outward in
// broken rings and thinning toward the rim. Drawn on a disc (UV centred).
#include "res://shaders/noise.gdshaderinc"

uniform vec3 foam_color : source_color = vec3(0.94, 0.97, 0.98);
uniform float speed = 0.7;
uniform float strength = 1.0;

void fragment() {
	vec2 c = UV * 2.0 - 1.0;
	float r = length(c);
	float a = atan(c.y, c.x);
	float spread = r - TIME * speed * 0.25;
	float n1 = sg_fbm(vec2(a * 2.5 + 11.0, spread * 6.0));
	float n2 = sg_noise(vec2(c.x * 7.0 + TIME * 0.4, c.y * 7.0 - TIME * 0.3));
	float bubbles = smoothstep(0.45, 0.7, n1 * 0.7 + n2 * 0.45);
	float core = smoothstep(0.55, 0.0, r);
	float fade = smoothstep(1.0, 0.55, r);
	float f = clamp(core * 0.85 + bubbles * fade, 0.0, 1.0);
	ALBEDO = foam_color;
	ALPHA = f * strength * 0.9;
}
