shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, fog_disabled;

// The sea's surface seen from far below: a bright, rippling skin of light,
// brightest straight overhead and fading into the blue toward the distance.
#include "res://shaders/noise.gdshaderinc"

uniform vec3 light_color : source_color = vec3(0.72, 0.97, 1.0);
uniform vec3 deep_color : source_color = vec3(0.08, 0.32, 0.5);
uniform float brightness = 0.6;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

global uniform float night;

void fragment() {
	vec2 p = world_pos.xz * 0.02;
	float a = sg_fbm(p * 3.0 + vec2(TIME * 0.03, TIME * 0.02));
	float b = sg_fbm(p * 7.0 - vec2(TIME * 0.05, -TIME * 0.04));
	float cells = smoothstep(0.35, 0.7, a * 0.6 + b * 0.5);
	float d = length(world_pos.xz - CAMERA_POSITION_WORLD.xz);
	float near = exp(-d * 0.006);
	vec3 col = mix(deep_color, light_color, cells * 0.7 + near * 0.35);
	ALBEDO = col * brightness * mix(vec3(1.0), vec3(0.12, 0.16, 0.28), night);
	ALPHA = clamp(0.35 + near * 0.4, 0.0, 1.0) * smoothstep(700.0, 200.0, d);
}
