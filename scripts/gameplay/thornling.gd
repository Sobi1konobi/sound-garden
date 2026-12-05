extends CharacterBody3D
## A Thornling: a little bramble creature knotted up by the broken Harmonic.
## Play its four-note combo, in order, to break its dissonance apart.
##
## With `warden` set before it enters the tree it is the Thorn Warden of the
## ruins instead: three times the size, it winds up and charges and calls
## little Thornlings out of the ground. It takes two combos to break (four
## notes, then five); the first one staggers it.

signal calmed
signal defeated

const ML := preload("res://scripts/world/mesh_lib.gd")
const FX := preload("res://scripts/gameplay/fx.gd")
const Charm := preload("res://scripts/gameplay/charm.gd")
const CK := preload("res://scripts/gameplay/creature_kit.gd")
const Combo := preload("res://scripts/gameplay/combo.gd")
const FL := preload("res://scripts/world/flora.gd")
const EFX := preload("res://scripts/gameplay/enemy_fx.gd")

enum State { WANDER, CHASE, WAVER, CALM }

const GRAVITY := 20.0
const SMALL_SIZE := 1.3
const WARDEN_SIZE := 3.0
const WARDEN_HP := 4
const WARDEN_TAME_HP := 2     # the last round: it slows and stops calling its brood
const WARDEN_ROUNDS := 2

var warden := false
var _size := SMALL_SIZE
var _k := 1.0                 # size relative to an ordinary Thornling
var _charge_cd := 4.0
var _windup := 0.0
var _charge_t := 0.0
var _charge_dir := Vector3.ZERO
var _lunge_hit := false
var _aura: GPUParticles3D
var _summon_cd := 7.0
# the little ones' second trick: a fan of thorns shot from a distance
var _volley_cd := 4.0
var _volley_t := -1.0
var _volley_dir := Vector3.ZERO
const FoeShot := preload("res://scripts/gameplay/foe_shot.gd")
var _hp_label: Label3D

var home := Vector3.ZERO
var state := State.WANDER
var dissonance := 2
var hp := 2
var _defeated := false

var _waver_note := 0
var _waver_t := 0.0
var _hop_t := 0.0
var _hurt_cd := 0.0
var _hiss_cd := 0.0
var _hint_cd := 0.0
var _follow_t := 0.0
var _wander_target := Vector3.ZERO
var _wander_t := 0.0
var _flash := 0.0
var _retreat_t := 0.0
var _t := 0.0

var _visual: Node3D
var _body_mat: StandardMaterial3D
var _spikes: Array[Node3D] = []
var _leaves: Array[Node3D] = []
var _eye: Node3D
var _eye_mat: StandardMaterial3D
var _body: Node3D
var _legs: Array[Node3D] = []
var _gait := 0.0
var _happy_eyes: Node3D
var _label: Label3D
var _player: Node3D
var _charm: Node3D = null
var combo: Node

static var _waver_hint_shown := false


func _ready() -> void:
	add_to_group("thornling")
	add_to_group("enemy")
	add_to_group("note_target")
	add_to_group("harp_target")
	collision_layer = 4
	collision_mask = 1
	floor_snap_length = 0.4
	if warden:
		_size = WARDEN_SIZE
		hp = WARDEN_HP
		add_to_group("warden")
	_k = _size / SMALL_SIZE
	if warden:
		combo = Combo.attach(self, 4, WARDEN_ROUNDS, 4.3)
		var ls: Array[int] = [4, 5]
		combo.set("lengths", ls)
		set_meta("combo_range", 22.0)
		set_meta("combo_keep", 36.0)
	else:
		combo = Combo.attach(self, 4, 1, 0.65)
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = 0.6 * _k
	cs.shape = sh
	cs.position = Vector3(0, 0.6 * _k, 0)
	add_child(cs)
	_aura = EFX.aura(Color(0.4, 0.18, 0.32, 0.6), 0.55 * _k, 0.7 * _k)
	add_child(_aura)
	if home == Vector3.ZERO:
		home = global_position
	_wander_target = home
	_build_visual()


