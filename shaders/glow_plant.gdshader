shader_type spatial;
render_mode blend_mix, cull_disabled, diffuse_burley;

// Vertex color RGB = albedo; vertex color alpha = how strongly that part glows.
uniform vec3 glow_color : source_color = vec3(0.35, 0.8, 1.0);
uniform float glow_strength = 2.2;
uniform float pulse = 0.25;
global uniform float night;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.6;
	float p = 1.0 - pulse + pulse * sin(TIME * 1.6 + world_pos.x * 0.7 + world_pos.z * 0.5);
	vec3 gc = mix(glow_color, vec3(0.12, 0.5, 1.0), night * 0.75);
	EMISSION = gc * COLOR.a * glow_strength * p * mix(0.7, 2.2, night);
}
