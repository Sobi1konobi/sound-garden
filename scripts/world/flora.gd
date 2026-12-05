extends RefCounted
## Procedural flora for Sound Garden.
##
## * A painted leaf atlas (broad leaves, pine needles, blossom sprays, willow
##   strands) generated once and cached in user://cache.
## * Branching trees grown from a species table: bark tubes with UVs and
##   tangents for the bark shader, plus crossed leaf cards for the leaves
##   shader. Each tree has a near (hi) and far (lo) mesh.
## * A catalogue of ground plants: grasses, clover, daisies, bellflowers,
##   lupines, tulips, reeds and cattails, lily pads, ferns, and the glowing
##   plants (glowbulbs, lantern flowers, spore puffs, glow-caps).
## * Helpers that plant everything into distance-culled MultiMesh chunks.

const ATLAS_SIZE := 512
const CELL_BROAD := 0
const CELL_NEEDLE := 1
const CELL_BLOSSOM := 2
const CELL_WILLOW := 3
const ATLAS_PATH := "user://cache/leaf_atlas_v2.png"

static var _atlas: ImageTexture
static var _mats := {}
static var _trees := {}


# ================================================================ geometry buffer

class Buf:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var t := PackedFloat32Array()
	var uv := PackedVector2Array()
	var c := PackedColorArray()
	var idx := PackedInt32Array()

	func add(p: Vector3, nn: Vector3, u: Vector2, col: Color, tng: Vector3 = Vector3.RIGHT) -> int:
		v.append(p)
		n.append(nn)
		uv.append(u)
		c.append(col)
		t.append(tng.x)
		t.append(tng.y)
		t.append(tng.z)
		t.append(1.0)
		return v.size() - 1

	func tri(a: int, b: int, d: int) -> void:
		idx.append(a)
		idx.append(b)
		idx.append(d)

	func quad(a: int, b: int, d: int, e: int) -> void:
		tri(a, b, d)
		tri(a, d, e)

	func count() -> int:
		return v.size()

	func commit(mesh: ArrayMesh, mat: Material = null) -> void:
		if idx.is_empty():
			return
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = n
		arr[Mesh.ARRAY_TANGENT] = t
		arr[Mesh.ARRAY_TEX_UV] = uv
		arr[Mesh.ARRAY_COLOR] = c
		arr[Mesh.ARRAY_INDEX] = idx
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		if mat != null:
			mesh.surface_set_material(mesh.get_surface_count() - 1, mat)

	func to_mesh() -> ArrayMesh:
		var m := ArrayMesh.new()
		commit(m)
		return m

	## Leaf cards: bend the normals outward from the crown (soft, rounded
	## lighting) and darken the inside and underside of the crown.
	func shade_crown() -> void:
		if v.is_empty():
			return
		var center := Vector3.ZERO
		for p in v:
			center += p
		center /= float(v.size())
		var rh := 0.01
		var rv := 0.01
		for p in v:
			var q := p - center
			rh = maxf(rh, Vector2(q.x, q.z).length())
			rv = maxf(rv, absf(q.y))
		for i in v.size():
			var q := v[i] - center
			var e := Vector3(q.x / rh, q.y / rv, q.z / rh)
			var outward := Vector3(e.x / rh, e.y / rv, e.z / rh).normalized()
			if outward == Vector3.ZERO:
				outward = Vector3.UP
			var fn := n[i]
			if fn.dot(outward) < 0.0:
				fn = -fn
			n[i] = (outward * 0.78 + fn * 0.22 + Vector3(0, 0.12, 0)).normalized()
			var depth := clampf(e.length(), 0.0, 1.0)
			var ao := 0.32 + 0.68 * depth
			ao *= 0.72 + 0.28 * clampf(e.y * 0.5 + 0.6, 0.0, 1.0)
			c[i] = Color(ao, ao, ao, c[i].a)

	## Recolour every vertex's alpha channel (used for tint/glow masks).
	func set_all_alpha(a: float) -> void:
		for i in c.size():
			var col := c[i]
			col.a = a
			c[i] = col


# ================================================================ leaf atlas painter

class Painter:
	var size := 512
	var px := PackedFloat32Array()    # shade, petal, alpha per pixel

	func _init(s: int) -> void:
		size = s
		px.resize(s * s * 3)
		for i in s * s:
			px[i * 3] = 0.55

	func put(x: int, y: int, shade: float, petal: float, a: float) -> void:
		var k := (y * size + x) * 3
		var da := px[k + 2]
		if da <= 0.001:
			px[k] = shade
			px[k + 1] = petal
		else:
			px[k] = lerpf(px[k], shade, a)
			px[k + 1] = lerpf(px[k + 1], petal, a)
		px[k + 2] = a + da * (1.0 - a)

	func _box(clip: Rect2i, lo: Vector2, hi: Vector2) -> Rect2i:
		var x0 := maxi(int(floor(lo.x)), clip.position.x)
		var y0 := maxi(int(floor(lo.y)), clip.position.y)
		var x1 := mini(int(ceil(hi.x)) + 1, clip.end.x)
		var y1 := mini(int(ceil(hi.y)) + 1, clip.end.y)
		return Rect2i(x0, y0, maxi(x1 - x0, 0), maxi(y1 - y0, 0))

	## A leaf (or petal) from base along dir. `round_tip` 0 = pointed, 1 = rounded.
	func leaf(clip: Rect2i, base: Vector2, dir: Vector2, length: float, width: float, shade: float, petal: float = 0.0, round_tip: float = 0.0, veins: float = 1.0) -> void:
		var d := dir.normalized()
		var perp := Vector2(-d.y, d.x)
		var tip := base + d * length
		var pad := Vector2(width, width)
		var lo := Vector2(minf(base.x, tip.x), minf(base.y, tip.y)) - pad
		var hi := Vector2(maxf(base.x, tip.x), maxf(base.y, tip.y)) + pad
		var r := _box(clip, lo, hi)
		for y in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				var q := Vector2(x + 0.5, y + 0.5) - base
				var u := q.dot(d) / length
				if u < 0.0 or u > 1.0:
					continue
				var vv := q.dot(perp)
				var pointed := pow(sin(PI * pow(u, 0.72)), 0.85)
				var rounded := sqrt(maxf(sin(PI * pow(u, 0.6)), 0.0))
				var hw := width * 0.5 * lerpf(pointed, rounded, round_tip)
				var edge := hw - absf(vv)
				if edge < -0.5:
					continue
				var a := clampf(edge + 0.5, 0.0, 1.0)
				var side := absf(vv) / maxf(hw, 0.001)
				var rib := clampf(absf(vv) / 1.4, 0.0, 1.0)
				var vein := 1.0 - 0.14 * veins * pow(absf(sin((u * 6.5 - side * 1.4) * PI)), 8.0)
				var s := shade * (0.74 + 0.22 * u + 0.18 * (1.0 - side))
				s *= lerpf(1.0, 0.72 + 0.28 * rib, veins)
				s *= vein
				s *= 1.07 if vv > 0.0 else 0.93
				put(x, y, clampf(s, 0.0, 1.0), petal, a)

	## A tapered capsule (twig, needle, strand).
	func line(clip: Rect2i, a: Vector2, b: Vector2, w0: float, w1: float, shade: float, petal: float = 0.0) -> void:
		var pad := Vector2(maxf(w0, w1), maxf(w0, w1))
		var lo := Vector2(minf(a.x, b.x), minf(a.y, b.y)) - pad
		var hi := Vector2(maxf(a.x, b.x), maxf(a.y, b.y)) + pad
		var r := _box(clip, lo, hi)
		var ab := b - a
		var l2 := maxf(ab.length_squared(), 0.0001)
		for y in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				var q := Vector2(x + 0.5, y + 0.5)
				var t := clampf((q - a).dot(ab) / l2, 0.0, 1.0)
				var dist := q.distance_to(a + ab * t)
				var hw := lerpf(w0, w1, t) * 0.5
				var edge := hw - dist
				if edge < -0.5:
					continue
				var al := clampf(edge + 0.5, 0.0, 1.0)
				put(x, y, shade * (0.8 + 0.35 * (1.0 - dist / maxf(hw, 0.01))), petal, al)

	func disc(clip: Rect2i, ctr: Vector2, radius: float, shade: float, petal: float) -> void:
		var r := _box(clip, ctr - Vector2(radius, radius), ctr + Vector2(radius, radius))
		for y in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				var d := Vector2(x + 0.5, y + 0.5).distance_to(ctr)
				var edge := radius - d
				if edge < -0.5:
					continue
				put(x, y, shade * (0.75 + 0.35 * (1.0 - d / radius)), petal, clampf(edge + 0.5, 0.0, 1.0))

	func to_image() -> Image:
		var data := PackedByteArray()
		data.resize(size * size * 4)
		for i in size * size:
			data[i * 4] = int(clampf(px[i * 3], 0.0, 1.0) * 255.0)
			data[i * 4 + 1] = int(clampf(px[i * 3 + 1], 0.0, 1.0) * 255.0)
			data[i * 4 + 2] = 0
			data[i * 4 + 3] = int(clampf(px[i * 3 + 2], 0.0, 1.0) * 255.0)
		return Image.create_from_data(size, size, false, Image.FORMAT_RGBA8, data)


