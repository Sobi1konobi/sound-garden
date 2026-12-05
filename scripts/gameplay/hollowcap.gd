extends "res://scripts/gameplay/forest_creature.gd"
## A Hollowcap: a sullen toadstool that shuffles about the Mosslight Hollow.
## When you come close its cap swells and it puffs out drifting spores of
## dissonance that float after you (a note pops them). Then it clamps its
## cap down to hide - notes glance off - before peeking out again, gills
## glowing. Three notes while it peeks calm it.
## Its second trick, when you keep your distance: it screws itself down into
## the earth, tunnels toward you as a trail of heaving soil, and bursts up
## right under you in a ring of spores - then stands dazed, gills open.

enum S { IDLE, SWELL, PUFF, CLOSED, OPEN, BURROW, TUNNEL, ERUPT }
const FoeBlast := preload("res://scripts/gameplay/foe_blast.gd")
var _burrow_cd := 5.0
var _sink := 0.0          # 0 standing .. 1 fully underground
var _trail_t := 0.0

var _s := S.IDLE
var _cd := 2.0
var _cap: Node3D
var _gills_mat: StandardMaterial3D
var _cap_mat: StandardMaterial3D
var _spot_mat: StandardMaterial3D
var _stem_mat: StandardMaterial3D
var _eye_mat: StandardMaterial3D
var _face: Node3D
var _happy: Node3D
var _feet: Array[Node3D] = []
var _arms: Array[Node3D] = []
var _gait := 0.0
var _squash := 0.0
var _rig: Node3D


func _init() -> void:
	combo_notes = 4
	hp = 3
	dissonance = 3
	target_height = 1.0
	body_radius = 0.7
	walk_speed = 0.9
	aggro_range = 11.0


