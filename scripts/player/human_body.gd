extends RefCounted
## Builds the Traveler's human body from human_body_data.gd: decodes the
## mesh, shapes it for the chosen body type, splits it into skin and clothes
## by region, and makes a hair cap that fits the skull exactly.
##
## Everything is in the rig's rest space (metres, +Y up, facing -Z, feet on
## y = 0, arms hanging). Skeleton bones follow the order in D.RIG.

const D := preload("res://scripts/player/human_body_data.gd")

static var _c := {}


static func _b64(text: String) -> PackedByteArray:
	return Marshalls.base64_to_raw(text)


## Every vertex's rest position for the body type (0 female, 1 male).
static func shaped(body: int) -> PackedVector3Array:
	var key := "pos%d" % body
	if _c.has(key):
		return _c[key]
	var f := _b64(D.POS_0 if body == 0 else D.POS_1).to_float32_array()
	var out := PackedVector3Array()
	out.resize(D.VERTS)
	for i in D.VERTS:
		out[i] = Vector3(f[i * 3], f[i * 3 + 1], f[i * 3 + 2])
	_c[key] = out
	return out


static func normals(body: int) -> PackedVector3Array:
	var key := "nrm%d" % body
	if _c.has(key):
		return _c[key]
	var raw := _b64(D.NRM_0 if body == 0 else D.NRM_1)
	var out := PackedVector3Array()
	out.resize(D.VERTS)
	for i in D.VERTS:
		out[i] = Vector3(raw.decode_s8(i * 3), raw.decode_s8(i * 3 + 1), raw.decode_s8(i * 3 + 2)).normalized()
	_c[key] = out
	return out


static func _indices() -> PackedInt32Array:
	if not _c.has("idx"):
		_c["idx"] = _b64(D.IDX).to_int32_array()
	return _c["idx"]


static func _zones() -> PackedByteArray:
	if not _c.has("zone"):
		_c["zone"] = _b64(D.ZONE)
	return _c["zone"]


static func _skin_arrays() -> Array:
	if not _c.has("skin"):
		var bones := _b64(D.BONES)
		var wts := _b64(D.WEIGHTS)
		var bb := PackedInt32Array()
		var ww := PackedFloat32Array()
		bb.resize(D.VERTS * 4)
		ww.resize(D.VERTS * 4)
		for i in D.VERTS * 4:
			bb[i] = bones[i]
			ww[i] = float(wts[i]) / 255.0
		_c["skin"] = [bb, ww]
	return _c["skin"]


## The joints, shaped for the body type.
static func joints(body: int) -> Dictionary:
	return D.JOINTS_0 if body == 0 else D.JOINTS_1


## A cross-section of the body (belt, sleeve, boot top...) for the body type:
## {"c": centre, "rx", "rz"}.
static func ring(name: String, body: int) -> Dictionary:
	return (D.RINGS_0 if body == 0 else D.RINGS_1)[name]


## The body's vertices pushed `infl` out along their normals (cloth stands
## a little proud of the skin).
static func _inflated(body: int, infl: float) -> PackedVector3Array:
	var key := "infl%d_%.4f" % [body, infl]
	if _c.has(key):
		return _c[key]
	var P := shaped(body)
	if infl == 0.0:
		return P
	var N := normals(body)
	var out := PackedVector3Array()
	out.resize(D.VERTS)
	for i in D.VERTS:
		out[i] = P[i] + N[i] * infl
	_c[key] = out
	return out


## Each region's triangles (index lists), sorted out in one pass.
static func _zone_tris() -> Array:
	if not _c.has("zone_tris"):
		var lists := []
		for z in D.ZONES.size():
			lists.append([])
		var idx := _indices()
		var zone := _zones()
		for t in D.TRIS:
			var list: Array = lists[zone[t]]
			list.append(idx[t * 3])
			list.append(idx[t * 3 + 1])
			list.append(idx[t * 3 + 2])
		var packed := []
		for list in lists:
			packed.append(PackedInt32Array(list))
		_c["zone_tris"] = packed
	return _c["zone_tris"]


## The triangles (as an index list) whose region is one of `zone_ids`.
static func _tris_for(zone_ids: Array) -> PackedInt32Array:
	zone_ids.sort()
	var key := "tris" + str(zone_ids)
	if _c.has(key):
		return _c[key]
	var lists := _zone_tris()
	var out := PackedInt32Array()
	for z in zone_ids:
		out.append_array(lists[int(z)])
	_c[key] = out
	return out


## Works out everything the body needs (on a background thread while the
## world loads), so building the Traveler later doesn't stall a frame.
static func prewarm(body: int) -> void:
	shaped(body)
	normals(body)
	_skin_arrays()
	_zone_tris()
	for infl in [0.004, 0.006, 0.007, 0.011]:
		_inflated(body, infl)
	_tris_for([D.ZONES.find("head"), D.ZONES.find("neck")])


