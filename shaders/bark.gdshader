shader_type spatial;
render_mode blend_mix, cull_back, diffuse_burley;

// Procedural bark. UV.x runs around the branch (metres of circumference),
// UV.y runs along it (metres). Furrows, plates, birch lenticels and moss are
// all generated here, with a bump from the same height function.
#include "res://shaders/noise.gdshaderinc"
#include "res://shaders/tree_wind.gdshaderinc"

uniform vec3 bark_color : source_color = vec3(0.36, 0.27, 0.2);
uniform vec3 bark_dark : source_color = vec3(0.12, 0.09, 0.07);
uniform vec3 moss_color : source_color = vec3(0.3, 0.42, 0.14);
uniform float furrows = 7.0;        // furrows per metre around
uniform float furrow_depth = 0.7;
uniform float plates = 0.0;         // 1 = pine-like plates instead of long furrows
uniform float birch = 0.0;          // 1 = pale bark with dark horizontal marks
uniform float moss = 0.4;
uniform float bump_strength = 0.9;
uniform float tree_height = 12.0;
uniform float sway = 0.25;

varying vec3 wpos;
varying vec3 wnorm;
varying float obj_y;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	obj_y = VERTEX.y;
	VERTEX = sg_tree_wind(VERTEX, origin, tree_height, sway, TIME);
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float bark_h(vec2 uv) {
	vec2 q = vec2(uv.x * furrows, uv.y * 1.3);
	float warp = sg_noise(vec2(uv.x * 2.0, uv.y * 0.35)) * 1.6;
	// long, wavy vertical ridges
	float ridge = abs(fract(q.x + warp) - 0.5) * 2.0;
	ridge = smoothstep(0.05, 0.75, ridge);
	// plates: break the ridges into blocks
	float block = sg_noise(vec2(q.x + warp, uv.y * 2.4));
	float plate = smoothstep(0.25, 0.6, block) * smoothstep(0.02, 0.18, abs(fract(uv.y * 1.6 + block) - 0.5));
	float h = mix(ridge, plate, plates);
	h = mix(1.0, h, furrow_depth);
	h += (sg_noise(uv * vec2(26.0, 9.0)) - 0.5) * 0.18;
	return h;
}

void fragment() {
	vec2 uv = UV;
	float h = bark_h(uv);
	float e = 0.012;
	float hu = bark_h(uv + vec2(e, 0.0));
	float hv = bark_h(uv + vec2(0.0, e));
	float du = (hu - h) / e;
	float dv = (hv - h) / e;

	vec3 c = mix(bark_dark, bark_color, clamp(h, 0.0, 1.0));
	c *= 0.85 + 0.3 * sg_noise(uv * vec2(3.0, 0.7));

	// birch: chalky bark with dark lenticels and knot marks
	if (birch > 0.0) {
		float marks = smoothstep(0.62, 0.78, sg_noise(vec2(uv.x * 3.5, uv.y * 16.0)));
		marks *= smoothstep(0.3, 0.7, sg_noise(vec2(uv.x * 1.2, uv.y * 2.0)));
		float knots = smoothstep(0.8, 0.9, sg_noise(uv * vec2(1.6, 1.1) + 7.0));
		vec3 pale = vec3(0.86, 0.84, 0.78) * (0.9 + 0.12 * sg_noise(uv * 9.0));
		vec3 bc = mix(pale, vec3(0.12, 0.1, 0.09), max(marks, knots));
		c = mix(c, bc, birch * smoothstep(0.0, 1.6, obj_y + 0.4));
		du *= 1.0 - birch * 0.8;
		dv *= 1.0 - birch * 0.8;
	}

	// moss on upward-facing bark and near the roots
	float up = clamp(wnorm.y * 1.4 + 0.25, 0.0, 1.0);
	float low = 1.0 - smoothstep(0.3, 2.4, obj_y);
	float m = sg_fbm(wpos.xz * 0.9 + wpos.y * 0.6);
	float moss_mask = smoothstep(0.55, 0.75, m * (0.5 + 0.6 * max(up, low))) * moss;
	moss_mask *= smoothstep(0.35, 0.7, h);
	c = mix(c, moss_color * (0.8 + 0.4 * m), moss_mask);

	// cavities stay dark
	float cavity = smoothstep(0.0, 0.45, h);
	ALBEDO = c * mix(0.55, 1.0, cavity);
	ROUGHNESS = mix(0.92, 0.98, moss_mask);
	SPECULAR = 0.25;
	NORMAL = normalize(NORMAL - (TANGENT * du + BINORMAL * dv) * 0.06 * bump_strength);
}
