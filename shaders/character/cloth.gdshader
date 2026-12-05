shader_type spatial;
render_mode blend_mix, cull_disabled, diffuse_burley;

// Woven cloth: a plain/twill weave in object space that fades out when it
// would alias, soft fold shading, and a velvety sheen at grazing angles.
#include "res://shaders/noise.gdshaderinc"
#include "res://shaders/surface.gdshaderinc"

uniform vec3 cloth_color : source_color = vec3(0.3, 0.5, 0.6);
uniform float weave_scale = 230.0;
uniform float twill = 0.0;
uniform float sheen = 0.35;
uniform float translucency = 0.2;
uniform float fold_strength = 1.0;

varying vec3 lp;
varying vec3 ln;

void vertex() {
	lp = VERTEX;
	ln = NORMAL;
}

void fragment() {
	vec3 an = abs(ln);
	vec2 uv = an.x > max(an.y, an.z) ? lp.zy : (an.y > an.z ? lp.xz : lp.xy);
	vec2 w = uv * weave_scale;
	w.x += twill * w.y;
	float a = abs(sin(w.x * PI));
	float b = abs(sin(w.y * PI));
	float cell = mod(floor(w.x) + floor(w.y), 2.0);
	float weave = mix(a, b, cell);
	float fade = 1.0 - smoothstep(0.25, 0.9, max(fwidth(w.x), fwidth(w.y)));
	weave = mix(0.6, weave, fade);
	float slub = sg_noise(vec2(w.x * 0.08, uv.y * 30.0));
	float folds = sg_fbm(lp.xy * 7.0 + lp.z * 5.0);
	vec3 c = cloth_color * (0.84 + 0.22 * weave) * (0.95 + 0.08 * slub);
	c *= mix(1.0, 0.78 + 0.34 * folds, fold_strength);
	if (!FRONT_FACING) {
		c *= 0.7;
	}
	ALBEDO = c;
	ROUGHNESS = 0.88;
	SPECULAR = 0.25;
	RIM = sheen;
	RIM_TINT = 0.85;
	BACKLIGHT = c * translucency;
	NORMAL = sg_bump(weave * 0.0005 * fade + folds * 0.002 * fold_strength, NORMAL, VERTEX);
}
