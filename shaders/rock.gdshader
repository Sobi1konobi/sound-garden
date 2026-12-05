shader_type spatial;
render_mode blend_mix, cull_back, diffuse_burley;

// Stone for rocks, ruins and marble architecture.
//   masonry  > 0 : cut blocks with recessed mortar and chipped edges
//   marble   > 0 : veined, slightly polished stone
//   flutes   > 0 : vertical column flutes (object space, axis = Y)
//   rune_glow    : carved glowing rune lines
//   ruin_detail  : age: fine cracks, rain streaks, lichen, pitting and
//                  warm/cool weathering patches (for ruins and old carvings)
#include "res://shaders/noise.gdshaderinc"
#include "res://shaders/surface.gdshaderinc"

uniform vec3 stone_color : source_color = vec3(0.47, 0.48, 0.44);
uniform vec3 moss_color : source_color = vec3(0.27, 0.45, 0.17);
uniform float moss_amount = 0.55;
uniform float rune_glow = 0.0;
uniform vec3 rune_color : source_color = vec3(0.35, 0.85, 1.0);
uniform float masonry = 0.0;
uniform vec2 block_size = vec2(1.1, 0.5);
uniform float marble = 0.0;
uniform vec3 vein_color : source_color = vec3(0.5, 0.5, 0.52);
uniform float flutes = 0.0;
uniform float drum_height = 1.4;
uniform float bump_strength = 1.0;
uniform float cliff = 0.0;          // 1 = huge cliffs/spires: strata, streaks, ledges
uniform float ruin_detail = 0.0;
uniform vec3 lichen_color : source_color = vec3(0.78, 0.74, 0.46);

varying vec3 world_pos;
varying vec3 world_normal;
varying vec3 local_pos;
varying vec3 local_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	local_pos = VERTEX;
	local_normal = NORMAL;
}

// Block pattern on a 2D face: x = distance to the nearest joint (m), y = block hash.
vec2 blocks(vec2 uv, vec2 size) {
	float row = floor(uv.y / size.y);
	float shift = mod(row, 2.0) * 0.5 + sg_hash(vec2(row, 3.1)) * 0.3;
	float col = floor(uv.x / size.x + shift);
	vec2 f = vec2(fract(uv.x / size.x + shift) * size.x, fract(uv.y / size.y) * size.y);
	float d = min(min(f.x, size.x - f.x), min(f.y, size.y - f.y));
	return vec2(d, sg_hash(vec2(col, row)));
}

