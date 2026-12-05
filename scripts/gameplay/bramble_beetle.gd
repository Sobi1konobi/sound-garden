extends "res://scripts/gameplay/forest_creature.gd"
## A Bramble Beetle: a great horned beetle with brambles knotted over its
## shell, grazing the Bramble Heath. Come close and it paws the ground,
## then charges in a straight line. Notes clang off its armoured front;
## strike it from the side or behind, or while it is dazed after slamming
## into something. Three notes calm it, and flowers bloom on its shell.
## Get too close and it rears up instead: a stomp that shakes the ground
## around it (jump it!), then a wave of brambles that bursts out of the earth
## in a line toward you, one clump after another.

enum S { GRAZE, TELL, CHARGE, DAZED, RECOVER, REAR }
const FoeBlast := preload("res://scripts/gameplay/foe_blast.gd")
var _stomp_cd := 3.0
var _rear_dir := Vector3.ZERO

const CHARGE_SPEED := 11.5

var _s := S.GRAZE
var _cd := 2.0
var _charge_dir := Vector3.ZERO
var _hit_player := false
var _shell_mat: StandardMaterial3D
var _body_mat: StandardMaterial3D
var _eye_mat: StandardMaterial3D
var _bramble_root: Node3D
var _blooms: Array[Node3D] = []
var _legs: Array[Node3D] = []
var _head: Node3D
var _antennae: Array[Node3D] = []
var _stars: Node3D
var _dust: GPUParticles3D
var _gait := 0.0


func _init() -> void:
	combo_notes = 4
	hp = 4
	dissonance = 3
	target_height = 0.6
	body_radius = 0.62
	walk_speed = 1.0
	aggro_range = 15.0


