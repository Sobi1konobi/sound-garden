extends Node3D
## The portal to the Floating Highlands, in the Verdant Forest's ruins.
##
## It starts as a heap of broken, mossy stone: the voussoirs of a great ring,
## the drums of two pillars, the slabs of a stepped dais and a cracked
## keystone, all tumbled together. When the forest's scale is played whole,
## assemble() rebuilds it piece by piece while the camera watches
## (camera_xf() drives that shot): the heap trembles and its cracks glow,
## rubble lifts and swirls, the dais slides back together, the pillars stack
## drum by drum, the ring climbs from both sides to the top, the keystone
## spins down into place, the rune ring locks inside it and the vortex opens.
##
## Local space: +Z faces the altar (the way you walk in), the ring stands in
## the XY plane.

const ML := preload("res://scripts/world/mesh_lib.gd")
const FL := preload("res://scripts/world/flora.gd")
const FX := preload("res://scripts/gameplay/fx.gd")

signal assembled

## (local x, local z) -> local ground height. Set before adding to the tree.
var ground_fn: Callable

var is_open := false
var is_assembling := false
## A camera shake amount the cinematic reads (decays by itself).
var shake := 0.0

const TIER_H := 0.35
const TIER_R := [6.8, 5.7, 4.6]
const DAIS_TOP := 1.05                 # three tiers
const RING_IN := 3.7
const RING_OUT := 5.05
const RING_DEPTH := 1.3
const RING_C := Vector3(0, DAIS_TOP + RING_OUT, 0)
const PILLAR_X := 6.25
const DRUM_H := 1.45
const RUNE_COL := Color(0.45, 0.9, 1.0)
const GOLD := Color(1.0, 0.82, 0.45)
## How long the whole rebuilding takes, and the cinematic with it.
const CINE_LEN := 24.0
var cine_len := CINE_LEN

var _pieces: Array = []     # Dictionary per moving piece
var _t := -1.0              # time since assemble(), or -1 while it hasn't begun
var _rng := RandomNumberGenerator.new()
var _pile_h := {}           # Vector2i -> height of the heap there
var _ground_rune: MeshInstance3D
var _ground_rune_mat: ShaderMaterial
var _ring_mats: Array[ShaderMaterial] = []     # per voussoir, in angle order
var _ring_order: Array[int] = []               # voussoir indices by angle (for the energy chase)
var _stone_mat: ShaderMaterial
var _carved_mat: ShaderMaterial
var _block_mat: ShaderMaterial
var _fluted_mat: ShaderMaterial
var _inner_mat: StandardMaterial3D
var _inner_ring: Node3D
var _crystal: MeshInstance3D
var _crystal_mat: StandardMaterial3D
var _vortex_mat: ShaderMaterial
var _vortex: MeshInstance3D
var _light: OmniLight3D
var _motes: GPUParticles3D
var _motes_mat: ShaderMaterial
var _swirl: Node3D
var _beam: GPUParticles3D
var _shards: Array[Node3D] = []
var _area: Area3D
var _ramp: StaticBody3D
var _events: Array = []     # [time, Callable], fired once in order
var _next_event := 0
var _rumble_player: AudioStreamPlayer3D
var _entered := false


func _ready() -> void:
	add_to_group("interactable")
	_rng.seed = 31337
	_stone_mat = ML.shader_mat("res://shaders/rock.gdshader", {"moss_amount": 0.5, "stone_color": Color(0.62, 0.61, 0.57), "ruin_detail": 1.0, "rune_color": RUNE_COL})
	_carved_mat = ML.shader_mat("res://shaders/rock.gdshader", {"moss_amount": 0.5, "stone_color": Color(0.6, 0.6, 0.57), "ruin_detail": 1.0, "rune_glow": 0.0, "rune_color": RUNE_COL, "bump_strength": 1.3})
	_block_mat = ML.shader_mat("res://shaders/rock.gdshader", {"moss_amount": 0.55, "stone_color": Color(0.63, 0.62, 0.57), "masonry": 1.0, "block_size": Vector2(0.8, 0.4), "ruin_detail": 1.0, "rune_color": RUNE_COL})
	_fluted_mat = ML.shader_mat("res://shaders/rock.gdshader", {"moss_amount": 0.5, "stone_color": Color(0.66, 0.65, 0.6), "flutes": 18.0, "drum_height": DRUM_H, "ruin_detail": 1.0, "rune_glow": 0.0, "rune_color": RUNE_COL})
	_build_foundation()
	_build_pieces()
	_lay_ruins()
	_build_effects()
	_schedule()


# ================================================================ building

func _g(x: float, z: float) -> float:
	return ground_fn.call(x, z) if ground_fn.is_valid() else 0.0


## The lowest tier never fell: it stays, cracked and half buried, under the heap.
func _build_foundation() -> void:
	var low := 0.0
	for k in 12:
		var a := float(k) / 12.0 * TAU
		low = minf(low, _g(cos(a) * TIER_R[0], sin(a) * TIER_R[0]))
	var h := TIER_H - low + 0.6
	var tier := ML.mesh_instance(ML.cylinder(TIER_R[0], TIER_R[0] + 0.12, h, 40), _block_mat)
	tier.position = Vector3(0, TIER_H - h * 0.5, 0)
	add_child(tier)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = TIER_R[0]
	cyl.height = h
	cs.shape = cyl
	cs.position = tier.position
	body.add_child(cs)
	add_child(body)
	# a carved circle of runes on the ground around it, dark until the song wakes it
	_ground_rune_mat = ML.shader_mat("res://shaders/rune.gdshader", {"color": RUNE_COL, "energy": 0.0, "open_amount": 0.0})
	_ground_rune = ML.mesh_instance(ML.disc(9.6, 64), _ground_rune_mat, false)
	_ground_rune.position = Vector3(0, TIER_H + 0.03, 0)
	add_child(_ground_rune)


