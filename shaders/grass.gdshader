shader_type spatial;
render_mode blend_mix, cull_disabled, diffuse_burley;

#include "res://shaders/noise.gdshaderinc"

// Grass. Vertex COLOR is a shade multiplier (dark roots, bright tips); the
// clump's tint comes from INSTANCE_CUSTOM (new flora) or the instance colour
// (older meshes, where COLOR already includes it).
uniform vec3 tip_color : source_color = vec3(0.74, 0.86, 0.4);
uniform vec3 dry_color : source_color = vec3(0.78, 0.7, 0.38);
uniform float wind_strength = 0.35;
uniform float blade_height = 0.7;
uniform float dryness = 0.25;
global uniform vec3 player_pos;
global uniform float night;

varying float blade_u;
varying float gust_v;
varying float hue;

varying vec3 world_pos;
varying float height;
varying vec3 base_col;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 origin = MODEL_MATRIX[3].xyz;
	height = clamp(VERTEX.y / blade_height, 0.0, 1.0);
	blade_u = UV.x;
	vec3 ic = INSTANCE_CUSTOM.rgb;
	base_col = INSTANCE_CUSTOM.a > 0.0 ? ic * COLOR.rgb : COLOR.rgb;
	hue = sg_hash(floor(world_pos.xz * 3.0));
	// rolling gusts that travel across the meadow as visible waves
	float gust = sg_noise(world_pos.xz * 0.045 + vec2(TIME * 0.32, TIME * 0.12));
	gust_v = smoothstep(0.55, 0.9, gust);
	float wave = sin(TIME * 2.1 + world_pos.x * 0.37 + world_pos.z * 0.29) * 0.35;
	float flick = sin(TIME * (4.6 + hue * 2.0) + world_pos.x * 3.1 + world_pos.z * 2.3 + hue * 6.0) * 0.09;
	float sway = wave + gust * 1.1 - 0.3 + flick;
	float hh = height * height;
	vec3 bend = vec3(sway, 0.0, sway * 0.5 + gust * 0.2) * wind_strength;
	// blades part around the traveler's feet and spring back
	vec3 away = world_pos - player_pos;
	float pd = length(away.xz);
	float push = smoothstep(1.1, 0.25, pd) * step(abs(away.y), 2.0);
	bend.xz += normalize(away.xz + vec2(0.0001)) * push * 0.75;
	VERTEX.xz += bend.xz * hh;
	// keep the blade about the same length as it bends
	VERTEX.y -= (length(bend.xz) * 0.35 + push * 0.35) * hh * blade_height;
	// a rounded blade: the normal turns across the blade's width
	vec3 side_n = normalize(vec3(blade_u * 2.0 - 1.0, 0.0, 0.0));
	NORMAL = normalize(mix(vec3(0.0, 1.0, 0.0), NORMAL, 0.35) + side_n * 0.25);
}

void fragment() {
	vec3 base = base_col * base_col;
	vec3 tip = tip_color;
	float patch = sg_noise(world_pos.xz * 0.11);
	float fine = sg_noise(world_pos.xz * 1.7);
	// each little clump a slightly different green
	base *= mix(vec3(0.9, 1.0, 0.85), vec3(1.08, 1.0, 0.9), hue);
	float h2 = pow(height, 0.8);
	vec3 c = mix(base * 0.28, mix(base, tip * (0.7 + 0.5 * patch), 0.34), h2);
	// sun-dried patches
	c = mix(c, dry_color * mix(0.5, 1.0, height), smoothstep(0.62, 0.85, patch) * dryness);
	c *= 0.82 + 0.36 * fine;
	// the gust waves flash the paler undersides of the blades
	c = mix(c, c * vec3(1.18, 1.2, 1.05), gust_v * height * 0.6);
	// a darker midrib down the centre of each blade
	c *= 1.0 - 0.12 * smoothstep(0.12, 0.0, abs(blade_u - 0.5));
	c = mix(c, c * vec3(0.5, 0.85, 0.9), night * 0.6);
	EMISSION = vec3(0.01, 0.06, 0.055) * night * height;
	ALBEDO = c;
	ROUGHNESS = mix(0.85, 0.55, height);
	SPECULAR = 0.35 * height;
	BACKLIGHT = c * mix(0.35, 0.9, height);
	AO = mix(0.45, 1.0, smoothstep(0.0, 0.4, height));
	AO_LIGHT_AFFECT = 0.6;
}
