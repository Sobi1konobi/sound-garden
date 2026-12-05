extends CharacterBody3D
## A Discord Shrike: a jagged bird of dark glass, twisted by the broken
## Harmonic. It circles high and dives at intruders. Play its five-note
## combo, in order, to shatter its dark glass; each right note knocks it out
## of a dive.

signal calmed
signal defeated

const ML := preload("res://scripts/world/mesh_lib.gd")
const FX := preload("res://scripts/gameplay/fx.gd")
const SP := preload("res://scripts/gameplay/highlands/sky_props.gd")
const Charm := preload("res://scripts/gameplay/charm.gd")
const CK := preload("res://scripts/gameplay/creature_kit.gd")
const Combo := preload("res://scripts/gameplay/combo.gd")
const FL := preload("res://scripts/world/flora.gd")
const EFX := preload("res://scripts/gameplay/enemy_fx.gd")

enum State { CIRCLE, TELL, DIVE, RECOVER, PINNED, CALM, ALLY }

const PIN_TIME := 5.5
const DIVE_SPEED := 15.0

var home := Vector3.ZERO
var radius := 11.0
var altitude := 9.0
var aggro_range := 26.0
## Where it flies once calmed (a songbird roost), if anywhere.
var calm_target := Vector3.ZERO
var state := State.CIRCLE
var dissonance := 2
var hp := 2
var _defeated := false

var _ang := 0.0
var _t := 0.0
var _state_t := 0.0
var _attack_cd := 3.0
var _dive_target := Vector3.ZERO
var _player: Node3D
var _visual: Node3D
var _wing_l: Node3D
var _wing_r: Node3D
var _hand_l: Node3D
var _hand_r: Node3D
var _rig: Node3D
var _head: Node3D
var _tail: Node3D
var _streamers: Array[Node3D] = []
var _fold := 0.0
var _raise := 0.0
var _bank := 0.0
var _last_yaw := 0.0
var _flap_phase := 0.0
var _glide_seed := randf() * TAU
var _body_mat: StandardMaterial3D
var _wing_mat: StandardMaterial3D
var _eye_mat: StandardMaterial3D
var _trail: GPUParticles3D
var _pins: Array[MeshInstance3D] = []
var _pin_points: Array[Vector3] = []
var _pin_mat: StandardMaterial3D
var _flash := 0.0
var _calm_orbit := 0.0
var _charm: Node3D = null

static var _pin_hint := false


func _ready() -> void:
	add_to_group("shrike")
	add_to_group("enemy")
	add_to_group("harp_target")
	add_to_group("note_target")
	Combo.attach(self, 5, 1, 1.0)
	set_meta("combo_range", 26.0)
	set_meta("combo_keep", 36.0)
	set_meta("harp_range", 16.0)
	collision_layer = 4
	collision_mask = 0
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = 0.8
	cs.shape = sh
	add_child(cs)
	_ang = randf() * TAU
	_attack_cd = randf_range(3.0, 6.0)
	_build_visual()
	global_position = _circle_point()


