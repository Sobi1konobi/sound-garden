shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled, fog_disabled;

// A shaft of sunlight slanting down through the water: a soft vertical band
// that fades at its edges and toward the sea floor, and breathes slowly.
uniform vec3 color : source_color = vec3(0.55, 0.9, 1.0);
uniform float strength = 0.14;
uniform float seed = 0.0;

void vertex() {
	// face the camera around the shaft's own long axis
	vec3 axis = normalize(MODEL_MATRIX[1].xyz);
	vec3 to_cam = normalize(CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz);
	vec3 side = normalize(cross(axis, to_cam));
	float w = length(MODEL_MATRIX[0].xyz);
	vec3 wp = MODEL_MATRIX[3].xyz + side * VERTEX.x * w + MODEL_MATRIX[1].xyz * VERTEX.y;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(wp, 1.0);
}

global uniform float night;

void fragment() {
	float edge = max(sin(clamp(UV.x, 0.0, 1.0) * 3.14159), 0.0);
	edge = edge * edge * sqrt(edge);
	float along = smoothstep(1.0, 0.75, UV.y) * smoothstep(0.0, 0.55, UV.y);
	float breathe = 0.65 + 0.35 * sin(TIME * 0.4 + seed * 7.0) * sin(TIME * 0.23 + seed * 3.0);
	float fade = clamp(length(VERTEX) * 0.02, 0.0, 1.0);
	ALBEDO = max(color * edge * along * strength * breathe * fade, vec3(0.0)) * (1.0 - night * 0.85);
}
