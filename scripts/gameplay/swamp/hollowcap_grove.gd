extends Node3D
## The Hollowcap Grove (C#). An ancient clearing in the middle of the swamp
## where enormous glowing mushrooms have grown into an instrument. Shallow
## water rings a mossy island; old stones lean in the moss; vines hang from
## caps the size of trees, and spores drift through the dusk.
##
## On a round stone platform four mushroom drums stand about one vast golden
## Crowncap, and before it an ancient tablet keeps four dark symbols.
##
##   Thrumcap   low, deep drum         blue, broad and heavy; ripples the water
##   Tinklecap  high, bell-like        small, violet; puffs glowing spores
##   Embercap   sharp, wooden          orange; a pulse of light runs down its roots
##   Deepbell   hollow, mid-range      big, green; sets nearby mushrooms shaking
##   Crowncap   a great harmony        golden, ringed; wakes only for the rhythm
##
## 1. Strike a drum (play any note at it, or touch it with E): it sounds, its
##    cap lights, and its symbol kindles on the tablet.
## 2. Three rhythm stones about the grove (numbered I, II and III) each keep
##    two beats of an ancient rhythm. Come near one (or sing to it) and its
##    little mushrooms play their part while its symbols glow.
## 3. Play the whole rhythm on the platform's drums, six strikes, keeping the
##    beat (no more than WINDOW seconds between strikes). A wrong strike is a
##    mistake; three mistakes, or a lost beat, and the grove forgets.
## Then every mushroom lights, roots glow out under the water, the ground
## hums, the Crowncap opens like a crown and a lost note rises from it.
##
## Placed at the clearing's centre (y = 0). Set `ground` (world height at
## x, z) and `note_node` (the hidden C#) before adding it. Emits `solved`.

signal solved

const ML := preload("res://scripts/world/mesh_lib.gd")
const FX := preload("res://scripts/gameplay/fx.gd")
const CK := preload("res://scripts/gameplay/creature_kit.gd")
const SP := preload("res://scripts/world/swamp_props.gd")

const THRUM := 0
const TINKLE := 1
const EMBER := 2
const DEEP := 3
const NAMES := ["Thrumcap", "Tinklecap", "Embercap", "Deepbell"]
const SOUNDS := ["thrum", "tinkle", "ember", "deepbell"]
const COLS := [Color(0.25, 0.6, 1.0), Color(0.78, 0.45, 1.0), Color(1.0, 0.52, 0.16), Color(0.36, 0.95, 0.55)]
const GOLD := Color(1.0, 0.8, 0.32)
const SEQ := [THRUM, TINKLE, DEEP, EMBER, TINKLE, THRUM]
## the rhythm stones: two beats each, in order
const GROUPS := [[THRUM, TINKLE], [DEEP, EMBER], [TINKLE, THRUM]]
const GROUP_ANGLES := [1.05, 2.8, -2.25]
const GROUP_R := 21.0
const NUMERALS := ["I", "II", "III"]
const BEAT := 0.85               # the stones' tempo
const WINDOW := 3.0              # longest gap allowed between strikes
const MAX_MISTAKES := 3
const PLAT_R := 6.2
const DRUM_R := 4.3
## the drums round the platform (angle from the tablet side), and which is which
const DRUM_ANGLES := [-1.85, -0.62, 0.62, 1.85]
const DRUM_TYPES := [DEEP, THRUM, TINKLE, EMBER]
const CROWN_H := 8.5
const CROWN_R := 6.2

var ground: Callable
var water_y := 0.0
var note_node: Node3D
var done := false
var step := 0
var mistakes := 0
var _since := 0.0
var _found: Array[bool] = [false, false, false, false]
var _told_all := false
var _top := 0.0                  # platform top (local y)
var _drums: Array = []           # by type: {root, cap, mat, gill, light, pos}
var _glyph_mats: Array = []      # tablet symbols, by type
var _pip_mats: Array[StandardMaterial3D] = []   # the six carved beats
const PAT_DIM := 0.22     # an unplayed beat: faint, but readable
const PAT_LIT := 3.4
var _beat_ring: StandardMaterial3D
var _glows: Array = []           # [material, resting energy] lit in the finale
var _wobblers: Array = []        # [node, base scale, wobble]
var _ember_roots: Array = []     # materials, root tip last
var _water_roots: Array = []     # one material per ring, centre outward
var _petals: Array = []          # [node, tangent axis]
var _crown_rings: StandardMaterial3D
var _crown_light: OmniLight3D
var _stones: Array = []          # rhythm stones
var _rng := RandomNumberGenerator.new()
var _t := 0.0
var _hint_cd := 0.0
var _greeted := false
var _player: Node3D


func _ready() -> void:
	add_to_group("hollowcap_grove")
	_rng.seed = 4242
	_player = get_tree().get_first_node_in_group("player") as Node3D
	_top = _gy(0.0, 0.0) + 0.38
	_build_platform()
	_build_crown()
	for i in DRUM_TYPES.size():
		_build_drum(i)
	_build_tablet()
	for g in GROUPS.size():
		_build_stone(g)
	_build_ruins()
	_build_mushrooms()
	_build_water_roots()
	_build_air()
	_drums.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["type"]) < int(b["type"]))
	if GameState.has_note(8):
		_settle()


# ---------------------------------------------------------------- helpers

func _gy(lx: float, lz: float) -> float:
	if ground.is_valid():
		return float(ground.call(position.x + lx, position.z + lz))
	return 0.4


func _at(lx: float, lz: float, up: float = 0.0) -> Vector3:
	return Vector3(lx, _gy(lx, lz) + up, lz)


func _dir(a: float) -> Vector3:
	return Vector3(sin(a), 0.0, cos(a))


## A smooth ring (the stock torus is too coarse at this size).
static func _ring(inner: float, outer: float) -> TorusMesh:
	var t := ML.torus(inner, outer)
	t.rings = 96
	t.ring_segments = 8
	return t


func _glow_mat(col: Color, energy: float) -> StandardMaterial3D:
	var m := ML.emissive(col, energy, false)
	_glows.append([m, energy])
	return m


## A cap material that glows softly (and is listed for the finale).
func _cap_mat(col: Color, energy: float) -> StandardMaterial3D:
	var m := CK.mat("cap", col.darkened(0.35), col, energy)
	_glows.append([m, energy])
	return m


