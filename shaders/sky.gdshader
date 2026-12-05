shader_type sky;

// Painterly sky for both regions: a curved gradient, sun disc and halo,
// drifting cumulus lit from the sun side with silver linings, and a high
// layer of wispy cirrus. Below the horizon it fades to `ground_color`
// (forest hills, or the white cloud sea in the Highlands).
#include "res://shaders/noise.gdshaderinc"

uniform vec3 top_color : source_color = vec3(0.24, 0.47, 0.85);
uniform vec3 mid_color : source_color = vec3(0.5, 0.7, 0.93);
uniform vec3 horizon_color : source_color = vec3(0.88, 0.88, 0.84);
uniform vec3 ground_color : source_color = vec3(0.32, 0.38, 0.34);
uniform vec3 sun_tint : source_color = vec3(1.0, 0.88, 0.68);
uniform vec3 cloud_light : source_color = vec3(1.0, 0.98, 0.95);
uniform vec3 cloud_shadow : source_color = vec3(0.58, 0.64, 0.78);
uniform float cloud_cover = 0.45;
uniform float cloud_scale = 0.7;
uniform float cloud_speed = 0.004;
uniform float cirrus = 0.35;
uniform float haze = 0.6;
uniform float sun_size = 0.9996;
uniform float energy = 1.0;
// day and night (scripts/world/day_night.gd): when day_cycle is on, the sun
// and moon follow sun_dir / moon_dir, and night brings out the stars
uniform bool day_cycle = false;
uniform vec3 sun_dir = vec3(0.0, 0.6, 0.8);
uniform vec3 moon_dir = vec3(0.0, -0.6, -0.8);
uniform float night = 0.0;
uniform vec3 moon_tint : source_color = vec3(0.86, 0.9, 1.0);

float star_layer(vec3 d, float scale, float density) {
	vec3 p = d * scale;
	vec3 cell = floor(p);
	vec3 f = fract(p) - 0.5;
	float h = sg_hash(cell.xy + cell.z * 17.31);
	if (h < density) {
		return 0.0;
	}
	vec3 off = vec3(sg_hash(cell.xy + 3.1), sg_hash(cell.yz + 7.7), sg_hash(cell.zx + 1.3)) - 0.5;
	float r = length(f - off * 0.6);
	float tw = 0.65 + 0.35 * sin(TIME * (1.5 + h * 4.0) + h * 40.0);
	return smoothstep(0.16, 0.0, r) * tw * (h - density) / (1.0 - density);
}

float fbm5(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	mat2 rot = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	for (int i = 0; i < 5; i++) {
		v += a * sg_noise(p);
		p = rot * p * 2.03 + vec2(1.7, 9.2);
		a *= 0.5;
	}
	return v;
}

