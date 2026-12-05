shader_type spatial;
render_mode blend_mix, cull_back, diffuse_burley, specular_schlick_ggx, depth_draw_always;

// Swamp water: dark, tea-stained and still.
//  - slow, oily ripples; rings spreading from rising bubbles here and there
//  - murk that swallows the bed within a hand's depth
//  - drifting mats of duckweed and algae, thickest along the banks, which
//    break up the reflections and sit matte on the surface
//  - screen-space reflections of the cypress and the boardwalks
//  - `clarity` (0..1) clears it when the swamp is restored
#include "res://shaders/noise.gdshaderinc"
#include "res://shaders/surface.gdshaderinc"

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;

uniform vec3 deep_color : source_color = vec3(0.035, 0.045, 0.02);
uniform vec3 clear_deep : source_color = vec3(0.02, 0.08, 0.07);
uniform vec3 absorption = vec3(2.2, 1.6, 1.25);
uniform vec3 clear_absorption = vec3(0.7, 0.28, 0.22);
uniform vec3 weed_a : source_color = vec3(0.22, 0.34, 0.08);
uniform vec3 weed_b : source_color = vec3(0.4, 0.48, 0.12);
uniform float weed_amount = 1.0;
uniform float clarity = 0.0;
uniform vec2 drift = vec2(0.05, 0.02);
uniform float bubble_rings = 1.0;
uniform float reflection = 1.0;
uniform vec3 sky_top : source_color = vec3(0.34, 0.36, 0.3);
uniform vec3 sky_horizon : source_color = vec3(0.78, 0.66, 0.42);
uniform vec3 scum_color : source_color = vec3(0.52, 0.5, 0.34);

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec3 noised(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	vec2 du = 6.0 * f * (1.0 - f);
	float a = sg_hash(i);
	float b = sg_hash(i + vec2(1.0, 0.0));
	float c = sg_hash(i + vec2(0.0, 1.0));
	float d = sg_hash(i + vec2(1.0, 1.0));
	float k1 = b - a;
	float k2 = c - a;
	float k4 = a - b - c + d;
	return vec3(a + k1 * u.x + k2 * u.y + k4 * u.x * u.y, du * vec2(k1 + k4 * u.y, k2 + k4 * u.x));
}

vec2 layer_grad(vec2 p, float s, float amp, float ang, vec2 dr) {
	mat2 r = mat2(vec2(cos(ang), sin(ang)), vec2(-sin(ang), cos(ang)));
	vec3 n = noised(r * p * s + dr);
	return transpose(r) * n.yz * s * amp;
}

// rings spreading from bubbles that pop at random spots and times
vec2 bubble_grad(vec2 p, float t) {
	vec2 g = vec2(0.0);
	float cell = 3.2;
	vec2 base = floor(p / cell);
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 id = base + vec2(float(x), float(y));
			float h = sg_hash(id * 1.37 + 0.71);
			if (h < 0.55) {
				continue;
			}
			vec2 ctr = (id + vec2(sg_hash(id + 3.1), sg_hash(id + 7.7))) * cell;
			float period = 3.0 + h * 5.0;
			float age = fract(t / period + h * 13.0) * period;
			float rad = age * 0.55;
			vec2 d = p - ctr;
			float dist = length(d);
			float band = rad - dist;
			float ring = exp(-band * band * 40.0) * exp(-age * 1.1);
			g += normalize(d + 0.0001) * ring * 0.35 * sin(band * 30.0);
		}
	}
	return g;
}

vec3 view_from_depth(vec2 uv, float d, mat4 inv_proj) {
	vec4 v = inv_proj * vec4(uv * 2.0 - 1.0, d, 1.0);
	return v.xyz / v.w;
}

