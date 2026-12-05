extends RefCounted
## Building blocks for the Forgotten Swamp: boardwalks on stilts, stilt
## huts, the sunken chapel, the giant ribcage, boats, lanterns, totems,
## signposts and the swamp's plants (hanging moss, cypress knees, pitcher
## plants, duckweed, mangrove prop roots, bracket fungus).
## Everything is generated; materials are shared through small caches.

const ML := preload("res://scripts/world/mesh_lib.gd")
const FL := preload("res://scripts/world/flora.gd")
const FX := preload("res://scripts/gameplay/fx.gd")
const CK := preload("res://scripts/gameplay/creature_kit.gd")

static var _mats := {}


# ================================================================ materials

## Weathered swamp timber. `grain` is the object-space grain direction;
## `planks` cuts plank gaps across `plank_axis` every `width` metres.
static func wood(grain: Vector3 = Vector3.UP, plank_axis: Vector3 = Vector3.RIGHT, width: float = 0.0, tone: int = 0) -> ShaderMaterial:
	var key := "wood_%s_%s_%s_%d" % [str(grain), str(plank_axis), str(width), tone]
	if _mats.has(key):
		return _mats[key]
	var cols := [[Color(0.4, 0.3, 0.2), Color(0.17, 0.12, 0.08)], [Color(0.34, 0.3, 0.24), Color(0.14, 0.13, 0.1)], [Color(0.46, 0.33, 0.2), Color(0.2, 0.13, 0.08)]]
	var c: Array = cols[tone % cols.size()]
	var m := ML.shader_mat("res://shaders/wood.gdshader", {
		"wood_color": c[0], "wood_dark": c[1], "grain_axis": grain,
		"plank_axis": plank_axis, "plank_width": width, "weathering": 0.65})
	_mats[key] = m
	return m


static func stone(moss: float = 0.7, masonry: float = 0.0, col: Color = Color(0.4, 0.4, 0.36)) -> ShaderMaterial:
	var key := "stone_%s_%s_%s" % [str(moss), str(masonry), str(col)]
	if _mats.has(key):
		return _mats[key]
	var m := ML.shader_mat("res://shaders/rock.gdshader", {
		"stone_color": col, "moss_amount": moss, "masonry": masonry,
		"block_size": Vector2(0.9, 0.42), "moss_color": Color(0.22, 0.34, 0.12)})
	_mats[key] = m
	return m


static func bone() -> StandardMaterial3D:
	if _mats.has("bone"):
		return _mats["bone"]
	var m := CK.mat("cap", Color(0.78, 0.74, 0.62))
	m.roughness = 0.75
	_mats["bone"] = m
	return m


static func rope() -> StandardMaterial3D:
	if _mats.has("rope"):
		return _mats["rope"]
	var m := CK.mat("bark", Color(0.42, 0.36, 0.25))
	_mats["rope"] = m
	return m


static func lantern_glass(col: Color) -> StandardMaterial3D:
	var key := "lglass_" + str(col)
	if _mats.has(key):
		return _mats[key]
	var m := ML.emissive(col, 3.0)
	_mats[key] = m
	return m


static func iron() -> StandardMaterial3D:
	if _mats.has("iron"):
		return _mats["iron"]
	var m := ML.std(Color(0.16, 0.15, 0.14), 0.55, 0.6)
	_mats["iron"] = m
	return m


# ================================================================ small helpers

static func box_body(parent: Node3D, size: Vector3, xf: Transform3D) -> void:
	var b := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	b.add_child(cs)
	parent.add_child(b)
	b.transform = xf


static func cyl_body(parent: Node3D, radius: float, height: float, pos: Vector3) -> void:
	var b := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var c := CylinderShape3D.new()
	c.radius = radius
	c.height = height
	cs.shape = c
	b.add_child(cs)
	parent.add_child(b)
	b.position = pos


static func part(parent: Node3D, mesh: Mesh, mat: Material, xf: Transform3D, shadows: bool = true) -> MeshInstance3D:
	var mi := ML.mesh_instance(mesh, mat, shadows)
	mi.transform = xf
	parent.add_child(mi)
	return mi


static func rope_between(parent: Node3D, a: Vector3, b: Vector3, sag: float, r: float = 0.025) -> void:
	var pts: Array[Vector3] = []
	for i in 9:
		var t := float(i) / 8.0
		pts.append(a.lerp(b, t) + Vector3(0, -sag * sin(t * PI), 0))
	var radii: Array[float] = []
	for i in pts.size():
		radii.append(r)
	parent.add_child(ML.mesh_instance(CK.tube(pts, radii, 5), rope(), false))


# ================================================================ boardwalks