## An organic mushroom: a bent stem flaring into the ground, a lumpy cap,
## glowing gills under it and pale spots on top. Returns its parts.
func _mushroom(pos: Vector3, h: float, cap_r: float, col: Color, seed_value: int, opts: Dictionary = {}) -> Dictionary:
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = _rng.randf() * TAU
	add_child(root)
	var stem_r: float = opts.get("stem", cap_r * 0.22)
	var lean := Vector3(_rng.randf_range(-1, 1), 0, _rng.randf_range(-1, 1)).normalized() * h * float(opts.get("lean", 0.08))
	var pts: Array[Vector3] = []
	for i in 7:
		var t := float(i) / 6.0
		pts.append(Vector3(0, -0.4 + t * (h + 0.4), 0) + lean * t * t)
	var radii: Array[float] = []
	for i in 7:
		var t := float(i) / 6.0
		radii.append(stem_r * (1.0 + 1.4 * pow(1.0 - t, 4.0)) * (1.0 - 0.15 * t))
	var stem_col: Color = opts.get("stem_col", col.lerp(Color(0.9, 0.88, 0.8), 0.75))
	var stem := ML.mesh_instance(CK.tube(pts, radii, 12), CK.mat("velvet", stem_col))
	root.add_child(stem)
	var top := pts[6]
	var squash: float = opts.get("squash", 0.42)
	var cap_mat := _cap_mat(col, float(opts.get("glow", 0.55)))
	var cap := ML.mesh_instance(ML.lumpy_blob(cap_r, seed_value, 0.12, 10, 18, squash), cap_mat)
	cap.position = top + Vector3(0, cap_r * squash * 0.35, 0)
	root.add_child(cap)
	var gill_mat := _glow_mat(col.lightened(0.25), float(opts.get("gill", 1.4)))
	var gill := ML.mesh_instance(ML.disc(cap_r * 0.86, 20), gill_mat, false)
	gill.rotation.x = PI
	gill.position = top + Vector3(0, -cap_r * squash * 0.25, 0)
	root.add_child(gill)
	var spots := int(opts.get("spots", 5))
	if spots > 0:
		var spot_mat := _glow_mat(col.lightened(0.6), 1.6)
		var spot := CK.ellipsoid(1.0, 0.3, 1.0, 5, 8)
		for k in spots:
			var a := _rng.randf() * TAU
			var r := _rng.randf_range(0.2, 0.7) * cap_r
			var sm := ML.mesh_instance(spot, spot_mat, false)
			sm.scale = Vector3.ONE * cap_r * _rng.randf_range(0.06, 0.1)
			sm.position = cap.position + Vector3(cos(a) * r, cap_r * squash * (1.0 - pow(r / cap_r, 2.0)) * 0.95, sin(a) * r)
			root.add_child(sm)
	if bool(opts.get("solid", false)):
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = stem_r * 1.3
		cyl.height = h + 0.4
		cs.shape = cyl
		cs.position = Vector3(0, (h - 0.4) * 0.5, 0)
		body.add_child(cs)
		root.add_child(body)
	if bool(opts.get("vines", false)):
		var mm := SP.moss_material()
		for k in int(opts.get("vine_count", 6)):
			var a2 := float(k) / float(opts.get("vine_count", 6)) * TAU + _rng.randf_range(-0.3, 0.3)
			var vs := ML.mesh_instance(SP.moss_strands(seed_value * 7 + k, 4, _rng.randf_range(h * 0.25, h * 0.5)), mm, false)
			vs.position = cap.position + Vector3(cos(a2), 0, sin(a2)) * cap_r * 0.8
			root.add_child(vs)
	if bool(opts.get("wobble", true)):
		_wobblers.append([root, root.scale, 0.0])
	return {"root": root, "cap": cap, "mat": cap_mat, "gill": gill_mat, "top": top}


## A strip of a dome (one petal of the Crowncap), as its own mesh.
## `profile` is Vector2(radius, y) from the rim upward; `pivot` is subtracted.
static func _sector(profile: Array[Vector2], a0: float, a1: float, steps: int, pivot: Vector3, inside: bool = false) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in profile.size() - 1:
		for k in steps:
			var b0 := lerpf(a0, a1, float(k) / steps)
			var b1 := lerpf(a0, a1, float(k + 1) / steps)
			var p00 := Vector3(cos(b0) * profile[j].x, profile[j].y, sin(b0) * profile[j].x) - pivot
			var p01 := Vector3(cos(b1) * profile[j].x, profile[j].y, sin(b1) * profile[j].x) - pivot
			var p10 := Vector3(cos(b0) * profile[j + 1].x, profile[j + 1].y, sin(b0) * profile[j + 1].x) - pivot
			var p11 := Vector3(cos(b1) * profile[j + 1].x, profile[j + 1].y, sin(b1) * profile[j + 1].x) - pivot
			if inside:
				for v in [p00, p10, p01, p01, p10, p11]:
					st.add_vertex(v)
			else:
				for v in [p00, p01, p10, p01, p11, p10]:
					st.add_vertex(v)
	st.generate_normals()
	return st.commit()


# ---------------------------------------------------------------- the platform

func _build_platform() -> void:
	var y0 := _gy(0.0, 0.0)
	var stone := SP.stone(0.55, 0.7, Color(0.42, 0.42, 0.38))
	var disc := ML.mesh_instance(ML.cylinder(PLAT_R, PLAT_R + 1.0, _top - y0 + 0.6, 40), stone)
	disc.position = Vector3(0, (_top + y0 - 0.6) * 0.5, 0)
	add_child(disc)
	ML.make_solid_convex(disc)
	# worn rings cut in the top, a faint glow in the grooves
	var groove := _glow_mat(Color(0.35, 0.85, 0.9), 0.35)
	for r: float in [2.6, PLAT_R - 0.45]:
		var ring := ML.mesh_instance(_ring(r - 0.06, r + 0.06), groove, false)
		ring.position = Vector3(0, _top + 0.005, 0)
		ring.scale = Vector3(1.0, 0.2, 1.0)
		add_child(ring)
	# the beat ring: bright while the rhythm is running, fading as time runs out
	_beat_ring = ML.emissive(GOLD, 0.0, false)
	var br := ML.mesh_instance(_ring(PLAT_R - 0.25, PLAT_R - 0.05), _beat_ring, false)
	br.position = Vector3(0, _top + 0.01, 0)
	br.scale = Vector3(1.0, 0.2, 1.0)
	add_child(br)
	# moss creeping over the edge
	var moss := CK.mat("velvet", Color(0.2, 0.33, 0.12))
	for k in 14:
		var a := float(k) / 14.0 * TAU + _rng.randf_range(-0.2, 0.2)
		var m := ML.mesh_instance(ML.lumpy_blob(1.0, 4600 + k, 0.3, 6, 10, 0.25), moss)
		m.scale = Vector3(_rng.randf_range(0.6, 1.2), 0.5, _rng.randf_range(0.5, 0.9))
		m.position = _dir(a) * (PLAT_R + 0.35) + Vector3(0, _top - 0.12, 0)
		m.rotation.y = -a
		add_child(m)


# ---------------------------------------------------------------- the Crowncap

