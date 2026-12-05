shader_type spatial;
render_mode blend_mix, cull_back, unshaded, depth_draw_never, shadows_disabled;

// Soft, sun-lit cumulus puffs: bright warm tops, cool undersides, a silver
// rim where the sun shines through, and noise-dissolved fluffy edges.
#include "res://shaders/noise.gdshaderinc"

uniform vec3 lit_color : source_color = vec3(1.0, 0.98, 0.94);
uniform vec3 shade_color : source_color = vec3(0.8, 0.85, 0.94);
uniform vec3 sun_dir = vec3(-0.5, 0.55, -0.65);
uniform float opacity = 0.85;
uniform float near_fade = 45.0;

varying vec3 world_normal;
varying vec3 world_pos;

void vertex() {
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// a slow billow
	VERTEX += NORMAL * sin(TIME * 0.3 + world_pos.x * 0.05 + world_pos.z * 0.04) * 0.04;
}

global uniform float night;

void fragment() {
	vec3 L = normalize(sun_dir);
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float up = clamp(world_normal.y * 0.5 + 0.5, 0.0, 1.0);
	float sun = clamp(dot(world_normal, L) * 0.5 + 0.5, 0.0, 1.0);
	vec3 c = mix(shade_color, lit_color, smoothstep(0.15, 0.85, up * 0.6 + sun * 0.6));
	c = mix(c, c * vec3(1.06, 1.0, 0.92), sun * 0.4);
	// silver lining on edges facing the sun
	float rim = pow(1.0 - facing, 3.0) * sun;
	c += vec3(1.0, 0.95, 0.85) * rim * 0.35;
	// fluffy, dissolving edges
	float n = sg_fbm(world_pos.xz * 0.08 + world_pos.y * 0.11 + TIME * 0.02);
	float edge = smoothstep(0.0, 0.55, facing) * smoothstep(0.15, 0.6, n + facing * 0.6);
	ALBEDO = c * mix(vec3(1.0), vec3(0.1, 0.12, 0.2), night);
	// melt away when the camera flies close (or through)
	float near = near_fade > 0.0 ? smoothstep(near_fade * 0.15, near_fade, length(VERTEX)) : 1.0;
	ALPHA = edge * opacity * near;
}
