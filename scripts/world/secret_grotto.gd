extends Node3D
## A secret in the Verdant Forest: an old stone doorway half-swallowed by a
## mossy rock outcrop in the quiet north woods, veiled in ivy and sealed by
## a carved slab. Three dark runes on its lintel answer to three whisper
## stones hidden nearby (one behind the outcrop, one under the trees to each
## side): strike each with a note and its rune lights. When all three burn,
## the slab sinks into the earth and a shimmer opens in the dark beyond.
##
## Through it, far below the forest: the Starwell Grotto - a round cavern
## whose ceiling glitters with glowworms like a night sky, a still pool that
## glows from beneath, crystal clusters that each ring one note of the scale
## when struck, glowing mushrooms, and a shaft of starlight falling on the
## Starwell itself, where the Traveler can rest (Harmony and the Empowered
## Chord are restored). An arch on the far side leads back up.

const ML := preload("res://scripts/world/mesh_lib.gd")
const FL := preload("res://scripts/world/flora.gd")
const FX := preload("res://scripts/gameplay/fx.gd")
const CK := preload("res://scripts/gameplay/creature_kit.gd")

## Set before adding: (x, z) -> ground height, the doorway's spot, and the
## direction it faces (toward the open woods).
var ground_fn: Callable
var door_c := Vector2.ZERO
var facing := Vector2(0, 1)

const GROTTO_DEPTH := 70.0
const R := 26.0
const RUNE_COL := Color(0.5, 0.95, 1.0)
const CRYSTAL_NOTES := 7
## The passage behind the doorway (door space), kept clear of boulders.
const PASS_MIN := Vector3(-1.9, -1.0, -4.6)
const PASS_MAX := Vector3(1.9, 4.7, 1.0)

var door_open := false
var _lit := [false, false, false]
var _sigil_mats: Array[StandardMaterial3D] = []
var _stones: Array = []          # whisper stones: {node, mat, lit, pos}
var _slab: Node3D
var _slab_body: StaticBody3D
var _veil: MeshInstance3D
var _veil_mat: ShaderMaterial
var _door_area: Area3D
var _exit_area: Area3D
var _vines: Array[Node3D] = []
var _door_xf := Transform3D.IDENTITY     # the doorway's frame: +Z out of the door
var _g := Vector3.ZERO                    # the grotto's floor centre
var _entry_in := Vector3.ZERO             # where you arrive in the grotto
var _entry_yaw := 0.0
var _out_pos := Vector3.ZERO              # where you come back out
var _out_yaw := 0.0
var _hint_shown := false
var _whisper_t := 0.0
var _busy := false
var _t := 0.0
var _crystals: Array = []        # {node, mat, light, note, glow}
var _rng := RandomNumberGenerator.new()
var _saved_water := 0.0
var _saved_fall := -60.0


func _gy(p: Vector2) -> float:
	return ground_fn.call(p.x, p.y) if ground_fn.is_valid() else 0.0


func _ready() -> void:
	add_to_group("interactable")
	_rng.seed = 7777
	var f := facing.normalized()
	var base := Vector3(door_c.x, _gy(door_c), door_c.y)
	_door_xf = Transform3D(Basis(Vector3.UP, atan2(f.x, f.y)), base)
	_build_outcrop()
	_build_doorway()
	_build_whisper_stones()
	_g = Vector3(door_c.x, base.y - GROTTO_DEPTH, door_c.y)
	_build_grotto()


func _local(p: Vector3) -> Vector3:
	return _door_xf * p


# ================================================================ the outcrop