## Makes every piece in its rebuilt place (`home`), mesh centred on itself.
func _build_pieces() -> void:
	# --- the two upper dais tiers, each in six slabs
	for tier: int in [1, 2]:
		var r: float = TIER_R[tier]
		var y := TIER_H * tier + TIER_H * 0.5
		for k in 6:
			var a0 := float(k) / 6.0 * TAU + 0.004
			var a1 := float(k + 1) / 6.0 * TAU - 0.004
			var am := _arc_mesh(0.0, r, a0, a1, TIER_H, 8)
			var c: Vector3 = am[1]
			# the arc is built in the XY plane; lay it flat (its +Y becomes -Z)
			var b := Basis(Vector3.RIGHT, -PI * 0.5)
			_add_piece("dais", am[0], _block_mat, Transform3D(b, b * c + Vector3(0, y, 0)), 1.0)
	# --- the front steps
	for s in 3:
		var z0: float = [6.8, 5.7, 4.6][s]
		var top := TIER_H * (s + 1)
		var size := Vector3(3.4, TIER_H + 0.12, 1.05)
		_add_piece("step", ML.box(size), _block_mat, Transform3D(Basis(), Vector3(0, top - size.y * 0.5, z0 + 0.5)), 0.6)
	# --- the pillars: plinth, four fluted drums, capital, abacus, crown block
	for sx: float in [-1.0, 1.0]:
		var x := sx * PILLAR_X
		var y := TIER_H
		_add_piece("pillar", ML.box(Vector3(1.4, 0.5, 1.4)), _block_mat, Transform3D(Basis(), Vector3(x, y + 0.25, 0)), 0.7, sx)
		y += 0.5
		for d in 4:
			_add_piece("drum", ML.cylinder(0.56, 0.6, DRUM_H, 28), _fluted_mat, Transform3D(Basis(), Vector3(x, y + DRUM_H * 0.5, 0)), 0.8, sx)
			y += DRUM_H
		var cap := ML.lathe([Vector2(0.0, -0.31), Vector2(0.56, -0.31), Vector2(0.74, -0.08), Vector2(0.9, 0.1), Vector2(0.92, 0.31), Vector2(0.0, 0.31)], 24)
		_add_piece("pillar", cap, _stone_mat, Transform3D(Basis(), Vector3(x, y + 0.31, 0)), 0.8, sx)
		y += 0.62
		_add_piece("pillar", ML.box(Vector3(1.9, 0.35, 1.9)), _block_mat, Transform3D(Basis(), Vector3(x, y + 0.175, 0)), 0.8, sx)
		y += 0.35
		# a crown block leaning in to meet the ring
		_add_piece("crown", ML.box(Vector3(2.9, 0.6, 1.25)), _carved_mat, Transform3D(Basis(Vector3.BACK, sx * 0.18), Vector3(x - sx * 1.0, y + 0.3, 0)), 0.9, sx)
	# --- the great ring: seventeen voussoirs and a keystone at the top
	var key_half := deg_to_rad(11.0)
	var gap := deg_to_rad(0.5)
	var start := PI * 0.5 + key_half
	var span := (TAU - key_half * 2.0) / 17.0
	var vouss: Array = []
	for k in 17:
		var a0 := start + span * k + gap
		var a1 := start + span * (k + 1) - gap
		var mat := _carved_mat.duplicate() as ShaderMaterial
		_ring_mats.append(mat)
		var am := _arc_mesh(RING_IN, RING_OUT, a0, a1, RING_DEPTH, 5)
		var p := _add_piece("ring", am[0], mat, Transform3D(Basis(), RING_C + (am[1] as Vector3)), 1.0)
		p["angle"] = (a0 + a1) * 0.5
		p["mat_index"] = k
		vouss.append(p)
	# the keystone: deeper, standing proud of the ring, with a crystal set in it
	var key_mat := _carved_mat.duplicate() as ShaderMaterial
	_ring_mats.append(key_mat)
	var km := _arc_mesh(RING_IN - 0.15, RING_OUT + 0.55, PI * 0.5 - key_half + gap, PI * 0.5 + key_half - gap, RING_DEPTH + 0.35, 4)
	var keystone := _add_piece("keystone", km[0], key_mat, Transform3D(Basis(), RING_C + (km[1] as Vector3)), 1.4)
	keystone["mat_index"] = 17
	_crystal_mat = StandardMaterial3D.new()
	_crystal_mat.albedo_color = Color(0.55, 0.85, 1.0)
	_crystal_mat.emission_enabled = true
	_crystal_mat.emission = RUNE_COL
	_crystal_mat.emission_energy_multiplier = 0.0
	_crystal_mat.metallic = 0.2
	_crystal_mat.roughness = 0.15
	_crystal = MeshInstance3D.new()
	_crystal.mesh = _gem_mesh(0.42, 0.7)
	_crystal.material_override = _crystal_mat
	(keystone["node"] as Node3D).add_child(_crystal)
	_crystal.position = Vector3(0, 0.05, RING_DEPTH * 0.5 + 0.28)
	# --- the rune ring inside: eight glowing segments that lock together and turn
	_inner_mat = StandardMaterial3D.new()
	_inner_mat.albedo_color = Color(0.5, 0.6, 0.62)
	_inner_mat.emission_enabled = true
	_inner_mat.emission = RUNE_COL
	_inner_mat.emission_energy_multiplier = 0.0
	_inner_mat.roughness = 0.5
	_inner_ring = Node3D.new()
	_inner_ring.position = RING_C
	add_child(_inner_ring)
	for k in 8:
		var a0 := float(k) / 8.0 * TAU + 0.05
		var a1 := float(k + 1) / 8.0 * TAU - 0.05
		var am := _arc_mesh(RING_IN - 0.62, RING_IN - 0.18, a0, a1, 0.32, 6)
		var p := _add_piece("inner", am[0], _inner_mat, Transform3D(Basis(), am[1]), 0.3, 0.0, _inner_ring)
		p["solid"] = false
	# --- rubble: loose bits of the heap that fly up, swirl, and melt into the joints
	for k in 26:
		var s := _rng.randf_range(0.22, 0.5)
		var m: Mesh = ML.lumpy_blob(s, 4100 + k, 0.3, 6, 9, 0.75) if k % 2 == 0 else ML.box(Vector3(s * 1.6, s * 0.8, s))
		var ang := _rng.randf() * TAU
		var target := RING_C + Vector3(cos(ang) * (RING_IN + RING_OUT) * 0.5, sin(ang) * (RING_IN + RING_OUT) * 0.5, 0)
		var p := _add_piece("rubble", m, _stone_mat, Transform3D(Basis(), target), 0.2)
		p["solid"] = false