func _build_visual() -> void:
	_visual = Node3D.new()
	add_child(_visual)
	var body_root := Node3D.new()
	body_root.position = Vector3(0, 0.58, 0)
	_visual.add_child(body_root)
	_body = body_root
	_body_mat = CK.mat("bark", Color(0.26, 0.13, 0.2) if warden else Color(0.38, 0.22, 0.32))
	var vine_mat := CK.mat("bark", Color(0.2, 0.11, 0.17))
	var thorn_mat := CK.mat("chitin", Color(0.42, 0.1, 0.28), Color(0.95, 0.2, 0.6), 0.25)
	var rng := RandomNumberGenerator.new()
	rng.seed = randi()

	# a knot of brambles: a soft core wrapped in curling vines
	body_root.add_child(ML.mesh_instance(ML.lumpy_blob(0.4, rng.randi() % 1000, 0.14, 18, 28, 0.92), _body_mat))
	var vines := FL.Buf.new()
	var small := FL.Buf.new()
	for k in 11:
		var axis := Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)).normalized()
		var start := axis.cross(Vector3(0.3, 1, 0.2)).normalized()
		var arc := rng.randf_range(2.2, 4.2)
		var r := rng.randf_range(0.4, 0.46)
		var pts: Array[Vector3] = []
		var steps := 14
		for i in steps + 1:
			var ang := arc * float(i) / steps
			var wob := 1.0 + 0.06 * sin(i * 1.7 + k)
			pts.append(start.rotated(axis, ang) * r * wob)
		var vr := rng.randf_range(0.03, 0.05)
		CK.tube_into(vines, pts, CK.taper(pts.size(), vr, vr * 0.35, 1.0), 8)
		# little thorns along each vine
		for i in range(1, steps, 3):
			var pnt: Vector3 = pts[i]
			var out := pnt.normalized()
			var along: Vector3 = (pts[i + 1] - pts[i - 1]).normalized()
			CK.thorn_into(small, pnt + out * vr * 0.6, (out + along * 0.4).normalized(), rng.randf_range(0.07, 0.12), vr * 0.7, along * 0.03)
	body_root.add_child(ML.mesh_instance(vines.to_mesh(), vine_mat))
	body_root.add_child(ML.mesh_instance(small.to_mesh(), thorn_mat))

	# big curved thorns that wither when it is calmed (front is -Z, so keep the face clear)
	for i in 13:
		var dir := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.15, 1.0), rng.randf_range(-0.2, 1.0)).normalized()
		if dir.z < -0.3 and dir.y < 0.5:
			dir.z = -dir.z
		var pivot := Node3D.new()
		pivot.position = dir * 0.36
		pivot.basis = Basis(Quaternion(Vector3.UP, dir))
		var tb := FL.Buf.new()
		var length := rng.randf_range(0.28, 0.48)
		CK.thorn_into(tb, Vector3.ZERO, Vector3.UP, length, rng.randf_range(0.05, 0.07), Vector3(rng.randf_range(-0.12, 0.12), 0, rng.randf_range(0.04, 0.14)), 6)
		pivot.add_child(ML.mesh_instance(tb.to_mesh(), thorn_mat))
		body_root.add_child(pivot)
		_spikes.append(pivot)

	# the face: heavy bramble brows, glowing eyes, a jagged little mouth
	_eye_mat = CK.glow(Color(1.0, 0.28, 0.62), 4.0)
	_eye = Node3D.new()
	body_root.add_child(_eye)
	CK.eyes(_eye, Vector3(0, 0.06, -0.36), 0.26, 0.075, _eye_mat)
	var brow := FL.Buf.new()
	for side: float in [-1.0, 1.0]:
		var bp: Array[Vector3] = [Vector3(side * 0.22, 0.2, -0.33), Vector3(side * 0.12, 0.15, -0.4), Vector3(side * 0.02, 0.1, -0.42)]
		CK.tube_into(brow, bp, CK.taper(3, 0.045, 0.025), 8)
	_eye.add_child(ML.mesh_instance(brow.to_mesh(), vine_mat))
	var mouth := ML.mesh_instance(CK.ellipsoid(0.11, 0.035, 0.04, 8, 16), ML.std(Color(0.08, 0.02, 0.06), 0.6), false)
	mouth.position = Vector3(0, -0.1, -0.39)
	_eye.add_child(mouth)
	var fangs := FL.Buf.new()
	for fx in [-0.06, -0.02, 0.03, 0.07]:
		CK.thorn_into(fangs, Vector3(fx, -0.075, -0.415), Vector3(0, -1, -0.2), 0.05, 0.012, Vector3.ZERO, 3)
	_eye.add_child(ML.mesh_instance(fangs.to_mesh(), ML.std(Color(0.9, 0.85, 0.75), 0.4)))

	# happy closed eyes (^ ^) for when it is calm
	_happy_eyes = Node3D.new()
	_happy_eyes.visible = false
	var happy := FL.Buf.new()
	for side: float in [-1.0, 1.0]:
		var hpts: Array[Vector3] = []
		for i in 7:
			var a := PI * float(i) / 6.0
			hpts.append(Vector3(side * 0.13 + cos(a) * 0.06, 0.05 + sin(a) * 0.045, -0.4))
		CK.tube_into(happy, hpts, CK.taper(7, 0.014, 0.014), 6)
	_happy_eyes.add_child(ML.mesh_instance(happy.to_mesh(), CK.glow(Color(1.0, 0.9, 0.5), 3.0), false))
	var smile := FL.Buf.new()
	var sp: Array[Vector3] = []
	for i in 7:
		var a := PI + PI * float(i) / 6.0
		sp.append(Vector3(cos(a) * 0.07, -0.06 + sin(a) * 0.04, -0.405))
	CK.tube_into(smile, sp, CK.taper(7, 0.012, 0.012), 6)
	_happy_eyes.add_child(ML.mesh_instance(smile.to_mesh(), ML.std(Color(0.1, 0.05, 0.04), 0.6), false))
	body_root.add_child(_happy_eyes)

	# leaves and a little flower that grow when it is calmed
	var leaf_buf := FL.Buf.new()
	CK.blade_into(leaf_buf, Vector3.ZERO, Vector3.UP, Vector3.BACK, 0.3, 0.14, Color(0.3, 0.55, 0.2), Color(0.55, 0.8, 0.35), 0.25, 0.25)
	var leaf_mesh := leaf_buf.to_mesh()
	var leaf_mat := ML.vertex_color_mat(0.6, true)
	for i in 9:
		var dir := Vector3(rng.randf_range(-1, 1), rng.randf_range(0.2, 1.0), rng.randf_range(-0.3, 1)).normalized()
		var pivot := Node3D.new()
		pivot.position = dir * 0.4
		pivot.basis = Basis(Quaternion(Vector3.UP, dir)).rotated(dir, rng.randf() * TAU)
		pivot.add_child(ML.mesh_instance(leaf_mesh, leaf_mat))
		pivot.scale = Vector3.ONE * 0.01
		body_root.add_child(pivot)
		_leaves.append(pivot)
	var flower := Node3D.new()
	flower.position = Vector3(0, 0.4, 0.05)
	var fl := ML.mesh_instance(ML.wildflower(), ML.vertex_color_mat(0.6, true))
	fl.scale = Vector3.ONE * 2.2
	fl.position = Vector3(0, -0.3, 0)
	flower.add_child(fl)
	flower.scale = Vector3.ONE * 0.01
	body_root.add_child(flower)
	_leaves.append(flower)

	# four gnarled root legs
	var leg_mesh_buf := FL.Buf.new()
	var lp: Array[Vector3] = [Vector3(0, 0, 0), Vector3(0, -0.14, -0.04), Vector3(0, -0.28, 0.0), Vector3(0, -0.38, -0.08)]
	var lr: Array[float] = [0.07, 0.06, 0.05, 0.035]
	CK.tube_into(leg_mesh_buf, lp, lr, 10)
	for t in 3:
		CK.thorn_into(leg_mesh_buf, Vector3(0, -0.36, -0.07), Vector3((t - 1) * 0.5, -0.4, -1.0).normalized(), 0.09, 0.022, Vector3(0, -0.03, 0), 3)
	var leg_mesh := leg_mesh_buf.to_mesh()
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var hip := Node3D.new()
			hip.position = Vector3(sx * 0.2, 0.32, sz * 0.15)
			hip.rotation.z = sx * 0.25
			hip.add_child(ML.mesh_instance(leg_mesh, vine_mat))
			_visual.add_child(hip)
			_legs.append(hip)

	if warden:
		# a crown of great hooked horns and a mantle of bramble
		var horns := FL.Buf.new()
		for i in 7:
			var a := float(i) / 7.0 * PI - PI * 0.5
			var dir := Vector3(sin(a) * 0.8, 0.75, 0.25 + cos(a) * 0.1).normalized()
			CK.thorn_into(horns, dir * 0.36, dir, rng.randf_range(0.36, 0.55), 0.075, Vector3(0, 0.08, 0.14), 7)
		body_root.add_child(ML.mesh_instance(horns.to_mesh(), thorn_mat))
		_eye_mat.emission_energy_multiplier = 6.5

	# a little larger than it used to be, so it reads among the grass
	for c in _visual.get_children():
		(c as Node3D).scale *= _size
		(c as Node3D).position *= _size

	_label = FX.label("", Color.WHITE, 80, 0.006)
	_label.position = Vector3(0, 1.8 * _k, 0)
	_label.visible = false
	add_child(_label)
	if warden:
		_hp_label = FX.label("", Color(1.0, 0.55, 0.7), 64, 0.006)
		_hp_label.position = Vector3(0, 1.95 * _k, 0)
		add_child(_hp_label)
		_update_hp_label()


