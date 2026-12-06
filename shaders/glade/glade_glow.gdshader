// Note-coloured glow (songwood pods, the Seeker's crystal). It breathes
// slowly, like a held note. Vertex colour A masks where it glows.
shader_type spatial;
render_mode diffuse_burley;

#include "res://shaders/glade/glade_common.gdshaderinc"

uniform vec3 glow_color : source_color = vec3(1.0, 0.88, 0.32);
uniform vec3 body_color : source_color = vec3(1.0, 0.95, 0.8);
uniform float energy = 3.0;
uniform float pulse_speed = 0.8;
uniform float tree_height = 0.0;
uniform float tree_bend = 0.25;

varying vec4 vcol;
varying vec3 origin;

void vertex() {
	vcol = COLOR;
	origin = MODEL_MATRIX[3].xyz;
	if (tree_height > 0.0) {
		VERTEX = glade_tree_bend(VERTEX, origin, tree_height, tree_bend, TIME);
	}
}

void fragment() {
	float breathe = 0.75 + 0.25 * sin(TIME * pulse_speed + origin.x * 1.3 + origin.z * 0.7 + vcol.b * 6.28);
	ALBEDO = body_color * 0.4;
	EMISSION = glow_color * energy * breathe * vcol.a;
	ROUGHNESS = 0.3;
	BACKLIGHT = glow_color * 0.5;
}