## A hill of mossy boulders the doorway is set into.
func _build_outcrop() -> void:
	var rock := ML.shader_mat("res://shaders/rock.gdshader", {"moss_amount": 0.75, "stone_color": Color(0.5, 0.52, 0.48), "ruin_detail": 0.6, "bump_strength": 1.5})
	var spots := [
		[Vector3(-4.6, 1.6, -3.0), 4.2, 1.2], [Vector3(4.8, 1.4, -3.2), 4.4, 1.1], [Vector3(0.0, 4.6, -4.8), 5.2, 1.0],
		[Vector3(-8.5, 0.8, -6.0), 4.6, 0.9], [Vector3(8.6, 1.0, -6.2), 4.8, 0.95], [Vector3(-3.0, 2.0, -9.5), 5.6, 1.15],
		[Vector3(4.0, 2.4, -10.0), 5.4, 1.1], [Vector3(0.0, 7.6, -7.5), 4.0, 0.9], [Vector3(-6.5, 4.4, -5.0), 3.2, 1.0],
		[Vector3(6.8, 4.2, -5.4), 3.0, 1.0],
	]
	for i in spots.size():
		var s: Array = spots[i]
		var lp: Vector3 = s[0]
		var r: float = s[1]
		var b := ML.mesh_instance(ML.lumpy_blob(1.0, 5200 + i, 0.24, 14, 20, 0.85), rock)
		b.scale = Vector3(r, r * float(s[2]), r)
		# keep the passage behind the doorway clear: nudge any boulder whose
		# (lumpy) bulk would poke into it outward, up or back
		var lc := Vector3(lp.x, lp.y - r * 0.35, lp.z)
		var hr := r * 1.25
		var vr := r * float(s[2]) * 0.85 * 1.25
		for it in 120:
			var q := lc.clamp(PASS_MIN, PASS_MAX)
			var dd := lc - q
			if Vector3(dd.x / hr, dd.y / vr, dd.z / hr).length() >= 1.0:
				break
			if absf(lc.x) > 1.2:
				lc.x += signf(lc.x) * 0.2
			elif lc.y > PASS_MAX.y - 1.5:
				lc.y += 0.2
			else:
				lc.z -= 0.2
				lc.y += 0.08
		var wp := _local(Vector3(lc.x, 0.0, lc.z))
		wp.y = _gy(Vector2(wp.x, wp.z)) + lc.y
		b.position = wp
		b.rotation.y = _rng.randf() * TAU
		add_child(b)
		ML.make_solid_convex(b)
	# ferns and hanging ivy soften it; a couple of small trees root on top
	var ivy_mat := FL.leaf_material("shrub", 4.0, {"leaf_color": Color(0.28, 0.46, 0.2), "sway": 0.02, "flutter": 0.03})
	for k in 6:
		var x := -5.5 + k * 2.2
		var iv := ML.mesh_instance(FL.ivy(1.6, _rng.randf_range(3.0, 5.5), 5300 + k), ivy_mat, false)
		iv.transform = _door_xf * Transform3D(Basis(), Vector3(x, 6.6 - absf(x) * 0.3, 0.2 - absf(x) * 0.2))
		add_child(iv)


# ================================================================ the doorway

func _build_doorway() -> void:
	var carved := ML.shader_mat("res://shaders/rock.gdshader", {"moss_amount": 0.55, "stone_color": Color(0.6, 0.6, 0.56), "ruin_detail": 1.0, "rune_glow": 0.08, "rune_color": RUNE_COL, "bump_strength": 1.3})
	var blocks := ML.shader_mat("res://shaders/rock.gdshader", {"moss_amount": 0.6, "stone_color": Color(0.58, 0.57, 0.53), "masonry": 1.0, "block_size": Vector2(0.7, 0.36), "ruin_detail": 1.0})
	var frame := Node3D.new()
	frame.transform = _door_xf
	add_child(frame)
	# the passage behind: dark, and deeper than it looks
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.01, 0.012, 0.015)
	dark.roughness = 1.0
	var recess := ML.mesh_instance(ML.box(Vector3(3.2, 4.2, 4.0)), dark, false)
	recess.position = Vector3(0, 2.0, -2.3)
	frame.add_child(recess)
	_box(frame, Vector3(1.0, 4.6, 1.3), Vector3(-2.1, 2.1, 0), carved)
	_box(frame, Vector3(1.0, 4.6, 1.3), Vector3(2.1, 2.1, 0), carved)
	_box(frame, Vector3(5.4, 1.0, 1.5), Vector3(0, 4.85, 0), carved)
	_box(frame, Vector3(4.2, 0.35, 1.6), Vector3(0, -0.05, 0.2), blocks)
	# three rune sigils on the lintel, dark until their stones are found
	for k in 3:
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.12, 0.14, 0.15)
		m.emission_enabled = true
		m.emission = RUNE_COL
		m.emission_energy_multiplier = 0.0
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_sigil_mats.append(m)
		var sg := ML.mesh_instance(_rune_mesh(k), m, false)
		sg.position = Vector3(-1.5 + k * 1.5, 4.85, 0.77)
		frame.add_child(sg)
	# the slab that seals it
	_slab = Node3D.new()
	_slab.position = Vector3(0, 1.95, -0.1)
	frame.add_child(_slab)
	var slab_mesh := ML.mesh_instance(ML.box(Vector3(3.3, 3.9, 0.45)), carved)
	_slab.add_child(slab_mesh)
	_slab_body = StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(3.3, 3.9, 0.45)
	cs.shape = bs
	_slab_body.add_child(cs)
	_slab.add_child(_slab_body)
	# a curtain of ivy hanging over the opening
	var ivy_mat := FL.leaf_material("shrub", 4.0, {"leaf_color": Color(0.3, 0.5, 0.22), "sway": 0.04, "flutter": 0.04})
	for k in 5:
		var v := Node3D.new()
		v.position = Vector3(-1.3 + k * 0.65, 4.3, 0.75)
		frame.add_child(v)
		var iv := ML.mesh_instance(FL.ivy(0.7, _rng.randf_range(2.6, 3.8), 5400 + k), ivy_mat, false)
		iv.position = Vector3(0, -1.6, 0)
		v.add_child(iv)
		_vines.append(v)
	# the shimmer beyond, once it opens
	_veil_mat = ShaderMaterial.new()
	_veil_mat.shader = load("res://shaders/portal_vortex.gdshader")
	var cols := [Color(0.4, 0.9, 1.0), Color(0.55, 0.7, 1.0), Color(0.75, 0.6, 1.0), Color(0.45, 1.0, 0.85), Color(0.6, 0.95, 1.0), Color(0.9, 0.85, 1.0), Color(0.5, 0.8, 1.0)]
	for k in 7:
		_veil_mat.set_shader_parameter("c%d" % k, cols[k])
	_veil_mat.set_shader_parameter("open_amount", 0.0)
	var q := QuadMesh.new()
	q.size = Vector2(3.0, 3.6)
	_veil = MeshInstance3D.new()
	_veil.mesh = q
	_veil.material_override = _veil_mat
	_veil.position = Vector3(0, 1.95, -0.6)
	_veil.visible = false
	frame.add_child(_veil)
	_door_area = _trigger(frame, Vector3(0, 1.6, -1.3), Vector3(2.6, 3.0, 1.6))
	_door_area.body_entered.connect(func(b: Node3D) -> void:
		if b.is_in_group("player") and door_open:
			_go_down())
	var lamp := OmniLight3D.new()
	lamp.light_color = RUNE_COL
	lamp.light_energy = 0.0
	lamp.omni_range = 8.0
	lamp.position = Vector3(0, 2.2, 1.0)
	lamp.name = "DoorLight"
	frame.add_child(lamp)


