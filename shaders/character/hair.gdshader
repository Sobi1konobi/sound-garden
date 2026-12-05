shader_type spatial;
render_mode blend_mix, cull_disabled, diffuse_burley, specular_schlick_ggx;

// Hair. flow_mode 0: strands run along UV.y (strand clumps).
// flow_mode 1: strands radiate from the crown (object-space caps and curls).
#include "res://shaders/noise.gdshaderinc"

uniform vec3 hair_color : source_color = vec3(0.3, 0.2, 0.12);
uniform float flow_mode = 0.0;
uniform float strand_density = 70.0;
uniform float shine = 0.6;

varying vec3 lp;

void vertex() {
	lp = VERTEX;
}

void fragment() {
	float across;
	float along;
	if (flow_mode < 0.5) {
		across = UV.x * strand_density * 0.35;
		along = UV.y;
	} else {
		vec3 d = normalize(lp + vec3(0.0, -0.02, 0.0));
		across = atan(d.x, d.z) * strand_density * 0.16 + sg_noise(d.xz * 6.0) * 2.0;
		along = acos(clamp(d.y, -1.0, 1.0));
	}
	float s1 = sg_noise(vec2(across, along * 2.0));
	float s2 = sg_noise(vec2(across * 2.7 + 3.0, along * 3.5));
	float strands = s1 * 0.6 + s2 * 0.4;
	float fade = 1.0 - smoothstep(0.3, 1.2, fwidth(across));
	strands = mix(0.55, strands, fade);
	vec3 c = hair_color * (0.6 + 0.65 * strands);
	// darker roots, sun-lightened tips on long strands
	if (flow_mode < 0.5) {
		c *= mix(0.78, 1.12, smoothstep(0.0, 1.0, along));
	}
	// soft shadow where the hair meets the head
	if (flow_mode < 0.5) {
		c *= mix(0.62, 1.0, smoothstep(0.0, 0.22, along));
	}
	ALBEDO = c;
	ROUGHNESS = mix(0.55, 0.26, shine) + (1.0 - strands) * 0.12;
	SPECULAR = 0.55;
	// a sheen that runs along the strands, like real hair
	ANISOTROPY = 0.75;
	ANISOTROPY_FLOW = flow_mode < 0.5 ? vec2(0.0, 1.0) : normalize(vec2(lp.x, lp.z) + vec2(0.0001));
	RIM = 0.3;
	RIM_TINT = 0.7;
	BACKLIGHT = c * 0.35;
}