func _build() -> void:
	_shell_mat = CK.mat("chitin", Color(0.12, 0.2, 0.17))
	_body_mat = CK.mat("chitin", Color(0.07, 0.08, 0.07))
	_flash_mats.append(_shell_mat)
	_flash_mats.append(_body_mat)
	var root := Node3D.new()
	root.position = Vector3(0, 0.48, 0)
	_visual.add_child(root)
	# abdomen under two domed wing cases (elytra) with a seam down the middle
	var belly := ML.mesh_instance(CK.ellipsoid(0.44, 0.24, 0.62, 12, 22), _body_mat)
	belly.position = Vector3(0, -0.05, 0.18)
	root.add_child(belly)
	for side: float in [-1.0, 1.0]:
		var el := ML.mesh_instance(CK.ellipsoid(0.27, 0.34, 0.66, 16, 26), _shell_mat)
		el.position = Vector3(side * 0.23, 0.08, 0.2)
		el.rotation.z = side * -0.12
		root.add_child(el)
	var ridge := FL.Buf.new()
	var rp: Array[Vector3] = []
	for i in 9:
		var t := float(i) / 8.0
		rp.append(Vector3(0, 0.38 - pow(t * 2.0 - 1.0, 2.0) * 0.14, -0.38 + t * 1.18))
	CK.tube_into(ridge, rp, CK.taper(9, 0.025, 0.02), 8)
	root.add_child(ML.mesh_instance(ridge.to_mesh(), _body_mat))
	# thorax (pronotum) and head
	var thorax := ML.mesh_instance(CK.ellipsoid(0.38, 0.27, 0.3, 14, 24), _shell_mat)
	thorax.position = Vector3(0, 0.08, -0.46)
	root.add_child(thorax)
	_head = Node3D.new()
	_head.position = Vector3(0, 0.02, -0.72)
	root.add_child(_head)
	_head.add_child(ML.mesh_instance(CK.ellipsoid(0.22, 0.17, 0.2, 12, 20), _body_mat))
	# the great curved horn, a smaller one above, and mandibles
	var horn := FL.Buf.new()
	CK.thorn_into(horn, Vector3(0, 0.05, -0.12), Vector3(0, 0.45, -1.0), 0.72, 0.1, Vector3(0, 0.42, 0.12), 10)
	CK.thorn_into(horn, Vector3(0, 0.3, 0.2), Vector3(0, 0.7, -1.0), 0.42, 0.08, Vector3(0, 0.1, 0.02), 7)
	for side: float in [-1.0, 1.0]:
		CK.thorn_into(horn, Vector3(side * 0.12, -0.06, -0.15), Vector3(side * 0.3, -0.2, -1.0), 0.2, 0.035, Vector3(-side * 0.08, 0, 0), 5)
	_head.add_child(ML.mesh_instance(horn.to_mesh(), _body_mat))
	_eye_mat = CK.glow(Color(1.0, 0.35, 0.2), 3.5)
	for side: float in [-1.0, 1.0]:
		var e := ML.mesh_instance(CK.ellipsoid(0.055, 0.045, 0.05, 10, 16), _eye_mat, false)
		e.position = Vector3(side * 0.15, 0.05, -0.12)
		_head.add_child(e)
		var ant := Node3D.new()
		ant.position = Vector3(side * 0.1, 0.12, -0.12)
		var ab := FL.Buf.new()
		var ap := CK.curve(Vector3.ZERO, Vector3(side * 0.6, 0.6, -0.6), 0.38, Vector3(side * 0.1, -0.08, 0.05), 6)
		CK.tube_into(ab, ap, CK.taper(ap.size(), 0.014, 0.008), 5)
		ant.add_child(ML.mesh_instance(ab.to_mesh(), _body_mat))
		var club := ML.mesh_instance(CK.ellipsoid(0.03, 0.03, 0.06, 6, 10), _body_mat)
		club.position = ap[ap.size() - 1]
		ant.add_child(club)
		_head.add_child(ant)
		_antennae.append(ant)
	# six jointed legs
	for i in 3:
		for side: float in [-1.0, 1.0]:
			var hip := Node3D.new()
			hip.position = Vector3(side * 0.3, -0.12, -0.42 + i * 0.36)
			var lb := FL.Buf.new()
			var spread := (i - 1) * 0.5
			var knee := Vector3(side * 0.35, 0.12, spread * 0.25)
			var foot := Vector3(side * 0.55, -0.36, spread * 0.4)
			var lp: Array[Vector3] = [Vector3.ZERO, knee * 0.5 + Vector3(0, 0.04, 0), knee, knee.lerp(foot, 0.5) + Vector3(side * 0.02, 0, 0), foot]
			CK.tube_into(lb, lp, CK.taper(5, 0.07, 0.035), 8)
			CK.thorn_into(lb, knee, Vector3(side * 0.3, 1.0, 0), 0.08, 0.02, Vector3.ZERO, 3)
			CK.thorn_into(lb, foot, Vector3(side * 0.6, -0.3, -0.6), 0.07, 0.018, Vector3(0, -0.02, 0), 3)
			hip.add_child(ML.mesh_instance(lb.to_mesh(), _body_mat))
			root.add_child(hip)
			_legs.append(hip)
	# brambles knotted over the shell, which wither when it is calmed
	_bramble_root = Node3D.new()
	root.add_child(_bramble_root)
	var br := FL.Buf.new()
	var th := FL.Buf.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = randi()
	for k in 5:
		var z0 := rng.randf_range(-0.2, 0.6)
		var pts: Array[Vector3] = []
		for i in 11:
			var a := lerpf(-1.4, 1.4, float(i) / 10.0)
			var z := z0 + sin(a * 2.0 + k) * 0.08
			pts.append(Vector3(sin(a) * 0.5, 0.08 + cos(a) * 0.36, z))
		CK.tube_into(br, pts, CK.taper(11, 0.03, 0.025), 7)
		for i in range(1, 10, 2):
			var out := Vector3(pts[i].x, pts[i].y - 0.08, 0).normalized()
			CK.thorn_into(th, pts[i] + out * 0.02, (out + Vector3(0, 0, rng.randf_range(-0.5, 0.5))).normalized(), rng.randf_range(0.07, 0.13), 0.022, Vector3.ZERO, 3)
	_bramble_root.add_child(ML.mesh_instance(br.to_mesh(), CK.mat("bark", Color(0.24, 0.13, 0.2))))
	_bramble_root.add_child(ML.mesh_instance(th.to_mesh(), CK.mat("chitin", Color(0.45, 0.12, 0.28), Color(0.95, 0.25, 0.5), 0.4)))
	# flowers that bloom on its back when it is calm
	var wild := ML.wildflower()
	var wmat := ML.vertex_color_mat(0.6, true)
	for k in 7:
		var b := Node3D.new()
		var a := rng.randf_range(-0.9, 0.9)
		b.position = Vector3(sin(a) * 0.42, 0.08 + cos(a) * 0.32, rng.randf_range(-0.1, 0.65))
		b.rotation.z = -a * 0.8
		var f := ML.mesh_instance(wild, wmat, false)
		f.scale = Vector3.ONE * rng.randf_range(1.2, 1.8)
		b.add_child(f)
		b.scale = Vector3.ONE * 0.01
		root.add_child(b)
		_blooms.append(b)
	# dizzy stars while dazed, dust when it paws and charges
	_stars = Node3D.new()
	_stars.position = Vector3(0, 0.75, -0.6)
	_stars.visible = false
	for k in 4:
		var st := ML.mesh_instance(ML.note_glyph(0.25), CK.glow(Color(1.0, 0.9, 0.4), 3.0), false)
		var a := float(k) / 4.0 * TAU
		st.position = Vector3(cos(a) * 0.35, 0, sin(a) * 0.35)
		_stars.add_child(st)
	root.add_child(_stars)
	_dust = FX.sparkles(Color(0.65, 0.56, 0.42), 0.8, 24)
	_dust.position = Vector3(0, 0.1, 0)
	_dust.emitting = false
	_visual.add_child(_dust)


