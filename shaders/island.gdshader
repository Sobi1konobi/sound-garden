shader_type spatial;
render_mode blend_mix, cull_back, diffuse_burley;

#include "res://shaders/noise.gdshaderinc"
#include "res://shaders/surface.gdshaderinc"

// COLOR.a on the top surface = plaza paving weight.
uniform vec3 paving_a : source_color = vec3(0.9, 0.88, 0.83);
uniform vec3 paving_b : source_color = vec3(0.78, 0.76, 0.72);
uniform vec3 inlay : source_color = vec3(0.95, 0.78, 0.4);

// Floating islands: grassy tops (vertex colour), layered sandstone sides,
// and darker, mossy rock hanging underneath.
uniform vec3 strata_a : source_color = vec3(0.78, 0.66, 0.5);
uniform vec3 strata_b : source_color = vec3(0.6, 0.52, 0.45);
uniform vec3 strata_c : source_color = vec3(0.86, 0.79, 0.66);
uniform vec3 under_color : source_color = vec3(0.36, 0.33, 0.36);
uniform vec3 moss_color : source_color = vec3(0.3, 0.46, 0.2);

varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float n = sg_fbm(world_pos.xz * 0.2 + world_pos.y * 0.1);
	float fine = sg_noise(world_pos.xz * 2.1 + world_pos.y * 1.3);
	vec3 top = pow(COLOR.rgb, vec3(2.0)) * 1.15 * (0.8 + 0.4 * n) * (0.92 + 0.16 * fine);
	vec4 gg = sg_grass_ground(world_pos.xz);
	top *= gg.rgb;
	float h = gg.a;
	float rough = 0.92;
	// marble plaza paving: big slabs with thin gold joints in places
	float paved = smoothstep(0.25, 0.6, COLOR.a + (sg_noise(world_pos.xz * 0.8) - 0.5) * 0.3) * smoothstep(0.6, 0.9, world_normal.y);
	if (paved > 0.001) {
		vec3 v = voronoi(world_pos.xz * 0.75, 0.45);
		float slab = smoothstep(0.012, 0.05, v.x);
		vec3 pc = mix(paving_b, paving_a, v.y) * (0.88 + 0.18 * sg_fbm(world_pos.xz * 1.7 + v.y * 4.0));
		float vein = smoothstep(0.06, 0.0, abs(sin(world_pos.x * 1.1 + world_pos.z * 0.7 + sg_fbm(world_pos.xz * 0.9) * 5.0)));
		pc = mix(pc, pc * 0.72, vein * 0.4);
		vec3 joint = mix(vec3(0.22, 0.24, 0.2), inlay, step(0.8, fract(v.y * 5.0)));
		pc = mix(joint, pc, slab);
		top = mix(top, pc, paved);
		h = mix(h, slab * 0.025, paved);
		rough = mix(rough, mix(0.5, 0.35, slab), paved);
	}
	float band = sin(world_pos.y * 1.6 + sg_noise(world_pos.xz * 0.25) * 4.0);
	float band2 = sin(world_pos.y * 4.3 + n * 3.0);
	vec3 strata = mix(strata_b, strata_a, smoothstep(-0.4, 0.4, band));
	strata = mix(strata, strata_c, smoothstep(0.6, 1.0, band2) * 0.6);
	strata *= 0.8 + 0.35 * sg_noise(world_pos.xy * 0.9 + world_pos.zy * 0.9);
	vec3 under = under_color * (0.7 + 0.5 * sg_fbm(world_pos.xz * 0.4 + world_pos.y * 0.25));
	float moss = smoothstep(0.55, 0.8, sg_noise(world_pos.xz * 0.5 + world_pos.y * 0.6)) * 0.7;
	under = mix(under, moss_color * 0.7, moss * smoothstep(0.0, -0.6, world_normal.y));
	float up = world_normal.y;
	vec3 c = mix(strata, top, smoothstep(0.45, 0.75, up));
	c = mix(under, c, smoothstep(-0.55, -0.05, up));
	float top_w = smoothstep(0.45, 0.75, up) * smoothstep(-0.55, -0.05, up);
	NORMAL = sg_bump(h * top_w * 1.3, NORMAL, VERTEX);
	ALBEDO = c;
	ROUGHNESS = mix(0.92, rough, top_w);
	SPECULAR = 0.22;
}