func _build_crown() -> void:
	var gold := Color(0.95, 0.72, 0.28)
	# a great flaring stem
	var stem_mat := CK.mat("velvet", Color(0.93, 0.86, 0.68))
	var stem := ML.mesh_instance(ML.lathe([Vector2(2.7, -0.3), Vector2(2.2, 0.3), Vector2(1.6, 1.3), Vector2(1.3, CROWN_H * 0.45), Vector2(1.15, CROWN_H * 0.85), Vector2(1.6, CROWN_H), Vector2(0.0, CROWN_H + 0.1)], 28), stem_mat)
	stem.position = Vector3(0, _top, 0)
	add_child(stem)
	SP.cyl_body(self, 1.6, CROWN_H, Vector3(0, _top + CROWN_H * 0.5, 0))
	# the cap: eight petals of a golden dome, hinged at the rim
	var cap_y := _top + CROWN_H - 0.3
	var dome: Array[Vector2] = []
	var under: Array[Vector2] = []
	for u in 9:
		var th := float(u) / 8.0 * PI * 0.5
		dome.append(Vector2(CROWN_R * pow(cos(th), 0.8), 3.2 * sin(th)))
		under.append(Vector2(CROWN_R * 0.95 * pow(cos(th), 0.8), 3.2 * sin(th) - 0.25))
	dome.push_front(Vector2(CROWN_R * 0.96, -0.4))
	var cap_mat := _cap_mat(gold, 0.5)
	cap_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var gill_mat := _glow_mat(Color(1.0, 0.68, 0.3), 1.2)
	_crown_rings = ML.emissive(GOLD, 0.6, false)
	_glows.append([_crown_rings, 0.6])
	var count := 8
	for k in count:
		var a0 := float(k) / count * TAU + 0.015
		var a1 := float(k + 1) / count * TAU - 0.015
		var m := (a0 + a1) * 0.5
		var hinge := Vector3(cos(m) * CROWN_R * 0.96, -0.4, sin(m) * CROWN_R * 0.96)
		var petal := Node3D.new()
		petal.position = Vector3(0, cap_y, 0) + hinge
		add_child(petal)
		petal.add_child(ML.mesh_instance(_sector(dome, a0, a1, 4, hinge), cap_mat))
		petal.add_child(ML.mesh_instance(_sector(under, a0, a1, 4, hinge, true), gill_mat, false))
		# its glowing rings: narrow bands raised a little off the dome
		for th: float in [0.28, 0.55, 0.8]:
			var band: Array[Vector2] = []
			for dd: float in [-0.035, 0.035]:
				var t2 := (th + dd) * PI * 0.5
				band.append(Vector2(CROWN_R * pow(cos(t2), 0.8) * 1.012, 3.2 * sin(t2) + 0.04))
			petal.add_child(ML.mesh_instance(_sector(band, a0, a1, 4, hinge), _crown_rings, false))
		_petals.append([petal, Vector3(-sin(m), 0, cos(m))])
	_crown_light = OmniLight3D.new()
	_crown_light.light_color = GOLD
	_crown_light.light_energy = 0.6
	_crown_light.omni_range = 16.0
	_crown_light.shadow_enabled = false
	_crown_light.position = Vector3(0, cap_y - 1.5, 0)
	add_child(_crown_light)
	var target := DrumTarget.new()
	target.grove = self
	target.kind = 4
	target.radius = 2.0
	target.position = Vector3(0, _top + 2.2, 0)
	add_child(target)


# ---------------------------------------------------------------- the drums

func _build_drum(i: int) -> void:
	var type: int = DRUM_TYPES[i]
	var a: float = DRUM_ANGLES[i]
	var pos := _dir(a) * DRUM_R + Vector3(0, _top, 0)
	var col: Color = COLS[type]
	var d: Dictionary
	match type:
		THRUM:
			d = _mushroom(pos, 1.05, 1.4, col, 4700, {"stem": 0.45, "squash": 0.34, "glow": 0.8, "lean": 0.02, "solid": true, "wobble": false})
		TINKLE:
			d = _mushroom(pos, 1.35, 0.6, col, 4701, {"stem": 0.12, "squash": 0.8, "glow": 0.9, "lean": 0.05, "spots": 3, "solid": true, "wobble": false})
		EMBER:
			d = _mushroom(pos, 1.0, 0.9, col, 4702, {"stem": 0.24, "squash": 0.5, "glow": 1.1, "lean": 0.04, "solid": true, "wobble": false})
			_build_ember_roots(pos)
		_:
			d = _mushroom(pos, 1.7, 1.2, col, 4703, {"stem": 0.32, "squash": 0.78, "glow": 0.8, "lean": 0.03, "solid": true, "wobble": false})
	var light := OmniLight3D.new()
	light.light_color = col
	light.light_energy = 0.25
	light.omni_range = 4.0
	light.shadow_enabled = false
	light.position = (d["top"] as Vector3) + Vector3(0, 0.6, 0)
	(d["root"] as Node3D).add_child(light)
	d["light"] = light
	d["type"] = type
	d["pos"] = pos + (d["top"] as Vector3)
	_drums.append(d)
	var target := DrumTarget.new()
	target.grove = self
	target.kind = type
	target.radius = 1.5 if type == THRUM or type == DEEP else 1.2
	target.position = d["pos"]
	add_child(target)


## Roots from the Embercap, out across the platform and down into the moss:
## a pulse of light runs along them each time it's struck.
func _build_ember_roots(pos: Vector3) -> void:
	var base := pos
	for k in 4:
		var a := float(k) / 4.0 * TAU + 0.4
		var d := Vector3(cos(a), 0, sin(a))
		var prev := base + d * 0.3 + Vector3(0, 0.05, 0)
		for s in 3:
			var nxt := base + d * (0.9 + s * 0.9) + Vector3(_rng.randf_range(-0.2, 0.2), 0.04 - s * 0.03, _rng.randf_range(-0.2, 0.2))
			var m := StandardMaterial3D.new()
			m.albedo_color = Color(0.32, 0.2, 0.12)
			m.emission_enabled = true
			m.emission = COLS[EMBER]
			m.emission_energy_multiplier = 0.15
			var seg := ML.segment(prev, nxt, 0.08 - s * 0.018, m, 6)
			add_child(seg)
			if _ember_roots.size() <= s:
				_ember_roots.append([])
			(_ember_roots[s] as Array).append(m)
			prev = nxt


# ---------------------------------------------------------------- the tablet

