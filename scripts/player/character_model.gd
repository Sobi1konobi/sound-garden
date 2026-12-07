extends Node3D
## The Traveler: a stylized character assembled from smooth procedural
## shapes, with a procedural walk, jump, idle and flute-playing animation.
## Faces -Z. Rebuild with apply_appearance() whenever the player customizes it.

const ML := preload("res://scripts/world/mesh_lib.gd")
const TideTrumpet := preload("res://scripts/gameplay/ocean/tide_trumpet.gd")
const FL := preload("res://scripts/world/flora.gd")
const CK := preload("res://scripts/gameplay/creature_kit.gd")
const HEAD_C := Vector3(0, 0.085, 0.006)

var _rig: Node3D
var _hips: Node3D
var _spine: Node3D
var _head: Node3D
var _hip_l: Node3D
var _hip_r: Node3D
var _knee_l: Node3D
var _knee_r: Node3D
var _ankle_l: Node3D
var _ankle_r: Node3D
var _skel: Skeleton3D
var _bone_nodes: Array[Node3D] = []
var _skin_specs: Array = []
var _hips_drop := 0.0
const ANKLE := Vector3(0, -0.41, 0)
var _sh_l: Node3D
var _sh_r: Node3D
var _el_l: Node3D
var _el_r: Node3D
var _flute: Node3D
var _harp: Node3D
var _has_harp := false
var _violin: Node3D
var _vbow: Node3D
var _has_violin := false
var _trumpet: Node3D
var _has_trumpet := false
## The Tide Trumpet: slung across the back, and raised to the lips to play.
var TRUMPET_STOWED := Transform3D(Basis.from_euler(Vector3(-1.2, 0.0, 0.45)), Vector3(0.12, 0.02, 0.17))
var TRUMPET_PLAYING := Transform3D(Basis.from_euler(Vector3(0.1, 0.0, 0.0)), Vector3(0.0, 0.42, -0.17))
var _instrument := "flute"
var _scarf_tail: Node3D
var _cape: Node3D
var _hair_trail: Node3D
var _eyes: Array[Node3D] = []
var _explorer := true
var _hat: Node3D
var _hat_tip: Node3D
var _pack: Node3D
var _tail: Node3D
var _tail_tip: Node3D
var _rig_scale := Vector3.ONE
var _hip_base := 0.86   # standing hip height (explorer legs are a touch shorter)
const EXPLORER_LEG := 0.88
const HB := preload("res://scripts/player/human_body.gd")
const AD := preload("res://scripts/player/adventurer_data.gd")
## The adventurer's part meshes, decoded once (see prewarm_adventurer).
static var _ad_meshes: Dictionary = {}
var _fore_len := 0.262 + 0.06   # elbow to the grip of the hand
var _thigh_len := 0.42
var _shin_len := 0.41
var _body := 0
var _pack_base := Vector3.ZERO
# animation state
var _was_floor := true
var _air_time := 0.0
var _last_vy := 0.0
var _land := 0.0
var _land_amt := 0.0
var _flip_t := 0.0
var _dash := 0.0          # 0..1: blend into the streamlined dash pose
var _dash_on := false
const FLIP_TIME := 0.62
var _idle_t := 0.0
var _fidget := -1
var _fidget_t := 0.0
var _fidget_next := 6.0
var _look := Vector2.ZERO
var _look_target := Vector2.ZERO
var _look_timer := 2.0
var _prev_hips_y := 0.0
var _hat_x := 0.0
var _hat_v := 0.0
var _tip := Vector2.ZERO
var _tip_v := Vector2.ZERO
var _tail_a := Vector2.ZERO
var _tail_v := Vector2.ZERO
var _pack_y := 0.0
var _pack_vy := 0.0
var _hip_vel := 0.0

var _phase := 0.0
var _blink_t := 2.5
var _blink := 0.0
var _t := 0.0
var _play := 0.0
var _air := 0.0
var _lean := 0.0
var _head_size := 1.0
var _masc := false
var stride_event := false   # true for one frame each footfall (for footstep sounds)

var FLUTE_STOWED := Transform3D(Basis.from_euler(Vector3(0.0, 0.0, 0.95)), Vector3(0.0, 0.26, 0.19))
var FLUTE_PLAYING := Transform3D(Basis.from_euler(Vector3(0.0, 0.18, 0.0)), Vector3(0.2, 0.62, -0.19))
var HARP_STOWED := Transform3D(Basis.from_euler(Vector3(0.25, 0.0, 0.5)), Vector3(0.05, 0.12, 0.27))
var HARP_PLAYING := Transform3D(Basis.from_euler(Vector3(0.1, 0.55, 0.12)), Vector3(-0.05, 0.12, -0.3))
var VIOLIN_STOWED := Transform3D(Basis.from_euler(Vector3(PI * 0.5, 0.0, 0.22)), Vector3(-0.2, 0.08, 0.3))
var VBOW_STOWED := Transform3D(Basis.from_euler(Vector3(0.0, 0.0, PI * 0.5 + 0.22)), Vector3(-0.27, -0.12, 0.33))
# under the chin on the left shoulder, scroll out to the front-left, strings up
var VIOLIN_PLAYING := Transform3D(Basis.from_euler(Vector3(0.18, 0.62, -0.55)), Vector3(-0.1, 0.5, -0.12))


func _ready() -> void:
	if _rig == null:
		apply_appearance(GameState.character)


# ================================================================ materials

