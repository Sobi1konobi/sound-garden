shader_type spatial;
render_mode blend_mix, cull_disabled, diffuse_burley;

// Moonbell Mushrooms (scripts/world/night_flora.gd). COLOR.rgb = albedo,
// COLOR.a = how much that part glows. The glow runs from blue at the stem to
// purple at the crown and pulses slowly at night; every mushroom in a group
// shares `phase`, so a group breathes together. `flash` lights it up when
// it chimes.

global uniform float night;
uniform vec3 glow_a : source_color = vec3(0.25, 0.45, 1.0);
uniform vec3 glow_b : source_color = vec3(0.62, 0.32, 1.0);
uniform float phase = 0.0;
uniform float flash = 0.0;
uniform float strength = 2.6;

varying float h;

void vertex() {
	h = VERTEX.y;
	// a slow sway, from the stem's base
	float s = sin(TIME * 0.6 + phase) * 0.015 * h * h;
	VERTEX.x += s;
	VERTEX.z += s * 0.6;
}

void fragment() {
	vec3 alb = COLOR.rgb * COLOR.rgb;
	vec3 gcol = mix(glow_a, glow_b, smoothstep(0.35, 0.9, h));
	float pulse = 0.55 + 0.45 * sin(TIME * 0.75 + phase);
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	float g = COLOR.a;
	ALBEDO = mix(alb, gcol * 0.6, g * 0.4);
	ROUGHNESS = 0.4;
	SPECULAR = 0.45;
	float lit = mix(0.06, 1.0, night) * pulse + flash * 1.6;
	EMISSION = gcol * g * strength * lit * (0.8 + 0.5 * rim) + gcol * rim * 0.25 * night;
	BACKLIGHT = gcol * 0.4 * night;
}