func get_target_point() -> Vector3:
	return global_position + Vector3(0, 0.75 * _k, 0)


func is_calm() -> bool:
	return state == State.CALM or _defeated


func is_defeated() -> bool:
	return _defeated


func is_hostile() -> bool:
	return state != State.CALM and _charm == null and not _defeated


## Each note of its combo: a right note makes it flinch, a wrong one only
## makes it angrier.
func on_combo_note(correct: bool) -> void:
	if state == State.WANDER:
		state = State.CHASE
	if correct:
		_flash = 1.0
		if not warden and is_on_floor() and _player != null:
			velocity += -_flat_dir(_player.global_position) * 2.0 + Vector3(0, 2.2, 0)
	else:
		_flash = 0.5


## A combo finished: a Thornling breaks apart; the Warden reels and a fresh
## combo floats up until all three are done.
func on_combo_complete(round_i: int, of: int) -> void:
	if not warden or round_i >= of:
		_defeat()
		return
	hp = WARDEN_HP - round_i * (WARDEN_HP / WARDEN_ROUNDS)
	_update_hp_label()
	_flash = 1.0
	_windup = 0.0
	_charge_t = 0.0
	_retreat_t = 1.4
	if _player != null:
		velocity += -_flat_dir(_player.global_position) * 3.0 + Vector3(0, 3.0, 0)
	Charm.strike_fx(self, get_target_point())
	Audio.play_at("hiss", global_position, 4.0, 0.5)
	GameState.show_message("The Warden reels! Its thorns droop... one last combo!", 3.5)


