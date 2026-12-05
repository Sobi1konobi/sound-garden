shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

// A soft rainbow: colour by distance from the torus centre.
uniform float alpha = 0.4;
uniform float inner = 150.0;
uniform float outer = 165.0;

varying float rad;

void vertex() {
	rad = length(VERTEX.xz);
}

void fragment() {
	float t = clamp((rad - inner) / (outer - inner), 0.0, 1.0);
	vec3 c = 0.5 + 0.5 * cos(6.2831 * (vec3(0.0, 0.33, 0.67) + t * 0.85 + 0.55));
	float edge = smoothstep(0.0, 0.25, t) * smoothstep(1.0, 0.75, t);
	ALBEDO = c;
	ALPHA = alpha * edge;
}
