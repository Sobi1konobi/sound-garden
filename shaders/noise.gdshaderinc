// Shared value-noise helpers for Sound Garden shaders.
float sg_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float sg_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(sg_hash(i), sg_hash(i + vec2(1.0, 0.0)), u.x),
			mix(sg_hash(i + vec2(0.0, 1.0)), sg_hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float sg_fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * sg_noise(p);
		p *= 2.03;
		a *= 0.5;
	}
	return v;
}