func _update_hp_label() -> void:
	if _hp_label == null:
		return
	var bar := ""
	for i in WARDEN_HP:
		bar += "\u25c6" if i < hp else "\u25c7"
	_hp_label.text = "Thorn Warden\n" + bar


func _defeat() -> void:
	if _defeated:
		return
	if combo != null:
		combo.call("retire")
	_defeated = true
	_label.visible = false
	if _hp_label != null:
		_hp_label.visible = false
	remove_from_group("note_target")
	remove_from_group("harp_target")
	remove_from_group("enemy")
	remove_from_group("thornling")
	collision_layer = 0
	collision_mask = 0
	set_physics_process(false)
	Charm.defeat_fx(self, get_target_point(), _visual)
	defeated.emit()
	calmed.emit()


func get_harp_point() -> Vector3:
	return get_target_point()


## The harp's music doesn't hurt it: only a combo does.
func on_harp(_n: int, _origin: Vector3, _sweep: bool) -> void:
	pass


func ally_hit(_from: Vector3) -> void:
	pass


func _physics_process(delta: float) -> void:
	_t += delta
	_hurt_cd = maxf(_hurt_cd - delta, 0.0)
	_hiss_cd = maxf(_hiss_cd - delta, 0.0)
	_hint_cd = maxf(_hint_cd - delta, 0.0)
	_retreat_t = maxf(_retreat_t - delta, 0.0)
	if _player == null:
		_player = get_tree().get_first_node_in_group("player") as Node3D
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	var move_dir := Vector3.ZERO
	var speed := 0.0
	var dist := 999.0
	if _player != null:
		dist = global_position.distance_to(_player.global_position)
	var player_active: bool = _player != null and GameState.in_game and _player.get("control_enabled") == true

	if _charm != null:
		# charmed: keep a few metres from the creature it is fighting, or trot after you
		var tgt = _charm.get("ally_target")
		if tgt != null and is_instance_valid(tgt):
			var tpos: Vector3 = (tgt as Node3D).global_position
			var d := global_position.distance_to(tpos)
			move_dir = _flat_dir(tpos)
			if d < 4.0:
				move_dir = -move_dir
			speed = 3.4 if (d > 6.0 or d < 4.0) else 0.0
		elif _player != null and dist > 3.0:
			move_dir = _flat_dir(_player.global_position)
			speed = 3.0
	else:
		match state:
			State.WANDER:
				_wander_t -= delta
				if _wander_t <= 0.0 or global_position.distance_to(_wander_target) < 1.0:
					_wander_t = randf_range(2.0, 5.0)
					_wander_target = home + Vector3(randf_range(-7, 7), 0, randf_range(-7, 7))
				move_dir = _flat_dir(_wander_target)
				speed = 1.4
				if player_active and dist < 10.0 and not GameState.restored:
					state = State.CHASE
					if _hiss_cd <= 0.0:
						_hiss_cd = 4.0
						Audio.play_at("hiss", global_position, 0.0, randf_range(0.9, 1.15))
			State.CHASE:
				if _player != null:
					move_dir = _flat_dir(_player.global_position)
				speed = 3.2
				if warden:
					speed = 3.5 if hp > WARDEN_TAME_HP else 2.4
					_warden_think(delta, dist, player_active)
					if _windup > 0.0:
						speed = 0.0
					elif _charge_t > 0.0:
						move_dir = _charge_dir
						speed = 12.5
				else:
					_small_attack(delta, dist)
					_volley(delta, dist)
					if _windup > 0.0 or _volley_t >= 0.0:
						speed = 0.0
					elif _charge_t > 0.0:
						move_dir = _charge_dir
						speed = 8.5
				if _retreat_t > 0.0:
					move_dir = -move_dir
					speed = 2.4
				if not player_active or dist > (34.0 if warden else 22.0) or global_position.distance_to(home) > 30.0:
					state = State.WANDER
					_windup = 0.0
					_charge_t = 0.0
					_volley_t = -1.0
				elif warden and dist < 1.15 * _k and _hurt_cd <= 0.0 and _retreat_t <= 0.0:
					_hurt_cd = 3.0
					_retreat_t = 1.8
					_player.call("take_hit", global_position)
					EFX.swipe(get_parent(), global_position + Vector3(0, 1.2 * _k, 0), move_dir, Color(1.0, 0.5, 0.35), 2.2)
					EFX.impact(get_parent(), _player.global_position, Color(0.6, 0.5, 0.4), 1.3)
					velocity += -move_dir * (1.5 if warden else 4.0) + Vector3(0, 0.0 if warden else 3.0, 0)
					if warden:
						_charge_t = 0.0
						_retreat_t = 1.0
			State.WAVER:
				_waver_t -= delta
				_visual.rotation.z = sin(_t * 18.0) * 0.12
				_label.position.y = 1.8 + sin(_t * 4.0) * 0.08
				if _waver_t <= 0.0:
					dissonance = 1
					state = State.CHASE
					_label.visible = false
					_visual.rotation.z = 0.0
			State.CALM:
				_follow_t -= delta
				if _follow_t > 0.0 and _player != null and dist > 3.0:
					move_dir = _flat_dir(_player.global_position)
					speed = 3.0
				else:
					_wander_t -= delta
					if _wander_t <= 0.0:
						_wander_t = randf_range(3.0, 7.0)
						_wander_target = home + Vector3(randf_range(-5, 5), 0, randf_range(-5, 5))
					if global_position.distance_to(_wander_target) > 1.0:
						move_dir = _flat_dir(_wander_target)
						speed = 1.0

	var target_v := move_dir * speed
	velocity.x = move_toward(velocity.x, target_v.x, 12.0 * delta)
	velocity.z = move_toward(velocity.z, target_v.z, 12.0 * delta)
	# bouncy hops while moving
	if is_on_floor() and speed > 0.5:
		_hop_t -= delta
		if _hop_t <= 0.0:
			var lively := state == State.CHASE or _charm != null
			_hop_t = 0.42 if lively else 0.7
			velocity.y = 3.6 if lively else 2.4
			if warden:
				_hop_t *= 1.6
				velocity.y *= 0.55
				if _charge_t > 0.0 or _windup > 0.0:
					velocity.y = 0.0
	move_and_slide()

	if move_dir.length() > 0.1:
		var yaw := atan2(-move_dir.x, -move_dir.z)
		_visual.rotation.y = lerp_angle(_visual.rotation.y, yaw, delta * 8.0)
	# squash and stretch
	var stretch := clampf(velocity.y * 0.05, -0.15, 0.2)
	_visual.scale = Vector3(1.0 - stretch * 0.5, 1.0 + stretch, 1.0 - stretch * 0.5)
	# scuttling root legs, a rolling body, thorns bristling while it is angry
	var hspeed := Vector2(velocity.x, velocity.z).length()
	_gait += delta * (4.0 + hspeed * 4.5)
	var stride := clampf(hspeed / 3.0, 0.0, 1.0)
	for i in _legs.size():
		var ph := _gait + (PI if i == 1 or i == 2 else 0.0)
		_legs[i].rotation.x = sin(ph) * 0.7 * stride
		if not is_on_floor():
			_legs[i].rotation.x = lerpf(_legs[i].rotation.x, (0.6 if i % 2 == 0 else -0.6), 0.5)
	_body.position.y = (0.58 + absf(sin(_gait)) * 0.05 * stride + sin(_t * 2.2) * 0.012) * _size
	if _windup > 0.0:
		# rearing back before a charge: it shudders and its eyes flare
		_visual.rotation.x = lerpf(_visual.rotation.x, 0.35, delta * 8.0)
		_visual.rotation.z = sin(_t * 40.0) * 0.06
		_flash = maxf(_flash, 0.7)
	elif warden:
		_visual.rotation.x = lerpf(_visual.rotation.x, -0.25 if _charge_t > 0.0 else 0.0, delta * 8.0)
		_visual.rotation.z = lerpf(_visual.rotation.z, 0.0, delta * 8.0)
	_body.rotation.x = -0.18 * stride + sin(_gait * 2.0) * 0.04 * stride
	var angry := state == State.CHASE or state == State.WAVER
	for i in _spikes.size():
		if state != State.CALM:
			var bristle := 1.0
			if _volley_t >= 0.0:
				# thorns stand on end before the volley
				bristle = 1.0 + 0.35 * clampf(1.0 - _volley_t / 0.8, 0.0, 1.0)
			_spikes[i].scale = Vector3.ONE * (bristle + (sin(_t * 23.0 + i) * 0.06 if angry else 0.0))
	_body_mat.emission = EFX.DANGER if _windup > 0.0 else Color(1, 1, 1)
	if _aura != null:
		_aura.emitting = state != State.CALM and not _defeated and _charm == null
	if _windup > 0.0:
		_body_mat.emission_energy_multiplier = 0.6 + 0.6 * sin(_t * 24.0)
	elif _flash > 0.0:
		_flash = maxf(_flash - delta * 3.0, 0.0)
		_body_mat.emission_energy_multiplier = _flash * 2.0
	# never wander into deep water
	if global_position.y < -1.5:
		global_position = home + Vector3(0, 1.0, 0)
		velocity = Vector3.ZERO


