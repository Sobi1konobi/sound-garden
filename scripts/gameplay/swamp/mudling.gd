extends "res://scripts/gameplay/swamp/swamp_creature.gd"
## A Mudling: a lump of the Mirelord torn loose and given legs. Squat,
## dripping and glowing amber at the eyes, it lumbers after you, rears up
## and slams the ground, and flings clods of mud from further off. B
## strikes it; the violin's beam melts it; D can turn it against its kin.

enum M { FLUNG, CHASE, WIND, SLAM, RECOVER }

var _state := M.CHASE
var _cd := 2.0
var _rig: Node3D
var _arms: Array[Node3D] = []
var _eye_mat: StandardMaterial3D
var _drip: GPUParticles3D
var fling_from := Vector3.ZERO
var fling_to := Vector3.ZERO
var _fling_t := 0.0

const Lob := preload("res://scripts/gameplay/swamp/lob.gd")
const Pool := preload("res://scripts/gameplay/swamp/hazard_pool.gd")


func _init() -> void:
	combo_notes = 4
	hp = 4
	body_radius = 0.6
	target_height = 0.9
	aggro_range = 60.0
	walk_speed = 3.4
	calm_note = -1


func _build() -> void:
	add_to_group("mudling")
	_rig = Node3D.new()
	_visual.add_child(_rig)
	var mud := CK.mat("cap", Color(0.24, 0.17, 0.1))
	mud.roughness = 0.2
	var mud_dark := CK.mat("cap", Color(0.14, 0.1, 0.06))
	mud_dark.roughness = 0.3
	_flash_mats.append(mud)
	_rig.add_child(_mi(ML.lumpy_blob(0.72, randi() % 999, 0.32, 12, 16, 1.0), mud, Vector3(0, 0.9, 0)))
	_rig.add_child(_mi(ML.lumpy_blob(0.5, randi() % 999, 0.3, 10, 14, 1.0), mud_dark, Vector3(0, 0.45, 0.05)))
	_rig.add_child(_mi(ML.lumpy_blob(0.45, randi() % 999, 0.35, 10, 14, 1.0), mud, Vector3(0, 1.55, -0.05)))
	# glowing eyes sunk deep in the mud, and a ragged mouth
	_eye_mat = CK.glow(Color(1.0, 0.62, 0.18), 4.0)
	for side: float in [-1.0, 1.0]:
		_rig.add_child(_mi(CK.ellipsoid(0.09, 0.07, 0.05, 8, 10), _eye_mat, Vector3(side * 0.17, 1.62, -0.42)))
	_rig.add_child(_mi(CK.ellipsoid(0.2, 0.05, 0.05, 8, 10), CK.glow(Color(0.9, 0.4, 0.1), 1.6), Vector3(0, 1.38, -0.44)))
	# long dragging arms with lumpy fists
	for side: float in [-1.0, 1.0]:
		var sh := Node3D.new()
		sh.position = Vector3(side * 0.62, 1.2, 0)
		_rig.add_child(sh)
		var pts := CK.curve(Vector3.ZERO, Vector3(side * 0.3, -1, -0.2), 1.0, Vector3(0, 0, -0.1), 5)
		sh.add_child(ML.mesh_instance(CK.tube(pts, CK.taper(pts.size(), 0.2, 0.15), 8), mud))
		sh.add_child(_mi(ML.lumpy_blob(0.26, randi() % 999, 0.3, 8, 12, 1.0), mud_dark, pts[pts.size() - 1]))
		_arms.append(sh)
	# stubby legs
	for side: float in [-1.0, 1.0]:
		_rig.add_child(_mi(ML.lumpy_blob(0.22, randi() % 999, 0.3, 8, 10, 1.3), mud_dark, Vector3(side * 0.3, 0.18, 0)))
	# mud dripping off it
	_drip = GPUParticles3D.new()
	_drip.amount = 10
	_drip.lifetime = 0.9
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.6
	pm.gravity = Vector3(0, -9.0, 0)
	pm.initial_velocity_max = 0.2
	pm.scale_min = 0.5
	pm.scale_max = 1.0
	_drip.process_material = pm
	_drip.draw_pass_1 = ML.sphere(0.05, 6, 4)
	_drip.material_override = mud_dark
	_drip.position = Vector3(0, 1.0, 0)
	_rig.add_child(_drip)
	if fling_to != Vector3.ZERO:
		_state = M.FLUNG
		_fling_t = 0.0


