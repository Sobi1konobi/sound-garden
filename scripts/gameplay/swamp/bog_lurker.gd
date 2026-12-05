extends "res://scripts/gameplay/swamp/swamp_creature.gd"
## The Bog Lurker: a great armoured swamp-gator. It drifts just under the
## surface with only its eyes and the ridges of its back showing, closes in
## on anyone near the water, then surges up and lunges with a snap of its
## jaws. Its back is plated: flute notes glance off, but the violin's beam
## wears through, and after a lunge it hangs dazed at the surface with its
## jaws open, when B strikes home. Hold its note on the violin to calm it;
## a calmed lurker floats still and broad-backed, and you can stand on it.

enum L { LURK, RISE, LUNGE, EXPOSED, SINK, CALM }

var _state := L.LURK
var _cd := 2.0
var _lunge_dir := Vector3.FORWARD
var _water := 0.0
var _depth := 0.0             # how far under the surface the body rides (0 = surfaced)
var _rig: Node3D
var _jaw_up: Node3D
var _jaw_lo: Node3D
var _tail: Array[Node3D] = []
var _legs: Array[Node3D] = []
var _eye_mat: StandardMaterial3D
var _bit := false
var _bubble_t := 0.0
var _back_body: StaticBody3D
var roam := 15.0


func _init() -> void:
	combo_notes = 4
	flying = true
	hp = 5
	body_radius = 0.75
	target_height = 0.25
	aggro_range = 18.0
	walk_speed = 1.4
	label_height = 1.7