## The Warden's tricks while it chases: wind up and charge in a straight
## line, and call little Thornlings out of the ground now and then.
func _warden_think(delta: float, dist: float, active: bool) -> void:
	if _windup > 0.0:
		_windup -= delta
		if _windup <= 0.0:
			_charge_t = 0.8
			Audio.play_at("wind", global_position, 0.0, 0.6)
		return
	if _charge_t > 0.0:
		_charge_t -= delta
		if int(_t * 20.0) % 2 == 0:
			FX.burst(get_parent(), global_position + Vector3(0, 0.3, 0), Color(0.45, 0.35, 0.3), 3, 1.5, 0.3)
		if _charge_t <= 0.0:
			_charge_cd = randf_range(4.0, 5.5) if hp > WARDEN_TAME_HP else randf_range(6.0, 8.0)
		return
	_charge_cd -= delta
	_summon_cd -= delta
	if not active:
		return
	if _charge_cd <= 0.0 and dist < 18.0 and dist > 3.0:
		_windup = 0.85
		Audio.play_at("hiss", global_position, 4.0, 0.5)
		# the charge will go straight down the lane it shows
		_charge_dir = _flat_dir(_player.global_position) if _player != null else -_visual.global_basis.z
		EFX.charge_lane(get_parent(), global_position, _charge_dir, 15.0, 3.2, 0.85)
	elif _summon_cd <= 0.0 and hp > WARDEN_TAME_HP:
		_summon_cd = randf_range(10.0, 13.0)
		var alive := 0
		for t in get_tree().get_nodes_in_group("warden_brood"):
			if not t.call("is_calm"):
				alive += 1
		for _i in mini(2, 4 - alive):
			var a := randf() * TAU
			var t = (load("res://scripts/gameplay/thornling.gd") as GDScript).new()
			t.position = global_position + Vector3(cos(a) * 3.5, 0.6, sin(a) * 3.5)
			t.home = home
			get_parent().add_child(t)
			t.add_to_group("warden_brood")
			t.set("state", State.CHASE)
			FX.smoke_puff(get_parent(), t.position - Vector3(0, 0.5, 0), 0.9, Color(0.5, 0.42, 0.36), 10)
		Audio.play_at("hiss", global_position, 2.0, 0.8)
		if alive < 4:
			GameState.show_message("The Warden calls its brood out of the ground!", 2.5)


