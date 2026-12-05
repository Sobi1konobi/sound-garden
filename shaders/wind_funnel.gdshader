shader_type spatial;
render_mode blend_add, cull_disabled, unshaded, depth_draw_never, shadows_disabled;

// The vortex beneath a wind platform: streaks of air spiralling down and
// thinning out into nothing. UV.x runs around, UV.y runs down the funnel.
#include "res://shaders/noise.gdshaderinc"

uniform vec3 color : source_color = vec3(0.7, 1.0, 0.95);
uniform float fade = 1.0;
uniform float twist = 2.5;
uniform float speed = 1.6;

void fragment() {
	float u = UV.x;
	float v = UV.y;
	float t = TIME;
	float s = u * 6.0 + v * twist - t * speed;
	float streak = smoothstep(0.55, 0.95, 0.5 + 0.5 * sin(s * 6.2831853));
	float n = sg_noise(vec2(u * 18.0 + v * 4.0 - t * 2.0, v * 6.0 - t * 1.5));
	streak *= 0.4 + 0.9 * n;
	float top = smoothstep(0.0, 0.12, v);
	float bottom = smoothstep(1.0, 0.45, v);
	ALBEDO = color * streak * top * bottom * 0.85 * fade;
}