func _build_tablet() -> void:
	var c := _at(0.0, 9.2)
	var stone := SP.stone(0.6, 0.0, Color(0.36, 0.37, 0.33))
	SP.part(self, ML.box(Vector3(3.6, 0.6, 1.2)), stone, Transform3D(Basis(), c + Vector3(0, 0.1, 0)))
	var slab_xf := Transform3D(Basis(Vector3.RIGHT, -0.12), c + Vector3(0, 1.65, 0))
	SP.part(self, ML.box(Vector3(3.6, 2.7, 0.45)), stone, slab_xf)
	SP.box_body(self, Vector3(3.8, 3.2, 1.2), Transform3D(Basis(), c + Vector3(0, 1.4, 0)))
	# a carved line between the two rows
	var groove := StandardMaterial3D.new()
	groove.albedo_color = Color(0.2, 0.2, 0.18)
	var line := ML.mesh_instance(ML.box(Vector3(3.0, 0.05, 0.06)), groove, false)
	line.transform = slab_xf * Transform3D(Basis(), Vector3(0, 0.12, 0.23))
	add_child(line)
	var moss := CK.mat("velvet", Color(0.2, 0.34, 0.12))
	var mt := ML.mesh_instance(ML.lumpy_blob(1.0, 4800, 0.3, 6, 12, 0.3), moss)
	mt.scale = Vector3(1.6, 0.5, 0.35)
	mt.position = c + Vector3(-0.4, 3.0, -0.05)
	add_child(mt)
	# four symbol sockets, dark until each drum is struck
	var order := [THRUM, TINKLE, EMBER, DEEP]
	_glyph_mats.resize(4)
	for k in 4:
		var type: int = order[k]
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.2, 0.2, 0.18)
		m.emission_enabled = true
		m.emission = COLS[type]
		m.emission_energy_multiplier = 0.0
		_glyph_mats[type] = m
		var g := _glyph(type, m, 0.55)
		g.transform = slab_xf * Transform3D(Basis(), Vector3(-1.17 + k * 0.78, 0.68, 0.25))
		add_child(g)
	# the whole rhythm, carved below in six beats: each lights as you play it
	for k in SEQ.size():
		var type: int = SEQ[k]
		var pm := StandardMaterial3D.new()
		pm.albedo_color = (COLS[type] as Color).darkened(0.55)
		pm.emission_enabled = true
		pm.emission = COLS[type]
		pm.emission_energy_multiplier = PAT_DIM
		var x := -1.4 + k * 0.56
		var g := _glyph(type, pm, 0.42)
		g.transform = slab_xf * Transform3D(Basis(), Vector3(x, -0.35, 0.25))
		add_child(g)
		_pip_mats.append(pm)
		var num := Label3D.new()
		num.text = str(k + 1)
		num.font_size = 64
		num.pixel_size = 0.005
		num.outline_size = 0
		num.modulate = Color(0.95, 0.85, 0.55, 0.85)
		num.transform = slab_xf * Transform3D(Basis(), Vector3(x, -0.85, 0.24))
		add_child(num)
		if k < SEQ.size() - 1:
			var arrow := ML.mesh_instance(ML.cylinder(0.0, 0.05, 0.12, 3), groove, false)
			arrow.transform = slab_xf * Transform3D(Basis(Vector3.BACK, -PI * 0.5), Vector3(x + 0.28, -0.35, 0.24))
			add_child(arrow)
	SP.signpost(get_parent(), global_transform * _at(3.0, 10.6), 0.15, "THE HOLLOWCAP GROVE\nThe old drums still listen. Strike one (play any note at it, or touch it)\nand the tablet remembers its symbol.\nBeneath the symbols, the tablet shows the ancient rhythm: six beats.\nPlay it on the drums in order, keeping the beat (the stones I, II and III\nabout the grove each drum a part of it).\nThree wrong strikes, or a lost beat, and the grove forgets.")


## A carved symbol for a mushroom kind, about `size` across, facing +z.
func _glyph(type: int, m: Material, size: float) -> Node3D:
	var g := Node3D.new()
	var s := size
	match type:
		THRUM:   # rings within a ring: a deep drum's ripples
			for r: float in [0.42, 0.22]:
				var t := ML.mesh_instance(ML.torus(r * s - 0.045 * s, r * s + 0.045 * s), m, false)
				t.rotation.x = PI * 0.5
				g.add_child(t)
			var dot := ML.mesh_instance(ML.sphere(0.07 * s, 8, 6), m, false)
			g.add_child(dot)
		TINKLE:  # a star of light: a bell's ring
			for k in 3:
				var b := ML.mesh_instance(ML.box(Vector3(0.9 * s, 0.09 * s, 0.08 * s)), m, false)
				b.rotation.z = float(k) / 3.0 * PI + PI * 0.5
				g.add_child(b)
		EMBER:   # a flame
			var f := ML.mesh_instance(ML.cylinder(0.0, 0.32 * s, 0.85 * s, 3), m, false)
			f.rotation.y = PI / 6.0
			g.add_child(f)
		_:       # a bell
			var bell := ML.mesh_instance(ML.lathe([Vector2(0.42 * s, -0.36 * s), Vector2(0.36 * s, -0.25 * s), Vector2(0.25 * s, 0.05 * s), Vector2(0.2 * s, 0.3 * s), Vector2(0.0, 0.38 * s)], 12, 0.35), m, false)
			g.add_child(bell)
	return g


# ---------------------------------------------------------------- the rhythm stones

func _build_stone(gi: int) -> void:
	var a: float = GROUP_ANGLES[gi]
	var d := _dir(a)
	var c := _at(d.x * GROUP_R, d.z * GROUP_R)
	var face := atan2(-d.x, -d.z)   # turned toward the platform
	var root := Node3D.new()
	root.position = c
	root.rotation.y = face
	add_child(root)
	var stone := SP.stone(0.75, 0.0, Color(0.38, 0.39, 0.35))
	var slab := ML.mesh_instance(ML.box(Vector3(1.5, 2.9, 0.55)), stone)
	slab.position = Vector3(0, 1.2, 0)
	slab.rotation = Vector3(-0.06, 0.0, 0.05)
	root.add_child(slab)
	SP.box_body(root, Vector3(1.5, 3.0, 0.6), Transform3D(Basis(), Vector3(0, 1.2, 0)))
	var moss := CK.mat("velvet", Color(0.19, 0.33, 0.12))
	var mt := ML.mesh_instance(ML.lumpy_blob(1.0, 4900 + gi, 0.35, 6, 12, 0.45), moss)
	mt.scale = Vector3(0.95, 0.5, 0.45)
	mt.position = Vector3(0.05, 2.7, 0)
	root.add_child(mt)
	var vines := ML.mesh_instance(SP.moss_strands(4950 + gi, 4, 1.6), SP.moss_material(), false)
	vines.position = Vector3(0.3, 2.7, 0.2)
	root.add_child(vines)
	var num := Label3D.new()
	num.text = NUMERALS[gi]
	num.font_size = 120
	num.pixel_size = 0.006
	num.outline_size = 0
	num.modulate = Color(0.95, 0.85, 0.55, 0.9)
	num.position = Vector3(0, 2.15, 0.3)
	root.add_child(num)
	var beats: Array = GROUPS[gi]
	var glyphs: Array = []
	var minis: Array = []
	for k in beats.size():
		var type: int = beats[k]
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.22, 0.22, 0.2)
		m.emission_enabled = true
		m.emission = COLS[type]
		m.emission_energy_multiplier = 0.25
		var g := _glyph(type, m, 0.5)
		g.position = Vector3(0, 1.4 - k * 0.65, 0.3)
		root.add_child(g)
		glyphs.append(m)
		# a little mushroom of that kind at the stone's foot, which plays it
		var side := -1.0 if k == 0 else 1.0
		var mp := root.transform * Vector3(side * 1.35, 0.0, 0.5)
		mp.y = _gy(mp.x, mp.z)
		var size := [0.75, 0.42, 0.55, 0.7][type] as float
		var mush := _mushroom(mp, size * 1.4, size, COLS[type], 4960 + gi * 2 + k, {"glow": 0.7, "spots": 2, "wobble": false})
		minis.append([mush, type])
	var target := StoneTarget.new()
	target.grove = self
	target.index = gi
	target.position = c + Vector3(0, 1.5, 0)
	add_child(target)
	_stones.append({"pos": c, "glyphs": glyphs, "minis": minis, "next": 0.0, "busy": false})


