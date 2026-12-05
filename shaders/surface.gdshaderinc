// Shared surface helpers (needs noise.gdshaderinc first).

vec2 sg_hash2(vec2 p) {
	return fract(sin(vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)))) * 43758.5453);
}

// x = distance to the cell border, y = cell hash, z = distance to the centre
vec3 voronoi(vec2 p, float jitter) {
	vec2 ip = floor(p);
	vec2 fp = fract(p);
	vec2 best_cell = vec2(0.0);
	vec2 best_off = vec2(0.0);
	float d1 = 8.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 o = g + sg_hash2(ip + g) * jitter + (1.0 - jitter) * 0.5 - fp;
			float d = dot(o, o);
			if (d < d1) {
				d1 = d;
				best_off = o;
				best_cell = ip + g;
			}
		}
	}
	float edge = 8.0;
	for (int j = -2; j <= 2; j++) {
		for (int i = -2; i <= 2; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 cell = floor(best_cell - ip) + g;
			vec2 o = cell + sg_hash2(ip + cell) * jitter + (1.0 - jitter) * 0.5 - fp;
			vec2 diff = o - best_off;
			if (dot(diff, diff) > 0.00001) {
				edge = min(edge, dot(0.5 * (best_off + o), normalize(diff)));
			}
		}
	}
	return vec3(edge, sg_hash(best_cell), sqrt(d1));
}


// Bump a view-space normal by a height field using screen-space derivatives
// (no tangents needed). `pos` is the fragment's view-space position.
vec3 sg_bump(float h, vec3 n, vec3 pos) {
	vec3 dpdx = dFdx(pos);
	vec3 dpdy = dFdy(pos);
	float dhdx = dFdx(h);
	float dhdy = dFdy(h);
	vec3 r1 = cross(dpdy, n);
	vec3 r2 = cross(n, dpdx);
	float det = dot(dpdx, r1);
	vec3 grad = sign(det) * (dhdx * r1 + dhdy * r2);
	return normalize(abs(det) * n - grad);
}

// Grassy ground detail: returns a colour multiplier in rgb and a height in a.
vec4 sg_grass_ground(vec2 xz) {
	float mid = sg_fbm(xz * 0.31 + 3.7);
	vec2 sx = vec2(xz.x * 0.8 + xz.y * 0.6, xz.y * 0.8 - xz.x * 0.6);
	float streak = sg_noise(sx * vec2(14.0, 3.5)) * 0.6 + sg_noise(sx.yx * vec2(17.0, 4.0)) * 0.4;
	float tuft = smoothstep(0.35, 0.8, sg_noise(xz * 5.5 + mid * 2.0));
	vec3 m = vec3(0.86 + 0.28 * streak);
	m = mix(m, m * vec3(1.15, 1.08, 0.7), smoothstep(0.55, 0.8, mid) * 0.5);
	m = mix(m, m * vec3(0.7, 0.85, 0.8), smoothstep(0.45, 0.2, mid) * 0.45);
	m *= 0.9 + 0.22 * tuft;
	float hgt = (streak - 0.5) * 0.012 + tuft * 0.012;
	// clover in patches: little round leaves, darker green
	float clov = smoothstep(0.6, 0.74, sg_fbm(xz * 0.18 + 21.0));
	vec3 cv = voronoi(xz * 11.0, 0.9);
	float leaf = smoothstep(0.02, 0.12, cv.x);
	m = mix(m, vec3(0.75, 0.95, 0.7) * mix(0.55, 1.05, leaf) * (0.85 + 0.3 * cv.y), clov * 0.6);
	hgt += clov * leaf * 0.01;
	// fine grain up close
	float grain = sg_noise(xz * 24.0) * 0.6 + sg_noise(xz * 51.0) * 0.4;
	m *= 0.93 + 0.14 * grain;
	hgt += grain * 0.004;
	return vec4(m, hgt);
}