## A rune: a few strokes, different for each of the three.
func _rune_mesh(k: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var strokes: Array = [
		[[Vector2(0, -0.32), Vector2(0, 0.32)], [Vector2(-0.22, 0.1), Vector2(0, 0.32)], [Vector2(0.22, 0.1), Vector2(0, 0.32)]],
		[[Vector2(-0.25, -0.3), Vector2(0.25, 0.3)], [Vector2(0.25, -0.3), Vector2(-0.25, 0.3)], [Vector2(-0.28, 0), Vector2(0.28, 0)]],
		[[Vector2(-0.22, -0.3), Vector2(-0.22, 0.3)], [Vector2(-0.22, 0.3), Vector2(0.22, 0.0)], [Vector2(0.22, 0.0), Vector2(-0.22, -0.3)]],
	][k]
	for s in strokes:
		var a: Vector2 = s[0]
		var b: Vector2 = s[1]
		var d := (b - a).normalized()
		var n := Vector2(-d.y, d.x) * 0.045
		var v := [a - n, a + n, b + n, b - n]
		for idx in [0, 2, 1, 0, 3, 2]:
			var p: Vector2 = v[idx]
			st.set_normal(Vector3.BACK)
			st.add_vertex(Vector3(p.x, p.y, 0))
	return st.commit()


# ================================================================ the whisper stones

func _build_whisper_stones() -> void:
	# behind the outcrop, under the trees to the west, and to the east
	var offs := [Vector3(1.5, 0, -17.0), Vector3(-19.0, 0, 6.0), Vector3(21.0, 0, 3.0)]
	for k in 3:
		var wp := _local(offs[k])
		wp.y = _gy(Vector2(wp.x, wp.z))
		var root := Node3D.new()
		root.position = wp
		add_child(root)
		var base := ML.mesh_instance(ML.cylinder(0.55, 0.7, 0.4, 10), ML.shader_mat("res://shaders/rock.gdshader", {"moss_amount": 0.8, "stone_color": Color(0.5, 0.5, 0.47)}))
		base.position = Vector3(0, 0.1, 0)
		root.add_child(base)
		var m := ML.shader_mat("res://shaders/rock.gdshader", {"moss_amount": 0.3, "stone_color": Color(0.55, 0.57, 0.55), "rune_glow": 0.12, "rune_color": RUNE_COL})
		var st := ML.mesh_instance(ML.lumpy_blob(0.5, 5500 + k, 0.2, 10, 14, 0.8), m)
		st.scale = Vector3(1.0, 1.4, 1.0)
		st.position = Vector3(0, 0.85, 0)
		root.add_child(st)
		var sg := ML.mesh_instance(_rune_mesh(k), _sigil_for_stone(), false)
		sg.position = Vector3(0, 0.95, 0.52)
		sg.scale = Vector3.ONE * 0.9
		root.add_child(sg)
		var target := _WhisperTarget.new()
		target.owner_grotto = self
		target.index = k
		target.position = Vector3(0, 0.9, 0)
		root.add_child(target)
		var glow := OmniLight3D.new()
		glow.light_color = RUNE_COL
		glow.light_energy = 0.25
		glow.omni_range = 3.0
		glow.position = Vector3(0, 1.4, 0)
		root.add_child(glow)
		_stones.append({"node": root, "mat": m, "rune": sg, "light": glow, "pos": wp})


func _sigil_for_stone() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.2, 0.25, 0.26)
	m.emission_enabled = true
	m.emission = RUNE_COL
	m.emission_energy_multiplier = 0.4
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


