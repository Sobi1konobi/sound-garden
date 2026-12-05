shader_type spatial;
render_mode blend_mix, cull_back, diffuse_burley;

// Wood: grain runs along `grain_axis` (object space). Optional planks cut
// across `plank_axis` with dark gaps. Knots, weathering and a light bump.
#include "res://shaders/noise.gdshaderinc"
#include "res://shaders/surface.gdshaderinc"

uniform vec3 wood_color : source_color = vec3(0.55, 0.38, 0.24);
uniform vec3 wood_dark : source_color = vec3(0.3, 0.2, 0.13);
uniform vec3 grain_axis = vec3(0.0, 1.0, 0.0);
uniform vec3 plank_axis = vec3(1.0, 0.0, 0.0);
uniform float plank_width = 0.0;
uniform float weathering = 0.3;

varying vec3 lp;
varying vec3 wn;

void vertex() {
	lp = VERTEX + (MODEL_MATRIX[3].xyz) * 0.37;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 g = normalize(grain_axis);
	float along = dot(lp, g);
	vec3 across3 = lp - g * along;
	float across = across3.x * 1.3 + across3.y * 1.7 + across3.z * 1.1;
	float warp = sg_noise(vec2(along * 0.6, across * 2.0)) * 2.5;
	// knots bend the grain around them
	vec2 kp = vec2(along * 1.5, across * 3.0);
	float knot = smoothstep(0.82, 0.95, sg_noise(kp * 0.9 + 4.0));
	float rings = sin((across * 22.0 + warp * 3.0 + knot * 6.0));
	float fine = sg_noise(vec2(along * 3.0, across * 60.0));
	float grain = rings * 0.5 + 0.5;
	vec3 c = mix(wood_dark, wood_color, 0.55 + 0.3 * grain * fine + 0.15 * fine);
	c = mix(c, wood_dark * 0.7, knot * 0.7);
	float h = grain * 0.004 + fine * 0.003 - knot * 0.004;
	if (plank_width > 0.0) {
		float pc = dot(lp, normalize(plank_axis)) / plank_width;
		float f = abs(fract(pc) - 0.5) * 2.0;
		float gap = smoothstep(0.93, 0.98, f);
		float id = sg_hash(vec2(floor(pc), 7.0));
		c *= 0.85 + 0.3 * id;
		c = mix(c, wood_dark * 0.25, gap);
		h -= gap * 0.01;
	}
	// sun-greyed weathering on exposed upward faces
	float weather = smoothstep(0.4, 0.8, sg_fbm(lp.xz * 1.3 + lp.y)) * weathering * (0.5 + 0.5 * max(wn.y, 0.0));
	c = mix(c, vec3(0.42, 0.4, 0.37) * (0.8 + 0.3 * fine), weather);
	NORMAL = sg_bump(h, NORMAL, VERTEX);
	ALBEDO = c;
	ROUGHNESS = 0.82;
	SPECULAR = 0.3;
}
