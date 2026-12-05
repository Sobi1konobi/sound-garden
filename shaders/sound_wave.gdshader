shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

// An expanding ripple of sound drawn on a flat disc (UV 0..1 across it).
// `progress` runs 0 -> 1 over the wave's life.
#include "res://shaders/noise.gdshaderinc"

uniform vec3 color : source_color = vec3(1.0, 0.9, 0.6);
uniform float progress = 0.0;
uniform float energy = 2.5;
uniform float rays = 1.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float ang = atan(p.y, p.x);
	float front = mix(0.08, 0.98, sqrt(progress));
	float w = 0.025 + 0.05 * progress;
	float wobble = (sg_noise(vec2(ang * 3.0, progress * 4.0)) - 0.5) * 0.03;
	float ring = exp(-pow((r - front - wobble) / w, 2.0));
	float echo1 = exp(-pow((r - front * 0.78) / (w * 0.8), 2.0)) * 0.55;
	float echo2 = exp(-pow((r - front * 0.58) / (w * 0.6), 2.0)) * 0.3;
	float wash = smoothstep(front, 0.0, r) * 0.1;
	// faint "strings" radiating out behind the front
	float spokes = pow(abs(sin(ang * 14.0 + progress * 2.0)), 24.0) * smoothstep(front, front * 0.4, r) * 0.35 * rays;
	// glittering grains along the front
	float glitter = step(0.82, sg_noise(vec2(ang * 40.0, progress * 10.0))) * ring;
	float fade = (1.0 - progress) * (1.0 - progress * 0.3);
	float a = (ring + echo1 + echo2 + wash + spokes + glitter * 1.5) * fade * step(r, 1.0);
	ALBEDO = color * energy;
	ALPHA = clamp(a, 0.0, 1.0);
}
