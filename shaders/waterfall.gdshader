shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never, diffuse_burley, specular_schlick_ggx;

// A falling sheet of water: long streaks racing downward, aerated white water
// that thickens toward the bottom, ragged thin edges, a bright lip at the top
// and a churn of foam where it lands.
// Meshes from ML.fall_sheet carry their size in UV2 (metres); older strips
// without it fall back to a nominal size.
#include "res://shaders/noise.gdshaderinc"

uniform vec3 water_color : source_color = vec3(0.50, 0.74, 0.78);
uniform vec3 deep_color : source_color = vec3(0.20, 0.42, 0.46);
uniform vec3 foam_color : source_color = vec3(0.96, 0.98, 1.0);
uniform float speed = 1.6;
uniform float brightness = 1.0;

void fragment() {
	vec2 size = UV2.y > 0.01 ? UV2 : vec2(3.0, 24.0);
	float across = UV.x;
	float t01 = UV.y;
	float x = across * size.x;
	float y = t01 * size.y;
	float sp = speed * 2.2;

	// streaks: long ribbons, a finer set, and clumps of falling water
	float y1 = y - TIME * sp;
	float y2 = y - TIME * sp * 1.35;
	float s1 = sg_noise(vec2(x * 2.6, y1 * 0.28));
	float s2 = sg_noise(vec2(x * 6.5 + 3.1, y2 * 0.55));
	float s3 = sg_fbm(vec2(x * 1.7 + 9.0, (y - TIME * sp * 0.9) * 1.1));
	float streak = s1 * 0.45 + s2 * 0.3 + s3 * 0.4;

	// the water breaks up into white the further it falls
	float aer = smoothstep(0.0, 0.7, t01);
	float white = smoothstep(0.62 - aer * 0.3, 0.9 - aer * 0.15, streak);
	float lip = smoothstep(0.07, 0.0, t01) * (0.6 + 0.4 * s2);
	float base = smoothstep(0.86, 1.0, t01);
	float foam = clamp(white + lip + base * (0.6 + 0.4 * s3), 0.0, 1.0);

	// ragged, thinning edges
	float edge_m = min(across, 1.0 - across) * size.x;
	float rag = sg_noise(vec2(y1 * 0.9, across > 0.5 ? 7.0 : 1.0)) * 0.6 + sg_noise(vec2(y2 * 2.5, across > 0.5 ? 3.0 : 5.0)) * 0.4;
	float edge = smoothstep(0.0, 0.15 + 0.45 * rag, edge_m);
	// gaps open in the sheet lower down
	float gaps = smoothstep(0.2, 0.42, s1 + 0.25 - aer * 0.15);

	float a = edge * mix(0.55, 0.92, foam) * mix(1.0, gaps, 0.6 * (1.0 - foam));
	vec3 water = mix(deep_color, water_color, 0.4 + 0.6 * streak);
	vec3 col = mix(water, foam_color, foam);

	// a little relief so the sun catches the ribbons
	float e = 0.08;
	float hx = sg_noise(vec2((x + e) * 2.6, y1 * 0.28)) - s1;
	NORMAL = normalize(NORMAL + TANGENT * hx * 4.0);

	ALBEDO = col * brightness;
	EMISSION = col * (0.18 + foam * 0.12) * brightness;
	ROUGHNESS = mix(0.12, 0.5, foam);
	SPECULAR = 0.5;
	ALPHA = clamp(a, 0.0, 0.96);
}
