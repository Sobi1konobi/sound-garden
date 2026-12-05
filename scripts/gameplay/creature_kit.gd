extends RefCounted
## Shared modelling helpers for the creatures: smooth tubes and tapering
## curved spines, soft ellipsoids, petal/wing blades, and materials with a
## fine triplanar surface detail (bark, chitin, velvet, cap skin) so nothing
## reads as a flat or faceted box.

const ML := preload("res://scripts/world/mesh_lib.gd")
const FL := preload("res://scripts/world/flora.gd")

static var _detail_cache := {}


## A tube through `pts` with per-point radii (smooth, 16 sides by default).
static func tube(pts: Array[Vector3], radii: Array[float], segs: int = 14) -> ArrayMesh:
	var b := FL.Buf.new()
	FL.TreeGen.new().tube(b, pts, radii, segs)
	return b.to_mesh()


## Adds a tube into an existing buffer (for merging many parts into one mesh).
static func tube_into(b: FL.Buf, pts: Array[Vector3], radii: Array[float], segs: int = 10) -> void:
	FL.TreeGen.new().tube(b, pts, radii, segs)


## Points along a gentle curve from `a` heading `dir`, bending toward `bend`.
static func curve(a: Vector3, dir: Vector3, length: float, bend: Vector3, steps: int = 6) -> Array[Vector3]:
	var pts: Array[Vector3] = []
	for i in steps + 1:
		var t := float(i) / steps
		pts.append(a + dir.normalized() * length * t + bend * t * t)
	return pts


## Radii tapering from r0 to r1 (r1 ~0 closes the tip).
static func taper(n: int, r0: float, r1: float, power: float = 1.0) -> Array[float]:
	var out: Array[float] = []
	for i in n:
		var t := float(i) / maxf(n - 1, 1)
		out.append(lerpf(r0, r1, pow(t, power)))
	return out


## A curved thorn / claw / horn: a cone that bends as it goes.
static func thorn_into(b: FL.Buf, base: Vector3, dir: Vector3, length: float, r: float, bend: Vector3, steps: int = 5) -> void:
	var pts := curve(base, dir, length, bend, steps)
	tube_into(b, pts, taper(pts.size(), r, 0.002, 0.8), 7)


## Rounded shell segments, ears, wings: an ellipsoid with real curvature.
static func ellipsoid(rx: float, ry: float, rz: float, rings: int = 14, segs: int = 24) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r in rings:
		for s in segs:
			var quad := [Vector2i(r, s), Vector2i(r + 1, s), Vector2i(r + 1, s + 1), Vector2i(r, s), Vector2i(r + 1, s + 1), Vector2i(r, s + 1)]
			for q: Vector2i in quad:
				var phi := float(q.x) / rings * PI
				var th := float(q.y) / segs * TAU
				var d := Vector3(sin(phi) * cos(th), cos(phi), sin(phi) * sin(th))
				st.set_normal(Vector3(d.x / rx, d.y / ry, d.z / rz).normalized())
				st.set_uv(Vector2(float(q.y) / segs, float(q.x) / rings))
				st.add_vertex(Vector3(d.x * rx, d.y * ry, d.z * rz))
	return st.commit()


## A blade (leaf, petal, wing panel, feather) with a cupped cross-section.
## `c0`..`c1` colour from base to tip (alpha unused).
static func blade_into(b: FL.Buf, base: Vector3, dir: Vector3, face: Vector3, length: float, width: float, c0: Color, c1: Color, cup: float = 0.15, droop: float = 0.0, round_tip: float = 0.6) -> void:
	FL._leaf(b, base, dir, face, length, width, c0, c1, 6, cup, droop, round_tip)


