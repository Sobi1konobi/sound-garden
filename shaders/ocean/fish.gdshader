shader_type spatial;
render_mode blend_mix, cull_disabled, diffuse_burley;

// A school of fish, animated entirely on the GPU. Each instance's transform
// gives its place in the school (origin = school centre + offset); its
// custom data gives (orbit radius, angular speed, phase, bob).
uniform vec3 body_color : source_color = vec3(0.75, 0.85, 0.95);
uniform vec3 belly_color : source_color = vec3(0.95, 0.97, 1.0);
uniform vec3 glow_color : source_color = vec3(0.3, 0.9, 1.0);
uniform float glow = 0.4;

varying float vside;

void vertex() {
	vec4 cd = INSTANCE_CUSTOM;
	float ang = cd.z + TIME * cd.y;
	vec3 off = vec3(cos(ang) * cd.x, sin(TIME * 0.6 + cd.z * 3.0) * cd.w, sin(ang) * cd.x);
	// heading along the orbit
	vec3 fwd = normalize(vec3(-sin(ang), 0.0, cos(ang)) * sign(cd.y));
	vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), fwd));
	// tail wiggle (the fish model points along +Z, tail at -Z)
	float wig = sin(TIME * 9.0 + cd.z * 11.0) * 0.18 * clamp(-VERTEX.z * 2.0, 0.0, 1.0);
	vec3 v = VERTEX + vec3(wig, 0.0, 0.0);
	vec3 local = right * v.x + vec3(0.0, 1.0, 0.0) * v.y + fwd * v.z;
	vec3 inst = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float s = length(MODEL_MATRIX[0].xyz);
	vec3 wp = inst + off + local * s;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(wp, 1.0)).xyz;
	NORMAL = normalize((inverse(MODEL_MATRIX) * vec4(right * NORMAL.x + vec3(0.0, 1.0, 0.0) * NORMAL.y + fwd * NORMAL.z, 0.0)).xyz);
	vside = VERTEX.y;
}

void fragment() {
	ALBEDO = mix(belly_color, body_color, smoothstep(-0.02, 0.04, vside));
	ROUGHNESS = 0.35;
	METALLIC = 0.2;
	EMISSION = glow_color * glow * 0.3;
}
