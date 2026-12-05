shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

// The visible current of a wind stream: streaks racing along a tube.
uniform vec4 color : source_color = vec4(0.75, 1.0, 0.95, 1.0);
uniform float speed = 1.6;
uniform float energy = 0.7;
uniform float active = 1.0;

void fragment() {
	float along = UV.y;
	float around = UV.x * 6.2831;
	float streak = sin(along * 26.0 + TIME * speed * 9.0 + sin(around * 3.0) * 2.0);
	streak = smoothstep(0.55, 1.0, streak);
	float wisp = smoothstep(0.7, 1.0, sin(along * 9.0 + TIME * speed * 5.0 + around * 2.0));
	float rim = pow(1.0 - abs(dot(NORMAL, VIEW)), 1.6);
	float ends = smoothstep(0.0, 0.06, along) * smoothstep(1.0, 0.85, along);
	ALBEDO = color.rgb * energy;
	ALPHA = clamp((streak * 0.7 + wisp * 0.4 + 0.08) * (0.35 + rim) * ends * active, 0.0, 1.0);
}