static func _paint_atlas() -> Image:
	var p := Painter.new(ATLAS_SIZE)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var h := ATLAS_SIZE >> 1

	# --- broad leaves: a twig with alternating ovate leaves
	var c0 := Rect2i(0, 0, h, h)
	for i in 6:   # a few leaves behind, in shadow
		var at := Vector2(rng.randf_range(70, 186), rng.randf_range(70, 200))
		var ang := deg_to_rad(-90.0 + rng.randf_range(-80, 80))
		var L := rng.randf_range(52, 70)
		p.leaf(c0, at, Vector2(cos(ang), sin(ang)), L, L * 0.44, rng.randf_range(0.36, 0.48))
	var sa := Vector2(128, 252)
	var sb := Vector2(122, 64)
	p.line(c0, sa, sb, 5.0, 2.4, 0.3)
	for i in 11:
		var t := 0.16 + i * 0.075
		var at := sa.lerp(sb, t)
		var side := 1.0 if i % 2 == 0 else -1.0
		var ang := deg_to_rad(-90.0 + side * rng.randf_range(36, 72))
		var dir := Vector2(cos(ang), sin(ang))
		var L := rng.randf_range(60, 86) * (1.0 - t * 0.3)
		p.line(c0, at, at + dir * 9.0, 2.2, 1.6, 0.32)
		p.leaf(c0, at + dir * 8.0, dir, L, L * rng.randf_range(0.38, 0.46), rng.randf_range(0.58, 0.82))
	p.leaf(c0, sb, Vector2(-0.05, -1.0), 70, 30, 0.8)

	# --- needles: a fir sprig
	var c1 := Rect2i(h, 0, h, h)
	var na := Vector2(h + 128, 252)
	var nb := Vector2(h + 128, 18)
	var sprigs: Array = [[na, nb, 1.0]]
	for k in 4:
		var t := 0.28 + k * 0.17
		var at := na.lerp(nb, t)
		var side := 1.0 if k % 2 == 0 else -1.0
		var ang := deg_to_rad(-90.0 + side * rng.randf_range(32, 44))
		var tip := at + Vector2(cos(ang), sin(ang)) * rng.randf_range(70, 95) * (1.0 - t * 0.35)
		sprigs.append([at, tip, 0.75])
	for s in sprigs:
		var a: Vector2 = s[0]
		var b: Vector2 = s[1]
		var scale: float = s[2]
		p.line(c1, a, b, 3.0 * scale, 1.5, 0.28)
		var dir := (b - a).normalized()
		var steps := int(a.distance_to(b) / 3.2)
		for i in steps:
			var t := float(i) / steps
			var at := a.lerp(b, t)
			for side: float in [-1.0, 1.0]:
				var ang := atan2(dir.y, dir.x) + side * deg_to_rad(rng.randf_range(48, 66))
				var L := rng.randf_range(20, 30) * scale * (1.0 - t * 0.45)
				var nd := Vector2(cos(ang), sin(ang))
				p.line(c1, at, at + nd * L, 2.6, 1.0, rng.randf_range(0.45, 0.8))

	# --- blossom spray: small leaves plus five-petalled flowers
	var c2 := Rect2i(0, h, h, h)
	var ba := Vector2(128, h + 252)
	var bb := Vector2(132, h + 90)
	p.line(c2, ba, bb, 4.5, 2.2, 0.3)
	for i in 7:
		var t := 0.12 + i * 0.12
		var at := ba.lerp(bb, t)
		var side := 1.0 if i % 2 == 0 else -1.0
		var ang := deg_to_rad(-90.0 + side * rng.randf_range(40, 75))
		var dir := Vector2(cos(ang), sin(ang))
		var L := rng.randf_range(44, 60)
		p.leaf(c2, at + dir * 5.0, dir, L, L * 0.42, rng.randf_range(0.5, 0.72))
	for f in 9:
		var ctr := Vector2(128, h + 120) + Vector2(rng.randf_range(-80, 80), rng.randf_range(-80, 70))
		var rot := rng.randf() * TAU
		var pr := rng.randf_range(19, 26)
		for k in 5:
			var ang := rot + k * TAU / 5.0
			p.leaf(c2, ctr, Vector2(cos(ang), sin(ang)), pr, pr * 0.95, rng.randf_range(0.82, 0.98), 1.0, 1.0, 0.25)
		p.disc(c2, ctr, 4.5, 0.55, 0.0)
		for k in 6:
			var ang := rng.randf() * TAU
			p.disc(c2, ctr + Vector2(cos(ang), sin(ang)) * 6.0, 1.4, 0.4, 0.0)
	for b in 6:
		var bud := Vector2(128, h + 120) + Vector2(rng.randf_range(-95, 95), rng.randf_range(-100, 80))
		p.disc(c2, bud, rng.randf_range(5, 7), 0.85, 1.0)

	# --- willow strands
	var c3 := Rect2i(h, h, h, h)
	for s in 7:
		var x := float(h) + 26.0 + s * 34.0 + rng.randf_range(-6, 6)
		var top := Vector2(x, h + 2)
		var bend := rng.randf_range(-18, 18)
		var strand_len := rng.randf_range(200, 248)
		var prev := top
		var segs := 26
		for i in range(1, segs + 1):
			var t := float(i) / segs
			var pt := top + Vector2(bend * t * t, t * strand_len)
			pt.y = minf(pt.y, float(h + h) - 3.0)
			p.line(c3, prev, pt, 2.2, 1.8, 0.3)
			var side := 1.0 if i % 2 == 0 else -1.0
			var ang := deg_to_rad(90.0 + side * rng.randf_range(18, 34))
			p.leaf(c3, pt, Vector2(cos(ang), sin(ang)), rng.randf_range(22, 30), 6.5, rng.randf_range(0.5, 0.82))
			prev = pt
	return p.to_image()


static func leaf_atlas() -> Texture2D:
	if _atlas != null:
		return _atlas
	var img: Image = null
	if FileAccess.file_exists(ATLAS_PATH):
		img = Image.load_from_file(ATLAS_PATH)
	if img == null or img.is_empty():
		img = _paint_atlas()
		DirAccess.make_dir_recursive_absolute("user://cache")
		img.save_png(ATLAS_PATH)
	img.generate_mipmaps()
	_atlas = ImageTexture.create_from_image(img)
	return _atlas


static func _cell_rect(cell: int) -> Rect2:
	var half := 0.5
	var inset := 1.5 / ATLAS_SIZE
	var x := float(cell % 2) * half
	var y := float(cell >> 1) * half
	return Rect2(x + inset, y + inset, half - inset * 2.0, half - inset * 2.0)


# ================================================================ species