## A note struck whisper stone `k`: it wakes, and its rune on the door lights.
func wake_stone(k: int, note: int) -> void:
	if _lit[k] or door_open:
		return
	_lit[k] = true
	var s: Dictionary = _stones[k]
	(s["mat"] as ShaderMaterial).set_shader_parameter("rune_glow", 1.4)
	((s["rune"] as MeshInstance3D).material_override as StandardMaterial3D).emission_energy_multiplier = 4.0
	(s["light"] as OmniLight3D).light_energy = 1.6
	var at: Vector3 = (s["pos"] as Vector3) + Vector3(0, 1.0, 0)
	FX.sparkle_burst(get_parent(), at, RUNE_COL, 30, 3.0, 0.16)
	var col_fx := FX.rising_column(RUNE_COL, 0.6, 6.0, 30)
	get_parent().add_child(col_fx)
	col_fx.global_position = at - Vector3(0, 1.0, 0)
	get_tree().create_timer(3.0).timeout.connect(col_fx.queue_free)
	Audio.play_note(note, -4.0)
	Audio.play_at("bell_small", at, -2.0, 1.2 + k * 0.15)
	var tw := create_tween()
	tw.tween_property(_sigil_mats[k], "emission_energy_multiplier", 5.0, 0.4)
	var lit := _lit.count(true)
	if lit < 3:
		GameState.show_message("A rune on the hidden doorway lights up. (%d / 3)" % lit, 3.0)
	else:
		_open_door()


