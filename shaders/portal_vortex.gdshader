shader_type spatial;
// The Sky Lyre's portal: seven spiral arms in the colours of the scale,
// all turning in toward a bright core.
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec4 c0 : source_color = vec4(1.0, 0.3, 0.3, 1.0);
uniform vec4 c1 : source_color = vec4(1.0, 0.6, 0.2, 1.0);
uniform vec4 c2 : source_color = vec4(1.0, 0.9, 0.3, 1.0);
uniform vec4 c3 : source_color = vec4(0.4, 1.0, 0.4, 1.0);
uniform vec4 c4 : source_color = vec4(0.3, 0.8, 1.0, 1.0);
uniform vec4 c5 : source_color = vec4(0.4, 0.4, 1.0, 1.0);
uniform vec4 c6 : source_color = vec4(0.8, 0.4, 1.0, 1.0);
uniform float open_amount : hint_range(0.0, 1.0) = 1.0;
uniform float arms = 7.0;
uniform float twist = 5.5;
uniform float speed = 2.2;

vec3 note_col(int i) {
	if (i == 0) return c0.rgb;
	if (i == 1) return c1.rgb;
	if (i == 2) return c2.rgb;
	if (i == 3) return c3.rgb;
	if (i == 4) return c4.rgb;
	if (i == 5) return c5.rgb;
	return c6.rgb;
}

// smooth loop through the seven colours
vec3 palette(float x) {
	float y = fract(x) * 7.0;
	int i = int(floor(y));
	float f = smoothstep(0.0, 1.0, fract(y));
	return mix(note_col(i), note_col((i + 1) % 7), f);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	float lr = log(max(r, 0.015));
	// phase along the spiral; + speed * TIME moves the arms inward
	float phase = arms * a + twist * lr + TIME * speed;
	float band = 0.5 + 0.5 * sin(phase);
	band = smoothstep(0.3, 0.92, band);
	float fine = 0.5 + 0.5 * sin(phase * 3.0 + lr * 4.0);
	// each arm wears a note's colour, slowly cycling
	float hue = a / 6.2831853 + 0.18 * lr - TIME * 0.04;
	vec3 col = palette(hue);
	// deep twilight between the arms, so the colours stand out
	vec3 deep = vec3(0.06, 0.04, 0.15) + col * 0.14;
	vec3 rgb = mix(deep, col * (1.15 + fine * 0.25), band);
	// a bright pearly core and a glowing rim
	float core = exp(-r * r * 12.0);
	float rd = (r - 0.93) * 14.0;
	float rim = exp(-rd * rd);
	rgb += vec3(1.0, 0.97, 0.88) * core * 1.4;
	rgb += palette(hue + 0.5) * rim * 1.0;
	// open from the centre outward
	float reach = open_amount * 1.02;
	float edge = 1.0 - smoothstep(reach - 0.08, reach, r);
	float alpha = (0.9 + core * 0.3 + rim * 0.3) * edge;
	ALBEDO = rgb;
	ALPHA = clamp(alpha, 0.0, 1.0);
}