## Per-level arrays: index 0 is the trunk, 1 the limbs, and so on.
const SPECIES := {
	"oak": {
		"levels": 3, "trunk_r": 0.46, "lengths": [4.4, 4.6, 2.7, 1.35],
		"kids": [5, 4, 3], "kid_start": [0.62, 0.25, 0.2], "falloff": [0.0, 0.3, 0.3],
		"angle": [Vector2(38, 64), Vector2(28, 52), Vector2(25, 50)],
		"bend": [0.0, 0.05, 0.02, -0.02], "taper": [0.62, 0.38, 0.32, 0.3], "kid_r": [0.62, 0.56, 0.52],
		"wobble": [0.06, 0.18, 0.22, 0.25], "segs": [10, 7, 5, 3],
		"cards": [0, 0, 3, 4], "leaf_start": [0.0, 0.0, 0.35, 0.25], "card": Vector2(2.3, 2.3),
		"cell": CELL_BROAD, "mode": "cluster", "roots": 5,
	},
	"birch": {
		"levels": 2, "trunk_r": 0.24, "lengths": [12.5, 3.3, 1.25],
		"kids": [15, 3], "kid_start": [0.3, 0.3], "falloff": [0.7, 0.3],
		"angle": [Vector2(34, 58), Vector2(25, 45)],
		"bend": [0.0, 0.04, -0.07], "taper": [0.22, 0.3, 0.3], "kid_r": [0.42, 0.5],
		"wobble": [0.035, 0.15, 0.2], "segs": [9, 5, 3],
		"cards": [4, 3, 3], "leaf_start": [0.84, 0.3, 0.25], "card": Vector2(1.55, 1.7),
		"cell": CELL_BROAD, "mode": "cluster", "roots": 0,
	},
	"pine": {
		"levels": 2, "trunk_r": 0.34, "lengths": [14.8, 4.3, 1.25],
		"kids": [28, 2], "kid_start": [0.2, 0.35], "falloff": [0.86, 0.2],
		"angle": [Vector2(72, 96), Vector2(28, 48)],
		"bend": [0.0, -0.045, -0.04], "taper": [0.08, 0.28, 0.3], "kid_r": [0.32, 0.5],
		"wobble": [0.025, 0.07, 0.14], "segs": [9, 5, 3],
		"cards": [6, 5, 3], "leaf_start": [0.82, 0.12, 0.2], "card": Vector2(1.7, 1.55),
		"cell": CELL_NEEDLE, "mode": "needle", "roots": 4,
	},
	"blossom": {
		"levels": 3, "trunk_r": 0.32, "lengths": [2.5, 3.6, 2.0, 1.0],
		"kids": [5, 4, 3], "kid_start": [0.75, 0.3, 0.25], "falloff": [0.0, 0.25, 0.3],
		"angle": [Vector2(42, 70), Vector2(30, 56), Vector2(25, 50)],
		"bend": [0.0, 0.03, 0.0, -0.02], "taper": [0.6, 0.36, 0.32, 0.3], "kid_r": [0.6, 0.55, 0.5],
		"wobble": [0.1, 0.24, 0.26, 0.28], "segs": [9, 6, 4, 3],
		"cards": [0, 0, 3, 4], "leaf_start": [0.0, 0.0, 0.35, 0.25], "card": Vector2(2.0, 2.0),
		"cell": CELL_BLOSSOM, "mode": "cluster", "roots": 4,
	},
	"willow": {
		"levels": 2, "trunk_r": 0.5, "lengths": [3.2, 5.2, 2.4],
		"kids": [6, 5], "kid_start": [0.78, 0.25], "falloff": [0.0, 0.2],
		"angle": [Vector2(30, 55), Vector2(40, 80)],
		"bend": [0.0, 0.07, -0.12], "taper": [0.62, 0.32, 0.3], "kid_r": [0.58, 0.5],
		"wobble": [0.08, 0.16, 0.2], "segs": [10, 6, 4],
		"cards": [0, 5, 4], "leaf_start": [0.0, 0.3, 0.15], "card": Vector2(1.35, 3.4),
		"cell": CELL_WILLOW, "mode": "hang", "roots": 5,
	},
	"cypress": {
		"levels": 2, "trunk_r": 0.28, "lengths": [10.6, 2.7, 0.9],
		"kids": [22, 2], "kid_start": [0.14, 0.3], "falloff": [0.6, 0.2],
		"angle": [Vector2(12, 30), Vector2(15, 32)],
		"bend": [0.0, 0.03, 0.0], "taper": [0.12, 0.3, 0.3], "kid_r": [0.36, 0.5],
		"wobble": [0.03, 0.1, 0.14], "segs": [8, 5, 3],
		"cards": [5, 4, 3], "leaf_start": [0.86, 0.15, 0.2], "card": Vector2(1.35, 1.5),
		"cell": CELL_BROAD, "mode": "cluster", "roots": 0,
	},
	# the swamp: flat-crowned bald cypress with feathery needle sprays, low
	# twisted mangroves (their arching prop roots are added separately) and
	# bare grey snags
	"baldcypress": {
		"levels": 2, "trunk_r": 0.62, "lengths": [12.5, 5.0, 1.7],
		"kids": [13, 4], "kid_start": [0.5, 0.25], "falloff": [0.55, 0.25],
		"angle": [Vector2(62, 96), Vector2(30, 70)],
		"bend": [0.0, 0.02, -0.05], "taper": [0.3, 0.3, 0.3], "kid_r": [0.38, 0.5],
		"wobble": [0.04, 0.16, 0.2], "segs": [12, 6, 3],
		"cards": [3, 4, 4], "leaf_start": [0.9, 0.35, 0.2], "card": Vector2(1.9, 1.6),
		"cell": CELL_NEEDLE, "mode": "needle", "roots": 9,
	},
	"mangrove": {
		"levels": 3, "trunk_r": 0.34, "lengths": [3.4, 3.4, 1.9, 0.9],
		"kids": [5, 4, 3], "kid_start": [0.55, 0.25, 0.2], "falloff": [0.0, 0.3, 0.3],
		"angle": [Vector2(40, 75), Vector2(30, 60), Vector2(25, 55)],
		"bend": [0.0, 0.03, 0.0, -0.03], "taper": [0.55, 0.38, 0.32, 0.3], "kid_r": [0.6, 0.55, 0.5],
		"wobble": [0.14, 0.22, 0.24, 0.26], "segs": [9, 6, 4, 3],
		"cards": [0, 0, 3, 4], "leaf_start": [0.0, 0.0, 0.35, 0.25], "card": Vector2(1.6, 1.6),
		"cell": CELL_BROAD, "mode": "cluster", "roots": 0,
	},
	"snag": {
		"levels": 2, "trunk_r": 0.42, "lengths": [9.0, 3.4, 1.4],
		"kids": [6, 3], "kid_start": [0.45, 0.3], "falloff": [0.5, 0.2],
		"angle": [Vector2(30, 70), Vector2(25, 60)],
		"bend": [0.0, -0.02, -0.04], "taper": [0.18, 0.25, 0.2], "kid_r": [0.45, 0.5],
		"wobble": [0.07, 0.22, 0.28], "segs": [9, 5, 3],
		"cards": [0, 0, 0], "leaf_start": [0.0, 0.0, 0.0], "card": Vector2(1.0, 1.0),
		"cell": CELL_BROAD, "mode": "cluster", "roots": 5,
	},
	"great": {
		"levels": 3, "trunk_r": 3.0, "lengths": [16.0, 11.5, 5.2, 2.3],
		"kids": [8, 4, 3], "kid_start": [0.5, 0.25, 0.2], "falloff": [0.2, 0.3, 0.3],
		"angle": [Vector2(35, 64), Vector2(28, 52), Vector2(25, 50)],
		"bend": [0.0, 0.06, 0.02, -0.02], "taper": [0.5, 0.36, 0.32, 0.3], "kid_r": [0.48, 0.55, 0.5],
		"wobble": [0.07, 0.15, 0.2, 0.25], "segs": [22, 12, 7, 4],
		"cards": [0, 0, 5, 5], "leaf_start": [0.0, 0.0, 0.3, 0.2], "card": Vector2(3.4, 3.4),
		"cell": CELL_BROAD, "mode": "cluster", "roots": 10,
	},
	"roost": {
		"levels": 3, "trunk_r": 1.35, "lengths": [7.0, 7.5, 3.6, 1.6],
		"kids": [6, 4, 3], "kid_start": [0.6, 0.25, 0.2], "falloff": [0.1, 0.3, 0.3],
		"angle": [Vector2(32, 60), Vector2(28, 55), Vector2(25, 50)],
		"bend": [0.0, 0.05, 0.01, -0.03], "taper": [0.55, 0.36, 0.32, 0.3], "kid_r": [0.58, 0.55, 0.5],
		"wobble": [0.1, 0.2, 0.24, 0.26], "segs": [18, 10, 6, 4],
		"cards": [0, 0, 5, 6], "leaf_start": [0.0, 0.0, 0.3, 0.2], "card": Vector2(2.7, 2.7),
		"cell": CELL_BLOSSOM, "mode": "cluster", "roots": 8,
	},
	"shrub": {
		"levels": 2, "trunk_r": 0.07, "lengths": [0.25, 1.05, 0.5],
		"kids": [6, 3], "kid_start": [0.5, 0.25], "falloff": [0.0, 0.2],
		"angle": [Vector2(18, 58), Vector2(25, 50)],
		"bend": [0.0, 0.06, 0.0], "taper": [0.8, 0.4, 0.3], "kid_r": [0.8, 0.55],
		"wobble": [0.05, 0.2, 0.25], "segs": [5, 4, 3],
		"cards": [0, 2, 3], "leaf_start": [0.0, 0.4, 0.2], "card": Vector2(0.95, 0.95),
		"cell": CELL_BROAD, "mode": "cluster", "roots": 0,
	},
	"flowering_shrub": {
		"levels": 2, "trunk_r": 0.07, "lengths": [0.25, 1.0, 0.5],
		"kids": [6, 3], "kid_start": [0.5, 0.25], "falloff": [0.0, 0.2],
		"angle": [Vector2(18, 58), Vector2(25, 50)],
		"bend": [0.0, 0.06, 0.0], "taper": [0.8, 0.4, 0.3], "kid_r": [0.8, 0.55],
		"wobble": [0.05, 0.2, 0.25], "segs": [5, 4, 3],
		"cards": [0, 2, 3], "leaf_start": [0.0, 0.4, 0.2], "card": Vector2(0.9, 0.9),
		"cell": CELL_BLOSSOM, "mode": "cluster", "roots": 0,
	},
}

## Bark looks per species.
const BARK := {
	"great": {"bark_color": Color(0.42, 0.33, 0.25), "bark_dark": Color(0.12, 0.09, 0.07), "furrows": 1.6, "furrow_depth": 0.85, "moss": 0.75},
	"roost": {"bark_color": Color(0.46, 0.36, 0.32), "bark_dark": Color(0.15, 0.1, 0.09), "furrows": 2.2, "furrow_depth": 0.55, "moss": 0.45, "plates": 0.3},
	"oak": {"bark_color": Color(0.4, 0.31, 0.23), "bark_dark": Color(0.13, 0.1, 0.08), "furrows": 6.0, "furrow_depth": 0.75, "moss": 0.55},
	"birch": {"bark_color": Color(0.55, 0.5, 0.45), "bark_dark": Color(0.2, 0.18, 0.16), "furrows": 3.0, "furrow_depth": 0.25, "birch": 1.0, "moss": 0.15},
	"pine": {"bark_color": Color(0.5, 0.32, 0.22), "bark_dark": Color(0.16, 0.09, 0.07), "furrows": 4.0, "furrow_depth": 0.8, "plates": 1.0, "moss": 0.3},
	"blossom": {"bark_color": Color(0.36, 0.24, 0.22), "bark_dark": Color(0.12, 0.08, 0.08), "furrows": 2.5, "furrow_depth": 0.3, "birch": 0.0, "moss": 0.3, "plates": 0.4},
	"willow": {"bark_color": Color(0.42, 0.38, 0.3), "bark_dark": Color(0.13, 0.12, 0.1), "furrows": 9.0, "furrow_depth": 0.9, "moss": 0.6},
	"cypress": {"bark_color": Color(0.48, 0.32, 0.25), "bark_dark": Color(0.16, 0.1, 0.08), "furrows": 11.0, "furrow_depth": 0.6, "moss": 0.15},
	"shrub": {"bark_color": Color(0.36, 0.3, 0.24), "bark_dark": Color(0.14, 0.11, 0.09), "furrows": 14.0, "furrow_depth": 0.3, "moss": 0.2},
	"baldcypress": {"bark_color": Color(0.5, 0.38, 0.3), "bark_dark": Color(0.17, 0.12, 0.09), "furrows": 14.0, "furrow_depth": 0.85, "moss": 0.7},
	"mangrove": {"bark_color": Color(0.38, 0.33, 0.26), "bark_dark": Color(0.13, 0.11, 0.08), "furrows": 6.0, "furrow_depth": 0.45, "moss": 0.55, "plates": 0.3},
	"snag": {"bark_color": Color(0.5, 0.49, 0.45), "bark_dark": Color(0.2, 0.19, 0.17), "furrows": 8.0, "furrow_depth": 0.7, "moss": 0.4},
}

## Leaf looks per species (the default tint; plants override per instance).
const LEAVES := {
	"great": {"leaf_color": Color(0.42, 0.62, 0.24), "sway": 0.25, "flutter": 0.06},
	"roost": {"leaf_color": Color(0.62, 0.66, 0.42), "petal_color": Color(1.0, 0.8, 0.88), "sway": 0.3, "flutter": 0.06},
	"cluster": {"leaf_color": Color(0.38, 0.58, 0.24), "sway": 0.0, "flutter": 0.0, "translucency": 0.5},
	"oak": {"leaf_color": Color(0.36, 0.56, 0.22), "sway": 0.22, "flutter": 0.05},
	"birch": {"leaf_color": Color(0.5, 0.66, 0.26), "sway": 0.3, "flutter": 0.07},
	"pine": {"leaf_color": Color(0.2, 0.36, 0.2), "sway": 0.16, "flutter": 0.02, "translucency": 0.35, "hue_jitter": 0.08},
	"blossom": {"leaf_color": Color(0.48, 0.58, 0.3), "petal_color": Color(1.0, 0.78, 0.86), "sway": 0.2, "flutter": 0.05},
	"willow": {"leaf_color": Color(0.5, 0.64, 0.28), "sway": 0.25, "flutter": 0.09},
	"cypress": {"leaf_color": Color(0.24, 0.4, 0.22), "sway": 0.12, "flutter": 0.02},
	"shrub": {"leaf_color": Color(0.32, 0.52, 0.2), "sway": 0.06, "flutter": 0.03},
	"baldcypress": {"leaf_color": Color(0.4, 0.5, 0.24), "sway": 0.14, "flutter": 0.03, "translucency": 0.4, "hue_jitter": 0.1},
	"mangrove": {"leaf_color": Color(0.24, 0.38, 0.16), "sway": 0.1, "flutter": 0.03},
	"snag": {"leaf_color": Color(0.3, 0.3, 0.2), "sway": 0.08, "flutter": 0.0},
	"flowering_shrub": {"leaf_color": Color(0.36, 0.52, 0.24), "petal_color": Color(0.95, 0.6, 0.85), "sway": 0.06, "flutter": 0.03},
}