func _mat(c: Color, rough: float = 0.85, rim: float = 0.0, double_sided: bool = false, metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	if rim > 0.0:
		m.rim_enabled = true
		m.rim = rim
		m.rim_tint = 0.6
	if double_sided:
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


func _skin_mat(c: Color) -> StandardMaterial3D:
	var m := _mat(c, 0.55, 0.35)
	m.subsurf_scatter_enabled = true
	m.subsurf_scatter_strength = 0.25
	return m


func _skin(c: Color, shade: float = 1.0) -> ShaderMaterial:
	return ML.shader_mat("res://shaders/character/skin.gdshader", {"skin_color": c, "shade": shade})


func _cloth(c: Color, weave: float = 230.0, twill: float = 0.0, sheen: float = 0.35, translucency: float = 0.2) -> ShaderMaterial:
	return ML.shader_mat("res://shaders/character/cloth.gdshader", {"cloth_color": c, "weave_scale": weave, "twill": twill, "sheen": sheen, "translucency": translucency})


func _leather(c: Color, wear: float = 0.5, gloss: float = 0.5) -> ShaderMaterial:
	return ML.shader_mat("res://shaders/character/leather.gdshader", {"leather_color": c, "wear": wear, "gloss": gloss})


func _hair(c: Color, flow_mode: int) -> ShaderMaterial:
	return ML.shader_mat("res://shaders/character/hair.gdshader", {"hair_color": c, "flow_mode": float(flow_mode)})


func _pick(list: Array, c: Dictionary, key: String, fallback: int) -> Color:
	var i := clampi(int(c.get(key, fallback)), 0, list.size() - 1)
	return list[i]


# ================================================================ build

func apply_appearance(c: Dictionary) -> void:
	if _rig != null:
		_rig.queue_free()
	_rig = null
	_cape = null
	_hair_trail = null
	_scarf_tail = null
	_hat = null
	_hat_tip = null
	_pack = null
	_tail = null
	_tail_tip = null
	_flip_t = 0.0
	_eyes.clear()
	_skin_specs.clear()
	_bone_nodes.clear()
	_skel = null
	_ankle_l = null
	_ankle_r = null
	_sk = null
	_sk_nodes.clear()
	_scarf_node = null
	_skirt_node = null

	var skin := _pick(GameState.SKIN_TONES, c, "skin", 1)
	var hair := _pick(GameState.HAIR_COLORS, c, "hair_color", 0)
	var eye := _pick(GameState.EYE_COLORS, c, "eye_color", 2)
	var scarf := _pick(GameState.CLOTH_COLORS, c, "scarf_color", 0)
	var tunic := _pick(GameState.CLOTH_COLORS, c, "tunic_color", 6)
	var pants := _pick(GameState.LEATHER_COLORS, c, "pants_color", 3)
	var boots := _pick(GameState.LEATHER_COLORS, c, "boots_color", 0)
	var mark_col := _pick(GameState.MARKING_COLORS, c, "marking_color", 0)
	var hat_col := _pick(GameState.CLOTH_COLORS, c, "hat_color", 8)
	_explorer = int(c.get("outfit", 0)) == 0
	var style := int(c.get("hair_style", 0))
	var height := float(c.get("height", 1.0))
	var build := float(c.get("build", 0.5))
	_head_size = float(c.get("head_size", 1.0))
	_masc = int(c.get("body_type", 0)) == 1
	if _masc:
		height *= 1.04
	var bw := lerpf(0.88, 1.18, build)

	var m := {
		"skin": _skin(skin),
		"skin_shade": _skin(skin, 0.9),
		"hair": _hair(hair, 0),
		"hair_cap": _hair(hair, 1),
		"hair_dark": _hair(hair.darkened(0.25), 1),
		"scarf": _cloth(scarf, 190.0, 0.0, 0.45, 0.3),
		"scarf_dark": _cloth(scarf.darkened(0.25), 190.0, 0.0, 0.3, 0.3),
		"tunic": _cloth(tunic * Color(0.92, 0.92, 0.92), 260.0, 0.0, 0.3),
		"tunic_shade": _cloth(tunic.darkened(0.12), 260.0, 0.0, 0.3),
		"trim": _cloth(scarf.lerp(Color(0.95, 0.78, 0.4), 0.45), 340.0, 1.0, 0.55),
		"pants": _cloth(pants, 300.0, 1.0, 0.2, 0.0),
		"leather": _leather(boots, 0.55, 0.5),
		"leather_dark": _leather(boots.darkened(0.35), 0.3, 0.4),
		"wrap": _cloth(Color(0.74, 0.66, 0.52), 150.0, 0.0, 0.2, 0.0),
		"lace": _cloth(Color(0.62, 0.52, 0.38), 400.0, 1.0, 0.1, 0.0),
		"gold": _mat(Color(0.95, 0.76, 0.38), 0.3, 0.0, false, 0.9),
		"mark": _mat(mark_col, 0.5),
		"hat": _cloth(hat_col, 70.0, 0.0, 0.55, 0.15),
		"hat_dark": _cloth(hat_col.darkened(0.22), 70.0, 0.0, 0.4, 0.1),
		"band": _leather(Color(0.46, 0.27, 0.17), 0.4, 0.4),
		"socks": _cloth(scarf.lerp(Color(0.45, 0.68, 0.2), 0.35), 120.0, 0.0, 0.4, 0.0),
		"pack": _leather(boots.lerp(Color(0.6, 0.42, 0.26), 0.55), 0.75, 0.35),
		"pack_dark": _leather(boots.lerp(Color(0.42, 0.28, 0.17), 0.5), 0.5, 0.35),
		"bedroll": _cloth(Color(0.86, 0.78, 0.6), 110.0, 0.0, 0.3, 0.0),
		"bedroll_dark": _cloth(Color(0.66, 0.55, 0.38), 110.0, 0.0, 0.3, 0.0),
		"pants_shade": _cloth(pants.darkened(0.15), 300.0, 1.0, 0.2, 0.0),
		"fur": _hair(Color(0.86, 0.47, 0.2).lerp(hair, 0.25), 0),
		"fur_tip": _hair(Color(0.97, 0.93, 0.86), 0),
		"brass": _mat(Color(0.86, 0.66, 0.34), 0.35, 0.0, false, 0.85),
	}
	(m["mark"] as StandardMaterial3D).emission_enabled = true
	(m["mark"] as StandardMaterial3D).emission = mark_col
	(m["mark"] as StandardMaterial3D).emission_energy_multiplier = 0.35

	if not _build_seeker(float(c.get("height", 1.0))):
		_build_adventurer(float(c.get("height", 1.0)))
	# instruments ride on the traveler's back (positions are from the spine)
	FLUTE_STOWED = Transform3D(Basis.from_euler(Vector3(0.0, 0.0, 0.95)), Vector3(0.0, 0.17, 0.125))
	HARP_STOWED = Transform3D(Basis.from_euler(Vector3(0.12, PI, 0.0)), Vector3(0.02, -0.12, 0.16))
	VIOLIN_STOWED = Transform3D(Basis.from_euler(Vector3(PI * 0.5, 0.0, 0.2)), Vector3(-0.1, 0.06, 0.14))
	VBOW_STOWED = Transform3D(Basis.from_euler(Vector3(0.0, 0.0, PI * 0.5 + 0.2)), Vector3(-0.15, -0.08, 0.15))
	FLUTE_PLAYING = Transform3D(Basis.from_euler(Vector3(0.0, 0.42, 0.04)), Vector3(0.185, 0.425, -0.243))
	HARP_PLAYING = Transform3D(Basis.from_euler(Vector3(0.1, 0.55, 0.12)), Vector3(-0.05, -0.1, -0.26))
	VIOLIN_PLAYING = Transform3D(Basis.from_euler(Vector3(0.18, 0.62, -0.55)), Vector3(-0.1, 0.27, -0.12))
	_build_flute(m)
	_build_harp(m)
	_build_violin(m)
	_trumpet = TideTrumpet.build(null)
	_spine.add_child(_trumpet)
	_trumpet.transform = TRUMPET_STOWED
	_trumpet.visible = false
	_apply_instruments()


func _part(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3, scl: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.scale = scl
	parent.add_child(mi)
	return mi


func _limb(parent: Node3D, a: Vector3, b: Vector3, r0: float, r1: float, sag: float, mat: Material, segs: int = 6) -> MeshInstance3D:
	return _part(parent, ML.limb(a, b, r0, r1, sag, segs, 6), mat, Vector3.ZERO)


## A curve from a to b bowing outward (away from `center`) by `bulge`.
func _bow(a: Vector3, b: Vector3, bulge: float, center: Vector3 = HEAD_C, steps: int = 6) -> Array[Vector3]:
	var mid := (a + b) * 0.5
	var out := mid - center
	out = out.normalized() if out.length() > 0.001 else Vector3.UP
	var ctrl := mid + out * bulge
	var pts: Array[Vector3] = []
	for i in steps + 1:
		var t := float(i) / steps
		pts.append(a.lerp(ctrl, t).lerp(ctrl.lerp(b, t), t))
	return pts


## A strand clump: a tapering, flattened tube along `pts` with its flat side
## facing away from `center`. UV.y runs root (0) to tip (1) for the hair shader.
func _clump(parent: Node3D, pts: Array[Vector3], w0: float, w1: float, thick: float, mat: Material, center: Vector3 = HEAD_C, segs: int = 8) -> MeshInstance3D:
	var b := FL.Buf.new()
	var n := pts.size()
	var base_i := 0
	for j in n:
		var d: Vector3 = (pts[mini(j + 1, n - 1)] - pts[maxi(j - 1, 0)]).normalized()
		var out := pts[j] - center
		out = out - d * out.dot(d)
		out = out.normalized() if out.length() > 0.0001 else FL.TreeGen.perp(d)
		var side := d.cross(out).normalized()
		var t := float(j) / (n - 1)
		var w := lerpf(w0, w1, pow(t, 1.4))
		var th := thick * lerpf(1.0, 0.45, t)
		for i in segs + 1:
			var a := float(i) / segs * TAU
			var nrm := (side * cos(a) / maxf(w, 0.0005) + out * sin(a) / maxf(th, 0.0005)).normalized()
			b.add(pts[j] + side * cos(a) * w + out * sin(a) * th, nrm, Vector2(float(i) / segs, t), Color(1, 1, 1))
	for j in n - 1:
		for i in segs:
			var r0 := base_i + j * (segs + 1) + i
			var r1 := r0 + segs + 1
			b.tri(r0 + 1, r1 + 1, r1)
			b.tri(r0 + 1, r1, r0)
	return _part(parent, b.to_mesh(), mat, Vector3.ZERO)


# ---------------------------------------------------------------- torso

func _build_torso(m: Dictionary, bw: float, with_strap: bool = true) -> void:
	# fitted tunic body: waist, chest and shoulders
	if _masc:
		# broader chest and shoulders, straighter waist
		_part(_spine, ML.lathe([
			Vector2(0.155, -0.02), Vector2(0.158, 0.08), Vector2(0.18, 0.2), Vector2(0.2, 0.32),
			Vector2(0.205, 0.4), Vector2(0.16, 0.47), Vector2(0.078, 0.53)], 40, 0.78), m["tunic"], Vector3.ZERO, Vector3(bw, 1, 1))
		# a straighter, shorter tunic hem
		_part(_spine, ML.lathe([
			Vector2(0.225, -0.27), Vector2(0.205, -0.18), Vector2(0.18, -0.08), Vector2(0.162, 0.0), Vector2(0.158, 0.04)], 40, 0.82), m["tunic"], Vector3.ZERO, Vector3(bw, 1, 1))
		_part(_spine, ML.torus(0.212, 0.238), m["trim"], Vector3(0, -0.265, 0), Vector3(bw, 0.55, 0.82))
	else:
		# fitted waist and a softer chest
		_part(_spine, ML.lathe([
			Vector2(0.15, -0.02), Vector2(0.138, 0.08), Vector2(0.16, 0.2), Vector2(0.176, 0.3),
			Vector2(0.165, 0.4), Vector2(0.125, 0.47), Vector2(0.068, 0.52)], 40, 0.8), m["tunic"], Vector3.ZERO, Vector3(bw, 1, 1))
		# flared skirt of the tunic, with a trimmed hem
		_part(_spine, ML.lathe([
			Vector2(0.27, -0.34), Vector2(0.235, -0.24), Vector2(0.19, -0.12), Vector2(0.16, -0.02), Vector2(0.152, 0.04)], 40, 0.82), m["tunic"], Vector3.ZERO, Vector3(bw, 1, 1))
		_part(_spine, ML.torus(0.258, 0.285), m["trim"], Vector3(0, -0.335, 0), Vector3(bw, 0.55, 0.82))
	# a front placket with rimmed buttons, and a stand collar
	var placket := _part(_spine, ML.box(Vector3(0.035, 0.42, 0.012)), m["trim"], Vector3(0, 0.2, -0.14))
	placket.rotation.x = 0.06
	for i in 4:
		var by := 0.08 + i * 0.09
		_part(_spine, ML.sphere(0.0095, 12, 8), m["gold"], Vector3(0, by, -0.149), Vector3(1, 1, 0.7))
		var rim := _part(_spine, ML.torus(0.008, 0.012), m["gold"], Vector3(0, by, -0.147))
		rim.rotation.x = PI * 0.5
	_part(_spine, ML.lathe([Vector2(0.085, 0.47), Vector2(0.078, 0.5), Vector2(0.072, 0.54), Vector2(0.074, 0.555)], 32, 0.9), m["tunic_shade"], Vector3.ZERO, Vector3(bw if _masc else 1.0, 1, 1))
	_part(_spine, ML.torus(0.07, 0.08), m["trim"], Vector3(0, 0.553, 0), Vector3(1.0, 0.6, 0.9))
	# belt with rivets, a framed buckle and a hanging tip
	_part(_spine, ML.torus(0.145, 0.182), m["leather"], Vector3(0, 0.04, 0), Vector3(bw * 1.02, 0.9, 0.8))
	for k in 12:
		var ang := float(k) / 12.0 * TAU + 0.26
		_part(_spine, ML.sphere(0.006, 8, 6), m["gold"], Vector3(cos(ang) * 0.183 * bw * 1.02, 0.04, sin(ang) * 0.183 * 0.8))
	var buckle := Node3D.new()
	buckle.position = Vector3(0, 0.04, -0.152)
	_spine.add_child(buckle)
	for f in [[Vector3(0.064, 0.009, 0.01), Vector3(0, 0.026, 0)], [Vector3(0.064, 0.009, 0.01), Vector3(0, -0.026, 0)], [Vector3(0.009, 0.06, 0.01), Vector3(0.028, 0, 0)], [Vector3(0.009, 0.06, 0.01), Vector3(-0.028, 0, 0)]]:
		_part(buckle, ML.box(f[0]), m["gold"], f[1])
	_part(buckle, ML.box(Vector3(0.05, 0.006, 0.006)), m["gold"], Vector3(0.0, 0.0, -0.006))
	var tip := _part(_spine, ML.box(Vector3(0.03, 0.09, 0.008)), m["leather"], Vector3(0.045, -0.005, -0.148))
	tip.rotation.z = 0.15
	# two small pouches on the belt
	for k in 2:
		var px := -0.11 - k * 0.07
		var pouch := Node3D.new()
		pouch.position = Vector3(px * bw, 0.0, -0.11 + k * 0.05)
		pouch.rotation.y = 0.5 + k * 0.4
		_spine.add_child(pouch)
		_part(pouch, ML.sphere(0.04, 16, 10), m["leather"], Vector3(0, -0.02, 0), Vector3(1.0, 1.15, 0.6))
		_part(pouch, ML.torus(0.012, 0.02), m["lace"], Vector3(0, 0.02, 0), Vector3(1.2, 0.8, 0.8))
		_limb(pouch, Vector3(0.01, 0.02, -0.01), Vector3(0.02, -0.03, -0.02), 0.003, 0.003, 0.0, m["lace"], 4)
	if with_strap:
		var strap := _part(_spine, ML.box(Vector3(0.035, 0.6, 0.016)), m["leather_dark"], Vector3(0.02, 0.27, -0.128))
		strap.rotation.z = -0.62
		var strap_back := _part(_spine, ML.box(Vector3(0.035, 0.6, 0.016)), m["leather_dark"], Vector3(0.02, 0.27, 0.118))
		strap_back.rotation.z = 0.62
	# satchel: body, stitched flap, strap and a buckle
	var bag := Node3D.new()
	bag.position = Vector3(0.22 * bw, -0.04, 0.05)
	bag.rotation.y = PI * 0.5
	_spine.add_child(bag)
	_part(bag, ML.box(Vector3(0.17, 0.13, 0.06)), m["leather"], Vector3.ZERO)
	var _tmp2 := _part(bag, ML.cylinder(0.03, 0.03, 0.17, 16), m["leather"], Vector3(0, -0.065, 0))
	_tmp2.rotation.z = PI * 0.5
	var flap := _part(bag, ML.box(Vector3(0.175, 0.1, 0.012)), m["leather_dark"], Vector3(0, 0.02, -0.035))
	flap.rotation.x = -0.05
	for k in 11:
		var sx := -0.075 + k * 0.015
		_part(bag, ML.box(Vector3(0.007, 0.0025, 0.003)), m["lace"], Vector3(sx, -0.024, -0.042))
	_part(bag, ML.box(Vector3(0.024, 0.07, 0.004)), m["leather"], Vector3(0, -0.01, -0.043))
	var _tmp3 := _part(bag, ML.torus(0.008, 0.013), m["gold"], Vector3(0, -0.03, -0.046), Vector3(1.0, 1.0, 0.6))
	_tmp3.rotation.x = PI * 0.5
	# neck
	var neck_r := 0.058 if _masc else 0.048
	_part(_spine, ML.cylinder(neck_r, neck_r + 0.007, 0.14, 12), m["skin"], Vector3(0, 0.57, 0))



# ---------------------------------------------------------------- explorer outfit

static func _spow(x: float, p: float) -> float:
	return signf(x) * pow(absf(x), p)


## A rounded box (superellipsoid): e near 1 is a sphere, small e is boxy.
func _round_box(size: Vector3, e: float = 0.35, segs: int = 24, rings: int = 14) -> ArrayMesh:
	var b := FL.Buf.new()
	for j in rings + 1:
		var v := float(j) / rings
		var phi := v * PI - PI * 0.5
		var cp := cos(phi)
		var sp := sin(phi)
		for i in segs + 1:
			var u := float(i) / segs
			var th := u * TAU
			var ct := cos(th)
			var st := sin(th)
			var p := Vector3(_spow(cp, e) * _spow(ct, e), _spow(sp, e), _spow(cp, e) * _spow(st, e))
			var n := Vector3(_spow(cp, 2.0 - e) * _spow(ct, 2.0 - e) / size.x, _spow(sp, 2.0 - e) / size.y, _spow(cp, 2.0 - e) * _spow(st, 2.0 - e) / size.z)
			if n.length() < 0.0001:
				n = Vector3(0, signf(sp), 0)
			b.add(Vector3(p.x * size.x, p.y * size.y, p.z * size.z) * 0.5, n.normalized(), Vector2(u, v), Color(1, 1, 1))
	for j in rings:
		for i in segs:
			var a := j * (segs + 1) + i
			var d := a + segs + 1
			b.tri(a, d + 1, d)
			b.tri(a, a + 1, d + 1)
	return b.to_mesh()


## A round tube through points (radii per point), via the flora generator.
func _tube_mesh(pts: Array[Vector3], radii: Array[float], segs: int = 16) -> ArrayMesh:
	var b := FL.Buf.new()
	var tg := FL.TreeGen.new()
	tg.tube(b, pts, radii, segs)
	return b.to_mesh()


func _build_explorer_torso(m: Dictionary, bw: float) -> void:
	var shirt: Material = m["tunic"]
	var shade: Material = m["tunic_shade"]
	# shirt body: chest and shoulders
	if _masc:
		_part(_spine, ML.lathe([
			Vector2(0.158, -0.02), Vector2(0.16, 0.08), Vector2(0.182, 0.2), Vector2(0.2, 0.32),
			Vector2(0.204, 0.4), Vector2(0.16, 0.47), Vector2(0.078, 0.53)], 40, 0.78), shirt, Vector3.ZERO, Vector3(bw, 1, 1))
	else:
		_part(_spine, ML.lathe([
			Vector2(0.152, -0.02), Vector2(0.142, 0.08), Vector2(0.162, 0.2), Vector2(0.178, 0.3),
			Vector2(0.168, 0.4), Vector2(0.128, 0.47), Vector2(0.068, 0.52)], 40, 0.8), shirt, Vector3.ZERO, Vector3(bw, 1, 1))
	# untucked hem flaring a little over the shorts, with a turned edge
	var hem_r := 0.205 if _masc else 0.198
	_part(_spine, ML.lathe([
		Vector2(hem_r, -0.13), Vector2(hem_r - 0.012, -0.09), Vector2(0.172, -0.03), Vector2(0.158, 0.03)], 40, 0.82), shirt, Vector3.ZERO, Vector3(bw, 1, 1))
	_part(_spine, ML.torus(hem_r - 0.008, hem_r + 0.006), shade, Vector3(0, -0.128, 0), Vector3(bw, 0.5, 0.84))
	# button placket and wooden buttons
	var placket := _part(_spine, ML.box(Vector3(0.032, 0.5, 0.01)), shade, Vector3(0, 0.2, -0.15))
	placket.rotation.x = 0.05
	for i in 4:
		var by := -0.06 + i * 0.12
		_part(_spine, ML.sphere(0.011, 12, 8), _mat(Color(0.5, 0.36, 0.22), 0.5), Vector3(0, by, -0.158), Vector3(1, 1, 0.55))
	# chest pockets with buttoned flaps
	var chest_z := -0.168 if not _masc else -0.192
	for sx: float in [-1.0, 1.0]:
		var pocket := _part(_spine, _round_box(Vector3(0.075, 0.075, 0.02), 0.3, 16, 8), shirt, Vector3(sx * 0.082 * bw, 0.27, chest_z))
		pocket.rotation.x = 0.12
		var flap := _part(_spine, _round_box(Vector3(0.08, 0.03, 0.022), 0.3, 16, 8), shade, Vector3(sx * 0.082 * bw, 0.31, chest_z - 0.006))
		flap.rotation.x = 0.12
		_part(_spine, ML.sphere(0.006, 8, 6), _mat(Color(0.5, 0.36, 0.22), 0.5), Vector3(sx * 0.082 * bw, 0.3, chest_z - 0.02))
	# collar points peeking out under the scarf
	for sx: float in [-1.0, 1.0]:
		var col := _part(_spine, _round_box(Vector3(0.07, 0.008, 0.06), 0.4, 12, 6), shirt, Vector3(sx * 0.055, 0.46, -0.11))
		col.rotation = Vector3(-0.9, sx * 0.4, sx * 0.25)
	# belt with a big brass buckle and a keeper loop
	_part(_spine, ML.torus(0.148, 0.188), m["leather"], Vector3(0, -0.02, 0), Vector3(bw * 1.03, 1.2, 0.82))
	var buckle := Node3D.new()
	buckle.position = Vector3(0, -0.02, -0.158)
	_spine.add_child(buckle)
	for f in [[Vector3(0.085, 0.012, 0.012), Vector3(0, 0.032, 0)], [Vector3(0.085, 0.012, 0.012), Vector3(0, -0.032, 0)], [Vector3(0.012, 0.076, 0.012), Vector3(0.037, 0, 0)], [Vector3(0.012, 0.076, 0.012), Vector3(-0.037, 0, 0)]]:
		_part(buckle, ML.box(f[0]), m["brass"], f[1])
	_part(buckle, ML.box(Vector3(0.008, 0.05, 0.008)), m["brass"], Vector3(0.0, 0.0, -0.006))
	_part(_spine, ML.box(Vector3(0.022, 0.05, 0.012)), m["leather_dark"], Vector3(0.07 * bw, -0.02, -0.158))
	# crossbody pouch: strap from the right shoulder to the left hip
	var strap_pts: Array[Vector3] = [
		Vector3(0.13 * bw, 0.5, -0.06), Vector3(0.1 * bw, 0.42, -0.165), Vector3(0.02, 0.3, chest_z - 0.016),
		Vector3(-0.07 * bw, 0.17, chest_z - 0.01), Vector3(-0.15 * bw, 0.05, -0.15), Vector3(-0.19 * bw, -0.03, -0.1),
	]
	_clump(_spine, strap_pts, 0.024, 0.022, 0.006, m["leather_dark"], Vector3(0, 0.25, 0), 6)
	var back_pts: Array[Vector3] = [Vector3(0.13 * bw, 0.5, -0.06), Vector3(0.12 * bw, 0.5, 0.06), Vector3(0.02, 0.38, 0.17)]
	_clump(_spine, back_pts, 0.024, 0.022, 0.006, m["leather_dark"], Vector3(0, 0.3, 0), 6)
	var pouch := Node3D.new()
	pouch.position = Vector3(-0.2 * bw, -0.08, -0.08)
	pouch.rotation.y = 0.75
	_spine.add_child(pouch)
	_part(pouch, _round_box(Vector3(0.12, 0.12, 0.065), 0.4), m["pack"], Vector3.ZERO)
	var pflap := _part(pouch, _round_box(Vector3(0.125, 0.065, 0.07), 0.35), m["pack_dark"], Vector3(0, 0.035, -0.004))
	pflap.rotation.x = 0.06
	_part(pouch, ML.sphere(0.009, 10, 8), m["brass"], Vector3(0, 0.005, -0.036))
	# neck
	var neck_r := 0.058 if _masc else 0.048
	_part(_spine, ML.cylinder(neck_r, neck_r + 0.007, 0.14, 12), m["skin"], Vector3(0, 0.57, 0))


## A big leather rucksack: pockets, buckled flaps, a lid and a bedroll on top.
func _build_backpack(m: Dictionary, bw: float) -> void:
	var back_z := (0.205 if _masc else 0.178)
	_pack = Node3D.new()
	_pack.position = Vector3(0, 0.25, back_z + 0.1)
	_spine.add_child(_pack)
	_pack_base = _pack.position
	var leather: Material = m["pack"]
	var dark: Material = m["pack_dark"]
	var w := 0.35 * bw
	_part(_pack, _round_box(Vector3(w, 0.37, 0.2), 0.32, 28, 16), leather, Vector3.ZERO)
	# seams around the sides
	_part(_pack, _round_box(Vector3(w + 0.006, 0.36, 0.012), 0.25, 24, 8), dark, Vector3(0, 0, 0.0))
	# lid draped over the top, with a front drop and two buckled straps
	_part(_pack, _round_box(Vector3(w + 0.012, 0.075, 0.215), 0.3, 24, 10), dark, Vector3(0, 0.175, 0.004))
	var drop := _part(_pack, _round_box(Vector3(w * 0.9, 0.13, 0.03), 0.3, 24, 10), dark, Vector3(0, 0.12, 0.1))
	drop.rotation.x = -0.12
	for sx: float in [-1.0, 1.0]:
		_part(_pack, ML.box(Vector3(0.022, 0.16, 0.008)), leather, Vector3(sx * 0.09 * bw, 0.06, 0.118))
		var frame := _part(_pack, ML.torus(0.009, 0.015), m["brass"], Vector3(sx * 0.09 * bw, 0.02, 0.124), Vector3(1.0, 1.2, 1.0))
		frame.rotation.x = PI * 0.5
	# two front pockets with flaps and buckles
	for sx: float in [-1.0, 1.0]:
		var pocket := _part(_pack, _round_box(Vector3(0.135, 0.15, 0.07), 0.35, 20, 10), leather, Vector3(sx * 0.082 * bw, -0.07, 0.112))
		pocket.rotation.y = -sx * 0.06
		_part(_pack, _round_box(Vector3(0.14, 0.06, 0.03), 0.3, 20, 8), dark, Vector3(sx * 0.082 * bw, 0.005, 0.142))
		_part(_pack, ML.box(Vector3(0.018, 0.07, 0.006)), dark, Vector3(sx * 0.082 * bw, -0.025, 0.16))
		var bk := _part(_pack, ML.torus(0.007, 0.012), m["brass"], Vector3(sx * 0.082 * bw, -0.045, 0.162))
		bk.rotation.x = PI * 0.5
	# side pockets
	for sx: float in [-1.0, 1.0]:
		_part(_pack, _round_box(Vector3(0.05, 0.15, 0.11), 0.4, 16, 10), leather, Vector3(sx * (w * 0.5 + 0.015), -0.06, 0.0))
	# bedroll on top: a rolled blanket with spiral ends and two straps
	var roll := Node3D.new()
	roll.position = Vector3(0, 0.255, -0.01)
	_pack.add_child(roll)
	var rlen := w + 0.12
	var body := _part(roll, ML.cylinder(0.068, 0.068, rlen, 28), m["bedroll"], Vector3.ZERO)
	body.rotation.z = PI * 0.5
	for sx: float in [-1.0, 1.0]:
		for k in 3:
			var ring := _part(roll, ML.torus(0.018 + k * 0.018, 0.027 + k * 0.018), m["bedroll_dark"] if k % 2 == 0 else m["bedroll"], Vector3(sx * (rlen * 0.5 + 0.002), 0, 0), Vector3(1, 0.5, 1))
			ring.rotation.z = PI * 0.5
		var strap := _part(roll, ML.torus(0.068, 0.078), dark, Vector3(sx * rlen * 0.28, 0, 0), Vector3(1, 2.2, 1))
		strap.rotation.z = PI * 0.5
	# shoulder straps over the shoulders, down the chest to the belt
	var front_z := -0.192 if _masc else -0.17
	for sx: float in [-1.0, 1.0]:
		var pts: Array[Vector3] = [
			Vector3(sx * 0.1 * bw, 0.42, back_z + 0.01), Vector3(sx * 0.11 * bw, 0.52, 0.06), Vector3(sx * 0.115 * bw, 0.5, -0.07),
			Vector3(sx * 0.115 * bw, 0.38, front_z - 0.012), Vector3(sx * 0.12 * bw, 0.2, front_z - 0.006), Vector3(sx * 0.125 * bw, 0.04, front_z + 0.01),
		]
		_clump(_spine, pts, 0.026, 0.024, 0.007, dark, Vector3(0, 0.3, 0), 6)
		var ring := _part(_spine, ML.torus(0.008, 0.014), m["brass"], Vector3(sx * 0.12 * bw, 0.22, front_z - 0.014))
		ring.rotation.x = PI * 0.5


## A bushy fox tail, orange with a cream tip, in two jointed parts.
func _build_tail(m: Dictionary) -> void:
	_tail = Node3D.new()
	_tail.position = Vector3(0, -0.1, 0.13)
	_hips.add_child(_tail)
	var base_pts: Array[Vector3] = [Vector3(0, 0, 0), Vector3(0, -0.03, 0.09), Vector3(0, -0.03, 0.19), Vector3(0, 0.01, 0.28)]
	var base_r: Array[float] = [0.034, 0.075, 0.105, 0.118]
	_part(_tail, _tube_mesh(base_pts, base_r, 18), m["fur"], Vector3.ZERO)
	_tail_tip = Node3D.new()
	_tail_tip.position = Vector3(0, 0.01, 0.28)
	_tail.add_child(_tail_tip)
	var tip_pts: Array[Vector3] = [Vector3(0, 0, 0), Vector3(0, 0.05, 0.08), Vector3(0, 0.13, 0.13), Vector3(0, 0.22, 0.14), Vector3(0, 0.29, 0.11)]
	var tip_r: Array[float] = [0.118, 0.112, 0.09, 0.055, 0.008]
	var p_a: Array[Vector3] = [tip_pts[0], tip_pts[1], tip_pts[2]]
	var r_a: Array[float] = [tip_r[0], tip_r[1], tip_r[2]]
	var p_b: Array[Vector3] = [tip_pts[2], tip_pts[3], tip_pts[4]]
	var r_b: Array[float] = [tip_r[2], tip_r[3], tip_r[4]]
	_part(_tail_tip, _tube_mesh(p_a, r_a, 18), m["fur"], Vector3.ZERO)
	_part(_tail_tip, _tube_mesh(p_b, r_b, 18), m["fur_tip"], Vector3.ZERO)
	# tufts that break up the silhouette
	var rng := RandomNumberGenerator.new()
	rng.seed = 909
	for k in 16:
		var t := rng.randf()
		var on_tip := t > 0.55
		var parent: Node3D = _tail_tip if on_tip else _tail
		var pts_src: Array[Vector3] = tip_pts if on_tip else base_pts
		var rr: Array[float] = tip_r if on_tip else base_r
		var tt := (t - 0.55) / 0.45 if on_tip else t / 0.55
		var f := tt * (pts_src.size() - 1)
		var i0 := clampi(int(f), 0, pts_src.size() - 2)
		var c := pts_src[i0].lerp(pts_src[i0 + 1], f - i0)
		var r := lerpf(rr[i0], rr[i0 + 1], f - i0)
		var ang := rng.randf() * TAU
		var out := Vector3(cos(ang), sin(ang), 0.0)
		var a := c + out * r * 0.7
		var b := c + out * r * 1.1 + Vector3(0, 0, 0.05)
		var tuft: Array[Vector3] = [a, a.lerp(b, 0.5), b]
		_clump(parent, tuft, 0.04, 0.005, 0.016, m["fur_tip"] if on_tip and tt > 0.6 else m["fur"], c, 6)


## The explorer's floppy hat: a drooping wavy brim, a tall crown that bends
## back with a floppy tip, and a leather band.
func _build_hat(m: Dictionary) -> void:
	_hat = Node3D.new()
	_hat.position = Vector3(0, 0.2, 0.012)
	_hat.rotation.x = 0.1
	_head.add_child(_hat)
	var felt: Material = m["hat"]
	# brim
	var b := FL.Buf.new()
	var rings := 8
	var segs := 64
	for j in rings + 1:
		var t := float(j) / rings
		var r := lerpf(0.17, 0.43, t)
		for i in segs + 1:
			var a := float(i) / segs * TAU
			var droop := 0.085 * t * t * (0.75 + 0.25 * sin(a * 2.0 + 0.6)) + 0.03 * sin(a * 3.0 + 1.0) * t * t
			var y := -droop + 0.008 * sin(a * 5.0 + 0.4) * t
			var slope := 2.0 * 0.085 * t / 0.26
			var n := Vector3(cos(a) * slope, 1.0, sin(a) * slope).normalized()
			b.add(Vector3(cos(a) * r, y, sin(a) * r), n, Vector2(float(i) / segs * 6.0, t), Color(1, 1, 1))
	for j in rings:
		for i in segs:
			var a0 := j * (segs + 1) + i
			var d := a0 + segs + 1
			b.tri(a0, d + 1, d)
			b.tri(a0, a0 + 1, d + 1)
	_part(_hat, b.to_mesh(), felt, Vector3.ZERO)
	# a rolled edge gives the brim thickness
	var edge: Array[Vector3] = []
	for i in 65:
		var a := float(i) / 64.0 * TAU
		var droop := 0.085 * (0.75 + 0.25 * sin(a * 2.0 + 0.6)) + 0.03 * sin(a * 3.0 + 1.0)
		edge.append(Vector3(cos(a) * 0.43, -droop + 0.008 * sin(a * 5.0 + 0.4), sin(a) * 0.43))
	_part(_hat, _tube_mesh(edge, _const_radii(edge.size(), 0.009), 6), m["hat_dark"], Vector3.ZERO)
	# crown: lower part fixed, upper part floppy (on its own pivot)
	var crown := func(t: float) -> Vector3:
		return Vector3(0.0, 0.31 * t - 0.03 * t * t * t, 0.05 * t + 0.16 * t * t * t)
	var cr := func(t: float) -> float:
		return 0.2 * pow(1.0 - t * 0.86, 0.8) * (1.0 + 0.035 * sin(t * 23.0))
	var lo_pts: Array[Vector3] = []
	var lo_r: Array[float] = []
	for k in 8:
		var t := -0.05 + float(k) / 7.0 * 0.6
		var cp: Vector3 = crown.call(t)
		var crad: float = cr.call(maxf(t, 0.0))
		lo_pts.append(cp)
		lo_r.append(crad)
	var lower := _part(_hat, _tube_mesh(lo_pts, lo_r, 28), felt, Vector3.ZERO, Vector3(1.06, 1.0, 0.98))
	lower.name = "CrownLower"
	_part(_hat, ML.sphere(0.2, 24, 8), felt, Vector3(0, -0.012, 0), Vector3(1.06, 0.12, 0.98))
	var pivot: Vector3 = crown.call(0.55)
	_hat_tip = Node3D.new()
	_hat_tip.position = pivot
	_hat.add_child(_hat_tip)
	var hi_pts: Array[Vector3] = []
	var hi_r: Array[float] = []
	for k in 8:
		var t := 0.55 + float(k) / 7.0 * 0.45
		var u := (t - 0.55) / 0.45
		var cp: Vector3 = crown.call(t)
		var crad: float = cr.call(t)
		hi_pts.append(cp - pivot + Vector3(0, -0.09 * u * u, 0.1 * u * u))
		hi_r.append(crad)
	_part(_hat_tip, _tube_mesh(hi_pts, hi_r, 28), felt, Vector3.ZERO, Vector3(1.06, 1.0, 0.98))
	# leather band with a stitched seam
	_part(_hat, ML.torus(0.183, 0.205), m["band"], Vector3(0, 0.035, 0.0), Vector3(1.06, 1.9, 0.98))
	_part(_hat, ML.torus(0.188, 0.2), m["hat_dark"], Vector3(0, 0.012, 0.0), Vector3(1.06, 0.6, 0.98))


func _const_radii(n: int, r: float) -> Array[float]:
	var out: Array[float] = []
	for i in n:
		out.append(r)
	return out


# ---------------------------------------------------------------- cloak

func _build_cloak(kind: int, m: Dictionary, bw: float) -> void:
	match kind:
		1:  # hooded cape
			_cape = Node3D.new()
			_cape.position = Vector3(0, 0.5, 0.02)
			_spine.add_child(_cape)
			_part(_cape, ML.cape_sheet(0.0, 0.86, 0.17 * bw, 0.3 * bw, 1.3, 14, 12), m["scarf"], Vector3.ZERO)
			# the hood, resting down around the shoulders
			_part(_spine, ML.lumpy_blob(0.17, 31, 0.08, 10, 14, 0.7), m["scarf"], Vector3(0, 0.52, 0.1), Vector3(1.15 * bw, 0.8, 0.9))
			_part(_spine, ML.torus(0.08, 0.16), m["scarf_dark"], Vector3(0, 0.51, 0.0), Vector3(1.05 * bw, 1.2, 0.95))
			_part(_spine, ML.sphere(0.025, 10, 8), m["gold"], Vector3(0, 0.5, -0.15))
		2:  # shawl with a fringe
			_part(_spine, ML.lathe([Vector2(0.3, 0.26), Vector2(0.26, 0.34), Vector2(0.2, 0.43), Vector2(0.12, 0.5), Vector2(0.075, 0.53)], 28, 0.84), m["scarf"], Vector3.ZERO, Vector3(bw, 1, 1))
			_part(_spine, ML.torus(0.285, 0.305), m["scarf_dark"], Vector3(0, 0.265, 0), Vector3(bw, 0.6, 0.84))
			for i in 28:
				var ang := float(i) / 28.0 * TAU
				var tassel := _part(_spine, ML.cylinder(0.006, 0.009, 0.07, 4), m["trim"], Vector3(cos(ang) * 0.3 * bw, 0.22, sin(ang) * 0.3 * 0.84))
				tassel.rotation.z = cos(ang) * 0.2
		_:  # scarf: a soft cowl plus two tails
			_part(_spine, ML.lumpy_blob(0.2, 52, 0.07, 12, 16, 0.55), m["scarf"], Vector3(0, 0.49, 0.0), Vector3(1.15 * bw, 1.0, 1.0))
			_part(_spine, ML.torus(0.06, 0.13), m["scarf"], Vector3(0, 0.55, 0.0), Vector3(1.05, 1.6, 1.0))
			_scarf_tail = Node3D.new()
			_scarf_tail.position = Vector3(0.07, 0.5, 0.15)
			_spine.add_child(_scarf_tail)
			var tail_a := _limb(_scarf_tail, Vector3.ZERO, Vector3(0.02, -0.42, 0.03), 0.05, 0.035, -0.02, m["scarf"])
			tail_a.scale = Vector3(1.0, 1.0, 0.35)
			var tail_b := _limb(_scarf_tail, Vector3(-0.07, 0.0, 0.0), Vector3(-0.11, -0.34, 0.03), 0.045, 0.03, -0.02, m["scarf_dark"])
			tail_b.scale = Vector3(1.0, 1.0, 0.35)
			if _explorer:
				# a chunkier wrap with a knot and an end hanging in front
				_part(_spine, ML.torus(0.075, 0.15), m["scarf"], Vector3(0, 0.5, 0.0), Vector3(1.12 * bw, 1.9, 1.05))
				_part(_spine, ML.lumpy_blob(0.05, 77, 0.12, 10, 12, 0.8), m["scarf_dark"], Vector3(-0.06, 0.46, -0.15))
				var drape := _limb(_spine, Vector3(-0.06, 0.45, -0.16), Vector3(-0.09, 0.27, -0.2), 0.05, 0.04, 0.02, m["scarf"])
				drape.scale = Vector3(1.0, 1.0, 1.0)


# ---------------------------------------------------------------- face

func _build_face(c: Dictionary, m: Dictionary, eye: Color, skin: Color, hair: Color) -> void:
	var h := _head
	# skull and a softer, rounder lower face
	_part(h, ML.sphere(0.165, 44, 24), m["skin"], Vector3(0, 0.085, 0), Vector3(1.0, 1.04, 0.98))
	if _masc:
		# a squarer jaw and chin
		_part(h, ML.sphere(0.124, 36, 20), m["skin"], Vector3(0, 0.026, -0.03), Vector3(1.1, 0.88, 0.97))
		_part(h, ML.box(Vector3(0.1, 0.05, 0.08)), m["skin"], Vector3(0, -0.035, -0.07))
		_part(h, ML.sphere(0.04, 12, 8), m["skin"], Vector3(0, -0.04, -0.1), Vector3(1.3, 0.8, 0.9))
	else:
		_part(h, ML.sphere(0.12, 36, 20), m["skin"], Vector3(0, 0.035, -0.028), Vector3(1.06, 0.86, 0.95))
	for side in [-1.0, 1.0]:
		var ear := _part(h, ML.sphere(0.036, 18, 12), m["skin"], Vector3(side * 0.162, 0.07, 0.01), Vector3(0.45, 1.0, 0.75))
		ear.rotation.y = side * 0.3
		var fold := _part(h, ML.torus(0.014, 0.022), m["skin_shade"], Vector3(side * 0.176, 0.074, 0.008), Vector3(0.5, 1.25, 0.8))
		fold.rotation = Vector3(0.0, side * 0.3, PI * 0.5)

	var shape := int(c.get("eye_shape", 0))
	var esx: float = [1.0, 1.28, 1.15][clampi(shape, 0, 2)]
	var esy: float = [1.18, 0.86, 0.9][clampi(shape, 0, 2)]
	if _masc:
		esy *= 0.88
		esx *= 0.95
	var lash := _mat(hair.darkened(0.55).lerp(Color(0.05, 0.04, 0.04), 0.6), 0.6)
	var eyeball := ML.shader_mat("res://shaders/character/eye.gdshader", {"iris_color": eye, "iris_radius": 0.72, "pupil_radius": 0.36})
	var shine := ML.emissive(Color(1, 1, 1), 1.6)
	for side in [-1.0, 1.0]:
		var root := Node3D.new()
		root.position = Vector3(side * 0.061, 0.078, -0.136)
		root.rotation = Vector3(0.0, side * -0.18, side * (0.12 if shape == 1 else 0.0))
		h.add_child(root)
		_part(root, ML.sphere(0.036, 32, 20), eyeball, Vector3.ZERO, Vector3(esx, esy, 0.5))
		_part(root, ML.sphere(0.0062, 10, 6), shine, Vector3(0.009, 0.01, -0.019))
		_part(root, ML.sphere(0.0032, 8, 4), shine, Vector3(-0.008, -0.011, -0.019))
		# lower lid line and a soft crease above the eye
		_limb(root, Vector3(-0.034 * esx, -0.02 * esy, -0.011), Vector3(0.034 * esx, -0.02 * esy, -0.011), 0.0028, 0.0028, -0.006, m["skin_shade"], 5)
		_limb(root, Vector3(-0.033 * esx, 0.034 * esy, -0.006), Vector3(0.036 * esx, 0.036 * esy, -0.004), 0.003, 0.0024, 0.008, m["skin_shade"], 5)
		# upper lid line and a lash flick at the outer corner
		var lid_y := 0.022 * esy if shape != 2 else 0.012
		_limb(root, Vector3(-0.039 * esx, lid_y * 0.4, -0.012), Vector3(0.039 * esx, lid_y * 0.4, -0.012), 0.0065, 0.0065, lid_y, lash, 5)
		var outer := Vector3(side * 0.04 * esx, lid_y * 0.5, -0.01)
		if not _masc:
			_limb(root, outer, outer + Vector3(side * 0.018, 0.012, 0.004), 0.0055, 0.002, 0.0, lash, 4)
			_limb(root, outer - Vector3(side * 0.012, -0.006, 0.0), outer + Vector3(side * 0.004, 0.02, 0.004), 0.0045, 0.0018, 0.0, lash, 4)
		if shape == 2:
			# a gentle, heavier lid
			_part(root, ML.sphere(0.037, 12, 8), m["skin"], Vector3(0, 0.017, -0.002), Vector3(esx * 1.02, 0.5, 0.55))
		_eyes.append(root)

	# eyebrows
	var brow_style := int(c.get("brow_style", 0))
	var brow_r: float = [0.0075, 0.012, 0.007][clampi(brow_style, 0, 2)]
	if _masc:
		brow_r *= 1.35
	var brow_sag: float = [0.01, 0.006, 0.022][clampi(brow_style, 0, 2)]
	var brow_mat := _mat(hair.darkened(0.15), 0.7)
	for side in [-1.0, 1.0]:
		_limb(h, Vector3(side * 0.024, 0.134, -0.154), Vector3(side * 0.098, 0.142, -0.128), brow_r * 1.1, brow_r * 0.7, brow_sag, brow_mat, 5)

	# nose, mouth and cheeks
	_limb(h, Vector3(0, 0.098, -0.158), Vector3(0, 0.05, -0.17), 0.009, 0.012, 0.0, m["skin"], 10)
	_part(h, ML.sphere(0.014, 16, 10), m["skin"], Vector3(0, 0.046, -0.168), Vector3(0.95, 1.0, 0.9))
	for side in [-1.0, 1.0]:
		_part(h, ML.sphere(0.009, 12, 8), m["skin"], Vector3(side * 0.012, 0.04, -0.163), Vector3(1.0, 0.8, 0.9))
		_part(h, ML.sphere(0.0038, 8, 6), _mat(skin.darkened(0.45), 0.8), Vector3(side * 0.008, 0.034, -0.168), Vector3(1.2, 0.6, 1.0))
	var lips := _mat(skin.lerp(Color(0.72, 0.32, 0.34), 0.3 if _masc else 0.55), 0.5)
	var mw := 0.03 if _masc else 0.027
	_limb(h, Vector3(-mw, 0.002, -0.157), Vector3(mw, 0.002, -0.157), 0.005, 0.005, -0.006 if _masc else -0.009, lips, 8)
	_part(h, ML.sphere(0.016, 16, 8), lips, Vector3(0, -0.008, -0.153), Vector3(1.25 if _masc else 1.1, 0.42, 0.55))
	_limb(h, Vector3(-mw * 0.9, -0.001, -0.159), Vector3(mw * 0.9, -0.001, -0.159), 0.0018, 0.0018, -0.007, _mat(skin.darkened(0.5).lerp(Color(0.35, 0.12, 0.12), 0.4), 0.6), 6)
	var blush := _skin(skin.lerp(Color(0.95, 0.45, 0.45), 0.12 if _masc else 0.28))
	for side in [-1.0, 1.0]:
		_part(h, ML.sphere(0.022, 14, 8), blush, Vector3(side * 0.088, 0.025, -0.128), Vector3(1.0, 0.6, 0.18))

	# face markings
	match int(c.get("marking", 0)):
		1:  # cheek stripes
			for side in [-1.0, 1.0]:
				for k in 2:
					var y := 0.035 - k * 0.022
					_limb(h, Vector3(side * 0.07, y, -0.148), Vector3(side * 0.12, y + 0.006, -0.12), 0.0055, 0.004, 0.0, m["mark"], 4)
		2:  # forehead mark
			var dia := _part(h, ML.sphere(0.017, 8, 6), m["mark"], Vector3(0, 0.168, -0.152), Vector3(0.75, 1.25, 0.35))
			dia.rotation.z = PI * 0.25
			_part(h, ML.sphere(0.007, 6, 4), m["mark"], Vector3(0, 0.138, -0.162))
		3:  # freckles
			var dot := _skin(skin.darkened(0.32).lerp(Color(0.55, 0.3, 0.2), 0.25))
			var rng := RandomNumberGenerator.new()
			rng.seed = 11
			for side in [-1.0, 1.0]:
				for k in 7:
					var p := Vector3(side * rng.randf_range(0.05, 0.11), rng.randf_range(0.01, 0.055), 0.0)
					p.z = -sqrt(maxf(0.0, 0.165 * 0.165 - p.x * p.x - (p.y - 0.06) * (p.y - 0.06))) - 0.001
					_part(h, ML.sphere(0.0045, 8, 6), dot, p, Vector3(1.0, 1.0, 0.25))
			for k in 4:
				_part(h, ML.sphere(0.004, 8, 6), dot, Vector3(rng.randf_range(-0.02, 0.02), rng.randf_range(0.04, 0.06), -0.171), Vector3(1.0, 1.0, 0.25))


# ---------------------------------------------------------------- hair

func _build_hair(style: int, m: Dictionary, hat_on: bool = false) -> void:
	var hm: Material = m["hair"]
	var cap_m: Material = m["hair_cap"]
	var spiky := 0.13 if style == 1 else 0.05
	_part(_head, _hair_cap(0.183, spiky, style), cap_m, HEAD_C, Vector3(1.0, 1.04, 1.04))
	# strand clumps lying over the cap, flowing from the crown
	if style != 3:
		_cap_clumps(style, hm)
	# bangs framing the forehead (every style except the crop, curls and waves)
	if style in [0, 2, 4, 5]:
		var sweep := 0.03 if style == 4 else 0.0
		# two overlapping layers of bangs, so they read as a soft fringe
		for layer in 2:
			for i in 12:
				var x := -0.115 + i * 0.021 + layer * 0.0105
				var a := Vector3(x * 0.55, 0.272 - layer * 0.01, -0.06 + layer * 0.012)
				var b := Vector3(x * 1.12 + sweep, 0.155 + absf(x) * 0.32 + layer * 0.012, -0.168 + absf(x) * 0.28 - layer * 0.004)
				_clump(_head, _bow(a, b, 0.03 - layer * 0.004), 0.027 - layer * 0.004, 0.004, 0.01, hm)
		for side in [-1.0, 1.0]:
			for k in 2:
				var a := Vector3(side * (0.14 + k * 0.01), 0.17, -0.05 + k * 0.025)
				var b := Vector3(side * (0.158 + k * 0.008), 0.0 - k * 0.02, -0.075 + k * 0.03)
				_clump(_head, _bow(a, b, 0.012), 0.016, 0.003, 0.008, hm)
	if hat_on and style in [0, 1]:
		style = -1   # the hat replaces the bun and the spikes
	match style:
		0:  # top knot: a twisted bun of coiled clumps
			for k in 7:
				var ang := float(k) / 7.0 * TAU
				var pts: Array[Vector3] = []
				for i in 9:
					var t := float(i) / 8.0
					var a2 := ang + t * 2.6
					var rr := 0.06 * (1.0 - t * 0.55)
					pts.append(Vector3(cos(a2) * rr, 0.26 + t * 0.09 + sin(t * PI) * 0.01, 0.03 + sin(a2) * rr))
				_clump(_head, pts, 0.024, 0.006, 0.014, hm, Vector3(0, 0.3, 0.03))
			_part(_head, ML.lumpy_blob(0.07, 902, 0.08, 12, 14, 1.0), cap_m, Vector3(0, 0.3, 0.03))
			_part(_head, ML.torus(0.045, 0.072), m["scarf"], Vector3(0, 0.235, 0.03), Vector3(1, 1.6, 1))
			_limb(_head, Vector3(0.02, 0.32, 0.05), Vector3(0.06, 0.4, 0.12), 0.012, 0.004, 0.02, m["gold"])
		1:  # short crop: spiky locks swept up and back
			for i in 13:
				var ang := float(i) / 13.0 * PI - PI * 0.5
				var base := Vector3(sin(ang) * 0.11, 0.24, -cos(ang) * 0.05 - 0.04)
				var tip := base + Vector3(sin(ang) * 0.06, 0.07, 0.07)
				_clump(_head, _bow(base, tip, 0.012), 0.022, 0.002, 0.012, hm)
			for i in 6:
				var x := -0.07 + i * 0.028
				_clump(_head, _bow(Vector3(x, 0.24, -0.1), Vector3(x * 1.3, 0.2, -0.17), 0.01), 0.02, 0.002, 0.01, hm)
		2:  # long ponytail: a bundle of clumps gathered at a tie
			var tie := _part(_head, ML.torus(0.028, 0.048), m["scarf"], Vector3(0, 0.16, 0.18))
			tie.rotation.x = 1.2
			_hair_trail = Node3D.new()
			_hair_trail.position = Vector3(0, 0.16, 0.19)
			_head.add_child(_hair_trail)
			var rng := RandomNumberGenerator.new()
			rng.seed = 7
			for k in 9:
				var ang := float(k) / 9.0 * TAU
				var off := Vector3(cos(ang), 0, sin(ang)) * 0.022
				var pts: Array[Vector3] = []
				for i in 8:
					var t := float(i) / 7.0
					var spread := sin(t * PI * 0.8) * 1.6 + 0.4
					pts.append(off * spread + Vector3(sin(t * 3.0 + k) * 0.01, -t * 0.42, 0.02 + t * 0.06 - t * t * 0.04))
				_clump(_hair_trail, pts, rng.randf_range(0.022, 0.03), 0.003, 0.016, hm, Vector3(0, -0.1, -0.05))
		3:  # wild curls: coiled ringlets
			var rng := RandomNumberGenerator.new()
			rng.seed = 42
			for i in 38:
				var dir := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.2, 1.0), rng.randf_range(-0.25, 1.0)).normalized()
				if dir.z < -0.05 and dir.y < 0.45:
					continue
				_part(_head, ML.lumpy_blob(rng.randf_range(0.045, 0.068), 600 + i, 0.22, 10, 12, 1.0), cap_m, Vector3(0, 0.08, 0) + dir * 0.195)
			for i in 16:
				var ang := rng.randf() * TAU
				var start := Vector3(sin(ang) * 0.17, rng.randf_range(0.0, 0.2), cos(ang) * 0.17 + 0.02)
				if start.z < -0.08:
					continue
				var pts: Array[Vector3] = []
				for k in 12:
					var t := float(k) / 11.0
					pts.append(start + Vector3(cos(t * 12.0) * 0.016, -t * 0.11, sin(t * 12.0) * 0.016) + Vector3(sin(ang), 0, cos(ang)) * t * 0.02)
				_clump(_head, pts, 0.011, 0.005, 0.011, hm, start + Vector3(0, -0.05, 0))
			for i in 5:
				var x := -0.09 + i * 0.045
				_part(_head, ML.lumpy_blob(0.045, 700 + i, 0.22, 10, 12, 1.0), cap_m, Vector3(x, 0.22, -0.13))
		4:  # braided crown: an interlaced three-strand braid
			var pts_a: Array[Vector3] = []
			var pts_b: Array[Vector3] = []
			var pts_c: Array[Vector3] = []
			for i in 61:
				var ang := float(i) / 60.0 * TAU
				var rr := 0.17
				var center := Vector3(cos(ang) * rr, 0.2 - absf(cos(ang)) * 0.02, sin(ang) * rr * 1.04 + 0.01)
				var out := Vector3(cos(ang), 0, sin(ang))
				for k in 3:
					var ph := ang * 14.0 + k * TAU / 3.0
					var p := center + out * sin(ph) * 0.016 + Vector3(0, cos(ph) * 0.014, 0)
					[pts_a, pts_b, pts_c][k].append(p)
			_clump(_head, pts_a, 0.016, 0.016, 0.015, m["hair_dark"], HEAD_C, 6)
			_clump(_head, pts_b, 0.016, 0.016, 0.015, hm, HEAD_C, 6)
			_clump(_head, pts_c, 0.016, 0.016, 0.015, hm, HEAD_C, 6)
		5:  # long flowing hair in layered clumps
			_hair_trail = Node3D.new()
			_hair_trail.position = Vector3(0, 0.12, 0.12)
			_head.add_child(_hair_trail)
			for layer in 2:
				for i in 13:
					var ang := lerpf(-1.35, 1.35, float(i) / 12.0) + layer * 0.1
					var a := Vector3(sin(ang) * 0.15, 0.02 + layer * 0.02, cos(ang) * 0.06 - layer * 0.015)
					var b := a + Vector3(sin(ang) * 0.05, -0.44 + absf(ang) * 0.06 + layer * 0.05, 0.06 + cos(ang) * 0.04)
					_clump(_hair_trail, _bow(a, b, -0.03, Vector3(0, -0.1, -0.2), 8), 0.034 - layer * 0.006, 0.006, 0.014, hm, Vector3(0, 0.0, -0.08))
		6:  # wavy shoulder-length hair with side-swept bangs
			for i in 8:
				var x := -0.1 + i * 0.028
				var a := Vector3(x * 0.45 - 0.04, 0.275, -0.06)
				var b := Vector3(x * 1.12 + 0.05, 0.14 + absf(x - 0.03) * 0.3, -0.17 + absf(x) * 0.26)
				_clump(_head, _bow(a, b, 0.032), 0.028, 0.004, 0.011, hm)
			_hair_trail = Node3D.new()
			_hair_trail.position = Vector3(0, 0.12, 0.04)
			_head.add_child(_hair_trail)
			var tc := HEAD_C - _hair_trail.position
			for layer in 2:
				for i in 15:
					var ang := lerpf(-2.05, 2.05, float(i) / 14.0) + layer * 0.12
					var out := Vector3(sin(ang), 0, cos(ang))
					var start := Vector3(sin(ang) * 0.168, 0.02 - layer * 0.03, cos(ang) * 0.158) + Vector3(0, 0, 0.0)
					var length := (0.3 if absf(ang) < 1.6 else 0.24) - layer * 0.04
					var pts: Array[Vector3] = []
					for k in 8:
						var t := float(k) / 7.0
						var wave := Vector3(cos(ang), 0, -sin(ang)) * sin(t * 7.0 + float(i) * 1.3) * 0.016 * t
						var flare := out * (0.025 * t + 0.05 * t * t * t)
						pts.append(start + Vector3(0, -length * t, 0) + flare + wave - Vector3(0, 0, 0.0))
					_clump(_hair_trail, pts, 0.036 - layer * 0.006, 0.012, 0.013, hm, tc + Vector3(0, -0.12, 0))