## A little Thornling's bite: it crouches and glows for a moment, then
## springs at you. Step aside while it crouches and it snaps at the air.
func _small_attack(delta: float, dist: float) -> void:
	if _windup > 0.0:
		_windup -= delta
		if _windup <= 0.0:
			_charge_t = 0.32
			_lunge_hit = false
			if _player != null:
				_charge_dir = _flat_dir(_player.global_position)
			velocity.y = 3.2
			Audio.play_at("wind", global_position, -6.0, 1.6)
		return
	if _charge_t > 0.0:
		_charge_t -= delta
		if not _lunge_hit and _player != null and dist < 1.35 * _k:
			_lunge_hit = true
			_hurt_cd = 2.6
			_retreat_t = 1.4
			_player.call("take_hit", global_position)
			EFX.swipe(get_parent(), global_position + Vector3(0, 0.6, 0), _charge_dir, Color(1.0, 0.5, 0.35), 1.0)
			Audio.play_at("snap", global_position, -2.0, 1.4)
		if _charge_t <= 0.0 and not _lunge_hit:
			_retreat_t = 0.9
		return
	if dist < 2.7 and _hurt_cd <= 0.0 and _retreat_t <= 0.0 and is_on_floor():
		_windup = 0.45
		Audio.play_at("hiss", global_position, -4.0, 1.3)


