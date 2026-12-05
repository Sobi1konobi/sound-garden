extends "res://scripts/gameplay/swamp/swamp_creature.gd"
## The Bloatfly: a bristly fly hanging from four blurring wings under a
## swollen, glowing sac of marsh gas. It circles lazily, then dives at you
## and vents a cloud of toxic gas (the fog shield keeps it off). B strikes
## it, but a burst sac spills its gas where it dies, so don't strike it
## overhead. The violin's beam slows it to a crawl; hold its note to calm it.

enum F { CIRCLE, STALK, DIVE, CLIMB }

var _state := F.CIRCLE
var _cd := 3.0
var _ang := 0.0
var _alt := 4.5
var _radius := 6.0
var _dive_to := Vector3.ZERO
var _time_k := 1.0          # the violin slows its time
var _slow_t := 0.0
var _wings: Array[Node3D] = []
var _sac: MeshInstance3D
var _sac_mat: StandardMaterial3D
var _buzz: AudioStreamPlayer3D
var _vented := false

const Pool := preload("res://scripts/gameplay/swamp/hazard_pool.gd")


func _init() -> void:
	combo_notes = 4
	flying = true
	hp = 2
	body_radius = 0.6
	target_height = 0.0
	aggro_range = 17.0
	label_height = 1.5


func _build() -> void:
	calm_note = pick_calm_note(int(absf(home.x * 7.0 + home.z * 2.0)) + 2)
	_ang = randf() * TAU
	_radius = randf_range(4.5, 7.5)
	_alt = randf_range(3.8, 5.5)
	var chitin := CK.mat("chitin", Color(0.12, 0.13, 0.1))
	_flash_mats.append(chitin)
	var fur := CK.mat("velvet", Color(0.25, 0.22, 0.14))
	# the gas sac: translucent, veined, glowing from inside
	_sac_mat = StandardMaterial3D.new()
	_sac_mat.albedo_color = Color(0.55, 0.75, 0.25, 0.72)
	_sac_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_sac_mat.roughness = 0.15
	_sac_mat.rim_enabled = true
	_sac_mat.rim = 0.8
	_sac_mat.emission_enabled = true
	_sac_mat.emission = Color(0.5, 0.85, 0.15)
	_sac_mat.emission_energy_multiplier = 1.4
	_sac = ML.mesh_instance(ML.lumpy_blob(0.62, randi() % 999, 0.12, 12, 18, 1.0), _sac_mat, false)
	_sac.position = Vector3(0, -0.05, 0.55)
	_visual.add_child(_sac)
	var veins := FL.Buf.new()
	for k in 7:
		var a := float(k) / 7.0 * TAU
		var pts: Array[Vector3] = []
		for i in 7:
			var t := float(i) / 6.0
			var ang := t * PI
			pts.append(Vector3(cos(a) * sin(ang) * 0.64, cos(ang) * 0.6, sin(a) * sin(ang) * 0.64))
		CK.tube_into(veins, pts, CK.taper(pts.size(), 0.012, 0.012), 4)
	var vein_mi := ML.mesh_instance(veins.to_mesh(), CK.glow(Color(0.75, 1.0, 0.3), 2.0), false)
	vein_mi.position = _sac.position
	_visual.add_child(vein_mi)
	# thorax and head with red compound eyes and a drooping proboscis
	_visual.add_child(_mi(CK.ellipsoid(0.3, 0.26, 0.34, 10, 14), chitin, Vector3(0, 0.05, -0.15)))
	_visual.add_child(_mi(CK.ellipsoid(0.28, 0.24, 0.3, 8, 12), fur, Vector3(0, 0.12, -0.1)))
	_visual.add_child(_mi(CK.ellipsoid(0.22, 0.2, 0.2, 10, 12), chitin, Vector3(0, 0.0, -0.5)))
	var eye := CK.mat("chitin", Color(0.6, 0.08, 0.05), Color(0.8, 0.1, 0.05), 0.8)
	for side: float in [-1.0, 1.0]:
		_visual.add_child(_mi(CK.ellipsoid(0.13, 0.15, 0.12, 10, 12), eye, Vector3(side * 0.14, 0.04, -0.58)))
	var prob := CK.curve(Vector3(0, -0.12, -0.62), Vector3(0, -1, -0.4), 0.35, Vector3(0, 0, 0.08), 4)
	_visual.add_child(ML.mesh_instance(CK.tube(prob, CK.taper(prob.size(), 0.035, 0.012), 6), chitin))
	# six dangling legs
	for side: float in [-1.0, 1.0]:
		for k in 3:
			var base := Vector3(side * 0.18, -0.12, -0.3 + k * 0.17)
			var pts := CK.curve(base, Vector3(side * 0.6, -1, (k - 1) * 0.3), 0.6, Vector3(0, -0.1, 0.05), 4)
			_visual.add_child(ML.mesh_instance(CK.tube(pts, CK.taper(pts.size(), 0.02, 0.008), 5), chitin))
	# four wings that blur when they beat
	var wing_mat := StandardMaterial3D.new()
	wing_mat.albedo_color = Color(0.85, 0.9, 0.8, 0.28)
	wing_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wing_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	wing_mat.vertex_color_use_as_albedo = true
	wing_mat.roughness = 0.1
	wing_mat.rim_enabled = true
	for side: float in [-1.0, 1.0]:
		for k in 2:
			var hinge := Node3D.new()
			hinge.position = Vector3(side * 0.18, 0.28, -0.25 + k * 0.18)
			_visual.add_child(hinge)
			var b := FL.Buf.new()
			CK.blade_into(b, Vector3.ZERO, Vector3(side, 0.15, 0.35 + k * 0.4).normalized(), Vector3.UP, 0.85 - k * 0.15, 0.32, Color(0.9, 0.95, 0.85), Color(0.8, 0.9, 0.75), 0.05, 0.0, 0.7)
			hinge.add_child(ML.mesh_instance(b.to_mesh(), wing_mat, false))
			_wings.append(hinge)
	_visual.scale = Vector3.ONE * 1.3
	_buzz = Audio.make_loop_player("buzz", -18.0)
	_buzz.unit_size = 5.0
	_buzz.max_distance = 30.0
	add_child(_buzz)


