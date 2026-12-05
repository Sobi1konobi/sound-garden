shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

// A glowing string that fades out as it climbs into the sky.
uniform vec4 color : source_color = vec4(1.0, 0.9, 0.62, 1.0);
uniform float energy = 2.0;
uniform float half_height = 40.0;
uniform float fade_from = 0.25;

varying float ly;

void vertex() {
	ly = VERTEX.y;
}

void fragment() {
	float t = clamp((ly + half_height) / (2.0 * half_height), 0.0, 1.0);
	float a = 1.0 - smoothstep(fade_from, 1.0, t);
	float shimmer = 0.75 + 0.25 * sin(TIME * 3.0 + ly * 0.6);
	ALBEDO = color.rgb * energy * shimmer;
	ALPHA = a * color.a;
}