func _open_door() -> void:
	door_open = true
	GameState.show_message("Far off, stone grinds against stone. The hidden doorway has opened.", 4.0)
	var at := _door_xf * Vector3(0, 2.0, 0)
	Audio.play_at("thud", at, 2.0, 0.6)
	Audio.play_at("portal_grind", at, 2.0, 0.7)
	var tw := create_tween()
	tw.tween_interval(0.6)
	tw.tween_property(_slab, "position:y", -2.3, 3.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_callback(func() -> void:
		_slab.visible = false
		_slab_body.collision_layer = 0
		Audio.play_at("stone_slam", at, 0.0, 0.8)
		_veil.visible = true
		var vt := create_tween()
		vt.tween_method(func(v: float) -> void: _veil_mat.set_shader_parameter("open_amount", v), 0.0, 1.0, 1.4)
		_door_area.monitoring = true
		Audio.play_at("shimmer", at, -2.0, 1.2))
	for k in 3:
		var dust := get_tree().create_timer(0.8 + k * 0.9)
		dust.timeout.connect(func() -> void:
			if is_inside_tree():
				FX.smoke_puff(get_parent(), at - Vector3(0, 1.8, 0) + _door_xf.basis.z * 1.2, 1.6, Color(0.6, 0.56, 0.5), 14))
	# the ivy parts like a curtain
	for k in _vines.size():
		var v := _vines[k]
		var side := -1.0 if k < 2 else (1.0 if k > 2 else 0.0)
		var vt := v.create_tween()
		vt.tween_interval(0.4)
		vt.tween_property(v, "rotation:z", side * 0.9, 2.0).set_trans(Tween.TRANS_SINE)
		vt.parallel().tween_property(v, "position:x", v.position.x + side * 0.9, 2.0)
		if side == 0.0:
			vt.parallel().tween_property(v, "scale", Vector3(1, 0.35, 1), 2.0)
	for c in get_children():
		var l := c.get_node_or_null("DoorLight") as OmniLight3D
		if l != null:
			create_tween().tween_property(l, "light_energy", 2.2, 3.0)


# ================================================================ the grotto

func _build_grotto() -> void:
	var root := Node3D.new()
	root.name = "StarwellGrotto"
	root.position = _g
	add_child(root)
	var f := Vector3(facing.normalized().x, 0, facing.normalized().y)
	# --- the floor: mossy stone, with a collision slab
	var floor_mat := ML.shader_mat("res://shaders/rock.gdshader", {"moss_amount": 0.85, "stone_color": Color(0.32, 0.36, 0.4), "moss_color": Color(0.12, 0.34, 0.3), "ruin_detail": 0.5})
	var fl := ML.mesh_instance(ML.cylinder(R + 3.0, R + 3.0, 2.0, 64), floor_mat)
	fl.position = Vector3(0, -1.0, 0)
	root.add_child(fl)
	var body := StaticBody3D.new()
	root.add_child(body)
	var fcs := CollisionShape3D.new()
	var fcyl := CylinderShape3D.new()
	fcyl.radius = R + 3.0
	fcyl.height = 2.0
	fcs.shape = fcyl
	fcs.position = Vector3(0, -1.0, 0)
	body.add_child(fcs)
	# --- the walls: great dark stones with glowing cracks, closed all round
	var wall_mat := ML.shader_mat("res://shaders/rock.gdshader", {"moss_amount": 0.35, "stone_color": Color(0.22, 0.26, 0.32), "ruin_detail": 1.0, "rune_glow": 0.5, "rune_color": Color(0.35, 0.85, 1.0), "bump_strength": 1.6})
	var n := 26
	for k in n:
		var a := float(k) / n * TAU
		var r := R + _rng.randf_range(1.0, 3.0)
		var b := ML.mesh_instance(ML.lumpy_blob(1.0, 5600 + k, 0.3, 12, 18, 0.85), wall_mat)
		var s := _rng.randf_range(5.0, 7.0)
		b.scale = Vector3(s, _rng.randf_range(9.0, 12.0), s)
		b.position = Vector3(cos(a) * r, 5.0, sin(a) * r)
		b.rotation.y = _rng.randf() * TAU
		root.add_child(b)
	for k in 36:
		# invisible wall all the way round, so nobody slips between stones
		var a := float(k) / 36.0 * TAU
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(5.0, 40.0, 2.0)
		cs.shape = bs
		cs.position = Vector3(cos(a) * (R + 0.6), 18.0, sin(a) * (R + 0.6))
		cs.rotation.y = -a + PI * 0.5
		body.add_child(cs)
	var ccs := CollisionShape3D.new()
	var cbs := BoxShape3D.new()
	cbs.size = Vector3(R * 2.4, 2.0, R * 2.4)
	ccs.shape = cbs
	ccs.position = Vector3(0, 24.0, 0)
	body.add_child(ccs)
	# --- the ceiling: a dome of dark rock seen from inside, glittering with glowworms
	var ceil_mat := StandardMaterial3D.new()
	ceil_mat.albedo_color = Color(0.06, 0.08, 0.11)
	ceil_mat.roughness = 1.0
	ceil_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var dome := ML.mesh_instance(ML.lumpy_blob(1.0, 5700, 0.12, 20, 28, 0.9), ceil_mat)
	dome.scale = Vector3(R + 5.0, 18.0, R + 5.0)
	dome.position = Vector3(0, 6.0, 0)
	root.add_child(dome)
	var worm_items := []
	var worm_mesh := ML.sphere(0.06, 6, 4)
	for k in 900:
		var a := _rng.randf() * TAU
		var u := sqrt(_rng.randf()) * 0.95
		var p := Vector3(cos(a) * u * (R + 3.0), 0, sin(a) * u * (R + 3.0))
		p.y = 6.0 + 17.4 * sqrt(maxf(1.0 - u * u, 0.0)) - 0.4
		var sc := _rng.randf_range(0.6, 1.8)
		var col := Color(0.5, 0.95, 1.0).lerp(Color(0.8, 0.7, 1.0), _rng.randf())
		worm_items.append([Transform3D(Basis().scaled(Vector3.ONE * sc), p), col])
	var worm_mat := StandardMaterial3D.new()
	worm_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	worm_mat.vertex_color_use_as_albedo = true
	worm_mat.albedo_color = Color(1.6, 1.6, 1.6)
	root.add_child(_multimesh(worm_mesh, worm_mat, worm_items))
	# --- the pool: still water glowing from beneath, ringed with stones
	var pool_mat := StandardMaterial3D.new()
	pool_mat.albedo_color = Color(0.1, 0.35, 0.45, 0.85)
	pool_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pool_mat.emission_enabled = true
	pool_mat.emission = Color(0.15, 0.65, 0.8)
	pool_mat.emission_energy_multiplier = 0.9
	pool_mat.metallic = 0.6
	pool_mat.roughness = 0.05
	var pool := ML.mesh_instance(ML.disc(8.0, 48), pool_mat, false)
	pool.position = Vector3(0, 0.04, 0)
	root.add_child(pool)
	var ring_mat := ML.shader_mat("res://shaders/rock.gdshader", {"moss_amount": 0.7, "stone_color": Color(0.4, 0.42, 0.45), "moss_color": Color(0.15, 0.4, 0.32)})
	for k in 22:
		var a := float(k) / 22.0 * TAU
		var st := ML.mesh_instance(ML.lumpy_blob(0.6, 5800 + k, 0.25, 8, 12, 0.7), ring_mat)
		st.position = Vector3(cos(a) * 8.3, 0.1, sin(a) * 8.3)
		st.scale = Vector3(1.0, 0.55, 1.0) * _rng.randf_range(0.8, 1.3)
		root.add_child(st)
	var pool_light := OmniLight3D.new()
	pool_light.light_color = Color(0.3, 0.85, 1.0)
	pool_light.light_energy = 2.2
	pool_light.omni_range = 16.0
	pool_light.position = Vector3(0, 1.0, 0)
	root.add_child(pool_light)
	# --- the Starwell: a carved basin on an island, under a shaft of starlight
	var isle := _box(root, Vector3(3.2, 0.5, 3.2), Vector3(0, 0.25, 0), ring_mat)
	isle.rotation.y = PI * 0.25
	var well_mat := ML.shader_mat("res://shaders/rock.gdshader", {"moss_amount": 0.4, "stone_color": Color(0.62, 0.62, 0.6), "ruin_detail": 1.0, "rune_glow": 0.9, "rune_color": Color(0.7, 0.9, 1.0)})
	var well := ML.mesh_instance(ML.lathe([Vector2(0.0, 0.0), Vector2(0.55, 0.0), Vector2(0.4, 0.5), Vector2(0.45, 0.9), Vector2(0.9, 1.15), Vector2(0.95, 1.3), Vector2(0.7, 1.25), Vector2(0.0, 1.05)], 24), well_mat)
	well.position = Vector3(0, 0.5, 0)
	root.add_child(well)
	var star_mat := CK.glow(Color(0.85, 0.95, 1.0), 4.0)
	var star := ML.mesh_instance(ML.sphere(0.26, 16, 10), star_mat, false)
	star.position = Vector3(0, 2.2, 0)
	star.name = "WellStar"
	root.add_child(star)
	var beam_mat := StandardMaterial3D.new()
	beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	beam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	beam_mat.albedo_color = Color(0.55, 0.75, 1.0, 0.16)
	var beam := ML.mesh_instance(ML.cylinder(1.2, 2.2, 22.0, 24), beam_mat, false)
	beam.position = Vector3(0, 11.5, 0)
	root.add_child(beam)
	root.add_child(_posit(FX.rising_column(Color(0.7, 0.85, 1.0), 1.6, 20.0, 60), Vector3(0, 0.5, 0)))
	var well_light := OmniLight3D.new()
	well_light.light_color = Color(0.75, 0.88, 1.0)
	well_light.light_energy = 3.0
	well_light.omni_range = 12.0
	well_light.position = Vector3(0, 3.0, 0)
	root.add_child(well_light)
	var rest := _RestSpot.new()
	rest.owner_grotto = self
	rest.position = Vector3(0, 1.2, 0)
	root.add_child(rest)
	# --- seven crystal clusters, one for each note of the scale
	for k in CRYSTAL_NOTES:
		var a := float(k) / CRYSTAL_NOTES * TAU + 0.45
		var c := Vector3(cos(a), 0, sin(a)) * 17.0
		_crystal_cluster(root, c, k)
	# --- glowing mushrooms, moss and motes
	var cap := CK.mat("cap", Color(0.25, 0.3, 0.6), Color(0.3, 0.45, 1.0), 0.8)
	var stem := CK.mat("cap", Color(0.75, 0.8, 0.85), Color(0.3, 0.5, 0.7), 0.3)
	for k in 26:
		var a := _rng.randf() * TAU
		var r := _rng.randf_range(10.0, R - 2.5)
		var p := Vector3(cos(a) * r, 0, sin(a) * r)
		var h := _rng.randf_range(0.3, 1.6) * (2.5 if k < 5 else 1.0)
		var st := ML.mesh_instance(ML.cylinder(0.05 * h + 0.03, 0.08 * h + 0.04, h, 8), stem)
		st.position = p + Vector3(0, h * 0.5, 0)
		root.add_child(st)
		var cp := ML.mesh_instance(ML.lathe([Vector2(0.0, 0.0), Vector2(0.55, 0.0), Vector2(0.5, 0.15), Vector2(0.3, 0.32), Vector2(0.0, 0.38)], 14), cap)
		cp.scale = Vector3.ONE * (0.4 * h + 0.25)
		cp.position = p + Vector3(0, h, 0)
		root.add_child(cp)
	var motes := FX.orbit_motes(Color(0.6, 0.95, 1.0), R - 4.0, 10.0, 200, 0.08)
	root.add_child(motes)
	var haze := FogVolume.new()
	var hm := FogMaterial.new()
	hm.density = 0.035
	hm.albedo = Color(0.45, 0.75, 0.85)
	hm.emission = Color(0.02, 0.06, 0.09)
	haze.material = hm
	haze.size = Vector3(R * 2.0, 8.0, R * 2.0)
	haze.position = Vector3(0, 2.0, 0)
	root.add_child(haze)
	# --- the way back up: an arch at the edge, opposite the pool from where you arrive
	var arch_c := -f * (R - 2.4)
	var arch := Node3D.new()
	arch.position = arch_c
	arch.rotation.y = atan2(f.x, f.z)
	root.add_child(arch)
	var arch_mat := ML.shader_mat("res://shaders/rock.gdshader", {"moss_amount": 0.5, "stone_color": Color(0.5, 0.52, 0.55), "ruin_detail": 1.0, "rune_glow": 0.6, "rune_color": RUNE_COL})
	_box(arch, Vector3(0.9, 4.2, 1.0), Vector3(-1.8, 2.1, 0), arch_mat)
	_box(arch, Vector3(0.9, 4.2, 1.0), Vector3(1.8, 2.1, 0), arch_mat)
	_box(arch, Vector3(4.6, 0.9, 1.2), Vector3(0, 4.6, 0), arch_mat)
	var exit_veil := MeshInstance3D.new()
	var eq := QuadMesh.new()
	eq.size = Vector2(2.7, 3.8)
	exit_veil.mesh = eq
	var ev_mat := _veil_mat.duplicate() as ShaderMaterial
	ev_mat.set_shader_parameter("open_amount", 1.0)
	exit_veil.material_override = ev_mat
	exit_veil.position = Vector3(0, 2.0, -0.2)
	arch.add_child(exit_veil)
	_exit_area = _trigger(arch, Vector3(0, 1.6, -0.4), Vector3(2.6, 3.0, 1.0))
	_exit_area.monitoring = true
	_exit_area.body_entered.connect(func(b: Node3D) -> void:
		if b.is_in_group("player"):
			_go_up())
	# where you arrive: in front of that arch (far enough out that the camera
	# behind you isn't caught in the shimmer), facing the pool
	_entry_in = _g + arch_c + f * 6.5 + Vector3(0, 0.3, 0)
	_entry_yaw = atan2(-f.x, -f.z)
	_out_pos = _door_xf * Vector3(0, 0.4, 6.0)
	var fo := _door_xf.basis.z
	_out_yaw = atan2(-fo.x, -fo.z)


func _crystal_cluster(root: Node3D, c: Vector3, k: int) -> void:
	var sc: Array = GameState.REGION_SCALES[0]
	var note: int = sc[k]
	var col: Color = GameState.NOTE_COLORS[note]
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(col.r, col.g, col.b, 0.75)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = 1.2
	m.roughness = 0.1
	m.metallic = 0.3
	var node := Node3D.new()
	node.position = c
	root.add_child(node)
	for j in 5:
		var h := _rng.randf_range(1.2, 3.4) * (1.4 if j == 0 else 1.0)
		var cr := ML.mesh_instance(ML.cylinder(0.0, _rng.randf_range(0.22, 0.38), h, 6), m)
		cr.position = Vector3(_rng.randf_range(-0.6, 0.6), h * 0.45, _rng.randf_range(-0.6, 0.6))
		cr.rotation = Vector3(_rng.randf_range(-0.35, 0.35), _rng.randf() * TAU, _rng.randf_range(-0.35, 0.35))
		node.add_child(cr)
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = 0.9
	l.omni_range = 6.0
	l.position = Vector3(0, 1.6, 0)
	node.add_child(l)
	var t := _CrystalTarget.new()
	t.owner_grotto = self
	t.index = _crystals.size()
	t.position = Vector3(0, 1.4, 0)
	node.add_child(t)
	var bs := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.9
	cyl.height = 3.0
	cs.shape = cyl
	cs.position = Vector3(0, 1.5, 0)
	bs.add_child(cs)
	node.add_child(bs)
	_crystals.append({"node": node, "mat": m, "light": l, "note": note, "glow": 0.0})


## A crystal was struck: it rings its own note and flares.
func ring_crystal(i: int) -> void:
	var c: Dictionary = _crystals[i]
	c["glow"] = 1.0
	Audio.play_note(int(c["note"]), -3.0)
	var at := (c["node"] as Node3D).global_position + Vector3(0, 1.6, 0)
	FX.sparkle_burst(get_parent(), at, GameState.NOTE_COLORS[int(c["note"])], 18, 2.5, 0.14)


## Resting at the Starwell: Harmony and the Empowered Chord are restored.
func rest() -> void:
	GameState.heal_full()
	GameState.add_empower(GameState.EMPOWER_MAX)
	Audio.play("restore", -4.0, 1.25)
	var at := _g + Vector3(0, 2.2, 0)
	FX.sparkle_burst(get_parent(), at, Color(0.8, 0.92, 1.0), 50, 4.0, 0.18)
	FX.flash(get_parent(), at, Color(0.8, 0.92, 1.0), 3.0, 0.5, 3.0)
	GameState.show_message("Starlight pours from the well. Your Harmony and the Empowered Chord are restored.", 3.5)


func _process(delta: float) -> void:
	_t += delta
	for c in _crystals:
		var g: float = c["glow"]
		if g > 0.0:
			g = maxf(g - delta * 0.8, 0.0)
			c["glow"] = g
		(c["mat"] as StandardMaterial3D).emission_energy_multiplier = 1.2 + 0.25 * sin(_t * 1.5 + float(c["note"])) + g * 5.0
		(c["light"] as OmniLight3D).light_energy = 0.9 + g * 3.0
	var star := find_child("WellStar", true, false) as Node3D
	if star != null:
		star.position.y = 2.2 + sin(_t * 1.2) * 0.12
		star.scale = Vector3.ONE * (1.0 + sin(_t * 2.6) * 0.1)
	# the whisper stones whisper when you're near and the door is still shut
	if door_open:
		return
	var pl := get_tree().get_first_node_in_group("player") as Node3D
	if pl == null:
		return
	_whisper_t -= delta
	for k in 3:
		if _lit[k]:
			continue
		var s: Dictionary = _stones[k]
		var d := pl.global_position.distance_to(s["pos"])
		var near := clampf(1.0 - d / 14.0, 0.0, 1.0)
		(s["light"] as OmniLight3D).light_energy = 0.25 + near * (0.6 + 0.4 * sin(_t * 4.0))
		if d < 12.0 and _whisper_t <= 0.0:
			_whisper_t = 4.0
			Audio.play_at("wisp_chime", s["pos"], -16.0, 0.6 + k * 0.1)
	if not _hint_shown and pl.global_position.distance_to(_door_xf.origin) < 7.0:
		_hint_shown = true
		GameState.show_message("An old doorway, sealed and veiled in ivy. Three runes over it are dark.\nSomewhere close by, three stones are whispering.", 5.0)


# ================================================================ going down and up

func _go_down() -> void:
	if _busy:
		return
	_travel(_entry_in, _entry_yaw, true)


## Debug: inside the grotto, put the traveler a few steps from the way-out
## arch, facing it.
func debug_to_exit() -> void:
	var pl := get_tree().get_first_node_in_group("player") as Node3D
	if pl == null or pl.global_position.y > _g.y + 30.0:
		return
	var back := (_entry_in - _g)
	back.y = 0.0
	var f := back.normalized()
	pl.call("respawn_at", _entry_in - f * 3.0)
	pl.call("set_view", atan2(-f.x, -f.z), -0.08)


func _go_up() -> void:
	if _busy:
		return
	_travel(_out_pos, _out_yaw, false)


func _travel(to: Vector3, yaw: float, down: bool) -> void:
	_busy = true
	var pl := get_tree().get_first_node_in_group("player") as Node3D
	var hud := get_tree().get_first_node_in_group("hud")
	if pl == null:
		_busy = false
		return
	pl.call("set_control", false)
	Audio.play("whoosh_fall", -6.0, 1.4 if down else 1.7)
	if hud != null:
		(hud.get("_fade") as ColorRect).color = Color(0.85, 0.95, 1.0, 0.0)
		await (hud.call("fade_to", 1.0, 0.55) as Tween).finished
	if down:
		# deep under the forest: don't let the traveler be "rescued" from the water far above
		_saved_water = float(pl.get("water_y"))
		_saved_fall = float(pl.get("fall_y"))
		pl.set("water_y", _g.y - 60.0)
		pl.set("fall_y", _g.y - 40.0)
	else:
		pl.set("water_y", _saved_water)
		pl.set("fall_y", _saved_fall)
	pl.call("respawn_at", to)
	pl.call("set_view", yaw, -0.08)
	await get_tree().create_timer(0.25).timeout
	if hud != null:
		hud.call("fade_to", 0.0, 0.9)
	pl.call("set_control", true)
	if down:
		Audio.play("shimmer", -6.0, 0.8)
		if GameState.progress.get("secret_starwell", false) != true:
			GameState.unlock("secret_starwell")
			if hud != null:
				hud.call("show_title", "The Starwell Grotto", "SECRET AREA FOUND", 4.0)
		else:
			GameState.show_message("The Starwell Grotto", 2.0)
	await get_tree().create_timer(1.0).timeout
	_busy = false


func get_prompt() -> String:
	return "Examine the old doorway" if not door_open else ""


func get_interact_point() -> Vector3:
	return _door_xf * Vector3(0, 1.2, 1.6)


func interact() -> void:
	if door_open:
		return
	var lit := _lit.count(true)
	GameState.show_message("An old doorway, sealed and veiled in ivy. %d of its three runes are lit.\nSomewhere close by, stones are whispering. Strike them with a note." % lit, 5.0)


# ================================================================ small helpers

func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := ML.mesh_instance(ML.box(size), mat)
	mi.position = pos
	parent.add_child(mi)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	body.add_child(cs)
	mi.add_child(body)
	return mi


func _trigger(parent: Node3D, pos: Vector3, size: Vector3) -> Area3D:
	var a := Area3D.new()
	a.collision_layer = 0
	a.collision_mask = 2
	a.monitorable = false
	a.monitoring = false
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	a.add_child(cs)
	a.position = pos
	parent.add_child(a)
	return a


func _posit(n: Node3D, p: Vector3) -> Node3D:
	n.position = p
	return n


func _multimesh(mesh: Mesh, mat: Material, items: Array) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = items.size()
	for i in items.size():
		mm.set_instance_transform(i, items[i][0])
		mm.set_instance_color(i, items[i][1])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mmi


# ================================================================ note targets

## A whisper stone's ear: notes that strike it wake the stone.
class _WhisperTarget extends Area3D:
	var owner_grotto: Node
	var index := 0

	func _ready() -> void:
		add_to_group("note_target")
		collision_layer = 8
		collision_mask = 0
		monitoring = false
		var cs := CollisionShape3D.new()
		var sh := SphereShape3D.new()
		sh.radius = 0.9
		cs.shape = sh
		add_child(cs)

	func get_target_point() -> Vector3:
		return global_position

	func on_note_hit(n: int, _pos: Vector3) -> void:
		owner_grotto.call("wake_stone", index, n)


## A crystal cluster's ear: it rings its note when struck.
class _CrystalTarget extends Area3D:
	var owner_grotto: Node
	var index := 0

	func _ready() -> void:
		add_to_group("note_target")
		collision_layer = 8
		collision_mask = 0
		monitoring = false
		var cs := CollisionShape3D.new()
		var sh := SphereShape3D.new()
		sh.radius = 1.3
		cs.shape = sh
		add_child(cs)

	func get_target_point() -> Vector3:
		return global_position

	func on_note_hit(_n: int, _pos: Vector3) -> void:
		owner_grotto.call("ring_crystal", index)


## The Starwell: rest here.
class _RestSpot extends Node3D:
	var owner_grotto: Node

	func _ready() -> void:
		add_to_group("interactable")

	func get_prompt() -> String:
		return "Rest at the Starwell"

	func get_interact_point() -> Vector3:
		return global_position

	func interact() -> void:
		owner_grotto.call("rest")
