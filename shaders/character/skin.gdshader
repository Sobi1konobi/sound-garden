shader_type spatial;
render_mode blend_mix, cull_back, diffuse_burley, specular_schlick_ggx;

// Skin: subsurface scattering, faint pores and mottling, warm translucency.
#include "res://shaders/noise.gdshaderinc"
#include "res://shaders/surface.gdshaderinc"

uniform vec3 skin_color : source_color = vec3(0.9, 0.72, 0.6);
uniform float sss = 0.45;
uniform float pore_strength = 1.0;
uniform float shade = 1.0;

varying vec3 lp;

void vertex() {
	lp = VERTEX;
}

void fragment() {
	vec3 p = lp * 60.0;
	float pores = sg_noise(p.xy * 2.2 + p.z * 1.7) * 0.6 + sg_noise(p.zy * 4.1) * 0.4;
	float blot = sg_fbm(lp.xy * 22.0 + lp.z * 17.0);
	vec3 c = skin_color * shade * (0.95 + 0.08 * blot);
	// warm, slightly flushed patches and cooler hollows
	c = mix(c, c * vec3(1.06, 0.9, 0.88), smoothstep(0.55, 0.8, blot) * 0.35);
	c = mix(c, c * vec3(0.94, 0.96, 1.02), smoothstep(0.4, 0.2, blot) * 0.2);
	ALBEDO = c;
	ROUGHNESS = 0.48 + 0.12 * pores;
	SPECULAR = 0.36;
	SSS_STRENGTH = sss;
	RIM = 0.18;
	RIM_TINT = 0.6;
	BACKLIGHT = c * vec3(0.55, 0.18, 0.12) * 0.45;
	float fade = 1.0 - smoothstep(0.3, 1.0, max(fwidth(p.x), fwidth(p.y)));
	NORMAL = sg_bump((pores - 0.5) * 0.00025 * pore_strength * fade, NORMAL, VERTEX);
}