## Strand clumps laid over the hair cap, from the crown to the hairline.
func _cap_clumps(style: int, hm: Material) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 300 + style
	var count := 44
	var reach := 0.55 if style == 1 else 1.0
	for k in count:
		var th := float(k) / count * TAU + rng.randf_range(-0.05, 0.05)
		var front := maxf(cos(th), 0.0)
		var phi_end := lerpf(1.85, 1.08, smoothstep(0.3, 0.9, front)) * lerpf(1.0, reach, 1.0)
		if style == 1:
			phi_end = minf(phi_end, 1.2)
		var phi0 := rng.randf_range(0.08, 0.3)
		var pts: Array[Vector3] = []
		for i in 7:
			var t := float(i) / 6.0
			var phi := lerpf(phi0, phi_end, t)
			var tt := th + sin(t * 2.0 + k) * 0.04
			var dir := Vector3(sin(phi) * sin(tt), cos(phi), -sin(phi) * cos(tt))
			var r := 0.183 * (1.03 + 0.007 * float(k % 3) + 0.012 * sin(t * PI))
			pts.append(HEAD_C + Vector3(dir.x * r, dir.y * r * 1.04, dir.z * r * 1.04))
		_clump(_head, pts, rng.randf_range(0.02, 0.028), 0.006, 0.007, hm)


