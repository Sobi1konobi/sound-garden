shader_type spatial;
render_mode blend_mix, cull_disabled, diffuse_burley;

// Kelp ribbons: sway with the swell, more toward their tips, and let a
// little light through. UV.y runs 0 at the root to 1 at the tip.
uniform vec3 base_color : source_color = vec3(0.12, 0.3, 0.2);
uniform vec3 tip_color : source_color = vec3(0.3, 0.62, 0.42);
uniform float sway = 0.8;

varying float tip;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	float ph = origin.x * 0.13 + origin.z * 0.17;
	float k = UV.y * UV.y;
	VERTEX.x += sin(TIME * 0.7 + ph + UV.y * 2.5) * sway * k;
	VERTEX.z += cos(TIME * 0.55 + ph * 1.3 + UV.y * 2.0) * sway * 0.7 * k;
	tip = UV.y;
}

void fragment() {
	ALBEDO = mix(base_color, tip_color, tip);
	ROUGHNESS = 0.6;
	BACKLIGHT = vec3(0.25, 0.5, 0.35);
	EMISSION = tip_color * 0.04 * tip;
}