func _build_visual() -> void:
	_visual = Node3D.new()
	add_child(_visual)
	_rig = Node3D.new()
	_rig.scale = Vector3.ONE * 1.25
	_visual.add_child(_rig)
	var detail: Texture2D = CK.mat("glass", Color.WHITE).normal_texture
	# obsidian glass for the body, darker feathers that shade to violet at the tips
	_body_mat = StandardMaterial3D.new()
	_body_mat.albedo_color = Color(0.12, 0.07, 0.16)
	_body_mat.roughness = 0.22
	_body_mat.metallic = 0.3
	_body_mat.clearcoat_enabled = true
	_body_mat.clearcoat = 0.7
	_body_mat.emission_enabled = true
	_body_mat.emission = Color(0.85, 0.2, 0.6)
	_body_mat.emission_energy_multiplier = 0.06
	_body_mat.rim_enabled = true
	_body_mat.rim = 0.6
	_body_mat.rim_tint = 0.3
	_body_mat.uv1_triplanar = true
	_body_mat.normal_enabled = true
	_body_mat.normal_texture = detail
	_body_mat.normal_scale = 0.3
	_wing_mat = StandardMaterial3D.new()
	_wing_mat.albedo_color = Color(0.36, 0.2, 0.44)
	_wing_mat.vertex_color_use_as_albedo = true
	_wing_mat.roughness = 0.3
	_wing_mat.metallic = 0.15
	_wing_mat.emission_enabled = true
	_wing_mat.emission = Color(1.0, 0.25, 0.55)
	_wing_mat.emission_energy_multiplier = 0.1
	_wing_mat.rim_enabled = true
	_wing_mat.rim = 0.5
	_wing_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_wing_mat.uv1_triplanar = true
	_wing_mat.normal_enabled = true
	_wing_mat.normal_texture = detail
	_wing_mat.normal_scale = 0.25
	var vein := ML.emissive(Color(1.0, 0.3, 0.65), 2.4)
	var dark := Color(0.32, 0.26, 0.4)
	var tipc := Color(1.0, 0.82, 1.0)

	# --- body: a deep chest and a tapering back, beak forward (-Z)
	_rig.add_child(ML.mesh_instance(CK.ellipsoid(0.3, 0.27, 0.6, 18, 30), _body_mat))
	var chest := ML.mesh_instance(CK.ellipsoid(0.27, 0.27, 0.34, 14, 24), _body_mat)
	chest.position = Vector3(0, -0.06, -0.3)
	_rig.add_child(chest)
	# overlapping breast feathers and a mantle across the back
	var plume := FL.Buf.new()
	for row in 4:
		for k in 7:
			var a := lerpf(-1.25, 1.25, float(k) / 6.0)
			var base := Vector3(sin(a) * 0.25, -0.02 - row * 0.07 + cos(a) * 0.02, -0.5 + row * 0.12)
			var face := Vector3(sin(a), -0.6, -0.4).normalized()
			CK.blade_into(plume, base, Vector3(sin(a) * 0.2, -0.45, 1.0).normalized(), face, 0.2, 0.12, dark, Color(0.6, 0.45, 0.7), 0.25, 0.02, 0.9)
	for row in 3:
		for k in 5:
			var a := lerpf(-0.9, 0.9, float(k) / 4.0)
			var base := Vector3(sin(a) * 0.22, 0.2 + cos(a) * 0.04, -0.2 + row * 0.18)
			CK.blade_into(plume, base, Vector3(sin(a) * 0.2, -0.1, 1.0).normalized(), Vector3(sin(a), 1.0, 0).normalized(), 0.3, 0.16, dark, Color(0.55, 0.4, 0.65), 0.2, 0.02, 0.8)
	_rig.add_child(ML.mesh_instance(plume.to_mesh(), _wing_mat))

	# --- head: turns to watch you
	_head = Node3D.new()
	_head.position = Vector3(0, 0.13, -0.6)
	_rig.add_child(_head)
	_head.add_child(ML.mesh_instance(CK.ellipsoid(0.2, 0.19, 0.25, 14, 24), _body_mat))
	var beak := FL.Buf.new()
	var upper := CK.curve(Vector3(0, -0.01, -0.2), Vector3(0, -0.1, -1.0), 0.42, Vector3(0, -0.17, 0.03), 9)
	CK.tube_into(beak, upper, CK.taper(upper.size(), 0.075, 0.004, 0.9), 12)
	var lower := CK.curve(Vector3(0, -0.07, -0.18), Vector3(0, -0.2, -1.0), 0.26, Vector3(0, 0.02, 0), 6)
	CK.tube_into(beak, lower, CK.taper(lower.size(), 0.05, 0.004), 10)
	_head.add_child(ML.mesh_instance(beak.to_mesh(), _body_mat))
	_eye_mat = ML.emissive(Color(1.0, 0.25, 0.6), 4.0)
	var mask := FL.Buf.new()
	for side: float in [-1.0, 1.0]:
		var eye := ML.mesh_instance(CK.ellipsoid(0.065, 0.045, 0.05, 10, 16), _eye_mat, false)
		eye.position = Vector3(side * 0.15, 0.04, -0.1)
		eye.rotation = Vector3(0, side * 0.5, side * -0.35)
		_head.add_child(eye)
		# a hard brow and a glowing streak running back from each eye
		var bp: Array[Vector3] = [Vector3(side * 0.2, 0.13, 0.02), Vector3(side * 0.15, 0.11, -0.1), Vector3(side * 0.06, 0.07, -0.2)]
		CK.tube_into(mask, bp, CK.taper(3, 0.035, 0.015), 8)
		var streak := CK.curve(Vector3(side * 0.17, 0.02, -0.05), Vector3(side * 0.3, 0.05, 1.0), 0.3, Vector3(0, -0.05, 0), 5)
		var sb := FL.Buf.new()
		CK.tube_into(sb, streak, CK.taper(streak.size(), 0.012, 0.004), 5)
		_head.add_child(ML.mesh_instance(sb.to_mesh(), vein, false))
	_head.add_child(ML.mesh_instance(mask.to_mesh(), _body_mat))
	# a crest of long glowing plumes that streams back
	var crest := FL.Buf.new()
	for k in 5:
		var off := (k - 2) * 0.035
		CK.thorn_into(crest, Vector3(off, 0.15 - absf(k - 2) * 0.02, -0.08 + absf(k - 2) * 0.05), Vector3(off * 2.0, 0.5, 1.0), 0.62 - absf(k - 2) * 0.1, 0.035, Vector3(off, -0.12, 0.12), 7)
	_head.add_child(ML.mesh_instance(crest.to_mesh(), vein))

	# --- tail: a long graduated fan, and two streamers that ripple
	_tail = Node3D.new()
	_tail.position = Vector3(0, 0.04, 0.5)
	_rig.add_child(_tail)
	var tail := FL.Buf.new()
	for k in 7:
		var spread := (k - 3) * 0.22
		var length := 1.05 - absf(k - 3) * 0.1
		CK.blade_into(tail, Vector3(spread * 0.2, 0.0, 0.0), Vector3(spread, 0.04, 1.0).normalized(), Vector3.UP, length, 0.17, dark, tipc, 0.12, 0.05, 0.4)
	_tail.add_child(ML.mesh_instance(tail.to_mesh(), _wing_mat))
	for side: float in [-1.0, 1.0]:
		var sp := Node3D.new()
		sp.position = Vector3(side * 0.06, 0.02, 0.1)
		var st := FL.Buf.new()
		CK.thorn_into(st, Vector3.ZERO, Vector3(side * 0.2, -0.05, 1.0), 1.7, 0.03, Vector3(side * 0.15, -0.2, 0.0), 12)
		sp.add_child(ML.mesh_instance(st.to_mesh(), vein))
		_tail.add_child(sp)
		_streamers.append(sp)

	# --- talons tucked under the body
	var claws := FL.Buf.new()
	for side: float in [-1.0, 1.0]:
		var leg: Array[Vector3] = [Vector3(side * 0.12, -0.18, 0.0), Vector3(side * 0.13, -0.28, 0.06)]
		CK.tube_into(claws, leg, CK.taper(2, 0.04, 0.03), 8)
		for k in 3:
			CK.thorn_into(claws, Vector3(side * 0.13, -0.29, 0.06), Vector3(side * 0.15 + (k - 1) * 0.3, -0.6, -1.0), 0.17, 0.022, Vector3(0, 0.04, -0.06), 5)
	_rig.add_child(ML.mesh_instance(claws.to_mesh(), _body_mat))

	# --- wings: a shoulder joint and a wrist joint, so they can flex, glide and fold
	for side: float in [-1.0, 1.0]:
		var shoulder := Node3D.new()
		shoulder.position = Vector3(side * 0.24, 0.12, -0.14)
		_rig.add_child(shoulder)
		var elbow := Vector3(side * 0.62, 0.06, 0.02)
		var wrist := Vector3(side * 1.05, 0.04, 0.0)
		var inner := FL.Buf.new()
		var arm: Array[Vector3] = [Vector3.ZERO, elbow, wrist]
		CK.tube_into(inner, arm, CK.taper(3, 0.085, 0.045), 10)
		# coverts over secondaries along the inner wing
		for k in 7:
			var t := float(k) / 6.0
			var base: Vector3 = Vector3.ZERO.lerp(wrist, t) + Vector3(0, 0.01, 0.02)
			var dir := Vector3(side * 0.15 * t, -0.03, 1.0).normalized()
			CK.blade_into(inner, base, dir, Vector3.UP, 0.66 - t * 0.06, 0.2, dark, tipc, 0.12, 0.08, 0.45)
		for k in 6:
			var t := float(k) / 5.0
			var base: Vector3 = Vector3.ZERO.lerp(wrist, t) + Vector3(0, 0.035, -0.02)
			CK.blade_into(inner, base, Vector3(side * 0.1, 0.0, 1.0).normalized(), Vector3.UP, 0.3, 0.17, Color(0.22, 0.17, 0.28), Color(0.5, 0.36, 0.6), 0.15, 0.03, 0.8)
		shoulder.add_child(ML.mesh_instance(inner.to_mesh(), _wing_mat))
		var edge := FL.Buf.new()
		var ep: Array[Vector3] = [Vector3(0, 0.05, -0.06), elbow + Vector3(0, 0.05, -0.06), wrist + Vector3(0, 0.04, -0.05)]
		CK.tube_into(edge, ep, CK.taper(3, 0.02, 0.012), 6)
		shoulder.add_child(ML.mesh_instance(edge.to_mesh(), vein, false))
		# the hand: long primaries that splay into fingers at the tip
		var hand := Node3D.new()
		hand.position = wrist
		shoulder.add_child(hand)
		var outer := FL.Buf.new()
		var hand_bone: Array[Vector3] = [Vector3.ZERO, Vector3(side * 0.45, -0.02, 0.06)]
		CK.tube_into(outer, hand_bone, CK.taper(2, 0.045, 0.02), 8)
		var shafts := FL.Buf.new()
		for k in 7:
			var t := float(k) / 6.0
			var base := Vector3(side * 0.45 * t, -0.01, 0.06 * t)
			var dir := Vector3(side * (0.2 + t * 1.3), -0.03, 1.0 - t * 0.55).normalized()
			var length := 0.75 + t * 0.35 - (0.15 if k == 6 else 0.0)
			CK.blade_into(outer, base, dir, Vector3.UP, length, 0.17 - t * 0.03, dark, tipc, 0.1, 0.07, 0.3)
			# a glowing shaft down the middle of each primary
			var sp2: Array[Vector3] = [base + Vector3(0, 0.012, 0), base + dir * length * 0.92 + Vector3(0, 0.012 - length * 0.05, 0)]
			CK.tube_into(shafts, sp2, CK.taper(2, 0.007, 0.003), 4)
		hand.add_child(ML.mesh_instance(outer.to_mesh(), _wing_mat))
		hand.add_child(ML.mesh_instance(shafts.to_mesh(), vein, false))
		if side < 0.0:
			_wing_l = shoulder
			_hand_l = hand
		else:
			_wing_r = shoulder
			_hand_r = hand
	_trail = FX.sparkles(Color(1.0, 0.3, 0.6), 0.3, 10)
	_trail.local_coords = false
	_visual.add_child(_trail)
	_pin_mat = SP.string_mat(Color(0.7, 1.0, 0.95), 3.0)