## Adds one piece: a mesh node in its rebuilt place, plus its collider.
func _add_piece(kind: String, mesh: Mesh, mat: Material, home: Transform3D, weight: float, side: float = 0.0, parent: Node3D = null) -> Dictionary:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	(parent if parent != null else self).add_child(mi)
	mi.transform = home
	var p := {"node": mi, "home": home, "kind": kind, "weight": weight, "side": side, "solid": true,
		"t0": 0.0, "dur": 1.0, "done": false, "lift": 2.0, "spin_axis": Vector3.UP, "spin": 0.0,
		"approach": Vector3(0, 0.6, 1.4), "parent": parent}
	_pieces.append(p)
	return p


## A curved block: the part of an annulus between radii `ri`..`ro` and angles
## `a0`..`a1` (in the XY plane), `depth` thick along Z. Returns
## [mesh centred on itself, where its centre sits].
func _arc_mesh(ri: float, ro: float, a0: float, a1: float, depth: float, steps: int) -> Array:
	var am := (a0 + a1) * 0.5
	var c := Vector3(cos(am), sin(am), 0) * ((ri + ro) * 0.5 if ri > 0.01 else ro * 0.55)
	var hz := depth * 0.5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tri := func(a: Vector3, b: Vector3, d: Vector3, out: Vector3) -> void:
		# Godot draws clockwise faces: wind so the face looks along `out`
		if (b - a).cross(d - a).dot(out) > 0.0:
			var tmp := b
			b = d
			d = tmp
		st.add_vertex(a - c)
		st.add_vertex(b - c)
		st.add_vertex(d - c)
	var quad := func(a: Vector3, b: Vector3, d: Vector3, e: Vector3, out: Vector3) -> void:
		tri.call(a, b, d, out)
		tri.call(a, d, e, out)
	for k in steps:
		var t0 := lerpf(a0, a1, float(k) / steps)
		var t1 := lerpf(a0, a1, float(k + 1) / steps)
		var d0 := Vector3(cos(t0), sin(t0), 0)
		var d1 := Vector3(cos(t1), sin(t1), 0)
		var i0 := d0 * ri
		var i1 := d1 * ri
		var o0 := d0 * ro
		var o1 := d1 * ro
		var f := Vector3(0, 0, hz)
		quad.call(i0 + f, o0 + f, o1 + f, i1 + f, Vector3.BACK)          # front (+Z)
		quad.call(i0 - f, i1 - f, o1 - f, o0 - f, Vector3.FORWARD)       # back (-Z)
		var dm := (d0 + d1).normalized()
		quad.call(o0 + f, o0 - f, o1 - f, o1 + f, dm)                    # outer face
		if ri > 0.01:
			quad.call(i0 + f, i1 + f, i1 - f, i0 - f, -dm)               # inner face
	# the two cut ends
	var e0 := Vector3(cos(a0), sin(a0), 0)
	var e1 := Vector3(cos(a1), sin(a1), 0)
	var n0 := Vector3(sin(a0), -cos(a0), 0)
	var n1 := Vector3(-sin(a1), cos(a1), 0)
	var fz := Vector3(0, 0, hz)
	quad.call(e0 * ri + fz, e0 * ro + fz, e0 * ro - fz, e0 * ri - fz, n0)
	quad.call(e1 * ri + fz, e1 * ro + fz, e1 * ro - fz, e1 * ri - fz, n1)
	st.generate_normals()
	return [st.commit(), c]


## A cut gem: two pyramids back to back.
func _gem_mesh(r: float, h: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top := Vector3(0, h, 0)
	var bot := Vector3(0, -h, 0)
	var n := 6
	for k in n:
		var a0 := float(k) / n * TAU
		var a1 := float(k + 1) / n * TAU
		var p0 := Vector3(cos(a0) * r, 0, sin(a0) * r)
		var p1 := Vector3(cos(a1) * r, 0, sin(a1) * r)
		st.add_vertex(top)
		st.add_vertex(p0)
		st.add_vertex(p1)
		st.add_vertex(bot)
		st.add_vertex(p1)
		st.add_vertex(p0)
	st.generate_normals()
	return st.commit()


# ================================================================ the heap

## Tumbles every piece into a heap on and around the old foundation:
## big slabs and ring stones underneath, drums rolled off to the sides,
## the keystone cracked on top, rubble everywhere.
func _lay_ruins() -> void:
	var order := _pieces.duplicate()
	var rank := {"dais": 0, "step": 1, "ring": 2, "pillar": 3, "crown": 3, "drum": 4, "inner": 5, "keystone": 6, "rubble": 7}
	order.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return rank[a["kind"]] < rank[b["kind"]])
	for p: Dictionary in order:
		var mi: MeshInstance3D = p["node"]
		var kind: String = p["kind"]
		var b := Basis()
		var spot := Vector2.ZERO
		match kind:
			"dais":
				# slabs slid off the foundation and tipped at the edge of it
				var a := _rng.randf() * TAU
				spot = Vector2(cos(a), sin(a)) * _rng.randf_range(3.5, 7.6)
				var flat: Basis = (p["home"] as Transform3D).basis
				b = Basis(Vector3(cos(a + PI * 0.5), 0, sin(a + PI * 0.5)), _rng.randf_range(0.1, 0.38)) * Basis(Vector3.UP, _rng.randf() * TAU) * flat
			"step":
				spot = Vector2(_rng.randf_range(-3.0, 3.0), _rng.randf_range(5.5, 8.5))
				b = Basis.from_euler(Vector3(_rng.randf_range(-0.3, 0.3), _rng.randf() * TAU, _rng.randf_range(-0.25, 0.25)))
			"ring", "keystone", "crown":
				# lying on their faces, piled up in the middle of the heap
				spot = _heap_spot(4.2)
				b = Basis(Vector3.UP, _rng.randf() * TAU) * Basis(Vector3.RIGHT, -PI * 0.5 + _rng.randf_range(-0.35, 0.35)) * Basis(Vector3.BACK, _rng.randf_range(-0.4, 0.4))
				if kind == "keystone":
					spot = _heap_spot(1.5)
			"pillar":
				spot = _heap_spot(6.0) + Vector2(float(p["side"]) * 2.5, 0)
				b = Basis.from_euler(Vector3(_rng.randf_range(-0.6, 0.6), _rng.randf() * TAU, _rng.randf_range(-0.6, 0.6)))
			"drum":
				# toppled drums roll away from where their pillar stood
				spot = Vector2(float(p["side"]) * _rng.randf_range(4.5, 9.0), _rng.randf_range(-4.5, 6.0))
				b = Basis(Vector3.UP, _rng.randf() * TAU) * Basis(Vector3.BACK, PI * 0.5 + _rng.randf_range(-0.12, 0.12))
			"inner":
				spot = _heap_spot(3.5)
				b = Basis(Vector3.UP, _rng.randf() * TAU) * Basis(Vector3.RIGHT, -PI * 0.5 + _rng.randf_range(-0.6, 0.6))
			_:
				spot = _heap_spot(8.0)
				b = Basis.from_euler(Vector3(_rng.randf() * TAU, _rng.randf() * TAU, _rng.randf() * TAU))
		# rest it on whatever is under it: the ground, the foundation, or the heap.
		# Heap pieces try a few spots and settle in the lowest, so the heap
		# spreads into a low tumbled mound rather than stacking into a tower.
		var box := _rotated_aabb(mi.mesh.get_aabb(), b)
		var base := _surface_at(spot, box)
		if kind != "keystone":
			for k in 10:
				var cand := _spot_for(kind, float(p["side"]))
				var cb := _surface_at(cand, box)
				if cb < base - 0.05:
					base = cb
					spot = cand
		var sink := 0.12 if kind in ["dais", "drum", "step"] else 0.05
		var pos := Vector3(spot.x, base - box.position.y - sink, spot.y)
		var xf := Transform3D(b, pos)
		if p["parent"] != null:
			xf = (p["parent"] as Node3D).transform.affine_inverse() * xf
		p["ruin"] = xf
		mi.transform = xf
		_raise_heap(spot, box, base + box.size.y - sink)
		if p["solid"]:
			_add_collider(p)
	# the inner rune ring starts unlit and still
	_inner_ring.rotation = Vector3.ZERO


