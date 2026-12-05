shader_type particles;
// Motes in the seven note colours that spiral in from the portal's rim to
// its centre and vanish there. Positions are in the emitter's local space
// (local_coords on): the portal lies in the XY plane.

uniform vec4 c0 : source_color = vec4(1.0, 0.3, 0.3, 1.0);
uniform vec4 c1 : source_color = vec4(1.0, 0.6, 0.2, 1.0);
uniform vec4 c2 : source_color = vec4(1.0, 0.9, 0.3, 1.0);
uniform vec4 c3 : source_color = vec4(0.4, 1.0, 0.4, 1.0);
uniform vec4 c4 : source_color = vec4(0.3, 0.8, 1.0, 1.0);
uniform vec4 c5 : source_color = vec4(0.4, 0.4, 1.0, 1.0);
uniform vec4 c6 : source_color = vec4(0.8, 0.4, 1.0, 1.0);
uniform vec2 radius = vec2(2.8, 4.6);   // the ellipse the motes start on
uniform float turns = 1.6;              // turns made on the way in
uniform float size = 1.0;
uniform float strength = 1.0;           // 0 hides them, 1 full

float hash(uint n) {
	n = (n << 13U) ^ n;
	n = n * (n * n * 15731U + 789221U) + 1376312589U;
	return float(n & 0x7fffffffU) / float(0x7fffffff);
}

vec3 note_col(int i) {
	if (i == 0) return c0.rgb;
	if (i == 1) return c1.rgb;
	if (i == 2) return c2.rgb;
	if (i == 3) return c3.rgb;
	if (i == 4) return c4.rgb;
	if (i == 5) return c5.rgb;
	return c6.rgb;
}

void start() {
	uint s = NUMBER * 7919U + RANDOM_SEED * 31U + 1U;
	CUSTOM.x = hash(s) * 6.2831853;          // starting angle
	CUSTOM.y = 0.0;                           // age
	CUSTOM.z = hash(s + 101U);                // how far out it starts
	CUSTOM.w = floor(hash(s + 211U) * 6.999); // which note colour
	TRANSFORM = mat4(vec4(0.001, 0.0, 0.0, 0.0), vec4(0.0, 0.001, 0.0, 0.0), vec4(0.0, 0.0, 0.001, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	VELOCITY = vec3(0.0);
}

void process() {
	CUSTOM.y += DELTA;
	float u = clamp(CUSTOM.y / max(LIFETIME, 0.01), 0.0, 1.0);
	// ease in toward the centre, turning faster as it gets close
	float k = 1.0 - u;
	float shrink = k * k * (0.75 + 0.25 * k);
	float start_r = 0.82 + CUSTOM.z * 0.3;
	float ang = CUSTOM.x + turns * 6.2831853 * (u + u * u * 1.4);
	vec2 xy = vec2(cos(ang) * radius.x, sin(ang) * radius.y) * start_r * shrink;
	float wob = sin(u * 9.0 + CUSTOM.x * 3.0) * 0.12 * k;
	vec3 pos = vec3(xy, 0.25 + wob);
	float sz = size * (0.35 + 0.65 * k) * (0.7 + CUSTOM.z * 0.6);
	TRANSFORM = mat4(vec4(sz, 0.0, 0.0, 0.0), vec4(0.0, sz, 0.0, 0.0), vec4(0.0, 0.0, sz, 0.0), vec4(pos, 1.0));
	float fade = smoothstep(0.0, 0.12, u) * (1.0 - smoothstep(0.82, 1.0, u));
	COLOR = vec4(note_col(int(CUSTOM.w)), fade * strength);
}