func _circle_point() -> Vector3:
	return home + Vector3(cos(_ang) * radius, altitude + sin(_t * 0.7) * 1.2, sin(_ang) * radius)


func get_target_point() -> Vector3:
	return global_position


func get_harp_point() -> Vector3:
	return global_position


func is_calm() -> bool:
	return state == State.CALM or _defeated


func is_defeated() -> bool:
	return _defeated


func is_hostile() -> bool:
	return state != State.CALM and state != State.ALLY and not _defeated and not GameState.restored


## Each note of its combo: a right one jolts it out of a dive.
func on_combo_note(correct: bool) -> void:
	if not correct:
		_flash = 0.4
		return
	_flash = 1.0
	Audio.play_at("hiss", global_position, -4.0, 1.6)
	if state == State.DIVE or state == State.TELL:
		_set_state(State.RECOVER)


func on_combo_complete(_round: int, _of: int) -> void:
	_defeat()


func _defeat() -> void:
	if _defeated:
		return
	var c := Combo.of(self)
	if c != null:
		c.call("retire")
	_unpin()
	_defeated = true
	remove_from_group("harp_target")
	remove_from_group("note_target")
	remove_from_group("enemy")
	remove_from_group("shrike")
	collision_layer = 0
	set_physics_process(false)
	_trail.emitting = false
	Charm.defeat_fx(self, global_position, _visual)
	defeated.emit()
	calmed.emit()