## Another place a piece of this kind might have come to rest.
func _spot_for(kind: String, side: float) -> Vector2:
	match kind:
		"dais":
			var a := _rng.randf() * TAU
			return Vector2(cos(a), sin(a)) * _rng.randf_range(3.0, 9.0)
		"step":
			return Vector2(_rng.randf_range(-4.0, 4.0), _rng.randf_range(5.5, 9.5))
		"drum":
			return Vector2(side * _rng.randf_range(4.5, 9.5), _rng.randf_range(-5.0, 6.5))
		"pillar":
			return _heap_spot(6.0) + Vector2(side * 2.5, 0)
		"rubble":
			return _heap_spot(9.0)
	return _heap_spot(5.5)


func _heap_spot(spread: float) -> Vector2:
	# a heap: most pieces near the middle, a few further out
	var r := absf(_rng.randfn(0.0, spread * 0.45))
	var a := _rng.randf() * TAU
	return Vector2(cos(a) * r * 1.2, sin(a) * r * 0.85 + 0.6)


func _rotated_aabb(box: AABB, b: Basis) -> AABB:
	var out := AABB(b * box.position, Vector3.ZERO)
	for k in 8:
		out = out.expand(b * box.get_endpoint(k))
	return out


func _cells(spot: Vector2, box: AABB) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var x0 := int(floor((spot.x + box.position.x) / 0.8))
	var x1 := int(floor((spot.x + box.end.x) / 0.8))
	var z0 := int(floor((spot.y + box.position.z) / 0.8))
	var z1 := int(floor((spot.y + box.end.z) / 0.8))
	for x in range(x0, x1 + 1):
		for z in range(z0, z1 + 1):
			out.append(Vector2i(x, z))
	return out


func _surface_at(spot: Vector2, box: AABB) -> float:
	var top := -INF
	for c in _cells(spot, box):
		var cx := (c.x + 0.5) * 0.8
		var cz := (c.y + 0.5) * 0.8
		var h := _g(cx, cz)
		if Vector2(cx, cz).length() < TIER_R[0]:
			h = maxf(h, TIER_H)
		h = maxf(h, float(_pile_h.get(c, -INF)))
		top = maxf(top, h)
	return top


func _raise_heap(spot: Vector2, box: AABB, h: float) -> void:
	for c in _cells(spot, box):
		_pile_h[c] = maxf(float(_pile_h.get(c, -INF)), h - 0.15)


func _add_collider(p: Dictionary) -> void:
	var mi: MeshInstance3D = p["node"]
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	cs.shape = mi.mesh.create_convex_shape(true, true)
	body.add_child(cs)
	mi.add_child(body)
	p["body"] = body


# ================================================================ effects that wake later

