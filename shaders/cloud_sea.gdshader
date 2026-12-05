shader_type spatial;
render_mode unshaded, cull_disabled;

#include "res://shaders/noise.gdshaderinc"

// The endless sea of clouds beneath the Floating Highlands.
uniform vec3 top_color : source_color = vec3(1.0, 0.98, 0.95);
uniform vec3 shadow_color : source_color = vec3(0.6, 0.68, 0.84);
uniform vec3 warm_color : source_color = vec3(1.0, 0.86, 0.72);
uniform float warmth = 0.25;
uniform float swell = 16.0;

varying vec3 wp;
varying float hgt;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float h = sg_fbm(wp.xz * 0.008 + vec2(TIME * 0.003, TIME * 0.002));
	h += sg_fbm(wp.xz * 0.03 - vec2(TIME * 0.006, 0.0)) * 0.35;
	hgt = h;
	VERTEX.y += (h - 0.5) * swell;
	wp.y += (h - 0.5) * swell;
}

global uniform float night;

void fragment() {
	float billow = sg_fbm(wp.xz * 0.06 + vec2(TIME * 0.01, -TIME * 0.008));
	float puff = sg_fbm(wp.xz * 0.18 - vec2(TIME * 0.02, 0.0));
	float lit = clamp(hgt * 1.15 + billow * 0.45 + puff * 0.2 - 0.25, 0.0, 1.0);
	vec3 c = mix(shadow_color, top_color, smoothstep(0.15, 0.85, lit));
	c = mix(c, warm_color, warmth * smoothstep(0.5, 1.0, lit));
	ALBEDO = c * mix(vec3(1.0), vec3(0.1, 0.12, 0.2), night);
}
