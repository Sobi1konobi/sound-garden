// Moving caustic light: the bright net that sunlight throws through waves.
// Tileable (period 1 in uv). Returns roughly 0..1.
float oc_caustic_layer(vec2 uv, float t) {
	vec2 p = mod(uv * 6.28318, 6.28318) - 250.0;
	vec2 i = p;
	float c = 1.0;
	float inten = 0.005;
	for (int n = 0; n < 4; n++) {
		float tt = t * (1.0 - (3.5 / float(n + 1)));
		i = p + vec2(cos(tt - i.x) + sin(tt + i.y), sin(tt - i.y) + cos(tt + i.x));
		c += 1.0 / length(vec2(p.x / (sin(i.x + tt) / inten), p.y / (cos(i.y + tt) / inten)));
	}
	c /= 4.0;
	c = 1.17 - pow(c, 1.4);
	return clamp(pow(abs(c), 8.0), 0.0, 1.0);
}

float oc_caustics(vec3 wp, float t) {
	// two layers at different scales and speeds, slightly offset, so the net
	// never repeats visibly
	float a = oc_caustic_layer(wp.xz * 0.045 + vec2(t * 0.004, 0.0), t * 0.55);
	float b = oc_caustic_layer(wp.xz * 0.071 + vec2(0.37, t * 0.003), t * 0.43 + 1.7);
	return a * 0.65 + b * 0.5;
}
