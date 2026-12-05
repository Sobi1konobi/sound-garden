shader_type spatial;
render_mode blend_mix, cull_back, diffuse_burley;

// Leather: pebbled grain, creases, lighter scuffed wear and a soft gloss.
#include "res://shaders/noise.gdshaderinc"
#include "res://shaders/surface.gdshaderinc"

uniform vec3 leather_color : source_color = vec3(0.4, 0.26, 0.16);
uniform float wear = 0.5;
uniform float gloss = 0.5;

varying vec3 lp;

void vertex() {
	lp = VERTEX;
}

void fragment() {
	vec3 p = lp * 120.0;
	vec3 v = voronoi(p.xy + p.z * 0.7, 0.9);
	float grain = smoothstep(0.0, 0.25, v.x);
	float crease = smoothstep(0.03, 0.0, abs(sg_noise(lp.xy * 30.0 + lp.z * 20.0) - 0.5));
	float worn = smoothstep(0.55, 0.8, sg_fbm(lp.xz * 18.0 + lp.y * 14.0)) * wear;
	vec3 c = leather_color * (0.85 + 0.2 * grain);
	c = mix(c, c * 1.5 + vec3(0.05, 0.03, 0.0), worn);
	c *= 1.0 - crease * 0.35;
	float fade = 1.0 - smoothstep(0.3, 1.0, max(fwidth(p.x), fwidth(p.y)));
	ALBEDO = c;
	ROUGHNESS = mix(0.75, 0.38, gloss) + worn * 0.2;
	SPECULAR = 0.4;
	NORMAL = sg_bump((grain * 0.0004 - crease * 0.0006) * fade, NORMAL, VERTEX);
}