void fragment() {
	vec3 an = abs(world_normal);
	vec2 p = world_pos.xz * 0.5 + world_pos.y * 0.37;
	float n = sg_fbm(p * 1.3);
	float grain = sg_noise(world_pos.xy * 4.0 + world_pos.zy * 4.0);
	vec3 sc = stone_color;
	vec3 stone = sc * COLOR.rgb * (0.72 + 0.45 * n) * (0.92 + 0.16 * grain);
	float h = (grain - 0.5) * 0.01 + (n - 0.5) * 0.02;
	float rough = 0.9;
	float joint_ao = 1.0;

	// --- giant cliffs: rock layers, rain streaks, mossy ledges, broad tone
	float ledge_moss = 0.0;
	if (cliff > 0.0) {
		float warp = sg_fbm(world_pos.xz * 0.015) * 8.0 + sg_noise(vec2(world_pos.x + world_pos.z, world_pos.y) * 0.04) * 5.0;
		float layer = sin(world_pos.y * 0.45 + warp);
		float fine_mask = smoothstep(0.35, 0.7, sg_noise(vec2(world_pos.x - world_pos.z, world_pos.y * 0.3) * 0.06));
		float fine_layer = sin(world_pos.y * 1.7 + warp * 2.0 + sg_noise(world_pos.xz * 0.2 + world_pos.y * 0.1) * 6.0) * fine_mask;
		float streak = sg_noise(vec2((world_pos.x + world_pos.z) * 0.35, world_pos.y * 0.025));
		float macro = sg_fbm(world_pos.xz * 0.012 + world_pos.y * 0.008);
		vec3 tone = mix(vec3(0.82, 0.8, 0.74), vec3(1.08, 1.02, 0.92), macro);
		tone = mix(tone, tone * vec3(0.92, 0.9, 0.86), smoothstep(0.2, 0.9, layer) * 0.5);
		vec3 cl = stone * tone;
		cl *= 0.82 + 0.25 * fine_layer * 0.5 + 0.2 * streak;
		cl = mix(cl, cl * vec3(0.55, 0.55, 0.58), smoothstep(0.55, 0.85, streak) * 0.6);
		stone = mix(stone, cl, cliff);
		ledge_moss = smoothstep(0.6, 0.95, layer) * smoothstep(0.35, 0.65, sg_noise(world_pos.xz * 0.08 + world_pos.y * 0.05)) * cliff;
		h += (layer * 0.05 + fine_layer * 0.012 + streak * 0.05 + sg_noise(world_pos.xy * 0.5 + world_pos.zy * 0.5) * 0.03) * cliff;
	}

	// --- marble veins
	if (marble > 0.0) {
		vec3 q = world_pos * 0.9;
		float warp = sg_fbm(q.xz * 0.8 + q.y * 0.6) * 5.0 + sg_noise(q.xy * 1.7) * 2.0;
		float v = abs(sin(q.x * 1.3 + q.y * 0.9 + q.z * 0.7 + warp));
		float vein = smoothstep(0.08, 0.0, v) * 0.8 + smoothstep(0.3, 0.0, v) * 0.2;
		float cloud = sg_fbm(q.xz * 2.3 + q.y * 1.9);
		vec3 m = sc * (0.92 + 0.14 * cloud);
		m = mix(m, vein_color, vein * marble * 0.7);
		stone = mix(stone, m * COLOR.rgb, marble);
		rough = mix(rough, 0.42, marble);
	}

	// --- cut blocks
	if (masonry > 0.0) {
		vec2 uv;
		if (an.y > max(an.x, an.z)) {
			uv = world_pos.xz;
		} else if (an.x > an.z) {
			uv = vec2(world_pos.z, world_pos.y);
		} else {
			uv = vec2(world_pos.x, world_pos.y);
		}
		vec2 b = blocks(uv + vec2(0.0, 0.0), block_size);
		float chip = (sg_noise(uv * 9.0) - 0.5) * 0.03;
		float joint = smoothstep(0.012, 0.04 + chip, b.x);
		float bevel = smoothstep(0.0, 0.09, b.x);
		stone *= mix(1.0, 0.82 + 0.3 * b.y, masonry);
		stone = mix(stone, stone * 0.35, (1.0 - joint) * masonry);
		h += (bevel * 0.03 - (1.0 - joint) * 0.01) * masonry;
		joint_ao = mix(1.0, 0.75 + 0.25 * bevel, masonry);
	}

	// --- column flutes and drum joints
	if (flutes > 0.0) {
		float ang = atan(local_pos.z, local_pos.x);
		float g = abs(sin(ang * flutes * 0.5));
		float side = 1.0 - abs(local_normal.y);
		float groove = (1.0 - pow(g, 0.6)) * side;
		h -= groove * 0.035;
		stone *= 1.0 - groove * 0.25;
		float drum = abs(fract(local_pos.y / drum_height) - 0.5) * 2.0;
		float dj = smoothstep(0.985, 1.0, drum) * side;
		stone *= 1.0 - dj * 0.5;
		h -= dj * 0.01;
	}

	// --- age and weathering
	float crack_ao = 1.0;
	float lichen = 0.0;
	float crack_glow = 0.0;
	if (ruin_detail > 0.0) {
		vec2 fuv;
		if (an.y > max(an.x, an.z)) {
			fuv = world_pos.xz;
		} else if (an.x > an.z) {
			fuv = vec2(world_pos.z, world_pos.y);
		} else {
			fuv = vec2(world_pos.x, world_pos.y);
		}
		// broad weathering: some patches warmer and sun-bleached, some cool and damp
		float wpatch = sg_fbm(fuv * 0.22 + 7.3);
		vec3 warm = vec3(1.08, 1.02, 0.9);
		vec3 cool = vec3(0.84, 0.88, 0.9);
		stone *= mix(vec3(1.0), mix(cool, warm, smoothstep(0.3, 0.7, wpatch)), ruin_detail);
		// cracks: a few of the borders of a jittered cell pattern open up
		vec3 vc = voronoi(fuv * 1.15 + sg_noise(fuv * 2.0) * 0.6, 0.9);
		float crack_mask = smoothstep(0.45, 0.7, sg_noise(fuv * 0.6 + 3.7));
		float crack = (1.0 - smoothstep(0.0, 0.035, vc.x)) * crack_mask;
		// hairline cracks branching off them
		float hair = (1.0 - smoothstep(0.0, 0.03, abs(sg_noise(fuv * 3.1) - 0.5))) * smoothstep(0.55, 0.8, sg_noise(fuv * 0.9 + 11.0)) * 0.6;
		float all_cracks = clamp(crack + hair, 0.0, 1.0) * ruin_detail;
		stone = mix(stone, stone * 0.28, all_cracks);
		h -= all_cracks * 0.03;
		crack_ao = 1.0 - all_cracks * 0.5;
		crack_glow = all_cracks;
		// rain streaks run down the sides
		float side = 1.0 - an.y;
		float streak = sg_noise(vec2((world_pos.x + world_pos.z) * 2.6, world_pos.y * 0.18));
		streak = smoothstep(0.55, 0.85, streak) * side * ruin_detail;
		stone = mix(stone, stone * vec3(0.62, 0.64, 0.62), streak * 0.7);
		// pitting
		float pit = smoothstep(0.78, 0.86, sg_noise(fuv * 13.0)) * ruin_detail;
		stone *= 1.0 - pit * 0.35;
		h -= pit * 0.006;
		// lichen blotches
		float lb = sg_noise(fuv * 3.4 + 21.0) * 0.7 + sg_noise(fuv * 9.0) * 0.3;
		lichen = smoothstep(0.68, 0.74, lb) * smoothstep(0.35, 0.6, sg_noise(fuv * 0.5 + 40.0)) * ruin_detail;
		h += lichen * 0.004;
	}

	// --- moss settles on top surfaces and in joints
	float moss_mask = smoothstep(1.0 - moss_amount, 1.05 - moss_amount * 0.6, world_normal.y * 0.6 + n * 0.6);
	moss_mask = max(moss_mask, (1.0 - joint_ao) * moss_amount * 1.5 * smoothstep(0.4, 0.7, n));
	moss_mask = max(moss_mask, ledge_moss * moss_amount * 1.6);
	vec3 moss = moss_color * (0.75 + 0.5 * sg_noise(world_pos.xz * 1.5));
	vec3 lich = mix(lichen_color, vec3(0.86, 0.6, 0.36), step(0.5, sg_noise(world_pos.xz * 0.7 + world_pos.y * 0.3)) * 0.6);
	stone = mix(stone, lich * (0.8 + 0.3 * sg_noise(world_pos.xy * 20.0 + world_pos.zy * 20.0)), lichen * 0.85);
	vec3 c = mix(stone * joint_ao * crack_ao, moss, clamp(moss_mask, 0.0, 1.0));
	h += moss_mask * sg_noise(world_pos.xz * 12.0) * 0.01;

	NORMAL = sg_bump(h * bump_strength, NORMAL, VERTEX);
	ALBEDO = c;
	ROUGHNESS = mix(rough, 0.95, moss_mask);
	SPECULAR = mix(0.3, 0.5, marble * (1.0 - moss_mask));
	// Optional carved rune lines that glow.
	if (rune_glow > 0.001) {
		float lines = step(0.965, fract(local_pos.y * 2.5 + sin(local_pos.x * 3.0) * 0.15));
		lines += step(0.975, fract(local_pos.x * 1.7 + local_pos.z * 1.7));
		// weathered stone glows through its cracks instead of along carved lines
		float glow_mask = mix(clamp(lines, 0.0, 1.0), crack_glow * 1.8, step(0.001, ruin_detail));
		EMISSION = rune_color * glow_mask * rune_glow * (1.0 - moss_mask);
	}
}