## A raised boardwalk along `pts` (each point's y is the deck height): a
## planked deck, crooked posts sunk into the mire, rope rails strung on
## some stretches, and here and there a missing plank or a hanging lantern.
## Returns lantern positions (for lights).
static func boardwalk(parent: Node3D, pts: Array, width: float, rng: RandomNumberGenerator, rails: bool = true) -> Array[Vector3]:
	var lanterns: Array[Vector3] = []
	var root := Node3D.new()
	parent.add_child(root)
	var deck_mat := wood(Vector3.RIGHT, Vector3.FORWARD, 0.3, 0)
	var post_mat := wood(Vector3.UP, Vector3.RIGHT, 0.0, 1)
	var beam_mat := wood(Vector3.FORWARD, Vector3.RIGHT, 0.0, 1)
	var post_mesh := ML.cylinder(0.11, 0.14, 1.0, 7)
	var post_xfs := []
	var walked := 0.0
	for i in pts.size() - 1:
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[i + 1]
		var d := b - a
		var len := d.length()
		if len < 0.1:
			continue
		var fwd := d / len
		var flat := Vector3(fwd.x, 0, fwd.z).normalized()
		var right := flat.cross(Vector3.UP).normalized()
		var up := right.cross(fwd).normalized()
		var basis := Basis(right, up, -fwd)
		var mid := (a + b) * 0.5
		var th := 0.12
		# deck (local x across, z along)
		var deck := ML.box(Vector3(width, th, len + 0.06))
		part(root, deck, deck_mat, Transform3D(basis, mid - up * th * 0.5))
		# stringers under the deck edges
		for side: float in [-1.0, 1.0]:
			part(root, ML.box(Vector3(0.14, 0.18, len)), beam_mat, Transform3D(basis, mid + right * side * (width * 0.5 - 0.1) - up * (th + 0.09)))
		box_body(root, Vector3(width, 0.3, len + 0.05), Transform3D(basis, mid - up * 0.15))
		# posts every ~2.4 m on both sides
		var n := maxi(int(len / 2.4), 1)
		for k in n + 1:
			var t := float(k) / n
			if k == 0 and i > 0:
				continue
			var p := a.lerp(b, t)
			for side: float in [-1.0, 1.0]:
				var pp := p + right * side * (width * 0.5 - 0.05)
				var bottom := -2.6
				var h := pp.y - bottom
				var lean := Basis(Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).normalized(), rng.randf_range(0.0, 0.06))
				var top_extra := 0.9 if rails and side > 0.0 else rng.randf_range(0.05, 0.3)
				post_xfs.append([Transform3D(lean.scaled(Vector3(1, h + top_extra, 1)), Vector3(pp.x, bottom + (h + top_extra) * 0.5, pp.z)), Color(1, 1, 1)])
			# a lantern now and then on the rail side
			walked += len / n
			if rails and walked > 18.0 and rng.randf() < 0.5:
				walked = 0.0
				lanterns.append(p + right * (width * 0.5 - 0.05) + Vector3(0, 1.05, 0))
		# the rope rail on the right side
		if rails:
			var ra := a + right * (width * 0.5 - 0.05) + Vector3(0, 0.85, 0)
			var rb := b + right * (width * 0.5 - 0.05) + Vector3(0, 0.85, 0)
			rope_between(root, ra, rb, 0.18)
	var mm := FL.multimesh(post_mesh, post_mat, post_xfs, true)
	root.add_child(mm)
	for lp in lanterns:
		lantern(root, lp + Vector3(0, 0.05, 0), Color(1.0, 0.72, 0.35), false)
	return lanterns


# ================================================================ lanterns

## An iron lantern with a warm glow (and, if `light`, a real light).
static func lantern(parent: Node3D, pos: Vector3, col: Color, light: bool, hang: bool = false) -> Node3D:
	var root := Node3D.new()
	root.position = pos
	parent.add_child(root)
	var ir := iron()
	if hang:
		part(root, ML.cylinder(0.008, 0.008, 0.35, 4), ir, Transform3D(Basis(), Vector3(0, 0.25, 0)), false)
	part(root, ML.cylinder(0.12, 0.09, 0.05, 8), ir, Transform3D(Basis(), Vector3(0, 0.07, 0)), false)
	part(root, ML.cylinder(0.05, 0.09, 0.06, 8), ir, Transform3D(Basis(), Vector3(0, -0.13, 0)), false)
	part(root, ML.cylinder(0.075, 0.075, 0.18, 8), lantern_glass(col), Transform3D(Basis(), Vector3(0, -0.03, 0)), false)
	for k in 4:
		var a := float(k) / 4.0 * TAU + 0.4
		part(root, ML.box(Vector3(0.012, 0.2, 0.012)), ir, Transform3D(Basis(), Vector3(cos(a) * 0.085, -0.03, sin(a) * 0.085)), false)
	if light:
		var l := OmniLight3D.new()
		l.light_color = col
		l.light_energy = 1.2
		l.omni_range = 7.0
		l.shadow_enabled = false
		root.add_child(l)
	return root


