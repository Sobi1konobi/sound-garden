// Shared helpers for the style-test glade shaders (shaders/glade/).
// Vertex colours from the Blender assets carry data, not paint:
//   R ambient occlusion, G wind weight, B random per part (ground: path mask), A glow mask.
#include "res://shaders/noise.gdshaderinc"

float gl_hash3(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float gl_noise3(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(gl_hash3(i), gl_hash3(i + vec3(1, 0, 0)), f.x),
			mix(gl_hash3(i + vec3(0, 1, 0)), gl_hash3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(gl_hash3(i + vec3(0, 0, 1)), gl_hash3(i + vec3(1, 0, 1)), f.x),
			mix(gl_hash3(i + vec3(0, 1, 1)), gl_hash3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

float gl_fbm3(vec3 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * gl_noise3(p);
		p = p * 2.03 + vec3(1.7, 9.2, 3.1);
		a *= 0.5;
	}
	return v;
}

const vec2 GLADE_WIND_DIR = vec2(0.8, 0.6);

// Rolling gusts: bands of stronger wind that travel across the glade, so the
// grass and trees move in waves instead of all at once.
float glade_gust(vec3 wp, float t) {
	float band = sin(dot(wp.xz, GLADE_WIND_DIR) * 0.15 - t * 0.9) * 0.5 + 0.5;
	float patchy = sg_noise(wp.xz * 0.04 - GLADE_WIND_DIR * t * 0.08);
	return band * band * (0.4 + 0.8 * patchy);
}

// Whole-tree bend in object space. Bark, leaves and glow pods all call this
// with the same numbers, so the leaves stay on their branches.
vec3 glade_tree_bend(vec3 v, vec3 origin, float height, float amount, float t) {
	float h = max(v.y, 0.0) / max(height, 0.01);
	float ph = origin.x * 0.051 + origin.z * 0.073;
	float gust = glade_gust(origin, t);
	float s = sin(t * 0.9 + ph) * (0.5 + gust) + sin(t * 2.1 + ph * 1.7) * 0.2;
	float bend = h * h * amount * (0.6 + gust);
	v.x += s * bend * GLADE_WIND_DIR.x;
	v.z += s * bend * GLADE_WIND_DIR.y + sin(t * 0.7 + ph) * bend * 0.3;
	v.y -= abs(s) * bend * 0.1 * h;
	return v;
}

// Bump mapping from a procedural height (surface-gradient method). Pass the
// view-space position derivatives and the height derivatives from fragment().
vec3 glade_bump(vec3 n, vec3 dpdx, vec3 dpdy, float dhx, float dhy, float strength) {
	vec3 r1 = cross(dpdy, n);
	vec3 r2 = cross(n, dpdx);
	float det = dot(dpdx, r1);
	vec3 grad = sign(det) * (dhx * r1 + dhy * r2);
	return normalize(abs(det) * n - strength * grad);
}
