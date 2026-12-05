extends "res://scripts/gameplay/swamp/swamp_creature.gd"
## The Mire Toad: a squat, warty toad the size of a barrel, mottled olive
## with glowing toxic spots. It sits on the hummocks croaking, swells its
## throat sac when you come near and spits a glob of toxic slime that
## leaves a stinging puddle where it lands; now and then it hops to a new
## spot. B strikes it; play its note twice (or hold it on the violin) to
## calm it.

enum T { SIT, AIM, HOP }

var _state := T.SIT
var _cd := 2.0
var _hop_t := 6.0
var _rig: Node3D
var _sac: Node3D
var _sac_mat: StandardMaterial3D
var _jaw: Node3D
var _legs_back: Array[Node3D] = []
var _eye_mat: StandardMaterial3D
var _croak_t := 3.0
var _spots_mat: StandardMaterial3D

const Lob := preload("res://scripts/gameplay/swamp/lob.gd")


func _init() -> void:
	combo_notes = 5
	hp = 3
	dissonance = 2
	body_radius = 0.7
	target_height = 0.8
	aggro_range = 20.0
	walk_speed = 0.0
	label_height = 2.1


func _build() -> void:
	calm_note = pick_calm_note(int(absf(home.x * 5.0 + home.z * 3.0)) + 1)
	_rig = Node3D.new()
	_visual.add_child(_rig)
	var skin := CK.mat("cap", Color(0.3, 0.36, 0.15))
	skin.roughness = 0.35
	var belly := CK.mat("cap", Color(0.68, 0.64, 0.42))
	var wart := CK.mat("cap", Color(0.38, 0.4, 0.2))
	_spots_mat = CK.glow(Color(0.75, 0.95, 0.2), 1.6)
	_flash_mats.append(skin)
	# the body and the broad flat head
	_rig.add_child(_mi(CK.ellipsoid(0.88, 0.62, 0.92, 14, 20), skin, Vector3(0, 0.62, 0.1)))
	_rig.add_child(_mi(CK.ellipsoid(0.78, 0.45, 0.8, 12, 18), belly, Vector3(0, 0.45, 0.0)))
	_rig.add_child(_mi(CK.ellipsoid(0.72, 0.42, 0.62, 12, 18), skin, Vector3(0, 0.82, -0.62)))
	# the wide mouth: a dark seam and a lower jaw that drops to spit
	_jaw = Node3D.new()
	_jaw.position = Vector3(0, 0.66, -0.4)
	_rig.add_child(_jaw)
	_jaw.add_child(_mi(CK.ellipsoid(0.66, 0.16, 0.52, 10, 16), belly, Vector3(0, -0.04, -0.3)))
	var seam := ML.std(Color(0.08, 0.05, 0.04), 0.6)
	_rig.add_child(_mi(CK.ellipsoid(0.68, 0.025, 0.58, 8, 18), seam, Vector3(0, 0.68, -0.68)))
	# the throat sac that swells before it spits
	_sac = Node3D.new()
	_sac.position = Vector3(0, 0.45, -0.85)
	_rig.add_child(_sac)
	_sac_mat = CK.mat("cap", Color(0.85, 0.55, 0.45))
	_sac_mat.emission = Color(0.7, 0.9, 0.2)
	_sac_mat.emission_energy_multiplier = 0.0
	_sac.add_child(_mi(CK.ellipsoid(0.38, 0.3, 0.32, 10, 14), _sac_mat, Vector3.ZERO))
	_sac.scale = Vector3.ONE * 0.4
	# golden eyes with a black bar of a pupil, high on the head
	_eye_mat = CK.glow(Color(1.0, 0.78, 0.22), 2.4)
	for side: float in [-1.0, 1.0]:
		_rig.add_child(_mi(CK.ellipsoid(0.2, 0.17, 0.2, 10, 12), skin, Vector3(side * 0.42, 1.15, -0.58)))
		_rig.add_child(_mi(CK.ellipsoid(0.14, 0.13, 0.12, 10, 12), _eye_mat, Vector3(side * 0.44, 1.2, -0.68)))
		_rig.add_child(_mi(ML.box(Vector3(0.14, 0.03, 0.02)), ML.std(Color(0.02, 0.02, 0.02), 0.2), Vector3(side * 0.44, 1.21, -0.79)))
	# warts and glowing toxic spots all over the back
	for k in 26:
		var a := randf() * TAU
		var y := randf_range(0.65, 1.15)
		var r := randf_range(0.45, 0.82)
		var p := Vector3(cos(a) * r, y, sin(a) * r * 0.95 + 0.1)
		var sz := randf_range(0.05, 0.12)
		_rig.add_child(_mi(CK.ellipsoid(sz, sz * 0.7, sz, 6, 8), _spots_mat if k % 4 == 0 else wart, p))
	# front legs, and great folded back legs with webbed feet
	for side: float in [-1.0, 1.0]:
		var fl := CK.curve(Vector3(side * 0.55, 0.5, -0.55), Vector3(side * 0.3, -1, -0.15), 0.55, Vector3(0, 0, -0.05), 4)
		_rig.add_child(ML.mesh_instance(CK.tube(fl, CK.taper(fl.size(), 0.13, 0.09), 8), skin))
		_rig.add_child(_mi(CK.ellipsoid(0.16, 0.04, 0.2, 6, 10), skin, fl[fl.size() - 1] + Vector3(side * 0.04, 0.0, -0.1)))
		var leg := Node3D.new()
		leg.position = Vector3(side * 0.7, 0.45, 0.55)
		_rig.add_child(leg)
		leg.add_child(_mi(CK.ellipsoid(0.3, 0.26, 0.45, 10, 14), skin, Vector3(side * 0.1, 0.05, 0.0)))
		var shin := CK.curve(Vector3(side * 0.2, -0.05, 0.35), Vector3(side * 0.1, -0.6, -0.9), 0.8, Vector3(0, 0.05, 0), 4)
		leg.add_child(ML.mesh_instance(CK.tube(shin, CK.taper(shin.size(), 0.12, 0.08), 8), skin))
		leg.add_child(_mi(CK.ellipsoid(0.22, 0.04, 0.3, 6, 10), skin, shin[shin.size() - 1] + Vector3(0, -0.02, -0.15)))
		_legs_back.append(leg)
	_visual.scale = Vector3.ONE * 1.15


