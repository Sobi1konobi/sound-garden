shader_type spatial;
render_mode blend_add, cull_disabled, unshaded, depth_draw_never, shadows_disabled;

// The wind platform's top: a cushion of air spun into spiral arms, with a soft
// glowing eye, drifting gusts, a bright rim, and a band around the edge that
// shrinks as the platform's time runs out.
#include "res://shaders/noise.gdshaderinc"

uniform vec3 color : source_color = vec3(0.75, 1.0, 0.95);
uniform vec3 deep : source_color = vec3(0.35, 0.75, 0.9);
uniform float fade = 1.0;
uniform float remain = 1.0;   // 1 = fresh, 0 = about to vanish
uniform float pulse = 0.0;    // flashes when stepped on

void fragment() {
	vec2 c = UV - vec2(0.5);
	float r = length(c) * 2.0;
	float ang = atan(c.y, c.x);
	float t = TIME;
	// three layers of spiral arms turning at different speeds
	float a1 = 0.5 + 0.5 * sin(ang * 4.0 + log(r + 0.05) * 7.0 - t * 6.0);
	float a2 = 0.5 + 0.5 * sin(-ang * 3.0 + log(r + 0.05) * 5.0 - t * 3.5);
	float gust = sg_fbm(vec2(ang * 1.6 + t * 1.8, r * 3.0 - t * 0.7));
	float arms = pow(a1, 3.0) * 0.8 + pow(a2, 4.0) * 0.45 + smoothstep(0.55, 0.85, gust) * 0.6;
	float body = smoothstep(1.0, 0.82, r) * smoothstep(0.0, 0.25, r);
	float eye = smoothstep(0.35, 0.0, r) * 0.6;
	float rim = smoothstep(0.84, 0.94, r) * smoothstep(1.0, 0.95, r);
	// the timer band: an arc around the rim that shrinks as time runs out
	float frac = fract((ang / 6.2831853) + 0.25);
	float band = smoothstep(0.9, 0.93, r) * smoothstep(0.985, 0.955, r) * step(frac, remain);
	float flicker = remain < 0.25 ? 0.6 + 0.4 * sin(t * 30.0) : 1.0;
	vec3 col = mix(deep, color, arms) * (arms * body * 0.7 + eye * 0.8) + color * rim * 0.8;
	col += vec3(1.0, 1.0, 0.95) * band * 1.4 * flicker;
	col *= 1.0 + pulse * 1.5;
	ALBEDO = col * fade;
}