func ally_hit(_from: Vector3) -> void:
	pass


func _physics_process(delta: float) -> void:
	_t += delta
	_state_t += delta
	_attack_cd = maxf(_attack_cd - delta, 0.0)
	if _player == null:
		_player = get_tree().get_first_node_in_group("player") as Node3D
	var player_active: bool = _player != null and GameState.in_game and _player.get("control_enabled") == true
	var flap_speed := 9.0
	var prev := global_position

	match state:
		State.CIRCLE:
			_ang += delta * 9.0 / radius
			global_position = global_position.lerp(_circle_point(), clampf(delta * 2.5, 0.0, 1.0))
			if player_active and _attack_cd <= 0.0 and not GameState.restored:
				var flat := Vector2(_player.global_position.x - home.x, _player.global_position.z - home.z)
				if flat.length() < aggro_range and _player.global_position.y > home.y - 6.0:
					_set_state(State.TELL)
					Audio.play_at("shriek", global_position, 0.0, randf_range(0.9, 1.1))
		State.TELL:
			flap_speed = 22.0
			global_position += Vector3(0, sin(_t * 20.0) * 0.02, 0)
			_eye_mat.emission_energy_multiplier = 4.0 + _state_t * 10.0
			if _player != null:
				_face(_player.global_position - global_position, delta * 10.0)
			if _state_t > 1.2:
				_dive_target = _player.global_position + Vector3(0, 1.0, 0) if _player != null else global_position
				_set_state(State.DIVE)
				# a mark on the ground where it will strike, timed to the dive
				if _player != null:
					var dive_time := clampf(global_position.distance_to(_dive_target) / DIVE_SPEED, 0.3, 1.8)
					EFX.warn_ring(get_parent(), _player.global_position, 1.5, dive_time)
		State.DIVE:
			flap_speed = 3.0
			var to := _dive_target - global_position
			var step := DIVE_SPEED * delta
			if to.length() <= step or _state_t > 1.8:
				_set_state(State.RECOVER)
			else:
				global_position += to.normalized() * step
				_face(to, delta * 12.0)
			if _player != null and player_active and global_position.distance_to(_player.global_position + Vector3(0, 0.9, 0)) < 1.4:
				_player.call("take_hit", global_position, false)
				EFX.swipe(get_parent(), global_position, _dive_target - global_position + Vector3(0, 0, 0.01), Color(0.6, 0.95, 1.0), 1.3)
				_set_state(State.RECOVER)
		State.RECOVER:
			_eye_mat.emission_energy_multiplier = 4.0
			var tgt := _circle_point()
			var to := tgt - global_position
			global_position += to.normalized() * minf(9.0 * delta, to.length())
			_face(to, delta * 6.0)
			if _state_t > 2.2 or to.length() < 1.0:
				_attack_cd = randf_range(5.0, 8.5)
				_set_state(State.CIRCLE)
		State.PINNED:
			flap_speed = 30.0
			_visual.position = Vector3(randf_range(-0.05, 0.05), randf_range(-0.05, 0.05), 0)
			for i in _pins.size():
				var a := global_position
				var b := _pin_points[i]
				_pins[i].global_position = (a + b) * 0.5
				_pins[i].basis = ML.up_to(b - a)
				_pins[i].scale = Vector3(1, a.distance_to(b), 1)
			if _state_t > PIN_TIME:
				_unpin()
				_set_state(State.RECOVER)
		State.ALLY:
			# charmed: wheel above whatever it is fighting, or above you
			flap_speed = 10.0
			_ang += delta * 1.4
			var centre: Vector3 = _player.global_position if _player != null else home
			var tgt = _charm.get("ally_target") if _charm != null else null
			if tgt != null and is_instance_valid(tgt):
				centre = (tgt as Node3D).global_position
			var want := centre + Vector3(cos(_ang) * 6.0, 5.5 + sin(_t) * 0.8, sin(_ang) * 6.0)
			var to := want - global_position
			global_position += to * clampf(delta * 2.2, 0.0, 1.0)
			_face(to, delta * 5.0)
		State.CALM:
			flap_speed = 7.0
			_calm_orbit += delta * 0.6
			var tgt := calm_target if calm_target != Vector3.ZERO else home + Vector3(0, altitude + 14.0, 0)
			tgt += Vector3(cos(_calm_orbit) * 5.0, 2.0 + sin(_calm_orbit * 1.7) * 1.0, sin(_calm_orbit) * 5.0)
			var to := tgt - global_position
			global_position += to * clampf(delta * 0.8, 0.0, 1.0)
			_face(to, delta * 4.0)

	if state == State.CIRCLE:
		var mv := global_position - prev
		if mv.length() > 0.001:
			_face(mv, delta * 6.0)
	_animate(delta, flap_speed)
	if _flash > 0.0:
		_flash = maxf(_flash - delta * 2.5, 0.0)
		_body_mat.emission_energy_multiplier = 0.06 + _flash * 4.0