func _build_effects() -> void:
	var sc: Array = GameState.REGION_SCALES[0]
	var cols: Array[Color] = []
	for k in 7:
		cols.append(GameState.NOTE_COLORS[sc[k]])
	_vortex_mat = ShaderMaterial.new()
	_vortex_mat.shader = load("res://shaders/portal_vortex.gdshader")
	for k in 7:
		_vortex_mat.set_shader_parameter("c%d" % k, cols[k])
	_vortex_mat.set_shader_parameter("open_amount", 0.0)
	var quad := QuadMesh.new()
	quad.size = Vector2((RING_IN - 0.55) * 2.0, (RING_IN - 0.55) * 2.0)
	_vortex = MeshInstance3D.new()
	_vortex.mesh = quad
	_vortex.material_override = _vortex_mat
	_vortex.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_vortex.position = RING_C
	_vortex.visible = false
	add_child(_vortex)
	# motes spiralling in to the heart of the vortex
	_motes = GPUParticles3D.new()
	_motes.amount = 220
	_motes.lifetime = 2.8
	_motes.local_coords = true
	_motes.emitting = false
	_motes.visibility_aabb = AABB(Vector3(-6, -6, -3), Vector3(12, 12, 6))
	_motes_mat = ShaderMaterial.new()
	_motes_mat.shader = load("res://shaders/portal_particles.gdshader")
	for k in 7:
		_motes_mat.set_shader_parameter("c%d" % k, cols[k])
	_motes_mat.set_shader_parameter("radius", Vector2(RING_IN + 1.6, RING_IN + 1.6))
	_motes_mat.set_shader_parameter("strength", 0.0)
	_motes.process_material = _motes_mat
	var mq := QuadMesh.new()
	mq.size = Vector2(0.3, 0.3)
	var mm := StandardMaterial3D.new()
	mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mm.vertex_color_use_as_albedo = true
	mm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mm.albedo_texture = FX.soft_dot()
	mm.albedo_color = Color(1.25, 1.25, 1.25, 1.0)
	mq.material = mm
	_motes.draw_pass_1 = mq
	_motes.position = RING_C
	add_child(_motes)
	_light = OmniLight3D.new()
	_light.light_color = RUNE_COL
	_light.light_energy = 0.0
	_light.omni_range = 16.0
	_light.position = RING_C + Vector3(0, 0, 2.0)
	add_child(_light)
	# step into the ring to cross over (only once it is open)
	_area = Area3D.new()
	_area.collision_layer = 0
	_area.collision_mask = 2
	_area.monitorable = false
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3((RING_IN - 0.3) * 2.0, 6.0, 2.2)
	cs.shape = bs
	_area.add_child(cs)
	_area.position = Vector3(0, DAIS_TOP + 3.0, 0.6)
	_area.monitoring = false
	add_child(_area)
	_area.body_entered.connect(func(b: Node3D) -> void:
		if b.is_in_group("player") and is_open:
			_enter())
	# a ramp up the front steps (the steps themselves are too tall to walk)
	_ramp = StaticBody3D.new()
	_ramp.collision_layer = 0
	var rcs := CollisionShape3D.new()
	var rb := BoxShape3D.new()
	var run := 7.9 - TIER_R[2]
	var ang := atan2(DAIS_TOP, run)
	rb.size = Vector3(3.4, 0.2, run / cos(ang))
	rcs.shape = rb
	rcs.rotation.x = ang
	rcs.position = Vector3(0, DAIS_TOP * 0.5 - 0.1, TIER_R[2] + run * 0.5)
	_ramp.add_child(rcs)
	add_child(_ramp)


# ================================================================ the timeline

## Decides when each piece flies and lines up the moments in between.
func _schedule() -> void:
	var by_kind := {}
	for p: Dictionary in _pieces:
		var k: String = p["kind"]
		if not by_kind.has(k):
			by_kind[k] = []
		(by_kind[k] as Array).append(p)
	# rubble rises early and hangs in the air, swirling
	var i := 0
	for p: Dictionary in by_kind.get("rubble", []):
		p["t0"] = 2.6 + i * 0.07
		p["dur"] = 13.5 + _rng.randf_range(-1.0, 1.0)
		p["lift"] = _rng.randf_range(3.0, 6.5)
		p["spin"] = _rng.randf_range(2.0, 5.0)
		p["spin_axis"] = Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1)).normalized()
		i += 1
	# the dais slides back together, round the circle, lower tier first
	i = 0
	for p: Dictionary in by_kind.get("dais", []):
		p["t0"] = 3.6 + i * 0.22
		p["dur"] = 1.25
		p["lift"] = 1.2
		p["approach"] = Vector3(0, 0.9, 0)
		p["spin"] = 0.3
		i += 1
	i = 0
	for p: Dictionary in by_kind.get("step", []):
		p["t0"] = 6.0 + i * 0.2
		p["dur"] = 1.0
		p["lift"] = 1.0
		p["approach"] = Vector3(0, 0.7, 0.6)
		i += 1
	# the pillars stack themselves, left and right in turn, from the plinth up
	var left: Array = []
	var right: Array = []
	for p: Dictionary in _pieces:
		if p["kind"] in ["pillar", "drum"]:
			if float(p["side"]) < 0.0:
				left.append(p)
			else:
				right.append(p)
	for k in left.size():
		for p: Dictionary in [left[k], right[k]]:
			p["t0"] = 6.4 + k * 0.62 + (0.24 if float(p["side"]) > 0.0 else 0.0)
			p["dur"] = 1.2
			p["lift"] = 2.2
			p["approach"] = Vector3(float(p["side"]) * 0.8, 1.1, 0.8)
			p["spin"] = 1.0
			p["spin_axis"] = Vector3.UP
	# the ring climbs from the bottom up both sides at once
	var ring: Array = by_kind.get("ring", [])
	ring.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return sin(float(a["angle"])) < sin(float(b["angle"])))
	for k in ring.size():
		var p: Dictionary = ring[k]
		p["t0"] = 10.4 + k * 0.3
		p["dur"] = 1.45
		p["lift"] = 2.6
		var out := Vector3(cos(float(p["angle"])), sin(float(p["angle"])), 0)
		p["approach"] = out * 1.6 + Vector3(0, 0, 2.2)
		p["spin"] = 1.3
		p["spin_axis"] = Vector3(_rng.randf_range(-1, 1), 1.0, _rng.randf_range(-1, 1)).normalized()
		p["order"] = k
	# the crowns over the pillars
	for p: Dictionary in by_kind.get("crown", []):
		p["t0"] = 15.2 + (0.3 if float(p["side"]) > 0.0 else 0.0)
		p["dur"] = 1.2
		p["lift"] = 2.0
		p["approach"] = Vector3(float(p["side"]) * 1.4, 1.2, 0.6)
	# the keystone: rises spinning high over the ring, hangs, then drops into place
	for p: Dictionary in by_kind.get("keystone", []):
		p["t0"] = 15.6
		p["dur"] = 2.4
		p["lift"] = 5.0
		p["approach"] = Vector3(0, 3.2, 0)
		p["spin"] = 2.0
		p["spin_axis"] = Vector3.UP
	# the rune ring locks together inside it
	i = 0
	for p: Dictionary in by_kind.get("inner", []):
		p["t0"] = 18.3 + i * 0.12
		p["dur"] = 1.1
		p["lift"] = 2.0
		p["approach"] = Vector3(0, 0, 1.4)
		p["spin"] = 1.0
		i += 1
	# the moments in between
	_events = [
		[0.0, _ev_wake],
		[1.6, _ev_cracks_glow],
		[2.5, _ev_swirl],
		[13.0, func() -> void: Audio.play_at("gust", global_position + Vector3(0, 4, 0), -4.0, 0.8)],
		[18.05, _ev_keystone],
		[19.6, _ev_energy_chase],
		[20.4, _ev_open],
		[22.6, _ev_done],
	]
	_events.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))


