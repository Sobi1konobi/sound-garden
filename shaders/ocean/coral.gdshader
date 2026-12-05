shader_type spatial;
render_mode blend_mix, cull_disabled, diffuse_burley;

// Glowing coral. Vertex colour = base (white at the root, the tint carried
// by the instance colour); vertex alpha = how strongly that part glows
// (0 at the root, 1 at the tips). Tips breathe slowly, each colony out of
// step with its neighbours.
#include "res://shaders/noise.gdshaderinc"

uniform float glow = 1.15;
uniform float base_dark = 0.32;
uniform float restored = 0.0;
uniform bool instance_tint = true;   // scattered (multimesh) coral carries its tint per instance

varying vec3 world_pos;
varying vec4 vcol;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// the colony's tint comes in the multimesh custom data (white when absent)
	vec3 inst = vec3(1.0);
	if (instance_tint) {
		inst = clamp(INSTANCE_CUSTOM.rgb, vec3(0.0), vec3(1.0));
		if (dot(inst, inst) < 0.0001) {
			inst = vec3(1.0);
		}
	}
	if (any(isnan(NORMAL)) || dot(NORMAL, NORMAL) < 1e-6) {
		NORMAL = vec3(0.0, 1.0, 0.0);
	}
	vcol = vec4(COLOR.rgb * inst, COLOR.a);
	// a slight sway in the current
	float ph = MODEL_MATRIX[3].x * 0.21 + MODEL_MATRIX[3].z * 0.17;
	VERTEX.x += sin(TIME * 0.8 + ph) * 0.04 * VERTEX.y;
}

void fragment() {
	float g = clamp(vcol.a, 0.0, 1.0);
	vec3 tint = vcol.rgb;
	float grain = sg_noise(world_pos.xz * 9.0 + world_pos.y * 4.0);
	vec3 base = mix(tint * base_dark, tint, g) * (0.85 + grain * 0.25);
	ALBEDO = base;
	ROUGHNESS = 0.55;
	float ph = world_pos.x * 0.13 + world_pos.z * 0.11;
	float breathe = 0.7 + 0.3 * sin(TIME * 1.1 + ph);
	EMISSION = tint * pow(g, 1.6) * glow * breathe * (1.0 + restored * 0.5);
}