## Wings with a lagging wrist: long glides broken by bursts of flapping while
## it circles, a flared threat before it dives, wings swept back in the dive.
func _animate(delta: float, flap_speed: float) -> void:
	_flap_phase += delta * flap_speed
	var amp := 0.6
	var fold := 0.0
	var raise := 0.0
	match state:
		State.CIRCLE, State.CALM:
			var burst := smoothstep(0.2, 0.75, sin(_t * 0.55 + _glide_seed))
			amp = lerpf(0.05, 0.55, burst)
			raise = 0.12 * (1.0 - burst)
		State.TELL:
			amp = 0.75
			raise = 0.45
		State.DIVE:
			amp = 0.06
			fold = 1.0
		State.PINNED:
			amp = 0.9
		State.ALLY:
			amp = 0.5
	_fold = lerpf(_fold, fold, clampf(delta * 7.0, 0.0, 1.0))
	_raise = lerpf(_raise, raise, clampf(delta * 5.0, 0.0, 1.0))
	var beat := sin(_flap_phase)
	var lagged := sin(_flap_phase - 0.9)
	var pairs := [[_wing_l, _hand_l, -1.0], [_wing_r, _hand_r, 1.0]]
	for pr in pairs:
		var sh: Node3D = pr[0]
		var hd: Node3D = pr[1]
		var side: float = pr[2]
		var up := beat * amp + _raise
		sh.rotation = Vector3(0.0, -side * _fold * 0.55, side * up - side * _fold * 0.25)
		hd.rotation = Vector3(0.0, -side * _fold * 1.35, side * (lagged * amp * 0.55 + _raise * 0.4))
	# the body rides the wingbeats; banks into its turns
	_rig.position.y = -beat * amp * 0.06
	var yaw := _visual.rotation.y
	var yaw_rate := wrapf(yaw - _last_yaw, -PI, PI) / maxf(delta, 0.001)
	_last_yaw = yaw
	_bank = lerpf(_bank, clampf(-yaw_rate * 0.35, -0.6, 0.6), clampf(delta * 3.0, 0.0, 1.0))
	_rig.rotation.z = _bank
	# the tail steers and fans; the streamers ripple behind
	_tail.rotation.x = sin(_t * 1.3) * 0.06 - _fold * 0.1 + _raise * 0.3
	_tail.rotation.y = -_bank * 0.4
	_tail.scale.x = 1.0 + _raise * 0.5 - _fold * 0.3
	for i in _streamers.size():
		_streamers[i].rotation = Vector3(sin(_t * 3.1 + i) * 0.18, sin(_t * 2.3 + i * 2.0) * 0.25, 0.0)
	# the head watches you
	var look := Vector3.ZERO
	if _player != null and is_hostile() and state != State.DIVE and state != State.PINNED:
		var to := _player.global_position + Vector3(0, 1.0, 0) - _head.global_position
		if to.length() < 34.0:
			var local := _rig.global_transform.basis.orthonormalized().inverse() * to
			look = Vector3(clampf(atan2(local.y, Vector2(local.x, local.z).length()), -0.6, 0.6), clampf(atan2(-local.x, -local.z), -1.1, 1.1), 0.0)
	else:
		look = Vector3(0.0, sin(_t * 0.8) * 0.3, 0.0)
	_head.rotation = _head.rotation.lerp(look, clampf(delta * 5.0, 0.0, 1.0))