## A crooked pole with a lantern hanging from a hook.
static func lantern_post(parent: Node3D, pos: Vector3, col: Color, light: bool, rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	root.position = pos
	parent.add_child(root)
	var pm := wood(Vector3.UP, Vector3.RIGHT, 0.0, 1)
	var h := rng.randf_range(2.4, 3.0)
	part(root, ML.trunk(h, 0.09, 0.06, Vector2(rng.randf_range(-0.1, 0.1), rng.randf_range(-0.1, 0.1)), rng.randi() % 999, 7, 5), pm, Transform3D(Basis(), Vector3(0, -0.4, 0)))
	cyl_body(root, 0.12, h, Vector3(0, h * 0.5 - 0.4, 0))
	part(root, ML.box(Vector3(0.6, 0.06, 0.06)), pm, Transform3D(Basis(), Vector3(0.25, h - 0.5, 0)))
	lantern(root, Vector3(0.5, h - 0.95, 0), col, light, true)
	return root


# ================================================================ stilt huts

## An abandoned stilt hut: a deck on crooked piles, plank walls with a
## doorway and a shuttered window, a shaggy reed roof, a porch with a
## ladder down to the water, nets, a barrel and a lantern by the door.
static func stilt_hut(parent: Node3D, pos: Vector3, yaw: float, rng: RandomNumberGenerator) -> Vector3:
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = yaw
	parent.add_child(root)
	var floor_y := 1.8
	var w := rng.randf_range(4.2, 5.2)
	var d := rng.randf_range(3.6, 4.4)
	var wall_h := 2.3
	var deck_mat := wood(Vector3.RIGHT, Vector3.FORWARD, 0.28, 0)
	var wall_mat := wood(Vector3.UP, Vector3.RIGHT, 0.24, 2)
	var post_mat := wood(Vector3.UP, Vector3.RIGHT, 0.0, 1)
	# piles
	for px: float in [-w * 0.5, 0.0, w * 0.5]:
		for pz: float in [-d * 0.5, d * 0.5 + 1.6]:
			var h := floor_y + 3.0
			part(root, ML.trunk(h, 0.14, 0.12, Vector2(rng.randf_range(-0.12, 0.12), rng.randf_range(-0.12, 0.12)), rng.randi() % 999, 7, 4), post_mat, Transform3D(Basis(), Vector3(px, -3.0, pz)))
			cyl_body(root, 0.16, h, Vector3(px, -3.0 + h * 0.5, pz))
	# the deck (with a porch out front, toward +z)
	part(root, ML.box(Vector3(w + 0.5, 0.16, d + 2.0)), deck_mat, Transform3D(Basis(), Vector3(0, floor_y - 0.08, 0.8)))
	box_body(root, Vector3(w + 0.5, 0.3, d + 2.0), Transform3D(Basis(), Vector3(0, floor_y - 0.15, 0.8)))
	# walls: back, sides, and a front with a doorway
	part(root, ML.box(Vector3(w, wall_h, 0.12)), wall_mat, Transform3D(Basis(), Vector3(0, floor_y + wall_h * 0.5, -d * 0.5)))
	box_body(root, Vector3(w, wall_h, 0.15), Transform3D(Basis(), Vector3(0, floor_y + wall_h * 0.5, -d * 0.5)))
	for sx: float in [-1.0, 1.0]:
		var side_mat := wood(Vector3.UP, Vector3.FORWARD, 0.24, 2)
		part(root, ML.box(Vector3(0.12, wall_h, d)), side_mat, Transform3D(Basis(), Vector3(sx * w * 0.5, floor_y + wall_h * 0.5, 0)))
		box_body(root, Vector3(0.15, wall_h, d), Transform3D(Basis(), Vector3(sx * w * 0.5, floor_y + wall_h * 0.5, 0)))
	var door_w := 1.1
	var seg := (w - door_w) * 0.5
	for sx: float in [-1.0, 1.0]:
		var cx := sx * (door_w * 0.5 + seg * 0.5)
		part(root, ML.box(Vector3(seg, wall_h, 0.12)), wall_mat, Transform3D(Basis(), Vector3(cx, floor_y + wall_h * 0.5, d * 0.5)))
		box_body(root, Vector3(seg, wall_h, 0.15), Transform3D(Basis(), Vector3(cx, floor_y + wall_h * 0.5, d * 0.5)))
	part(root, ML.box(Vector3(door_w, 0.45, 0.12)), wall_mat, Transform3D(Basis(), Vector3(0, floor_y + wall_h - 0.22, d * 0.5)))
	# a window with a hanging shutter on one side
	var win_x := -w * 0.5 - 0.02
	part(root, ML.box(Vector3(0.14, 0.7, 0.9)), ML.std(Color(0.04, 0.04, 0.03), 1.0), Transform3D(Basis(), Vector3(win_x, floor_y + 1.35, 0.2)))
	var shutter := part(root, ML.box(Vector3(0.05, 0.75, 0.45)), wall_mat, Transform3D(Basis(Vector3.FORWARD, 0.25), Vector3(win_x - 0.1, floor_y + 1.2, 0.85)))
	shutter.rotation.y = 0.5
	# the reed roof: a steep shaggy pyramid with an overhang and a ragged fringe
	var roof_mat := CK.mat("bark", Color(0.46, 0.4, 0.26))
	var ridge := floor_y + wall_h + 1.7
	var roof := FL.Buf.new()
	var eave := floor_y + wall_h - 0.15
	var hw := w * 0.5 + 0.55
	var hd := d * 0.5 + 0.55
	var corners := [Vector3(-hw, eave, -hd), Vector3(hw, eave, -hd), Vector3(hw, eave, hd), Vector3(-hw, eave, hd)]
	var apex := Vector3(0, ridge, 0)
	for k in 4:
		var c0: Vector3 = corners[k]
		var c1: Vector3 = corners[(k + 1) % 4]
		var nrm := (c1 - c0).cross(apex - c0).normalized()
		var i0 := roof.add(c0, nrm, Vector2(0, 0), Color(1, 1, 1))
		var i1 := roof.add(c1, nrm, Vector2(1, 0), Color(1, 1, 1))
		var i2 := roof.add(apex, nrm, Vector2(0.5, 1), Color(1, 1, 1))
		roof.tri(i0, i2, i1)
	part(root, roof.to_mesh(), roof_mat, Transform3D())
	# ragged reed fringe hanging from the eaves
	var fringe := FL.Buf.new()
	for k in 4:
		var c0: Vector3 = corners[k]
		var c1: Vector3 = corners[(k + 1) % 4]
		var n := int(c0.distance_to(c1) / 0.12)
		for j in n:
			var p: Vector3 = c0.lerp(c1, (j + rng.randf()) / n)
			var out := Vector3(p.x, 0, p.z).normalized()
			FL._blade(fringe, p, Vector3(out.x * 0.2, -1.0, out.z * 0.2).normalized(), rng.randf_range(0.25, 0.55), 0.05, 2, Color(0.4, 0.34, 0.2), Color(0.52, 0.46, 0.3))
	part(root, fringe.to_mesh(), ML.vertex_color_mat(0.9, true), Transform3D())
	# porch railing, ladder and props
	var rail_mat := wood(Vector3.RIGHT, Vector3.UP, 0.0, 1)
	for sx: float in [-1.0, 1.0]:
		part(root, ML.box(Vector3(0.1, 0.9, 0.1)), post_mat, Transform3D(Basis(), Vector3(sx * (w * 0.5 + 0.1), floor_y + 0.45, d * 0.5 + 1.7)))
	part(root, ML.box(Vector3(w * 0.4, 0.07, 0.07)), rail_mat, Transform3D(Basis(), Vector3(-w * 0.3, floor_y + 0.85, d * 0.5 + 1.7)))
	var ladder := Node3D.new()
	ladder.position = Vector3(w * 0.25, 0, d * 0.5 + 1.85)
	ladder.rotation.x = -0.25
	root.add_child(ladder)
	for sx: float in [-0.25, 0.25]:
		part(ladder, ML.box(Vector3(0.07, floor_y + 1.4, 0.07)), post_mat, Transform3D(Basis(), Vector3(sx, (floor_y - 1.4) * 0.5, 0)))
	for k in 5:
		part(ladder, ML.box(Vector3(0.5, 0.05, 0.06)), rail_mat, Transform3D(Basis(), Vector3(0, -0.6 + k * 0.45, 0)))
	var barrel := part(root, ML.cylinder(0.32, 0.36, 0.8, 12), wood(Vector3.UP, Vector3.RIGHT, 0.12, 2), Transform3D(Basis(), Vector3(-w * 0.5 + 0.5, floor_y + 0.4, d * 0.5 + 1.2)))
	cyl_body(root, 0.36, 0.8, barrel.position)
	barrel.rotation.y = rng.randf() * TAU
	for k in 2:
		part(root, ML.torus(0.33, 0.37), iron(), Transform3D(Basis(), Vector3(-w * 0.5 + 0.5, floor_y + 0.18 + k * 0.45, d * 0.5 + 1.2)), false)
	# a fishing net draped on the wall
	var net := FL.Buf.new()
	for k in 7:
		var x0 := -w * 0.4 + k * 0.22
		FL._blade(net, Vector3(x0, floor_y + 2.0, -d * 0.5 + 0.1 + d), Vector3(0.05, -1, 0).normalized(), 1.1, 0.04, 3, Color(0.55, 0.52, 0.42), Color(0.5, 0.48, 0.38))
	part(root, net.to_mesh(), ML.vertex_color_mat(0.9, true), Transform3D())
	lantern(root, Vector3(door_w * 0.5 + 0.35, floor_y + 2.0, d * 0.5 + 0.2), Color(1.0, 0.7, 0.35), rng.randf() < 0.5, true)
	return root.to_global(Vector3(0, floor_y, d * 0.5 + 1.2))


# ================================================================ the sunken chapel

## A stone chapel sinking into the mire: masonry walls with tall pointed
## windows, a collapsed roof of bare timbers, a squat bell tower, broken
## pews and a little organ whose pipes have gone green. `facing` points out
## of the door. Returns the lectern spot (where the violin rests).
static func chapel(parent: Node3D, pos: Vector3, yaw: float, rng: RandomNumberGenerator) -> Vector3:
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = yaw
	parent.add_child(root)
	var sm := stone(0.75, 1.0, Color(0.42, 0.41, 0.37))
	var length := 14.0
	var width := 8.0
	var wall_h := 6.5
	var t := 0.6
	var sink := -0.6     # the floor is under a hand of water at the back
	# long walls with three pointed windows each
	for sx: float in [-1.0, 1.0]:
		var x := sx * width * 0.5
		var spans := [[-7.0, -5.2], [-3.9, -2.0], [-0.7, 1.2], [2.5, 4.4], [5.7, 7.0]]
		for sp in spans:
			var z0: float = sp[0]
			var z1: float = sp[1]
			var zc := (z0 + z1) * 0.5
			var h := wall_h - (0.0 if absf(zc) < 5.0 else rng.randf_range(0.0, 1.5))
			part(root, ML.box(Vector3(t, h, z1 - z0)), sm, Transform3D(Basis(), Vector3(x, sink + h * 0.5, zc)))
			box_body(root, Vector3(t, h, z1 - z0), Transform3D(Basis(), Vector3(x, sink + h * 0.5, zc)))
		# under and over the windows
		for wc: float in [-4.55, 1.85]:
			part(root, ML.box(Vector3(t, 1.4, 1.3)), sm, Transform3D(Basis(), Vector3(x, sink + 0.7, wc)))
			box_body(root, Vector3(t, 1.4, 1.3), Transform3D(Basis(), Vector3(x, sink + 0.7, wc)))
			# pointed arch over the opening: two leaning stones
			for k: float in [-1.0, 1.0]:
				part(root, ML.box(Vector3(t, 1.2, 0.35)), sm, Transform3D(Basis(Vector3.RIGHT, k * 0.5), Vector3(x, sink + 4.9, wc + k * 0.38)))
			part(root, ML.box(Vector3(t, 1.1, 1.3)), sm, Transform3D(Basis(), Vector3(x, sink + wall_h - 0.55, wc)))
		for wc2: float in [-1.35, 5.05]:
			part(root, ML.box(Vector3(t, 2.0, 1.3)), sm, Transform3D(Basis(), Vector3(x, sink + 1.0, wc2)))
			box_body(root, Vector3(t, 2.0, 1.3), Transform3D(Basis(), Vector3(x, sink + 1.0, wc2)))
			part(root, ML.box(Vector3(t, 0.9, 1.3)), sm, Transform3D(Basis(), Vector3(x, sink + wall_h - 0.45, wc2)))
	# back wall (gable) and the front with a tall doorway
	var gable := FL.Buf.new()
	for zf: float in [-length * 0.5, length * 0.5]:
		var bz := zf
		var door := zf > 0.0
		if door:
			for sx2: float in [-1.0, 1.0]:
				var ww := (width - 1.8) * 0.5
				part(root, ML.box(Vector3(ww, wall_h, t)), sm, Transform3D(Basis(), Vector3(sx2 * (0.9 + ww * 0.5), sink + wall_h * 0.5, bz)))
				box_body(root, Vector3(ww, wall_h, t), Transform3D(Basis(), Vector3(sx2 * (0.9 + ww * 0.5), sink + wall_h * 0.5, bz)))
			part(root, ML.box(Vector3(1.8, 2.2, t)), sm, Transform3D(Basis(), Vector3(0, sink + wall_h - 1.1, bz)))
		else:
			part(root, ML.box(Vector3(width + t, wall_h, t)), sm, Transform3D(Basis(), Vector3(0, sink + wall_h * 0.5, bz)))
			box_body(root, Vector3(width + t, wall_h, t), Transform3D(Basis(), Vector3(0, sink + wall_h * 0.5, bz)))
		# the gable triangle
		var y0 := sink + wall_h
		var a := Vector3(-width * 0.5 - t * 0.5, y0, bz)
		var b := Vector3(width * 0.5 + t * 0.5, y0, bz)
		var c := Vector3(0, y0 + 3.2, bz)
		for side: float in [-1.0, 1.0]:
			var off := Vector3(0, 0, side * t * 0.5)
			var nrm := Vector3(0, 0, side)
			var i0 := gable.add(a + off, nrm, Vector2(0, 0), Color(1, 1, 1))
			var i1 := gable.add(b + off, nrm, Vector2(1, 0), Color(1, 1, 1))
			var i2 := gable.add(c + off, nrm, Vector2(0.5, 1), Color(1, 1, 1))
			if side > 0.0:
				gable.tri(i0, i1, i2)
			else:
				gable.tri(i0, i2, i1)
	part(root, gable.to_mesh(), sm, Transform3D())
	# the collapsed roof: rafters, a few still holding broken slates
	var timber := wood(Vector3.UP, Vector3.RIGHT, 0.0, 1)
	for k in 7:
		var z := -length * 0.5 + 1.0 + k * 2.0
		if rng.randf() < 0.35:
			continue
		for side: float in [-1.0, 1.0]:
			var lean := Basis(Vector3.FORWARD, side * -0.95)
			part(root, ML.box(Vector3(0.18, 5.6, 0.2)), timber, Transform3D(lean, Vector3(side * width * 0.27, sink + wall_h + 1.5, z)))
	var fallen := part(root, ML.box(Vector3(0.22, 6.0, 0.24)), timber, Transform3D(Basis(Vector3(1, 0, 0.3).normalized(), 1.2), Vector3(1.0, sink + 0.8, -1.5)))
	fallen.rotation.y += 0.4
	box_body(root, Vector3(0.3, 6.0, 0.3), fallen.transform)
	# the bell tower over the door
	var tower := Node3D.new()
	tower.position = Vector3(0, sink + wall_h + 3.0, length * 0.5 - 0.6)
	root.add_child(tower)
	part(tower, ML.box(Vector3(2.2, 2.6, 2.2)), sm, Transform3D(Basis(), Vector3(0, 1.3, 0)))
	part(tower, ML.cylinder(0.0, 1.75, 2.0, 4), stone(0.85, 0.0, Color(0.3, 0.3, 0.28)), Transform3D(Basis(Vector3.UP, PI * 0.25), Vector3(0, 3.6, 0)))
	var bell := part(tower, ML.cylinder(0.22, 0.45, 0.6, 14), ML.std(Color(0.3, 0.42, 0.34), 0.5, 0.7), Transform3D(Basis(), Vector3(0, 1.1, 0)))
	bell.rotation.z = 0.2
	# pews, the altar step and the lectern
	var pew_mat := wood(Vector3.RIGHT, Vector3.UP, 0.0, 0)
	for k in 4:
		for side: float in [-1.0, 1.0]:
			if rng.randf() < 0.3:
				continue
			var pz := 3.5 - k * 1.8
			var pew := part(root, ML.box(Vector3(2.4, 0.12, 0.5)), pew_mat, Transform3D(Basis(Vector3.UP, rng.randf_range(-0.15, 0.15)), Vector3(side * 2.0, sink + 0.6, pz)))
			box_body(root, Vector3(2.4, 0.9, 0.7), Transform3D(Basis(), Vector3(side * 2.0, sink + 0.45, pz + 0.1)))
			pew.rotation.z = rng.randf_range(-0.2, 0.2)
			part(root, ML.box(Vector3(2.4, 0.6, 0.08)), pew_mat, Transform3D(Basis(), Vector3(side * 2.0, sink + 0.9, pz + 0.3)))
	part(root, ML.box(Vector3(width - 0.4, 0.9, 3.6)), sm, Transform3D(Basis(), Vector3(0, sink + 0.45, -length * 0.5 + 2.1)))
	box_body(root, Vector3(width - 0.4, 0.9, 3.6), Transform3D(Basis(), Vector3(0, sink + 0.45, -length * 0.5 + 2.1)))
	# the organ against the back wall: pipes going green with verdigris
	var brass := ML.std(Color(0.36, 0.5, 0.38), 0.45, 0.75)
	for k in 13:
		var x := (k - 6) * 0.42
		var h := 1.6 + (6.0 - absf(k - 6.0)) * 0.42 + rng.randf_range(-0.1, 0.1)
		part(root, ML.cylinder(0.12, 0.12, h, 10), brass, Transform3D(Basis(), Vector3(x, sink + 0.9 + h * 0.5, -length * 0.5 + 0.7)))
		part(root, ML.cylinder(0.13, 0.06, 0.2, 10), brass, Transform3D(Basis(), Vector3(x, sink + 0.95, -length * 0.5 + 0.7)))
	part(root, ML.box(Vector3(5.8, 1.2, 0.9)), wood(Vector3.RIGHT, Vector3.UP, 0.0, 2), Transform3D(Basis(), Vector3(0, sink + 1.5, -length * 0.5 + 1.4)))
	box_body(root, Vector3(5.8, 1.2, 0.9), Transform3D(Basis(), Vector3(0, sink + 1.5, -length * 0.5 + 1.4)))
	var lectern := Vector3(0, sink + 0.9, -length * 0.5 + 3.2)
	# ivy and moss spilling over the walls
	var ivy_mat := FL.leaf_material("cluster", 4.0, {"leaf_color": Color(0.26, 0.4, 0.16)})
	for k in 10:
		var side := 1.0 if k % 2 == 0 else -1.0
		var iz := rng.randf_range(-6.5, 6.5)
		var ivy := ML.mesh_instance(FL.ivy(rng.randf_range(1.2, 2.4), rng.randf_range(2.0, 4.5), rng.randi() % 99), ivy_mat)
		ivy.position = Vector3(side * (width * 0.5 + t * 0.55), sink + wall_h - 0.2, iz)
		ivy.rotation.y = PI * 0.5 * side
		root.add_child(ivy)
	return root.to_global(lectern)


# ================================================================ the giant ribcage

## The bones of something enormous, half sunk in the mud: a curving spine
## of vertebrae, ribs arching overhead (you can climb the lower ones) and a
## long skull with empty eye sockets. Returns the top of the spine's hump.
static func ribcage(parent: Node3D, pos: Vector3, yaw: float, rng: RandomNumberGenerator) -> Vector3:
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = yaw
	parent.add_child(root)
	var bm := bone()
	var spine_pts: Array[Vector3] = []
	for i in 15:
		var t := float(i) / 14.0
		spine_pts.append(Vector3(0, -1.0 + sin(t * PI) * 9.5, -16.0 + t * 32.0))
	# vertebrae with spinous processes
	for i in spine_pts.size():
		var p := spine_pts[i]
		var s := 1.0 - absf(float(i) / 14.0 - 0.45) * 0.8
		part(root, CK.ellipsoid(0.9 * s, 0.75 * s, 0.85, 8, 14), bm, Transform3D(Basis(), p))
		part(root, CK.ellipsoid(0.25 * s, 1.0 * s, 0.35, 6, 10), bm, Transform3D(Basis(), p + Vector3(0, 0.9 * s, 0)))
	cyl_body(root, 1.0, 1.0, spine_pts[7])
	# ribs arching down to the mud
	for i in range(3, 12):
		var p := spine_pts[i]
		var reach := 6.5 + sin(float(i) / 14.0 * PI) * 2.5
		for side: float in [-1.0, 1.0]:
			var pts: Array[Vector3] = []
			for k in 10:
				var t := float(k) / 9.0
				var a := t * PI * 0.62
				pts.append(p + Vector3(side * sin(a) * reach, -(1.0 - cos(a)) * (p.y + 2.5) * 0.85 + sin(t * PI) * 1.2, t * 1.5))
			if rng.randf() < 0.15:
				pts.resize(rng.randi_range(4, 7))
			part(root, CK.tube(pts, CK.taper(pts.size(), 0.42, 0.2), 9), bm, Transform3D())
			# solid along the rib: a chain of capsules you can stand on
			for k in pts.size() - 1:
				var a2: Vector3 = pts[k]
				var b2: Vector3 = pts[k + 1]
				var mid := (a2 + b2) * 0.5
				var dd := b2 - a2
				var body := StaticBody3D.new()
				var cs := CollisionShape3D.new()
				var cap := CapsuleShape3D.new()
				cap.radius = 0.38
				cap.height = dd.length() + 0.76
				cs.shape = cap
				body.add_child(cs)
				root.add_child(body)
				body.transform = Transform3D(ML.up_to(dd.normalized()), mid)
	# the skull, nose-down in the mud
	var skull := Node3D.new()
	skull.position = spine_pts[0] + Vector3(0, 0.2, -3.6)
	skull.rotation.x = 0.35
	root.add_child(skull)
	part(skull, CK.ellipsoid(2.2, 1.6, 3.4, 12, 18), bm, Transform3D())
	part(skull, CK.ellipsoid(1.4, 0.9, 2.6, 10, 16), bm, Transform3D(Basis(), Vector3(0, -0.6, -2.6)))
	var dark := ML.std(Color(0.05, 0.04, 0.03), 1.0)
	for side: float in [-1.0, 1.0]:
		part(skull, CK.ellipsoid(0.55, 0.45, 0.3, 8, 12), dark, Transform3D(Basis(), Vector3(side * 1.35, 0.5, -1.6)))
		for k in 4:
			var tooth := FL.Buf.new()
			CK.thorn_into(tooth, Vector3(side * (0.8 - k * 0.15), -1.0, -3.4 + k * 0.55), Vector3(0, -1, 0), 0.55, 0.1, Vector3(0, 0, 0.05), 5)
			part(skull, tooth.to_mesh(), bm, Transform3D())
	box_body(skull, Vector3(4.0, 3.0, 6.0), Transform3D())
	# a tail of small bones trailing off into the water
	for k in 6:
		var tp := spine_pts[14] + Vector3(rng.randf_range(-0.3, 0.3), -0.3 - k * 0.25, 1.2 + k * 1.1)
		part(root, CK.ellipsoid(0.5 - k * 0.05, 0.4, 0.5, 6, 10), bm, Transform3D(Basis(), tp))
	return root.to_global(spine_pts[7] + Vector3(0, 1.4, 0))


# ================================================================ boats, totems, signs

static func rowboat(parent: Node3D, pos: Vector3, yaw: float, tilt: float) -> void:
	var root := Node3D.new()
	root.position = pos
	root.rotation = Vector3(tilt, yaw, tilt * 0.6)
	parent.add_child(root)
	var hull_mat := wood(Vector3.FORWARD, Vector3.UP, 0.18, 0)
	var prof := []
	for k in 9:
		var t := float(k) / 8.0
		prof.append(Vector2(sin(t * PI) * 0.75 + 0.05, (t - 0.5) * 3.6))
	var hull := ML.mesh_instance(ML.lathe(prof, 16, 1.0), hull_mat)
	hull.rotation.x = PI * 0.5
	hull.scale = Vector3(1.0, 1.0, 0.45)
	root.add_child(hull)
	ML.make_solid_convex(hull)
	for k in 2:
		part(root, ML.box(Vector3(1.3, 0.06, 0.25)), hull_mat, Transform3D(Basis(), Vector3(0, 0.05, -0.6 + k * 1.2)))
	part(root, ML.box(Vector3(0.06, 0.06, 2.2)), wood(Vector3.FORWARD, Vector3.UP, 0.0, 1), Transform3D(Basis(Vector3.UP, 0.3), Vector3(0.5, 0.15, 0.1)))


## A carved post with stacked staring faces and a crown of feathers and
## bones: the swamp folk's warning that the bog ahead takes the careless.
static func totem(parent: Node3D, pos: Vector3, yaw: float, rng: RandomNumberGenerator) -> void:
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = yaw
	parent.add_child(root)
	var wm := wood(Vector3.UP, Vector3.RIGHT, 0.0, 2)
	var h := rng.randf_range(2.6, 3.6)
	part(root, ML.cylinder(0.32, 0.38, h, 10), wm, Transform3D(Basis(), Vector3(0, h * 0.5 - 0.4, 0)))
	cyl_body(root, 0.38, h, Vector3(0, h * 0.5 - 0.4, 0))
	var dark := ML.std(Color(0.05, 0.04, 0.03), 1.0)
	var paint := ML.std(Color(0.55, 0.2, 0.12), 0.8)
	for k in 3:
		var y := 0.4 + k * (h - 0.6) / 3.0
		for side: float in [-1.0, 1.0]:
			part(root, ML.sphere(0.07, 8, 6), dark, Transform3D(Basis(), Vector3(side * 0.12, y + 0.18, -0.3)))
		part(root, ML.box(Vector3(0.36, 0.06, 0.12)), dark, Transform3D(Basis(), Vector3(0, y, -0.3)))
		part(root, ML.box(Vector3(0.7, 0.05, 0.05)), paint, Transform3D(Basis(), Vector3(0, y + 0.36, -0.28)))
		part(root, CK.ellipsoid(0.12, 0.08, 0.18, 6, 8), wm, Transform3D(Basis(), Vector3(0, y + 0.1, -0.38)))
	for k in 5:
		var a := float(k) / 5.0 * TAU
		var f := FL.Buf.new()
		CK.blade_into(f, Vector3(cos(a) * 0.2, h - 0.35, sin(a) * 0.2), Vector3(cos(a) * 0.4, 1.0, sin(a) * 0.4).normalized(), Vector3(cos(a), 0, sin(a)), 0.7, 0.14, Color(0.25, 0.22, 0.2), Color(0.85, 0.82, 0.75), 0.1, 0.2, 0.6)
		part(root, f.to_mesh(), ML.vertex_color_mat(0.8, true), Transform3D())
	part(root, CK.ellipsoid(0.24, 0.2, 0.3, 8, 10), bone(), Transform3D(Basis(), Vector3(0, h - 0.25, -0.1)))


## A wooden information sign: a tall post with a broad board whose title is
## painted on both faces, big enough to read from a way off, and a lantern
## hung from an arm at the top so it shows at dusk and through the fog.
## Walk up to it to read the whole text.
static func signpost(parent: Node3D, pos: Vector3, yaw: float, text: String) -> void:
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = yaw
	parent.add_child(root)
	var wm := wood(Vector3.UP, Vector3.RIGHT, 0.0, 1)
	var board_w := 2.1
	var board_h := 1.05
	var board_y := 2.0
	var tilt := Basis(Vector3.FORWARD, -0.03)
	# two posts, the board hung between them; the right one carries the
	# lantern's arm
	var px := board_w * 0.5 + 0.13
	part(root, ML.box(Vector3(0.18, 2.75, 0.18)), wm, Transform3D(Basis(), Vector3(-px, 1.22, 0)))
	part(root, ML.box(Vector3(0.18, 3.35, 0.18)), wm, Transform3D(Basis(), Vector3(px, 1.52, 0)))
	box_body(root, Vector3(0.22, 2.75, 0.22), Transform3D(Basis(), Vector3(-px, 1.22, 0)))
	box_body(root, Vector3(0.22, 3.35, 0.22), Transform3D(Basis(), Vector3(px, 1.52, 0)))
	part(root, ML.box(Vector3(0.85, 0.11, 0.11)), wm, Transform3D(Basis(), Vector3(px + 0.36, 3.05, 0)))
	part(root, ML.box(Vector3(0.09, 0.45, 0.09)), wm, Transform3D(Basis(Vector3.BACK, 0.78), Vector3(px + 0.15, 2.88, 0)))
	# the board: a darker frame round a lighter painted face, both sides
	var face_m := ML.std(Color(0.52, 0.4, 0.26), 0.85)
	part(root, ML.box(Vector3(board_w + 0.16, board_h + 0.16, 0.12)), wood(Vector3.RIGHT, Vector3.UP, 0.0, 0), Transform3D(tilt, Vector3(0, board_y, 0)))
	part(root, ML.box(Vector3(board_w, board_h, 0.14)), face_m, Transform3D(tilt, Vector3(0, board_y, 0)))
	box_body(root, Vector3(board_w + 0.16, board_h + 0.16, 0.16), Transform3D(tilt, Vector3(0, board_y, 0)))
	# the title, painted on both faces
	var title := text.split("\n")[0].strip_edges()
	# as big as fits: one line for short titles, two for long ones
	var chars := title.length()
	var per_line := chars if chars <= 13 else ceili(chars * 0.5) + 2
	var size := clampi(int(board_w * 0.75 / (float(per_line) * 0.64 * 0.0042)), 36, 58)
	for side in [0, 1]:
		var lb := Label3D.new()
		lb.text = title
		lb.font_size = size
		lb.pixel_size = 0.0042
		lb.modulate = Color(0.96, 0.88, 0.7, 0.92)
		lb.outline_size = 4
		lb.outline_modulate = Color(0.14, 0.08, 0.03, 1.0)
		lb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lb.width = board_w * 0.92 / lb.pixel_size
		lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lb.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lb.double_sided = false
		lb.shaded = false
		lb.render_priority = 1
		var face := Basis() if side == 0 else Basis(Vector3.UP, PI)
		lb.transform = Transform3D(tilt * face, Vector3(0, board_y + 0.07, 0)) * Transform3D(Basis(), Vector3(0, 0, 0.08))
		root.add_child(lb)
		var hint := Label3D.new()
		hint.text = "~ read ~"
		hint.font_size = 32
		hint.pixel_size = 0.0042
		hint.modulate = Color(0.95, 0.85, 0.62, 0.85)
		hint.outline_size = 3
		hint.outline_modulate = Color(0.14, 0.08, 0.03, 1.0)
		hint.double_sided = false
		hint.shaded = false
		hint.transform = Transform3D(tilt * face, Vector3(0, board_y - board_h * 0.41, 0)) * Transform3D(Basis(), Vector3(0, 0, 0.08))
		root.add_child(hint)
	# the lantern
	var lan := Node3D.new()
	lan.position = Vector3(px + 0.68, 2.79, 0)
	root.add_child(lan)
	var iron := ML.std(Color(0.12, 0.11, 0.1), 0.6, 0.4)
	part(lan, ML.box(Vector3(0.03, 0.22, 0.03)), iron, Transform3D(Basis(), Vector3(0, 0.15, 0)))
	part(lan, ML.cylinder(0.12, 0.14, 0.05, 8), iron, Transform3D(Basis(), Vector3(0, 0.03, 0)))
	part(lan, ML.cylinder(0.14, 0.12, 0.05, 8), iron, Transform3D(Basis(), Vector3(0, -0.27, 0)))
	var glass := ML.emissive(Color(1.0, 0.78, 0.42), 3.2, true)
	part(lan, ML.cylinder(0.1, 0.1, 0.25, 8), glass, Transform3D(Basis(), Vector3(0, -0.12, 0)))
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.76, 0.45)
	light.light_energy = 1.4
	light.omni_range = 6.0
	light.shadow_enabled = false
	light.position = Vector3(0, -0.12, 0.1)
	lan.add_child(light)
	var area := Area3D.new()
	area.set_meta("prompt", "Read the signpost")
	area.set_meta("text", text)
	area.add_to_group("readable")
	area.collision_layer = 0
	area.collision_mask = 0
	root.add_child(area)