## A shell of hair over the head, open over the face.
func _hair_cap(radius: float, bump: float, seed_value: int) -> ArrayMesh:
	var noise := FastNoiseLite.new()
	noise.seed = 700 + seed_value
	noise.frequency = 4.0
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 22
	var segs := 40
	var verts: Array[Vector3] = []
	var dirs: Array[Vector3] = []
	for r in rings + 1:
		var phi := float(r) / rings * PI
		for s in segs + 1:
			var th := float(s) / segs * TAU
			var dir := Vector3(sin(phi) * sin(th), cos(phi), -sin(phi) * cos(th))
			var n := noise.get_noise_3dv(dir)
			verts.append(dir * radius * (1.0 + n * bump))
			dirs.append(dir)
	for r in rings:
		for s in segs:
			var a := r * (segs + 1) + s
			var b := a + segs + 1
			var c := (dirs[a] + dirs[b + 1]).normalized()
			var fringe := 0.36 + noise.get_noise_2d(c.x * 5.0, 0.0) * 0.06
			# open over the face only; temples and sides stay covered
			if c.z < -0.3 and c.y < fringe and absf(c.x) < 0.66:
				continue
			if c.y < -0.4:
				continue
			if c.y < -0.05 and c.z < 0.1:
				continue
			st.add_vertex(verts[a])
			st.add_vertex(verts[b])
			st.add_vertex(verts[a + 1])
			st.add_vertex(verts[a + 1])
			st.add_vertex(verts[b])
			st.add_vertex(verts[b + 1])
	st.generate_normals()
	return st.commit()


# ---------------------------------------------------------------- accessories

func _build_accessory(kind: int, m: Dictionary, scarf: Color, mark_col: Color) -> void:
	match kind:
		1:  # headband
			var band := _part(_head, ML.lathe([Vector2(0.197, -0.02), Vector2(0.201, 0.0), Vector2(0.197, 0.02)], 32, 1.04), m["scarf"], Vector3(0, 0.185, 0.008))
			band.rotation.x = -0.2
			_part(_head, ML.sphere(0.016, 8, 6), m["gold"], Vector3(0, 0.225, -0.188))
			_limb(_head, Vector3(0.0, 0.12, 0.18), Vector3(0.04, -0.06, 0.22), 0.018, 0.012, -0.02, m["scarf"])
		2:  # flower crown: a woven vine with small blossoms
			_part(_head, ML.torus(0.17, 0.186), _mat(Color(0.3, 0.5, 0.22), 0.8), Vector3(0, 0.215, 0.012), Vector3(1.0, 1.3, 1.04))
			var petal_cols := [Color(0.78, 0.6, 1.0), Color(1.0, 0.68, 0.8), Color(1.0, 0.92, 0.6)]
			var leaf_mat := _mat(Color(0.36, 0.6, 0.26), 0.7)
			for i in 11:
				var ang := float(i) / 11.0 * TAU
				var center := Vector3(cos(ang) * 0.182, 0.222, sin(ang) * 0.19 + 0.012)
				var blossom := Node3D.new()
				blossom.position = center
				_head.add_child(blossom)
				var outward := Vector3(cos(ang), 0.6, sin(ang)).normalized()
				blossom.basis = Basis(Quaternion(Vector3.UP, outward))
				var pm := _mat(petal_cols[i % 3], 0.6, 0.2)
				for k in 5:
					var pa := float(k) / 5.0 * TAU
					_part(blossom, ML.sphere(0.016, 8, 6), pm, Vector3(cos(pa) * 0.016, 0.0, sin(pa) * 0.016), Vector3(1.0, 0.4, 1.0))
				_part(blossom, ML.sphere(0.008, 6, 4), m["gold"], Vector3(0, 0.005, 0))
				if i % 2 == 0:
					var lf := _part(_head, ML.sphere(0.014, 6, 4), leaf_mat, center + Vector3(cos(ang + 0.3), 0.0, sin(ang + 0.3)) * 0.01 - Vector3(0, 0.012, 0), Vector3(1.6, 0.35, 0.8))
					lf.rotation.y = -ang
		4:  # the explorer's hat
			_build_hat(m)
		3:  # feather tucked behind the ear
			var fe := Node3D.new()
			fe.position = Vector3(0.15, 0.17, 0.06)
			fe.rotation = Vector3(0.3, 0.0, -0.45)
			_head.add_child(fe)
			_limb(fe, Vector3.ZERO, Vector3(0, 0.2, 0.03), 0.004, 0.002, 0.0, m["wrap"])
			var vane := _mat(mark_col, 0.6, 0.3, true)
			_part(fe, ML.sphere(0.05, 12, 8), vane, Vector3(0, 0.12, 0.02), Vector3(0.35, 1.7, 0.08))
			_part(fe, ML.sphere(0.02, 8, 6), _mat(scarf, 0.6), Vector3(0, 0.03, 0.005), Vector3(0.5, 1.4, 0.2))


# ---------------------------------------------------------------- legs and arms

func _build_legs(m: Dictionary, bw: float) -> void:
	for side in [-1.0, 1.0]:
		var hip := Node3D.new()
		hip.position = Vector3(side * (0.085 if _masc else 0.09) * bw, -0.02, 0)
		var leg_w := 1.08 if _masc else 0.96
		hip.scale = Vector3(leg_w, 1.0, leg_w)
		if _explorer:
			hip.scale = Vector3(leg_w * EXPLORER_LEG * 1.08, EXPLORER_LEG, leg_w * EXPLORER_LEG * 1.08)
		_hips.add_child(hip)
		var knee := Node3D.new()
		knee.position = Vector3(0, -0.42, 0)
		hip.add_child(knee)
		var ankle := Node3D.new()
		ankle.position = ANKLE
		knee.add_child(ankle)
		if side < 0.0:
			_ankle_l = ankle
		else:
			_ankle_r = ankle
		if _explorer:
			_build_explorer_leg(hip, knee, side, m, bw)
			if side < 0.0:
				_hip_l = hip
				_knee_l = knee
			else:
				_hip_r = hip
				_knee_r = knee
			continue
		# trousers: one smooth skinned tube from the hip through the knee
		_add_skinned(hip, knee, [Vector2(0.03, 0.083), Vector2(0.0, 0.082), Vector2(-0.07, 0.081), Vector2(-0.16, 0.077),
			Vector2(-0.26, 0.071), Vector2(-0.35, 0.066), Vector2(-0.42, 0.063), Vector2(-0.48, 0.062), Vector2(-0.56, 0.061),
			Vector2(-0.64, 0.057), Vector2(-0.72, 0.051)], m["pants"], -0.42, 0.06, bw)
		for k in 3:
			var wrap := _part(knee, ML.torus(0.054, 0.066), m["wrap"], Vector3(0, -0.12 - k * 0.045, 0), Vector3(1, 0.8, 1))
			wrap.rotation.z = 0.15 * (1.0 if k % 2 == 0 else -1.0)
		# boot: shaft with a folded cuff, laced front, toe cap, sole and heel
		_part(knee, ML.lathe([Vector2(0.066, -0.42), Vector2(0.07, -0.38), Vector2(0.072, -0.36), Vector2(0.076, -0.3), Vector2(0.082, -0.25)], 28, 1.0), m["leather"], Vector3.ZERO)
		_part(knee, ML.lathe([Vector2(0.084, -0.29), Vector2(0.092, -0.26), Vector2(0.094, -0.23), Vector2(0.084, -0.215)], 28, 1.0), m["leather_dark"], Vector3.ZERO)
		# the foot rolls at the ankle: vamp, toe cap, a shaped sole and heel
		var foot := _part(ankle, ML.capsule(0.064, 0.25), m["leather"], Vector3(0, -0.405, -0.05) - ANKLE, Vector3(0.95, 0.92, 0.78))
		foot.rotation.x = PI * 0.5
		_part(ankle, ML.sphere(0.05, 18, 10), m["leather_dark"], Vector3(0, -0.412, -0.15) - ANKLE, Vector3(1.0, 0.78, 1.0))
		var sole_m := _mat(Color(0.16, 0.12, 0.09), 0.9)
		_part(ankle, _round_box(Vector3(0.11, 0.024, 0.27), 0.35, 20, 8), sole_m, Vector3(0, -0.465, -0.05) - ANKLE)
		_part(ankle, _round_box(Vector3(0.096, 0.036, 0.07), 0.3, 12, 6), sole_m, Vector3(0, -0.455, 0.05) - ANKLE)
		_part(ankle, ML.box(Vector3(0.112, 0.006, 0.27)), m["lace"], Vector3(0, -0.452, -0.05) - ANKLE)
		# tongue and criss-cross laces with brass eyelets
		var _tongue := _part(knee, ML.box(Vector3(0.04, 0.16, 0.01)), m["leather_dark"], Vector3(0, -0.36, -0.074))
		_tongue.rotation.x = -0.12
		for k in 4:
			var ly := -0.405 + k * 0.038
			var lz := -0.08 + k * 0.002
			for sx in [-1.0, 1.0]:
				_part(knee, ML.sphere(0.0045, 6, 4), m["gold"], Vector3(sx * 0.024, ly, lz + 0.002))
			_limb(knee, Vector3(-0.024, ly, lz), Vector3(0.024, ly + 0.034, lz - 0.002), 0.0028, 0.0028, 0.0, m["lace"], 4)
			_limb(knee, Vector3(0.024, ly, lz), Vector3(-0.024, ly + 0.034, lz - 0.002), 0.0028, 0.0028, 0.0, m["lace"], 4)
		_limb(knee, Vector3(0.0, -0.25, -0.082), Vector3(0.02, -0.3, -0.09), 0.0025, 0.002, 0.0, m["lace"], 4)
		if side < 0.0:
			_hip_l = hip
			_knee_l = knee
		else:
			_hip_r = hip
			_knee_r = knee


## Shorts with a rolled hem, bare knees, slouchy green socks and chunky
## lace-up hiking boots with thick soles.
func _build_explorer_leg(hip: Node3D, knee: Node3D, _side: float, m: Dictionary, bw: float) -> void:
	var ankle: Node3D = knee.get_child(0)
	_part(hip, ML.lathe([Vector2(0.106, -0.2), Vector2(0.1, -0.13), Vector2(0.094, -0.05), Vector2(0.088, 0.0)], 28, 0.95), m["pants"], Vector3.ZERO, Vector3(bw, 1, bw))
	_part(hip, ML.torus(0.096, 0.112), m["pants_shade"], Vector3(0, -0.19, 0), Vector3(bw, 0.8, bw))
	# the bare leg: thigh, a defined knee and a shapely calf in one skinned piece
	_add_skinned(hip, knee, [Vector2(-0.15, 0.074), Vector2(-0.2, 0.07), Vector2(-0.28, 0.065), Vector2(-0.36, 0.059),
		Vector2(-0.41, 0.056), Vector2(-0.45, 0.055), Vector2(-0.5, 0.056), Vector2(-0.56, 0.057), Vector2(-0.62, 0.053),
		Vector2(-0.67, 0.049)], m["skin"], -0.42, 0.055, bw)
	# a knee cap that rides on the joint
	_part(knee, ML.sphere(0.03, 14, 10), m["skin"], Vector3(0, 0.0, -0.036), Vector3(1.1, 1.1, 0.6))
	# slouchy socks with a folded cuff
	_part(knee, ML.lathe([Vector2(0.06, -0.4), Vector2(0.062, -0.32), Vector2(0.058, -0.25)], 24, 1.0), m["socks"], Vector3.ZERO)
	_part(knee, ML.lathe([Vector2(0.064, -0.27), Vector2(0.071, -0.25), Vector2(0.07, -0.22), Vector2(0.06, -0.21)], 24, 1.0), m["socks"], Vector3.ZERO)
	# boot: shaft and padded collar, a big round toe, thick sole and heel
	_part(knee, ML.lathe([Vector2(0.074, -0.44), Vector2(0.08, -0.38), Vector2(0.081, -0.33), Vector2(0.084, -0.3)], 28, 1.0), m["leather"], Vector3.ZERO)
	_part(knee, ML.torus(0.072, 0.095), m["leather_dark"], Vector3(0, -0.3, 0), Vector3(1, 1.1, 1))
	var foot := _part(ankle, ML.capsule(0.078, 0.27), m["leather"], Vector3(0, -0.415, -0.06) - ANKLE, Vector3(1.04, 0.96, 0.82))
	foot.rotation.x = PI * 0.5
	_part(ankle, ML.sphere(0.066, 20, 12), m["leather_dark"], Vector3(0, -0.422, -0.165) - ANKLE, Vector3(1.05, 0.8, 1.0))
	var sole_mat := _mat(Color(0.22, 0.16, 0.11), 0.95)
	_part(ankle, _round_box(Vector3(0.146, 0.036, 0.32), 0.32, 20, 8), sole_mat, Vector3(0, -0.458, -0.06) - ANKLE)
	_part(ankle, _round_box(Vector3(0.118, 0.03, 0.08), 0.3, 12, 6), sole_mat, Vector3(0, -0.448, 0.055) - ANKLE)
	_part(ankle, ML.box(Vector3(0.148, 0.006, 0.32)), m["lace"], Vector3(0, -0.44, -0.06) - ANKLE)
	var tongue := _part(knee, _round_box(Vector3(0.05, 0.15, 0.016), 0.4, 12, 8), m["leather_dark"], Vector3(0, -0.36, -0.08))
	tongue.rotation.x = -0.15
	for k in 4:
		var ly := -0.41 + k * 0.035
		var lz := -0.086 + k * 0.003
		for sx in [-1.0, 1.0]:
			_part(knee, ML.sphere(0.005, 6, 4), m["brass"], Vector3(sx * 0.028, ly, lz + 0.003))
		_limb(knee, Vector3(-0.028, ly, lz), Vector3(0.028, ly + 0.031, lz - 0.002), 0.003, 0.003, 0.0, m["lace"], 4)
		_limb(knee, Vector3(0.028, ly, lz), Vector3(-0.028, ly + 0.031, lz - 0.002), 0.003, 0.003, 0.0, m["lace"], 4)
	# a bow and dangling lace ends
	_part(knee, ML.torus(0.006, 0.014), m["lace"], Vector3(-0.012, -0.29, -0.092), Vector3(1.0, 1.0, 0.5))
	_part(knee, ML.torus(0.006, 0.014), m["lace"], Vector3(0.012, -0.29, -0.092), Vector3(1.0, 1.0, 0.5))
	_limb(knee, Vector3(0.0, -0.295, -0.094), Vector3(0.018, -0.34, -0.1), 0.0028, 0.0022, 0.0, m["lace"], 4)


func _build_arms(m: Dictionary, bw: float) -> void:
	for side in [-1.0, 1.0]:
		var sh := Node3D.new()
		sh.position = Vector3(side * (0.235 if _masc else 0.195) * bw, 0.43, 0)
		var limb_w := 1.14 if _masc else 0.92
		sh.scale = Vector3(limb_w, 1.0, limb_w)
		_spine.add_child(sh)
		_part(sh, ML.sphere(0.066, 24, 14), m["tunic"], Vector3(0, -0.006, 0), Vector3(1.0, 0.92, 1.0))
		var el := Node3D.new()
		el.position = Vector3(0, -0.28, 0)
		sh.add_child(el)
		if _explorer:
			# short puffed sleeve rolled into a cuff, bare arm below
			_part(sh, ML.lathe([Vector2(0.074, -0.13), Vector2(0.08, -0.08), Vector2(0.078, -0.02), Vector2(0.07, 0.03)], 24, 1.0), m["tunic"], Vector3.ZERO)
			_part(sh, ML.torus(0.068, 0.088), m["tunic_shade"], Vector3(0, -0.128, 0), Vector3(1, 1.3, 1))
			# the bare arm, shoulder to wrist, bending smoothly at the elbow
			_add_skinned(sh, el, [Vector2(-0.05, 0.05), Vector2(-0.1, 0.05), Vector2(-0.16, 0.049), Vector2(-0.22, 0.046),
				Vector2(-0.27, 0.042), Vector2(-0.31, 0.044), Vector2(-0.37, 0.045), Vector2(-0.44, 0.04), Vector2(-0.5, 0.034),
				Vector2(-0.535, 0.031)], m["skin"], -0.28, 0.05, 1.0)
			if side > 0.0:
				_part(el, ML.torus(0.042, 0.052), m["leather"], Vector3(0, -0.22, 0), Vector3(1, 1.4, 1))
			_build_hand(el, side, m)
			if side < 0.0:
				_sh_l = sh
				_el_l = el
			else:
				_sh_r = sh
				_el_r = el
			continue
		_add_skinned(sh, el, [Vector2(0.025, 0.06), Vector2(-0.02, 0.066), Vector2(-0.08, 0.067), Vector2(-0.15, 0.065),
			Vector2(-0.2, 0.062), Vector2(-0.24, 0.059), Vector2(-0.28, 0.056), Vector2(-0.31, 0.053)], m["tunic"], -0.255, 0.05, 1.0)
		# turned-back cuff with a trim band and a button (it rides the forearm)
		var eo := Vector3(0, 0.28, 0)
		_part(el, ML.lathe([Vector2(0.057, -0.31), Vector2(0.061, -0.285), Vector2(0.063, -0.26)], 24, 1.0), m["tunic_shade"], eo)
		_part(el, ML.torus(0.055, 0.065), m["trim"], Vector3(0, -0.262, 0) + eo, Vector3(1, 0.6, 1))
		_part(el, ML.sphere(0.007, 8, 6), m["gold"], Vector3(side * 0.061, -0.285, -0.01) + eo)
		# shoulder seam
		_part(sh, ML.torus(0.06, 0.066), m["tunic_shade"], Vector3(0, -0.01, 0), Vector3(1, 0.5, 1))
		_part(el, ML.capsule(0.044, 0.27), m["skin"], Vector3(0, -0.12, 0))
		# laced leather bracer
		_part(el, ML.lathe([Vector2(0.046, -0.225), Vector2(0.05, -0.2), Vector2(0.054, -0.14), Vector2(0.054, -0.07), Vector2(0.05, -0.045)], 24, 1.0), m["leather"], Vector3.ZERO)
		for k in 2:
			_part(el, ML.torus(0.051, 0.058), m["leather_dark"], Vector3(0, -0.06 - k * 0.15, 0))
		for k in 4:
			var ly := -0.085 - k * 0.032
			var lx: float = side * 0.054
			_limb(el, Vector3(lx, ly, -0.012), Vector3(lx, ly - 0.028, 0.012), 0.0028, 0.0028, 0.002, m["lace"], 4)
			_limb(el, Vector3(lx, ly, 0.012), Vector3(lx, ly - 0.028, -0.012), 0.0028, 0.0028, 0.002, m["lace"], 4)
		_build_hand(el, side, m)
		if side < 0.0:
			_sh_l = sh
			_el_l = el
		else:
			_sh_r = sh
			_el_r = el


