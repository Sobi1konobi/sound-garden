shader_type sky;

// The view up and out through deep water: bright cyan straight above where
// the sun comes through, deepening through blue to a violet-black abyss.
uniform vec3 top_color : source_color = vec3(0.16, 0.5, 0.66);
uniform vec3 mid_color : source_color = vec3(0.02, 0.13, 0.25);
uniform vec3 deep_color : source_color = vec3(0.01, 0.02, 0.07);
uniform float sun_glow = 1.0;

void sky() {
	float y = EYEDIR.y;
	vec3 col = mix(mid_color, top_color, smoothstep(0.1, 0.95, y));
	col = mix(col, deep_color, smoothstep(0.05, -0.6, y));
	// the bright smear of the sun above
	float s = pow(max(dot(EYEDIR, normalize(vec3(0.25, 1.0, -0.15))), 0.0), 18.0);
	col += vec3(0.6, 0.95, 1.0) * s * 0.8 * sun_glow;
	COLOR = col;
}
