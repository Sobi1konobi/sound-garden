shader_type spatial;
render_mode blend_mix, cull_disabled, diffuse_burley;

// The Mooncaps of the restored swamp (scripts/world/swamp_bloom.gd).
// COLOR.rgb = colour, COLOR.a = how much that part glows (the spots, the
// gills under the cap). They glow softly by day and brightly at night, and
// breathe slowly, each at its own pace.

global uniform float night;
uniform float strength = 1.6;
uniform float day_glow = 0.35;

varying float phase;

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	phase = fract(sin(dot(o.xz, vec2(12.9898, 78.233))) * 43758.5453) * 6.283;
	// a slight sway from the base of the stem
	float s = sin(TIME * 0.5 + phase) * 0.012 * VERTEX.y * VERTEX.y;
	VERTEX.x += s;
	VERTEX.z += s * 0.7;
}

void fragment() {
	vec3 c = COLOR.rgb * COLOR.rgb;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	float pulse = 0.75 + 0.25 * sin(TIME * 0.8 + phase);
	ALBEDO = c;
	ROUGHNESS = 0.5;
	SPECULAR = 0.4;
	EMISSION = c * COLOR.a * strength * pulse * mix(day_glow, 1.7, night) + c * rim * 0.12 * (0.3 + night);
	BACKLIGHT = c * 0.35;
}