## A hand with a palm, four two-jointed fingers and a thumb. The palm faces
## the body; fingers curl gently inward.
func _build_hand(el: Node3D, side: float, m: Dictionary) -> void:
	var hand := Node3D.new()
	hand.position = Vector3(0, -0.27, 0)
	el.add_child(hand)
	var sk: Material = m["skin"]
	var inward := Vector3(-side, 0, 0)
	_part(hand, ML.sphere(0.042, 24, 14), sk, Vector3(0, -0.018, 0), Vector3(0.6, 1.08, 0.95))
	_part(hand, ML.sphere(0.02, 12, 8), sk, Vector3(-side * 0.01, -0.005, -0.022), Vector3(0.9, 1.3, 0.9))
	var zs: Array[float] = [-0.026, -0.009, 0.008, 0.024]
	var lens: Array[float] = [0.048, 0.054, 0.05, 0.04]
	for f in 4:
		var base := Vector3(0.0, -0.056, zs[f])
		var l := lens[f]
		var k1 := base + Vector3(0, -l * 0.5, 0) + inward * l * 0.12
		var tip := k1 + Vector3(0, -l * 0.42, 0) + inward * l * 0.38
		var pts: Array[Vector3] = [base, base.lerp(k1, 0.5), k1, k1.lerp(tip, 0.5), tip]
		var r := 0.0088 - f * 0.0006
		_clump(hand, pts, r, r * 0.82, r, sk, base - inward * 0.2 + Vector3(0, 0, zs[f] * 4.0), 8)
		_part(hand, ML.sphere(r * 0.84, 10, 8), sk, tip)
		_part(hand, ML.sphere(r * 1.05, 10, 8), sk, k1)
	var t0 := Vector3(inward.x * 0.012, -0.012, -0.03)
	var t1 := t0 + Vector3(inward.x * 0.012, -0.024, -0.016)
	var t2 := t1 + Vector3(inward.x * 0.012, -0.022, -0.004)
	var tpts: Array[Vector3] = [t0, t0.lerp(t1, 0.5), t1, t1.lerp(t2, 0.5), t2]
	_clump(hand, tpts, 0.011, 0.0085, 0.011, sk, t0 + Vector3(-inward.x * 0.2, 0, 0.1), 8)
	_part(hand, ML.sphere(0.0085, 10, 8), sk, t2)


func _build_flute(m: Dictionary) -> void:
	_flute = Node3D.new()
	_spine.add_child(_flute)
	var wood := _mat(Color(0.58, 0.4, 0.22), 0.45, 0.2)
	var body := _part(_flute, ML.cylinder(0.018, 0.02, 0.46, 12), wood, Vector3.ZERO)
	body.rotation.z = PI * 0.5
	for x in [-0.22, -0.08, 0.2]:
		var ring := _part(_flute, ML.torus(0.017, 0.026), m["gold"], Vector3(x, 0, 0))
		ring.rotation.z = PI * 0.5
	for x in [0.0, 0.05, 0.1, 0.15]:
		_part(_flute, ML.sphere(0.008, 6, 4), _mat(Color(0.1, 0.07, 0.05), 0.9), Vector3(x, 0.017, 0))
	# a small charm hanging from the flute
	_limb(_flute, Vector3(-0.2, -0.02, 0), Vector3(-0.21, -0.09, 0), 0.003, 0.003, 0.0, m["wrap"])
	_part(_flute, ML.note_glyph(0.08), ML.emissive(Color(1.0, 0.8, 0.4), 1.5), Vector3(-0.215, -0.11, 0))
	_flute.transform = FLUTE_STOWED


## The Harp of the Highlands: a small lap harp with seven glowing strings.
func _build_harp(m: Dictionary) -> void:
	_harp = Node3D.new()
	_spine.add_child(_harp)
	var wood := _mat(Color(0.66, 0.45, 0.24), 0.4, 0.25)
	var wood_dark := _mat(Color(0.42, 0.27, 0.14), 0.5)
	var base := Vector3(0, 0.0, -0.05)
	var pillar_top := Vector3(0, 0.5, -0.26)
	var box_lo := Vector3(0, 0.04, -0.03)
	var box_hi := Vector3(0, 0.52, 0.12)
	# soundbox (a tapered diagonal body), pillar and the arched neck
	_limb(_harp, box_lo, box_hi, 0.034, 0.02, 0.0, wood)
	_limb(_harp, base + Vector3(0, 0, -0.22), pillar_top, 0.014, 0.012, 0.0, wood_dark)
	_limb(_harp, box_hi, pillar_top, 0.016, 0.014, 0.05, wood)
	_limb(_harp, base, base + Vector3(0, 0.02, -0.22), 0.02, 0.016, 0.0, wood_dark)
	_part(_harp, ML.sphere(0.022, 10, 8), m["gold"], pillar_top + Vector3(0, 0.02, 0))
	var gem := ML.emissive(Color(0.45, 1.0, 0.85), 2.5)
	_part(_harp, ML.sphere(0.018, 10, 8), gem, box_hi + Vector3(0, 0.03, 0.0))
	# seven strings, rising from the soundbox to the neck
	for k in 7:
		var t := (float(k) + 1.0) / 8.0
		var lo := box_lo.lerp(box_hi, t * 0.92)
		var neck_t := clampf((lo.z - box_hi.z) / (pillar_top.z - box_hi.z), 0.0, 1.0)
		var hi_y := lerpf(box_hi.y, pillar_top.y, neck_t) + sin(neck_t * PI) * 0.05 - 0.012
		var hi := Vector3(0, hi_y, lo.z)
		var col: Color = GameState.NOTE_COLORS[GameState.REGION_SCALES[1][k]]
		var smat := ML.emissive(Color(1.0, 0.93, 0.75).lerp(col, 0.35), 1.6)
		_limb(_harp, lo, hi, 0.0025, 0.0025, 0.0, smat)
	_harp.transform = HARP_STOWED
	_harp.visible = false


## The Violin of the Forgotten Swamp: a dark varnished body with a
## flamed back, ebony fingerboard, a carved scroll, four silver strings and
## a bow with pale horsehair. Built along -Z (scroll end), strings up (+Y).
func _build_violin(m: Dictionary) -> void:
	_violin = Node3D.new()
	_spine.add_child(_violin)
	var varnish := _mat(Color(0.42, 0.16, 0.06), 0.25, 0.3)
	varnish.clearcoat_enabled = true
	varnish.clearcoat = 0.8
	varnish.clearcoat_roughness = 0.15
	var ebony := _mat(Color(0.05, 0.04, 0.035), 0.35)
	var maple := _mat(Color(0.75, 0.55, 0.32), 0.5)
	var silver := _mat(Color(0.85, 0.86, 0.88), 0.2, 0.0, false, 0.9)
	# the body: lower bout, waist and upper bout as soft rounded slabs
	var lower := _part(_violin, CK.ellipsoid(0.1, 0.032, 0.095, 10, 18), varnish, Vector3(0, 0, 0.02))
	lower.scale = Vector3(1, 1, 1)
	_part(_violin, CK.ellipsoid(0.075, 0.03, 0.06, 10, 16), varnish, Vector3(0, 0, -0.08))
	_part(_violin, CK.ellipsoid(0.085, 0.031, 0.075, 10, 18), varnish, Vector3(0, 0, -0.16))
	# ribs: a darker band around the edge
	var rib := _mat(Color(0.3, 0.1, 0.04), 0.35)
	_part(_violin, CK.ellipsoid(0.103, 0.018, 0.098, 8, 18), rib, Vector3(0, -0.005, 0.02))
	_part(_violin, CK.ellipsoid(0.088, 0.018, 0.078, 8, 18), rib, Vector3(0, -0.005, -0.16))
	# f-holes: two thin dark slots
	for side: float in [-1.0, 1.0]:
		var f := _part(_violin, ML.box(Vector3(0.006, 0.004, 0.07)), ebony, Vector3(side * 0.042, 0.03, -0.06))
		f.rotation.y = side * 0.12
	# neck, fingerboard, pegbox and scroll
	_limb(_violin, Vector3(0, 0.02, -0.22), Vector3(0, 0.025, -0.36), 0.014, 0.012, 0.0, maple)
	_limb(_violin, Vector3(0, 0.045, -0.04), Vector3(0, 0.045, -0.36), 0.018, 0.012, 0.0, ebony)
	_limb(_violin, Vector3(0, 0.025, -0.36), Vector3(0, 0.035, -0.43), 0.013, 0.012, 0.0, maple)
	var scroll := _part(_violin, ML.torus(0.008, 0.022), maple, Vector3(0, 0.045, -0.445))
	scroll.rotation.z = PI * 0.5
	for k in 4:
		var peg := _part(_violin, ML.cylinder(0.005, 0.005, 0.07, 6), ebony, Vector3(0, 0.03, -0.37 - k * 0.017))
		peg.rotation.z = PI * 0.5
	# tailpiece, bridge, chinrest
	_limb(_violin, Vector3(0, 0.04, 0.11), Vector3(0, 0.045, 0.04), 0.016, 0.01, 0.0, ebony)
	_part(_violin, ML.box(Vector3(0.05, 0.03, 0.006)), maple, Vector3(0, 0.05, 0.0))
	_part(_violin, CK.ellipsoid(0.045, 0.012, 0.035, 6, 12), ebony, Vector3(0.035, 0.035, 0.09))
	# four strings from the tailpiece over the bridge to the pegs
	for k in 4:
		var x := (k - 1.5) * 0.008
		_limb(_violin, Vector3(x * 1.4, 0.05, 0.05), Vector3(x, 0.066, 0.0), 0.0012, 0.0012, 0.0, silver)
		_limb(_violin, Vector3(x, 0.066, 0.0), Vector3(x * 0.6, 0.05, -0.37), 0.0012, 0.0012, 0.0, silver)
	_violin.transform = VIOLIN_STOWED
	_violin.visible = false
	# the bow: a long stick along +X with a carved frog and a ribbon of hair
	_vbow = Node3D.new()
	_spine.add_child(_vbow)
	var stick := _mat(Color(0.32, 0.14, 0.07), 0.35)
	var hair := _mat(Color(0.95, 0.92, 0.84), 0.8)
	var pts: Array[Vector3] = []
	for i in 9:
		var t := float(i) / 8.0
		pts.append(Vector3(t * 0.72, 0.012 * sin(t * PI) - 0.004 * t, 0))
	_part(_vbow, CK.tube(pts, CK.taper(pts.size(), 0.0065, 0.004), 8), stick, Vector3.ZERO)
	_part(_vbow, ML.box(Vector3(0.05, 0.025, 0.016)), ebony, Vector3(0.03, -0.016, 0))
	_part(_vbow, ML.box(Vector3(0.012, 0.024, 0.012)), m["gold"], Vector3(0.0, -0.012, 0))
	_part(_vbow, ML.box(Vector3(0.67, 0.0015, 0.01)), hair, Vector3(0.375, -0.026, 0))
	_part(_vbow, ML.box(Vector3(0.016, 0.02, 0.01)), stick, Vector3(0.715, -0.014, 0))
	_vbow.transform = VBOW_STOWED
	_vbow.visible = false


## Which instruments are carried and which one is in hand.
func set_instruments(has_harp: bool, active: String) -> void:
	_has_harp = has_harp
	_instrument = active
	_apply_instruments()


func set_violin(has: bool) -> void:
	_has_violin = has
	_apply_instruments()


func set_trumpet(has: bool) -> void:
	_has_trumpet = has
	_apply_instruments()


## Where the trumpet's bell is, in the world (for the note's flash).
func trumpet_bell_global() -> Vector3:
	if _trumpet == null:
		return global_position + Vector3(0, 1.5, 0)
	return _trumpet.to_global(Vector3(0, 0, -0.45))


func _apply_instruments() -> void:
	if _trumpet != null:
		_trumpet.visible = _has_trumpet
	if _harp != null:
		_harp.visible = _has_harp
	if _violin != null:
		_violin.visible = _has_violin
		_vbow.visible = _has_violin


# ================================================================ animation

## speed: horizontal speed in m/s. play: 0..1 how far into the flute pose.
## Double jump: a tucked front flip.
# ---------------------------------------------------------------- skinned limbs
# Arms and legs are single smooth meshes skinned to the joint nodes, so they
# bend at the elbow and knee without seams; the joints are animated as
# before, and their transforms are copied into the skeleton every frame.

func _add_skinned(a: Node3D, b: Node3D, profile: Array, mat: Material, blend_y: float, blend_w: float, girth: float) -> void:
	_skin_specs.append([a, b, profile, mat, blend_y, blend_w, girth])


func _rig_space(n: Node3D) -> Transform3D:
	var xf := n.transform
	var p := n.get_parent() as Node3D
	while p != null and p != _rig:
		xf = p.transform * xf
		p = p.get_parent() as Node3D
	return xf


func _build_skeleton() -> void:
	if _skin_specs.is_empty():
		return
	_skel = Skeleton3D.new()
	_rig.add_child(_skel)
	var order: Array[Node3D] = [_hips, _spine, _hip_l, _knee_l, _hip_r, _knee_r, _sh_l, _el_l, _sh_r, _el_r]
	for n in order:
		var i := _skel.get_bone_count()
		_skel.add_bone("b%d" % i)
		var parent_i := order.find(n.get_parent() as Node3D)
		if parent_i >= 0:
			_skel.set_bone_parent(i, parent_i)
			_skel.set_bone_rest(i, n.transform)
		else:
			_skel.set_bone_rest(i, _rig_space(n))
		_bone_nodes.append(n)
	_skel.reset_bone_poses()
	var skin := _skel.create_skin_from_rest_transforms()
	for spec in _skin_specs:
		var mi := MeshInstance3D.new()
		mi.mesh = _skinned_tube(spec[0], spec[1], spec[2], spec[4], spec[5], spec[6])
		mi.material_override = spec[3]
		_skel.add_child(mi)
		mi.skeleton = NodePath("..")
		mi.skin = skin
	_sync_skeleton()


## A tube along joint `a`'s local Y axis through `profile` (y, radius), its
## upper part weighted to `a` and the lower to `b`, blending around blend_y.
func _skinned_tube(a: Node3D, b: Node3D, profile: Array, blend_y: float, blend_w: float, girth: float) -> ArrayMesh:
	var ia := _bone_nodes.find(a)
	var ib := _bone_nodes.find(b)
	var rest := _rig_space(a)
	var st := SurfaceTool.new()
	st.set_skin_weight_count(SurfaceTool.SKIN_4_WEIGHTS)
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 22
	var n := profile.size()
	for j in n:
		var pr: Vector2 = profile[j]
		var y := pr.x
		var r := pr.y
		var prev: Vector2 = profile[maxi(j - 1, 0)]
		var next: Vector2 = profile[mini(j + 1, n - 1)]
		var slope := (next.y - prev.y) / minf(next.x - prev.x, -0.0001)
		var wb := smoothstep(blend_y + blend_w, blend_y - blend_w, y)
		var sq := lerpf(girth, 1.0, wb)
		for s in segs + 1:
			var ang := float(s) / segs * TAU
			# a touch flatter front-to-back, like a real limb
			var local := Vector3(cos(ang) * r * sq, y, sin(ang) * r * 0.94 * sq)
			var nrm := Vector3(cos(ang), -slope * 0.9, sin(ang)).normalized()
			st.set_bones(PackedInt32Array([ia, ib, 0, 0]))
			st.set_weights(PackedFloat32Array([1.0 - wb, wb, 0.0, 0.0]))
			st.set_normal((rest.basis * nrm).normalized())
			st.set_uv(Vector2(float(s) / segs, float(j) / (n - 1)))
			st.add_vertex(rest * local)
	for j in n - 1:
		for s in segs:
			var i0 := j * (segs + 1) + s
			var i1 := i0 + segs + 1
			st.add_index(i0)
			st.add_index(i1)
			st.add_index(i0 + 1)
			st.add_index(i0 + 1)
			st.add_index(i1)
			st.add_index(i1 + 1)
	var mesh := st.commit()
	mesh.custom_aabb = AABB(Vector3(-1.5, -1.0, -1.5), Vector3(3.0, 3.5, 3.0))
	return mesh


func _sync_skeleton() -> void:
	if _sk != null:
		_sync_seeker()
		return
	if _skel == null:
		return
	for i in _bone_nodes.size():
		var nd := _bone_nodes[i]
		_skel.set_bone_pose_position(i, nd.position)
		_skel.set_bone_pose_rotation(i, nd.quaternion)
		_skel.set_bone_pose_scale(i, nd.scale)


## The player is dashing: the traveler drops into a low, streamlined glide
## (one leg reaching forward, one trailing, arms swept back) instead of
## running the gait at dash speed.
func set_dashing(on: bool) -> void:
	_dash_on = on


func start_flip() -> void:
	_flip_t = 0.0001


func is_flipping() -> bool:
	return _flip_t > 0.0


static func _spring(x: float, v: float, target: float, k: float, damp: float, dt: float) -> Vector2:
	v += (target - x) * k * dt
	v *= exp(-damp * dt)
	return Vector2(x + v * dt, v)


