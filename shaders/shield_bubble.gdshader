shader_type spatial;
render_mode unshaded, blend_add, cull_back, depth_draw_never, shadows_disabled;

// The violin's fog shield: a soap-film bubble. Bright at the rim, nearly
// clear in the middle, with slow swirling bands of colour, ripples that run
// over it when it's struck, and a flicker as the bow tires.
#include "res://shaders/noise.gdshaderinc"

uniform vec3 tint : source_color = vec3(0.55, 1.0, 0.85);
uniform float strength = 1.0;
uniform float hit = 0.0;          // 1 right after something strikes it
uniform vec3 hit_dir = vec3(0.0, 0.0, 1.0);
uniform float low = 0.0;          // 1 when the bow is nearly spent

varying vec3 obj_n;

void vertex() {
	obj_n = normalize(VERTEX);
	float wob = sin(TIME * 3.0 + VERTEX.y * 6.0) * 0.015 + hit * 0.06 * sin(TIME * 30.0 + dot(obj_n, hit_dir) * 12.0);
	VERTEX += NORMAL * wob;
}

void fragment() {
	float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float rim = pow(1.0 - ndv, 2.6);
	vec2 q = vec2(atan(obj_n.z, obj_n.x) * 1.2, obj_n.y * 3.0);
	float swirl = sg_fbm(q * 1.6 + vec2(TIME * 0.12, -TIME * 0.08));
	vec3 film = 0.5 + 0.5 * cos(6.2831 * (swirl * 1.3 + vec3(0.0, 0.33, 0.67)));
	vec3 c = mix(tint, film, 0.35);
	float band = smoothstep(0.55, 0.75, sg_noise(q * 5.0 + TIME * 0.4));
	float ring = 0.0;
	if (hit > 0.0) {
		float d = acos(clamp(dot(obj_n, normalize(hit_dir)), -1.0, 1.0));
		ring = smoothstep(0.25, 0.0, abs(d - (1.0 - hit) * 2.5)) * hit;
	}
	float flicker = 1.0 - low * (0.5 + 0.5 * sin(TIME * 22.0));
	float a = (rim * 1.4 + band * 0.08 + 0.04 + ring * 1.5) * strength * flicker;
	ALBEDO = c * a * 1.6;
}
