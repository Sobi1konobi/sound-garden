shader_type spatial;
render_mode blend_mix, cull_disabled, diffuse_burley;

// Leaf cards cut from the painted leaf atlas (R = shading, G = petal mask,
// A = coverage). Vertex COLOR.r = crown occlusion, COLOR.a = flutter weight.
// The per-tree tint arrives in INSTANCE_CUSTOM (alpha > 0 when set).
#include "res://shaders/noise.gdshaderinc"
#include "res://shaders/tree_wind.gdshaderinc"

uniform sampler2D leaf_atlas : hint_default_white, filter_linear_mipmap, repeat_disable;
uniform vec3 leaf_color : source_color = vec3(0.36, 0.56, 0.22);
uniform vec3 petal_color : source_color = vec3(1.0, 0.78, 0.86);
uniform float tree_height = 12.0;
uniform float sway = 0.25;
uniform float flutter = 0.05;
uniform float translucency = 0.7;
uniform float alpha_cut = 0.45;
uniform float hue_jitter = 0.18;
global uniform float night;

varying vec3 tint;
varying float ao;
varying vec3 wpos;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	vec3 ic = INSTANCE_CUSTOM.rgb;
	tint = INSTANCE_CUSTOM.a > 0.0 ? ic * ic : leaf_color;
	ao = COLOR.r;
	VERTEX = sg_tree_wind(VERTEX, origin, tree_height, sway, TIME);
	float ph = dot(origin, vec3(0.31, 0.0, 0.17)) + VERTEX.y * 0.9 + VERTEX.x * 0.7 + VERTEX.z * 0.5;
	VERTEX += vec3(sin(TIME * 4.3 + ph), sin(TIME * 3.1 + ph * 1.7) * 0.6, cos(TIME * 3.7 + ph)) * flutter * COLOR.a;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec4 t = texture(leaf_atlas, UV);
	// mipmaps thin the coverage out with distance; push it back up
	vec2 px = UV * 512.0;
	float mip = max(0.0, 0.5 * log2(max(dot(dFdx(px), dFdx(px)), dot(dFdy(px), dFdy(px)))));
	ALPHA = clamp(t.a * (1.0 + mip * 0.3), 0.0, 1.0);
	ALPHA_SCISSOR_THRESHOLD = alpha_cut;

	float n = sg_noise(wpos.xz * 0.45 + wpos.y * 0.37);
	float n2 = sg_noise(wpos.xz * 2.3 - wpos.y * 1.7);
	vec3 c = tint * (0.82 + 0.36 * n);
	// warm / cool drift between neighbouring clusters
	c = mix(c, c * vec3(1.12, 1.05, 0.7), hue_jitter * n2);
	c = mix(c, petal_color, t.g);
	c *= t.r * 1.55;
	c *= mix(0.38, 1.0, ao);
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	// night: deep blue-green leaves; blossoms glow softly lavender
	c = mix(c, c * vec3(0.5, 0.85, 0.95), night * 0.55);
	EMISSION = night * (vec3(0.008, 0.04, 0.04) * (1.0 - t.g) + vec3(0.55, 0.38, 0.75) * t.g * 0.5) * t.r;
	ALBEDO = c;
	ROUGHNESS = mix(0.62, 0.8, t.g);
	SPECULAR = 0.38;
	BACKLIGHT = c * translucency;
}