## A rhythm stone plays its beats.
func play_stone(gi: int) -> void:
	var s: Dictionary = _stones[gi]
	if bool(s["busy"]):
		return
	s["busy"] = true
	var glyphs: Array = s["glyphs"]
	var minis: Array = s["minis"]
	for k in glyphs.size():
		get_tree().create_timer(0.35 + k * BEAT, false).timeout.connect(func() -> void:
			var gm := glyphs[k] as StandardMaterial3D
			var mush: Dictionary = (minis[k] as Array)[0]
			var type: int = (minis[k] as Array)[1]
			var root := mush["root"] as Node3D
			Audio.play_at(SOUNDS[type], root.global_position + Vector3(0, 1, 0), -2.0, 1.0)
			_flash_mat(gm, 3.5, 0.25, 0.7)
			_flash_mat(mush["mat"] as StandardMaterial3D, 3.0, 0.7, 0.6)
			var tw := create_tween()
			tw.tween_property(root, "scale", Vector3(1.15, 0.85, 1.15), 0.06)
			tw.tween_property(root, "scale", Vector3.ONE, 0.3).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
			FX.sparkle_burst(get_parent(), root.global_position + Vector3(0, 1.0, 0), COLS[type], 10, 1.6, 0.14))
	get_tree().create_timer(0.35 + glyphs.size() * BEAT + 0.4, false).timeout.connect(func() -> void:
		s["busy"] = false
		s["next"] = _t + 6.0)


func _flash_mat(m: StandardMaterial3D, peak: float, rest: float, time: float) -> void:
	m.emission_energy_multiplier = peak
	create_tween().tween_property(m, "emission_energy_multiplier", rest, time)


# ---------------------------------------------------------------- the clearing

## Old stones in the moss: broken pillars, one fallen arch, a ring of them.
func _build_ruins() -> void:
	var stone := SP.stone(0.85, 0.5, Color(0.4, 0.41, 0.37))
	var moss := CK.mat("velvet", Color(0.2, 0.34, 0.13))
	var mm := SP.moss_material()
	for k in 7:
		var a := float(k) / 7.0 * TAU + 0.45
		if absf(wrapf(a, -PI, PI)) < 0.5:
			continue
		var r := 10.5 + _rng.randf_range(-0.6, 0.6)
		var p := _at(_dir(a).x * r, _dir(a).z * r, -0.3)
		var h := _rng.randf_range(1.8, 4.2)
		var col := ML.mesh_instance(ML.cylinder(0.42, 0.55, h, 9), stone)
		col.position = p + Vector3(0, h * 0.5, 0)
		col.rotation = Vector3(_rng.randf_range(-0.08, 0.08), _rng.randf() * TAU, _rng.randf_range(-0.08, 0.08))
		add_child(col)
		SP.cyl_body(self, 0.5, h, p + Vector3(0, h * 0.5, 0))
		var cap := ML.mesh_instance(ML.lumpy_blob(0.62, 5000 + k, 0.35, 6, 10, 0.45), moss)
		cap.position = p + Vector3(0, h + 0.05, 0)
		add_child(cap)
		if k % 2 == 0:
			var vs := ML.mesh_instance(SP.moss_strands(5100 + k, 3, h * 0.55), mm, false)
			vs.position = p + Vector3(0.3, h, 0)
			add_child(vs)
	# an old arch leaning in the shallows, east
	var ac := _at(_dir(1.75).x * 15.5, _dir(1.75).z * 15.5, -0.2)
	var yaw := 1.75
	var side := Vector3(cos(yaw), 0, -sin(yaw))
	for s2: float in [-1.0, 1.0]:
		var pp := ac + side * s2 * 1.7
		SP.part(self, ML.box(Vector3(0.8, 4.2, 0.8)), stone, Transform3D(Basis(Vector3.UP, yaw), pp + Vector3(0, 2.1, 0)))
		SP.box_body(self, Vector3(0.8, 4.2, 0.8), Transform3D(Basis(Vector3.UP, yaw), pp + Vector3(0, 2.1, 0)))
	SP.part(self, ML.box(Vector3(4.4, 0.7, 1.0)), stone, Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.FORWARD, 0.06), ac + Vector3(0, 4.45, 0)))
	var top_moss := ML.mesh_instance(ML.lumpy_blob(1.0, 5200, 0.3, 6, 12, 0.3), moss)
	top_moss.scale = Vector3(2.0, 0.4, 0.6)
	top_moss.position = ac + Vector3(0, 4.85, 0)
	top_moss.rotation.y = yaw
	add_child(top_moss)
	for k in 4:
		var vs2 := ML.mesh_instance(SP.moss_strands(5210 + k, 4, 2.6), mm, false)
		vs2.position = ac + side * (-1.4 + k * 0.95) + Vector3(0, 4.2, 0)
		add_child(vs2)


