shader_type spatial;
render_mode blend_mix, cull_disabled, diffuse_burley, specular_schlick_ggx;

// Two-sided version (caves and hulls seen from inside).
// Stone under the sea: the pale, pearly masonry of the Sunken Kingdom, the
// rocks of the reef and the caves. Base colour from the vertex colour (or
// `tint`), fine triplanar grain, teal growth on the tops, a pearlescent sheen
// that shifts with the view, and caustic light on surfaces facing up.
#include "res://shaders/noise.gdshaderinc"
#include "res://shaders/ocean/caustics.gdshaderinc"

uniform vec3 tint : source_color = vec3(1.0);
uniform bool use_vertex_color = false;
uniform float growth = 0.45;
uniform vec3 growth_color : source_color = vec3(0.16, 0.42, 0.44);
uniform float sheen = 0.35;
uniform float caustic_strength = 0.4;
uniform vec3 caustic_color : source_color = vec3(0.55, 0.95, 1.0);
uniform float darkness = 0.0;     // caves: less light from above
uniform float restored = 0.0;
uniform float ceiling_glow = 0.0;  // caves: glowing specks on the overhangs
uniform vec3 speck_a : source_color = vec3(0.35, 0.95, 1.0);
uniform vec3 speck_b : source_color = vec3(0.78, 0.6, 1.0);

varying vec3 world_pos;
varying vec3 world_normal;
varying vec3 vcol;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vcol = use_vertex_color ? COLOR.rgb : vec3(1.0);
}

float tri_noise(vec3 p, vec3 n) {
	vec3 w = abs(n);
	w /= (w.x + w.y + w.z);
	return sg_fbm(p.yz) * w.x + sg_fbm(p.xz) * w.y + sg_fbm(p.xy) * w.z;
}

void fragment() {
	vec3 n = normalize(world_normal);
	if (!FRONT_FACING) {
		n = -n;
	}
	float g = tri_noise(world_pos * 0.8, n);
	float fine = tri_noise(world_pos * 4.0, n);
	vec3 base = tint * vcol * (0.82 + g * 0.3 + (fine - 0.5) * 0.12);
	// growth on top faces, patchy
	float top = smoothstep(0.35, 0.85, n.y);
	float patch = smoothstep(0.45, 0.62, tri_noise(world_pos * 0.35 + 7.0, n));
	base = mix(base, growth_color * (0.8 + fine * 0.4), top * patch * growth);
	ALBEDO = base * (1.0 - darkness * 0.5);
	ROUGHNESS = 0.7 - sheen * 0.25;
	// pearly sheen: a faint rainbow at grazing angles
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	vec3 pearl = 0.5 + 0.5 * cos(6.28318 * (fres * 0.8 + vec3(0.0, 0.33, 0.67)) + world_pos.y * 0.2);
	vec3 em = pearl * fres * sheen * 0.35 * mix(vec3(0.8, 0.9, 1.0), vec3(1.0), 0.5);
	float up = clamp(n.y, 0.0, 1.0);
	em += caustic_color * oc_caustics(world_pos, TIME) * up * up * caustic_strength * (1.0 - darkness) * (1.0 + restored * 0.5);
	if (ceiling_glow > 0.0) {
		float down = smoothstep(-0.1, -0.6, n.y);
		float sp = tri_noise(world_pos * 2.3 + 11.0, n);
		float speck = smoothstep(0.66, 0.74, sp) * (0.6 + 0.4 * sin(TIME * 1.3 + sp * 50.0));
		em += mix(speck_a, speck_b, smoothstep(0.4, 0.6, g)) * speck * down * ceiling_glow;
	}
	EMISSION = em;
}