func _mi(mesh: Mesh, mat: Material, pos: Vector3) -> MeshInstance3D:
	var m := ML.mesh_instance(mesh, mat)
	m.position = pos
	return m


func _think(delta: float) -> void:
	_cd = maxf(_cd - delta, 0.0)
	_hop_t -= delta
	var active := player_active()
	var dist := player_dist()
	match _state:
		T.SIT:
			if active and dist < aggro_range:
				face(flat_dir(_player.global_position), delta * 4.0)
				if _cd <= 0.0 and dist > 3.0:
					_state = T.AIM
					set_state_time()
					windup(0.9)
					Audio.play_at("croak_2", global_position, 2.0, 0.85)
				elif dist < 3.5 and is_on_floor() and _cd <= 1.0:
					_hop((global_position - _player.global_position).normalized() * 4.0)
			if _hop_t <= 0.0 and is_on_floor():
				var to := home + Vector3(randf_range(-5, 5), 0, randf_range(-5, 5))
				_hop(to - global_position)
		T.AIM:
			face(flat_dir(_player.global_position) if _player != null else facing(), delta * 6.0)
			var k := clampf(_state_t / 0.9, 0.0, 1.0)
			_sac.scale = Vector3.ONE * (0.4 + 0.9 * k)
			_sac_mat.emission_energy_multiplier = 2.0 * k
			if _state_t >= 0.9:
				_spit()
				_state = T.SIT
				_cd = randf_range(2.4, 3.4)
		T.HOP:
			if is_on_floor() and _state_t > 0.2:
				_state = T.SIT
				Audio.play_at("thud", global_position, -6.0, 0.8)
				FX.burst(get_parent(), global_position, Color(0.4, 0.34, 0.2), 10, 2.0, 0.2)


func _hop(dir: Vector3) -> void:
	var d := dir
	d.y = 0.0
	if d.length() < 0.5:
		return
	d = d.limit_length(5.0)
	velocity = d * 1.6 + Vector3(0, 6.5, 0)
	_state = T.HOP
	set_state_time()
	_hop_t = randf_range(6.0, 9.0)
	face(d.normalized(), 1.0)


func _spit() -> void:
	if _player == null:
		return
	var lead: Vector3 = (_player.get("velocity") as Vector3) * 0.55
	lead.y = 0.0
	var tgt := _player.global_position + lead
	tgt.y = surface_at(tgt) + 0.05
	var mouth := global_position + facing() * 0.9 + Vector3(0, 0.9, 0)
	var lob := Lob.new()
	lob.kind = "toxic"
	lob.size = 0.28
	lob.splash = 1.3
	lob.leaves = "toxic"
	lob.pool_radius = 1.4
	lob.pool_life = 4.0
	lob.start = mouth
	lob.target = tgt
	lob.flight = clampf(mouth.distance_to(tgt) / 13.0, 0.6, 1.4)
	lob.arc = 2.5 + mouth.distance_to(tgt) * 0.18
	get_parent().add_child(lob)
	Audio.play_at("splat", mouth, -4.0, 1.5)
	_sac.scale = Vector3.ONE * 0.4
	_sac_mat.emission_energy_multiplier = 0.0


func _on_note(n: int, _pos: Vector3) -> void:
	if n == calm_note:
		hurt(1)
		show_hint("The toad shudders at its own note. Once more!", "hint_toad_note")
	else:
		FX.burst(get_parent(), get_target_point(), GameState.NOTE_COLORS[n], 8, 2.0)


func _on_calm() -> void:
	_sac.scale = Vector3.ONE * 0.4
	_sac_mat.emission_energy_multiplier = 0.0
	_spots_mat.emission_energy_multiplier = 0.4


func _animate(delta: float) -> void:
	# breathing, and a lazy croak every so often
	var breathe := 0.5 + 0.5 * sin(_t * 2.2)
	if _state != T.AIM:
		_sac.scale = _sac.scale.lerp(Vector3.ONE * (0.4 + 0.12 * breathe), delta * 6.0)
	_rig.scale = Vector3(1.0 + 0.02 * breathe, 1.0 - 0.02 * breathe, 1.0)
	_jaw.rotation.x = lerpf(_jaw.rotation.x, (0.35 if _state == T.AIM and _state_t > 0.7 else 0.0), delta * 10.0)
	var air := 0.0 if is_on_floor() else 1.0
	for leg in _legs_back:
		leg.rotation.x = lerpf(leg.rotation.x, -0.9 * air, delta * 10.0)
	_croak_t -= delta
	if _croak_t <= 0.0:
		_croak_t = randf_range(4.0, 9.0)
		if is_hostile() or randf() < 0.4:
			Audio.play_at("croak_%d" % (randi() % 3), global_position, -13.0, randf_range(0.85, 1.05))
			var tw := create_tween()
			tw.tween_property(_sac, "scale", Vector3.ONE * 0.9, 0.12)
			tw.tween_property(_sac, "scale", Vector3.ONE * 0.4, 0.25)
