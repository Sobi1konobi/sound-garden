shader_type spatial;
render_mode blend_mix, cull_disabled, diffuse_burley, depth_prepass_alpha;

// Hanging Spanish moss: ragged grey-green strands that sway more toward
// their tips (COLOR.a = how far down the strand) and break up into wisps.
#include "res://shaders/noise.gdshaderinc"

uniform float sway = 0.18;
uniform vec3 tint : source_color = vec3(1.0, 1.0, 1.0);

varying float down;

void vertex() {
	down = COLOR.a;
	vec3 wp = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float ph = TIME * 0.9 + wp.x * 0.13 + wp.z * 0.11;
	float k = down * down;
	VERTEX.x += sin(ph) * sway * k + sin(ph * 2.7 + VERTEX.y * 3.0) * 0.03 * k;
	VERTEX.z += cos(ph * 0.8) * sway * 0.7 * k;
}

void fragment() {
	float strands = sg_noise(vec2(UV.x * 7.0, UV.y * 2.0)) * 0.6 + sg_noise(vec2(UV.x * 23.0, UV.y * 9.0)) * 0.4;
	float edge = 1.0 - abs(UV.x - 0.5) * 2.0;
	float a = smoothstep(0.32, 0.55, strands * 0.8 + edge * 0.45 - down * 0.25);
	ALBEDO = COLOR.rgb * tint * (0.75 + 0.35 * strands);
	ALPHA = a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ROUGHNESS = 0.95;
	BACKLIGHT = vec3(0.25, 0.28, 0.15);
}