# ---------------------------------------------------------------- the body mesh

## The skinned body, one surface per material. `zone_mat` maps each zone
## name to [material, how far that surface stands off the skin].
static func body_mesh(body: int, zone_mat: Dictionary) -> ArrayMesh:
	var groups := {}       # material -> [inflate, zone ids]
	for zi in D.ZONES.size():
		var spec: Array = zone_mat.get(D.ZONES[zi], zone_mat.get("*"))
		var mat: Material = spec[0]
		if not groups.has(mat):
			groups[mat] = [float(spec[1]), []]
		(groups[mat][1] as Array).append(zi)
	var skin := _skin_arrays()
	var N := normals(body)
	var mesh := ArrayMesh.new()
	for mat in groups:
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = _inflated(body, groups[mat][0])
		arr[Mesh.ARRAY_NORMAL] = N
		arr[Mesh.ARRAY_BONES] = skin[0]
		arr[Mesh.ARRAY_WEIGHTS] = skin[1]
		arr[Mesh.ARRAY_INDEX] = _tris_for(groups[mat][1])
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		mesh.surface_set_material(mesh.get_surface_count() - 1, mat)
	mesh.custom_aabb = AABB(Vector3(-1.2, -0.6, -1.2), Vector3(2.4, 3.2, 2.4))
	return mesh


# ---------------------------------------------------------------- hair

## How far above the hairline a point on the head is (> 0: hair grows).
static func _hairline(v: Vector3, drop: float) -> float:
	var back := smoothstep(-0.04, 0.09, v.z)
	var line := lerpf(1.676, 1.535, back) - drop
	var temple := smoothstep(0.052, 0.074, absf(v.x)) * (1.0 - back)
	line = lerpf(line, 1.64 - drop * 0.5, temple)
	return v.y - line


## A shell of hair over the scalp, `thick` off the skin, in head space
## (origin at the head joint). `drop` lowers the hairline (fuller styles).
static func hair_cap(body: int, thick: float, drop: float, lumpy: float, seed_value: int) -> ArrayMesh:
	var P := shaped(body)
	var N := normals(body)
	var tris := _tris_for([D.ZONES.find("head"), D.ZONES.find("neck")])
	var origin: Vector3 = joints(body)["head"]
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = 26.0
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for t in tris.size() / 3:
		var a := tris[t * 3]
		var b := tris[t * 3 + 1]
		var c := tris[t * 3 + 2]
		if _hairline((P[a] + P[b] + P[c]) / 3.0, drop) < 0.0:
			continue
		for vi in [a, b, c]:
			var v := P[vi]
			# thinner toward the hairline so it tucks in
			var edge := clampf(_hairline(v, drop) / 0.02, 0.15, 1.0)
			var bump := 1.0 + noise.get_noise_3dv(v) * lumpy
			st.set_uv(Vector2(atan2(v.x, v.z) * 2.0, v.y * 6.0))
			st.add_vertex(v - origin + N[vi] * thick * edge * bump)
	st.generate_normals()
	return st.commit()


## A clump of hair: a flattened tube through `pts` (head space), `w` wide
## and `t` thick, tapering to the tip. Faces outward from `centre`.
static func clump(pts: Array[Vector3], w: float, t: float, centre: Vector3, st: SurfaceTool) -> void:
	var n := pts.size()
	var segs := 7
	var base := st.get_meta("count", 0) as int
	for i in n:
		var p := pts[i]
		var dir := (pts[mini(i + 1, n - 1)] - pts[maxi(i - 1, 0)]).normalized()
		var out := Vector3(p.x - centre.x, 0.0, p.z - centre.z)
		if out.length_squared() < 1e-6:
			out = Vector3(0, 0, 1)
		out = (out - dir * out.dot(dir)).normalized()
		var side := dir.cross(out).normalized()
		var f := float(i) / (n - 1)
		var taper := lerpf(1.0, 0.25, f * f)
		for s in segs + 1:
			var a := float(s) / segs * TAU
			var q := p + side * cos(a) * w * 0.5 * taper + out * sin(a) * t * 0.5 * taper
			st.set_normal((side * cos(a) * t + out * sin(a) * w).normalized())
			st.set_uv(Vector2(float(s) / segs, f))
			st.add_vertex(q)
	for i in n - 1:
		for s in segs:
			var i0 := base + i * (segs + 1) + s
			var i1 := i0 + segs + 1
			st.add_index(i0)
			st.add_index(i0 + 1)
			st.add_index(i1)
			st.add_index(i0 + 1)
			st.add_index(i1 + 1)
			st.add_index(i1)
	st.set_meta("count", base + n * (segs + 1))