# ================================================================ materials

static func bark_material(species: String, height: float, overrides: Dictionary = {}) -> ShaderMaterial:
	var key := "bark_%s_%d_%s" % [species, int(height), str(overrides)]
	if _mats.has(key):
		return _mats[key]
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/bark.gdshader")
	var look: Dictionary = BARK.get(species, BARK["shrub"] if species.ends_with("shrub") else BARK["oak"])
	for k in look:
		m.set_shader_parameter(k, look[k])
	for k in overrides:
		m.set_shader_parameter(k, overrides[k])
	m.set_shader_parameter("tree_height", height)
	var leaves: Dictionary = LEAVES.get(species, LEAVES["oak"])
	m.set_shader_parameter("sway", overrides.get("sway", leaves.get("sway", 0.2)))
	_mats[key] = m
	return m


static func leaf_material(species: String, height: float, overrides: Dictionary = {}) -> ShaderMaterial:
	var key := "leaf_%s_%d_%s" % [species, int(height), str(overrides)]
	if _mats.has(key):
		return _mats[key]
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/leaves.gdshader")
	m.set_shader_parameter("leaf_atlas", leaf_atlas())
	var look: Dictionary = LEAVES.get(species, LEAVES["oak"])
	for k in look:
		m.set_shader_parameter(k, look[k])
	for k in overrides:
		m.set_shader_parameter(k, overrides[k])
	m.set_shader_parameter("tree_height", height)
	_mats[key] = m
	return m


static func material(kind: String, params: Dictionary = {}) -> ShaderMaterial:
	var key := kind + str(params)
	if _mats.has(key):
		return _mats[key]
	var path: String = {
		"plant": "res://shaders/plant.gdshader",
		"grass": "res://shaders/grass.gdshader",
		"glow": "res://shaders/glow_flora.gdshader",
	}[kind]
	var m := ShaderMaterial.new()
	m.shader = load(path)
	for k in params:
		m.set_shader_parameter(k, params[k])
	_mats[key] = m
	return m


# ================================================================ tree generator

class TreeGen:
	var rng := RandomNumberGenerator.new()
	var sp: Dictionary
	var bark_hi := Buf.new()
	var bark_lo := Buf.new()
	var leaf_hi := Buf.new()
	var leaf_lo := Buf.new()
	var cards := 0
	var top := 0.0
	var tips: Array[Vector3] = []

	func _rand_unit() -> Vector3:
		var v := Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1))
		return v.normalized() if v.length() > 0.01 else Vector3.UP

	static func cell_rect(cell: int) -> Rect2:
		var inset := 1.5 / 512.0
		var x := float(cell % 2) * 0.5
		var y := float(cell >> 1) * 0.5
		return Rect2(x + inset, y + inset, 0.5 - inset * 2.0, 0.5 - inset * 2.0)

	static func perp(d: Vector3) -> Vector3:
		var a := Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT
		return d.cross(a).normalized()

	func tube(b: Buf, pts: Array[Vector3], radii: Array[float], segs: int) -> void:
		var count := pts.size()
		if count < 2:
			return
		var side := perp((pts[1] - pts[0]).normalized())
		var along := 0.0
		var circ := TAU * maxf(radii[0], 0.03)
		var base_i := b.count()
		for j in count:
			var d: Vector3
			if j == 0:
				d = (pts[1] - pts[0]).normalized()
			elif j == count - 1:
				d = (pts[j] - pts[j - 1]).normalized()
			else:
				d = (pts[j + 1] - pts[j - 1]).normalized()
			side = (side - d * side.dot(d)).normalized()
			var bin := side.cross(d)
			if j > 0:
				along += pts[j].distance_to(pts[j - 1])
			var r := radii[j]
			for i in segs + 1:
				var a := float(i) / segs * TAU
				var nrm := side * cos(a) + bin * sin(a)
				var tng := -side * sin(a) + bin * cos(a)
				b.add(pts[j] + nrm * r, nrm, Vector2(float(i) / segs * circ, along), Color(1, 1, 1, 1), tng)
		for j in count - 1:
			for i in segs:
				var r0 := base_i + j * (segs + 1) + i
				var r1 := r0 + segs + 1
				b.tri(r0 + 1, r1 + 1, r1)
				b.tri(r0 + 1, r1, r0)

	func grow() -> void:
		var lengths: Array = sp["lengths"]
		var r0: float = sp["trunk_r"]
		var dir := (Vector3.UP + Vector3(rng.randf_range(-0.06, 0.06), 0, rng.randf_range(-0.06, 0.06))).normalized()
		branch(Vector3(0, -0.4, 0), dir, float(lengths[0]) + 0.4, r0, 0)
		var roots: int = sp["roots"]
		for k in roots:
			var ang := float(k) / roots * TAU + rng.randf_range(-0.3, 0.3)
			var out := Vector3(cos(ang), 0, sin(ang))
			var a := out * r0 * 0.3 + Vector3(0, r0 * 1.6, 0)
			var pts: Array[Vector3] = [a, out * r0 * 1.2 + Vector3(0, r0 * 0.5, 0), out * r0 * 2.6 + Vector3(0, -0.05, 0), out * r0 * 3.6 + Vector3(0, -0.35, 0)]
			var radii: Array[float] = [r0 * 0.55, r0 * 0.42, r0 * 0.24, r0 * 0.1]
			tube(bark_hi, pts, radii, maxi(6, int(sp["segs"][0]) / 2))

	func _sample(pts: Array[Vector3], t: float) -> Vector3:
		var f := t * (pts.size() - 1)
		var i := clampi(int(f), 0, pts.size() - 2)
		return pts[i].lerp(pts[i + 1], f - i)

	func branch(start: Vector3, dir: Vector3, length: float, r0: float, level: int) -> void:
		var max_level: int = sp["levels"]
		var steps := clampi(int(length / 0.7) + 2, 3, 12)
		var pts: Array[Vector3] = []
		var radii: Array[float] = []
		var p := start
		var d := dir.normalized()
		var taper: float = sp["taper"][level]
		var bend: float = sp["bend"][level]
		var wob: float = sp["wobble"][level]
		for i in steps + 1:
			var t := float(i) / steps
			pts.append(p)
			var r := r0 * lerpf(1.0, taper, t)
			if level == 0 and i == 0:
				r *= 1.55
			elif level == 0 and i == 1:
				r *= 1.12
			radii.append(r)
			d = (d + _rand_unit() * wob + Vector3(0, bend, 0)).normalized()
			p += d * (length / steps)
		top = maxf(top, pts[pts.size() - 1].y)
		if level == 1:
			tips.append(pts[pts.size() - 1])
		var segs: int = sp["segs"][level]
		tube(bark_hi, pts, radii, segs)
		if level <= 1:
			var lo_pts: Array[Vector3] = []
			var lo_r: Array[float] = []
			for i in range(0, pts.size(), 2):
				lo_pts.append(pts[i])
				lo_r.append(radii[i])
			if (pts.size() - 1) % 2 != 0:
				lo_pts.append(pts[pts.size() - 1])
				lo_r.append(radii[radii.size() - 1])
			tube(bark_lo, lo_pts, lo_r, maxi(segs / 2 + 1, 3))

		if level < max_level:
			var kids: int = sp["kids"][level]
			var t0: float = sp["kid_start"][level]
			var falloff: float = sp["falloff"][level]
			var ang_range: Vector2 = sp["angle"][level]
			var kid_r: float = sp["kid_r"][level]
			var next_len: float = sp["lengths"][level + 1]
			var az0 := rng.randf() * TAU
			for k in kids:
				var t := lerpf(t0, 0.97, (float(k) + rng.randf() * 0.7) / kids)
				var pos := _sample(pts, t)
				var seg_dir := (_sample(pts, minf(t + 0.05, 1.0)) - _sample(pts, maxf(t - 0.05, 0.0))).normalized()
				var az := az0 + k * 2.39996 + rng.randf_range(-0.3, 0.3)
				var ang := deg_to_rad(rng.randf_range(ang_range.x, ang_range.y))
				var side := perp(seg_dir).rotated(seg_dir, az)
				var cd := (seg_dir * cos(ang) + side * sin(ang)).normalized()
				var blen := next_len * rng.randf_range(0.82, 1.15) * (1.0 - t * falloff)
				var r_here := r0 * lerpf(1.0, taper, t) * kid_r
				branch(pos, cd, maxf(blen, 0.25), maxf(r_here, 0.012), level + 1)

		var n_cards: int = sp["cards"][level]
		if n_cards > 0:
			var ls: float = sp["leaf_start"][level]
			for k in n_cards:
				var t := 1.0 if k == 0 else lerpf(ls, 1.0, rng.randf())
				var pos := _sample(pts, t)
				var seg_dir := (_sample(pts, minf(t + 0.05, 1.0)) - _sample(pts, maxf(t - 0.05, 0.0))).normalized()
				leaf_card(pos, seg_dir)

	func leaf_card(pos: Vector3, seg_dir: Vector3) -> void:
		var mode: String = sp["mode"]
		var size: Vector2 = sp["card"] * rng.randf_range(0.8, 1.2)
		var outward := Vector3(pos.x, 0, pos.z)
		outward = outward.normalized() if outward.length() > 0.05 else _rand_unit()
		var up: Vector3
		var hang := false
		var cross := true
		if mode == "needle":
			up = (seg_dir + _rand_unit() * 0.15).normalized()
		elif mode == "hang":
			up = (Vector3.DOWN + _rand_unit() * 0.12 + outward * 0.08).normalized()
			hang = true
		else:
			up = (seg_dir * 0.55 + _rand_unit() * 0.55 + outward * 0.35 + Vector3(0, 0.25, 0)).normalized()
		var axis := up
		var side := perp(axis)
		if mode == "needle":
			# needle sprays lie roughly flat along the branch
			side = axis.cross(Vector3.UP)
			side = side.normalized() if side.length() > 0.05 else perp(axis)
			side = side.rotated(axis, rng.randf_range(-0.35, 0.35))
		else:
			side = side.rotated(axis, rng.randf() * TAU)
		var U := axis * size.y
		var S := side * size.x * 0.5
		var quads := 2 if cross else 1
		var base := pos - (axis * size.y * (0.0 if hang else 0.06))
		for q in quads:
			var Sq := S if q == 0 else S.rotated(axis, PI * 0.5)
			var fn := Sq.cross(U).normalized()
			_card_quad(leaf_hi, base, U, Sq, fn, hang)
		if cards % 4 == 0:
			var Sl := S * 1.75
			_card_quad(leaf_lo, base - axis * size.y * 0.15, U * 1.75, Sl, Sl.cross(U).normalized(), hang)
		cards += 1
		top = maxf(top, (base + U).y)

	func _card_quad(b: Buf, base: Vector3, U: Vector3, S: Vector3, fn: Vector3, hang: bool) -> void:
		var r := cell_rect(sp["cell"])
		var u0 := r.position.x
		var u1 := r.end.x
		var v_attach := r.position.y if hang else r.end.y
		var v_free := r.end.y if hang else r.position.y
		var w0 := Color(1, 1, 1, 0.25)
		var w1 := Color(1, 1, 1, 1.0)
		var i0 := b.add(base - S, fn, Vector2(u0, v_attach), w0)
		var i1 := b.add(base + S, fn, Vector2(u1, v_attach), w0)
		var i2 := b.add(base + S + U, fn, Vector2(u1, v_free), w1)
		var i3 := b.add(base - S + U, fn, Vector2(u0, v_free), w1)
		b.quad(i0, i1, i2, i3)