## The little Thornling's thorn volley: from a few metres off it plants its
## feet, bristles (its thorns stand on end and three lanes light up), then
## looses a fan of three thorns. Close the gap or sidestep between the lanes.
func _volley(delta: float, dist: float) -> void:
	if _volley_t >= 0.0:
		_volley_t -= delta
		_flash = maxf(_flash, 0.5)
		if _volley_t < 0.0:
			Audio.play_at("snap", global_position, -2.0, 1.8)
			for k in 3:
				var dir := _volley_dir.rotated(Vector3.UP, deg_to_rad(-20.0 + 20.0 * k))
				var s = FoeShot.new()
				s.look = "dart"
				s.color = Color(0.85, 0.55, 0.3)
				s.radius = 0.12
				s.speed = 10.0
				s.velocity = dir * 10.0 + Vector3(0, 0.6, 0)
				s.gravity = 1.2
				s.life = 1.6
				s.poppable = false
				get_parent().add_child(s)
				s.global_position = global_position + Vector3(0, 0.75, 0) + dir * 0.6
			_volley_cd = randf_range(5.0, 7.5)
			velocity += -_volley_dir * 2.0 + Vector3(0, 2.0, 0)
		return
	_volley_cd -= delta
	if warden or _windup > 0.0 or _charge_t > 0.0 or _player == null or not is_on_floor():
		return
	if _volley_cd <= 0.0 and dist > 4.5 and dist < 11.0 and _retreat_t <= 0.0:
		_volley_t = 0.8
		_volley_dir = _flat_dir(_player.global_position)
		Audio.play_at("hiss", global_position, -3.0, 1.6)
		for k in 3:
			var dir := _volley_dir.rotated(Vector3.UP, deg_to_rad(-20.0 + 20.0 * k))
			EFX.charge_lane(get_parent(), global_position, dir, 13.0, 0.7, 0.8)


