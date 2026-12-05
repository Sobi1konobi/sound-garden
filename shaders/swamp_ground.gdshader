shader_type spatial;
render_mode blend_mix, cull_back, diffuse_burley, specular_schlick_ggx;

// The Forgotten Swamp's ground: black peat and glossy mud, carpets of moss
// on the hummocks, rotting leaf litter, tangles of root, and a wet sheen
// that rises toward the waterline. COLOR.rgb = painted base colour,
// UV.x = trail weight (trampled mud), UV.y = toxic stain (the gasworks).
#include "res://shaders/noise.gdshaderinc"
#include "res://shaders/surface.gdshaderinc"

uniform float water_level = 0.0;
uniform vec3 mud_color : source_color = vec3(0.2, 0.15, 0.1);
uniform vec3 peat_color : source_color = vec3(0.09, 0.07, 0.05);
uniform vec3 moss_color : source_color = vec3(0.24, 0.34, 0.12);
uniform vec3 litter_color : source_color = vec3(0.36, 0.26, 0.14);
uniform vec3 toxic_color : source_color = vec3(0.45, 0.55, 0.12);
uniform vec3 rock_color : source_color = vec3(0.32, 0.31, 0.27);
uniform float restored = 0.0;
// the parts of the swamp brought back to light, one per solved puzzle:
// (x, z, radius, amount); and how far it has become the Mooncap Sanctuary
uniform vec4 bloom_zones[8];
uniform float sanctuary = 0.0;
global uniform float night;

varying vec3 world_pos;
varying vec3 world_normal;
varying vec2 extra;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	extra = UV;
}