## Builds one tree variant. Returns {hi, lo, height, trunk_r}. Cached by
## species + seed (+ material overrides key).
## `shape_over` replaces entries of the species' shape (e.g. a longer bare
## trunk: {"lengths": [...], "kid_start": [...]}).
static func tree(species: String, seed_value: int, bark_over: Dictionary = {}, leaf_over: Dictionary = {}, shape_over: Dictionary = {}) -> Dictionary:
	var key := "%s_%d_%s_%s_%s" % [species, seed_value, str(bark_over), str(leaf_over), str(shape_over)]
	if _trees.has(key):
		return _trees[key]
	var g := TreeGen.new()
	g.rng.seed = seed_value
	var shape: Dictionary = (SPECIES[species] as Dictionary).duplicate()
	for k in shape_over:
		shape[k] = shape_over[k]
	g.sp = shape
	g.grow()
	g.leaf_hi.shade_crown()
	g.leaf_lo.shade_crown()
	var height := maxf(g.top, 1.0)
	var bark_key := species if BARK.has(species) else "shrub"
	var bm := bark_material(bark_key, height, bark_over)
	var lm := leaf_material(species, height, leaf_over)
	var hi := ArrayMesh.new()
	g.bark_hi.commit(hi, bm)
	g.leaf_hi.commit(hi, lm)
	var lo := ArrayMesh.new()
	g.bark_lo.commit(lo, bm)
	g.leaf_lo.commit(lo, lm)
	# the low-detail bark on its own: for solid collision that follows the
	# real trunk, roots and boughs (no leaves)
	var bark_only := ArrayMesh.new()
	g.bark_lo.commit(bark_only, bm)
	var out := {"hi": hi, "lo": lo, "bark": bark_only, "height": height, "trunk_r": float(shape["trunk_r"]), "tips": g.tips}
	_trees[key] = out
	return out


# ================================================================ crown clusters

## A leafy crown of unit radius built from leaf cards (no trunk): a drop-in
## replacement for the old lumpy canopy blobs. Scale it to the crown size.
## Use with leaf_material("cluster", ...) or any leaf material.
static func cluster(seed_value: int, cards: int = 46, cell: int = CELL_BROAD, squash: float = 0.8, card_size: float = 0.62) -> ArrayMesh:
	var key := "cluster_%d_%d_%d_%s_%s" % [seed_value, cards, cell, str(squash), str(card_size)]
	if _trees.has(key):
		return _trees[key]
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var b := Buf.new()
	var r := TreeGen.cell_rect(cell)
	for i in cards:
		# points spread through the volume, biased toward the surface
		var d := Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1))
		if d.length() > 1.0 or d.length() < 0.01:
			d = d.normalized() * rng.randf_range(0.3, 1.0)
		var u := pow(rng.randf(), 0.45)
		var p := d.normalized() * u * 0.82
		p.y *= squash
		var out := p.normalized() if p.length() > 0.05 else Vector3.UP
		var up := (out * 0.6 + Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.4, 1), rng.randf_range(-1, 1)).normalized() * 0.6 + Vector3(0, 0.3, 0)).normalized()
		var sz := card_size * rng.randf_range(0.75, 1.25)
		var side := TreeGen.perp(up).rotated(up, rng.randf() * TAU) * sz * 0.5
		var U := up * sz
		var base := p - U * 0.35
		for q in 2:
			var S := side if q == 0 else side.rotated(up, PI * 0.5)
			var fn := S.cross(U).normalized()
			var w0 := Color(1, 1, 1, 0.25)
			var w1 := Color(1, 1, 1, 1.0)
			var i0 := b.add(base - S, fn, Vector2(r.position.x, r.end.y), w0)
			var i1 := b.add(base + S, fn, Vector2(r.end.x, r.end.y), w0)
			var i2 := b.add(base + S + U, fn, Vector2(r.end.x, r.position.y), w1)
			var i3 := b.add(base - S + U, fn, Vector2(r.position.x, r.position.y), w1)
			b.quad(i0, i1, i2, i3)
	b.shade_crown()
	var m := b.to_mesh()
	_trees[key] = m
	return m


# ================================================================ planting helpers

## A MultiMesh whose per-instance colour goes to INSTANCE_CUSTOM (alpha 1).
static func multimesh(mesh: Mesh, mat: Material, items: Array, shadows: bool) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = items.size()
	for i in items.size():
		mm.set_instance_transform(i, items[i][0])
		var col: Color = items[i][1]
		col.a = 1.0
		mm.set_instance_custom_data(i, col)
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	if mat != null:
		mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mmi


## Groups tree instances into spatial chunks with a near mesh and a far mesh.
## `trees` is an Array of [variant Dictionary from tree(), Transform3D, Color].
static func plant_trees(parent: Node3D, trees: Array, chunk: float = 48.0, near_range: float = 95.0) -> void:
	var groups := {}
	var variants := {}
	for t in trees:
		var variant: Dictionary = t[0]
		var xf: Transform3D = t[1]
		var hi_mesh: Mesh = variant["hi"]
		var vid := str(hi_mesh.get_instance_id())
		variants[vid] = variant
		var key := "%d_%d_%s" % [int(floor(xf.origin.x / chunk)), int(floor(xf.origin.z / chunk)), vid]
		if not groups.has(key):
			groups[key] = [vid, []]
		groups[key][1].append([xf, t[2]])
	for key in groups:
		var vid: String = groups[key][0]
		var items: Array = groups[key][1]
		var variant: Dictionary = variants[vid]
		var hi := multimesh(variant["hi"], null, items, true)
		hi.visibility_range_end = near_range
		hi.visibility_range_end_margin = 6.0
		parent.add_child(hi)
		var lo := multimesh(variant["lo"], null, items, true)
		lo.visibility_range_begin = near_range
		lo.visibility_range_begin_margin = 6.0
		parent.add_child(lo)


## Chunked scatter of small plants. `items` = [Transform3D, Color]. Returns
## the created instances (so callers can scale density with quality).
static func scatter(parent: Node3D, mesh: Mesh, mat: Material, items: Array, shadows: bool, range_end: float, chunk: float = 32.0) -> Array[MultiMeshInstance3D]:
	var groups := {}
	for it in items:
		var xf: Transform3D = it[0]
		var key := Vector2i(int(floor(xf.origin.x / chunk)), int(floor(xf.origin.z / chunk)))
		if not groups.has(key):
			groups[key] = []
		groups[key].append(it)
	var out: Array[MultiMeshInstance3D] = []
	for key in groups:
		var mmi := multimesh(mesh, mat, groups[key], shadows)
		mmi.visibility_range_end = range_end
		mmi.visibility_range_end_margin = 4.0
		parent.add_child(mmi)
		out.append(mmi)
	return out


# ================================================================ plant geometry helpers

static func _pts(a: Vector3, b: Vector3) -> Array[Vector3]:
	var r: Array[Vector3] = [a, b]
	return r


static func _side_of(d: Vector3) -> Vector3:
	var s := d.cross(Vector3.UP)
	return s.normalized() if s.length() > 0.02 else Vector3.RIGHT


## A tapered, curving blade. `lean` is the horizontal drift at the tip.
static func _blade(b: Buf, base: Vector3, lean: Vector3, h: float, w: float, segs: int, c0: Color, c1: Color, twist: float = 0.0) -> void:
	var side := _side_of(lean if lean.length() > 0.001 else Vector3.FORWARD)
	side = side.rotated(Vector3.UP, twist)
	var prev_l := -1
	var prev_r := -1
	for s in segs + 1:
		var t := float(s) / segs
		var p := base + Vector3(0, h * t, 0) + lean * t * t
		var hw := w * 0.5 * pow(1.0 - t, 0.7) + 0.002
		var tng := (Vector3(0, h, 0) + lean * 2.0 * t).normalized()
		var nrm := side.cross(tng).normalized()
		var col := c0.lerp(c1, t)
		var l := b.add(p - side * hw, nrm, Vector2(0, t), col)
		var r := b.add(p + side * hw, nrm, Vector2(1, t), col)
		if s > 0:
			b.quad(prev_l, prev_r, r, l)
		prev_l = l
		prev_r = r


## A flat leaf or petal with a centre crease. `cup` lifts the edges (or the
## middle when negative); `droop` bends the tip down.
static func _leaf(b: Buf, base: Vector3, dir: Vector3, face: Vector3, length: float, width: float, c0: Color, c1: Color, segs: int = 4, cup: float = 0.15, droop: float = 0.0, round_tip: float = 0.0) -> void:
	var d := dir.normalized()
	var side := d.cross(face).normalized()
	if side.length() < 0.01:
		side = _side_of(d)
	var nrm := side.cross(d).normalized()
	if nrm.dot(face) < 0.0:
		nrm = -nrm
	var prev := [-1, -1, -1]
	for s in segs + 1:
		var t := float(s) / segs
		var w := width * 0.5 * lerpf(pow(sin(PI * pow(t, 0.75)), 0.85), sqrt(maxf(sin(PI * pow(t, 0.6)), 0.0)), round_tip)
		if s == segs:
			w = width * 0.04 * (1.0 - round_tip)
		var p := base + d * length * t - nrm * droop * length * t * t
		var col := c0.lerp(c1, t)
		var lift := nrm * w * cup
		var a := b.add(p - side * w + lift, nrm, Vector2(0, t), col)
		var m := b.add(p, nrm, Vector2(0.5, t), col)
		var e := b.add(p + side * w + lift, nrm, Vector2(1, t), col)
		if s > 0:
			b.quad(prev[0], prev[1], m, a)
			b.quad(prev[1], prev[2], e, m)
		prev = [a, m, e]


