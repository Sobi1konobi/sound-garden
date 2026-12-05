extends "res://scripts/gameplay/forest_creature.gd"
## An Echo Jelly: a great glowing jellyfish soured by the broken Harmonic.
## It pulses lazily through the water; when the traveler comes near it
## drifts after them, and now and then it gathers itself and lunges, trailing
## stinging tentacles. Play its four-note combo to break it apart.

enum S { DRIFT, FOLLOW, GATHER, LUNGE, REST }

var _s := S.DRIFT
var _alt := 4.0
var _bell: MeshInstance3D
var _inner: MeshInstance3D
var _tentacles: Array[MeshInstance3D] = []
var _bell_mat: StandardMaterial3D
var _glow_mat: StandardMaterial3D
var _light: OmniLight3D
var _cd := 3.0
var _lunge_from := Vector3.ZERO
var _lunge_dir := Vector3.ZERO
var _sting_cd := 0.0
var _tint := Color(0.75, 0.55, 1.0)


func _init() -> void:
	combo_notes = 4
	flying = true
	hp = 2
	body_radius = 0.9
	target_height = 0.0
	aggro_range = 16.0


func _build() -> void:
	_alt = randf_range(2.5, 5.0)
	var tints := [Color(0.75, 0.55, 1.0), Color(0.4, 0.92, 1.0), Color(0.95, 0.7, 1.0)]
	_tint = tints[randi() % tints.size()]
	_bell_mat = StandardMaterial3D.new()
	_bell_mat.albedo_color = Color(_tint.r, _tint.g, _tint.b, 0.45)
	_bell_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_bell_mat.roughness = 0.15
	_bell_mat.rim_enabled = true
	_bell_mat.rim = 1.0
	_bell_mat.rim_tint = 0.2
	_bell_mat.emission_enabled = true
	_bell_mat.emission = _tint
	_bell_mat.emission_energy_multiplier = 0.7
	_bell_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_bell = ML.mesh_instance(CK.ellipsoid(1.1, 0.75, 1.1, 12, 20), _bell_mat, false)
	_bell.position = Vector3(0, 0.2, 0)
	_visual.add_child(_bell)
	_glow_mat = ML.emissive(_tint.lightened(0.4), 2.6)
	_inner = ML.mesh_instance(CK.ellipsoid(0.45, 0.32, 0.45, 8, 12), _glow_mat, false)
	_inner.position = Vector3(0, 0.25, 0)
	_visual.add_child(_inner)
	# a frilled rim and trailing tentacles
	var frill := ML.mesh_instance(ML.torus(0.95, 1.12), _bell_mat, false)
	frill.position = Vector3(0, -0.2, 0)
	frill.scale = Vector3(1, 0.6, 1)
	_visual.add_child(frill)
	var tmat := ML.emissive(_tint, 1.2)
	tmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tmat.albedo_color.a = 0.7
	for k in 9:
		var a := k * TAU / 9.0
		var pts: Array[Vector3] = []
		var r0 := 0.75 if k % 2 == 0 else 0.35
		for j in 7:
			var t := float(j) / 6.0
			pts.append(Vector3(cos(a) * r0 * (1.0 - t * 0.3), -0.2 - t * (2.6 if k % 2 == 0 else 1.6), sin(a) * r0 * (1.0 - t * 0.3)))
		var radii: Array[float] = CK.taper(7, 0.06, 0.015)
		var ten := ML.mesh_instance(CK.tube(pts, radii, 5), tmat, false)
		_visual.add_child(ten)
		_tentacles.append(ten)
	_light = OmniLight3D.new()
	_light.light_color = _tint
	_light.light_energy = 0.9
	_light.omni_range = 6.0
	_visual.add_child(_light)


func get_target_point() -> Vector3:
	return global_position + Vector3(0, 0.3, 0)


func _think(delta: float) -> void:
	_cd -= delta
	_sting_cd = maxf(_sting_cd - delta, 0.0)
	var want := home + Vector3(sin(_t * 0.21) * 5.0, _alt + sin(_t * 0.6) * 0.8, cos(_t * 0.17) * 5.0)
	match _s:
		S.DRIFT:
			if player_active() and player_dist() < aggro_range:
				_go(S.FOLLOW)
		S.FOLLOW:
			if _player == null or not player_active() or player_dist() > aggro_range + 8.0 or global_position.distance_to(home) > 26.0:
				_go(S.DRIFT)
			else:
				var away := global_position - _player.global_position
				away.y = 0.0
				want = _player.global_position + away.normalized() * 4.5 + Vector3(0, 2.2 + sin(_t) * 0.5, 0)
				if _cd <= 0.0 and player_dist() < 9.0:
					_go(S.GATHER)
					windup(0.8)
					fx_ring(_player.global_position, 1.6, 1.1, Color(0.9, 0.5, 1.0))
		S.GATHER:
			# it shrinks into itself, glowing hotter, before it lunges
			_inner.scale = Vector3.ONE * (1.0 + _state_t * 0.6)
			if _state_t > 0.8:
				_lunge_from = global_position
				var tgt := _player.global_position + Vector3(0, 1.0, 0) if _player != null else global_position
				_lunge_dir = (tgt - global_position).normalized()
				Audio.play_at("bubbles", global_position, -2.0, 0.7)
				_go(S.LUNGE)
			return
		S.LUNGE:
			global_position += _lunge_dir * 9.0 * delta * (1.0 - clampf(_state_t / 0.9, 0.0, 1.0))
			if _state_t > 0.9:
				_cd = randf_range(3.5, 5.5)
				_go(S.REST)
		S.REST:
			if _state_t > 1.6:
				_go(S.FOLLOW)
	# a sting on touch (the tentacles hang below the bell)
	if _player != null and player_active() and _sting_cd <= 0.0:
		var pp := _player.global_position + Vector3(0, 1.0, 0)
		var below := global_position + Vector3(0, -1.0, 0)
		if pp.distance_to(below) < 1.6:
			_sting_cd = 2.6
			_player.call("take_hit", global_position, true)
			FX.burst(get_parent(), pp, _tint, 20, 3.0, 0.16)
	if _s != S.LUNGE:
		global_position = global_position.lerp(want, clampf(delta * 0.9, 0.0, 1.0))


func _go(s: S) -> void:
	_s = s
	set_state_time()
	if s != S.GATHER:
		_inner.scale = Vector3.ONE


func on_combo_note(correct: bool) -> void:
	super.on_combo_note(correct)
	if correct and _s == S.GATHER:
		_go(S.REST)


func _animate(delta: float) -> void:
	# the bell pulses: squeeze (thrust) and relax
	var pulse := sin(_t * 2.4)
	var sq := 0.5 + 0.5 * pulse
	_bell.scale = Vector3(1.0 - sq * 0.14, 1.0 + sq * 0.12, 1.0 - sq * 0.14)
	_visual.position.y = sin(_t * 2.4 - 0.6) * 0.12
	for k in _tentacles.size():
		var tn := _tentacles[k]
		tn.rotation = Vector3(sin(_t * 1.3 + k) * 0.18, 0, cos(_t * 1.1 + k * 1.7) * 0.18)
	_light.light_energy = 0.7 + 0.4 * sq + _flash * 1.5
	_glow_mat.emission_energy_multiplier = 2.2 + sq * 0.8 + (_state_t * 2.0 if _s == S.GATHER else 0.0) + _flash * 3.0
	_bell_mat.emission_energy_multiplier = 0.7 + _flash * 2.0
	_visual.rotation.y += delta * 0.3