void fragment() {
	float t = TIME;
	vec2 p = world_pos.xz;

	// ---- duckweed and algae mats: drift slowly, gather at the banks
	vec2 wp = p * 0.11 - drift * t * 0.2;
	float mats = sg_fbm(wp) * 0.75 + sg_fbm(wp * 2.7 + 4.0) * 0.35;
	// ---- what lies beneath (also tells us how near the bank we are)
	float d0 = texture(depth_tex, SCREEN_UV).r;
	vec3 floor0 = view_from_depth(SCREEN_UV, d0, INV_PROJECTION_MATRIX);
	float thick0 = max(VERTEX.z - floor0.z, 0.0);
	float vdepth0 = max(world_pos.y - (INV_VIEW_MATRIX * vec4(floor0, 1.0)).y, 0.0);
	float bank = smoothstep(0.9, 0.05, vdepth0);
	float weed = smoothstep(0.62, 0.78, mats + bank * 0.35) * weed_amount * (1.0 - clarity * 0.85);
	// duckweed: little round fronds packed into the mats, dark water between
	vec3 fv = voronoi(p * 5.5 + drift * t * 0.4, 0.85);
	float frond = smoothstep(0.03, 0.09, fv.x);
	float speck = frond * weed;
	weed *= mix(0.55, 1.0, frond);
	// scum and froth lapping at the banks
	float scum = smoothstep(0.16, 0.02, vdepth0) * smoothstep(0.35, 0.65, sg_noise(p * 2.3 + t * 0.05)) * (1.0 - clarity * 0.7);

	// ---- ripples: slow and oily; mats damp them
	vec2 g = vec2(0.0);
	g += layer_grad(p, 0.22, 0.16, 0.4, vec2(t * 0.03, t * 0.012));
	g += layer_grad(p, 0.8, 0.05, 2.1, vec2(-t * 0.06, t * 0.05));
	g += layer_grad(p, 2.6, 0.012, 4.4, vec2(t * 0.1, -t * 0.08));
	// cat's-paw gusts: patches of fine ripples that wander across the water
	float gust = smoothstep(0.45, 0.75, sg_fbm(p * 0.045 + vec2(t * 0.03, -t * 0.02)));
	float near = 1.0 - smoothstep(25.0, 70.0, length(VERTEX));
	g += layer_grad(p, 6.5, 0.006 + gust * 0.01, 1.3, vec2(t * 0.35, t * 0.22)) * near;
	g += layer_grad(p, 14.0, 0.002 + gust * 0.004, 5.2, vec2(-t * 0.6, t * 0.45)) * near;
	g += bubble_grad(p, t) * bubble_rings;
	g *= (1.0 - weed * 0.85);
	vec3 n_ws = normalize(vec3(-g.x, 1.0, -g.y));
	vec3 n_vs = normalize((VIEW_MATRIX * vec4(n_ws, 0.0)).xyz);
	NORMAL = n_vs;

	vec2 ruv = SCREEN_UV + n_ws.xz * 0.03 * clamp(thick0 * 0.6, 0.0, 1.0);
	ruv = clamp(ruv, vec2(0.001), vec2(0.999));
	float d1 = texture(depth_tex, ruv).r;
	vec3 floor1 = view_from_depth(ruv, d1, INV_PROJECTION_MATRIX);
	vec3 floor_vs = floor1;
	if (floor1.z > VERTEX.z - 0.02) {
		ruv = SCREEN_UV;
		floor_vs = floor0;
	}
	vec3 floor_ws = (INV_VIEW_MATRIX * vec4(floor_vs, 1.0)).xyz;
	float path = length(floor_vs - VERTEX);
	float vdepth = max(world_pos.y - floor_ws.y, 0.0);
	vec3 refr = textureLod(screen_tex, ruv, 0.0).rgb;
	vec3 absorb = mix(absorption, clear_absorption, clarity);
	vec3 trans = exp(-absorb * (path * 0.5 + vdepth * 0.9));
	float murk = 1.0 - dot(trans, vec3(0.3333));
	vec3 under = refr * trans;

	// ---- reflection (screen space where we can, a dim sky tint otherwise)
	vec3 vdir = normalize(VERTEX);
	float ndv = clamp(dot(n_vs, -vdir), 0.0, 1.0);
	float fres = 0.04 + 0.96 * pow(1.0 - ndv, 4.0);
	vec3 ssr_col = vec3(0.0);
	float hit = 0.0;
	if (reflection > 0.0) {
		vec3 up_vs = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
		vec3 rn = normalize(mix(up_vs, n_vs, 0.35));
		vec3 rd = reflect(vdir, rn);
		vec3 pos = VERTEX;
		float stp = 0.2 + length(VERTEX) * 0.015;
		for (int i = 0; i < 40; i++) {
			vec3 prev = pos;
			pos += rd * stp;
			vec4 clip = PROJECTION_MATRIX * vec4(pos, 1.0);
			if (clip.w <= 0.01) {
				break;
			}
			vec2 suv = clip.xy / clip.w * 0.5 + 0.5;
			if (suv.x < 0.0 || suv.x > 1.0 || suv.y < 0.0 || suv.y > 1.0) {
				break;
			}
			float sz = view_from_depth(suv, textureLod(depth_tex, suv, 0.0).r, INV_PROJECTION_MATRIX).z;
			float dz = sz - pos.z;
			if (dz > 0.0 && dz < stp * 2.0 + 0.4) {
				vec3 a = prev;
				vec3 b = pos;
				for (int j = 0; j < 5; j++) {
					vec3 m = (a + b) * 0.5;
					vec4 mc = PROJECTION_MATRIX * vec4(m, 1.0);
					vec2 muv = mc.xy / mc.w * 0.5 + 0.5;
					float mz = view_from_depth(muv, textureLod(depth_tex, muv, 0.0).r, INV_PROJECTION_MATRIX).z;
					if (mz - m.z > 0.0) {
						b = m;
					} else {
						a = m;
					}
				}
				vec4 bc = PROJECTION_MATRIX * vec4(b, 1.0);
				vec2 buv = bc.xy / bc.w * 0.5 + 0.5;
				vec2 edge = smoothstep(vec2(0.0), vec2(0.07), buv) * smoothstep(vec2(1.0), vec2(0.93), buv);
				hit = edge.x * edge.y * (1.0 - float(i) / 40.0) * reflection;
				ssr_col = textureLod(screen_tex, buv, 0.0).rgb;
				break;
			}
			stp *= 1.11;
		}
	}

	// ---- combine
	vec3 wcol = mix(weed_a, weed_b, sg_noise(p * 1.3) * 0.7 + speck * 0.6);
	// where the screen holds nothing to reflect, the dusk sky does
	vec3 rd_ws = reflect(normalize(world_pos - CAMERA_POSITION_WORLD), n_ws);
	vec3 sky = mix(sky_horizon, sky_top, smoothstep(0.0, 0.5, rd_ws.y)) * mix(1.0, 1.35, clarity);
	vec3 col = under * (1.0 - fres) + ssr_col * fres * hit * 0.85 + sky * fres * (1.0 - hit) * 0.55 * reflection;
	vec3 deep = mix(deep_color, clear_deep, clarity);
	EMISSION = col * (1.0 - weed);
	ALBEDO = mix(deep * murk * (1.0 - fres), wcol * (0.7 + 0.3 * sg_noise(p * 3.1)), weed);
	ALBEDO = mix(ALBEDO, scum_color * (0.75 + 0.35 * sg_noise(p * 6.0)), scum * 0.6);
	EMISSION *= 1.0 - scum * 0.6;
	ROUGHNESS = mix(mix(0.035, 0.12, gust * near), 0.85, max(weed, scum * 0.6));
	SPECULAR = mix(mix(0.5, 0.08, hit), 0.15, max(weed, scum * 0.6));
	METALLIC = 0.0;
}
