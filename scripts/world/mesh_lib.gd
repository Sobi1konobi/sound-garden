extends RefCounted
## Procedural meshes and shared materials for Sound Garden.
## Everything visual in the game is built from code, so there are no
## external model files to import.

static var _shader_cache: Dictionary = {}
static var _mat_cache: Dictionary = {}


# ================================================================ materials

static func shader(path: String) -> Shader:
	if not _shader_cache.has(path):
		_shader_cache[path] = load(path)
	return _shader_cache[path]


static func shader_mat(path: String, params: Dictionary = {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader(path)
	for k in params.keys():
		m.set_shader_parameter(k, params[k])
	return m


static func std(color: Color, roughness: float = 0.85, metallic: float = 0.0) -> StandardMaterial3D:
	var key := "std_%s_%.2f_%.2f" % [color.to_html(), roughness, metallic]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	_mat_cache[key] = m
	return m


static func emissive(color: Color, energy: float = 2.0, unshaded: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m


static func vertex_color_mat(roughness: float = 0.85, cull_off: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = roughness
	if cull_off:
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


static func rock_mat(moss: float = 0.55, stone: Color = Color(0.47, 0.48, 0.44)) -> ShaderMaterial:
	return shader_mat("res://shaders/rock.gdshader", {"moss_amount": moss, "stone_color": stone})


# ================================================================ helpers

static func mesh_instance(mesh: Mesh, mat: Material = null, shadows: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	if mat != null:
		mi.material_override = mat
	if not shadows:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


static func box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b


static func cylinder(top_r: float, bottom_r: float, h: float, segments: int = 16) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top_r
	c.bottom_radius = bottom_r
	c.height = h
	c.radial_segments = segments
	c.rings = 2
	return c


static func sphere(r: float, segs: int = 24, rings: int = 12) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = segs
	s.rings = rings
	return s


static func capsule(r: float, h: float) -> CapsuleMesh:
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = h
	c.radial_segments = 16
	c.rings = 6
	return c


static func torus(inner: float, outer: float) -> TorusMesh:
	var t := TorusMesh.new()
	t.inner_radius = inner
	t.outer_radius = outer
	t.rings = 24
	t.ring_segments = 10
	return t


# ================================================================ organic shapes

## A sphere whose surface is pushed in and out by noise: used for tree
## canopies, bushes, boulders and clouds.
static func lumpy_blob(radius: float, seed_value: int, bumpiness: float = 0.28, rings: int = 14, segs: int = 22, squash: float = 1.0) -> ArrayMesh:
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = 1.3
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var verts: Array[Vector3] = []
	for r in rings + 1:
		var v := float(r) / rings
		var phi := v * PI
		for s in segs + 1:
			var u := float(s) / segs
			var theta := u * TAU
			var dir := Vector3(sin(phi) * cos(theta), cos(phi), sin(phi) * sin(theta))
			var sample_dir := dir
			if s == segs:
				sample_dir = Vector3(sin(phi), cos(phi), 0.0)
			var n := noise.get_noise_3dv(sample_dir * 1.6)
			var n2 := noise.get_noise_3dv(sample_dir * 4.0) * 0.35
			var rr := radius * (1.0 + (n + n2) * bumpiness)
			var p := dir * rr
			p.y *= squash
			verts.append(p)
	for r in rings:
		for s in segs:
			var a := r * (segs + 1) + s
			var b := a + segs + 1
			st.add_vertex(verts[a])
			st.add_vertex(verts[b])
			st.add_vertex(verts[a + 1])
			st.add_vertex(verts[a + 1])
			st.add_vertex(verts[b])
			st.add_vertex(verts[b + 1])
	st.generate_normals()
	return st.commit()


## Several blobs merged into one canopy mesh, like the soft stylized
## trees in the reference art.
static func canopy(radius: float, seed_value: int, blobs: int = 5) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in blobs:
		var r := radius * rng.randf_range(0.55, 0.85)
		var offset := Vector3(rng.randf_range(-0.6, 0.6), rng.randf_range(-0.25, 0.45), rng.randf_range(-0.6, 0.6)) * radius
		if i == 0:
			r = radius * 0.9
			offset = Vector3.ZERO
		var blob := lumpy_blob(r, seed_value * 13 + i, 0.22, 10, 16, 0.82)
		var xf := Transform3D(Basis(), offset)
		st.append_from(blob, 0, xf)
	st.generate_normals()
	return st.commit()


## A trunk that tapers and leans, with a slight S-curve.
static func trunk(height: float, r0: float, r1: float, bend: Vector2, seed_value: int, segs: int = 10, rings: int = 8) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var verts: Array[Vector3] = []
	for r in rings + 1:
		var v := float(r) / rings
		var radius := lerpf(r0, r1, pow(v, 0.8))
		# flare at the base
		radius *= 1.0 + 0.6 * pow(1.0 - v, 6.0)
		var center := Vector3(bend.x * v * v + sin(v * PI) * bend.y * 0.3, v * height, bend.y * v * v)
		for s in segs + 1:
			var ang := float(s) / segs * TAU
			var wobble := 1.0 + 0.08 * sin(ang * 3.0 + seed_value) + 0.05 * sin(ang * 7.0 + v * 5.0)
			verts.append(center + Vector3(cos(ang), 0.0, sin(ang)) * radius * wobble)
	for r in rings:
		for s in segs:
			var a := r * (segs + 1) + s
			var b := a + segs + 1
			st.add_vertex(verts[a])
			st.add_vertex(verts[a + 1])
			st.add_vertex(verts[b])
			st.add_vertex(verts[a + 1])
			st.add_vertex(verts[b + 1])
			st.add_vertex(verts[b])
	st.generate_normals()
	return st.commit()


## A tapered tube from `a` to `b`: used for branches and arching roots.
static func limb(a: Vector3, b: Vector3, r0: float, r1: float, sag: float = 0.0, segs: int = 8, rings: int = 6) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var verts: Array[Vector3] = []
	for r in rings + 1:
		var v := float(r) / rings
		var center := a.lerp(b, v) + Vector3(0.0, sin(v * PI) * sag, 0.0)
		var next := a.lerp(b, minf(v + 0.05, 1.0)) + Vector3(0.0, sin(minf(v + 0.05, 1.0) * PI) * sag, 0.0)
		var prev := a.lerp(b, maxf(v - 0.05, 0.0)) + Vector3(0.0, sin(maxf(v - 0.05, 0.0) * PI) * sag, 0.0)
		var fwd := (next - prev).normalized()
		var side := fwd.cross(Vector3.UP)
		if side.length() < 0.01:
			side = fwd.cross(Vector3.RIGHT)
		side = side.normalized()
		var up := side.cross(fwd).normalized()
		var radius := lerpf(r0, r1, v)
		for s in segs + 1:
			var ang := float(s) / segs * TAU
			verts.append(center + (side * cos(ang) + up * sin(ang)) * radius)
	for r in rings:
		for s in segs:
			var i0 := r * (segs + 1) + s
			var i1 := i0 + segs + 1
			st.add_vertex(verts[i0])
			st.add_vertex(verts[i0 + 1])
			st.add_vertex(verts[i1])
			st.add_vertex(verts[i0 + 1])
			st.add_vertex(verts[i1 + 1])
			st.add_vertex(verts[i1])
	st.generate_normals()
	return st.commit()


# ================================================================ small plants

static func grass_clump(seed_value: int, blades: int = 9) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in blades:
		var ang := rng.randf() * TAU
		var dist := rng.randf() * 0.35
		var base := Vector3(cos(ang) * dist, 0.0, sin(ang) * dist)
		var h := rng.randf_range(0.35, 0.75)
		var w := rng.randf_range(0.035, 0.06)
		var face := rng.randf() * TAU
		var side := Vector3(cos(face), 0.0, sin(face)) * w
		var lean := Vector3(cos(ang), 0.0, sin(ang)) * h * rng.randf_range(0.1, 0.35)
		var mid := base + Vector3(0, h * 0.55, 0) + lean * 0.4
		var tip := base + Vector3(0, h, 0) + lean
		st.add_vertex(base - side)
		st.add_vertex(base + side)
		st.add_vertex(mid + side * 0.7)
		st.add_vertex(base - side)
		st.add_vertex(mid + side * 0.7)
		st.add_vertex(mid - side * 0.7)
		st.add_vertex(mid - side * 0.7)
		st.add_vertex(mid + side * 0.7)
		st.add_vertex(tip)
	st.generate_normals()
	return st.commit()


## A small five-petal wildflower; petals are colored by the instance color.
static func wildflower() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stem_top := Vector3(0, 0.38, 0)
	var green := Color(0.25, 0.45, 0.2)
	# stem (two crossed thin quads)
	for k in 2:
		var side := Vector3(0.012, 0, 0) if k == 0 else Vector3(0, 0, 0.012)
		st.set_color(green)
		st.add_vertex(-side)
		st.add_vertex(side)
		st.add_vertex(stem_top + side)
		st.add_vertex(-side)
		st.add_vertex(stem_top + side)
		st.add_vertex(stem_top - side)
	# petals
	for i in 5:
		var ang := float(i) / 5.0 * TAU
		var dir := Vector3(cos(ang), 0.25, sin(ang))
		var perp := Vector3(-sin(ang), 0, cos(ang)) * 0.05
		var tip := stem_top + dir * 0.13
		st.set_color(Color(1, 1, 1))
		st.add_vertex(stem_top)
		st.add_vertex(stem_top + dir * 0.06 + perp)
		st.add_vertex(tip)
		st.add_vertex(stem_top)
		st.add_vertex(tip)
		st.add_vertex(stem_top + dir * 0.06 - perp)
	# golden center
	var c := Color(1.0, 0.85, 0.3)
	for i in 6:
		var a0 := float(i) / 6.0 * TAU
		var a1 := float(i + 1) / 6.0 * TAU
		st.set_color(c)
		st.add_vertex(stem_top + Vector3(0, 0.035, 0))
		st.add_vertex(stem_top + Vector3(cos(a1), 0.4, sin(a1)) * 0.03)
		st.add_vertex(stem_top + Vector3(cos(a0), 0.4, sin(a0)) * 0.03)
	st.generate_normals()
	return st.commit()


## A glowing mushroom cluster. Vertex alpha marks the glowing caps.
static func mushroom_cluster(seed_value: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count := rng.randi_range(2, 5)
	for m in count:
		var base := Vector3(rng.randf_range(-0.3, 0.3), 0, rng.randf_range(-0.3, 0.3))
		var h := rng.randf_range(0.18, 0.55)
		var cap_r := h * rng.randf_range(0.45, 0.7)
		var stem_r := cap_r * 0.22
		var segs := 10
		# stem
		for s in segs:
			var a0 := float(s) / segs * TAU
			var a1 := float(s + 1) / segs * TAU
			var p0 := base + Vector3(cos(a0), 0, sin(a0)) * stem_r
			var p1 := base + Vector3(cos(a1), 0, sin(a1)) * stem_r
			var up := Vector3(0, h, 0)
			st.set_color(Color(0.85, 0.9, 0.95, 0.25))
			st.add_vertex(p0)
			st.add_vertex(p1 + up)
			st.add_vertex(p1)
			st.add_vertex(p0)
			st.add_vertex(p0 + up)
			st.add_vertex(p1 + up)
		# cap (dome)
		var top := base + Vector3(0, h + cap_r * 0.55, 0)
		var rim_y := h
		for s in segs:
			var a0 := float(s) / segs * TAU
			var a1 := float(s + 1) / segs * TAU
			var r0 := base + Vector3(cos(a0) * cap_r, rim_y, sin(a0) * cap_r)
			var r1 := base + Vector3(cos(a1) * cap_r, rim_y, sin(a1) * cap_r)
			var m0 := base + Vector3(cos(a0) * cap_r * 0.7, rim_y + cap_r * 0.4, sin(a0) * cap_r * 0.7)
			var m1 := base + Vector3(cos(a1) * cap_r * 0.7, rim_y + cap_r * 0.4, sin(a1) * cap_r * 0.7)
			st.set_color(Color(0.45, 0.75, 1.0, 1.0))
			st.add_vertex(r0)
			st.add_vertex(m1)
			st.add_vertex(r1)
			st.add_vertex(r0)
			st.add_vertex(m0)
			st.add_vertex(m1)
			st.add_vertex(m0)
			st.add_vertex(top)
			st.add_vertex(m1)
			# underside
			st.set_color(Color(0.3, 0.5, 0.7, 0.6))
			st.add_vertex(r0)
			st.add_vertex(r1)
			st.add_vertex(base + Vector3(0, rim_y + 0.01, 0))
	st.generate_normals()
	return st.commit()


## A fern: arching fronds made of narrow strips.
static func fern(seed_value: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var fronds := rng.randi_range(6, 9)
	for f in fronds:
		var ang := float(f) / fronds * TAU + rng.randf_range(-0.2, 0.2)
		var dir := Vector3(cos(ang), 0, sin(ang))
		var side := Vector3(-sin(ang), 0, cos(ang))
		var length := rng.randf_range(0.7, 1.1)
		var steps := 6
		var prev_c := Vector3.ZERO
		var prev_w := 0.02
		for i in range(1, steps + 1):
			var t := float(i) / steps
			var c := dir * length * t + Vector3(0, sin(t * PI * 0.8) * length * 0.55, 0)
			var w := sin(t * PI) * 0.16 + 0.01
			var col := Color(0.2, 0.42, 0.16).lerp(Color(0.42, 0.62, 0.22), t)
			st.set_color(col)
			st.add_vertex(prev_c - side * prev_w)
			st.add_vertex(prev_c + side * prev_w)
			st.add_vertex(c + side * w)
			st.add_vertex(prev_c - side * prev_w)
			st.add_vertex(c + side * w)
			st.add_vertex(c - side * w)
			prev_c = c
			prev_w = w
	st.generate_normals()
	return st.commit()


## A small floating music-note glyph (head, stem, flag).
static func note_glyph(size: float = 1.0) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var head := sphere(0.22 * size, 16, 8)
	var head_xf := Transform3D(Basis().scaled(Vector3(1.3, 0.9, 0.8)).rotated(Vector3.FORWARD, 0.35), Vector3(0, 0, 0))
	st.append_from(head, 0, head_xf)
	var stem := cylinder(0.035 * size, 0.035 * size, 0.85 * size, 8)
	st.append_from(stem, 0, Transform3D(Basis(), Vector3(0.24 * size, 0.42 * size, 0)))
	var flag := box(Vector3(0.28, 0.08, 0.05) * size)
	st.append_from(flag, 0, Transform3D(Basis().rotated(Vector3.FORWARD, -0.6), Vector3(0.34 * size, 0.74 * size, 0)))
	st.generate_normals()
	return st.commit()


# ================================================================ strips

## A helical ribbon (the golden music staff around the Great Tree).
static func helix_ribbon(radius0: float, radius1: float, y0: float, y1: float, turns: float, width: float, steps: int = 220) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var prev_a := Vector3.ZERO
	var prev_b := Vector3.ZERO
	for i in steps + 1:
		var t := float(i) / steps
		var ang := t * turns * TAU
		var r := lerpf(radius0, radius1, t) + sin(t * 9.0) * 0.8
		var y := lerpf(y0, y1, t) + sin(t * 13.0) * 0.6
		var center := Vector3(cos(ang) * r, y, sin(ang) * r)
		var tilt := Vector3(cos(ang), 0, sin(ang)) * 0.35
		var a := center + (Vector3.UP + tilt).normalized() * width * 0.5
		var b := center - (Vector3.UP + tilt).normalized() * width * 0.5
		if i > 0:
			var u0 := float(i - 1) / steps
			var u1 := t
			st.set_uv(Vector2(u0, 0)); st.add_vertex(prev_a)
			st.set_uv(Vector2(u0, 1)); st.add_vertex(prev_b)
			st.set_uv(Vector2(u1, 1)); st.add_vertex(b)
			st.set_uv(Vector2(u0, 0)); st.add_vertex(prev_a)
			st.set_uv(Vector2(u1, 1)); st.add_vertex(b)
			st.set_uv(Vector2(u1, 0)); st.add_vertex(a)
		prev_a = a
		prev_b = b
	st.generate_normals()
	return st.commit()


## A strip of quads through a list of points (waterfalls follow the cliff).
## UV.x runs across the strip, UV.y runs along it.
static func strip(points: Array[Vector3], width: float, side_dir: Vector3) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var side := side_dir.normalized() * width * 0.5
	var count := points.size()
	for i in range(1, count):
		var v0 := float(i - 1) / (count - 1)
		var v1 := float(i) / (count - 1)
		var p0 := points[i - 1]
		var p1 := points[i]
		var w0 := side * (1.0 + v0 * 0.35)
		var w1 := side * (1.0 + v1 * 0.35)
		st.set_uv(Vector2(0, v0)); st.add_vertex(p0 - w0)
		st.set_uv(Vector2(1, v0)); st.add_vertex(p0 + w0)
		st.set_uv(Vector2(1, v1)); st.add_vertex(p1 + w1)
		st.set_uv(Vector2(0, v0)); st.add_vertex(p0 - w0)
		st.set_uv(Vector2(1, v1)); st.add_vertex(p1 + w1)
		st.set_uv(Vector2(0, v1)); st.add_vertex(p1 - w1)
	st.generate_normals()
	return st.commit()


## A falling sheet of water along `points` (top to bottom), bowed gently
## outward and widening as it falls. UV = (across 0..1, along 0..1) and
## UV2 = (width in metres, length in metres) so the shader can keep the
## streaks at a constant size.
static func fall_sheet(points: Array[Vector3], width: float, side_dir: Vector3, widen: float = 0.4, bow: float = 0.3, cols: int = 10) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var side := side_dir.normalized()
	var out := Vector3(side.z, 0.0, -side.x)
	var n := points.size()
	var lens: Array[float] = [0.0]
	var total := 0.0
	for i in range(1, n):
		total += points[i].distance_to(points[i - 1])
		lens.append(total)
	total = maxf(total, 0.01)
	var w_avg := width * (1.0 + widen * 0.5)
	for i in n - 1:
		for c in cols:
			var corners: Array[Vector2i] = [Vector2i(i, c), Vector2i(i, c + 1), Vector2i(i + 1, c + 1), Vector2i(i, c), Vector2i(i + 1, c + 1), Vector2i(i + 1, c)]
			for q in corners:
				var t := lens[q.x] / total
				var u := float(q.y) / cols
				var uu := u * 2.0 - 1.0
				var hw := width * 0.5 * (1.0 + widen * t)
				var pos := points[q.x] + side * uu * hw + out * bow * (1.0 - uu * uu) * hw * 0.35
				st.set_uv(Vector2(u, t))
				st.set_uv2(Vector2(w_avg, total))
				st.add_vertex(pos)
	st.generate_normals()
	st.generate_tangents()
	return st.commit()


## A flat disc with UVs (wind platforms, rune circles).
static func disc(radius: float, segs: int = 32) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in segs:
		var a0 := float(i) / segs * TAU
		var a1 := float(i + 1) / segs * TAU
		var p0 := Vector3(cos(a0), 0, sin(a0)) * radius
		var p1 := Vector3(cos(a1), 0, sin(a1)) * radius
		st.set_uv(Vector2(0.5, 0.5)); st.add_vertex(Vector3.ZERO)
		st.set_uv(Vector2(0.5 + cos(a1) * 0.5, 0.5 + sin(a1) * 0.5)); st.add_vertex(p1)
		st.set_uv(Vector2(0.5 + cos(a0) * 0.5, 0.5 + sin(a0) * 0.5)); st.add_vertex(p0)
	st.generate_normals()
	return st.commit()


## A surface of revolution around the Y axis. `profile` lists
## Vector2(radius, y) from bottom to top. `z_scale` flattens front-to-back.
static func lathe(profile: Array, segs: int = 24, z_scale: float = 1.0) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var verts: Array[Vector3] = []
	var rings := profile.size()
	for r in rings:
		var pr: Vector2 = profile[r]
		for s in segs + 1:
			var ang := float(s) / segs * TAU
			verts.append(Vector3(cos(ang) * pr.x, pr.y, sin(ang) * pr.x * z_scale))
	for r in rings - 1:
		for s in segs:
			var a := r * (segs + 1) + s
			var b := a + segs + 1
			st.add_vertex(verts[a])
			st.add_vertex(verts[a + 1])
			st.add_vertex(verts[b])
			st.add_vertex(verts[a + 1])
			st.add_vertex(verts[b + 1])
			st.add_vertex(verts[b])
	st.generate_normals()
	return st.commit()


## A curved cloth sheet wrapped around the back (+Z) of a body: used for capes.
## Width is in radians around the body; it widens and swings out toward the hem.
static func cape_sheet(top_y: float, length: float, r_top: float, r_bottom: float, half_angle: float, cols: int = 12, rows: int = 10) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts: Array[Vector3] = []
	for j in rows + 1:
		var v := float(j) / rows
		var r := lerpf(r_top, r_bottom, v)
		var ha := half_angle * (0.75 + 0.35 * v)
		for i in cols + 1:
			var u := float(i) / cols
			var ang := lerpf(-ha, ha, u)
			var ripple := sin(u * PI * 5.0) * 0.012 * v
			pts.append(Vector3(sin(ang) * (r + ripple), top_y - v * length, cos(ang) * (r + ripple)))
	for j in rows:
		for i in cols:
			var a := j * (cols + 1) + i
			var b := a + cols + 1
			st.set_uv(Vector2(float(i) / cols, float(j) / rows))
			st.add_vertex(pts[a])
			st.add_vertex(pts[b])
			st.add_vertex(pts[a + 1])
			st.add_vertex(pts[a + 1])
			st.add_vertex(pts[b])
			st.add_vertex(pts[b + 1])
	st.generate_normals()
	return st.commit()


## A vertical quad facing +Z with full UVs.
static func quad(w: float, h: float) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2(w, h)
	return q


## An open tube along +Y from y=0 to y=length, with UV.x around and UV.y along.
static func tube(length: float, radius: float, segs: int = 16, rings: int = 12) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r in rings:
		var v0 := float(r) / rings
		var v1 := float(r + 1) / rings
		for s in segs:
			var u0 := float(s) / segs
			var u1 := float(s + 1) / segs
			var a0 := u0 * TAU
			var a1 := u1 * TAU
			var p00 := Vector3(cos(a0) * radius, v0 * length, sin(a0) * radius)
			var p10 := Vector3(cos(a1) * radius, v0 * length, sin(a1) * radius)
			var p01 := Vector3(cos(a0) * radius, v1 * length, sin(a0) * radius)
			var p11 := Vector3(cos(a1) * radius, v1 * length, sin(a1) * radius)
			st.set_uv(Vector2(u0, v0)); st.add_vertex(p00)
			st.set_uv(Vector2(u1, v0)); st.add_vertex(p10)
			st.set_uv(Vector2(u1, v1)); st.add_vertex(p11)
			st.set_uv(Vector2(u0, v0)); st.add_vertex(p00)
			st.set_uv(Vector2(u1, v1)); st.add_vertex(p11)
			st.set_uv(Vector2(u0, v1)); st.add_vertex(p01)
	st.generate_normals()
	return st.commit()


## A thin cylinder stretched between two points.
static func segment(a: Vector3, b: Vector3, radius: float, mat: Material, segs: int = 6) -> MeshInstance3D:
	var seg_len := a.distance_to(b)
	var mi := mesh_instance(cylinder(radius, radius, maxf(seg_len, 0.001), segs), mat, false)
	mi.position = (a + b) * 0.5
	mi.basis = up_to(b - a)
	return mi


## A basis whose +Y axis points along `dir`.
static func up_to(dir: Vector3) -> Basis:
	var d := dir.normalized()
	if d.length() < 0.001:
		return Basis()
	if d.dot(Vector3.UP) < -0.999:
		return Basis(Vector3.RIGHT, PI)
	if d.dot(Vector3.UP) > 0.999:
		return Basis()
	return Basis(Quaternion(Vector3.UP, d))



## Makes a mesh instance solid: a static body with the exact shape of its
## mesh (concave), added next to it under the same parent. The mesh's turn
## and scale are baked into the shape (physics doesn't like scaled shapes).
## Use for props the traveler should bump into or stand on.
static func make_solid(mi: MeshInstance3D, layer: int = 1) -> StaticBody3D:
	if mi == null or mi.mesh == null:
		return null
	var src := mi.mesh.get_faces()
	var b := mi.transform.basis
	var faces := PackedVector3Array()
	faces.resize(src.size())
	for i in src.size():
		faces[i] = b * src[i]
	var sh := ConcavePolygonShape3D.new()
	sh.set_faces(faces)
	return _solid_body(mi, sh, layer)


## A simpler solid: the mesh's convex hull (cheap, good for rocks and posts).
static func make_solid_convex(mi: MeshInstance3D, layer: int = 1) -> StaticBody3D:
	if mi == null or mi.mesh == null:
		return null
	var hull := mi.mesh.create_convex_shape(true, true) as ConvexPolygonShape3D
	var b := mi.transform.basis
	var pts := PackedVector3Array()
	pts.resize(hull.points.size())
	for i in hull.points.size():
		pts[i] = b * hull.points[i]
	var sh := ConvexPolygonShape3D.new()
	sh.points = pts
	return _solid_body(mi, sh, layer)


static func _solid_body(mi: MeshInstance3D, sh: Shape3D, layer: int) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	cs.shape = sh
	body.add_child(cs)
	var parent := mi.get_parent()
	if parent != null:
		body.position = mi.position
		parent.add_child(body)
	else:
		# not in a tree yet: ride along as a child, undoing its turn and scale
		body.transform = Transform3D(mi.transform.basis.inverse(), Vector3.ZERO)
		mi.add_child(body)
	return body
