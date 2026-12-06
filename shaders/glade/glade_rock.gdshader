// Soft, rounded stones: warm grey in the light, cool in the hollows, banded
// strata, lichen speckles and moss on the tops.
shader_type spatial;
render_mode diffuse_burley;

#include "res://shaders/glade/glade_common.gdshaderinc"

uniform vec3 stone : source_color = vec3(0.58, 0.55, 0.50);
uniform vec3 stone_cool : source_color = vec3(0.30, 0.34, 0.38);
uniform vec3 moss_color : source_color = vec3(0.32, 0.45, 0.10);
uniform vec3 lichen : source_color = vec3(0.74, 0.68, 0.42);
uniform float moss_amount : hint_range(0.0, 1.0) = 0.65;
uniform float bump_strength = 1.0;

varying vec3 opos;
varying vec3 wnrm;
varying vec4 vcol;

void vertex() {
	opos = VERTEX;
	vcol = COLOR;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 p = opos;
	float big = gl_fbm3(p * 1.3);
	float fine = gl_noise3(p * 9.0);
	float strata = sin(p.y * 7.0 + big * 6.0) * 0.5 + 0.5;
	vec3 c = mix(stone_cool, stone, smoothstep(0.25, 0.75, big * 0.8 + strata * 0.25 + vcol.r * 0.3 - 0.1));
	c *= 0.85 + 0.3 * vcol.b;
	float lich = smoothstep(0.62, 0.7, gl_noise3(p * 5.0 + 7.0)) * smoothstep(-0.2, 0.4, wnrm.y);
	c = mix(c, lichen, lich * 0.6);
	float mossy = smoothstep(0.45, 0.75, wnrm.y + gl_fbm3(p * 2.2) * 0.5 - 0.2) * moss_amount;
	c = mix(c, moss_color * (0.75 + 0.5 * fine), mossy);
	ALBEDO = c;
	AO = vcol.r;
	AO_LIGHT_AFFECT = 0.4;
	ROUGHNESS = mix(0.78, 0.95, mossy);
	float h = (big * 0.06 + fine * 0.008 + strata * 0.01) * (1.0 - mossy * 0.5);
	NORMAL = glade_bump(NORMAL, dFdx(VERTEX), dFdy(VERTEX), dFdx(h), dFdy(h), bump_strength);
}