## Starts the rebuilding.
func assemble() -> void:
	if _t >= 0.0 or is_open:
		return
	is_assembling = true
	_t = 0.0
	_next_event = 0


## Jumps straight to the end (when the cinematic is skipped).
func finish_now() -> void:
	if is_open:
		return
	if _t < 0.0:
		_t = 0.0
	while _next_event < _events.size():
		var ev: Array = _events[_next_event]
		_next_event += 1
		if ev[1] != _ev_wake and ev[1] != _ev_swirl:
			(ev[1] as Callable).call()
	for p: Dictionary in _pieces:
		_land(p, true)
	_t = CINE_LEN


func _process(delta: float) -> void:
	shake = maxf(shake - delta * 2.5, 0.0)
	if is_open:
		_inner_ring.rotate_z(delta * 0.35)
		_crystal.rotate_y(delta * 0.8)
		for k in _shards.size():
			var s := _shards[k]
			var a := Time.get_ticks_msec() * 0.0004 + float(k) / _shards.size() * TAU
			s.position = RING_C + Vector3(cos(a) * (RING_OUT + 1.4), sin(a) * (RING_OUT + 1.4), sin(a * 3.0) * 0.4)
			s.rotate_y(delta * 1.5)
		var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.002)
		_light.light_energy = 2.6 + pulse * 0.8
	if _t < 0.0 or not is_assembling:
		return
	_t += delta
	while _next_event < _events.size() and _t >= float(_events[_next_event][0]):
		var ev: Array = _events[_next_event]
		_next_event += 1
		(ev[1] as Callable).call()
	for p: Dictionary in _pieces:
		if not p["done"]:
			_fly(p)


## Moves one piece along its flight for the current time.
func _fly(p: Dictionary) -> void:
	var mi: MeshInstance3D = p["node"]
	var t0: float = p["t0"]
	var dur: float = p["dur"]
	var ruin: Transform3D = p["ruin"]
	var home: Transform3D = p["home"]
	var u := (_t - t0) / dur
	if u < 0.0:
		# tremble before it goes; harder as the moment nears
		var near := clampf(1.0 - (t0 - _t) / 3.0, 0.0, 1.0) * clampf(_t / 2.0, 0.0, 1.0)
		var j := Vector3(sin(_t * 41.0 + t0 * 7.0), sin(_t * 37.0 + t0 * 3.0) * 0.5, cos(_t * 47.0 + t0 * 5.0)) * 0.035 * near
		mi.transform = Transform3D(ruin.basis, ruin.origin + j)
		return
	if not p.has("left"):
		p["left"] = true
		_lift_off(p)
	if u >= 1.0:
		_land(p, false)
		return
	# a cubic curve: straight up out of the heap, across, and in from the front
	var up := Vector3(0, float(p["lift"]), 0)
	var appr: Vector3 = p["approach"]
	if p["parent"] != null:
		up = (p["parent"] as Node3D).transform.basis.inverse() * up
	var p0 := ruin.origin
	var p1 := ruin.origin + up
	var p2 := home.origin + appr
	var p3 := home.origin
	var kind: String = p["kind"]
	var s: float
	if kind == "keystone":
		# rise fast, hang turning at the top, then drop hard
		if u < 0.5:
			s = 0.75 * _ease_out(u / 0.5)
		elif u < 0.8:
			s = 0.75 + 0.05 * (u - 0.5) / 0.3
		else:
			var k := (u - 0.8) / 0.2
			s = 0.8 + 0.2 * k * k
	elif kind == "rubble":
		s = smoothstep(0.0, 1.0, u)
	else:
		s = _ease_in_out(u)
	var pos := _bezier(p0, p1, p2, p3, s)
	if kind == "rubble":
		# swirl round the ring while it builds
		var sw := sin(u * PI) * 3.0
		var a := u * TAU * 1.2 + float(p["t0"]) * 3.0
		pos += Vector3(cos(a) * sw, sin(a * 1.3) * 0.6, sin(a) * sw * 0.5)
	var q0 := ruin.basis.get_rotation_quaternion()
	var q1 := home.basis.get_rotation_quaternion()
	var r := smoothstep(0.1, 0.92, s)
	var q := q0.slerp(q1, r)
	var spin: float = p["spin"]
	if spin != 0.0:
		q = q * Quaternion(p["spin_axis"], sin(r * PI) * spin)
	var sc := home.basis.get_scale()
	if kind == "rubble" and u > 0.85:
		sc *= clampf((1.0 - u) / 0.15, 0.0, 1.0)
	mi.transform = Transform3D(Basis(q).scaled(sc), pos)


func _bezier(a: Vector3, b: Vector3, c: Vector3, d: Vector3, t: float) -> Vector3:
	var it := 1.0 - t
	return a * it * it * it + b * 3.0 * it * it * t + c * 3.0 * it * t * t + d * t * t * t


func _ease_in_out(u: float) -> float:
	return u * u * (3.0 - 2.0 * u) if u < 0.999 else 1.0


func _ease_out(u: float) -> float:
	return 1.0 - (1.0 - u) * (1.0 - u)


## A piece tears itself out of the heap: dust, a grinding sound, its runes stir.
func _lift_off(p: Dictionary) -> void:
	if p.has("body"):
		(p["body"] as StaticBody3D).collision_layer = 0
	var mi: MeshInstance3D = p["node"]
	var at := mi.global_position
	var kind: String = p["kind"]
	if kind == "rubble":
		if _rng.randf() < 0.35:
			FX.smoke_puff(get_parent(), at, 0.6, Color(0.6, 0.56, 0.5), 6)
		return
	FX.smoke_puff(get_parent(), at, 0.9 + float(p["weight"]) * 0.6, Color(0.62, 0.58, 0.5), 10)
	FX.burst(get_parent(), at, Color(0.5, 0.45, 0.38), 10, 2.5, 0.16)
	Audio.play_at("portal_grind", at, -6.0 + float(p["weight"]) * 2.0, _rng.randf_range(0.85, 1.15))


