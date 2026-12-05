shader_type spatial;
render_mode blend_mix, cull_back, diffuse_burley, specular_schlick_ggx, depth_draw_always;

// Clear, living water.
//  - layered ripples (rotated, scrolling noise octaves), carried along by a flow map
//  - refraction of what lies beneath, tinted by depth (per-channel absorption)
//  - caustics dancing on the bed
//  - fresnel reflections: screen-space for the trees and rocks around, the sky otherwise
//  - shoreline foam and foam streaks where the water runs fast
#include "res://shaders/noise.gdshaderinc"

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;

// rg: flow direction * speed (0.5 = still), b: turbulence / foam
uniform sampler2D flow_map : filter_linear, repeat_disable;
uniform bool use_flow_map = false;
uniform vec4 flow_rect = vec4(-150.0, -150.0, 300.0, 300.0);   // x0, z0, width, depth
uniform float flow_max = 2.0;                                   // m/s encoded at full range
uniform vec2 flow = vec2(0.0);                                  // constant flow (m/s) without a map

uniform vec3 shallow_color : source_color = vec3(0.30, 0.80, 0.74);   // magic tint (used with glow)
uniform vec3 deep_color : source_color = vec3(0.018, 0.085, 0.075);     // light scattered in the water
uniform vec3 absorption = vec3(0.62, 0.21, 0.17);                     // per metre, red goes first
uniform float glow = 0.0;
uniform float wave_strength = 0.85;
uniform float wave_scale = 1.0;
uniform float refraction_strength = 0.045;
uniform float caustic_strength = 1.0;
uniform float foam_amount = 1.0;
uniform float reflection = 1.0;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// value noise with its analytic derivative: (value, d/dx, d/dy)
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

// gradient of one ripple layer: height = amp * shape(noise(R * p * s + drift))
vec2 layer_grad(vec2 p, float s, float amp, float ang, vec2 drift, bool ridged) {
	mat2 r = mat2(vec2(cos(ang), sin(ang)), vec2(-sin(ang), cos(ang)));
	vec3 n = noised(r * p * s + drift);
	vec2 g = n.yz;
	if (ridged) {
		g *= -sign(n.x * 2.0 - 1.0) * 2.0;   // sharp crests, like real ripples
	}
	return transpose(r) * g * s * amp;
}

vec2 ripples(vec2 p, float t) {
	vec2 g = vec2(0.0);
	g += layer_grad(p, 0.32, 0.22, 0.3, vec2(t * 0.05, t * 0.02), false);
	g += layer_grad(p, 0.95, 0.07, 1.9, vec2(-t * 0.11, t * 0.07), true);
	g += layer_grad(p, 2.3, 0.022, 4.1, vec2(t * 0.17, -t * 0.13), true);
	g += layer_grad(p, 5.6, 0.007, 0.9, vec2(-t * 0.3, -t * 0.22), false);
	return g;
}

float caustic(vec2 p, float t) {
	mat2 r = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	float a = 1.0 - abs(sg_noise(p * 1.6 + vec2(t * 0.35, t * 0.21)) * 2.0 - 1.0);
	float b = 1.0 - abs(sg_noise(r * p * 2.1 + vec2(-t * 0.27, t * 0.33)) * 2.0 - 1.0);
	return pow(a * b, 7.0) * 2.5;
}

vec3 view_from_depth(vec2 uv, float d, mat4 inv_proj) {
	vec4 v = inv_proj * vec4(uv * 2.0 - 1.0, d, 1.0);
	return v.xyz / v.w;
}