void fragment() {
	vec2 xz = world_pos.xz;
	vec3 base = COLOR.rgb * COLOR.rgb;
	float macro = sg_fbm(xz * 0.05);
	float mid = sg_fbm(xz * 0.27 + 2.3);
	float fine = sg_noise(xz * 3.1);

	// ---- moss carpet on the higher ground, broken by peat and litter
	float moss = smoothstep(0.42, 0.62, mid + (world_pos.y - water_level) * 0.25) ;
	vec3 c = base * (0.75 + 0.45 * macro);
	vec3 mossc = moss_color * (0.7 + 0.55 * sg_noise(xz * 1.9)) * (0.85 + 0.3 * fine);
	mossc = mix(mossc, mossc * vec3(1.25, 1.2, 0.7), smoothstep(0.6, 0.85, sg_noise(xz * 0.6 + 9.0)) * 0.6);
	c = mix(c, mossc, moss * 0.7);
	float h = fine * 0.012 + moss * sg_noise(xz * 9.0) * 0.01;
	// cushions of moss: little domes, lit on their tops, darker in the cracks
	vec3 tv = voronoi(xz * 2.4 + 1.7, 0.95);
	float tuft = smoothstep(0.0, 0.32, tv.x);
	c = mix(c, c * mix(0.62, 1.18, tuft), moss * 0.8);
	h += moss * tuft * 0.025;
	// fine grit and grain everywhere up close
	float micro = sg_noise(xz * 13.0) * 0.6 + sg_noise(xz * 29.0) * 0.4;
	c *= 0.9 + 0.2 * micro;
	h += micro * 0.006;
	// fallen twigs and cypress needles
	float twig = smoothstep(0.02, 0.0, abs(sg_noise(xz * vec2(3.2, 0.7) + 11.0) - 0.5)) * smoothstep(0.55, 0.75, sg_noise(xz * 0.5 + 2.0));
	c = mix(c, vec3(0.3, 0.2, 0.12) * (0.8 + 0.4 * fine), twig * 0.7 * (1.0 - moss * 0.5));
	h += twig * 0.012;
	// rotting leaves
	vec3 v = voronoi(xz * 4.2, 0.9);
	float leaf = smoothstep(0.07, 0.12, v.x) * step(0.72, v.y) * (1.0 - moss * 0.7);
	c = mix(c, litter_color * (0.6 + 0.6 * fract(v.y * 9.0)), leaf * 0.65);
	h += leaf * 0.01;
	// root tangles snaking across
	float roots = smoothstep(0.03, 0.0, abs(sg_noise(xz * 0.9 + vec2(sg_noise(xz * 2.0) * 0.5)) - 0.5));
	roots *= smoothstep(0.35, 0.65, sg_noise(xz * 0.2 + 5.0));
	c = mix(c, vec3(0.2, 0.14, 0.09) * (0.8 + 0.3 * fine), roots * 0.8);
	h += roots * 0.04;
	float rough = 0.9;
	float spec = 0.25;

	// ---- trampled mud trails
	float tw = extra.x;
	if (tw > 0.01) {
		float ragged = (sg_noise(xz * 1.1) - 0.5) * 0.4;
		float mask = smoothstep(0.25, 0.6, tw + ragged);
		vec3 mud = mud_color * (0.7 + 0.4 * sg_noise(xz * 5.0));
		// puddles in the ruts
		float rut = smoothstep(0.55, 0.75, sg_noise(xz * 0.8 + 3.0)) * mask;
		c = mix(c, mud, mask * 0.85);
		c = mix(c, mud * 0.35, rut * 0.7);
		rough = mix(rough, 0.25, rut);
		spec = mix(spec, 0.6, rut);
		h = mix(h, sg_noise(xz * 6.0) * 0.015, mask);
	}

	// ---- the gasworks' sour, crusted ground
	float tox = extra.y * (1.0 - restored);
	if (tox > 0.01) {
		vec3 vt = voronoi(xz * 1.4, 0.8);
		float crust = smoothstep(0.02, 0.08, vt.x);
		vec3 tc = mix(toxic_color * 0.6, toxic_color * (0.9 + 0.3 * vt.y), crust);
		tc = mix(tc, vec3(0.62, 0.6, 0.3), smoothstep(0.7, 0.9, vt.y) * 0.4);
		c = mix(c, tc, tox * 0.8);
		h = mix(h, crust * 0.025, tox);
	}

	// ---- wet: the closer to the water the darker and glossier
	float wet = smoothstep(water_level + 0.9, water_level + 0.02, world_pos.y);
	c = mix(c, peat_color * (0.8 + 0.4 * fine), wet * 0.7);
	rough = mix(rough, 0.18, wet);
	spec = mix(spec, 0.65, wet);
	// standing puddles in the low mud by the water: dark, glassy
	float puddle = smoothstep(0.58, 0.68, sg_fbm(xz * 0.35 + 7.0)) * wet;
	c = mix(c, peat_color * 0.5, puddle * 0.6);
	rough = mix(rough, 0.04, puddle);
	spec = mix(spec, 0.8, puddle);
	h *= 1.0 - puddle;

	// ---- steep banks and the rim hills: stone and clay
	float steep = 1.0 - smoothstep(0.55, 0.8, world_normal.y);
	if (steep > 0.001) {
		float strata = sin(world_pos.y * 2.6 + sg_noise(xz * 0.3) * 5.0);
		vec2 sp = world_pos.xy * 0.6 + world_pos.zy * 0.6;
		vec3 stone = rock_color * (0.7 + 0.45 * sg_noise(sp)) * (0.85 + 0.15 * strata);
		stone = mix(stone, moss_color * 0.8, smoothstep(0.5, 0.75, sg_noise(xz * 0.4 + world_pos.y * 0.3)));
		c = mix(c, stone, steep);
		h = mix(h, strata * 0.04 + sg_noise(sp * 4.0) * 0.03, steep);
	}
	c = mix(c, c * vec3(1.05, 1.12, 0.95), restored * 0.4);

	// ---- light returning: fresher moss, and flecks of spore colour
	float bloom = sanctuary;
	for (int i = 0; i < 8; i++) {
		vec4 z = bloom_zones[i];
		if (z.z > 0.0) {
			float d = length(xz - z.xy) + (sg_noise(xz * 0.08 + float(i)) - 0.5) * z.z * 0.35;
			bloom = max(bloom, z.w * smoothstep(z.z, z.z * 0.4, d));
		}
	}
	if (bloom > 0.001) {
		vec3 lush = c * vec3(1.22, 1.3, 1.1) + vec3(0.015, 0.025, 0.0);
		c = mix(c, lush, bloom * 0.85 * (1.0 - wet * 0.5));
		float fleck = smoothstep(0.7, 0.8, sg_noise(xz * 1.7 + 4.0)) * (1.0 - steep) * (1.0 - wet) * (1.0 - smoothstep(0.2, 0.5, tw));
		vec3 spore = mix(vec3(0.95, 0.45, 0.8), vec3(0.3, 0.85, 0.85), sg_noise(xz * 0.19 + 3.0));
		spore = mix(spore, vec3(0.65, 0.5, 1.0), smoothstep(0.55, 0.8, sg_noise(xz * 0.11 + 8.0)));
		c = mix(c, spore * 0.6, fleck * bloom * (0.25 + 0.25 * sanctuary));
		// the Sanctuary's floor: soft lavender and teal between the moss
		vec3 pastel = mix(vec3(0.5, 0.42, 0.62), vec3(0.32, 0.55, 0.52), sg_fbm(xz * 0.04 + 1.0));
		c = mix(c, c * 0.7 + pastel * 0.35, sanctuary * 0.15 * (1.0 - steep * 0.6) * (1.0 - smoothstep(0.2, 0.5, tw)));
		// the Sanctuary's moss: vivid teal-green cushions, flushed pink here and there
		vec3 vivid = mix(vec3(0.16, 0.42, 0.26), vec3(0.12, 0.4, 0.38), sg_noise(xz * 0.13 + 2.0));
		vivid = mix(vivid, vec3(0.42, 0.2, 0.36), smoothstep(0.62, 0.8, sg_noise(xz * 0.09 + 6.0)) * 0.7);
		vivid *= 0.75 + 0.5 * tuft * (0.8 + 0.4 * macro);
		c = mix(c, vivid, sanctuary * moss * 0.75 * (1.0 - wet) * (1.0 - smoothstep(0.2, 0.5, tw)));
		EMISSION = spore * fleck * bloom * (0.02 + night * 0.08);
	}

	NORMAL = sg_bump(h * 2.0, NORMAL, VERTEX);
	ALBEDO = c;
	ROUGHNESS = rough;
	SPECULAR = spec;
}
