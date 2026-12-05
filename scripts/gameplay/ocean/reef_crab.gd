extends "res://scripts/gameplay/forest_creature.gd"
## A Reef Crab: a crab the size of a cart, its shell crusted with coral and
## lit with sour violet light. It scuttles sideways along the sea floor,
## raises its claws when it spots the traveler, then rushes in to pinch.
## Play its four-note combo to break it apart.

enum S { WANDER, THREAT, RUSH, RECOVER }

var _s := S.WANDER
var _legs: Array[Node3D] = []
var _claws: Array[Node3D] = []
var _shell_mat: StandardMaterial3D
var _eye_mat: StandardMaterial3D
var _cd := 2.0
var _rush_dir := Vector3.ZERO
var _hit := false
var _gait := 0.0


func _init() -> void:
	combo_notes = 4
	hp = 3
	body_radius = 0.8
	target_height = 0.7
	walk_speed = 1.6
	aggro_range = 13.0


func _build() -> void:
	var hue := randf()
	var shell_col := Color(0.55, 0.32, 0.45).lerp(Color(0.32, 0.42, 0.58), hue)
	_shell_mat = CK.mat("chitin", shell_col, Color(0.7, 0.45, 1.0), 0.0)
	_flash_mats.append(_shell_mat)
	var leg_mat := CK.mat("chitin", shell_col.darkened(0.25))
	_eye_mat = ML.emissive(Color(0.75, 0.5, 1.0), 2.8)
	var body := ML.mesh_instance(CK.ellipsoid(0.95, 0.42, 0.75, 12, 20), _shell_mat)
	body.position = Vector3(0, 0.75, 0)
	_visual.add_child(body)
	# coral and barnacles on the shell
	var coral := CK.mat("cap", Color(0.95, 0.6, 0.75), Color(0.4, 0.9, 1.0), 0.5)
	for k in 5:
		var c := ML.mesh_instance(ML.cylinder(0.02, 0.07, 0.45, 5), coral)
		c.position = Vector3(randf_range(-0.5, 0.5), 1.12, randf_range(-0.35, 0.35))
		c.rotation = Vector3(randf_range(-0.4, 0.4), 0, randf_range(-0.4, 0.4))
		_visual.add_child(c)
	for side in [-1.0, 1.0]:
		var eye := ML.mesh_instance(ML.sphere(0.08, 8, 6), _eye_mat)
		eye.position = Vector3(side * 0.25, 1.22, -0.55)
		_visual.add_child(eye)
		var stalk := ML.mesh_instance(ML.cylinder(0.03, 0.04, 0.3, 5), leg_mat)
		stalk.position = Vector3(side * 0.25, 1.05, -0.55)
		_visual.add_child(stalk)
		# legs: three each side
		for j in 3:
			var piv := Node3D.new()
			piv.position = Vector3(side * 0.75, 0.75, -0.3 + j * 0.35)
			_visual.add_child(piv)
			var upper := ML.mesh_instance(ML.cylinder(0.06, 0.08, 0.8, 6), leg_mat)
			upper.rotation.z = side * -1.0
			upper.position = Vector3(side * 0.33, 0.12, 0)
			piv.add_child(upper)
			var lower := ML.mesh_instance(ML.cylinder(0.02, 0.06, 0.85, 6), leg_mat)
			lower.rotation.z = side * 0.35
			lower.position = Vector3(side * 0.72, -0.3, 0)
			piv.add_child(lower)
			piv.set_meta("side", side)
			_legs.append(piv)
		# claws
		var cp := Node3D.new()
		cp.position = Vector3(side * 0.6, 0.85, -0.7)
		_visual.add_child(cp)
		var arm := ML.mesh_instance(ML.cylinder(0.08, 0.1, 0.6, 6), leg_mat)
		arm.rotation.x = -1.1
		arm.position = Vector3(0, 0.0, -0.25)
		cp.add_child(arm)
		var claw := ML.mesh_instance(CK.ellipsoid(0.24, 0.18, 0.36), _shell_mat)
		claw.position = Vector3(0, 0.15, -0.62)
		cp.add_child(claw)
		var pincer := ML.mesh_instance(CK.ellipsoid(0.08, 0.06, 0.28), leg_mat)
		pincer.position = Vector3(side * 0.06, 0.05, -0.9)
		cp.add_child(pincer)
		_claws.append(cp)


func _think(delta: float) -> void:
	_cd -= delta
	match _s:
		S.WANDER:
			_wander(delta, 6.0, walk_speed)
			if _move_dir.length() > 0.1:
				face(_move_dir.rotated(Vector3.UP, PI * 0.5), delta * 3.0)
			if player_active() and player_dist() < aggro_range:
				_go(S.THREAT)
				Audio.play_at("hiss", global_position, -2.0, 1.4)
		S.THREAT:
			if _player == null or not player_active() or player_dist() > aggro_range + 5.0 or global_position.distance_to(home) > 20.0:
				_go(S.WANDER)
				return
			var to := flat_dir(_player.global_position)
			face(to, delta * 6.0)
			# sidle around the traveler
			_move_dir = to.rotated(Vector3.UP, PI * 0.5 * (1.0 if sin(_t * 0.5) > 0.0 else -1.0))
			_speed = 1.2 if player_dist() < 6.0 else 2.4
			if player_dist() > 6.0:
				_move_dir = (_move_dir + to).normalized()
			if _cd <= 0.0 and player_dist() < 8.0:
				_rush_dir = to
				_hit = false
				_go(S.RUSH)
				windup(0.3)
				fx_lane(global_position, to, 7.5, 1.6, 0.35, Color(1.0, 0.45, 0.35))
		S.RUSH:
			_move_dir = _rush_dir
			_speed = 7.5 if _state_t > 0.25 else 0.0
			face(_rush_dir, delta * 10.0)
			if not _hit and _player != null and player_dist() < 1.6:
				_hit = true
				_player.call("take_hit", global_position)
				fx_swipe(global_position + Vector3(0, 0.5, 0), _rush_dir, Color(1.0, 0.6, 0.45), 1.2)
			if _state_t > 1.0:
				_cd = randf_range(2.5, 4.0)
				_go(S.RECOVER)
		S.RECOVER:
			if _state_t > 1.2:
				_go(S.THREAT)


func _go(s: S) -> void:
	_s = s
	set_state_time()


func _on_struck(_pos: Vector3) -> void:
	if _s == S.RUSH:
		_go(S.RECOVER)


func _animate(delta: float) -> void:
	var hs := Vector2(velocity.x, velocity.z).length()
	_gait += delta * (3.0 + hs * 5.0)
	var stride := clampf(hs / 2.5, 0.0, 1.0)
	for k in _legs.size():
		var piv := _legs[k]
		var ph := _gait + k * 1.3
		piv.rotation.x = sin(ph) * 0.4 * stride
		piv.rotation.z = float(piv.get_meta("side")) * (absf(cos(ph)) * 0.25 * stride)
	var raise := 0.0
	if _s == S.THREAT or _s == S.RUSH:
		raise = 0.6 + 0.15 * sin(_t * 6.0)
	for k in _claws.size():
		_claws[k].rotation.x = lerpf(_claws[k].rotation.x, raise + (0.4 if _s == S.RUSH and _state_t > 0.25 else 0.0), clampf(delta * 8.0, 0.0, 1.0))
	_eye_mat.emission_energy_multiplier = 2.8 + _flash * 3.0