## A thin round stem through the given points.
static func _stem(b: Buf, pts: Array[Vector3], r0: float, r1: float, c0: Color, c1: Color, segs: int = 4) -> void:
	var count := pts.size()
	var side := TreeGen.perp((pts[1] - pts[0]).normalized())
	var base_i := b.count()
	for j in count:
		var d: Vector3 = (pts[mini(j + 1, count - 1)] - pts[maxi(j - 1, 0)]).normalized()
		side = (side - d * side.dot(d)).normalized()
		var bin := side.cross(d)
		var t := float(j) / (count - 1)
		var r := lerpf(r0, r1, t)
		var col := c0.lerp(c1, t)
		for i in segs + 1:
			var a := float(i) / segs * TAU
			var nrm := side * cos(a) + bin * sin(a)
			b.add(pts[j] + nrm * r, nrm, Vector2(float(i) / segs, t), col)
	for j in count - 1:
		for i in segs:
			var r0i := base_i + j * (segs + 1) + i
			var r1i := r0i + segs + 1
			b.tri(r0i + 1, r1i + 1, r1i)
			b.tri(r0i + 1, r1i, r0i)


## A curved stem polyline from base, rising h, drifting by `lean`, with the
## tip optionally arching down by `arch`.
static func _curve(base: Vector3, lean: Vector3, h: float, arch: float, steps: int = 6) -> Array[Vector3]:
	var pts: Array[Vector3] = []
	for i in steps + 1:
		var t := float(i) / steps
		pts.append(base + Vector3(0, h * sin(t * PI * 0.5) - arch * t * t * t, 0) + lean * t * t)
	return pts


static func _ball(b: Buf, ctr: Vector3, r: Vector3, col: Color, rings: int = 5, segs: int = 8, col_top: Color = Color(-1, 0, 0)) -> void:
	var base_i := b.count()
	var top_c := col if col_top.r < 0.0 else col_top
	for j in rings + 1:
		var phi := float(j) / rings * PI
		for i in segs + 1:
			var th := float(i) / segs * TAU
			var nrm := Vector3(sin(phi) * cos(th), cos(phi), sin(phi) * sin(th))
			b.add(ctr + nrm * r, nrm, Vector2(float(i) / segs, float(j) / rings), top_c.lerp(col, float(j) / rings))
	for j in rings:
		for i in segs:
			var a := base_i + j * (segs + 1) + i
			var d := a + segs + 1
			b.tri(a, a + 1, d + 1)
			b.tri(a, d + 1, d)


## A surface of revolution around `axis` (profile = [radius, height] pairs).
static func _lathe(b: Buf, base: Vector3, axis: Vector3, profile: Array, segs: int, c0: Color, c1: Color) -> void:
	var up := axis.normalized()
	var side := TreeGen.perp(up)
	var bin := side.cross(up)
	var base_i := b.count()
	var n := profile.size()
	for j in n:
		var pr: Vector2 = profile[j]
		var t := float(j) / (n - 1)
		var prev: Vector2 = profile[maxi(j - 1, 0)]
		var nxt: Vector2 = profile[mini(j + 1, n - 1)]
		var slope := nxt - prev
		for i in segs + 1:
			var a := float(i) / segs * TAU
			var radial := side * cos(a) + bin * sin(a)
			var nrm := (radial * slope.y - up * slope.x).normalized()
			b.add(base + radial * pr.x + up * pr.y, nrm, Vector2(float(i) / segs, t), c0.lerp(c1, t))
	for j in n - 1:
		for i in segs:
			var a := base_i + j * (segs + 1) + i
			var d := a + segs + 1
			b.tri(a + 1, d + 1, d)
			b.tri(a + 1, d, a)


# ================================================================ grasses

const GREEN_DARK := Color(0.22, 0.38, 0.14, 0.0)
const GREEN := Color(0.34, 0.54, 0.2, 0.0)
const GREEN_LIGHT := Color(0.5, 0.66, 0.28, 0.0)

## A grass tuft. Vertex colour is a shade multiplier (the grass shader
## multiplies by the instance tint).
static func grass_tuft(seed_value: int, blades: int = 16, h_min: float = 0.32, h_max: float = 0.78, spread: float = 0.34) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var b := Buf.new()
	for i in blades:
		var ang := rng.randf() * TAU
		var dist := sqrt(rng.randf()) * spread
		var base := Vector3(cos(ang) * dist, 0.0, sin(ang) * dist)
		var h := rng.randf_range(h_min, h_max)
		var w := rng.randf_range(0.03, 0.055)
		var lean := Vector3(cos(ang), 0.0, sin(ang)) * h * rng.randf_range(0.12, 0.5)
		var shade := rng.randf_range(0.82, 1.12)
		var c0 := Color(0.55 * shade, 0.55 * shade, 0.5 * shade)
		var c1 := Color(1.0 * shade, 1.02 * shade, 0.9 * shade)
		if rng.randf() < 0.12:
			c1 = Color(1.15, 1.05, 0.7)   # a sun-bleached blade
		_blade(b, base, lean, h, w, 5, c0, c1, rng.randf_range(-0.6, 0.6))
	# a few fine short blades filling the base of the tuft
	for i in int(blades * 0.4):
		var ang2 := rng.randf() * TAU
		var base2 := Vector3(cos(ang2), 0.0, sin(ang2)) * sqrt(rng.randf()) * spread * 0.7
		var h2 := rng.randf_range(h_min * 0.45, h_min * 0.9)
		var lean2 := Vector3(cos(ang2), 0.0, sin(ang2)) * h2 * rng.randf_range(0.3, 0.7)
		_blade(b, base2, lean2, h2, rng.randf_range(0.02, 0.035), 3, Color(0.5, 0.52, 0.46), Color(0.95, 1.0, 0.86), rng.randf_range(-0.6, 0.6))
	return b.to_mesh()