func _build() -> void:
	_stem_mat = CK.mat("cap", Color(0.86, 0.8, 0.7))
	_cap_mat = CK.mat("cap", Color(0.36, 0.17, 0.42))
	_spot_mat = CK.glow(Color(0.9, 0.5, 1.0), 1.6)
	_gills_mat = CK.glow(Color(0.8, 0.3, 0.9), 0.6)
	_gills_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_flash_mats.append(_stem_mat)
	_flash_mats.append(_cap_mat)
	_rig = Node3D.new()
	_rig.scale = Vector3.ONE * 1.35
	_visual.add_child(_rig)
	_cd = randf_range(2.0, 6.0)
	var body := Node3D.new()
	_rig.add_child(body)
	# a plump, slightly bulbous stem
	var stem := ML.lathe([Vector2(0.0, 0.05), Vector2(0.3, 0.08), Vector2(0.36, 0.22), Vector2(0.34, 0.42), Vector2(0.27, 0.62), Vector2(0.24, 0.78), Vector2(0.0, 0.8)], 28)
	body.add_child(ML.mesh_instance(stem, _stem_mat))
	# a skirt (annulus) under the cap
	var skirt := ML.lathe([Vector2(0.24, 0.66), Vector2(0.33, 0.62), Vector2(0.36, 0.57), Vector2(0.3, 0.6), Vector2(0.24, 0.62)], 28)
	body.add_child(ML.mesh_instance(skirt, _stem_mat))
	# the cap: a broad dome with a rolled rim, glowing spots and gills below
	_cap = Node3D.new()
	_cap.position = Vector3(0, 0.74, 0)
	body.add_child(_cap)
	var dome := ML.lathe([Vector2(0.0, -0.02), Vector2(0.62, -0.06), Vector2(0.74, 0.0), Vector2(0.76, 0.07), Vector2(0.68, 0.2), Vector2(0.5, 0.34), Vector2(0.26, 0.42), Vector2(0.0, 0.45)], 36)
	_cap.add_child(ML.mesh_instance(dome, _cap_mat))
	var gills := FL.Buf.new()
	for k in 40:
		var a := float(k) / 40.0 * TAU
		var d := Vector3(cos(a), 0, sin(a))
		var n := Vector3(-sin(a), 0, cos(a))
		var i0 := gills.add(d * 0.2 + Vector3(0, -0.01, 0), n, Vector2(0, 0), Color(1, 1, 1))
		var i1 := gills.add(d * 0.72 + Vector3(0, -0.03, 0), n, Vector2(1, 0), Color(1, 1, 1))
		var i2 := gills.add(d * 0.6 + Vector3(0, -0.09, 0), n, Vector2(1, 1), Color(1, 1, 1))
		var i3 := gills.add(d * 0.22 + Vector3(0, -0.06, 0), n, Vector2(0, 1), Color(1, 1, 1))
		gills.quad(i0, i1, i2, i3)
	_cap.add_child(ML.mesh_instance(gills.to_mesh(), _gills_mat, false))
	var rng := RandomNumberGenerator.new()
	rng.seed = randi()
	var spot := CK.ellipsoid(1.0, 0.25, 1.0, 8, 14)
	for k in 11:
		var a := rng.randf() * TAU
		var r := rng.randf_range(0.12, 0.66)
		# sit each spot on the dome's surface
		var y := 0.45 * (1.0 - pow(r / 0.76, 2.2)) + 0.02
		var s := ML.mesh_instance(spot, _spot_mat, false)
		var sz := rng.randf_range(0.05, 0.1)
		s.scale = Vector3(sz, sz, sz)
		s.position = Vector3(cos(a) * r, y, sin(a) * r)
		s.basis = Basis(Quaternion(Vector3.UP, Vector3(cos(a) * r * 0.9, 0.6, sin(a) * r * 0.9).normalized())).scaled(Vector3(sz, sz, sz))
		_cap.add_child(s)
	# a grumpy face on the stem (front is -Z)
	_face = Node3D.new()
	body.add_child(_face)
	_eye_mat = CK.glow(Color(1.0, 0.45, 0.85), 3.0)
	CK.eyes(_face, Vector3(0, 0.46, -0.3), 0.2, 0.06, _eye_mat)
	var brow := FL.Buf.new()
	for side: float in [-1.0, 1.0]:
		var bp: Array[Vector3] = [Vector3(side * 0.16, 0.56, -0.27), Vector3(side * 0.05, 0.52, -0.33)]
		CK.tube_into(brow, bp, CK.taper(2, 0.02, 0.014), 6)
	var frown: Array[Vector3] = []
	for i in 7:
		var a := float(i) / 6.0 * PI
		frown.append(Vector3(cos(a) * 0.07, 0.31 + sin(a) * 0.03, -0.33))
	CK.tube_into(brow, frown, CK.taper(7, 0.012, 0.012), 6)
	_face.add_child(ML.mesh_instance(brow.to_mesh(), ML.std(Color(0.25, 0.14, 0.2), 0.6), false))
	_happy = Node3D.new()
	_happy.visible = false
	var hb := FL.Buf.new()
	for side: float in [-1.0, 1.0]:
		var hpts: Array[Vector3] = []
		for i in 7:
			var a := float(i) / 6.0 * PI
			hpts.append(Vector3(side * 0.1 + cos(a) * 0.045, 0.45 + sin(a) * 0.035, -0.33))
		CK.tube_into(hb, hpts, CK.taper(7, 0.012, 0.012), 6)
	var smile: Array[Vector3] = []
	for i in 7:
		var a := PI + float(i) / 6.0 * PI
		smile.append(Vector3(cos(a) * 0.07, 0.36 + sin(a) * 0.035, -0.335))
	CK.tube_into(hb, smile, CK.taper(7, 0.012, 0.012), 6)
	_happy.add_child(ML.mesh_instance(hb.to_mesh(), ML.std(Color(0.25, 0.14, 0.2), 0.6), false))
	body.add_child(_happy)
	# stubby root arms and feet
	for side: float in [-1.0, 1.0]:
		var arm := Node3D.new()
		arm.position = Vector3(side * 0.3, 0.4, 0)
		var ab := FL.Buf.new()
		var ap := CK.curve(Vector3.ZERO, Vector3(side, -0.6, -0.2), 0.24, Vector3(0, -0.06, -0.04), 5)
		CK.tube_into(ab, ap, CK.taper(ap.size(), 0.05, 0.025), 8)
		arm.add_child(ML.mesh_instance(ab.to_mesh(), _stem_mat))
		body.add_child(arm)
		_arms.append(arm)
		var foot := Node3D.new()
		foot.position = Vector3(side * 0.16, 0.1, 0)
		var fm := ML.mesh_instance(CK.ellipsoid(0.12, 0.07, 0.16, 8, 14), _stem_mat)
		fm.position = Vector3(0, -0.04, -0.04)
		foot.add_child(fm)
		_rig.add_child(foot)
		_feet.append(foot)
	# a faint glow beneath the cap
	var light := OmniLight3D.new()
	light.light_color = Color(0.85, 0.45, 1.0)
	light.light_energy = 0.5
	light.omni_range = 3.5
	light.position = Vector3(0, 0.55, 0)
	_rig.add_child(light)