# ================================================================ swamp plants

## A long ragged strand of hanging moss (grey-green Spanish moss), from
## (0,0,0) down to about -length. Several strands per mesh.
static func moss_strands(seed_value: int, strands: int = 5, length: float = 2.6) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var b := FL.Buf.new()
	for k in strands:
		var base := Vector3(rng.randf_range(-0.5, 0.5), rng.randf_range(-0.1, 0.1), rng.randf_range(-0.5, 0.5))
		var l := length * rng.randf_range(0.55, 1.2)
		var segs := 8
		var prev := base
		var side := Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).normalized()
		for s in segs:
			var t0 := float(s) / segs
			var t1 := float(s + 1) / segs
			var p1 := base + Vector3(sin(t1 * 6.0 + k) * 0.08, -l * t1, cos(t1 * 5.0 + k) * 0.08)
			var w := 0.16 * (1.0 - t0 * 0.7)
			var c0 := Color(0.46, 0.5, 0.4).lerp(Color(0.6, 0.62, 0.52), t0)
			var c1 := Color(0.46, 0.5, 0.4).lerp(Color(0.6, 0.62, 0.52), t1)
			for q in 2:
				var sd := side if q == 0 else side.rotated(Vector3.UP, PI * 0.5)
				var nrm := sd.cross(Vector3.DOWN).normalized()
				var i0 := b.add(prev - sd * w, nrm, Vector2(0, t0), Color(c0.r, c0.g, c0.b, t0))
				var i1 := b.add(prev + sd * w, nrm, Vector2(1, t0), Color(c0.r, c0.g, c0.b, t0))
				var i2 := b.add(p1 + sd * w * 0.8, nrm, Vector2(1, t1), Color(c1.r, c1.g, c1.b, t1))
				var i3 := b.add(p1 - sd * w * 0.8, nrm, Vector2(0, t1), Color(c1.r, c1.g, c1.b, t1))
				b.quad(i0, i1, i2, i3)
			prev = p1
	return b.to_mesh()