func animate(delta: float, speed: float, on_floor: bool, vel_y: float, play_target: float) -> void:
	if _rig == null or _hips == null or _hip_l == null:
		return
	delta = minf(delta, 0.05)
	_t += delta
	stride_event = false
	_play = move_toward(_play, play_target, delta * 7.0)

	# ---------------------------------------------------------------- air and landing
	if on_floor:
		if not _was_floor and _air_time > 0.18:
			_land = 1.0
			_land_amt = clampf(-_last_vy / 11.0, 0.35, 1.0)
			stride_event = true
		_air_time = 0.0
	else:
		_air_time += delta
		_last_vy = vel_y
	_was_floor = on_floor
	var in_air := not on_floor and _air_time > 0.06
	var air := 1.0 if in_air else 0.0
	_air = move_toward(_air, air, delta * (9.0 if in_air else 12.0))
	_land = maxf(_land - delta * 4.0, 0.0)
	var land := sin(_land * PI * 0.5) * _land_amt   # sharp dip, eases back up

	# ---------------------------------------------------------------- gait
	var move := clampf(speed / 5.0, 0.0, 1.8)
	var run := smoothstep(0.85, 1.35, move)
	# step rate follows ground speed, so planted feet don't slide
	var cadence := maxf(speed, 0.6) / lerpf(2.35, 3.0, run) * TAU
	_dash = move_toward(_dash, 1.0 if _dash_on else 0.0, delta * (14.0 if _dash_on else 6.0))
	var prev_phase := _phase
	if move > 0.05:
		_phase += delta * cadence * (1.0 - _dash)
	var gait := clampf(move * 1.6, 0.0, 1.0) * (1.0 - _air)
	if gait > 0.2 and floori(prev_phase / PI) != floori(_phase / PI):
		stride_event = true

	# idle: weight shift and breathing
	var idle := (1.0 - clampf(move * 3.0, 0.0, 1.0)) * (1.0 - _air)
	if idle > 0.9 and _play < 0.1:
		_idle_t += delta
	else:
		_idle_t = 0.0
		_fidget = -1
	var shift := sin(_t * 0.55)
	var breathe := sin(_t * 1.8)

	# fidgets: adjust the hat, stretch, or look around and tap a foot
	if _idle_t > _fidget_next and _fidget < 0:
		_fidget = randi() % 3
		_fidget_t = 0.0
	var fid := 0.0
	if _fidget >= 0:
		_fidget_t += delta
		var durs: Array[float] = [2.0, 2.6, 2.4]
		var dur: float = durs[_fidget]
		fid = sin(clampf(_fidget_t / dur, 0.0, 1.0) * PI)
		fid = fid * fid * (3.0 - 2.0 * fid)
		if _fidget_t >= dur:
			_fidget = -1
			_idle_t = 0.0
			_fidget_next = randf_range(6.0, 10.0)
	var fk := _fidget

	# ---------------------------------------------------------------- legs: a planted, rolling gait
	# Each leg spends part of its cycle on the ground (stance: heel strike,
	# roll over a flat foot, push off the toes) and the rest swinging through
	# (knee folds, toes clear, the leg reaches out for the next step). The
	# hips then sit exactly as high as the planted leg allows.
	var stance := lerpf(0.6, 0.36, run)
	var reach := lerpf(0.5, 0.68, run)
	var walk_blend := clampf(move * 1.6, 0.0, 1.0)
	var legs := [[_hip_l, _knee_l, _ankle_l, 0.0, -1.0], [_hip_r, _knee_r, _ankle_r, 0.5, 1.0]]
	var drops: Array[float] = []
	var planted: Array[bool] = []
	var leg_hip: Array[float] = []
	for L in legs:
		var hip: Node3D = L[0]
		var knee: Node3D = L[1]
		var ankle: Node3D = L[2]
		var sd: float = L[4]
		var u := fposmod(_phase / TAU + float(L[3]), 1.0)
		var g := _gait_pose(u, stance, reach, run)
		var on_ground := u < stance
		# idle: one hip loaded, the other knee soft
		var wload := shift * sd
		var i_hip := 0.04 - 0.05 * maxf(0.0, wload)
		var i_knee := -0.06 - 0.16 * maxf(0.0, wload)
		var i_ank := -(i_hip + i_knee)
		if fk == 2 and sd > 0.0:
			# foot tap on the right
			i_hip += 0.15 * fid
			i_knee += -0.3 * fid * (0.5 + 0.5 * sin(_t * 14.0))
			i_ank = -(i_hip + i_knee) + 0.35 * fid * maxf(0.0, sin(_t * 14.0))
		var hx := lerpf(i_hip, g.x, walk_blend)
		var kx := lerpf(i_knee, g.y, walk_blend)
		var ax := lerpf(i_ank, g.z, walk_blend)
		# air: rising = one knee driven up, falling = legs reaching down
		var rise := smoothstep(-2.0, 3.0, vel_y)
		var a_hip := lerpf(0.25 if sd < 0.0 else 0.05, 0.95 if sd < 0.0 else -0.25, rise)
		var a_knee := lerpf(-0.35 if sd < 0.0 else -0.2, -1.4 if sd < 0.0 else -0.45, rise)
		var a_ank := lerpf(-0.35, -0.55, rise)
		hx = lerpf(hx, a_hip, _air)
		kx = lerpf(kx, a_knee, _air)
		ax = lerpf(ax, a_ank, _air)
		# landing squash, feet flat
		hx += 0.55 * land
		kx -= 1.05 * land
		ax += 0.5 * land
		# dash: the left leg reaches forward, the right trails behind
		if _dash > 0.0:
			hx = lerpf(hx, 0.5 if sd < 0.0 else -0.6, _dash)
			kx = lerpf(kx, -0.45 if sd < 0.0 else -0.95, _dash)
			ax = lerpf(ax, -0.2 if sd < 0.0 else 0.35, _dash)
		# legs swing straight forward and back: no sideways kick
		hip.rotation = Vector3(hx, 0.0, (0.04 if sd > 0.0 else -0.04) * idle - sd * 0.05 * _air)
		knee.rotation.x = kx
		if ankle != null:
			ankle.rotation.x = ax
		# how far this leg's foot sits above where it would at rest
		var thigh := _thigh_len
		var shin := _shin_len
		drops.append((thigh + shin) - (thigh * cos(hx) + shin * cos(hx + kx)))
		planted.append(on_ground)
		leg_hip.append(hx)

	# ---------------------------------------------------------------- hips and spine
	var want_drop := INF
	for i in 2:
		if planted[i]:
			want_drop = minf(want_drop, drops[i])
	if want_drop == INF:
		# both feet off the ground mid-stride (running): float a touch higher
		want_drop = minf(drops[0], drops[1]) - 0.035 * run
	want_drop *= gait
	_hips_drop = lerpf(_hips_drop, want_drop, clampf(delta * 22.0, 0.0, 1.0))
	var hips_y := _hip_base - _hips_drop + breathe * 0.004 * idle - 0.16 * land
	hips_y -= 0.012 * absf(shift) * idle
	if fk == 1:
		hips_y += 0.03 * fid   # rise onto the toes for the stretch
	_hip_vel = (hips_y - _prev_hips_y) / maxf(delta, 0.001)
	_prev_hips_y = hips_y
	# the pelvis turns with the forward leg and drops a little on the swing side
	# only a little pelvis turn and side-to-side sway: much more and the legs
	# and arms swing out in arcs instead of straight forward and back
	var twist := (leg_hip[1] - leg_hip[0]) * lerpf(0.07, 0.06, run) * gait * (1.0 - _dash)
	var sway := sin(_phase) * lerpf(0.006, 0.003, run) * gait * (1.0 - _dash)
	_hips.position = Vector3(shift * 0.018 * idle + sway, hips_y, 0.0)
	_hips.rotation = Vector3(0.0, -twist, -shift * 0.045 * idle + sin(_phase) * 0.015 * gait * (1.0 - _dash))
	var lean_target := 0.06 * gait + 0.2 * run * gait + 0.25 * land - 0.12 * _air * smoothstep(0.0, 4.0, vel_y) + 0.3 * _dash
	if fk == 1:
		lean_target -= 0.22 * fid
	_lean = lerpf(_lean, lean_target, delta * 6.0)
	# shoulders counter-rotate against the hips
	_spine.rotation = Vector3(-_lean, twist * 1.3, shift * 0.03 * idle - sin(_phase) * 0.01 * gait)
	var br := breathe * 0.012 * (1.0 - gait * 0.6)
	_spine.scale = Vector3(1.0 + br, 1.0 + br * 0.5, 1.0 + br)
	var sl := -leg_hip[0] / maxf(reach, 0.01)

	# ---------------------------------------------------------------- head and eyes
	_look_timer -= delta
	if _look_timer <= 0.0:
		_look_timer = randf_range(1.5, 4.0)
		_look_target = Vector2(randf_range(-0.5, 0.5), randf_range(-0.12, 0.18)) * idle
	if fk == 2:
		_look_target = Vector2(sin(_t * 1.3) * 0.6, 0.05)
	_look = _look.lerp(_look_target * (1.0 - _play), delta * 3.0)
	_head.rotation.x = _lean * 0.7 - breathe * 0.02 * idle + 0.08 * _play + _look.y - 0.15 * land + 0.18 * _air * smoothstep(0.0, -6.0, vel_y)
	_head.rotation.y = -twist * 1.3 + _look.x
	_head.rotation.z = -shift * 0.04 * idle + (0.12 * fid if fk == 0 else 0.0)

	# ---------------------------------------------------------------- arms
	var arm_amp := lerpf(0.75, 1.25, run)
	var l_swing := leg_hip[1] * arm_amp * gait
	var r_swing := leg_hip[0] * arm_amp * gait
	var el_base := lerpf(0.28, 1.45, run) * gait + 0.18 * idle
	var l_x := l_swing + 0.05 * idle + breathe * 0.02 * idle + 0.08 * run * gait
	var r_x := r_swing + 0.05 * idle - breathe * 0.02 * idle + 0.08 * run * gait
	# arms stay close to the body and swing straight forward and back
	var l_z := -0.07 - 0.05 * idle
	var r_z := 0.07 + 0.05 * idle
	# the elbow closes as the arm drives forward and opens as it swings back
	var l_el := el_base + maxf(0.0, l_swing) * lerpf(0.5, 0.35, run) - maxf(0.0, -l_swing) * 0.25 * run
	var r_el := el_base + maxf(0.0, r_swing) * lerpf(0.5, 0.35, run) - maxf(0.0, -r_swing) * 0.25 * run
	# air: arms thrown up when rising, out for balance when falling
	var rise_a := smoothstep(-2.0, 3.0, vel_y)
	l_x = lerpf(l_x, lerpf(0.3, 1.9, rise_a), _air)
	r_x = lerpf(r_x, lerpf(0.3, 0.5, rise_a), _air)
	l_z = lerpf(l_z, lerpf(-1.05, -0.25, rise_a), _air)
	r_z = lerpf(r_z, lerpf(1.05, 0.55, rise_a), _air)
	l_el = lerpf(l_el, lerpf(0.4, 0.5, rise_a), _air)
	r_el = lerpf(r_el, lerpf(0.4, 0.9, rise_a), _air)
	if _air > 0.5 and vel_y < -1.0:
		# a little windmilling on the way down
		l_x += sin(_t * 9.0) * 0.15
		r_x += cos(_t * 9.0) * 0.15
	# dash: arms swept back along the body
	if _dash > 0.0:
		l_x = lerpf(l_x, -0.8, _dash)
		r_x = lerpf(r_x, -0.8, _dash)
		l_z = lerpf(l_z, -0.18, _dash)
		r_z = lerpf(r_z, 0.18, _dash)
		l_el = lerpf(l_el, 0.25, _dash)
		r_el = lerpf(r_el, 0.25, _dash)
	# landing: arms swing forward to absorb it
	l_x += 0.5 * land
	r_x += 0.5 * land
	l_el += 0.4 * land
	r_el += 0.4 * land
	# fidgets
	match fk:
		0:  # straighten the hat brim with the right hand
			r_x = lerpf(r_x, 2.55, fid)
			r_z = lerpf(r_z, 0.55, fid)
			r_el = lerpf(r_el, 1.7 + sin(_t * 7.0) * 0.08, fid)
		1:  # big stretch, arms overhead
			l_x = lerpf(l_x, 2.95, fid)
			r_x = lerpf(r_x, 2.95, fid)
			l_z = lerpf(l_z, -0.25, fid)
			r_z = lerpf(r_z, 0.25, fid)
			l_el = lerpf(l_el, 0.15, fid)
			r_el = lerpf(r_el, 0.15, fid)
		2:  # thumbs hooked in the pack straps
			l_x = lerpf(l_x, 0.12, fid)
			r_x = lerpf(r_x, 0.12, fid)
			l_el = lerpf(l_el, 1.45, fid)
			r_el = lerpf(r_el, 1.45, fid)
			l_z = lerpf(l_z, 0.15, fid)
			r_z = lerpf(r_z, -0.15, fid)

	# ---------------------------------------------------------------- front flip (double jump)
	var flip := 0.0
	var tuck := 0.0
	if _flip_t > 0.0:
		_flip_t += delta
		var f := clampf(_flip_t / FLIP_TIME, 0.0, 1.0)
		flip = f * f * (3.0 - 2.0 * f)
		tuck = sin(f * PI)
		if f >= 1.0:
			_flip_t = 0.0
			flip = 0.0
			tuck = 0.0
	if tuck > 0.0:
		var tk := clampf(tuck * 1.6, 0.0, 1.0)
		_hip_l.rotation.x = lerpf(_hip_l.rotation.x, 1.75, tk)
		_hip_r.rotation.x = lerpf(_hip_r.rotation.x, 1.65, tk)
		_knee_l.rotation.x = lerpf(_knee_l.rotation.x, -2.3, tk)
		_knee_r.rotation.x = lerpf(_knee_r.rotation.x, -2.25, tk)
		if _ankle_l != null:
			_ankle_l.rotation.x = lerpf(_ankle_l.rotation.x, -0.6, tk)
			_ankle_r.rotation.x = lerpf(_ankle_r.rotation.x, -0.6, tk)
		_spine.rotation.x = lerpf(_spine.rotation.x, 0.35, tk)
		_head.rotation.x = lerpf(_head.rotation.x, 0.45, tk)
		l_x = lerpf(l_x, 0.85, tk)
		r_x = lerpf(r_x, 0.85, tk)
		l_z = lerpf(l_z, 0.1, tk)
		r_z = lerpf(r_z, -0.1, tk)
		l_el = lerpf(l_el, 1.7, tk)
		r_el = lerpf(r_el, 1.7, tk)
	# rotate the whole rig forward around the body's centre
	var centre := Vector3(0, (_hip_base - 0.12) * _rig_scale.y, 0)
	var rb := Basis(Vector3.RIGHT, -flip * TAU)
	_rig.transform = Transform3D(rb * Basis.from_scale(_rig_scale), centre - rb * centre)

	# ---------------------------------------------------------------- instruments (override the arms)
	var harp_on := _instrument == "harp" and _has_harp
	var violin_on := _instrument == "violin" and _has_violin
	var trumpet_on := _instrument == "trumpet" and _has_trumpet and _trumpet != null
	if _trumpet != null:
		_trumpet.transform = TRUMPET_STOWED
	if trumpet_on:
		# trumpet to the lips, bell forward: the left hand cradles the
		# valve casing, the right hand's fingers work the valves
		_sh_l.rotation = Vector3(lerpf(l_x, 1.3, _play), lerpf(0.0, -0.35, _play), lerpf(l_z, -0.1, _play))
		_sh_r.rotation = Vector3(lerpf(r_x, 1.2, _play), lerpf(0.0, 0.3, _play), lerpf(r_z, 0.3, _play))
		_el_l.rotation = Vector3(lerpf(l_el, 1.5, _play), lerpf(0.0, 0.3, _play), 0.0)
		_el_r.rotation = Vector3(lerpf(r_el, 1.5, _play), 0.0, lerpf(0.0, 0.3, _play))
		_flute.transform = FLUTE_STOWED
		if _harp != null:
			_harp.transform = HARP_STOWED
		if _violin != null:
			_violin.transform = VIOLIN_STOWED
			_vbow.transform = VBOW_STOWED
		_trumpet.transform = TRUMPET_STOWED.interpolate_with(TRUMPET_PLAYING, _play)
		if _play > 0.01:
			var press := sin(_t * 21.0) * 0.006 if _play > 0.5 else 0.0
			_arm_ik(_sh_l, _el_l, _trumpet.transform * Vector3(-0.025, -0.045, -0.16), Vector3(-0.3, 0.15, -0.12), _play)
			_arm_ik(_sh_r, _el_r, _trumpet.transform * Vector3(0.02, 0.05 - press, -0.135), Vector3(0.32, 0.2, -0.06), _play)
	elif violin_on:
		# violin under the chin; the left hand on the neck, the right arm bows
		var saw := sin(_t * 3.4) if _play > 0.4 else 0.0
		_sh_l.rotation = Vector3(lerpf(l_x, 1.35, _play), lerpf(0.0, -0.85, _play), lerpf(l_z, -0.2, _play))
		_el_l.rotation = Vector3(lerpf(l_el, 0.75, _play), lerpf(0.0, 0.55, _play), 0.0)
		_sh_r.rotation = Vector3(lerpf(r_x, 0.9 + saw * 0.12, _play), lerpf(0.0, 0.35, _play), lerpf(r_z, 0.55 + saw * 0.1, _play))
		_el_r.rotation = Vector3(lerpf(r_el, 1.35 - saw * 0.35, _play), 0.0, lerpf(0.0, 0.2, _play))
		_flute.transform = FLUTE_STOWED
		if _harp != null:
			_harp.transform = HARP_STOWED
		_violin.transform = VIOLIN_STOWED.interpolate_with(VIOLIN_PLAYING, _play)
		# the bow crosses the strings near the bridge and saws along its length
		var vb := VIOLIN_PLAYING.basis
		var bridge := VIOLIN_PLAYING * Vector3(0, 0.07, 0.0)
		var across := (vb * Vector3(1, 0, 0.25)).normalized()
		var bow_up := (vb * Vector3(0, 1, 0)).normalized()
		var bow_basis := Basis(-across, bow_up, (-across).cross(bow_up)).orthonormalized()
		var play_bow := Transform3D(bow_basis, bridge + across * (0.36 + saw * 0.2))
		_vbow.transform = VBOW_STOWED.interpolate_with(play_bow, _play)
		if _play > 0.01:
			_arm_ik(_sh_l, _el_l, _violin.transform * Vector3(0.0, -0.012, -0.3), Vector3(-0.2, 0.25, -0.25), _play)
			_arm_ik(_sh_r, _el_r, _vbow.transform * Vector3(0.02, -0.012, 0.0), Vector3(0.34, 0.3, 0.0), _play)
	elif harp_on:
		# cradle the harp in the left arm and pluck with the right hand
		_sh_l.rotation = Vector3(lerpf(l_x, 0.95, _play), lerpf(0.0, -0.35, _play), lerpf(l_z, -0.05, _play))
		_sh_r.rotation = Vector3(lerpf(r_x, 0.85, _play), lerpf(0.0, 0.55, _play), lerpf(r_z, 0.3, _play))
		_el_l.rotation = Vector3(lerpf(l_el, 1.15, _play), lerpf(0.0, 0.5, _play), 0.0)
		_el_r.rotation = Vector3(lerpf(r_el, 1.2, _play), 0.0, lerpf(0.0, 0.2, _play))
		if _play > 0.4:
			_el_r.rotation.y += sin(_t * 26.0) * 0.12 * _play
			_sh_r.rotation.x += sin(_t * 13.0) * 0.05 * _play
		_flute.transform = FLUTE_STOWED
		_harp.transform = HARP_STOWED.interpolate_with(HARP_PLAYING, _play)
		if _violin != null:
			_violin.transform = VIOLIN_STOWED
			_vbow.transform = VBOW_STOWED
		if _play > 0.01:
			var pluck := Vector3(0.0, sin(_t * 13.0) * 0.03, 0.0) if _play > 0.4 else Vector3.ZERO
			_arm_ik(_sh_l, _el_l, _harp.transform * Vector3(-0.03, 0.32, -0.24), Vector3(-0.22, 0.12, -0.16), _play)
			_arm_ik(_sh_r, _el_r, _harp.transform * (Vector3(0.05, 0.27, -0.07) + pluck), Vector3(0.24, 0.12, -0.04), _play)
	else:
		_sh_l.rotation = Vector3(lerpf(l_x, 1.25, _play), lerpf(0.0, -0.55, _play), lerpf(l_z, -0.15, _play))
		_sh_r.rotation = Vector3(lerpf(r_x, 1.05, _play), lerpf(0.0, 0.1, _play), lerpf(r_z, 0.45, _play))
		_el_l.rotation = Vector3(lerpf(l_el, 1.35, _play), lerpf(0.0, 0.3, _play), 0.0)
		_el_r.rotation = Vector3(lerpf(r_el, 1.45, _play), 0.0, lerpf(0.0, 0.3, _play))
		if _play > 0.5:
			_el_r.rotation.x += sin(_t * 22.0) * 0.03
			_el_l.rotation.x += cos(_t * 19.0) * 0.03
		_flute.transform = FLUTE_STOWED.interpolate_with(FLUTE_PLAYING, _play)
		if _harp != null:
			_harp.transform = HARP_STOWED
		if _violin != null:
			_violin.transform = VIOLIN_STOWED
			_vbow.transform = VBOW_STOWED
		if _play > 0.01:
			var fing := sin(_t * 19.0) * 0.004 if _play > 0.5 else 0.0
			_arm_ik(_sh_l, _el_l, _flute.transform * Vector3(-0.05, -0.028 + fing, 0.0), Vector3(-0.04, 0.25, -0.24), _play)
			_arm_ik(_sh_r, _el_r, _flute.transform * Vector3(0.11, -0.028 - fing, 0.0), Vector3(0.32, 0.25, -0.08), _play)

	# ---------------------------------------------------------------- secondary motion
	var trail := clampf(speed * 0.12 + _air * 0.4, 0.0, 1.0)
	if _scarf_tail != null:
		_scarf_tail.rotation.x = -0.15 - trail * 0.9 + sin(_t * 6.0) * 0.08 * (0.3 + trail)
		_scarf_tail.rotation.z = sin(_t * 4.3) * 0.12 * trail
	if _cape != null:
		_cape.rotation.x = -0.05 - trail * 0.55 + sin(_t * 3.1) * 0.03 * (0.4 + trail) + _lean * 0.8
	if _hair_trail != null:
		_hair_trail.rotation.x = -0.05 - trail * 0.45 + sin(_t * 5.0) * 0.04 - _hip_vel * 0.03
		_hair_trail.rotation.z = sl * 0.1 * gait
	# hat: the brim bobs against the body's bounce; the tip flops behind
	if _hat != null:
		var hs := _spring(_hat_x, _hat_v, clampf(-_hip_vel * 0.05, -0.12, 0.12), 160.0, 12.0, delta)
		_hat_x = hs.x
		_hat_v = hs.y
		_hat.rotation.x = 0.1 + _hat_x + (0.15 * fid if fk == 0 else 0.0)
		_hat.rotation.z = (-0.08 * fid if fk == 0 else 0.0)
	if _hat_tip != null:
		var tx := _spring(_tip.x, _tip_v.x, 0.3 + speed * 0.04 + _air * 0.25 * signf(-vel_y) + _hip_vel * 0.08, 90.0, 6.0, delta)
		var tz := _spring(_tip.y, _tip_v.y, sl * 0.12 * gait + sin(_t * 1.3) * 0.05 * idle, 80.0, 6.0, delta)
		_tip = Vector2(tx.x, tz.x)
		_tip_v = Vector2(tx.y, tz.y)
		_hat_tip.rotation = Vector3(clampf(_tip.x, -0.4, 0.7), 0.0, clampf(_tip.y, -0.5, 0.5))
	# fox tail: lazy swish at rest, streams out when running, lifts in the air
	if _tail != null:
		var t_up := -0.08 * idle + 0.22 * clampf(speed * 0.15, 0.0, 1.0) + (-0.4 if vel_y < 0.0 else 0.3) * _air + 0.35 * land
		var t_side := sin(_t * 1.7) * 0.35 * idle + sl * 0.3 * gait
		var ty := _spring(_tail_a.x, _tail_v.x, t_up, 60.0, 7.0, delta)
		var tw := _spring(_tail_a.y, _tail_v.y, t_side, 50.0, 6.0, delta)
		_tail_a = Vector2(ty.x, tw.x)
		_tail_v = Vector2(ty.y, tw.y)
		_tail.rotation = Vector3(_tail_a.x, _tail_a.y, 0.0)
		if _tail_tip != null:
			_tail_tip.rotation = Vector3(_tail_a.x * 0.7 - 0.08 * sin(_t * 2.3) * idle, _tail_a.y * 0.9, 0.0)
	# the pack lags the body's bounce a touch
	if _pack != null:
		var ps := _spring(_pack_y, _pack_vy, 0.0, 220.0, 14.0, delta)
		_pack_vy = ps.y - _hip_vel * delta * 2.5
		_pack_y = clampf(ps.x, -0.025, 0.025)
		_pack.position = _pack_base + Vector3(0, _pack_y, 0)
		_pack.rotation.x = -_pack_y * 2.0

	# the Seeker's scarf tail and long back panels lag behind and swing
	if _scarf_node != null:
		var sx := _spring(_sc_a.x, _sc_v.x, -0.08 - trail * 0.55 - _lean * 0.4 + sin(_t * 5.3) * 0.05 * (0.25 + trail) + _hip_vel * 0.04, 70.0, 7.0, delta)
		var sz := _spring(_sc_a.y, _sc_v.y, sin(_t * 3.7) * 0.08 * trail + sl * 0.06 * gait, 60.0, 6.0, delta)
		_sc_a = Vector2(clampf(sx.x, -1.2, 0.3), clampf(sz.x, -0.4, 0.4))
		_sc_v = Vector2(sx.y, sz.y)
		_scarf_node.rotation = Vector3(_sc_a.x, 0.0, _sc_a.y)
	if _skirt_node != null:
		var sb := _spring(_sb_a, _sb_v, -trail * 0.32 - 0.25 * _air * smoothstep(0.0, -6.0, vel_y) + sin(_t * 4.1) * 0.03 * trail, 90.0, 9.0, delta)
		_sb_a = clampf(sb.x, -0.7, 0.15)
		_sb_v = sb.y
		_skirt_node.rotation.x = _sb_a

	# blinking
	_blink_t -= delta
	if _blink_t <= 0.0:
		_blink_t = randf_range(2.0, 5.0)
		_blink = 1.0
	_blink = maxf(_blink - delta * 9.0, 0.0)
	var open := 1.0 - sin(_blink * PI) * 0.92
	if fk == 1:
		open = lerpf(open, 0.15, fid)   # eyes squeeze shut in the stretch
	for e in _eyes:
		e.scale = Vector3(1.0, open, 1.0)
	_sync_skeleton()


