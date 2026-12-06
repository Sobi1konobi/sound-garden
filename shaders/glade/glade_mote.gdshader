// Pollen motes and fireflies: soft camera-facing dots that glow.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

uniform float energy = 2.0;
uniform float flicker = 0.0;

varying float twinkle;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(
			vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
			vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
			vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
			vec4(0.0, 0.0, 0.0, 1.0));
	float ph = INSTANCE_CUSTOM.y * 37.0 + MODEL_MATRIX[3].x * 3.1;
	twinkle = mix(1.0, 0.35 + 0.65 * pow(sin(TIME * 2.3 + ph) * 0.5 + 0.5, 3.0), flicker);
}

void fragment() {
	float d = length(UV - 0.5) * 2.0;
	float a = pow(clamp(1.0 - d, 0.0, 1.0), 2.0);
	ALBEDO = COLOR.rgb * energy * twinkle * a * COLOR.a;
}