static func moss_material() -> ShaderMaterial:
	if _mats.has("moss_hang"):
		return _mats["moss_hang"]
	var m := ML.shader_mat("res://shaders/hanging_moss.gdshader")
	_mats["moss_hang"] = m
	return m


## A cypress knee: a knobbly woody spike poking out of the water.
static func knee(seed_value: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var h := rng.randf_range(0.5, 1.2)
	var pts := CK.curve(Vector3(0, -0.4, 0), Vector3(rng.randf_range(-0.2, 0.2), 1, rng.randf_range(-0.2, 0.2)), h + 0.4, Vector3(rng.randf_range(-0.1, 0.1), 0, rng.randf_range(-0.1, 0.1)), 5)
	var radii: Array[float] = []
	for i in pts.size():
		var t := float(i) / (pts.size() - 1)
		radii.append(lerpf(0.22, 0.07, pow(t, 0.8)) * (1.0 + 0.15 * sin(t * 9.0)))
	return CK.tube(pts, radii, 8)


## Arching mangrove prop roots springing from the trunk down into the mud.
static func prop_roots(seed_value: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var b := FL.Buf.new()
	var n := rng.randi_range(6, 9)
	for k in n:
		var a := float(k) / n * TAU + rng.randf_range(-0.25, 0.25)
		var out := Vector3(cos(a), 0, sin(a))
		var top := Vector3(0, rng.randf_range(1.0, 1.9), 0) + out * 0.2
		var foot := out * rng.randf_range(1.8, 3.0) + Vector3(0, -0.6, 0)
		var pts: Array[Vector3] = []
		for i in 9:
			var t := float(i) / 8.0
			var p := top.lerp(foot, t)
			p += out * sin(t * PI) * 0.8 + Vector3(0, sin(t * PI) * 0.7, 0)
			pts.append(p)
		CK.tube_into(b, pts, CK.taper(pts.size(), 0.11, 0.06), 6)
	return b.to_mesh()


## A pitcher plant: a cluster of tall veined trumpets with lidded mouths.
static func pitcher(seed_value: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var b := FL.Buf.new()
	for k in rng.randi_range(3, 6):
		var a := rng.randf() * TAU
		var base := Vector3(cos(a) * 0.12, 0, sin(a) * 0.12)
		var h := rng.randf_range(0.35, 0.7)
		var lean := Vector3(cos(a) * 0.25, 1, sin(a) * 0.25).normalized()
		var prof := [Vector2(0.015, 0.0), Vector2(0.04, 0.3), Vector2(0.06, 0.7), Vector2(0.075, 0.95), Vector2(0.065, 1.0)]
		var segs := 8
		var base_i := b.count()
		for j in prof.size():
			var pr: Vector2 = prof[j]
			var c := Color(0.32, 0.45, 0.16).lerp(Color(0.62, 0.16, 0.14), pr.y)
			for i in segs + 1:
				var ang := float(i) / segs * TAU
				var r := Vector3(cos(ang), 0, sin(ang))
				var p := base + lean * pr.y * h + r * pr.x * h * 2.0
				b.add(p, r, Vector2(float(i) / segs, pr.y), c)
		for j in prof.size() - 1:
			for i in segs:
				var r0 := base_i + j * (segs + 1) + i
				var r1 := r0 + segs + 1
				b.tri(r0, r1, r1 + 1)
				b.tri(r0, r1 + 1, r0 + 1)
		# the lid
		FL._leaf(b, base + lean * h, (lean + Vector3(cos(a), 0, sin(a)) * 0.6).normalized(), Vector3.UP, 0.12, 0.1, Color(0.6, 0.18, 0.12), Color(0.5, 0.2, 0.12), 3, 0.2, 0.0, 0.8)
	return b.to_mesh()


## A floating raft of duckweed and tiny leaves.
static func duckweed(seed_value: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var b := FL.Buf.new()
	for k in 40:
		var p := Vector3(rng.randf_range(-1.2, 1.2), 0.0, rng.randf_range(-1.2, 1.2))
		if p.length() > 1.25:
			continue
		var r := rng.randf_range(0.05, 0.12)
		var c := Color(0.3, 0.48, 0.12).lerp(Color(0.48, 0.58, 0.16), rng.randf())
		var i0 := b.add(p + Vector3(-r, 0, -r), Vector3.UP, Vector2(0, 0), c)
		var i1 := b.add(p + Vector3(r, 0, -r), Vector3.UP, Vector2(1, 0), c)
		var i2 := b.add(p + Vector3(r, 0, r), Vector3.UP, Vector2(1, 1), c)
		var i3 := b.add(p + Vector3(-r, 0, r), Vector3.UP, Vector2(0, 1), c)
		b.quad(i0, i3, i2, i1)
	return b.to_mesh()


## A shelf of bracket fungus, like a half-plate, for tree trunks.
static func bracket(radius: float, col: Color) -> ArrayMesh:
	var b := FL.Buf.new()
	var segs := 14
	var rings := 4
	for r in rings + 1:
		var u := float(r) / rings
		for i in segs + 1:
			var a := lerpf(-PI * 0.5, PI * 0.5, float(i) / segs)
			var rr := radius * u
			var y := -u * u * 0.12 * radius + (1.0 - u) * 0.05
			var c := col.lightened(0.25 * u) if r < rings else col.darkened(0.2)
			b.add(Vector3(sin(a) * rr, y, -cos(a) * rr * 0.0 - rr * cos(a)), Vector3(0, 1, 0), Vector2(float(i) / segs, u), c)
	for r in rings:
		for i in segs:
			var a0 := r * (segs + 1) + i
			var a1 := a0 + segs + 1
			b.tri(a0, a1 + 1, a1)
			b.tri(a0, a0 + 1, a1 + 1)
	return b.to_mesh()
