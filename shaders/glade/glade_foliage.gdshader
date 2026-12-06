// Leaves, grass and ferns. Soft "puffy" normals from Blender give canopies
// one rounded volume of light; backlight makes them glow when the sun is
// behind them. Wind sways by the vertex colour's G (wind weight).
shader_type spatial;
render_mode cull_disabled, diffuse_burley;

#include "res://shaders/glade/glade_common.gdshaderinc"

uniform vec3 color_deep : source_color = vec3(0.10, 0.22, 0.10);
uniform vec3 color_lit : source_color = vec3(0.50, 0.68, 0.20);
uniform vec3 color_var : source_color = vec3(0.78, 0.72, 0.25);
uniform float variation : hint_range(0.0, 1.0) = 0.35;
uniform vec3 translucency : source_color = vec3(0.80, 0.95, 0.30);
uniform float backlight_amount : hint_range(0.0, 2.0) = 0.7;
uniform float ao_strength : hint_range(0.0, 1.0) = 1.0;
uniform float sheen : hint_range(0.0, 1.0) = 0.25;
// > 0: this is a tree's foliage, so bend with the trunk (same numbers as the bark)
uniform float tree_height = 0.0;
uniform float tree_bend = 0.25;
uniform float sway = 0.12;
uniform float flutter = 0.03;
uniform float flutter_speed = 4.0;

varying vec4 vcol;
varying vec3 wpos;

void vertex() {
	vcol = COLOR;
	vec3 origin = MODEL_MATRIX[3].xyz;
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = TIME;
	if (tree_height > 0.0) {
		VERTEX = glade_tree_bend(VERTEX, origin, tree_height, tree_bend, t);
	}
	float w = COLOR.g;
	float gust = glade_gust(wp, t);
	float ph = COLOR.b * 6.2831 + dot(wp, vec3(0.9, 0.5, 1.3));
	vec3 off = vec3(GLADE_WIND_DIR.x, 0.0, GLADE_WIND_DIR.y) * sway * w
			* (0.25 + gust * 1.1 + 0.25 * sin(t * 1.3 + ph * 0.3));
	off += vec3(sin(t * flutter_speed + ph), sin(t * flutter_speed * 1.3 + ph * 1.7) * 0.6,
			cos(t * flutter_speed * 0.9 + ph)) * flutter * w * (0.4 + gust);
	off.y -= length(off.xz) * 0.3 * w;
	VERTEX += inverse(mat3(MODEL_MATRIX)) * off;
	wpos = wp;
}

void fragment() {
	// keep the soft canopy normals on both sides of a leaf
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	float occl = vcol.r;
	vec3 c = mix(color_deep, color_lit, smoothstep(0.15, 1.0, occl));
	c = mix(c, color_var, vcol.b * vcol.b * variation);
	c *= 0.85 + 0.3 * sg_noise(wpos.xz * 0.25 + wpos.y * 0.2);
	ALBEDO = c;
	AO = mix(1.0, occl, ao_strength);
	AO_LIGHT_AFFECT = 0.35;
	ROUGHNESS = 0.6;
	SPECULAR = 0.35;
	BACKLIGHT = translucency * backlight_amount * (0.4 + 0.6 * occl);
	RIM = sheen;
	RIM_TINT = 0.6;
}