## Taller meadow grass with seed heads.
static func meadow_grass(seed_value: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var b := Buf.new()
	for i in 12:
		var ang := rng.randf() * TAU
		var dist := sqrt(rng.randf()) * 0.3
		var base := Vector3(cos(ang) * dist, 0.0, sin(ang) * dist)
		var h := rng.randf_range(0.6, 1.15)
		var lean := Vector3(cos(ang), 0.0, sin(ang)) * h * rng.randf_range(0.15, 0.45)
		_blade(b, base, lean, h, rng.randf_range(0.03, 0.045), 5, Color(0.5, 0.52, 0.45), Color(1.05, 1.05, 0.85))
	for i in 5:
		var ang := rng.randf() * TAU
		var base := Vector3(cos(ang), 0, sin(ang)) * rng.randf() * 0.2
		var h := rng.randf_range(0.9, 1.35)
		var lean := Vector3(cos(ang), 0, sin(ang)) * rng.randf_range(0.1, 0.3)
		var pts := _curve(base, lean, h, 0.08, 5)
		_stem(b, pts, 0.008, 0.005, Color(0.7, 0.72, 0.55), Color(1.1, 1.0, 0.7), 3)
		var tip := pts[pts.size() - 1]
		var d := (tip - pts[pts.size() - 2]).normalized()
		for k in 7:
			var t := float(k) / 7.0
			var at := tip - d * t * 0.18
			var sd := TreeGen.perp(d).rotated(d, k * 2.4)
			_leaf(b, at, (d + sd * 0.6).normalized(), sd, 0.05, 0.02, Color(1.2, 1.05, 0.65), Color(1.3, 1.15, 0.7), 2, 0.0)
	return b.to_mesh()


# ================================================================ flowers and herbs

## Clover: trefoil leaves close to the ground and a few pompom flowers.
## The pompoms take the instance tint.
static func clover(seed_value: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var b := Buf.new()
	for i in 12:
		var ang := rng.randf() * TAU
		var base := Vector3(cos(ang), 0, sin(ang)) * sqrt(rng.randf()) * 0.3
		var h := rng.randf_range(0.05, 0.13)
		var top := base + Vector3(0, h, 0)
		_stem(b, _pts(base, top), 0.006, 0.005, Color(0.3, 0.48, 0.2, 0), Color(0.35, 0.55, 0.22, 0), 3)
		var rot := rng.randf() * TAU
		var col := Color(0.26, 0.5, 0.2, 0).lerp(Color(0.36, 0.6, 0.26, 0), rng.randf())
		for k in 3:
			var a := rot + k * TAU / 3.0
			var dir := Vector3(cos(a), 0.12, sin(a))
			_leaf(b, top, dir, Vector3.UP, 0.075, 0.07, col.darkened(0.15), col.lightened(0.15), 3, -0.2, 0.0, 1.0)
	for i in rng.randi_range(1, 3):
		var ang := rng.randf() * TAU
		var base := Vector3(cos(ang), 0, sin(ang)) * rng.randf() * 0.25
		var top := base + Vector3(0, rng.randf_range(0.14, 0.22), 0)
		_stem(b, _pts(base, top), 0.006, 0.005, Color(0.3, 0.48, 0.2, 0), Color(0.35, 0.52, 0.22, 0), 3)
		_ball(b, top + Vector3(0, 0.025, 0), Vector3(0.03, 0.03, 0.03), Color(0.85, 0.85, 0.85, 1), 4, 6, Color(1, 1, 1, 1))
	return b.to_mesh()


## Daisies: white rays (tinted) round a raised golden disc.
static func daisy(seed_value: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var b := Buf.new()
	for i in 5:
		var ang := rng.randf() * TAU
		_leaf(b, Vector3.ZERO, Vector3(cos(ang), 0.35, sin(ang)), Vector3.UP, rng.randf_range(0.12, 0.18), 0.045, GREEN_DARK, GREEN, 3, 0.2, 0.3)
	for f in rng.randi_range(2, 4):
		var ang := rng.randf() * TAU
		var base := Vector3(cos(ang), 0, sin(ang)) * rng.randf() * 0.16
		var h := rng.randf_range(0.24, 0.46)
		var pts := _curve(base, Vector3(cos(ang), 0, sin(ang)) * rng.randf_range(0.02, 0.08), h, 0.0, 4)
		_stem(b, pts, 0.008, 0.006, GREEN_DARK, GREEN, 4)
		var top := pts[pts.size() - 1]
		var face := (Vector3.UP + Vector3(cos(ang), 0, sin(ang)) * 0.35).normalized()
		var s1 := TreeGen.perp(face)
		var rays := 14
		for k in rays:
			var a := float(k) / rays * TAU
			var dir := (s1.rotated(face, a) + face * 0.08).normalized()
			_leaf(b, top + dir * 0.012, dir, face, 0.065, 0.016, Color(0.92, 0.92, 0.9, 1), Color(1, 1, 1, 1), 2, 0.1, 0.15)
		_lathe(b, top - face * 0.004, face, [Vector2(0.0, 0.0), Vector2(0.018, 0.004), Vector2(0.016, 0.012), Vector2(0.0, 0.017)], 8, Color(0.95, 0.68, 0.12, 0), Color(1.0, 0.82, 0.25, 0))
	return b.to_mesh()


## Bellflowers: arching stems with nodding bells (tinted).
static func bellflower(seed_value: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var b := Buf.new()
	for i in 4:
		var ang := rng.randf() * TAU
		_leaf(b, Vector3.ZERO, Vector3(cos(ang), 0.5, sin(ang)), Vector3.UP, rng.randf_range(0.1, 0.16), 0.05, GREEN_DARK, GREEN, 3, 0.2, 0.2)
	for s in rng.randi_range(2, 3):
		var ang := rng.randf() * TAU
		var dir := Vector3(cos(ang), 0, sin(ang))
		var h := rng.randf_range(0.35, 0.55)
		var pts := _curve(dir * 0.03, dir * rng.randf_range(0.12, 0.2), h, 0.08, 6)
		_stem(b, pts, 0.008, 0.005, GREEN_DARK, GREEN, 4)
		for k in rng.randi_range(3, 4):
			var t := 0.5 + k * 0.16
			var at := pts[clampi(int(t * (pts.size() - 1)), 0, pts.size() - 1)]
			var bell_dir := (Vector3.DOWN + dir * 0.4 + TreeGen.perp(dir) * rng.randf_range(-0.3, 0.3)).normalized()
			var hang := at + Vector3(0, -0.01, 0)
			var sc := rng.randf_range(0.8, 1.15)
			_lathe(b, hang, bell_dir, [
				Vector2(0.004, 0.0), Vector2(0.016 * sc, 0.012 * sc), Vector2(0.022 * sc, 0.035 * sc),
				Vector2(0.028 * sc, 0.055 * sc), Vector2(0.038 * sc, 0.065 * sc),
			], 7, Color(0.8, 0.8, 0.85, 1), Color(1, 1, 1, 1))
	return b.to_mesh()


## Lupines: tall conical spikes of florets (tinted, paler towards the tip)
## above palmate leaves.
static func lupine(seed_value: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var b := Buf.new()
	for l in 3:
		var ang := rng.randf() * TAU
		var dir := Vector3(cos(ang), 0, sin(ang))
		var lh := rng.randf_range(0.12, 0.22)
		var top := dir * 0.06 + Vector3(0, lh, 0)
		_stem(b, _pts(Vector3.ZERO, top), 0.006, 0.005, GREEN_DARK, GREEN, 3)
		for k in 7:
			var a := float(k) / 7.0 * TAU
			_leaf(b, top, Vector3(cos(a), -0.15, sin(a)), Vector3.UP, 0.08, 0.022, GREEN, GREEN_LIGHT, 3, 0.3, 0.1)
	for s in rng.randi_range(1, 3):
		var ang := rng.randf() * TAU
		var dir := Vector3(cos(ang), 0, sin(ang))
		var h := rng.randf_range(0.55, 0.9)
		var pts := _curve(dir * rng.randf() * 0.08, dir * rng.randf_range(0.0, 0.06), h, 0.0, 6)
		_stem(b, pts, 0.01, 0.006, GREEN_DARK, GREEN, 4)
		var florets := 26
		for k in florets:
			var t := 0.45 + 0.55 * float(k) / florets
			var at := pts[0].lerp(pts[pts.size() - 1], t)
			var radius := 0.035 * (1.0 - (t - 0.45) / 0.55 * 0.75)
			var a := k * 2.39996
			var out := Vector3(cos(a), 0.25, sin(a)).normalized()
			var shade := lerpf(0.8, 1.15, (t - 0.45) / 0.55)
			var col := Color(shade, shade, shade, 1)
			_leaf(b, at + out * radius * 0.3, out, Vector3.UP, radius * 1.4, radius * 1.3, col.darkened(0.1), col, 2, 0.4, 0.0, 1.0)
	return b.to_mesh()


## Tulips: a cup of six petals (tinted) on a stem with two broad leaves.
static func tulip(seed_value: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var b := Buf.new()
	for f in rng.randi_range(1, 3):
		var ang := rng.randf() * TAU
		var dir := Vector3(cos(ang), 0, sin(ang))
		var base := dir * rng.randf() * 0.12
		var h := rng.randf_range(0.3, 0.45)
		var pts := _curve(base, dir * rng.randf_range(0.0, 0.05), h, 0.0, 4)
		_stem(b, pts, 0.008, 0.007, GREEN_DARK, GREEN, 4)
		for k in 2:
			var la := ang + PI * k + rng.randf_range(-0.4, 0.4)
			_leaf(b, base, Vector3(cos(la), 1.6, sin(la)), Vector3(cos(la), 0, sin(la)), rng.randf_range(0.2, 0.28), 0.07, GREEN_DARK, GREEN_LIGHT, 4, 0.45, 0.35)
		var top := pts[pts.size() - 1]
		for k in 6:
			var a := float(k) / 6.0 * TAU + (0.5 if k >= 3 else 0.0)
			var out := Vector3(cos(a), 0.0, sin(a))
			var pdir := (Vector3.UP * 1.0 + out * 0.25).normalized()
			var inner := 0.75 if k >= 3 else 1.0
			_leaf(b, top + out * 0.012 * inner, pdir, out, 0.075, 0.055, Color(0.75, 0.75, 0.75, 1), Color(1, 1, 1, 1), 3, -0.5, -0.25, 0.8)
	return b.to_mesh()


## Reeds and cattails for the water's edge.
static func reeds(seed_value: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var b := Buf.new()
	for i in 14:
		var ang := rng.randf() * TAU
		var base := Vector3(cos(ang), 0, sin(ang)) * sqrt(rng.randf()) * 0.35
		var h := rng.randf_range(1.0, 1.8)
		var lean := Vector3(cos(ang), 0, sin(ang)) * h * rng.randf_range(0.08, 0.3)
		_blade(b, base, lean, h, rng.randf_range(0.035, 0.05), 5, Color(0.25, 0.38, 0.18, 0), Color(0.55, 0.62, 0.3, 0), rng.randf_range(-0.4, 0.4))
	for i in rng.randi_range(2, 4):
		var ang := rng.randf() * TAU
		var base := Vector3(cos(ang), 0, sin(ang)) * rng.randf() * 0.25
		var h := rng.randf_range(1.2, 1.7)
		var pts := _curve(base, Vector3(cos(ang), 0, sin(ang)) * 0.05, h, 0.0, 4)
		_stem(b, pts, 0.01, 0.007, Color(0.3, 0.42, 0.2, 0), Color(0.42, 0.5, 0.25, 0), 4)
		var top := pts[pts.size() - 1]
		_lathe(b, top - Vector3(0, 0.3, 0), Vector3.UP, [
			Vector2(0.008, 0.0), Vector2(0.03, 0.02), Vector2(0.034, 0.12), Vector2(0.03, 0.24), Vector2(0.008, 0.26),
		], 7, Color(0.36, 0.22, 0.12, 0), Color(0.45, 0.28, 0.15, 0))
		_stem(b, _pts(top - Vector3(0, 0.04, 0), top + Vector3(0, 0.12, 0)), 0.004, 0.002, Color(0.5, 0.45, 0.3, 0), Color(0.6, 0.55, 0.35, 0), 3)
	return b.to_mesh()


## A raft of lily pads (with a notch) and sometimes a water lily (tinted).
static func lily_pads(seed_value: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var b := Buf.new()
	for i in rng.randi_range(3, 6):
		var ang := rng.randf() * TAU
		var ctr := Vector3(cos(ang), 0, sin(ang)) * sqrt(rng.randf()) * 0.9
		var r := rng.randf_range(0.22, 0.48)
		var notch := rng.randf() * TAU
		var segs := 18
		var col := Color(0.24, 0.45, 0.2, 0).lerp(Color(0.36, 0.55, 0.24, 0), rng.randf())
		var c := b.add(ctr + Vector3(0, 0.012, 0), Vector3.UP, Vector2(0.5, 0.5), col.darkened(0.1))
		var prev := -1
		var first := -1
		for s in segs + 1:
			var a := notch + 0.22 + float(s) / segs * (TAU - 0.44)
			var p := ctr + Vector3(cos(a) * r, 0.0, sin(a) * r)
			var k := b.add(p, Vector3.UP, Vector2(0, 0), col.lightened(0.12))
			if s > 0:
				b.tri(c, prev, k)
			else:
				first = k
			prev = k
		b.tri(c, prev, first)
	if rng.randf() < 0.55:
		var ctr := Vector3(rng.randf_range(-0.4, 0.4), 0.02, rng.randf_range(-0.4, 0.4))
		for ring in 2:
			var n := 8
			for k in n:
				var a := float(k) / n * TAU + ring * 0.4
				var out := Vector3(cos(a), 0, sin(a))
				var lift := 0.55 + ring * 0.6
				_leaf(b, ctr, (out + Vector3(0, lift, 0)).normalized(), out, 0.1 - ring * 0.025, 0.05, Color(0.85, 0.85, 0.85, 1), Color(1, 1, 1, 1), 3, -0.3, 0.0, 0.6)
		_ball(b, ctr + Vector3(0, 0.02, 0), Vector3(0.02, 0.015, 0.02), Color(1.0, 0.82, 0.25, 0), 3, 6)
	return b.to_mesh()


## A fern with arching fronds made of paired leaflets.
static func fern(seed_value: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var b := Buf.new()
	var fronds := rng.randi_range(7, 10)
	for f in fronds:
		var ang := float(f) / fronds * TAU + rng.randf_range(-0.25, 0.25)
		var dir := Vector3(cos(ang), 0, sin(ang))
		var length := rng.randf_range(0.7, 1.15)
		var rise := rng.randf_range(0.4, 0.65)
		var steps := 12
		var pts: Array[Vector3] = []
		for i in steps + 1:
			var t := float(i) / steps
			pts.append(dir * length * t + Vector3(0, sin(t * PI * 0.85) * length * rise - t * t * 0.15, 0))
		_stem(b, pts, 0.008, 0.003, Color(0.25, 0.36, 0.16, 0), Color(0.36, 0.5, 0.2, 0), 3)
		for i in range(1, steps):
			var t := float(i) / steps
			var at := pts[i]
			var d := (pts[i + 1] - pts[i - 1]).normalized()
			var side := d.cross(Vector3.UP).normalized()
			var L := sin(t * PI) * 0.17 * length + 0.02
			var col0 := Color(0.2, 0.4, 0.15, 0).lerp(Color(0.32, 0.55, 0.2, 0), t)
			var col1 := col0.lightened(0.18)
			for sgn: float in [-1.0, 1.0]:
				var ldir := (side * sgn + d * 0.55).normalized()
				_leaf(b, at, ldir, Vector3.UP, L, L * 0.32, col0, col1, 3, 0.15, 0.25)
	return b.to_mesh()


## Ivy hanging down a wall: leaf cards on strands in the XY plane, facing +Z,
## hanging from y = height/2 down. Use with leaf_material().
static func ivy(width: float, height: float, seed_value: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var b := Buf.new()
	var r := TreeGen.cell_rect(CELL_BROAD)
	var strands := maxi(2, int(width / 0.28))
	for s in strands:
		var x := -width * 0.5 + (float(s) + rng.randf()) / strands * width
		var length := height * rng.randf_range(0.45, 1.0)
		var y := height * 0.5
		while y > height * 0.5 - length:
			var sz := rng.randf_range(0.3, 0.5)
			var ang := rng.randf_range(-0.6, 0.6) + PI
			var up := Vector3(sin(ang), cos(ang), 0.0) * sz
			var side := Vector3(cos(ang), -sin(ang), 0.0) * sz * 0.5
			var base := Vector3(x + rng.randf_range(-0.06, 0.06), y, rng.randf_range(0.03, 0.1))
			var ao := rng.randf_range(0.55, 1.0)
			var c0 := Color(ao, ao, ao, 0.2)
			var c1 := Color(ao, ao, ao, 1.0)
			var nrm := Vector3(0, 0.25, 1).normalized()
			var i0 := b.add(base - side, nrm, Vector2(r.position.x, r.end.y), c0)
			var i1 := b.add(base + side, nrm, Vector2(r.end.x, r.end.y), c0)
			var i2 := b.add(base + side + up, nrm, Vector2(r.end.x, r.position.y), c1)
			var i3 := b.add(base - side + up, nrm, Vector2(r.position.x, r.position.y), c1)
			b.quad(i0, i1, i2, i3)
			y -= sz * rng.randf_range(0.35, 0.6)
			x += rng.randf_range(-0.04, 0.04)
	return b.to_mesh()


# ================================================================ glowing plants
# Vertex alpha = glow amount (see glow_flora.gdshader).

## Glowbulbs: curling stalks, each ending in a luminous orb.
static func glowbulb(seed_value: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var b := Buf.new()
	for i in 4:
		var ang := rng.randf() * TAU
		_leaf(b, Vector3.ZERO, Vector3(cos(ang), 0.3, sin(ang)), Vector3.UP, rng.randf_range(0.14, 0.22), 0.07, Color(0.16, 0.3, 0.22, 0), Color(0.24, 0.42, 0.3, 0.05), 3, 0.3, 0.3)
	for s in rng.randi_range(4, 7):
		var ang := rng.randf() * TAU
		var dir := Vector3(cos(ang), 0, sin(ang))
		var h := rng.randf_range(0.28, 0.62)
		var pts := _curve(dir * 0.02, dir * rng.randf_range(0.08, 0.2), h, rng.randf_range(0.0, 0.08), 6)
		_stem(b, pts, 0.008, 0.005, Color(0.2, 0.32, 0.25, 0.05), Color(0.35, 0.55, 0.5, 0.3), 4)
		var top := pts[pts.size() - 1]
		var r := rng.randf_range(0.035, 0.07)
		_ball(b, top + Vector3(0, r * 0.8, 0), Vector3(r, r * 1.15, r), Color(0.6, 0.85, 0.9, 0.55), 5, 8, Color(0.9, 1.0, 1.0, 0.8))
	return b.to_mesh()


## Lantern flowers: arching stems hung with glowing paper-lantern bells.
static func lantern_flower(seed_value: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var b := Buf.new()
	for i in 5:
		var ang := rng.randf() * TAU
		_leaf(b, Vector3.ZERO, Vector3(cos(ang), 0.6, sin(ang)), Vector3.UP, rng.randf_range(0.16, 0.26), 0.06, Color(0.18, 0.32, 0.18, 0), Color(0.3, 0.46, 0.24, 0), 3, 0.3, 0.4)
	for s in rng.randi_range(1, 3):
		var ang := rng.randf() * TAU
		var dir := Vector3(cos(ang), 0, sin(ang))
		var h := rng.randf_range(0.5, 0.85)
		var pts := _curve(Vector3.ZERO, dir * rng.randf_range(0.2, 0.32), h, 0.18, 7)
		_stem(b, pts, 0.01, 0.005, Color(0.2, 0.32, 0.18, 0), Color(0.3, 0.42, 0.22, 0), 4)
		for k in rng.randi_range(2, 3):
			var t := 0.55 + k * 0.2
			var at := pts[clampi(int(t * (pts.size() - 1)), 1, pts.size() - 1)]
			var drop := rng.randf_range(0.03, 0.06)
			_stem(b, _pts(at, at + Vector3(0, -drop, 0)), 0.003, 0.003, Color(0.25, 0.35, 0.2, 0), Color(0.25, 0.35, 0.2, 0), 3)
			var sc := rng.randf_range(0.8, 1.2)
			var hang := at + Vector3(0, -drop, 0)
			_lathe(b, hang, Vector3.DOWN, [
				Vector2(0.006, 0.0), Vector2(0.03 * sc, 0.015 * sc), Vector2(0.045 * sc, 0.045 * sc),
				Vector2(0.042 * sc, 0.075 * sc), Vector2(0.022 * sc, 0.095 * sc), Vector2(0.03 * sc, 0.1 * sc),
			], 8, Color(0.9, 0.7, 0.45, 0.6), Color(1.0, 0.9, 0.7, 1.0))
	return b.to_mesh()


## Spore puffs: dandelion-like globes of glowing filaments.
static func spore_puff(seed_value: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var b := Buf.new()
	for s in rng.randi_range(2, 4):
		var ang := rng.randf() * TAU
		var dir := Vector3(cos(ang), 0, sin(ang))
		var h := rng.randf_range(0.25, 0.55)
		var pts := _curve(dir * rng.randf() * 0.08, dir * rng.randf_range(0.02, 0.1), h, 0.0, 4)
		_stem(b, pts, 0.006, 0.004, Color(0.3, 0.38, 0.3, 0.0), Color(0.5, 0.6, 0.55, 0.25), 3)
		var top := pts[pts.size() - 1]
		var r := rng.randf_range(0.06, 0.1)
		_ball(b, top, Vector3(r, r, r) * 0.35, Color(0.8, 0.9, 0.9, 0.7), 3, 6)
		for k in 34:
			var y := 1.0 - 2.0 * (float(k) + 0.5) / 34.0
			var rr := sqrt(1.0 - y * y)
			var a := k * 2.39996
			var out := Vector3(cos(a) * rr, y, sin(a) * rr)
			var face := TreeGen.perp(out)
			_leaf(b, top + out * r * 0.3, out, face, r * 0.75, 0.012, Color(0.8, 0.9, 0.9, 0.35), Color(1.0, 1.0, 1.0, 1.0), 1, 0.0)
	return b.to_mesh()


## Glow-caps: smooth mushroom caps with luminous spots and gills.
static func glowcaps(seed_value: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var b := Buf.new()
	for m in rng.randi_range(3, 6):
		var base := Vector3(rng.randf_range(-0.3, 0.3), 0, rng.randf_range(-0.3, 0.3))
		var h := rng.randf_range(0.14, 0.5)
		var cap := h * rng.randf_range(0.5, 0.75)
		var lean := Vector3(rng.randf_range(-0.08, 0.08), 0, rng.randf_range(-0.08, 0.08)) * h
		var top := base + Vector3(0, h, 0) + lean
		var pts: Array[Vector3] = [base, base + Vector3(0, h * 0.5, 0) + lean * 0.4, top]
		_stem(b, pts, cap * 0.2, cap * 0.15, Color(0.85, 0.88, 0.9, 0.15), Color(0.9, 0.95, 1.0, 0.3), 6)
		var up := (Vector3.UP + lean * 2.0).normalized()
		_lathe(b, top - up * cap * 0.1, up, [
			Vector2(cap * 0.15, -0.002), Vector2(cap, 0.0), Vector2(cap * 0.96, cap * 0.18),
			Vector2(cap * 0.75, cap * 0.42), Vector2(cap * 0.4, cap * 0.58), Vector2(0.0, cap * 0.62),
		], 12, Color(0.35, 0.6, 0.85, 0.55), Color(0.55, 0.8, 1.0, 0.8))
		# gills underneath (glow brightest)
		var side := TreeGen.perp(up)
		for g in 10:
			var a := float(g) / 10.0 * TAU
			var dir := side.rotated(up, a)
			_leaf(b, top - up * cap * 0.08 + dir * cap * 0.15, dir, -up, cap * 0.8, cap * 0.08, Color(0.7, 0.9, 1.0, 1.0), Color(0.7, 0.9, 1.0, 0.8), 1, 0.0)
		# spots
		for s in 6:
			var a := rng.randf() * TAU
			var u := rng.randf_range(0.25, 0.75)
			var radial := side.rotated(up, a)
			var p := top - up * cap * 0.1 + radial * cap * (1.0 - u * 0.7) * 0.92 + up * cap * (0.18 + u * 0.4)
			_ball(b, p, Vector3(cap * 0.09, cap * 0.04, cap * 0.09), Color(0.9, 1.0, 1.0, 1.0), 2, 6)
	return b.to_mesh()