func _face(dir: Vector3, k: float) -> void:
	if dir.length() < 0.001:
		return
	var yaw := atan2(-dir.x, -dir.z)
	var pitch := atan2(dir.y, Vector2(dir.x, dir.z).length())
	_visual.rotation.y = lerp_angle(_visual.rotation.y, yaw, clampf(k, 0.0, 1.0))
	_visual.rotation.x = lerp_angle(_visual.rotation.x, pitch, clampf(k, 0.0, 1.0))


func _set_state(s: State) -> void:
	state = s
	_state_t = 0.0


## Harp music doesn't trouble it: only its combo does.
func on_harp(_note: int, _origin: Vector3, _sweep: bool) -> void:
	pass


func _pin(col: Color) -> void:
	_set_state(State.PINNED)
	add_to_group("note_target")
	Audio.play_at("pin", global_position, 2.0)
	_pin_mat.albedo_color = Color(col.r * 2.5, col.g * 2.5, col.b * 2.5)
	_pin_mat.emission = col
	_pin_points.clear()
	for i in 3:
		var ang := float(i) / 3.0 * TAU + randf() * 0.5
		_pin_points.append(global_position + Vector3(cos(ang) * 3.2, -2.6 + (i % 2) * 4.5, sin(ang) * 3.2))
	for i in 3:
		var seg := ML.mesh_instance(ML.cylinder(0.03, 0.03, 1.0, 5), _pin_mat, false)
		get_parent().add_child(seg)
		_pins.append(seg)
	FX.burst(get_parent(), global_position, col, 24, 4.0)
	if not _pin_hint:
		_pin_hint = true
		GameState.show_message("Pinned! Quick: switch to the flute [%s] and play notes at it." % GameState.binding_text("switch_instrument"), 3.5)