func _flat_dir(target: Vector3) -> Vector3:
	var d := target - global_position
	d.y = 0.0
	if d.length() < 0.05:
		return Vector3.ZERO
	return d.normalized()


## A single note just glints off it: only the combo counts.
func on_note_hit(n: int, pos: Vector3) -> void:
	if _defeated:
		return
	FX.sparkle_burst(get_parent(), pos, GameState.NOTE_COLORS[n], 4, 1.4, 0.1)


func _enter_waver() -> void:
	var found: Array[int] = []
	for i in 7:
		if GameState.has_note(i) and i != Charm.CHARM_NOTE and i != Charm.attack_note():
			found.append(i)
	if found.is_empty():
		dissonance = 1
		state = State.CHASE
		return
	state = State.WAVER
	_waver_t = 6.0
	_waver_note = found[randi() % found.size()]
	var col: Color = GameState.NOTE_COLORS[_waver_note]
	_label.text = GameState.NOTE_NAMES[_waver_note]
	_label.modulate = col.lightened(0.35)
	_label.visible = true
	FX.burst(get_parent(), global_position + Vector3(0, 0.8, 0), col, 14, 3.0)
	if not _waver_hint_shown:
		_waver_hint_shown = true
		GameState.show_message("The Thornling wavers! Quickly, play the note it shows to calm it.", 4.0)


func _calm(with_fanfare: bool) -> void:
	state = State.CALM
	remove_from_group("note_target")
	remove_from_group("harp_target")
	_follow_t = 0.0 if warden else 10.0
	_windup = 0.0
	_charge_t = 0.0
	if _hp_label != null:
		_hp_label.visible = false
	_label.visible = false
	_visual.rotation.z = 0.0
	_eye.visible = false
	_happy_eyes.visible = true
	var tw := create_tween().set_parallel(true)
	for s in _spikes:
		tw.tween_property(s, "scale", Vector3.ONE * 0.01, 0.6)
	for l in _leaves:
		tw.tween_property(l, "scale", Vector3.ONE, 0.8).set_delay(0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_body_mat, "albedo_color", Color(0.38, 0.55, 0.28), 1.0)
	if with_fanfare:
		Audio.play_at("calm", global_position, 0.0)
		FX.burst(get_parent(), global_position + Vector3(0, 0.8, 0), Color(0.7, 1.0, 0.5), 30, 4.0)
	velocity.y = 4.5
	calmed.emit()


## The forest is restored: whatever still lurks simply fades away.
func calm_instantly() -> void:
	if _defeated:
		return
	if combo != null:
		combo.call("retire")
	_defeated = true
	_label.visible = false
	if _hp_label != null:
		_hp_label.visible = false
	remove_from_group("note_target")
	remove_from_group("harp_target")
	remove_from_group("enemy")
	collision_layer = 0
	collision_mask = 0
	set_physics_process(false)
	FX.sparkle_burst(get_parent(), get_target_point(), Color(1.0, 0.92, 0.65), 14, 2.0, 0.14)
	var tw := create_tween()
	tw.tween_property(_visual, "scale", Vector3.ONE * 0.01, 0.6).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(func() -> void: visible = false)
	defeated.emit()
	calmed.emit()
