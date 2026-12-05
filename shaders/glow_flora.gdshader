shader_type spatial;
render_mode blend_mix, cull_disabled, diffuse_burley;

// Bioluminescent plants. COLOR.rgb = albedo, COLOR.a = glow amount for that
// part of the plant. INSTANCE_CUSTOM.rgb picks the glow colour per plant.
#include "res://shaders/noise.gdshaderinc"

uniform vec3 glow_color : source_color = vec3(0.4, 0.85, 1.0);
uniform float glow_strength = 3.2;
uniform float pulse = 0.35;
uniform float wind_strength = 0.08;
uniform float bend_height = 0.6;
// how much the plant glows by day (it glows fully at night)
uniform float day_glow = 0.6;
global uniform float night;

varying vec3 gcol;
varying vec3 wpos;
varying float phase;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	vec3 ic = INSTANCE_CUSTOM.rgb;
	gcol = INSTANCE_CUSTOM.a > 0.0 ? ic * ic : glow_color;
	phase = origin.x * 0.7 + origin.z * 0.5;
	float h = max(VERTEX.y, 0.0) / bend_height;
	float s = sin(TIME * 1.4 + phase) * 0.6 + sin(TIME * 2.7 + phase * 1.3) * 0.2;
	VERTEX.x += s * wind_strength * h * h;
	VERTEX.z += s * wind_strength * 0.5 * h * h;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 alb = COLOR.rgb * COLOR.rgb;
	float g = COLOR.a;
	// slow breathing plus a shimmer that runs up the plant
	float breathe = 1.0 - pulse + pulse * sin(TIME * 1.5 + phase);
	float shimmer = 0.85 + 0.15 * sin(TIME * 4.0 - wpos.y * 6.0 + phase);
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	ALBEDO = mix(alb, gcol, g * 0.5);
	ROUGHNESS = 0.45;
	SPECULAR = 0.4;
	EMISSION = gcol * g * glow_strength * breathe * shimmer * (0.8 + 0.6 * rim) * mix(day_glow, 1.7, night);
	BACKLIGHT = mix(alb, gcol, g) * 0.6;
}
