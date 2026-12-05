shader_type spatial;
render_mode blend_add, cull_disabled, unshaded, depth_draw_never;

// The golden music-staff ribbon that spirals around the Great Tree.
uniform vec3 color : source_color = vec3(1.0, 0.78, 0.35);
uniform float energy = 0.25;

void fragment() {
	float lines = 0.0;
	for (int i = 0; i < 5; i++) {
		float y = 0.1 + float(i) * 0.2;
		lines += 1.0 - smoothstep(0.0, 0.022, abs(UV.y - y));
	}
	float flow = 0.5 + 0.5 * sin(UV.x * 60.0 - TIME * 2.0);
	float sparkle = pow(max(sin(UV.x * 220.0 + TIME * 3.0) * sin(UV.y * 31.0 - TIME), 0.0), 8.0);
	float fade = smoothstep(0.0, 0.05, UV.x) * smoothstep(1.0, 0.95, UV.x);
	vec3 c = color * (lines * (0.6 + 0.4 * flow) + sparkle * 1.5) * energy * fade;
	ALBEDO = c;
}