func _mi(mesh: Mesh, mat: Material, pos: Vector3) -> MeshInstance3D:
	var m := ML.mesh_instance(mesh, mat)
	m.position = pos
	return m


func _on_beamed(_delta: float, _pos: Vector3) -> void:
	_slow_t = 0.4


func _think(delta: float) -> void:
	_slow_t = maxf(_slow_t - delta, 0.0)
	_time_k = move_toward(_time_k, 0.22 if _slow_t > 0.0 else 1.0, delta * 3.0)
	var dt := delta * _time_k
	_cd = maxf(_cd - dt, 0.0)
	var active := player_active()
	var dist := player_dist()
	match _state:
		F.CIRCLE:
			_ang += dt * 0.6
			var want := home + Vector3(cos(_ang) * _radius, _alt, sin(_ang) * _radius)
			_fly_to(want, 3.0, dt)
			face(Vector3(-sin(_ang), 0, cos(_ang)), dt * 4.0)
			if active and dist < aggro_range:
				_state = F.STALK
				set_state_time()
		F.STALK:
			var above := _player.global_position + Vector3(cos(_t * 0.8) * 4.0, 4.2, sin(_t * 0.8) * 4.0)
			_fly_to(above, 4.5, dt)
			face(flat_dir(_player.global_position), dt * 6.0)
			if not active or dist > aggro_range + 6.0 or global_position.distance_to(home) > 26.0:
				_state = F.CIRCLE
			elif _cd <= 0.0 and _state_t > 1.5:
				_state = F.DIVE
				set_state_time()
				_vented = false
				_dive_to = _player.global_position + Vector3(0, 1.4, 0)
				Audio.play_at("hiss", global_position, 0.0, 1.6)
				windup(0.8)
				fx_ring(_player.global_position, 2.0, 0.9)
		F.DIVE:
			_fly_to(_dive_to, 9.0, dt)
			face(flat_dir(_dive_to), dt * 8.0)
			if not _vented and (global_position.distance_to(_dive_to) < 1.2 or _state_t > 1.4):
				_vent()
			if _vented and _state_t > 0.4:
				_state = F.CLIMB
				set_state_time()
		F.CLIMB:
			_fly_to(global_position + Vector3(0, 6.0, 0) + facing() * -3.0, 5.0, dt)
			if _state_t > 1.0:
				_state = F.STALK
				set_state_time()
				_cd = randf_range(3.0, 4.5)