## One leg's pose (hip, knee, ankle angles) at point u (0..1) of its stride.
## Stance runs from heel strike (u = 0) to toe-off (u = stance).
func _gait_pose(u: float, stance: float, reach: float, run: float) -> Vector3:
	var hip := 0.0
	var knee := 0.0
	var foot := 0.0     # the foot's angle to the ground (+ = toes up)
	if u < stance:
		var s := u / stance
		# the planted leg sweeps back under the body
		hip = lerpf(reach, -reach * 0.85, s)
		# a soft knee just after the heel lands, then straight; a deep cushion when running
		knee = -sin(clampf(s / 0.7, 0.0, 1.0) * PI) * lerpf(0.2, 0.62, run) - 0.05
		# heel strike (toes up) -> flat -> rolling up onto the toes
		foot = lerpf(0.28, 0.05, run) * (1.0 - smoothstep(0.0, 0.18, s)) - smoothstep(0.62, 1.0, s) * lerpf(0.55, 0.85, run)
	else:
		var s := (u - stance) / (1.0 - stance)
		var e := s * s * (3.0 - 2.0 * s)
		# the swing leg drives forward; running, the knee lifts high first
		hip = lerpf(-reach * 0.85, reach, e) + sin(s * PI) * lerpf(0.08, 0.45, run)
		# the knee folds (a heel-kick when running) then reaches out straight
		var fold := sin(clampf(s / 0.85, 0.0, 1.0) * PI)
		knee = -pow(fold, 0.85) * lerpf(1.0, 2.05, run) - 0.05
		# toes lift to clear the ground, then the heel leads into the next step
		foot = lerpf(-0.6, 0.25, smoothstep(0.0, 0.55, s)) * lerpf(1.0, 0.7, run)
	var ankle := foot - (hip + knee)
	return Vector3(hip, knee, ankle)


func flute_tip_global() -> Vector3:
	if _flute == null:
		return global_position + Vector3(0, 1.5, 0)
	return _flute.to_global(Vector3(0.25, 0, 0))


# ================================================================ the human body
# The Traveler is a real-proportioned human now: one smooth skinned body
# (from a sculpted base mesh, see human_body.gd) whose joints are the same
# rig nodes the animation always drove. Clothes are painted onto the body by
# region and finished with hems, cuffs and a belt; the face, hair and
# accessories ride on the head.

func _build_human(c: Dictionary, m: Dictionary, _skin_c: Color, hair: Color, eye: Color, scarf: Color, mark_col: Color, height: float, bw: float) -> void:
	_body = 1 if _masc else 0
	var J := HB.joints(_body)
	_rig = Node3D.new()
	var girth := lerpf(1.0, bw, 0.6)
	_rig_scale = Vector3(girth * height, height, girth * height)
	_rig.scale = _rig_scale
	add_child(_rig)
	var jh: Vector3 = J["hips"]
	var js: Vector3 = J["spine"]
	# a little higher than the bare body so the boot soles (which stand off
	# the skin) rest on the ground rather than in it
	_hip_base = jh.y + 0.013
	_hips = Node3D.new()
	_hips.position = jh
	_rig.add_child(_hips)
	_spine = Node3D.new()
	_spine.position = js - jh
	_hips.add_child(_spine)
	_head = Node3D.new()
	_head.position = (J["head"] as Vector3) - js
	_head.scale = Vector3.ONE * (1.0 + (_head_size - 1.0) * 0.25)
	_spine.add_child(_head)
	for s in ["l", "r"]:
		var hip := Node3D.new()
		hip.position = (J["hip_" + s] as Vector3) - jh
		_hips.add_child(hip)
		var knee := Node3D.new()
		knee.position = (J["knee_" + s] as Vector3) - (J["hip_" + s] as Vector3)
		hip.add_child(knee)
		var ankle := Node3D.new()
		ankle.position = (J["ankle_" + s] as Vector3) - (J["knee_" + s] as Vector3)
		knee.add_child(ankle)
		var sh := Node3D.new()
		sh.position = (J["sh_" + s] as Vector3) - js
		_spine.add_child(sh)
		var el := Node3D.new()
		el.position = (J["el_" + s] as Vector3) - (J["sh_" + s] as Vector3)
		sh.add_child(el)
		if s == "l":
			_hip_l = hip
			_knee_l = knee
			_ankle_l = ankle
			_sh_l = sh
			_el_l = el
		else:
			_hip_r = hip
			_knee_r = knee
			_ankle_r = ankle
			_sh_r = sh
			_el_r = el
	_thigh_len = ((J["knee_l"] as Vector3) - (J["hip_l"] as Vector3)).length()
	_shin_len = ((J["ankle_l"] as Vector3) - (J["knee_l"] as Vector3)).length()

	# the skeleton: one bone per rig joint, in the body data's order
	_skel = Skeleton3D.new()
	_rig.add_child(_skel)
	var order: Array[Node3D] = [_hips, _spine, _head, _hip_l, _knee_l, _ankle_l, _hip_r, _knee_r, _ankle_r, _sh_l, _el_l, _sh_r, _el_r]
	for n in order:
		var i := _skel.get_bone_count()
		_skel.add_bone("b%d" % i)
		var parent_i := order.find(n.get_parent() as Node3D)
		if parent_i >= 0:
			_skel.set_bone_parent(i, parent_i)
			_skel.set_bone_rest(i, Transform3D(Basis(), n.position))
		else:
			_skel.set_bone_rest(i, Transform3D(Basis(), _rig_space(n).origin))
		_bone_nodes.append(n)
	_skel.reset_bone_poses()
	var skin_res := _skel.create_skin_from_rest_transforms()
	var body := MeshInstance3D.new()
	body.mesh = HB.body_mesh(_body, _outfit_zones(m))
	body.name = "Body"
	_skel.add_child(body)
	body.skeleton = NodePath("..")
	body.skin = skin_res

	_build_trim(m, J)
	_build_human_face(c, m, eye, hair, mark_col)
	var acc := int(c.get("accessory", 0))
	_build_human_hair(int(c.get("hair_style", 0)), m, acc == 4)
	_build_human_accessory(acc, m, scarf, mark_col)
	_build_human_cloak(int(c.get("cloak", 0)), m, J)
	_sync_skeleton()


## Which material each region of the body wears.
func _outfit_zones(m: Dictionary) -> Dictionary:
	var skin_m := [m["skin"], 0.0]
	var shirt := [m["tunic"], 0.007]
	var pants := [m["pants"], 0.006]
	var boots := [m["leather"], 0.011]
	if _explorer:
		# short sleeves, shorts, bare knees, socks and hiking boots
		return {"head": skin_m, "neck": skin_m, "hand": skin_m, "forearm": skin_m, "upperarm_lo": skin_m,
			"upperarm_hi": shirt, "chest": shirt, "belly": shirt, "pelvis": pants, "thigh_hi": pants,
			"thigh_lo": skin_m, "shin_hi": [m["socks"], 0.004], "shin_lo": boots, "foot": boots, "*": skin_m}
	# a long-sleeved tunic, trousers tucked into tall boots
	return {"head": skin_m, "neck": skin_m, "hand": skin_m, "forearm": shirt, "upperarm_lo": shirt,
		"upperarm_hi": shirt, "chest": shirt, "belly": shirt, "pelvis": pants, "thigh_hi": pants,
		"thigh_lo": pants, "shin_hi": pants, "shin_lo": boots, "foot": boots, "*": skin_m}


## A band round the body at one of its measured cross-sections, riding on
## the joint `node` (whose rest position is `at`).
func _band(node: Node3D, at: Vector3, ring_name: String, mat: Material, off: float, h: float) -> MeshInstance3D:
	var r := HB.ring(ring_name, _body)
	var tube := 0.06
	var mi := _part(node, ML.torus(1.0 - tube * 2.0, 1.0), mat, (r["c"] as Vector3) - at,
		Vector3(float(r["rx"]) + off, h / (tube * 2.0), float(r["rz"]) + off))
	return mi


func _build_trim(m: Dictionary, J: Dictionary) -> void:
	var jh: Vector3 = J["hips"]
	var js: Vector3 = J["spine"]
	# a leather belt with a brass buckle
	var belt := HB.ring("belt", _body)
	_band(_hips, jh, "belt", m["band"], 0.012, 0.034)
	var bc: Vector3 = belt["c"]
	_part(_hips, _round_box(Vector3(0.034, 0.03, 0.008), 0.3, 12, 6), m["brass"], Vector3(bc.x, bc.y, bc.z - float(belt["rz"]) - 0.014) - jh)
	# collar
	_band(_spine, js, "collar", m["tunic_shade"] if _explorer else m["trim"], 0.008, 0.022)
	for s in ["l", "r"]:
		var sh: Node3D = _sh_l if s == "l" else _sh_r
		var el: Node3D = _el_l if s == "l" else _el_r
		var hip: Node3D = _hip_l if s == "l" else _hip_r
		var knee: Node3D = _knee_l if s == "l" else _knee_r
		var j_sh: Vector3 = J["sh_" + s]
		var j_el: Vector3 = J["el_" + s]
		var j_hip: Vector3 = J["hip_" + s]
		var j_knee: Vector3 = J["knee_" + s]
		_band(knee, j_knee, "boot_" + s, m["leather_dark"], 0.016, 0.034)
		if _explorer:
			_band(sh, j_sh, "sleeve_" + s, m["tunic_shade"], 0.011, 0.026)
			_band(hip, j_hip, "hem_" + s, m["pants_shade"], 0.01, 0.026)
			_band(knee, j_knee, "knee_" + s, m["socks"], 0.006, 0.018)
		else:
			_band(el, j_el, "cuff_" + s, m["trim"], 0.01, 0.022)


func _build_human_face(c: Dictionary, m: Dictionary, eye: Color, hair: Color, mark_col: Color) -> void:
	var h := _head
	# features sized and outlined to read from the game camera, not just up close
	var sclera := _mat(Color(0.96, 0.95, 0.92), 0.2)
	var iris_m := _mat(eye, 0.15)
	var ring_m := _mat(eye.darkened(0.65), 0.3)
	var pupil := _mat(Color(0.015, 0.015, 0.02), 0.1)
	var shine := ML.emissive(Color(1, 1, 1), 1.2)
	# brows and lashes are always dark enough to show, even with pale hair
	var dark_hair := hair.darkened(0.45)
	if dark_hair.get_luminance() > 0.32:
		dark_hair = dark_hair.lerp(Color(0.3, 0.26, 0.24), 0.65)
	var brow_m := _mat(dark_hair, 0.85)
	var line_m := _mat(Color(0.06, 0.04, 0.035), 0.6)
	var skin_c: Color = (m["skin"] as ShaderMaterial).get_shader_parameter("skin_color")
	var shade_m := _skin(skin_c.darkened(0.22), 0.9)
	var shape := int(c.get("eye_shape", 0))
	var esx: float = [1.0, 1.14, 1.06][clampi(shape, 0, 2)]
	for side in [-1.0, 1.0]:
		var e := Node3D.new()
		e.position = Vector3(side * 0.0355, 0.1, -0.0785)
		h.add_child(e)
		var R := 0.0185
		_part(e, ML.sphere(R, 24, 14), sclera, Vector3.ZERO, Vector3(esx, 0.92, 1.0))
		# iris with a dark rim, the pupil, and a glint of light
		_part(e, ML.sphere(0.0108, 20, 12), iris_m, Vector3(0, -0.0006, -R * 0.82), Vector3(1.0, 1.0, 0.42))
		var rim := _part(e, ML.torus(0.0094, 0.0115), ring_m, Vector3(0, -0.0006, -0.0153))
		rim.rotation.x = PI * 0.5
		_part(e, ML.sphere(0.0052, 12, 8), pupil, Vector3(0, -0.0006, -0.0182), Vector3(1.0, 1.0, 0.4))
		_part(e, ML.sphere(0.002, 8, 6), shine, Vector3(side * -0.0037, 0.0038, -0.0206), Vector3(1.0, 1.0, 0.5))
		# the upper lid, a bold lash line round the eye with a flick at the
		# outer corner, and a shadowed crease above
		_part(e, ML.sphere(R * 1.1, 24, 14), m["skin"], Vector3(0, R * 0.52, 0.001), Vector3(esx * 1.05, 0.55, 1.03))
		var lash := _part(e, ML.torus(0.0172, 0.0214), line_m, Vector3(0, 0.0, -0.0042), Vector3(esx * 1.04, 0.95, 0.72))
		lash.rotation.x = PI * 0.5 - 0.25
		var upper := _part(e, ML.box(Vector3(0.038 * esx, 0.0045, 0.0065)), line_m, Vector3(0, 0.0136, -0.0136))
		upper.rotation.x = -0.4
		var flick := _part(e, ML.box(Vector3(0.0095, 0.003, 0.0045)), line_m, Vector3(side * 0.0198 * esx, 0.0122, -0.0098))
		flick.rotation = Vector3(-0.3, side * 0.5, side * 0.45)
		var crease := _part(e, ML.box(Vector3(0.032 * esx, 0.0018, 0.0045)), shade_m, Vector3(0, 0.0212, -0.0112))
		crease.rotation.x = -0.5
		_eyes.append(e)
		# brows: two strokes each, thick and dark, set out from the skin
		var bs := int(c.get("brow_style", 0))
		var bt: float = [0.0108, 0.0145, 0.011][clampi(bs, 0, 2)]
		var arch := 0.2 if bs == 2 else 0.1
		var inner := _part(h, CK.ellipsoid(0.0125, bt * 0.5, 0.005, 6, 10), brow_m, Vector3(side * 0.025, 0.1285, -0.0925))
		inner.rotation = Vector3(0.0, side * 0.2, side * arch)
		var outer := _part(h, CK.ellipsoid(0.0125, bt * 0.42, 0.0046, 6, 10), brow_m, Vector3(side * 0.0455, 0.1295 + arch * 0.01, -0.0868))
		outer.rotation = Vector3(0.0, side * 0.5, -side * (arch + 0.15))
		# ears
		var ear := _part(h, CK.ellipsoid(0.0115, 0.031, 0.02, 8, 12), m["skin"], Vector3(side * 0.08, 0.083, -0.016))
		ear.rotation.y = side * 0.38
		var fold := _part(h, ML.torus(0.009, 0.017), m["skin_shade"], Vector3(side * 0.088, 0.085, -0.014), Vector3(0.5, 1.4, 0.9))
		fold.rotation = Vector3(0.0, side * 0.38, PI * 0.5)
	# the nose: a ridge down from between the brows, a rounded tip, the wings
	# of the nostrils and the nostrils themselves
	var ridge := _part(h, CK.ellipsoid(0.0062, 0.026, 0.008, 8, 10), m["skin"], Vector3(0, 0.072, -0.1015))
	ridge.rotation.x = -0.32
	_part(h, CK.ellipsoid(0.0115, 0.0095, 0.0105, 10, 12), m["skin"], Vector3(0, 0.043, -0.1045))
	for side in [-1.0, 1.0]:
		_part(h, CK.ellipsoid(0.0072, 0.0072, 0.0082, 8, 10), m["skin"], Vector3(side * 0.0105, 0.0385, -0.1015))
		var nos := _part(h, CK.ellipsoid(0.0038, 0.0022, 0.0042, 6, 8), line_m, Vector3(side * 0.0058, 0.0342, -0.1052))
		nos.rotation.y = side * 0.4
		# a soft crease from the nose wing toward the mouth corner
		var smile := _part(h, ML.box(Vector3(0.0018, 0.02, 0.003)), shade_m, Vector3(side * 0.0205, 0.024, -0.0965))
		smile.rotation = Vector3(0.0, side * 0.6, side * 0.42)
	# lips: fuller and rosier, with a dark line where they meet, the corners
	# turned up a touch, and a little shade under the lower lip
	var lip_m := _skin(skin_c.lerp(Color(0.6, 0.2, 0.22), 0.55), 0.9)
	_part(h, CK.ellipsoid(0.0225, 0.0052, 0.0078, 8, 14), lip_m, Vector3(0, 0.0165, -0.0948))
	_part(h, CK.ellipsoid(0.0195, 0.0068, 0.0082, 8, 14), lip_m, Vector3(0, 0.0078, -0.0938))
	_part(h, ML.box(Vector3(0.037, 0.0026, 0.005)), line_m, Vector3(0, 0.0123, -0.1008))
	for side in [-1.0, 1.0]:
		var corner := _part(h, ML.box(Vector3(0.007, 0.0017, 0.004)), line_m, Vector3(side * 0.0205, 0.0138, -0.0985))
		corner.rotation = Vector3(0.0, side * 0.45, side * 0.35)
	_part(h, CK.ellipsoid(0.013, 0.0035, 0.004, 6, 10), shade_m, Vector3(0, -0.0008, -0.0952))
	# markings
	match int(c.get("marking", 0)):
		1:  # cheek stripes
			for side in [-1.0, 1.0]:
				for k in 2:
					var st := _part(h, ML.box(Vector3(0.022, 0.0028, 0.003)), m["mark"], Vector3(side * 0.045, 0.07 - k * 0.008, -0.083))
					st.rotation = Vector3(0.0, side * 0.5, 0.0)
		2:  # forehead mark
			var fm := _part(h, ML.box(Vector3(0.009, 0.009, 0.003)), m["mark"], Vector3(0, 0.142, -0.0865))
			fm.rotation.z = PI * 0.25
		3:  # freckles
			var fr := _mat(skin_c.darkened(0.3), 0.8)
			var rng := RandomNumberGenerator.new()
			rng.seed = 77
			for k in 18:
				var sx := -1.0 if k % 2 == 0 else 1.0
				var p := Vector3(sx * rng.randf_range(0.018, 0.05), rng.randf_range(0.066, 0.088), 0.0)
				p.z = -0.0925 + absf(p.x) * 0.25
				_part(h, ML.sphere(0.0012, 6, 4), fr, p)


func _build_human_hair(style: int, m: Dictionary, hat_on: bool) -> void:
	var hm: Material = m["hair_cap"]
	var strand: Material = m["hair"]
	# cap: [thickness, hairline drop, lumpiness]
	var caps := [[0.012, 0.0, 0.25], [0.008, -0.006, 0.35], [0.012, 0.0, 0.2], [0.024, 0.01, 0.55], [0.012, 0.0, 0.2], [0.017, 0.012, 0.3], [0.016, 0.008, 0.35]]
	var cp: Array = caps[clampi(style, 0, caps.size() - 1)]
	var cap := MeshInstance3D.new()
	cap.mesh = HB.hair_cap(_body, cp[0], cp[1], cp[2], 31 + style)
	cap.material_override = hm
	_head.add_child(cap)
	var centre := Vector3(0, 0.085, 0.03)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 900 + style
	match style:
		0:  # top knot
			if not hat_on:
				_part(_head, CK.ellipsoid(0.04, 0.034, 0.04, 10, 16), hm, Vector3(0, 0.19, 0.05))
				_part(_head, ML.torus(0.022, 0.032), m["hair_dark"], Vector3(0, 0.165, 0.045), Vector3(1, 0.7, 1))
		2:  # a long ponytail that swings
			var tie := _part(_head, ML.torus(0.012, 0.022), m["band"], Vector3(0, 0.112, 0.12), Vector3(1, 1, 0.8))
			tie.rotation.x = 0.9
			_hair_trail = Node3D.new()
			_hair_trail.position = Vector3(0, 0.112, 0.125)
			_head.add_child(_hair_trail)
			var tail: Array[Vector3] = [Vector3(0, 0.0, 0.0), Vector3(0, -0.04, 0.032), Vector3(0, -0.13, 0.05), Vector3(0, -0.24, 0.045), Vector3(0, -0.34, 0.03), Vector3(0, -0.4, 0.02)]
			HB.clump(tail, 0.05, 0.034, Vector3(0, -0.2, -0.2), st)
			_finish_clumps(st, _hair_trail, strand)
			return
		3:  # wild curls all over
			for k in 70:
				var a := rng.randf() * TAU
				var u := rng.randf_range(-0.55, 1.0)
				var p := centre + Vector3(cos(a) * 0.092 * sqrt(1.0 - u * u * 0.6), u * 0.105, sin(a) * 0.112)
				var world := p + (HB.joints(_body)["head"] as Vector3)
				if HB._hairline(world, 0.012) < 0.004:
					continue
				var r := rng.randf_range(0.018, 0.027)
				_part(_head, ML.sphere(r, 10, 8), hm, p + (p - centre).normalized() * 0.012, Vector3(1.0, rng.randf_range(0.8, 1.1), 1.0))
		4:  # a braid wound round the head like a crown
			for k in 26:
				var a2 := float(k) / 26.0 * TAU
				var back := (sin(a2) + 1.0) * 0.5
				var p2 := Vector3(cos(a2) * 0.094, 0.15 - back * 0.045, 0.03 + sin(a2) * 0.114)
				var lump := _part(_head, CK.ellipsoid(0.018, 0.014, 0.02, 6, 10), hm, p2)
				lump.rotation = Vector3(0.0, -a2, 0.5 * (1.0 if k % 2 == 0 else -1.0))
		5:  # long flowing hair down the back
			_long_hair(st, rng, centre, -0.12, 0.06, 15)
			_hair_trail = Node3D.new()
			_hair_trail.position = Vector3(0, -0.12, 0.11)
			_head.add_child(_hair_trail)
			var st2 := SurfaceTool.new()
			st2.begin(Mesh.PRIMITIVE_TRIANGLES)
			for k in 11:
				var x := lerpf(-0.085, 0.085, float(k) / 10.0) + rng.randf_range(-0.006, 0.006)
				var zb := 0.012 + (1.0 - absf(x) / 0.09) * 0.012
				var pts: Array[Vector3] = []
				for q in 6:
					var t := float(q) / 5.0
					pts.append(Vector3(x * (1.0 - t * 0.15) + sin(t * 4.0 + k) * 0.006, -t * 0.32, zb + sin(t * 3.0) * 0.01))
				HB.clump(pts, 0.04, 0.016, Vector3(0, 0, -0.2), st2)
			_finish_clumps(st2, _hair_trail, strand)
		6:  # wavy, to the shoulders
			_long_hair(st, rng, centre, -0.15, 0.03, 17)
	_finish_clumps(st, _head, strand)