void sky() {
	vec3 d = normalize(EYEDIR);
	float y = d.y;
	vec3 L = normalize(LIGHT0_DIRECTION);
	bool has_sun = LIGHT0_ENABLED;
	float sun_vis = 1.0;
	if (day_cycle) {
		L = normalize(sun_dir);
		has_sun = true;
		sun_vis = smoothstep(-0.1, 0.02, L.y);
	}
	float mu = has_sun ? dot(L, d) : 0.0;

	// gradient: horizon -> mid -> top
	float t = clamp(y, 0.0, 1.0);
	vec3 col = mix(horizon_color, mid_color, smoothstep(0.0, 0.22, t));
	col = mix(col, top_color, smoothstep(0.18, 0.85, t));
	// warm the sky around the sun, cool it opposite
	col = mix(col, col * vec3(1.1, 1.02, 0.9), max(mu, 0.0) * 0.35 * sun_vis);
	// thick haze hugging the horizon
	col = mix(col, horizon_color * 1.05, pow(1.0 - abs(y), 10.0) * haze);
	// below the horizon
	col = mix(col, ground_color, smoothstep(0.0, -0.18, y));

	// stars, and the moon
	if (day_cycle && night > 0.001) {
		float above = smoothstep(-0.02, 0.25, y);
		float st = star_layer(d, 230.0, 0.93) + star_layer(d, 520.0, 0.965) * 0.7;
		col += vec3(0.85, 0.9, 1.0) * st * night * above * 1.6;
		// a faint band of the galaxy across the sky
		float band = exp(-pow(dot(d, normalize(vec3(0.4, 0.2, 0.9))) * 3.2, 2.0));
		col += vec3(0.25, 0.28, 0.45) * band * sg_fbm(d.xz / (abs(d.y) + 0.3) * 3.0) * night * above * 0.35;
	}
	if (day_cycle) {
		vec3 M = normalize(moon_dir);
		float mm = dot(M, d);
		float moon_vis = smoothstep(-0.06, 0.03, M.y) * (0.3 + 0.7 * night);
		float glow = pow(max(mm, 0.0), 500.0) * 0.5 + pow(max(mm, 0.0), 40.0) * 0.12;
		col += moon_tint * glow * moon_vis * night;
		float disc = smoothstep(0.99955, 0.99962, mm);
		if (disc > 0.0) {
			vec3 t1 = normalize(cross(M, vec3(0.0, 1.0, 0.0)));
			vec3 t2 = cross(t1, M);
			vec2 q = vec2(dot(d, t1), dot(d, t2)) * 900.0;
			float craters = sg_noise(q * 0.9) * 0.5 + sg_noise(q * 2.3 + 5.0) * 0.25;
			vec3 face = moon_tint * (1.25 - craters * 0.55) * 3.0;
			col = mix(col, face, disc * moon_vis * step(0.0, y + 0.02));
		}
	}

	// sun disc and halo
	if (has_sun) {
		float m = max(mu, 0.0);
		float halo = pow(m, 900.0) * 1.6 + pow(m, 64.0) * 0.45 + pow(m, 6.0) * 0.12;
		col += sun_tint * halo * (day_cycle ? 1.4 : LIGHT0_ENERGY) * sun_vis;
		float disc = smoothstep(sun_size, sun_size + 0.00012, mu);
		col = mix(col, sun_tint * 18.0, disc * step(0.0, y + 0.02) * sun_vis);
	}

	// clouds live on a curved dome above the viewer
	if (y > -0.02 && !AT_CUBEMAP_PASS) {
		vec2 uv = d.xz / (max(y, 0.0) + 0.14) * cloud_scale;
		vec2 wind = vec2(TIME * cloud_speed, TIME * cloud_speed * 0.35);
		float n = fbm5(uv + wind);
		float c0 = 1.0 - cloud_cover;
		float cover = smoothstep(c0, c0 + 0.28, n);
		vec2 to_sun = normalize(L.xz + vec2(0.0001)) * 0.09;
		float n2 = fbm5(uv + wind + to_sun);
		float lit = clamp((n - n2) * 5.0 + 0.6, 0.0, 1.0);
		vec3 cc = mix(cloud_shadow, cloud_light, lit);
		// thin edges glow when the sun is behind them
		float edge = cover * (1.0 - smoothstep(c0 + 0.05, c0 + 0.3, n));
		cc += sun_tint * pow(max(mu, 0.0), 5.0) * edge * 1.5 * sun_vis;
		float fade = smoothstep(-0.02, 0.2, y);
		cc = mix(horizon_color, cc, smoothstep(0.0, 0.3, y));
		col = mix(col, cc, cover * fade * 0.96);
		// cirrus streaks high up
		vec2 cu = uv * vec2(0.35, 1.4) * 0.6 + wind * 2.5;
		float ci = fbm5(cu + 30.0);
		float streak = smoothstep(0.55, 0.85, ci) * cirrus * smoothstep(0.05, 0.4, y);
		col = mix(col, cloud_light, streak * (1.0 - cover) * 0.6);
	} else if (y > -0.02) {
		// the radiance cubemap gets a soft, static cloud wash
		col = mix(col, cloud_light * 0.9, cloud_cover * 0.35 * smoothstep(0.0, 0.3, y));
	}

	COLOR = col * energy;
}