func _unpin() -> void:
	remove_from_group("note_target")
	for p in _pins:
		if is_instance_valid(p):
			p.queue_free()
	_pins.clear()
	_visual.position = Vector3.ZERO


## A single note just glints off its glass: only the combo counts.
func on_note_hit(n: int, pos: Vector3) -> void:
	if _defeated:
		return
	FX.sparkle_burst(get_parent(), pos, GameState.NOTE_COLORS[n], 4, 1.4, 0.1)


func _calm() -> void:
	_unpin()
	_charm = null
	_set_state(State.CALM)
	remove_from_group("harp_target")
	remove_from_group("note_target")
	collision_layer = 0
	Audio.play_at("calm", global_position, 2.0, 1.3)
	FX.burst(get_parent(), global_position, Color(1.0, 0.92, 0.6), 40, 5.0, 0.28)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_body_mat, "albedo_color", Color(0.98, 0.94, 0.84), 1.0)
	tw.tween_property(_body_mat, "emission", Color(1.0, 0.8, 0.45), 1.0)
	_wing_mat.vertex_color_use_as_albedo = false
	tw.tween_property(_wing_mat, "albedo_color", Color(1.0, 0.95, 0.85), 1.0)
	tw.tween_property(_wing_mat, "emission", Color(1.0, 0.85, 0.5), 1.0)
	tw.tween_property(_eye_mat, "emission", Color(0.2, 0.15, 0.1), 1.0)
	tw.tween_property(_visual, "scale", Vector3.ONE * 0.6, 1.0)
	_body_mat.emission_energy_multiplier = 0.4
	(_trail.draw_pass_1 as QuadMesh).material = FX.glow_quad_material(Color(1.0, 0.85, 0.5), 2.0)
	calmed.emit()


## The Highlands are restored: whatever still circles simply fades away.
func calm_instantly() -> void:
	if _defeated:
		return
	var c := Combo.of(self)
	if c != null:
		c.call("retire")
	_unpin()
	_defeated = true
	remove_from_group("harp_target")
	remove_from_group("note_target")
	remove_from_group("enemy")
	collision_layer = 0
	set_physics_process(false)
	_trail.emitting = false
	FX.sparkle_burst(get_parent(), global_position, Color(1.0, 0.92, 0.65), 14, 2.0, 0.14)
	var tw := create_tween()
	tw.tween_property(_visual, "scale", Vector3.ONE * 0.01, 0.6).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(func() -> void: visible = false)
	defeated.emit()
	calmed.emit()


func _exit_tree() -> void:
	for p in _pins:
		if is_instance_valid(p):
			p.queue_free()