## Clumps from the scalp down the sides and back of the head to `end_y`,
## wavy by `wave`, staying clear of the face.
func _long_hair(st: SurfaceTool, rng: RandomNumberGenerator, centre: Vector3, end_y: float, wave: float, n: int) -> void:
	for k in n:
		# round the back and sides only, rooted behind the hairline (the face
		# is at -Z): the front-most strands start up at the temples
		var a := lerpf(-PI * 0.64, PI * 0.64, float(k) / (n - 1)) + rng.randf_range(-0.04, 0.04)
		var dir := Vector3(sin(a), 0.0, cos(a))
		var front := smoothstep(PI * 0.35, PI * 0.64, absf(a))
		var root := centre + Vector3(dir.x * 0.084, 0.07 + front * 0.03, dir.z * 0.104)
		var pts: Array[Vector3] = [root]
		var side := absf(sin(a))
		var steps := 6
		for q in range(1, steps + 1):
			var t := float(q) / steps
			var y := lerpf(root.y, end_y, t)
			var spread := 1.0 + t * 0.25
			var p := Vector3(dir.x * 0.092 * spread, y, centre.z + dir.z * 0.115 * spread)
			# below the jaw the sides sweep back behind the shoulders
			var below := smoothstep(0.02, -0.08, y)
			p.z = lerpf(p.z, maxf(p.z, 0.1), below * side)
			p.x *= lerpf(1.0, 0.9, below)
			p += Vector3(sin(t * 7.0 + k) * wave * 0.3, 0.0, cos(t * 6.0 + k) * wave * 0.2)
			pts.append(p)
		HB.clump(pts, rng.randf_range(0.038, 0.05), rng.randf_range(0.014, 0.02), centre, st)


func _finish_clumps(st: SurfaceTool, parent: Node3D, mat: Material) -> void:
	if int(st.get_meta("count", 0)) == 0:
		return
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	parent.add_child(mi)


func _build_human_accessory(kind: int, m: Dictionary, scarf: Color, mark_col: Color) -> void:
	match kind:
		1:  # headband
			_part(_head, ML.torus(0.88, 1.0), _cloth(scarf, 190.0, 0.0, 0.45, 0.3), Vector3(0, 0.145, 0.03), Vector3(0.098, 0.16, 0.122))
		2:  # flower crown
			_part(_head, ML.torus(0.88, 1.0), _mat(Color(0.3, 0.5, 0.22), 0.8), Vector3(0, 0.15, 0.03), Vector3(0.1, 0.12, 0.124))
			var cols := [Color(1.0, 0.55, 0.65), Color(1.0, 0.92, 0.5), Color(0.75, 0.6, 1.0), Color(1, 1, 1)]
			for k in 11:
				var a := lerpf(-PI * 0.95, -PI * 0.05, float(k) / 10.0)
				_part(_head, ML.sphere(0.012, 10, 8), _mat(cols[k % 4], 0.7), Vector3(cos(a) * 0.1, 0.152, 0.03 + sin(a) * 0.124))
		3:  # a feather tucked behind the ear
			var f := _part(_head, CK.ellipsoid(0.005, 0.07, 0.016, 6, 10), _mat(mark_col, 0.6), Vector3(0.085, 0.13, 0.05))
			f.rotation = Vector3(-0.5, 0.0, -0.35)
		4:  # explorer hat
			_hat = Node3D.new()
			_hat.position = Vector3(0, 0.158, 0.028)
			_head.add_child(_hat)
			_part(_hat, ML.lathe([Vector2(0.091, 0.0), Vector2(0.092, 0.03), Vector2(0.086, 0.07), Vector2(0.062, 0.096), Vector2(0.0, 0.102)], 32, 1.14), m["hat"], Vector3.ZERO)
			_part(_hat, ML.cylinder(0.16, 0.166, 0.008, 36), m["hat_dark"], Vector3(0, 0.002, 0), Vector3(1.0, 1.0, 1.1))
			_part(_hat, ML.torus(0.86, 1.0), m["band"], Vector3(0, 0.018, 0), Vector3(0.094, 0.13, 0.107))


func _build_human_cloak(kind: int, m: Dictionary, J: Dictionary) -> void:
	var js: Vector3 = J["spine"]
	var collar := HB.ring("collar", _body)
	var cc: Vector3 = (collar["c"] as Vector3) - js
	match kind:
		0:  # a knitted scarf with a tail down the front
			_part(_spine, ML.torus(0.62, 1.0), m["scarf"], cc + Vector3(0, -0.008, 0), Vector3(float(collar["rx"]) + 0.03, 0.12, float(collar["rz"]) + 0.03))
			_part(_spine, ML.torus(0.62, 1.0), m["scarf_dark"], cc + Vector3(0, 0.018, 0.004), Vector3(float(collar["rx"]) + 0.022, 0.1, float(collar["rz"]) + 0.022))
			_scarf_tail = Node3D.new()
			_scarf_tail.position = cc + Vector3(-0.035, -0.01, -float(collar["rz"]) - 0.035)
			_spine.add_child(_scarf_tail)
			_limb(_scarf_tail, Vector3.ZERO, Vector3(0.01, -0.26, -0.01), 0.026, 0.022, -0.01, m["scarf"])
		1:  # a hooded cape hanging from the shoulders
			_cape = Node3D.new()
			_cape.position = cc + Vector3(0, -0.035, 0.05)
			_spine.add_child(_cape)
			var cst := SurfaceTool.new()
			cst.begin(Mesh.PRIMITIVE_TRIANGLES)
			var cols := 12
			var rows := 10
			for r in rows + 1:
				var v := float(r) / rows
				for q in cols + 1:
					var u := float(q) / cols * 2.0 - 1.0
					var w := lerpf(0.36, 0.62, v)
					var p := Vector3(u * w * 0.5, -v * 0.95, 0.05 + (1.0 - u * u) * lerpf(0.06, 0.1, v) + v * 0.03)
					cst.set_uv(Vector2(u, v))
					cst.add_vertex(p)
			for r in rows:
				for q in cols:
					var i0 := r * (cols + 1) + q
					var i1 := i0 + cols + 1
					cst.add_index(i0)
					cst.add_index(i1)
					cst.add_index(i0 + 1)
					cst.add_index(i0 + 1)
					cst.add_index(i1)
					cst.add_index(i1 + 1)
			cst.generate_normals()
			var cape := MeshInstance3D.new()
			cape.mesh = cst.commit()
			cape.material_override = m["scarf"]
			_cape.add_child(cape)
			_part(_spine, CK.ellipsoid(0.11, 0.055, 0.075, 8, 14), m["scarf_dark"], cc + Vector3(0, 0.0, 0.085))
			_part(_spine, ML.torus(0.7, 1.0), m["scarf"], cc, Vector3(float(collar["rx"]) + 0.02, 0.1, float(collar["rz"]) + 0.02))
		2:  # a short shawl over the shoulders
			_part(_spine, ML.lathe([Vector2(0.085, 0.0), Vector2(0.15, -0.03), Vector2(0.215, -0.08), Vector2(0.235, -0.13), Vector2(0.232, -0.16)], 36, 0.62), m["scarf"], cc + Vector3(0, 0.01, 0.0))


## Two-bone IK for an arm, in the spine's space: turns the shoulder and
## bends the elbow so the palm lands on `target`, the elbow leaning toward
## `pole`. Blends from the pose already set by `w`.
func _arm_ik(sh: Node3D, el: Node3D, target: Vector3, pole: Vector3, w: float) -> void:
	var S := sh.position
	var a := el.position.length()
	var b := _fore_len
	var to := target - S
	var d := clampf(to.length(), absf(a - b) + 0.01, a + b - 0.002)
	var n := to.normalized()
	var x := (a * a - b * b + d * d) / (2.0 * d)
	var h := sqrt(maxf(a * a - x * x, 0.0))
	var pdir := (pole - S) - n * (pole - S).dot(n)
	if pdir.length_squared() < 1e-6:
		pdir = Vector3(0, -1, 0)
	pdir = pdir.normalized()
	var elbow := S + n * x + pdir * h
	var u := (elbow - S).normalized()
	var f := (S + n * d - elbow).normalized()
	var hinge := u.cross(f)
	if hinge.length_squared() < 1e-8:
		hinge = Vector3.RIGHT
	hinge = hinge.normalized()
	# the shoulder's rest frame: hinge on X, upper arm down its rest direction
	var u0 := el.position.normalized()
	var x0 := (Vector3.RIGHT - u0 * u0.x).normalized()
	var F0 := Basis(x0, -u0, x0.cross(-u0))
	var F1 := Basis(hinge, -u, hinge.cross(-u))
	var q_ik := Quaternion((F1 * F0.transposed()).orthonormalized())
	var q_now := sh.quaternion
	sh.quaternion = q_now.slerp(q_ik, clampf(w, 0.0, 1.0))
	var bend := acos(clampf(u.dot(f), -1.0, 1.0))
	el.rotation = el.rotation.lerp(Vector3(bend, 0.0, 0.0), clampf(w, 0.0, 1.0))


# ================================================================ the adventurer
# The Traveler is the adventurer model (sound_garden_adventurer_1.glb,
# converted to adventurer_data.gd). Each of its parts rides on one of the
# rig's joint nodes, placed where that joint sits in the model, so the
# animation drives it exactly as it drove the old body.

## Decodes the model's part meshes (safe on a worker thread, done during loading).
static func prewarm_adventurer() -> void:
	for p in AD.PARTS:
		_ad_mesh(p)


static func _ad_mesh(p: Array) -> ArrayMesh:
	var key: String = p[0]
	if _ad_meshes.has(key):
		return _ad_meshes[key]
	var vf := Marshalls.base64_to_raw(p[3]).to_float32_array()
	var nf := Marshalls.base64_to_raw(p[4]).to_float32_array()
	var idx := Marshalls.base64_to_raw(p[5]).to_int32_array()
	var n := vf.size() / 3
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	verts.resize(n)
	norms.resize(n)
	for i in n:
		verts[i] = Vector3(vf[i * 3], vf[i * 3 + 1], vf[i * 3 + 2])
		norms[i] = Vector3(nf[i * 3], nf[i * 3 + 1], nf[i * 3 + 2])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_ad_meshes[key] = mesh
	return mesh


func _ad_material(mat_name: String) -> StandardMaterial3D:
	var c: Color = AD.COLORS.get(mat_name, Color(0.8, 0.8, 0.8))
	match mat_name:
		"skin", "skin2":
			var sk := _mat(c, 0.6, 0.25)
			sk.subsurf_scatter_enabled = true
			sk.subsurf_scatter_strength = 0.2
			return sk
		"gold":
			return _mat(c, 0.35, 0.0, false, 0.8)
		"glow":
			var g := _mat(c, 0.3)
			g.emission_enabled = true
			g.emission = Color(0.35, 0.85, 1.0)
			g.emission_energy_multiplier = 1.6
			return g
		"white", "eye":
			return _mat(c, 0.25)
		"hair", "hair2":
			return _mat(c, 0.7, 0.2)
		"blue", "blue2", "teal", "cream", "pants":
			return _mat(c, 0.85, 0.12)
	return _mat(c, 0.72)


func _build_adventurer(height: float) -> void:
	var J: Dictionary = AD.JOINTS
	_rig = Node3D.new()
	_rig_scale = Vector3.ONE * height
	_rig.scale = _rig_scale
	add_child(_rig)
	var at := {}   # each joint node and where it sits in the model
	_hips = Node3D.new()
	_hips.position = J["hips"]
	_rig.add_child(_hips)
	_hip_base = (J["hips"] as Vector3).y
	_spine = Node3D.new()
	_spine.position = (J["spine"] as Vector3) - (J["hips"] as Vector3)
	_hips.add_child(_spine)
	_head = Node3D.new()
	_head.position = (J["head"] as Vector3) - (J["spine"] as Vector3)
	_spine.add_child(_head)
	at["hips"] = [_hips, J["hips"]]
	at["spine"] = [_spine, J["spine"]]
	at["head"] = [_head, J["head"]]
	for s in ["l", "r"]:
		var hip := Node3D.new()
		hip.position = (J["hip_" + s] as Vector3) - (J["hips"] as Vector3)
		_hips.add_child(hip)
		var knee := Node3D.new()
		knee.position = (J["knee_" + s] as Vector3) - (J["hip_" + s] as Vector3)
		hip.add_child(knee)
		var ankle := Node3D.new()
		ankle.position = (J["ankle_" + s] as Vector3) - (J["knee_" + s] as Vector3)
		knee.add_child(ankle)
		var sh := Node3D.new()
		sh.position = (J["sh_" + s] as Vector3) - (J["spine"] as Vector3)
		_spine.add_child(sh)
		var el := Node3D.new()
		el.position = (J["el_" + s] as Vector3) - (J["sh_" + s] as Vector3)
		sh.add_child(el)
		for k in ["hip", "knee", "ankle", "sh", "el"]:
			at[k + "_" + s] = [[hip, knee, ankle, sh, el][["hip", "knee", "ankle", "sh", "el"].find(k)], J[k + "_" + s]]
		if s == "l":
			_hip_l = hip
			_knee_l = knee
			_ankle_l = ankle
			_sh_l = sh
			_el_l = el
		else:
			_hip_r = hip
			_knee_r = knee
			_ankle_r = ankle
			_sh_r = sh
			_el_r = el
	_thigh_len = ((J["knee_l"] as Vector3) - (J["hip_l"] as Vector3)).length()
	_shin_len = ((J["ankle_l"] as Vector3) - (J["knee_l"] as Vector3)).length()
	_fore_len = ((J["grip_l"] as Vector3) - (J["el_l"] as Vector3)).length()
	# the ponytail sways from its tie
	_hair_trail = Node3D.new()
	_hair_trail.position = (J["pony"] as Vector3) - (J["head"] as Vector3)
	_head.add_child(_hair_trail)
	at["pony"] = [_hair_trail, J["pony"]]
	# each eye closes about its own centre when blinking
	for side in [-1.0, 1.0]:
		for p in AD.PARTS:
			if (p[0] as String).begins_with("eye_white") and signf(_ad_mesh(p).get_aabb().get_center().x) == side:
				var c := _ad_mesh(p).get_aabb().get_center()
				var e := Node3D.new()
				e.position = c - (J["head"] as Vector3)
				_head.add_child(e)
				_eyes.append(e)
				at["eye_%d" % int(side)] = [e, c]
	var mats := {}
	for p in AD.PARTS:
		var mesh := _ad_mesh(p)
		var joint: String = p[1]
		if joint == "eye":
			joint = "eye_%d" % int(signf(mesh.get_aabb().get_center().x))
		var mn: String = p[2]
		if not mats.has(mn):
			mats[mn] = _ad_material(mn)
		var node: Node3D = at[joint][0]
		var mi := MeshInstance3D.new()
		mi.name = p[0]
		mi.mesh = mesh
		mi.material_override = mats[mn]
		mi.position = -(at[joint][1] as Vector3)
		node.add_child(mi)



# ================================================================ the Seeker
# The Seeker (assets/characters/seeker/seeker.glb) is built in Blender by
# tools/seeker/build_seeker.py: one skinned mesh on an armature whose bones are
# this rig's joints. A joint node is made for every bone, the animation above
# drives the joint nodes as it always has, and each frame their transforms are
# copied into the model's skeleton.

const SEEKER_PATH := "res://assets/characters/seeker/seeker.glb"
static var _seeker_scene: PackedScene = null
var _sk: Skeleton3D
var _sk_nodes: Array[Node3D] = []
var _sk_rest: Array[Basis] = []
var _sk_to_rig := Transform3D.IDENTITY
var _sk_glob: Array[Transform3D] = []
var _scarf_node: Node3D
var _skirt_node: Node3D
var _sc_a := Vector2.ZERO
var _sc_v := Vector2.ZERO
var _sb_a := 0.0
var _sb_v := 0.0


## Loads the model (safe on a worker thread, done during loading).
static func prewarm_seeker() -> void:
	if _seeker_scene == null and ResourceLoader.exists(SEEKER_PATH):
		_seeker_scene = load(SEEKER_PATH) as PackedScene


static func _find_skeleton(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n
	for c in n.get_children():
		var s := _find_skeleton(c)
		if s != null:
			return s
	return null


static func _find_meshes(n: Node, out: Array) -> void:
	if n is MeshInstance3D:
		out.append(n)
	for c in n.get_children():
		_find_meshes(c, out)


func _build_seeker(height: float) -> bool:
	prewarm_seeker()
	if _seeker_scene == null:
		return false
	var inst := _seeker_scene.instantiate() as Node3D
	var skel := _find_skeleton(inst)
	if skel == null:
		inst.free()
		return false
	_rig = Node3D.new()
	_rig_scale = Vector3.ONE * height
	_rig.scale = _rig_scale
	add_child(_rig)
	_rig.add_child(inst)
	# skeleton space -> rig space
	var xf := skel.transform
	var p := skel.get_parent() as Node3D
	while p != null and p != _rig:
		xf = p.transform * xf
		p = p.get_parent() as Node3D
	_sk_to_rig = xf
	_sk = skel
	var n := skel.get_bone_count()
	var rest: Array[Transform3D] = []
	for i in n:
		rest.append(xf * skel.get_bone_global_rest(i))
	# one joint node per bone, parents first
	_sk_nodes.resize(n)
	_sk_rest.resize(n)
	_sk_glob.resize(n)
	var done := 0
	var guard := 0
	while done < n and guard < n + 2:
		guard += 1
		for i in n:
			if _sk_nodes[i] != null:
				continue
			var par := skel.get_bone_parent(i)
			if par >= 0 and _sk_nodes[par] == null:
				continue
			var nd := Node3D.new()
			nd.name = skel.get_bone_name(i)
			if par < 0:
				nd.position = rest[i].origin
				_rig.add_child(nd)
			else:
				nd.position = rest[i].origin - rest[par].origin
				_sk_nodes[par].add_child(nd)
			_sk_nodes[i] = nd
			_sk_rest[i] = rest[i].basis
			done += 1
	var J := {}
	for i in n:
		J[skel.get_bone_name(i)] = _sk_nodes[i]
	for key in ["hips", "spine", "head", "hip_l", "knee_l", "ankle_l", "hip_r", "knee_r", "ankle_r", "sh_l", "el_l", "sh_r", "el_r", "grip_l"]:
		if not J.has(key):
			push_warning("Seeker model is missing the joint " + key)
			_rig.queue_free()
			_rig = null
			_sk = null
			_sk_nodes.clear()
			return false
	_hips = J["hips"]
	_spine = J["spine"]
	_head = J["head"]
	_hip_l = J["hip_l"]
	_knee_l = J["knee_l"]
	_ankle_l = J["ankle_l"]
	_hip_r = J["hip_r"]
	_knee_r = J["knee_r"]
	_ankle_r = J["ankle_r"]
	_sh_l = J["sh_l"]
	_el_l = J["el_l"]
	_sh_r = J["sh_r"]
	_el_r = J["el_r"]
	for e in ["eye_l", "eye_r"]:
		if J.has(e):
			_eyes.append(J[e])
	_scarf_node = J.get("scarf_tail")
	_skirt_node = J.get("skirt_back")
	_hip_base = _hips.position.y
	_thigh_len = _knee_l.position.length()
	_shin_len = _ankle_l.position.length()
	_fore_len = (J["grip_l"] as Node3D).position.length()
	# finish the imported materials for the game's lighting
	var meshes := []
	_find_meshes(inst, meshes)
	for mi in meshes:
		var m: Mesh = (mi as MeshInstance3D).mesh
		for si in m.get_surface_count():
			var mat := m.surface_get_material(si) as StandardMaterial3D
			if mat != null:
				_seeker_material(mat)
	_sync_seeker()
	return true


func _seeker_material(m: StandardMaterial3D) -> void:
	var n := m.resource_name
	match n:
		"skin":
			m.subsurf_scatter_enabled = true
			m.subsurf_scatter_strength = 0.3
			m.rim_enabled = true
			m.rim = 0.25
			m.rim_tint = 0.6
		"hair":
			m.rim_enabled = true
			m.rim = 0.3
			m.rim_tint = 0.8
			m.anisotropy_enabled = true
			m.anisotropy = 0.6
		"eye", "face":
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			m.render_priority = 1
		"white", "blue", "hood", "tunic", "skirt", "apron", "tabard", "backpanel", "purple", "leggings", "fur":
			m.rim_enabled = true
			m.rim = 0.22
			m.rim_tint = 0.85


func _sync_seeker() -> void:
	var inv := _sk_to_rig.affine_inverse()
	var n := _sk_nodes.size()
	for i in n:
		_sk_glob[i] = inv * _rig_space(_sk_nodes[i]) * Transform3D(_sk_rest[i], Vector3.ZERO)
	for i in n:
		var par := _sk.get_bone_parent(i)
		var local := _sk_glob[i] if par < 0 else _sk_glob[par].affine_inverse() * _sk_glob[i]
		_sk.set_bone_pose_position(i, local.origin)
		_sk.set_bone_pose_rotation(i, local.basis.get_rotation_quaternion())
		_sk.set_bone_pose_scale(i, local.basis.get_scale())