void fragment() {
	float t = TIME;
	vec2 p = world_pos.xz / wave_scale;

	// ---- flow
	vec2 fl = flow;
	float turb = 0.0;
	if (use_flow_map) {
		vec2 fuv = (world_pos.xz - flow_rect.xy) / flow_rect.zw;
		vec4 fm = texture(flow_map, fuv);
		fl = (fm.rg * 2.0 - 1.0) * flow_max;
		turb = fm.b;
	}
	float period = 3.0;
	float ph0 = fract(t / period);
	float ph1 = fract(t / period + 0.5);
	float w0 = 1.0 - abs(1.0 - 2.0 * ph0);
	vec2 off0 = fl * ph0 * period;
	vec2 off1 = fl * ph1 * period;
	vec2 g = ripples(p - off0, t) * w0 + ripples(p - off1 + vec2(7.3, 3.1), t) * (1.0 - w0);
	// running water is choppier
	float speed = length(fl);
	g *= wave_strength * (1.0 + speed * 0.6);

	vec3 n_ws = normalize(vec3(-g.x, 1.0, -g.y));
	vec3 n_vs = normalize((VIEW_MATRIX * vec4(n_ws, 0.0)).xyz);
	NORMAL = n_vs;

	// ---- what lies beneath
	float d0 = texture(depth_tex, SCREEN_UV).r;
	vec3 floor0 = view_from_depth(SCREEN_UV, d0, INV_PROJECTION_MATRIX);
	float thick0 = max(VERTEX.z - floor0.z, 0.0);

	vec2 ruv = SCREEN_UV + n_ws.xz * refraction_strength * clamp(thick0 * 0.6, 0.0, 1.0);
	ruv = clamp(ruv, vec2(0.001), vec2(0.999));
	float d1 = texture(depth_tex, ruv).r;
	vec3 floor1 = view_from_depth(ruv, d1, INV_PROJECTION_MATRIX);
	vec3 floor_vs = floor1;
	if (floor1.z > VERTEX.z - 0.02) {   // something in front of the water: don't refract it
		ruv = SCREEN_UV;
		floor_vs = floor0;
	}
	vec3 floor_ws = (INV_VIEW_MATRIX * vec4(floor_vs, 1.0)).xyz;
	float path = length(floor_vs - VERTEX);
	float vdepth = max(world_pos.y - floor_ws.y, 0.0);
	float vdepth0 = max(world_pos.y - (INV_VIEW_MATRIX * vec4(floor0, 1.0)).y, 0.0);

	vec3 refr = textureLod(screen_tex, ruv, 0.0).rgb;
	float c = caustic(floor_ws.xz + n_ws.xz * 0.3, t) * smoothstep(0.03, 0.4, vdepth) * exp(-vdepth * 0.45);
	refr *= 1.0 + c * caustic_strength;

	vec3 trans = exp(-absorption * (path * 0.6 + vdepth * 0.8));
	float murk = 1.0 - dot(trans, vec3(0.3333));
	vec3 under = refr * trans;

	// ---- reflection
	vec3 vdir = normalize(VERTEX);
	float ndv = clamp(dot(n_vs, -vdir), 0.0, 1.0);
	float fres = 0.03 + 0.97 * pow(1.0 - ndv, 4.0);
	vec3 ssr_col = vec3(0.0);
	float hit = 0.0;
	if (reflection > 0.0) {
		vec3 up_vs = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
		vec3 rn = normalize(mix(up_vs, n_vs, 0.3));
		vec3 rd = reflect(vdir, rn);
		vec3 pos = VERTEX;
		float stp = 0.2 + length(VERTEX) * 0.015;
		for (int i = 0; i < 30; i++) {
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
				hit = edge.x * edge.y * (1.0 - float(i) / 30.0) * reflection;
				ssr_col = textureLod(screen_tex, buv, 0.0).rgb;
				break;
			}
			stp *= 1.13;
		}
	}

	// ---- foam
	float fnoise = sg_fbm((p - off0) * 1.9) * w0 + sg_fbm((p - off1) * 1.9 + vec2(3.7, 1.3)) * (1.0 - w0);
	float shore = 1.0 - smoothstep(0.0, 0.28, vdepth0);
	float bands = 0.5 + 0.5 * sin(vdepth0 * 16.0 - t * 1.7 + sg_noise(world_pos.xz * 0.7) * 6.0);
	float foam = shore * smoothstep(0.55, 0.9, fnoise * 0.75 + bands * 0.45) * 0.8;
	foam = max(foam, smoothstep(0.06, 0.0, vdepth0) * 0.6);   // a thin wet line at the very edge
	foam = max(foam, smoothstep(0.42, 0.72, fnoise + turb * 0.45 - 0.2) * clamp(turb * 1.6 + speed * 0.12 - 0.1, 0.0, 1.0));
	foam = clamp(foam * foam_amount, 0.0, 1.0);

	// ---- combine
	vec3 col = under * (1.0 - fres) + ssr_col * fres * hit;
	col += shallow_color * glow * 0.6 * (1.0 - murk * 0.6);
	EMISSION = col * (1.0 - foam);
	ALBEDO = mix(deep_color * murk * (1.0 - fres), vec3(0.92, 0.96, 0.95), foam);
	ROUGHNESS = mix(0.035, 0.55, foam);
	SPECULAR = mix(0.5, 0.06, hit) * (1.0 - foam * 0.7);
	METALLIC = 0.0;
	ALPHA = 1.0;
}