## Mushrooms everywhere: tree-sized giants round the shallows hung with vines,
## big ones on the island, clusters, and stepping-stone caps in the water.
func _build_mushrooms() -> void:
	var palette := [Color(0.25, 0.6, 1.0), Color(0.2, 0.9, 0.85), Color(0.7, 0.45, 1.0), Color(1.0, 0.62, 0.22)]
	# giants (keeping the way in from the north and the old boardwalk clear)
	var giant_angles := [0.75, 1.5, 2.25, 3.0, 3.7, -2.75, -1.95, -0.85]
	for k in giant_angles.size():
		var a: float = giant_angles[k] + _rng.randf_range(-0.12, 0.12)
		var r := _rng.randf_range(24.0, 30.0)
		var p := _at(_dir(a).x * r, _dir(a).z * r, -0.2)
		var h := _rng.randf_range(12.0, 19.0)
		_mushroom(p, h, h * _rng.randf_range(0.3, 0.42), palette[k % palette.size()], 5300 + k,
			{"stem": h * 0.06, "squash": 0.36, "glow": 0.5, "gill": 1.6, "lean": 0.12, "solid": true, "vines": true, "vine_count": 8, "spots": 7})
	# big ones on the island and at its edge
	for k in 9:
		var a2 := _rng.randf() * TAU
		if absf(wrapf(a2, -PI, PI)) < 0.45:
			a2 += 0.9
		var r2 := _rng.randf_range(12.0, 17.0)
		var p2 := _at(_dir(a2).x * r2, _dir(a2).z * r2, -0.1)
		var h2 := _rng.randf_range(3.0, 7.0)
		_mushroom(p2, h2, h2 * _rng.randf_range(0.35, 0.5), palette[_rng.randi() % palette.size()], 5400 + k,
			{"squash": _rng.randf_range(0.35, 0.6), "glow": 0.6, "lean": 0.15, "solid": h2 > 4.5, "vines": h2 > 5.5, "vine_count": 4})
	# clusters of small ones
	for k in 16:
		var a3 := _rng.randf() * TAU
		var r3 := _rng.randf_range(7.5, 19.0)
		var cc := Vector2(_dir(a3).x * r3, _dir(a3).z * r3)
		var col: Color = palette[_rng.randi() % palette.size()]
		for q in _rng.randi_range(2, 4):
			var off := Vector2(_rng.randf_range(-0.9, 0.9), _rng.randf_range(-0.9, 0.9))
			var h3 := _rng.randf_range(0.35, 1.3)
			_mushroom(_at(cc.x + off.x, cc.y + off.y, -0.05), h3, h3 * _rng.randf_range(0.4, 0.6), col, 5500 + k * 5 + q,
				{"squash": 0.55, "glow": 0.9, "lean": 0.25, "spots": 2})
	# stepping-stone caps out to each rhythm stone
	for gi in GROUP_ANGLES.size():
		var a4: float = GROUP_ANGLES[gi]
		for q in 3:
			var r4 := 14.0 + q * 2.2
			var sp := Vector2(_dir(a4 + 0.12 * (q - 1)).x * r4, _dir(a4 + 0.12 * (q - 1)).z * r4)
			var gy := _gy(sp.x, sp.y)
			var cap_y := maxf(gy, water_y) + 0.22
			var col4: Color = palette[(gi + q) % palette.size()]
			var cr := _rng.randf_range(0.95, 1.3)
			var stone_cap := ML.mesh_instance(ML.lumpy_blob(cr, 5600 + gi * 3 + q, 0.08, 8, 16, 0.3), _cap_mat(col4, 0.7))
			stone_cap.position = Vector3(sp.x, cap_y, sp.y)
			add_child(stone_cap)
			var stalk := ML.mesh_instance(ML.cylinder(cr * 0.3, cr * 0.45, cap_y - gy + 0.4, 10), CK.mat("velvet", col4.lerp(Color(0.9, 0.88, 0.8), 0.7)))
			stalk.position = Vector3(sp.x, (cap_y + gy - 0.4) * 0.5, sp.y)
			add_child(stalk)
			SP.cyl_body(self, cr * 0.95, 0.3, Vector3(sp.x, cap_y + 0.05, sp.y))
			_wobblers.append([stone_cap, stone_cap.scale, 0.0])


## Roots under the shallows, from the platform out into the water: dark until
## the grove wakes, then lit ring by ring from the centre outward.
func _build_water_roots() -> void:
	var rings := 6
	for k in rings:
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.22, 0.18, 0.12)
		m.roughness = 0.8
		m.emission_enabled = true
		m.emission = Color(0.3, 0.95, 0.9)
		m.emission_energy_multiplier = 0.0
		_water_roots.append(m)
	for r_i in 10:
		var a := float(r_i) / 10.0 * TAU + _rng.randf_range(-0.15, 0.15)
		var bend := _rng.randf_range(-0.25, 0.25)
		var prev := Vector3(_dir(a).x * (PLAT_R + 0.6), 0, _dir(a).z * (PLAT_R + 0.6))
		prev.y = _gy(prev.x, prev.z) + 0.05
		for k in rings:
			var t := float(k + 1) / rings
			var aa := a + bend * t
			var r := lerpf(PLAT_R + 0.6, 27.0, t)
			var nxt := Vector3(_dir(aa).x * r, 0, _dir(aa).z * r)
			nxt.y = maxf(_gy(nxt.x, nxt.z), water_y - 0.12) + 0.04
			add_child(ML.segment(prev, nxt, lerpf(0.32, 0.1, t), _water_roots[k], 7))
			prev = nxt


func _build_air() -> void:
	# glowing spores drifting through the clearing
	var motes := FX.orbit_motes(Color(0.55, 1.0, 0.9), 16.0, 9.0, 90, 0.025)
	motes.position = Vector3(0, _top, 0)
	add_child(motes)
	var spores := FX.rising_column(Color(0.75, 0.6, 1.0), 12.0, 14.0, 40)
	spores.position = Vector3(0, _top, 0)
	add_child(spores)


# ---------------------------------------------------------------- playing

## A drum (0-3) or the Crowncap (4) is struck.
func strike(type: int) -> void:
	if type == 4:
		_strike_crown()
		return
	var d: Dictionary = _drums[type]
	var cap := d["cap"] as Node3D
	var at := d["pos"] as Vector3
	var gat := global_transform * at
	Audio.play_at(SOUNDS[type], gat, 2.0, 1.0)
	_flash_mat(d["mat"] as StandardMaterial3D, 4.5, _rest_energy(d["mat"]), 0.8)
	_flash_mat(d["gill"] as StandardMaterial3D, 5.0, 1.4, 0.8)
	var light := d["light"] as OmniLight3D
	light.light_energy = 3.5
	create_tween().tween_property(light, "light_energy", 0.25, 0.9)
	var base := cap.scale
	var tw := create_tween()
	tw.tween_property(cap, "scale", Vector3(base.x * 1.1, base.y * 0.75, base.z * 1.1), 0.05)
	tw.tween_property(cap, "scale", base, 0.45).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	match type:
		THRUM:
			# ripples running out across the island and the water
			for q in 3:
				get_tree().create_timer(q * 0.22, false).timeout.connect(func() -> void:
					FX.shock_ring(get_parent(), global_transform * Vector3(at.x, maxf(_top, water_y) + 0.06, at.z), COLS[THRUM], 9.0 + q * 5.0, 1.1, Vector3.UP, 2.0))
			FX.shock_ring(get_parent(), global_transform * Vector3(0, water_y + 0.05, 0), COLS[THRUM], 30.0, 1.6, Vector3.UP, 1.2)
		TINKLE:
			FX.sparkle_burst(get_parent(), gat + Vector3(0, 0.3, 0), COLS[TINKLE], 34, 2.4, 0.16)
			FX.burst(get_parent(), gat + Vector3(0, 0.6, 0), COLS[TINKLE].lightened(0.3), 14, 1.2, 0.1)
		EMBER:
			for s in _ember_roots.size():
				for m in _ember_roots[s]:
					var mm := m as StandardMaterial3D
					get_tree().create_timer(0.08 + s * 0.12, false).timeout.connect(func() -> void:
						_flash_mat(mm, 4.0, 0.15, 0.45))
			FX.sparkle_burst(get_parent(), gat, COLS[EMBER], 12, 3.5, 0.12)
		DEEP:
			for w in _wobblers:
				var n := w[0] as Node3D
				if is_instance_valid(n) and (n.global_position - gat).length() < 14.0:
					w[2] = 1.0
			for other in _drums:
				if int(other["type"]) != DEEP:
					var oc := other["cap"] as Node3D
					var ob := oc.scale
					var tw2 := create_tween()
					tw2.tween_property(oc, "scale", ob * Vector3(1.06, 0.92, 1.06), 0.08)
					tw2.tween_property(oc, "scale", ob, 0.7).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
			FX.sound_wave(get_parent(), gat, COLS[DEEP], 6.0, 0.7, 24, 1.5)
	if done:
		return
	_discover(type)
	_rhythm(type)