func _think(delta: float) -> void:
	var d := player_dist()
	_cd -= delta
	_stomp_cd -= delta
	match _s:
		S.GRAZE:
			_wander(delta, 9.0, walk_speed)
			if _move_dir.length() > 0.1:
				face(_move_dir, delta * 3.0)
			if player_active() and d < 5.5 and _stomp_cd <= 0.0:
				# too close for a charge: rear up and stomp
				_go(S.REAR)
				_rear_dir = flat_dir(_player.global_position)
				windup(0.85)
				Audio.play_at("hiss", global_position, 0.0, 0.45)
				FoeBlast.strike(get_parent(), global_position, 3.4, 0.85, Color(1.0, 0.6, 0.3), "slam", true)
				show_hint("The beetle rears up - jump as it stomps, then dodge the brambles!", "hint_beetle_stomp")
			elif player_active() and d < aggro_range and _cd <= 0.0:
				_go(S.TELL)
				Audio.play_at("hiss", global_position, -2.0, 0.55)
				windup(1.0)
				fx_lane(global_position, flat_dir(_player.global_position), 10.0, 1.6, 1.0)
		S.TELL:
			if _player != null:
				face(flat_dir(_player.global_position), delta * 7.0)
			_dust.emitting = true
			if _state_t > 1.0:
				_charge_dir = facing()
				_hit_player = false
				_go(S.CHARGE)
				Audio.play_at("wind", global_position, -2.0, 0.6)
		S.CHARGE:
			_move_dir = _charge_dir
			_speed = CHARGE_SPEED
			velocity.x = _charge_dir.x * CHARGE_SPEED
			velocity.z = _charge_dir.z * CHARGE_SPEED
			if not _hit_player and _player != null and player_active() and global_position.distance_to(_player.global_position) < 1.5:
				_hit_player = true
				_player.call("take_hit", global_position)
				fx_swipe(global_position + Vector3(0, 0.6, 0), _charge_dir, Color(1.0, 0.55, 0.3), 1.3)
				fx_impact(_player.global_position, Color(0.75, 0.65, 0.5), 0.8)
			if _state_t > 0.25 and is_on_wall():
				_go(S.DAZED)
				velocity = -_charge_dir * 3.0 + Vector3(0, 3.0, 0)
				Audio.play_at("thud", global_position, 2.0, 0.6)
				fx_impact(global_position + _charge_dir * 0.9, Color(0.75, 0.65, 0.5), 1.2)
				FX.burst(get_parent(), global_position + _charge_dir * 0.9 + Vector3(0, 0.6, 0), Color(0.75, 0.65, 0.5), 22, 4.0)
				show_hint("Dazed! It can't shield itself now - play at it!", "hint_beetle_dazed")
			elif _state_t > 1.7:
				_go(S.RECOVER)
		S.REAR:
			face(_rear_dir, delta * 6.0)
			if _state_t > 0.85 and _state_t - delta <= 0.85:
				# the stomp lands: brambles erupt in a line toward the traveler
				var aim := _rear_dir
				if _player != null:
					aim = flat_dir(_player.global_position)
					if aim.length() < 0.1:
						aim = _rear_dir
				for k in 5:
					var at := global_position + aim * (3.2 + k * 2.1)
					FoeBlast.strike(get_parent(), at, 1.25, 0.45 + k * 0.2, Color(0.9, 0.4, 0.35), "thorns")
			if _state_t > 2.2:
				_stomp_cd = randf_range(6.0, 8.0)
				_cd = maxf(_cd, 1.2)
				_go(S.GRAZE)
		S.DAZED:
			_dust.emitting = false
			if _state_t > 3.2:
				_cd = randf_range(1.5, 3.0)
				_go(S.GRAZE)
		S.RECOVER:
			_dust.emitting = false
			if _player != null:
				face(flat_dir(_player.global_position), delta * 2.5)
			if _state_t > 1.4:
				_cd = randf_range(1.0, 2.5)
				_go(S.GRAZE)