func _mi(mesh: Mesh, mat: Material, pos: Vector3) -> MeshInstance3D:
	var m := ML.mesh_instance(mesh, mat)
	m.position = pos
	return m


func _physics_process(delta: float) -> void:
	if _state == M.FLUNG:
		# torn from the Mirelord: it flies in an arc and lands with a splat
		_t += delta
		_fling_t += delta
		var k := clampf(_fling_t / 1.1, 0.0, 1.0)
		global_position = fling_from.lerp(fling_to, k) + Vector3(0, sin(k * PI) * 7.0, 0)
		_rig.rotation.x += delta * 8.0
		if k >= 1.0:
			_rig.rotation.x = 0.0
			_state = M.CHASE
			_cd = 1.2
			velocity = Vector3.ZERO
			Audio.play_at("splat", global_position, 2.0, 0.8)
			FX.burst(get_parent(), global_position + Vector3(0, 0.3, 0), Color(0.3, 0.22, 0.12), 24, 4.0, 0.3)
		return
	super._physics_process(delta)


func _think(delta: float) -> void:
	_cd = maxf(_cd - delta, 0.0)
	if not player_active():
		return
	var dist := player_dist()
	var to_p := flat_dir(_player.global_position)
	match _state:
		M.CHASE:
			_move_dir = to_p
			_speed = walk_speed
			face(to_p, delta * 6.0)
			if dist < 2.4:
				_state = M.WIND
				set_state_time()
				Audio.play_at("gloop", global_position, 0.0, 0.6)
				windup(0.55)
				fx_ring(global_position + facing() * 1.1, 1.9, 0.55)
			elif dist > 7.0 and dist < 16.0 and _cd <= 0.0:
				_cd = randf_range(3.5, 5.0)
				_throw()
		M.WIND:
			face(to_p, delta * 4.0)
			if _state_t > 0.55:
				_state = M.SLAM
				set_state_time()
				var at := global_position + facing() * 1.1
				Audio.play_at("slam", at, -6.0, 1.5)
				FX.burst(get_parent(), at + Vector3(0, 0.2, 0), Color(0.3, 0.22, 0.12), 20, 4.0, 0.3)
				FX.shock_ring(get_parent(), at + Vector3(0, 0.15, 0), Color(0.6, 0.45, 0.25), 4.0, 0.35, Vector3.UP, 1.5)
				splash_hurt(at, 1.9)
		M.SLAM:
			if _state_t > 0.2:
				_state = M.RECOVER
				set_state_time()
		M.RECOVER:
			if _state_t > 0.8:
				_state = M.CHASE


func _throw() -> void:
	var tgt := _player.global_position
	tgt.y = surface_at(tgt) + 0.05
	var lob := Lob.new()
	lob.kind = "mud"
	lob.size = 0.3
	lob.splash = 1.2
	lob.leaves = "mud"
	lob.pool_radius = 1.3
	lob.pool_life = 3.0
	lob.start = global_position + Vector3(0, 1.8, 0)
	lob.target = tgt
	lob.flight = 0.9
	lob.arc = 3.5
	get_parent().add_child(lob)


func _on_note(n: int, _pos: Vector3) -> void:
	FX.burst(get_parent(), get_target_point(), GameState.NOTE_COLORS[n], 8, 2.0)
	Audio.play_at("splat", global_position, -10.0, 1.6)


func _on_calm() -> void:
	# a calmed mudling simply slumps back into the mire
	_eye_mat.emission_energy_multiplier = 0.0
	var tw := create_tween()
	tw.tween_property(_visual, "scale", Vector3(1.6, 0.05, 1.6), 1.2)
	tw.tween_callback(func() -> void: defeat())


func _animate(_delta: float) -> void:
	var walk := clampf(Vector2(velocity.x, velocity.z).length() / walk_speed, 0.0, 1.0)
	_rig.rotation.z = sin(_t * 7.0) * 0.08 * walk
	_rig.position.y = absf(sin(_t * 7.0)) * 0.08 * walk
	var raise := 0.0
	if _state == M.WIND:
		raise = clampf(_state_t / 0.55, 0.0, 1.0)
	elif _state == M.SLAM:
		raise = -0.5
	for k in _arms.size():
		_arms[k].rotation.x = lerpf(sin(_t * 7.0 + k * PI) * 0.4 * walk, -2.6 * raise, absf(raise))