func drum_name(type: int) -> String:
	return NAMES[type]


func _rest_energy(m: Material) -> float:
	for g in _glows:
		if g[0] == m:
			return float(g[1])
	return 0.6


func _discover(type: int) -> void:
	if _found[type]:
		return
	_found[type] = true
	var gm := _glyph_mats[type] as StandardMaterial3D
	gm.albedo_color = (COLS[type] as Color).darkened(0.5)
	_flash_mat(gm, 5.0, 2.2, 1.2)
	FX.sparkle_burst(get_parent(), global_transform * _at(0.0, 9.0, 1.8), COLS[type], 18, 2.0, 0.14)
	var n := 0
	for f in _found:
		if f:
			n += 1
	if n == 1:
		_say("A symbol kindles on the old tablet: the %s's mark." % NAMES[type], 4.0)
	elif n == 4 and not _told_all:
		_told_all = true
		_say("All four symbols glow on the tablet. The rhythm is carved beneath them:\nsix beats. The stones I, II and III play it, if you need to hear it.", 5.5)


func _rhythm(type: int) -> void:
	if type == SEQ[step]:
		step += 1
		_since = 0.0
		var pm := _pip_mats[step - 1]
		pm.albedo_color = (COLS[type] as Color).lightened(0.2)
		_flash_mat(pm, 7.0, PAT_LIT, 0.5)
		_crown_rings.emission_energy_multiplier = 0.6 + step * 0.45
		_crown_light.light_energy = 0.6 + step * 0.35
		if step >= SEQ.size():
			_finale()
		return
	if step == 0:
		return   # just trying the drums
	mistakes += 1
	Audio.play_at("grove_sour", global_transform * Vector3(0, _top + 1.0, 0), 0.0, 1.0)
	for pm2 in _pip_mats:
		pm2.emission = Color(1.0, 0.25, 0.2)
	get_tree().create_timer(0.35, false).timeout.connect(func() -> void:
		for k in _pip_mats.size():
			_pip_mats[k].emission = COLS[SEQ[k]])
	if mistakes >= MAX_MISTAKES:
		_forget("Three wrong strikes: the grove loses the rhythm. Begin again.")
	else:
		var left := MAX_MISTAKES - mistakes
		_say("A sour beat. %d more and the grove forgets." % left, 2.5)
		# a mistake doesn't lose your place, but it does cost a beat of time
		_since = maxf(_since, WINDOW * 0.35)


func _forget(text: String) -> void:
	step = 0
	mistakes = 0
	_since = 0.0
	for k in _pip_mats.size():
		_pip_mats[k].emission = COLS[SEQ[k]]
		_pip_mats[k].albedo_color = (COLS[SEQ[k]] as Color).darkened(0.55)
		_pip_mats[k].emission_energy_multiplier = PAT_DIM
	_crown_rings.emission_energy_multiplier = 0.6
	_crown_light.light_energy = 0.6
	_beat_ring.emission_energy_multiplier = 0.0
	Audio.play("echo_fail", -6.0, 0.7)
	_say(text, 3.5)


func _strike_crown() -> void:
	var p := global_transform * Vector3(0, _top + 2.5, 0)
	if done:
		Audio.play_at("crown", p, -2.0, 1.0)
		FX.sparkle_burst(get_parent(), p, GOLD, 20, 2.5, 0.16)
		return
	Audio.play_at("deepbell", p, -6.0, 0.5)
	_say("The great Crowncap stays shut. It only wakes for the whole rhythm.", 3.0)


func _say(text: String, time: float) -> void:
	GameState.show_message(text, time)


# ---------------------------------------------------------------- the grove wakes

func _finale() -> void:
	done = true
	_beat_ring.emission_energy_multiplier = 0.0
	var here := global_transform * Vector3(0, _top + 1.0, 0)
	Audio.play_at("crown", here, 4.0, 1.0)
	Audio.play_at("thrum", here, 2.0, 0.6)
	_say("The rhythm rolls through the grove...", 3.0)
	# 1. every mushroom lights at once
	for g in _glows:
		var m := g[0] as StandardMaterial3D
		var rest := float(g[1])
		m.emission_energy_multiplier = rest * 5.0 + 1.5
		create_tween().tween_property(m, "emission_energy_multiplier", rest * 2.2 + 0.4, 2.5)
	for d in _drums:
		(d["light"] as OmniLight3D).light_energy = 2.5
	# 2. light spreads out along the roots under the water
	for k in _water_roots.size():
		var m2 := _water_roots[k] as StandardMaterial3D
		get_tree().create_timer(0.4 + k * 0.35, false).timeout.connect(func() -> void:
			create_tween().tween_property(m2, "emission_energy_multiplier", 2.6, 0.6))
	# 3. the ground hums
	for q in 5:
		get_tree().create_timer(0.6 + q * 0.65, false).timeout.connect(func() -> void:
			Audio.play_at("drum_lo", here, 0.0, 0.7)
			FX.shock_ring(get_parent(), global_transform * Vector3(0, maxf(_top, water_y) + 0.08, 0), Color(0.5, 1.0, 0.9), 26.0, 1.4, Vector3.UP, 1.4))
	# 4. the Crowncap opens like a crown
	get_tree().create_timer(2.0, false).timeout.connect(func() -> void:
		Audio.play_at("stone_grind", here + Vector3(0, CROWN_H, 0), 0.0, 0.7)
		_open_crown(3.2)
		create_tween().tween_property(_crown_rings, "emission_energy_multiplier", 4.0, 2.5)
		create_tween().tween_property(_crown_light, "light_energy", 4.0, 2.5))
	# 5. and a lost note rises out of it, then drifts down to you
	get_tree().create_timer(5.0, false).timeout.connect(_release_note)