func _go(s: S) -> void:
	_s = s
	set_state_time()
	_stars.visible = s == S.DAZED
	if s != S.TELL and s != S.CHARGE:
		_dust.emitting = false


func _on_note(_n: int, pos: Vector3) -> void:
	var from := pos - global_position
	from.y = 0.0
	var front := from.normalized().dot(facing()) > 0.35
	if front and _s != S.DAZED:
		Audio.play_at("echo_fail", global_position, -2.0, 0.8)
		FX.burst(get_parent(), pos, Color(0.6, 0.9, 0.8), 12, 3.5)
		show_hint("The note clangs off its armoured head!\nGet to its side or behind it - or let it charge into something.", "hint_beetle_front")
		return
	hurt(1)


func _on_struck(_pos: Vector3) -> void:
	if _s == S.CHARGE or _s == S.TELL:
		_go(S.RECOVER)


func _on_charmed() -> void:
	_eye_mat.emission = Charm.COLOR
	_shell_mat.albedo_color = Color(0.32, 0.22, 0.1)
	_go(S.GRAZE)


func _on_calm() -> void:
	_go(S.GRAZE)
	_eye_mat.emission = Color(1.0, 0.85, 0.45)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_bramble_root, "scale", Vector3.ONE * 0.01, 0.7)
	tw.tween_property(_shell_mat, "albedo_color", Color(0.2, 0.42, 0.18), 1.2)
	for i in _blooms.size():
		tw.tween_property(_blooms[i], "scale", Vector3.ONE, 0.7).set_delay(0.4 + i * 0.08).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.chain().tween_callback(func() -> void: _bramble_root.visible = false)


func _animate(delta: float) -> void:
	var hs := Vector2(velocity.x, velocity.z).length()
	_gait += delta * (3.0 + hs * 3.2)
	var w := clampf(hs / 1.5, 0.0, 1.0)
	if _s == S.TELL:
		w = 1.0
		_gait += delta * 10.0
	# tripod gait: legs 0, 3, 4 move together, then 1, 2, 5
	for i in _legs.size():
		var group := 0 if i in [0, 3, 4] else 1
		var ph := _gait + PI * group
		_legs[i].rotation.y = sin(ph) * 0.35 * w
		_legs[i].rotation.z = maxf(sin(ph + PI * 0.5), 0.0) * 0.25 * w * (1.0 if i % 2 == 1 else -1.0)
	if _s == S.DAZED:
		for i in _legs.size():
			_legs[i].rotation.y = sin(_t * 14.0 + i) * 0.4
		_stars.rotation.y += delta * 4.0
		_visual.rotation.z = sin(_t * 3.0) * 0.12
	else:
		_visual.rotation.z = lerpf(_visual.rotation.z, 0.0, clampf(delta * 5.0, 0.0, 1.0))
	# rearing for a stomp: up on its back legs, then down hard
	var rear := 0.0
	if _s == S.REAR and not _calm:
		rear = -0.45 * smoothstep(0.0, 0.7, _state_t) if _state_t < 0.85 else -0.45 * (1.0 - smoothstep(0.85, 0.95, _state_t))
	_visual.rotation.x = lerpf(_visual.rotation.x, rear, clampf(delta * 14.0, 0.0, 1.0))
	# head lowers for the charge; antennae twitch
	var dip := 0.3 if _s == S.TELL or _s == S.CHARGE else 0.0
	_head.rotation.x = lerpf(_head.rotation.x, dip + sin(_t * 1.3) * 0.04, clampf(delta * 6.0, 0.0, 1.0))
	for i in _antennae.size():
		_antennae[i].rotation.x = sin(_t * 5.0 + i * 2.0) * 0.15
	_visual.position.y = absf(sin(_gait)) * 0.025 * w