func _build() -> void:
	calm_note = pick_calm_note(int(absf(home.x * 3.0 + home.z * 7.0)))
	_water = 0.0
	_rig = Node3D.new()
	_visual.add_child(_rig)
	var skin := CK.mat("chitin", Color(0.2, 0.24, 0.14))
	skin.roughness = 0.5
	var belly := CK.mat("cap", Color(0.55, 0.52, 0.36))
	var scute := CK.mat("bark", Color(0.16, 0.19, 0.1))
	var moss := CK.mat("velvet", Color(0.22, 0.34, 0.12))
	_flash_mats.append(skin)
	_flash_mats.append(scute)
	# body
	_rig.add_child(_mi(CK.ellipsoid(0.62, 0.34, 1.55, 12, 20), skin, Vector3(0, 0, 0)))
	_rig.add_child(_mi(CK.ellipsoid(0.55, 0.2, 1.4, 10, 18), belly, Vector3(0, -0.14, 0)))
	# rows of plated scutes down the back
	for k in 11:
		var z := -1.15 + k * 0.24
		var w := 0.48 * (1.0 - absf(z) / 1.8)
		for side: float in [-1.0, 0.0, 1.0]:
			var s := 0.11 if side != 0.0 else 0.13
			_rig.add_child(_mi(CK.ellipsoid(s, s * 0.9, s * 1.3, 5, 8), scute, Vector3(side * w * 0.6, 0.3 - absf(side) * 0.05, z)))
	for k in 4:
		var mp := Vector3(randf_range(-0.3, 0.3), 0.27, randf_range(-1.0, 0.9))
		_rig.add_child(_mi(CK.ellipsoid(randf_range(0.15, 0.28), 0.05, randf_range(0.18, 0.32), 5, 8), moss, mp))
	# head: a broad skull, the long snout (upper jaw) and the lower jaw
	var head := Node3D.new()
	head.position = Vector3(0, 0.05, -1.5)
	_rig.add_child(head)
	head.add_child(_mi(CK.ellipsoid(0.46, 0.27, 0.5, 10, 16), skin, Vector3.ZERO))
	_jaw_up = Node3D.new()
	_jaw_up.position = Vector3(0, 0.05, -0.25)
	head.add_child(_jaw_up)
	_jaw_up.add_child(_mi(CK.ellipsoid(0.33, 0.13, 0.85, 10, 16), skin, Vector3(0, 0, -0.75)))
	_jaw_up.add_child(_mi(CK.ellipsoid(0.06, 0.05, 0.06, 5, 6), skin, Vector3(0.12, 0.12, -1.45)))
	_jaw_up.add_child(_mi(CK.ellipsoid(0.06, 0.05, 0.06, 5, 6), skin, Vector3(-0.12, 0.12, -1.45)))
	_jaw_lo = Node3D.new()
	_jaw_lo.position = Vector3(0, -0.08, -0.2)
	head.add_child(_jaw_lo)
	_jaw_lo.add_child(_mi(CK.ellipsoid(0.3, 0.09, 0.82, 10, 16), belly, Vector3(0, -0.04, -0.72)))
	var teeth := FL.Buf.new()
	for k in 8:
		var z := -0.25 - k * 0.15
		for side: float in [-1.0, 1.0]:
			var x := side * (0.28 - k * 0.012)
			CK.thorn_into(teeth, Vector3(x, -0.05, z), Vector3(side * 0.15, -1, 0), 0.12, 0.022, Vector3.ZERO, 3)
	_jaw_up.add_child(_mi(teeth.to_mesh(), ML.std(Color(0.9, 0.86, 0.72), 0.4), Vector3(0, 0, -0.1)))
	var teeth_lo := FL.Buf.new()
	for k in 7:
		var z := -0.3 - k * 0.15
		for side: float in [-1.0, 1.0]:
			CK.thorn_into(teeth_lo, Vector3(side * (0.25 - k * 0.012), 0.0, z), Vector3(side * 0.1, 1, 0), 0.1, 0.02, Vector3.ZERO, 3)
	_jaw_lo.add_child(_mi(teeth_lo.to_mesh(), ML.std(Color(0.9, 0.86, 0.72), 0.4), Vector3.ZERO))
	# bulging eyes on top of the head: they're all you see when it lurks
	_eye_mat = CK.glow(Color(1.0, 0.82, 0.2), 3.5)
	for side: float in [-1.0, 1.0]:
		head.add_child(_mi(CK.ellipsoid(0.12, 0.1, 0.13, 8, 10), skin, Vector3(side * 0.2, 0.24, 0.0)))
		var eye := _mi(CK.ellipsoid(0.07, 0.07, 0.05, 8, 10), _eye_mat, Vector3(side * 0.21, 0.27, -0.09))
		head.add_child(eye)
		head.add_child(_mi(ML.box(Vector3(0.012, 0.09, 0.012)), ML.std(Color(0.02, 0.02, 0.02), 0.3), Vector3(side * 0.21, 0.27, -0.14)))
	# the tail: a chain of segments with a crest that sweeps from side to side
	var parent: Node3D = _rig
	var z0 := 1.35
	for k in 7:
		var seg := Node3D.new()
		seg.position = Vector3(0, 0, z0 if k == 0 else 0.38)
		parent.add_child(seg)
		var s := 1.0 - k * 0.12
		seg.add_child(_mi(CK.ellipsoid(0.38 * s, 0.24 * s, 0.32, 8, 12), skin, Vector3(0, 0, 0.15)))
		seg.add_child(_mi(CK.ellipsoid(0.05, 0.1 * s + 0.04, 0.12, 5, 8), scute, Vector3(0, 0.24 * s, 0.15)))
		_tail.append(seg)
		parent = seg
	# four splayed legs with claws
	for side: float in [-1.0, 1.0]:
		for front: float in [-1.0, 1.0]:
			var leg := Node3D.new()
			leg.position = Vector3(side * 0.55, -0.1, front * -0.85)
			_rig.add_child(leg)
			var pts := CK.curve(Vector3.ZERO, Vector3(side * 0.8, -0.5, -front * 0.1), 0.6, Vector3(0, -0.15, 0), 4)
			leg.add_child(ML.mesh_instance(CK.tube(pts, CK.taper(pts.size(), 0.14, 0.08), 8), skin))
			var claws := FL.Buf.new()
			for c in 3:
				CK.thorn_into(claws, pts[pts.size() - 1], Vector3(side * 0.3 + (c - 1) * 0.3, -0.3, -0.6).normalized(), 0.14, 0.02, Vector3.ZERO, 3)
			leg.add_child(ML.mesh_instance(claws.to_mesh(), ML.std(Color(0.1, 0.09, 0.07), 0.4)))
			_legs.append(leg)
	_visual.scale = Vector3.ONE * 1.15
	# its broad back can be stood on once it is calm
	_back_body = StaticBody3D.new()
	_back_body.collision_layer = 0
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(1.3, 0.4, 3.2)
	cs.shape = bx
	cs.position = Vector3(0, 0.15, 0)
	_back_body.add_child(cs)
	_visual.add_child(_back_body)
	_set_target(false)


func _mi(mesh: Mesh, mat: Material, pos: Vector3) -> MeshInstance3D:
	var m := ML.mesh_instance(mesh, mat)
	m.position = pos
	return m


func _set_target(on: bool) -> void:
	for g in ["note_target", "violin_target"]:
		if on and not is_in_group(g):
			add_to_group(g)
		elif not on and is_in_group(g):
			remove_from_group(g)


func _label_ok() -> bool:
	return _state != L.LURK


func get_target_point() -> Vector3:
	return global_position + Vector3(0, 0.3 - _depth, 0) + facing() * 0.6


func _in_water(p: Vector3) -> bool:
	return ground_at(p) < _water - 0.45