func _fly_to(p: Vector3, spd: float, dt: float) -> void:
	var d := p - global_position
	var floor_y := surface_at(global_position) + 1.2
	var step := d.limit_length(spd * dt)
	global_position += step
	global_position.y = maxf(global_position.y, floor_y)


func _vent() -> void:
	_vented = true
	var pool := Pool.new()
	pool.kind = "cloud"
	pool.radius = 2.3
	pool.life = 3.5
	get_parent().add_child(pool)
	pool.global_position = global_position + Vector3(0, -0.4, 0)
	Audio.play_at("geyser", global_position, -2.0, 1.4)
	var tw := create_tween()
	tw.tween_property(_sac, "scale", Vector3.ONE * 0.7, 0.15)
	tw.tween_property(_sac, "scale", Vector3.ONE, 1.2)


## A burst sac spills its gas.
func defeat() -> void:
	if _defeated:
		return
	var pool := Pool.new()
	pool.kind = "cloud"
	pool.radius = 2.6
	pool.life = 3.0
	get_parent().add_child(pool)
	pool.global_position = global_position
	if _buzz != null:
		_buzz.queue_free()
	super.defeat()


func _on_note(n: int, _pos: Vector3) -> void:
	FX.burst(get_parent(), get_target_point(), GameState.NOTE_COLORS[n], 8, 2.0)


func _on_calm() -> void:
	_sac_mat.emission = Color(0.9, 1.0, 0.7)
	_sac_mat.albedo_color = Color(0.8, 0.95, 0.7, 0.5)
	if _buzz != null:
		_buzz.volume_db = -26.0


func _calm_move(delta: float) -> void:
	_ang += delta * 0.4
	_fly_to(home + Vector3(cos(_ang) * 3.0, 3.0 + sin(_t) * 0.4, sin(_ang) * 3.0), 2.0, delta)
	face(Vector3(-sin(_ang), 0, cos(_ang)), delta * 3.0)


func _ally_move(delta: float) -> void:
	var tgt = _charm.get("ally_target")
	if tgt != null and is_instance_valid(tgt):
		_fly_to((tgt as Node3D).global_position + Vector3(3, 3, 0), 4.0, delta)
	elif _player != null:
		_fly_to(_player.global_position + Vector3(2, 3, 2), 4.0, delta)


func _animate(delta: float) -> void:
	var beat := _t * 38.0 * _time_k
	for k in _wings.size():
		var w := _wings[k]
		var side := 1.0 if w.position.x > 0.0 else -1.0
		w.rotation.z = side * sin(beat + k) * 0.6
	_sac.scale = _sac.scale.lerp(Vector3.ONE * (1.0 + sin(_t * 3.0) * 0.06), delta * 4.0)
	_sac_mat.emission_energy_multiplier = 1.2 + sin(_t * 3.0) * 0.4
	_visual.position.y = sin(_t * 2.6) * 0.12
	if _buzz != null:
		_buzz.pitch_scale = lerpf(0.45, 1.0, _time_k)
