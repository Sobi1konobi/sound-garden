shader_type spatial;
render_mode blend_mix, cull_back, diffuse_burley, specular_schlick_ggx;

// An eyeball looking down -Z (object space): sclera, a striated iris with a
// dark limbal ring and a bright inner ring, a pupil, and a wet clear coat.
#include "res://shaders/noise.gdshaderinc"

uniform vec3 iris_color : source_color = vec3(0.3, 0.55, 0.4);
uniform float iris_radius = 0.7;
uniform float pupil_radius = 0.36;
uniform float glow = 0.12;

varying vec3 lp;

void vertex() {
	lp = VERTEX;
}

void fragment() {
	vec3 d = normalize(lp);
	float r = length(d.xy);
	vec3 sclera = vec3(0.96, 0.94, 0.92) * (0.92 + 0.08 * (1.0 - r));
	sclera = mix(sclera, vec3(0.95, 0.82, 0.8), smoothstep(0.7, 1.0, r) * 0.3);
	// shadow cast by the upper lid
	sclera *= mix(1.0, 0.75, smoothstep(0.25, 0.75, d.y));
	vec3 c = sclera;
	vec3 em = vec3(0.0);
	if (d.z < 0.0) {
		float ir = r / iris_radius;
		if (ir < 1.08) {
			float ang = atan(d.y, d.x);
			float stri = sg_noise(vec2(ang * 9.0, ir * 5.0)) * 0.6 + sg_noise(vec2(ang * 23.0, ir * 9.0)) * 0.4;
			vec3 ic = iris_color * (0.55 + 0.75 * stri);
			ic = mix(ic, mix(iris_color, vec3(1.0, 0.85, 0.5), 0.45) * 1.25, smoothstep(0.62, 0.4, ir) * 0.55);
			ic *= mix(1.0, 0.3, smoothstep(0.78, 1.0, ir));
			ic *= mix(1.0, 0.7, smoothstep(0.1, 0.7, d.y));
			float pupil = smoothstep(pupil_radius + 0.04, pupil_radius, ir);
			ic = mix(ic, vec3(0.012), pupil);
			float edge = smoothstep(1.08, 1.0, ir);
			c = mix(sclera, ic, edge);
			em = iris_color * glow * edge * (1.0 - pupil) * smoothstep(0.3, 0.8, ir);
		}
	}
	ALBEDO = c;
	EMISSION = em;
	ROUGHNESS = 0.18;
	SPECULAR = 0.6;
	CLEARCOAT = 1.0;
	CLEARCOAT_ROUGHNESS = 0.04;
}
