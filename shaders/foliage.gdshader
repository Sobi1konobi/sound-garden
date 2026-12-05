shader_type spatial;
render_mode blend_mix, cull_back, diffuse_burley;

#include "res://shaders/noise.gdshaderinc"

uniform float wind_strength = 0.07;
uniform float brightness = 1.0;
global uniform float night;

varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float sway = sin(TIME * 1.2 + world_pos.x * 0.13 + world_pos.z * 0.09);
	float flutter = sin(TIME * 3.7 + world_pos.y * 1.7 + world_pos.x) * 0.25;
	VERTEX.x += (sway + flutter) * wind_strength * max(VERTEX.y + 0.6, 0.0);
	VERTEX.z += (sway * 0.6 - flutter) * wind_strength * 0.6 * max(VERTEX.y + 0.6, 0.0);
}

void fragment() {
	float n = sg_fbm(world_pos.xz * 0.35 + world_pos.y * 0.4);
	float clumps = sg_noise(world_pos.xz * 1.6 + world_pos.y * 1.9);
	vec3 c = COLOR.rgb * (0.65 + 0.55 * n);
	c *= 0.78 + 0.35 * clumps;
	// Sunlit tops are warmer and lighter, undersides darker.
	float up = world_normal.y * 0.5 + 0.5;
	c = mix(c * 0.55, c * 1.25 + vec3(0.05, 0.05, 0.0), up);
	c = mix(c, c * vec3(0.5, 0.85, 0.95), night * 0.55);
	EMISSION = vec3(0.008, 0.045, 0.04) * night;
	ALBEDO = c * brightness;
	ROUGHNESS = 0.8;
	SPECULAR = 0.2;
	BACKLIGHT = c * 0.55;
}
