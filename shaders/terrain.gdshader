shader_type spatial;
render_mode blend_mix, cull_back, diffuse_burley, specular_schlick_ggx;

// Verdant Forest ground.
// COLOR.rgb = painted base colour (sRGB). UV.x = path weight (1 on the
// centre line), UV.y = path kind (0 dirt trail, 1 cobbled road, 2 flagstones).
// Everything else (grass texture, cobbles, flagstones, pebbles, wet shore,
// cliffs) is generated here and bump-lit from the same height.
#include "res://shaders/noise.gdshaderinc"
#include "res://shaders/surface.gdshaderinc"

uniform float water_level = 0.0;
uniform vec3 cobble_a : source_color = vec3(0.8, 0.76, 0.68);
uniform vec3 cobble_b : source_color = vec3(0.66, 0.62, 0.56);
uniform vec3 flag_color : source_color = vec3(0.62, 0.6, 0.54);
uniform vec3 dirt_color : source_color = vec3(0.7, 0.58, 0.43);
uniform vec3 grout_color : source_color = vec3(0.24, 0.22, 0.17);
uniform vec3 cliff_color : source_color = vec3(0.46, 0.46, 0.42);
uniform vec3 moss_color : source_color = vec3(0.26, 0.42, 0.16);

varying vec3 world_pos;
varying vec3 world_normal;
varying vec2 path;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	path = UV;
}