func _open_crown(time: float) -> void:
	for p in _petals:
		var node := p[0] as Node3D
		var axis := p[1] as Vector3
		var tw := create_tween()
		tw.tween_method(func(t: float) -> void:
			node.basis = Basis(axis, -1.2 * t)
			, 0.0, 1.0, time).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _release_note() -> void:
	if note_node == null or not is_instance_valid(note_node):
		solved.emit()
		return
	var rise_from := global_transform * Vector3(0, _top + CROWN_H - 0.5, 0)
	var rise_to := global_transform * Vector3(0, _top + CROWN_H + 3.0, 0)
	var land := global_transform * Vector3(0, _top + 1.4, 3.0)
	note_node.global_position = rise_from
	note_node.call("reveal")
	FX.sparkle_burst(get_parent(), rise_to, GOLD, 40, 4.0, 0.2)
	var tw := create_tween()
	tw.tween_property(note_node, "global_position", rise_to, 1.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_interval(0.6)
	tw.tween_property(note_node, "global_position", land, 3.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_say("The Crowncap opens, and a lost note rises from its heart!", 5.0)
	solved.emit()


## Already won (on a later visit): everything awake and open.
func _settle() -> void:
	done = true
	for g in _glows:
		(g[0] as StandardMaterial3D).emission_energy_multiplier = float(g[1]) * 2.2 + 0.4
	for m in _water_roots:
		(m as StandardMaterial3D).emission_energy_multiplier = 2.6
	for k in _found.size():
		_found[k] = true
		var gm := _glyph_mats[k] as StandardMaterial3D
		gm.albedo_color = (COLS[k] as Color).darkened(0.5)
		gm.emission_energy_multiplier = 2.2
	for k in _pip_mats.size():
		_pip_mats[k].albedo_color = (COLS[SEQ[k]] as Color).lightened(0.2)
		_pip_mats[k].emission_energy_multiplier = PAT_LIT
	for p in _petals:
		(p[0] as Node3D).basis = Basis(p[1] as Vector3, -1.2)
	_crown_rings.emission_energy_multiplier = 4.0
	_crown_light.light_energy = 4.0


func _process(delta: float) -> void:
	_t += delta
	_hint_cd = maxf(_hint_cd - delta, 0.0)
	# the beat: strikes must keep coming
	if not done and step > 0:
		_since += delta
		var left := 1.0 - _since / WINDOW
		_beat_ring.emission_energy_multiplier = maxf(left, 0.0) * 3.0 * (0.75 + 0.25 * sin(_t * 12.0))
		var next := _pip_mats[mini(step, _pip_mats.size() - 1)]
		if step < _pip_mats.size():
			next.emission_energy_multiplier = 1.3 + sin(_t * 10.0) * 0.85
		if _since > WINDOW:
			_forget("The beat slips away: the grove forgets the rhythm. Begin again.")
	# Deepbell shakes
	for w in _wobblers:
		var wob := float(w[2])
		if wob > 0.0:
			wob = maxf(wob - delta * 1.4, 0.0)
			w[2] = wob
			var n := w[0] as Node3D
			if is_instance_valid(n):
				var b := w[1] as Vector3
				var s := sin(_t * 38.0) * 0.06 * wob
				n.scale = Vector3(b.x * (1.0 + s), b.y * (1.0 - s), b.z * (1.0 + s))
	# the rhythm stones play when you come near
	if _player != null and is_instance_valid(_player):
		var lp := to_local(_player.global_position)
		for gi in _stones.size():
			var s2: Dictionary = _stones[gi]
			var sp := s2["pos"] as Vector3
			if Vector2(lp.x - sp.x, lp.z - sp.z).length() < 7.5 and not bool(s2["busy"]) and _t >= float(s2["next"]):
				play_stone(gi)
		if not _greeted and Vector2(lp.x, lp.z).length() < 26.0:
			_greeted = true
			if not done:
				_say("The Hollowcap Grove: mushrooms the size of trees, humming in the dusk.\nAn old tablet stands before a ring of mushroom drums.", 5.0)


# ---------------------------------------------------------------- debug

func debug_solve() -> void:
	if not done:
		step = SEQ.size()
		_finale()


func debug_check() -> String:
	var seq := ""
	for t in SEQ:
		seq += NAMES[t] + " "
	return "grove: rhythm %s(window %.1fs, %d mistakes allowed)" % [seq, WINDOW, MAX_MISTAKES - 1]


## Self-test: one wrong strike, then the full rhythm in time; prints each step.
func debug_rhythm_test() -> void:
	strike(THRUM)
	await get_tree().create_timer(0.6).timeout
	strike(EMBER)
	print("SELFTEST grove after wrong strike: step ", step, " mistakes ", mistakes)
	_forget("")
	for t in SEQ:
		await get_tree().create_timer(0.7).timeout
		strike(t)
		print("SELFTEST grove strike ", NAMES[t], " -> step ", step)
	print("SELFTEST grove done ", done)


## Strikes a drum by kind (debug / self-test).
func debug_strike(type: int) -> void:
	strike(type)


## What notes aim at (and the violin bows): a drum, or the Crowncap.
class DrumTarget extends Area3D:
	var grove: Node
	var kind := 0
	var radius := 1.0
	var _bowed := 0.0
	var _fired := false

	func _ready() -> void:
		add_to_group("note_target")
		add_to_group("violin_target")
		add_to_group("interactable")
		collision_layer = 8
		collision_mask = 0
		monitoring = false
		var cs := CollisionShape3D.new()
		var sp := SphereShape3D.new()
		sp.radius = radius
		cs.shape = sp
		add_child(cs)

	func get_target_point() -> Vector3:
		return global_position

	func on_note_hit(_n: int, _pos: Vector3) -> void:
		grove.call("strike", kind)

	func on_violin(_n: int, delta: float, _pos: Vector3) -> void:
		if _fired:
			return
		_bowed += delta
		if _bowed >= 0.25:
			_fired = true
			grove.call("strike", kind)

	func on_violin_end() -> void:
		_bowed = 0.0
		_fired = false

	# touched directly
	func get_interact_point() -> Vector3:
		return global_position

	func get_prompt() -> String:
		if kind == 4:
			return "Touch the Crowncap"
		return "Strike the %s" % str(grove.call("drum_name", kind))

	func interact() -> void:
		grove.call("strike", kind)


## A rhythm stone: sing to it and it plays its part again.
class StoneTarget extends Area3D:
	var grove: Node
	var index := 0

	func _ready() -> void:
		add_to_group("note_target")
		collision_layer = 8
		collision_mask = 0
		monitoring = false
		var cs := CollisionShape3D.new()
		var sp := SphereShape3D.new()
		sp.radius = 1.4
		cs.shape = sp
		add_child(cs)

	func get_target_point() -> Vector3:
		return global_position

	func on_note_hit(_n: int, _pos: Vector3) -> void:
		grove.call("play_stone", index)
