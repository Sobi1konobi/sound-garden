// A plain soft material for the Music Seeker and mushroom stems: one colour,
// baked AO from the vertex colours, a little rim light and optional glow.
shader_type spatial;
render_mode diffuse_burley;

#include "res://shaders/glade/glade_common.gdshaderinc"

uniform vec3 albedo : source_color = vec3(0.8);
uniform float roughness : hint_range(0.0, 1.0) = 0.8;
uniform float translucent : hint_range(0.0, 1.0) = 0.0;
uniform float rim : hint_range(0.0, 1.0) = 0.3;
uniform float grain = 30.0;
uniform vec3 emission_color : source_color = vec3(0.0);
uniform float emission_energy = 0.0;

varying vec4 vcol;
varying vec3 opos;

void vertex() {
	vcol = COLOR;
	opos = VERTEX;
}

void fragment() {
	float n = gl_noise3(opos * grain);
	ALBEDO = albedo * (0.94 + 0.12 * n);
	AO = vcol.r;
	AO_LIGHT_AFFECT = 0.3;
	ROUGHNESS = roughness;
	RIM = rim;
	RIM_TINT = 0.6;
	BACKLIGHT = albedo * translucent;
	EMISSION = emission_color * emission_energy * vcol.a;
}
