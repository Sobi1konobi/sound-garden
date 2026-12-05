shader_type spatial;
render_mode blend_mix, cull_disabled, diffuse_burley;

// Small vertex-coloured plants (flowers, clover, reeds, ferns, lily pads).
// COLOR.rgb = albedo (sRGB-ish), COLOR.a = how much the instance tint
// (INSTANCE_CUSTOM.rgb) applies, so one mesh can bloom in many colours
// while its stems stay green.
#include "res://shaders/noise.gdshaderinc"

uniform float wind_strength = 0.12;
uniform float bend_height = 0.6;
uniform float translucency = 0.55;
uniform float water_level = -1000.0;
global uniform float night;

varying vec3 tint;
varying vec3 wpos;
varying float seedv;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	vec3 ic = INSTANCE_CUSTOM.rgb;
	vec3 custom = INSTANCE_CUSTOM.a > 0.0 ? ic : vec3(1.0);
	tint = mix(vec3(1.0), custom, COLOR.a);
	float h = max(VERTEX.y, 0.0) / bend_height;
	float gust = sg_noise(origin.xz * 0.05 + vec2(TIME * 0.31, TIME * 0.13));
	float s = sin(TIME * 1.9 + origin.x * 0.41 + origin.z * 0.33) * 0.45 + gust - 0.35;
	float b = s * wind_strength * h * h;
	VERTEX.x += b;
	VERTEX.z += b * 0.55 + sin(TIME * 2.6 + origin.x) * wind_strength * 0.15 * h * h;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	seedv = fract(sin(dot(origin.xz, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec3 c = COLOR.rgb * tint;
	c *= c;   // vertex/instance colours are authored in sRGB
	c *= 0.86 + 0.28 * sg_noise(wpos.xz * 2.1 + wpos.y);
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	// night: the blossoms glow lavender and pink, the rest a deep blue-green
	float petal = COLOR.a;
	vec3 bloom = mix(vec3(0.62, 0.48, 1.0), vec3(1.0, 0.45, 0.78), seedv);
	float breathe = 0.75 + 0.25 * sin(TIME * 1.3 + seedv * 6.28);
	EMISSION = night * (petal * bloom * 0.85 * breathe + (1.0 - petal) * vec3(0.01, 0.06, 0.055));
	c = mix(c, c * vec3(0.55, 0.85, 0.95), night * 0.5);
	ALBEDO = c;
	ROUGHNESS = 0.72;
	SPECULAR = 0.32;
	BACKLIGHT = c * translucency;
}
