// The glade floor: patchy moss and grass greens, bare soil, a packed earth
// path (vertex colour B) with pebbles, and fallen blossom petals.
shader_type spatial;
render_mode diffuse_burley;

#include "res://shaders/glade/glade_common.gdshaderinc"

uniform vec3 moss_dark : source_color = vec3(0.17, 0.25, 0.08);
uniform vec3 moss_light : source_color = vec3(0.42, 0.52, 0.16);
uniform vec3 soil : source_color = vec3(0.26, 0.18, 0.11);
uniform vec3 path_color : source_color = vec3(0.58, 0.45, 0.31);
uniform vec3 petal_color : source_color = vec3(1.0, 0.80, 0.86);
uniform float bump_strength = 1.0;

varying vec3 wpos;
varying vec4 vcol;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vcol = COLOR;
}

void fragment() {
	vec2 p = wpos.xz;
	float n = sg_fbm(p * 0.18);
	float m = sg_noise(p * 1.3);
	float f = sg_noise(p * 6.0);
	vec3 c = mix(moss_dark, moss_light, smoothstep(0.3, 0.75, n * 0.8 + m * 0.3));
	float bare = smoothstep(0.55, 0.7, sg_fbm(p * 0.3 + 5.0) + f * 0.1);
	c = mix(c, soil, bare * 0.7);
	float path = smoothstep(0.1, 0.8, vcol.b + (f - 0.5) * 0.35);
	float pebble = smoothstep(0.75, 0.8, sg_noise(p * 9.0));
	vec3 pc = path_color * (0.8 + 0.3 * m);
	pc = mix(pc, pc * 1.35, pebble);
	c = mix(c, pc, path);
	float petals = smoothstep(0.86, 0.9, sg_noise(p * 14.0 + 3.0)) * (1.0 - path) * smoothstep(0.4, 0.6, n);
	c = mix(c, petal_color, petals * 0.7);
	ALBEDO = c * mix(0.6, 1.0, vcol.r);
	ROUGHNESS = mix(0.95, 0.8, path);
	float h = (m * 0.05 + f * 0.015) * (1.0 - path) + pebble * 0.01 * path;
	NORMAL = glade_bump(NORMAL, dFdx(VERTEX), dFdy(VERTEX), dFdx(h), dFdy(h), bump_strength);
}