void fragment() {
	vec2 xz = world_pos.xz;
	vec3 base = COLOR.rgb * COLOR.rgb;
	float macro = sg_fbm(xz * 0.07);
	float mid = sg_fbm(xz * 0.31 + 3.7);
	float fine = sg_noise(xz * 2.6);

	// ---- grassy ground: tufts, streaks, sun-warmed and shaded patches
	vec2 sx = vec2(xz.x * 0.8 + xz.y * 0.6, xz.y * 0.8 - xz.x * 0.6);
	float streak = sg_noise(sx * vec2(14.0, 3.5)) * 0.6 + sg_noise(sx.yx * vec2(17.0, 4.0)) * 0.4;
	float tuft = smoothstep(0.35, 0.8, sg_noise(xz * 5.5 + mid * 2.0));
	vec3 c = base * (0.72 + 0.5 * macro) * (0.86 + 0.28 * streak);
	c = mix(c, c * vec3(1.15, 1.08, 0.7), smoothstep(0.55, 0.8, mid) * 0.5);    // warm dry patches
	c = mix(c, c * vec3(0.7, 0.85, 0.8), smoothstep(0.45, 0.2, mid) * 0.45);    // cool damp hollows
	c *= 0.9 + 0.22 * tuft;
	float h = (streak - 0.5) * 0.012 + tuft * 0.012 + fine * 0.006;
	float rough = 0.92;
	float spec = 0.22;

	// ---- clover patches: little trefoil leaves, darker and glossier
	float clov_patch = smoothstep(0.58, 0.72, sg_fbm(xz * 0.18 + 21.0));
	if (clov_patch > 0.01) {
		vec3 cv = voronoi(xz * 11.0, 0.9);
		float leaf = smoothstep(0.02, 0.12, cv.x);
		vec3 lc = vec3(0.16, 0.36, 0.12) * (0.8 + 0.5 * cv.y) * mix(0.5, 1.0, leaf);
		lc = mix(lc, lc * vec3(1.5, 1.4, 1.1), smoothstep(0.18, 0.3, cv.x) * 0.5);
		c = mix(c, lc, clov_patch * 0.75);
		h += clov_patch * leaf * 0.01;
	}
	// ---- moss cushions in the damp hollows
	float moss_patch = smoothstep(0.38, 0.22, mid) * smoothstep(0.5, 0.7, sg_noise(xz * 0.9 + 4.0));
	if (moss_patch > 0.01) {
		vec3 mv = voronoi(xz * 4.0 + 7.0, 0.95);
		float dome = smoothstep(0.0, 0.3, mv.x);
		vec3 mc = moss_color * (0.7 + 0.6 * dome) * (0.85 + 0.3 * sg_noise(xz * 22.0));
		c = mix(c, mc, moss_patch * 0.8);
		h += moss_patch * dome * 0.02;
	}
	// ---- fallen leaves and petals drifted into little piles
	float litter = smoothstep(0.66, 0.8, sg_fbm(xz * 0.35 + 9.0));
	if (litter > 0.01) {
		vec3 lv = voronoi(xz * 7.5 + 3.0, 1.0);
		float lf = smoothstep(0.05, 0.11, lv.x) * step(0.45, lv.y);
		vec3 tint = mix(vec3(0.62, 0.36, 0.14), vec3(0.75, 0.6, 0.22), fract(lv.y * 5.0));
		tint = mix(tint, vec3(0.86, 0.62, 0.7), step(0.9, fract(lv.y * 11.0)));
		c = mix(c, tint * (0.7 + 0.3 * fine), lf * litter * 0.85);
		h += lf * litter * 0.006;
	}
	// ---- fine grain up close
	float grain = sg_noise(xz * 24.0) * 0.6 + sg_noise(xz * 51.0) * 0.4;
	c *= 0.93 + 0.14 * grain;
	h += grain * 0.004;

	// ---- bare earth peeking through
	float bare = smoothstep(0.7, 0.85, sg_fbm(xz * 0.22 + 11.0)) * 0.6;
	vec3 dirt = dirt_color * (0.75 + 0.45 * sg_noise(xz * 3.1));
	c = mix(c, dirt, bare * (0.6 + 0.4 * fine));

	// ---- paths
	float pw = path.x;
	if (pw > 0.01) {
		float kind = path.y;
		float ragged = (sg_noise(xz * 0.9) - 0.5) * 0.35 + (fine - 0.5) * 0.15;
		float mask = smoothstep(0.3, 0.62, pw + ragged);
		// worn dirt bed under every path
		vec3 bed = dirt * (0.85 + 0.25 * sg_noise(xz * 7.0));
		float ph = (sg_noise(xz * 9.0) - 0.5) * 0.01;
		vec3 pc = bed;
		float pr = 0.95;
		if (kind > 1.5) {
			// big rectangular-ish flagstones of the old ruins
			vec2 q = vec2(xz.x * 0.62, xz.y * 0.85);
			vec3 v = voronoi(q, 0.55);
			float present = step(v.y, mask * 1.25 - 0.05);
			float stone = smoothstep(0.015, 0.06, v.x) * present;
			vec3 sc = flag_color * (0.78 + 0.35 * v.y) * (0.85 + 0.3 * sg_noise(xz * 4.0));
			sc = mix(sc, moss_color, smoothstep(0.55, 0.8, sg_noise(xz * 1.3 + v.y * 5.0)) * 0.45);
			float crack = smoothstep(0.035, 0.0, abs(sg_noise(xz * 3.0 + v.y * 9.0) - 0.5)) * 0.5;
			sc *= 1.0 - crack;
			vec3 gap = mix(grout_color, base * 0.6, 0.6);
			pc = mix(gap, sc, stone);
			ph = stone * (0.03 + 0.012 * v.y) - crack * 0.006;
			pr = mix(0.95, 0.8, stone);
		} else if (kind > 0.5) {
			// rounded cobbles with soil and moss between them
			vec2 q = xz * 2.6 + vec2(sg_noise(xz * 0.7), sg_noise(xz * 0.7 + 5.0)) * 0.8;
			vec3 v = voronoi(q, 0.95);
			float present = step(v.y * 0.85, mask * 1.2);
			float dome = sqrt(smoothstep(0.0, 0.22, v.x));
			float stone = smoothstep(0.025, 0.075, v.x) * present;
			vec3 sc = mix(cobble_b, cobble_a, v.y);
			sc = mix(sc, sc * vec3(1.05, 0.95, 0.85), step(0.6, fract(v.y * 13.0)));
			sc = sc * (0.8 + 0.35 * sg_noise(xz * 11.0 + v.y * 7.0));
			sc *= mix(0.55, 1.1, dome);
			vec3 gap = mix(grout_color, moss_color * 0.8, smoothstep(0.4, 0.7, sg_noise(xz * 2.0)));
			pc = mix(gap, sc, stone);
			ph = stone * dome * 0.08;
			pr = mix(0.95, 0.72, stone);
		} else {
			// packed dirt trail with scattered pebbles and a worn middle
			vec3 v = voronoi(xz * 6.5, 0.9);
			float peb = smoothstep(0.08, 0.16, v.x) * step(0.84, v.y) * smoothstep(0.4, 0.8, pw);
			vec3 pebc = mix(cobble_b, cobble_a, fract(v.y * 7.0));
			pebc = pebc * 0.8;
			float worn = smoothstep(0.6, 1.0, pw);
			pc = bed * mix(1.0, 0.82, worn);
			pc = mix(pc, pebc, peb);
			ph += peb * 0.015;
		}
		c = mix(c, pc, mask);
		h = mix(h, ph, mask);
		rough = mix(rough, pr, mask);
	}

	// ---- shoreline: dark wet sand, then mud under the water
	float wet = smoothstep(water_level + 0.7, water_level + 0.05, world_pos.y);
	vec3 sand = vec3(0.42, 0.37, 0.27) * (0.8 + 0.3 * fine);
	c = mix(c, sand * mix(1.0, 0.55, wet), smoothstep(water_level + 1.0, water_level + 0.5, world_pos.y) * 0.8);
	rough = mix(rough, 0.35, wet * 0.8);
	spec = mix(spec, 0.5, wet);

	// ---- cliffs: layered stone with moss on the ledges
	float steep = 1.0 - smoothstep(0.55, 0.8, world_normal.y);
	if (steep > 0.001) {
		float strata = sin(world_pos.y * 2.2 + sg_noise(xz * 0.3) * 5.0);
		vec2 sp = world_pos.xy * 0.6 + world_pos.zy * 0.6;
		vec3 stone = cliff_color * (0.7 + 0.45 * sg_noise(sp)) * (0.85 + 0.15 * strata);
		float ledge = smoothstep(0.5, 0.9, strata);
		float mossy = smoothstep(0.45, 0.72, sg_noise(xz * 0.4 + world_pos.y * 0.3) + ledge * 0.25);
		vec3 cliff = mix(stone, moss_color, mossy);
		c = mix(c, cliff, steep);
		h = mix(h, strata * 0.05 + sg_noise(sp * 4.0) * 0.03, steep);
	}

	// ---- bump from the height field (screen-space derivative method)
	NORMAL = sg_bump(h * 1.8, NORMAL, VERTEX);

	ALBEDO = c;
	ROUGHNESS = rough;
	SPECULAR = spec;
}