func _think(delta: float) -> void:
	var d := player_dist()
	_cd -= delta
	_burrow_cd -= delta
	match _s:
		S.IDLE:
			_wander(delta, 5.0, walk_speed)
			if _move_dir.length() > 0.1:
				face(_move_dir, delta * 4.0)
			if player_active() and d < aggro_range + 5.0 and d > 5.5 and _burrow_cd <= 0.0 and _cd <= 0.0:
				_go(S.BURROW)
				windup(0.7)
				Audio.play_at("hiss", global_position, -4.0, 0.5)
				show_hint("The Hollowcap is burrowing! Watch for the moving soil - and get out of the ring when it bursts up.", "hint_hollowcap_burrow")
			elif player_active() and d < aggro_range:
				face(flat_dir(_player.global_position), delta * 6.0)
				_move_dir = Vector3.ZERO
				if _cd <= 0.0:
					_go(S.SWELL)
					Audio.play_at("hiss", global_position, -6.0, 0.7)
					windup(1.1)
		S.SWELL:
			face(flat_dir(_player.global_position), delta * 6.0)
			if _state_t > 1.1:
				_go(S.PUFF)
				_puff()
		S.PUFF:
			if _state_t > 0.4:
				_go(S.CLOSED)
		S.CLOSED:
			if _state_t > 2.2:
				_go(S.OPEN)
		S.OPEN:
			if player_active() and d < aggro_range:
				face(flat_dir(_player.global_position), delta * 4.0)
			if _state_t > 3.2:
				_cd = randf_range(3.0, 5.0)
				_go(S.IDLE)
		S.BURROW:
			# twisting down into the ground
			_sink = clampf(_state_t / 0.7, 0.0, 1.0)
			_visual.rotation.y += delta * 14.0 * _sink
			if int(_state_t * 10.0) % 2 == 0:
				FX.burst(get_parent(), global_position + Vector3(0, 0.2, 0), Color(0.42, 0.32, 0.22), 3, 2.0, 0.18)
			if _state_t > 0.75:
				_go(S.TUNNEL)
				collision_layer = 0
				Audio.play_at("thud", global_position, -6.0, 0.6)
		S.TUNNEL:
			# a ridge of soil races toward the traveler
			_sink = 1.0
			if _player != null:
				_move_dir = flat_dir(_player.global_position)
				_speed = 4.6
			_trail_t -= delta
			if _trail_t <= 0.0:
				_trail_t = 0.12
				FX.smoke_puff(get_parent(), global_position + Vector3(0, 0.1, 0), 0.5, Color(0.45, 0.36, 0.26), 5)
				FX.burst(get_parent(), global_position + Vector3(0, 0.15, 0), Color(0.38, 0.28, 0.2), 4, 2.5, 0.16)
			if d < 1.2 or _state_t > 3.5 or not player_active():
				_go(S.ERUPT)
				FoeBlast.strike(get_parent(), global_position, 2.6, 0.75, Color(0.85, 0.45, 1.0), "spores", true)
				Audio.play_at("hiss", global_position, -2.0, 0.9)
		S.ERUPT:
			# bursts up out of the ground, then stands dazed with gills open
			if _state_t > 0.7:
				_sink = maxf(_sink - delta * 4.0, 0.0)
			if _state_t > 0.75 and collision_layer == 0:
				collision_layer = 4
				_squash = 1.0
				velocity.y = 4.5
			if _state_t > 1.1:
				_burrow_cd = randf_range(8.0, 11.0)
				_go(S.OPEN)
	_visual.position.y = -1.9 * _sink * _sink