func _think(delta: float) -> void:
	_cd = maxf(_cd - delta, 0.0)
	var active := player_active()
	var to_p := flat_dir(_player.global_position) if _player != null else Vector3.ZERO
	var dist := player_dist()
	match _state:
		L.LURK:
			_depth = move_toward(_depth, 0.3, delta)
			var want := Vector3.ZERO
			if active and dist < aggro_range and _player.global_position.distance_to(home) < roam + 8.0:
				want = to_p * 2.8
				face(to_p, delta * 3.0)
				if dist < 6.8 and _cd <= 0.0:
					_state = L.RISE
					set_state_time()
					Audio.play_at("gloop", global_position, 0.0, 0.7)
					windup(0.45)
					fx_lane(global_position, to_p, 6.5, 2.2, 0.55)
			else:
				var back := flat_dir(home)
				if global_position.distance_to(home) > 2.0:
					want = back * 1.6
					face(back, delta * 2.0)
				else:
					face(Vector3(cos(_t * 0.2), 0, sin(_t * 0.2)), delta * 0.5)
			_swim(want, delta)
		L.RISE:
			_depth = move_toward(_depth, 0.0, delta * 1.2)
			face(to_p, delta * 10.0)
			_jaw_open(0.3)
			if _state_t > 0.45:
				_state = L.LUNGE
				set_state_time()
				_lunge_dir = to_p if to_p != Vector3.ZERO else facing()
				_bit = false
				_set_target(true)
				Audio.play_at("hiss", global_position, 2.0, 0.6)
				FX.burst(get_parent(), global_position + Vector3(0, 0.2, 0), Color(0.5, 0.5, 0.4), 18, 4.0, 0.25)
		L.LUNGE:
			_jaw_open(1.0 if _state_t < 0.3 else 0.0)
			var step := _lunge_dir * 10.5 * delta
			var next := global_position + step
			if _in_water(next) or ground_at(next) < _water + 0.3:
				global_position = next
			if not _bit and _player != null and (_player.global_position + Vector3(0, 0.6, 0)).distance_to(global_position + facing() * 1.9 + Vector3(0, 0.2, 0)) < 1.5:
				_bit = true
				_player.call("take_hit", global_position)
				Audio.play_at("snap", global_position, 2.0)
				fx_swipe(global_position + facing() * 1.2 + Vector3(0, 0.5, 0), facing(), Color(0.85, 0.95, 0.6), 1.4)
			if _state_t > 0.3 and not _bit and _state_t < 0.34:
				Audio.play_at("snap", global_position, -2.0, 1.1)
			if _state_t > 0.5:
				_state = L.EXPOSED
				set_state_time()
				show_hint("The lurker hangs dazed at the surface - play its combo before it sinks!\nIf it dives, finish the combo the next time it comes up.", "hint_lurker")
		L.EXPOSED:
			_jaw_open(0.7)
			_rig.rotation.z = sin(_t * 9.0) * 0.12
			if _state_t > 1.9:
				_state = L.SINK
				set_state_time()
		L.SINK:
			_jaw_open(0.0)
			_rig.rotation.z = 0.0
			_depth = move_toward(_depth, 0.3, delta * 0.8)
			if _state_t > 0.5:
				_state = L.LURK
				_cd = randf_range(2.2, 3.4)
				_set_target(false)
				_label.visible = false
	_settle_y()


func _swim(v: Vector3, delta: float) -> void:
	if v == Vector3.ZERO:
		return
	var next := global_position + v * delta
	if _in_water(next) and next.distance_to(home) < roam + 2.0:
		global_position = next


func _settle_y() -> void:
	global_position.y = _water - 0.12 - _depth


func _jaw_open(amount: float) -> void:
	_jaw_up.rotation.x = lerpf(_jaw_up.rotation.x, amount * 0.35, 0.3)
	_jaw_lo.rotation.x = lerpf(_jaw_lo.rotation.x, -amount * 0.55, 0.3)


func _on_note(n: int, _pos: Vector3) -> void:
	FX.burst(get_parent(), get_target_point(), GameState.NOTE_COLORS[n], 8, 2.0)


func _on_calm() -> void:
	_state = L.CALM
	_set_target(false)
	_depth = 0.0
	_jaw_open(0.0)
	_rig.rotation.z = 0.0
	_back_body.collision_layer = 1
	_back_body.add_to_group("puzzle_ground")


func _calm_move(delta: float) -> void:
	# a calm lurker floats still and broad-backed: a stepping stone
	_depth = move_toward(_depth, 0.0, delta)
	_settle_y()


func _ally_move(delta: float) -> void:
	var tgt = _charm.get("ally_target")
	if tgt != null and is_instance_valid(tgt):
		face(flat_dir((tgt as Node3D).global_position), delta * 6.0)
	_depth = 0.0
	_settle_y()


func _animate(delta: float) -> void:
	var swim := 1.0 if _state == L.LURK or _state == L.LUNGE else 0.35
	if _state == L.CALM:
		swim = 0.15
	for k in _tail.size():
		_tail[k].rotation.y = sin(_t * (2.2 + swim * 2.0) - k * 0.7) * (0.12 + swim * 0.12) * (0.5 + k * 0.15)
	for k in _legs.size():
		_legs[k].rotation.y = sin(_t * 4.0 + k * 1.7) * 0.4 * swim
	_eye_mat.emission_energy_multiplier = 3.5 if is_hostile() else 1.2
	# a trail of bubbles while it lurks
	_bubble_t -= delta
	if _bubble_t <= 0.0 and _state == L.LURK and is_hostile():
		_bubble_t = randf_range(0.5, 1.1)
		FX.burst(get_parent(), global_position + Vector3(randf_range(-0.4, 0.4), 0.35, 0), Color(0.75, 0.8, 0.6), 3, 0.6, 0.1)
