shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_always, shadows_disabled;

#include "res://shaders/noise.gdshaderinc"

// A walkway of cloud: soft-edged, slowly churning, revealed outward from
// where the harp's sweep touched it.
uniform float opacity = 0.0;
uniform float reveal_d = 0.0;
uniform float spread = 0.0;

varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

global uniform float night;

void fragment() {
	float edge = smoothstep(0.0, 0.2, UV.x) * smoothstep(1.0, 0.8, UV.x);
	float n = sg_fbm(wp.xz * 0.45 + vec2(TIME * 0.05, -TIME * 0.03));
	float puff = sg_noise(wp.xz * 1.6 - vec2(TIME * 0.1, 0.0));
	float shown = 1.0 - smoothstep(spread - 2.0, spread, abs(UV.y - reveal_d));
	float a = opacity * shown * smoothstep(0.0, 0.25, edge + (puff - 0.5) * 0.25);
	ALBEDO = mix(vec3(0.78, 0.85, 0.97), vec3(1.0, 0.99, 0.96), clamp(n * 1.2 + puff * 0.3, 0.0, 1.0));
	ALBEDO *= mix(vec3(1.0), vec3(0.3, 0.42, 0.62), night);
	ALPHA = clamp(a * (0.82 + 0.18 * n), 0.0, 0.95);
}