## A piece reaches its place: it locks in with a thud, a puff and a spark,
## and the rune lines on it light.
func _land(p: Dictionary, quiet: bool) -> void:
	if p["done"]:
		return
	p["done"] = true
	p["left"] = true
	var mi: MeshInstance3D = p["node"]
	var home: Transform3D = p["home"]
	mi.transform = home
	var kind: String = p["kind"]
	if kind == "rubble":
		mi.visible = false
		if not quiet:
			FX.sparkle_burst(get_parent(), mi.global_position, GOLD, 6, 1.2, 0.12)
		return
	if p.has("body"):
		(p["body"] as StaticBody3D).collision_layer = 1
	elif p["solid"]:
		_add_collider(p)
	if quiet:
		if p.has("mat_index"):
			_ring_mats[int(p["mat_index"])].set_shader_parameter("rune_glow", 0.9)
		return
	var at := mi.global_position
	var w: float = p["weight"]
	shake = maxf(shake, 0.12 + w * 0.18)
	Audio.play_at("stone_slam", at, -8.0 + w * 4.0, _rng.randf_range(0.85, 1.1) / sqrt(w))
	FX.smoke_puff(get_parent(), at - Vector3(0, 0.3, 0), 0.7 + w * 0.5, Color(0.66, 0.62, 0.55), 8)
	FX.sparkle_burst(get_parent(), at, RUNE_COL, int(8 + w * 10), 2.0 + w, 0.14)
	# a little settle: dip and come back
	var tw := mi.create_tween()
	tw.tween_property(mi, "position", home.origin - Vector3(0, 0.06 * w, 0), 0.06)
	tw.tween_property(mi, "position", home.origin, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	match kind:
		"ring":
			var k: int = p["order"]
			var sc: Array = GameState.REGION_SCALES[0]
			Audio.play_harp_at(sc[k % 7], at, -4.0, 0 if k < 7 else 1)
			var m := _ring_mats[int(p["mat_index"])]
			var gt := create_tween()
			gt.tween_method(func(v: float) -> void: m.set_shader_parameter("rune_glow", v), 2.6, 0.7, 0.9)
			FX.flash(get_parent(), at, RUNE_COL, 1.2, 0.3, 1.5)
		"drum", "pillar", "crown":
			if kind == "crown" or (kind == "pillar" and mi.mesh is ArrayMesh):
				FX.shock_ring(get_parent(), at, RUNE_COL, 1.6, 0.35)
		"inner":
			Audio.play_at("bell_small", at, -10.0, _rng.randf_range(1.2, 1.5))
		"keystone":
			pass
		"dais", "step":
			FX.shock_ring(get_parent(), Vector3(at.x, global_position.y + DAIS_TOP + 0.05, at.z), Color(0.8, 0.75, 0.6), 2.2, 0.4, Vector3.UP, 1.5)


func _ev_wake() -> void:
	_rumble_player = Audio.make_loop_player("rumble", 2.0)
	if _rumble_player != null:
		add_child(_rumble_player)
		_rumble_player.position = Vector3(0, 1.5, 0)
		_rumble_player.play()
		var tw := _rumble_player.create_tween()
		tw.tween_interval(17.0)
		tw.tween_property(_rumble_player, "volume_db", -40.0, 4.0)
		tw.tween_callback(_rumble_player.queue_free)
	var gt := create_tween().set_parallel(true)
	gt.tween_method(func(v: float) -> void: _ground_rune_mat.set_shader_parameter("energy", v), 0.0, 1.1, 3.0)
	gt.tween_method(func(v: float) -> void: _ground_rune_mat.set_shader_parameter("open_amount", v), 0.0, 1.0, 8.0)
	for k in 5:
		get_tree().create_timer(0.3 + k * 0.45).timeout.connect(func() -> void:
			if not is_inside_tree():
				return
			var a := _rng.randf() * TAU
			FX.smoke_puff(get_parent(), to_global(Vector3(cos(a) * 3.0, 1.0, sin(a) * 2.5)), 1.4, Color(0.62, 0.58, 0.5), 14))
	shake = 0.25


func _ev_cracks_glow() -> void:
	var mats: Array = [_carved_mat, _fluted_mat, _block_mat, _stone_mat]
	mats.append_array(_ring_mats)
	var tw := create_tween().set_parallel(true)
	for m: ShaderMaterial in mats:
		tw.tween_method(func(v: float) -> void: m.set_shader_parameter("rune_glow", v), 0.0, 0.45, 1.6)
	Audio.play_at("shimmer", global_position + Vector3(0, 2, 0), -6.0, 0.7)


func _ev_swirl() -> void:
	_swirl = FX.orbit_motes(GOLD, 7.5, 9.0, 160, 0.12)
	_swirl.position = Vector3(0, DAIS_TOP, 0)
	add_child(_swirl)


func _ev_keystone() -> void:
	var at := to_global(RING_C + Vector3(0, RING_OUT + 0.3, 0))
	shake = 1.0
	Audio.play_at("bell", at, 2.0, 0.85)
	Audio.play_at("stone_slam", at, 4.0, 0.7)
	FX.flash(get_parent(), at, Color(1.0, 0.95, 0.8), 4.0, 0.5, 6.0)
	FX.shock_ring(get_parent(), to_global(RING_C), RUNE_COL, 9.0, 0.6, global_transform.basis.z, 4.0)
	FX.sparkle_burst(get_parent(), at, GOLD, 60, 6.0, 0.2)
	_ring_mats[17].set_shader_parameter("rune_glow", 1.6)
	var ct := create_tween()
	ct.tween_property(_crystal_mat, "emission_energy_multiplier", 6.0, 0.25)
	ct.tween_property(_crystal_mat, "emission_energy_multiplier", 3.0, 1.2)


## Light races round the ring from the keystone, both ways, and meets at the bottom.
func _ev_energy_chase() -> void:
	Audio.play("restore", -4.0, 1.12)
	for k in 17:
		var m := _ring_mats[k]
		var p: Dictionary
		for q: Dictionary in _pieces:
			if q.get("mat_index", -1) == k:
				p = q
		var ang: float = p["angle"]
		var from_top := absf(wrapf(ang - PI * 0.5, -PI, PI)) / PI
		var tw := create_tween()
		tw.tween_interval(from_top * 0.8)
		tw.tween_method(func(v: float) -> void: m.set_shader_parameter("rune_glow", v), 0.7, 3.0, 0.12)
		tw.tween_method(func(v: float) -> void: m.set_shader_parameter("rune_glow", v), 3.0, 1.1, 0.7)
	var it := create_tween()
	it.tween_property(_inner_mat, "emission_energy_multiplier", 4.0, 0.6)
	it.tween_property(_inner_mat, "emission_energy_multiplier", 2.2, 1.0)


func _ev_open() -> void:
	_vortex.visible = true
	_motes.emitting = true
	var at := to_global(RING_C)
	Audio.play_at("shimmer", at, 4.0, 0.9)
	Audio.play_at("whoosh_fall", at, -8.0, 1.3)
	FX.flash(get_parent(), at, Color(0.85, 0.95, 1.0), 5.0, 0.7, 5.0)
	shake = maxf(shake, 0.5)
	var tw := create_tween().set_parallel(true)
	tw.tween_method(func(v: float) -> void: _vortex_mat.set_shader_parameter("open_amount", v), 0.0, 1.0, 2.2).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(v: float) -> void: _motes_mat.set_shader_parameter("strength", v), 0.0, 1.0, 1.8)
	tw.tween_property(_light, "light_energy", 3.2, 2.0)
	tw.tween_method(func(v: float) -> void: _ground_rune_mat.set_shader_parameter("energy", v), 1.1, 1.8, 2.0)
	# a column of light from the dais, and crystal shards wheeling round the ring
	_beam = FX.rising_column(Color(0.7, 0.92, 1.0), 2.4, 22.0, 90)
	_beam.position = RING_C + Vector3(0, -RING_OUT + 0.2, 0)
	add_child(_beam)
	for k in 6:
		var s := MeshInstance3D.new()
		s.mesh = _gem_mesh(0.22, 0.45)
		s.material_override = _crystal_mat
		s.position = RING_C
		s.scale = Vector3.ONE * 0.01
		add_child(s)
		_shards.append(s)
		var st := s.create_tween()
		st.tween_interval(0.12 * k)
		st.tween_property(s, "scale", Vector3.ONE, 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if _swirl != null:
		var sw := _swirl
		var ft := sw.create_tween()
		ft.tween_interval(2.0)
		ft.tween_callback(sw.queue_free)
		_swirl = null
	is_open = true


func _ev_done() -> void:
	is_assembling = false
	_area.monitoring = true
	_ramp.collision_layer = 1
	for m: ShaderMaterial in [_carved_mat, _fluted_mat, _block_mat, _stone_mat]:
		m.set_shader_parameter("rune_glow", 0.3)
	assembled.emit()


# ================================================================ the cinematic camera

## Where the camera is `t` seconds into the rebuilding: from where the player
## stood (`start`) high over the forest to the ruins, then round the portal
## as it builds. Positions are in the portal's space.
const CAM_KEYS := [
	[4.5, Vector3(11.0, 7.5, 22.0), Vector3(0.0, 3.0, 0.0)],
	[8.5, Vector3(-12.0, 4.0, 14.5), Vector3(-2.0, 3.2, 0.0)],
	[12.5, Vector3(7.0, 5.5, 17.5), Vector3(0.0, 5.5, 0.0)],
	[15.6, Vector3(3.0, 8.0, 15.0), Vector3(0.0, 8.0, 0.0)],
	[18.2, Vector3(1.5, 10.5, 11.0), Vector3(0.0, 11.0, 0.0)],
	[20.2, Vector3(0.0, 7.5, 15.0), Vector3(0.0, 7.0, 0.0)],
	[CINE_LEN, Vector3(0.0, 5.5, 26.0), Vector3(0.0, 6.0, 0.0)],
]

func camera_xf(t: float, start: Transform3D) -> Transform3D:
	var first: Array = CAM_KEYS[0]
	var pos: Vector3
	var look: Vector3
	if t < float(first[0]):
		var e := smoothstep(0.0, 1.0, t / float(first[0]))
		var a := start.origin
		var b := to_global(first[1])
		pos = a.lerp(b, e) + Vector3(0, sin(e * PI) * clampf(a.distance_to(b) * 0.3, 6.0, 45.0), 0)
		var la := start.origin - start.basis.z * 12.0
		look = la.lerp(to_global(first[2]), smoothstep(0.0, 1.0, minf(e * 1.4, 1.0)))
	else:
		var n := CAM_KEYS.size()
		var i := 0
		while i < n - 2 and t > float(CAM_KEYS[i + 1][0]):
			i += 1
		var ta: float = CAM_KEYS[i][0]
		var tb: float = CAM_KEYS[i + 1][0]
		var u := clampf((t - ta) / (tb - ta), 0.0, 1.0)
		pos = to_global(_catmull(CAM_KEYS, i, u, 1))
		look = to_global(_catmull(CAM_KEYS, i, u, 2))
	var xf := Transform3D(Basis.looking_at(look - pos, Vector3.UP), pos)
	if shake > 0.0:
		var s := shake * shake * 0.35
		var tm := Time.get_ticks_msec() * 0.001
		xf.origin += Vector3(sin(tm * 53.0), sin(tm * 61.0 + 1.0), sin(tm * 47.0 + 2.0)) * s
	return xf


func _catmull(keys: Array, i: int, u: float, which: int) -> Vector3:
	var n := keys.size()
	var p0: Vector3 = keys[maxi(i - 1, 0)][which]
	var p1: Vector3 = keys[i][which]
	var p2: Vector3 = keys[i + 1][which]
	var p3: Vector3 = keys[mini(i + 2, n - 1)][which]
	var u2 := u * u
	var u3 := u2 * u
	return 0.5 * ((2.0 * p1) + (-p0 + p2) * u + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * u2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * u3)


# ================================================================ interaction

func get_prompt() -> String:
	if is_open:
		return "Step through to the Floating Highlands"
	return "Examine the broken portal"


func get_interact_point() -> Vector3:
	return to_global(Vector3(0, 1.0, 7.0))


func interact() -> void:
	if not is_open:
		GameState.show_message("A heap of carved stone: the pieces of a great ring portal, broken and overgrown.\nFaintly, from somewhere beyond it, the wind sings in a key you don't know.\nRestore the Verdant Forest's melody and it may remember its shape.", 6.0)
		return
	_enter()


func _enter() -> void:
	if _entered or not is_open:
		return
	_entered = true
	FX.flash(get_parent(), to_global(RING_C), Color(0.9, 0.97, 1.0), 6.0, 0.8, 5.0)
	get_tree().call_group("main", "travel_to_highlands")
