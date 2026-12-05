shader_type spatial;
render_mode blend_mix, cull_back, diffuse_burley, specular_schlick_ggx;

// The sea floor: pale rippled sand, darker silt in the hollows, patches of
// sea grass tint, tiny glowing specks (bioluminescent plankton settled in the
// sand) and the slow net of caustic light from the surface far above.
// COLOR.rgb = painted base colour, UV.x = rock (0..1), UV.y = glow-sand.
#include "res://shaders/noise.gdshaderinc"
#include "res://shaders/ocean/caustics.gdshaderinc"

uniform vec3 caustic_color : source_color = vec3(0.55, 0.95, 1.0);
uniform float caustic_strength = 0.42;
uniform float restored = 0.0;
uniform float depth_fade_top = 6.0;
uniform float depth_fade_bottom = -26.0;

varying vec3 world_pos;
varying vec3 world_normal;
varying vec2 extra;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	extra = UV;
}

void fragment() {
	vec2 xz = world_pos.xz;
	// sand ripples, bent by a low-frequency warp
	float warp = sg_fbm(xz * 0.05) * 6.0;
	float rip = sin((xz.x * 0.9 + xz.y * 0.35) * 1.7 + warp) * 0.5 + 0.5;
	float grain = sg_noise(xz * 7.0);
	vec3 base = COLOR.rgb;
	base *= 0.9 + rip * 0.12 + (grain - 0.5) * 0.1;
	// silt and darker sand in the hollows
	float silt = sg_fbm(xz * 0.11 + 3.0);
	base = mix(base, base * vec3(0.72, 0.78, 0.9), smoothstep(0.45, 0.75, silt) * 0.6);
	// rock shelves
	float rock = extra.x;
	vec3 rock_col = vec3(0.32, 0.33, 0.42) * (0.8 + sg_fbm(xz * 0.4) * 0.4);
	base = mix(base, rock_col, rock);
	// the deeper it is, the bluer and darker
	float depth = smoothstep(depth_fade_top, depth_fade_bottom, world_pos.y);
	base = mix(base, base * vec3(0.45, 0.6, 0.95), depth * 0.7);
	ALBEDO = base;
	ROUGHNESS = mix(0.92, 0.75, rock);
	// normal from the ripples
	float h = rip * 0.6 + grain * 0.15;
	NORMAL_MAP = vec3(0.5) + vec3(-dFdx(h) * 2.0, -dFdy(h) * 2.0, 1.0) * 0.5;
	NORMAL_MAP_DEPTH = 0.6;
	// caustics: strongest on flat, shallow ground facing up
	float up = clamp(world_normal.y, 0.0, 1.0);
	float c = oc_caustics(world_pos, TIME) * up * up * (1.0 - depth * 0.75);
	vec3 em = caustic_color * c * caustic_strength * (1.0 + restored * 0.6);
	// glowing specks in the sand
	float sp = sg_noise(xz * 3.1);
	float speck = smoothstep(0.93, 0.98, sp) * (0.5 + 0.5 * sin(TIME * 1.7 + sp * 40.0));
	em += mix(vec3(0.3, 0.9, 1.0), vec3(0.75, 0.55, 1.0), step(0.5, fract(sp * 13.0))) * speck * (0.15 + extra.y * 0.8);
	EMISSION = em;
}