func _go(s: S) -> void:
	_s = s
	set_state_time()


func _puff() -> void:
	Audio.play_at("puff", global_position, 0.0, 0.8)
	var top := global_position + Vector3(0, 1.65, 0)
	FX.burst(get_parent(), top, Color(0.8, 0.4, 0.9), 26, 2.5, 0.3)
	for k in 2:
		var sp := Spore.new()
		get_parent().add_child(sp)
		var ang := (float(k) - 0.5) * 0.9
		var out := facing().rotated(Vector3.UP, ang)
		sp.global_position = top + out * 0.5
		sp.velocity = out * 2.5 + Vector3(0, 1.2, 0)


func _on_note(_n: int, pos: Vector3) -> void:
	if _s == S.BURROW or _s == S.TUNNEL:
		Audio.play_at("echo_fail", global_position, -4.0, 1.2)
		return
	if _s == S.CLOSED or _s == S.SWELL or _s == S.PUFF:
		Audio.play_at("echo_fail", global_position, -4.0, 1.5)
		FX.burst(get_parent(), pos, Color(0.85, 0.6, 1.0), 10, 3.0)
		_squash = 1.0
		show_hint("The Hollowcap hides under its cap! Wait for it to peek out, gills glowing, then play at it.", "hint_hollowcap")
		return
	_squash = 1.0
	hurt(1)
	if not _calm and _s == S.IDLE:
		_go(S.OPEN)


func _on_struck(_pos: Vector3) -> void:
	_squash = 1.0


func _on_charmed() -> void:
	_surface()
	_s = S.OPEN
	_cap_mat.albedo_color = Color(0.85, 0.5, 0.25)
	_spot_mat.emission = Charm.COLOR
	_eye_mat.emission = Charm.COLOR


func _surface() -> void:
	_sink = 0.0
	_visual.position.y = 0.0
	if collision_layer == 0 and not _defeated:
		collision_layer = 4


func _on_calm() -> void:
	_surface()
	_face.visible = false
	_happy.visible = true
	_s = S.OPEN
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_cap_mat, "albedo_color", Color(0.95, 0.55, 0.42), 1.2)
	tw.tween_property(_spot_mat, "emission", Color(1.0, 0.9, 0.55), 1.2)
	tw.tween_property(_spot_mat, "albedo_color", Color(1.0, 0.95, 0.8), 1.2)
	tw.tween_property(_gills_mat, "emission", Color(0.6, 1.0, 0.6), 1.2)
	tw.tween_property(_gills_mat, "emission_energy_multiplier", 1.2, 1.2)