## A surface material with fine triplanar relief.
##  kind: "bark" (bramble), "chitin" (glossy shell), "velvet" (moth fur),
##        "cap" (mushroom skin), "glass" (the shrike), "flesh" (soft parts)
static func mat(kind: String, color: Color, emission := Color(0, 0, 0), energy := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.uv1_triplanar = true
	m.normal_enabled = true
	m.normal_texture = _detail(kind)
	match kind:
		"bark":
			m.roughness = 0.88
			m.normal_scale = 1.2
			m.uv1_scale = Vector3(2.2, 2.2, 2.2)
		"chitin":
			m.roughness = 0.28
			m.metallic = 0.1
			m.normal_scale = 0.45
			m.uv1_scale = Vector3(3.0, 3.0, 3.0)
			m.clearcoat_enabled = true
			m.clearcoat = 0.6
			m.clearcoat_roughness = 0.2
		"velvet":
			m.roughness = 1.0
			m.normal_scale = 0.6
			m.uv1_scale = Vector3(6.0, 6.0, 6.0)
			m.rim_enabled = true
			m.rim = 0.9
			m.rim_tint = 0.7
		"cap":
			m.roughness = 0.55
			m.normal_scale = 0.35
			m.uv1_scale = Vector3(2.0, 2.0, 2.0)
			m.subsurf_scatter_enabled = true
			m.subsurf_scatter_strength = 0.35
		"glass":
			m.roughness = 0.18
			m.metallic = 0.25
			m.normal_scale = 0.25
			m.uv1_scale = Vector3(1.5, 1.5, 1.5)
			m.rim_enabled = true
			m.rim = 0.7
			m.rim_tint = 0.3
		_:
			m.roughness = 0.7
			m.normal_scale = 0.4
			m.uv1_scale = Vector3(3.0, 3.0, 3.0)
	if energy > 0.0:
		m.emission_enabled = true
		m.emission = emission
		m.emission_energy_multiplier = energy
	else:
		# enable so a hit flash can light it up
		m.emission_enabled = true
		m.emission = Color(1, 1, 1)
		m.emission_energy_multiplier = 0.0
	return m


## A soft glowing material (eyes, veins, spores).
static func glow(color: Color, energy: float = 3.0) -> StandardMaterial3D:
	var m := ML.emissive(color, energy)
	m.roughness = 0.2
	return m


static func _detail(kind: String) -> NoiseTexture2D:
	if _detail_cache.has(kind):
		return _detail_cache[kind]
	var n := FastNoiseLite.new()
	n.seed = kind.hash() & 0xffff
	var tex := NoiseTexture2D.new()
	tex.width = 256
	tex.height = 256
	tex.seamless = true
	tex.as_normal_map = true
	match kind:
		"bark":
			n.noise_type = FastNoiseLite.TYPE_CELLULAR
			n.frequency = 0.035
			n.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
			tex.bump_strength = 10.0
		"chitin":
			n.noise_type = FastNoiseLite.TYPE_CELLULAR
			n.frequency = 0.05
			n.cellular_return_type = FastNoiseLite.RETURN_DISTANCE
			tex.bump_strength = 4.0
		"velvet":
			n.noise_type = FastNoiseLite.TYPE_VALUE
			n.frequency = 0.4
			tex.bump_strength = 3.0
		"cap":
			n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
			n.frequency = 0.03
			n.fractal_octaves = 3
			tex.bump_strength = 4.0
		"glass":
			n.noise_type = FastNoiseLite.TYPE_CELLULAR
			n.frequency = 0.02
			n.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
			tex.bump_strength = 5.0
		_:
			n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
			n.frequency = 0.05
			tex.bump_strength = 3.0
	tex.noise = n
	_detail_cache[kind] = tex
	return tex


## A pair of eyes: glossy dark sclera socket, glowing iris, highlight.
## Returns the iris mesh instances (to recolor or hide) in an array.
static func eyes(parent: Node3D, centre: Vector3, spacing: float, size: float, iris_mat: Material, socket_col := Color(0.06, 0.04, 0.06)) -> Array[MeshInstance3D]:
	var irises: Array[MeshInstance3D] = []
	var socket_mat := ML.std(socket_col, 0.3)
	var hl := ML.emissive(Color(1, 1, 1), 2.0, true)
	for side: float in [-1.0, 1.0]:
		var p := centre + Vector3(side * spacing * 0.5, 0, 0)
		var sock := ML.mesh_instance(ellipsoid(size * 1.15, size * 1.0, size * 0.6, 10, 16), socket_mat, false)
		sock.position = p
		parent.add_child(sock)
		var iris := ML.mesh_instance(ellipsoid(size * 0.78, size * 0.78, size * 0.42, 10, 16), iris_mat, false)
		iris.position = p + Vector3(0, 0, -size * 0.3)
		parent.add_child(iris)
		irises.append(iris)
		var spec := ML.mesh_instance(ML.sphere(size * 0.17, 8, 6), hl, false)
		spec.position = p + Vector3(size * 0.3, size * 0.3, -size * 0.62)
		parent.add_child(spec)
	return irises
