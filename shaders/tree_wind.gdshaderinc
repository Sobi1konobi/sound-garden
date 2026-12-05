// Shared tree sway, applied identically to bark and leaf cards so the leaves
// stay attached to their branches. Works in object space; `origin` is the
// instance's world position (gives every tree its own phase).
vec3 sg_tree_wind(vec3 v, vec3 origin, float height, float amount, float t) {
	float h = max(v.y, 0.0) / max(height, 0.01);
	float ph = origin.x * 0.051 + origin.z * 0.073;
	float gust = sin(t * 0.37 + ph * 0.5) * 0.5 + 0.5;
	float s = sin(t * 1.05 + ph) * (0.55 + 0.7 * gust) + sin(t * 2.31 + ph * 1.7) * 0.22;
	float bend = h * h * amount;
	v.x += s * bend;
	v.z += (sin(t * 0.83 + ph * 1.3) * 0.5) * bend;
	// keep the tree's length roughly constant as it bends
	v.y -= abs(s) * bend * 0.12 * h;
	return v;
}
