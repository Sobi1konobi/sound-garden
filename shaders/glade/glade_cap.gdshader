// Bellcap mushrooms: bell-shaped caps, pale speckles on top, translucent
// edges, and glowing gills underneath (vertex colour A) in a note colour.
shader_type spatial;
render_mode diffuse_burley;

#include "res://shaders/glade/glade_common.gdshaderinc"

uniform vec3 cap_top : source_color = vec3(0.42, 0.26, 0.55);
uniform vec3 cap_rim : source_color = vec3(0.86, 0.70, 0.88);
uniform vec3 glow_color : source_color = vec3(0.48, 0.55, 1.0);
uniform float energy = 2.5;
uniform float pulse_speed = 0.6;

varying vec4 vcol;
varying vec3 opos;
varying vec3 origin;
varying vec3 wnrm;

void vertex() {
	vcol = COLOR;
	opos = VERTEX;
	origin = MODEL_MATRIX[3].xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float under = vcol.a;
	float up = clamp(wnrm.y, 0.0, 1.0);
	vec3 c = mix(cap_rim, cap_top, smoothstep(0.2, 0.9, up));
	float spots = smoothstep(0.72, 0.76, gl_noise3(opos * 14.0)) * up;
	c = mix(c, vec3(0.95, 0.92, 0.85), spots * 0.8);
	c = mix(c, glow_color * 0.6 + 0.2, step(0.9, under));
	ALBEDO = c;
	AO = vcol.r;
	ROUGHNESS = 0.55;
	BACKLIGHT = c * 0.6;
	float breathe = 0.7 + 0.3 * sin(TIME * pulse_speed + origin.x + origin.z);
	float gills = 0.6 + 0.4 * gl_noise3(opos * vec3(40.0, 4.0, 40.0));
	EMISSION = glow_color * energy * breathe * under * gills;
}