func _animate(delta: float) -> void:
	# cap: swells before a puff, clamps shut while hiding, lifts to peek
	var cap_y := 0.74
	var cap_s := Vector3.ONE
	var gill_e := 0.6
	match _s:
		S.SWELL:
			var k := _state_t / 1.1
			cap_s = Vector3(1.0 + k * 0.25 + sin(_t * 30.0) * 0.03 * k, 1.0 + k * 0.35, 1.0 + k * 0.25)
		S.PUFF:
			cap_s = Vector3(0.9, 0.75, 0.9)
		S.CLOSED:
			cap_y = 0.6
			cap_s = Vector3(1.08, 0.9, 1.08)
			gill_e = 0.0
		S.OPEN:
			cap_y = 0.8
			gill_e = 2.2 + sin(_t * 6.0) * 0.6
	if _calm:
		cap_y = 0.76
		gill_e = 1.2
	_cap.position.y = lerpf(_cap.position.y, cap_y, clampf(delta * 8.0, 0.0, 1.0))
	_cap.scale = _cap.scale.lerp(cap_s, clampf(delta * 10.0, 0.0, 1.0))
	if not _calm:
		_gills_mat.emission_energy_multiplier = lerpf(_gills_mat.emission_energy_multiplier, gill_e, clampf(delta * 6.0, 0.0, 1.0))
	# a waddle: feet step, the body sways
	var hs := Vector2(velocity.x, velocity.z).length()
	_gait += delta * (2.0 + hs * 7.0)
	var w := clampf(hs / 1.2, 0.0, 1.0)
	for i in _feet.size():
		var ph := _gait + PI * i
		_feet[i].position.y = 0.1 + maxf(sin(ph), 0.0) * 0.08 * w
		_feet[i].position.z = cos(ph) * 0.08 * w
	for i in _arms.size():
		_arms[i].rotation.x = sin(_gait + PI * i) * 0.4 * w + sin(_t * 2.0 + i) * 0.1
	_squash = maxf(_squash - delta * 4.0, 0.0)
	var sq := sin(_squash * PI) * 0.12
	_visual.rotation.z = sin(_gait) * 0.08 * w
	_visual.scale = Vector3(1.0 + sq, 1.0 - sq, 1.0 + sq)


# ---------------------------------------------------------------- spores

## A drifting spore of dissonance: floats after the traveler, stings on
## touch, and pops when a note hits it.
class Spore extends Node3D:
	const _ML := preload("res://scripts/world/mesh_lib.gd")
	const _FX := preload("res://scripts/gameplay/fx.gd")
	var velocity := Vector3.ZERO
	var _life := 5.5
	var _t := 0.0
	var _player: Node3D
	var _core: MeshInstance3D

	func _ready() -> void:
		add_to_group("note_target")
		_core = _ML.mesh_instance(_ML.sphere(0.13, 16, 10), _ML.emissive(Color(0.85, 0.35, 1.0), 1.3), false)
		add_child(_core)
		var halo := _FX.sparkles(Color(0.8, 0.4, 1.0), 0.35, 10)
		add_child(halo)
		var area := Area3D.new()
		area.collision_layer = 8
		area.collision_mask = 0
		area.monitorable = true
		var cs := CollisionShape3D.new()
		var sh := SphereShape3D.new()
		sh.radius = 0.35
		cs.shape = sh
		area.add_child(cs)
		add_child(area)

	func get_target_point() -> Vector3:
		return global_position

	func on_note_hit(_n: int, _pos: Vector3) -> void:
		_pop(true)

	func _physics_process(delta: float) -> void:
		_t += delta
		_life -= delta
		if _player == null:
			_player = get_tree().get_first_node_in_group("player") as Node3D
		if _player != null:
			var to := _player.global_position + Vector3(0, 1.1, 0) - global_position
			velocity = velocity.lerp(to.normalized() * 1.8, clampf(delta * 0.8, 0.0, 1.0))
			if to.length() < 0.6:
				_player.call("take_hit", global_position)
				_pop(false)
				return
		velocity.y += sin(_t * 3.0) * 0.4 * delta
		global_position += velocity * delta
		_core.scale = Vector3.ONE * (1.0 + sin(_t * 8.0) * 0.12)
		if _life <= 0.0 or GameState.restored:
			_pop(false)

	func _pop(by_note: bool) -> void:
		if is_queued_for_deletion():
			return
		_FX.burst(get_parent(), global_position, Color(0.85, 0.5, 1.0) if by_note else Color(0.5, 0.3, 0.6), 14, 2.5)
		if by_note:
			Audio.play_at("puff", global_position, -6.0, 1.6)
		queue_free()
