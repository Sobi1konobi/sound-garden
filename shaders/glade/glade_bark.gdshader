// Songwood bark: vertical furrows and plates, moss on the upper sides and
// round the roots. Bends with the wind like its leaves (glade_tree_bend).
shader_type spatial;
render_mode diffuse_burley;

#include "res://shaders/glade/glade_common.gdshaderinc"

uniform vec3 bark_dark : source_color = vec3(0.13, 0.09, 0.07);
uniform vec3 bark_light : source_color = vec3(0.45, 0.35, 0.26);
uniform vec3 moss_color : source_color = vec3(0.30, 0.42, 0.10);
uniform float moss_amount : hint_range(0.0, 1.0) = 0.55;
uniform float bump_strength = 1.0;
uniform float tree_height = 9.0;
uniform float tree_bend = 0.25;

varying vec3 opos;
varying vec3 wnrm;
varying vec4 vcol;

void vertex() {
	opos = VERTEX;
	vcol = COLOR;
	VERTEX = glade_tree_bend(VERTEX, MODEL_MATRIX[3].xyz, tree_height, tree_bend, TIME);
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 p = opos;
	float fur = gl_fbm3(p * vec3(9.0, 1.4, 9.0));
	float plates = gl_noise3(p * vec3(3.0, 0.9, 3.0));
	float h = fur * 0.6 + plates * 0.4;
	vec3 c = mix(bark_dark, bark_light, smoothstep(0.3, 0.75, h));
	float low = 1.0 - smoothstep(0.0, 2.5, p.y);
	float mossy = smoothstep(0.35, 0.85, wnrm.y * 0.6 + low * 0.5 + gl_fbm3(p * 1.7) * 0.6 - 0.35) * moss_amount;
	c = mix(c, moss_color * (0.7 + 0.5 * gl_noise3(p * 12.0)), mossy);
	ALBEDO = c * mix(0.55, 1.0, vcol.r);
	AO = vcol.r;
	AO_LIGHT_AFFECT = 0.3;
	ROUGHNESS = mix(0.85, 0.95, mossy);
	float hb = h * 0.03 * (1.0 - mossy * 0.7);
	NORMAL = glade_bump(NORMAL, dFdx(VERTEX), dFdy(VERTEX), dFdx(hb), dFdy(hb), bump_strength);
}
