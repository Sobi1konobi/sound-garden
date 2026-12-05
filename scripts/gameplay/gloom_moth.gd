extends "res://scripts/gameplay/forest_creature.gd"
## A Gloom Moth: a great dusky moth drifting through the Dusk Thicket in a
## haze of shadow. The eye-spots on its wings glow the colour of one note
## (shown above it, and it changes now and then). It flits aside from any
## other note. Now and again it swoops to dust you with gloom. Two notes of
## the right colour calm it into a pale, glowing luna moth.
## Its other trick: it hangs back, spreads its wings wide and fans out a
## volley of slow gloom orbs that drift after you. A note pops an orb.

enum S { DRIFT, STALK, SWOOP, CLIMB, FAN }
const FoeShot := preload("res://scripts/gameplay/foe_shot.gd")
var _orbs_left := 0
var _orb_t := 0.0
var _swoops := 0
var _tell := -1.0

var _s := S.DRIFT
var _cd := 3.0
var _note := 0
var _note_t := 0.0
var _swoop_from := Vector3.ZERO
var _swoop_to := Vector3.ZERO
var _dodge := Vector3.ZERO
var _alt := 3.0
var _wing_mat: StandardMaterial3D
var _fur_mat: StandardMaterial3D
var _spot_mat: StandardMaterial3D
var _eye_mat: StandardMaterial3D
var _wings: Array[Node3D] = []
var _gloom: GPUParticles3D
var _light: OmniLight3D


func _init() -> void:
	combo_notes = 4
	hp = 2
	flying = true
	dissonance = 2
	target_height = 0.0
	body_radius = 0.6
	aggro_range = 16.0


func _build() -> void:
	_fur_mat = CK.mat("velvet", Color(0.2, 0.15, 0.2))
	_wing_mat = CK.mat("velvet", Color(0.62, 0.56, 0.64))
	_wing_mat.vertex_color_use_as_albedo = true
	_wing_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_flash_mats.append(_fur_mat)
	_flash_mats.append(_wing_mat)
	_spot_mat = CK.glow(Color(1, 1, 1), 3.0)
	_spot_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	# a fuzzy thorax, a segmented abdomen and a round head (front is -Z)
	_visual.add_child(ML.mesh_instance(CK.ellipsoid(0.17, 0.16, 0.22, 12, 20), _fur_mat))
	for k in 5:
		var seg := ML.mesh_instance(CK.ellipsoid(0.14 - k * 0.018, 0.13 - k * 0.016, 0.12, 10, 16), _fur_mat)
		seg.position = Vector3(0, -0.03 - k * 0.015, 0.22 + k * 0.13)
		_visual.add_child(seg)
	var head := ML.mesh_instance(CK.ellipsoid(0.12, 0.11, 0.11, 10, 18), _fur_mat)
	head.position = Vector3(0, 0.03, -0.25)
	_visual.add_child(head)
	# a fluffy ruff around the neck
	var ruff := FL.Buf.new()
	for k in 14:
		var a := float(k) / 14.0 * TAU
		var d := Vector3(cos(a), sin(a), 0)
		CK.blade_into(ruff, Vector3(0, 0.02, -0.16) + d * 0.1, (d + Vector3(0, 0, 0.3)).normalized(), Vector3(0, 0, -1), 0.14, 0.08, Color(0.7, 0.65, 0.7), Color(0.95, 0.9, 0.95), 0.3, 0.0, 0.8)
	_visual.add_child(ML.mesh_instance(ruff.to_mesh(), _wing_mat))
	# big dark compound eyes
	_eye_mat = CK.glow(Color(0.55, 0.3, 0.9), 1.5)
	_eye_mat.roughness = 0.1
	for side: float in [-1.0, 1.0]:
		var e := ML.mesh_instance(CK.ellipsoid(0.065, 0.07, 0.065, 10, 16), _eye_mat, false)
		e.position = Vector3(side * 0.09, 0.05, -0.31)
		_visual.add_child(e)
	# feathery antennae
	var ant := FL.Buf.new()
	for side: float in [-1.0, 1.0]:
		var ap := CK.curve(Vector3(side * 0.04, 0.12, -0.32), Vector3(side * 0.5, 0.8, -0.5), 0.42, Vector3(side * 0.12, -0.1, 0.06), 8)
		CK.tube_into(ant, ap, CK.taper(ap.size(), 0.012, 0.006), 5)
		for i in range(1, ap.size()):
			var t := float(i) / (ap.size() - 1)
			var along := (ap[i] - ap[i - 1]).normalized()
			for sd: float in [-1.0, 1.0]:
				var out := along.cross(Vector3(0, 0, 1)).normalized() * sd
				CK.blade_into(ant, ap[i], (out + along * 0.4).normalized(), Vector3(0, 0, -1), 0.09 * (1.0 - t * 0.6), 0.025, Color(0.6, 0.55, 0.6), Color(0.85, 0.8, 0.85), 0.0, 0.0, 0.5)
	_visual.add_child(ML.mesh_instance(ant.to_mesh(), _wing_mat))
	# four broad wings with eye-spots that glow the colour of its note
	for side: float in [-1.0, 1.0]:
		for fore in [true, false]:
			var pivot := Node3D.new()
			pivot.position = Vector3(side * 0.12, 0.08, -0.05 if fore else 0.12)
			var wb := FL.Buf.new()
			var dir := Vector3(side, 0.0, -0.35 if fore else 0.55).normalized()
			var length := 1.05 if fore else 0.8
			var width := 0.62 if fore else 0.66
			CK.blade_into(wb, Vector3.ZERO, dir, Vector3.UP, length, width, Color(0.3, 0.2, 0.36), Color(0.55, 0.42, 0.6), 0.08, 0.06, 0.85)
			# a pale band and dusky margin near the wing edge
			CK.blade_into(wb, dir * length * 0.5 + Vector3(0, 0.006, 0), dir, Vector3.UP, length * 0.48, width * 0.72, Color(0.75, 0.66, 0.72), Color(0.38, 0.28, 0.42), 0.06, 0.04, 0.9)
			if not fore:
				# a trailing tail on each hindwing
				CK.blade_into(wb, dir * length * 0.75, Vector3(side * 0.35, -0.05, 1.0).normalized(), Vector3.UP, 0.55, 0.12, Color(0.4, 0.33, 0.38), Color(0.6, 0.5, 0.55), 0.05, 0.08, 0.7)
			pivot.add_child(ML.mesh_instance(wb.to_mesh(), _wing_mat))
			var spot := ML.mesh_instance(CK.ellipsoid(0.11 if fore else 0.09, 0.012, 0.09 if fore else 0.08, 6, 14), _spot_mat, false)
			spot.position = dir * length * (0.58 if fore else 0.5) + Vector3(0, 0.02, 0)
			pivot.add_child(spot)
			var ring := ML.mesh_instance(ML.torus(0.1 if fore else 0.085, 0.135 if fore else 0.115), ML.std(Color(0.08, 0.05, 0.08), 0.8), false)
			ring.position = spot.position
			ring.scale = Vector3(1, 0.15, 0.85)
			pivot.add_child(ring)
			_visual.add_child(pivot)
			_wings.append(pivot)
	# a haze of gloom around it
	_gloom = FX.sparkles(Color(0.25, 0.12, 0.35), 1.4, 26)
	_gloom.local_coords = false
	add_child(_gloom)
	_light = OmniLight3D.new()
	_light.light_energy = 0.25
	_light.omni_range = 4.0
	add_child(_light)
	# a big moth: about two metres across the wings
	for c in _visual.get_children():
		(c as Node3D).scale *= 1.35
		(c as Node3D).position *= 1.35
	_pick_note()


func _pick_note() -> void:
	var notes := owned_notes()
	if notes.is_empty():
		# no matching note yet: only C (to strike) or D (to tame) reach it
		_note = -1
		_note_t = 999.0
		_spot_mat.albedo_color = Color(0.7, 0.6, 0.85)
		_spot_mat.emission = Color(0.6, 0.45, 0.9)
		_light.light_color = Color(0.6, 0.45, 0.9)
		_label.visible = false
		return
	if notes.size() > 1:
		notes.erase(_note)
	_note = notes[randi() % notes.size()]
	_note_t = randf_range(5.0, 7.0)
	var col: Color = GameState.NOTE_COLORS[_note]
	_spot_mat.albedo_color = col
	_spot_mat.emission = col
	_light.light_color = col
	show_note_label(_note, 1.0)


func get_target_point() -> Vector3:
	return global_position


func _think(delta: float) -> void:
	_note_t -= delta
	if _note_t <= 0.0:
		_pick_note()
	_cd -= delta
	var flutter := Vector3(sin(_t * 1.7) * 0.6 + sin(_t * 4.3) * 0.2, sin(_t * 2.3) * 0.35 + sin(_t * 6.1) * 0.1, cos(_t * 1.3) * 0.6)
	_dodge = _dodge.lerp(Vector3.ZERO, clampf(delta * 3.0, 0.0, 1.0))
	var want := home + Vector3(0, _alt, 0)
	match _s:
		S.DRIFT:
			want = home + Vector3(sin(_t * 0.3) * 4.0, _alt, cos(_t * 0.23) * 4.0)
			if player_active() and player_dist() < aggro_range:
				_go(S.STALK)
		S.STALK:
			if _player == null or not player_active() or global_position.distance_to(home) > 22.0 or player_dist() > aggro_range + 6.0:
				_go(S.DRIFT)
			else:
				var away := global_position - _player.global_position
				away.y = 0.0
				want = _player.global_position + away.normalized() * 5.5 + Vector3(0, 2.6, 0)
				if _cd <= 0.0 and _tell < 0.0 and _swoops >= 1 and randf() < 0.6:
					# every so often, instead of diving, it fans out gloom orbs
					_swoops = 0
					_go(S.FAN)
					windup(0.8)
					_orbs_left = 4
					_orb_t = 0.8
					Audio.play_at("hiss", global_position, -6.0, 2.1)
				elif _cd <= 0.0 and _tell < 0.0:
					# a beat of warning: it glows and marks the spot it will dive at
					_tell = 0.7
					windup(0.7)
					_swoop_to = _player.global_position + Vector3(0, 1.1, 0)
					fx_ring(_player.global_position, 1.3, 0.7 + 0.5)
					Audio.play_at("hiss", global_position, -8.0, 1.8)
				elif _tell >= 0.0:
					_tell -= delta
					if _tell < 0.0:
						_swoop_from = global_position
						_swoops += 1
						_go(S.SWOOP)
						Audio.play_at("wind", global_position, -6.0, 1.5)
		S.SWOOP:
			var k := clampf(_state_t / 0.9, 0.0, 1.0)
			var p := _swoop_from.lerp(_swoop_to, k) + Vector3(0, -sin(k * PI) * 0.8, 0)
			global_position = p
			face(_swoop_to - _swoop_from, delta * 10.0)
			if _player != null and player_active() and global_position.distance_to(_player.global_position + Vector3(0, 1.0, 0)) < 1.2:
				_player.call("take_hit", global_position, false)
				FX.burst(get_parent(), global_position, Color(0.3, 0.15, 0.4), 30, 3.0, 0.3)
				fx_swipe(global_position, _swoop_to - _swoop_from, Color(0.75, 0.45, 1.0), 1.1)
				_go(S.CLIMB)
			elif k >= 1.0:
				_go(S.CLIMB)
			return
		S.FAN:
			# hovering back, wings spread, loosing orbs one by one
			if _player != null:
				var away := global_position - _player.global_position
				away.y = 0.0
				want = _player.global_position + away.normalized() * 7.5 + Vector3(0, 3.4, 0)
			_orb_t -= delta
			if _orb_t <= 0.0 and _orbs_left > 0:
				_orbs_left -= 1
				_orb_t = 0.32
				var s = FoeShot.new()
				s.look = "orb"
				s.color = Color(0.55, 0.25, 0.85)
				s.radius = 0.2
				s.speed = 3.4
				s.homing = 1.1
				s.life = 5.5
				s.wobble = 0.5
				var side := facing().cross(Vector3.UP) * (1.0 if _orbs_left % 2 == 0 else -1.0)
				s.velocity = (facing() + side * 0.8 + Vector3(0, 0.3, 0)).normalized() * 3.0
				get_parent().add_child(s)
				s.global_position = global_position + side * 0.8
				Audio.play_at("puff", global_position, -8.0, 0.7)
			if _orbs_left <= 0 and _orb_t <= -0.6:
				_cd = randf_range(4.0, 6.0)
				_go(S.STALK)
		S.CLIMB:
			if _state_t > 1.4:
				_cd = randf_range(4.0, 6.0)
				_go(S.STALK)
	var target := want + flutter + _dodge
	global_position = global_position.lerp(target, clampf(delta * 1.6, 0.0, 1.0))
	if _player != null and (_s == S.STALK or _s == S.CLIMB or _s == S.FAN):
		face(_player.global_position - global_position, delta * 3.0)
	else:
		face(target - global_position, delta * 2.0)


func _go(s: S) -> void:
	_s = s
	set_state_time()


func _on_note(n: int, pos: Vector3) -> void:
	if n != _note:
		# it flits aside
		var side := (global_position - pos).cross(Vector3.UP).normalized()
		if randf() < 0.5:
			side = -side
		_dodge = side * 2.6 + Vector3(0, 0.8, 0)
		Audio.play_at("echo_fail", global_position, -5.0, 1.7)
		FX.burst(get_parent(), global_position, Color(0.35, 0.2, 0.45), 12, 2.5)
		if _hint_cd <= 0.0:
			_hint_cd = 3.0
			if _note >= 0:
				GameState.show_message("The Gloom Moth flits aside - only %s (or a C strike) reaches it!\nWatch the glow of its wings." % GameState.NOTE_NAMES[_note], 3.0)
			else:
				GameState.show_message("The Gloom Moth flits aside! Strike it with C, or tame it with D.", 3.0)
		return
	hurt(1)
	if not _calm:
		_pick_note()


func _ally_move(delta: float) -> void:
	var tgt = _charm.get("ally_target")
	var centre: Vector3 = _player.global_position if _player != null else home
	if tgt != null and is_instance_valid(tgt):
		centre = (tgt as Node3D).global_position
	var want := centre + Vector3(cos(_t * 0.9) * 5.0, 3.0 + sin(_t * 1.7) * 0.5, sin(_t * 0.9) * 5.0)
	global_position = global_position.lerp(want, clampf(delta * 1.8, 0.0, 1.0))
	face(want - global_position, delta * 4.0)


func _calm_move(delta: float) -> void:
	_follow_t -= delta
	var centre := home
	if _follow_t > 0.0 and _player != null:
		centre = _player.global_position
	var want := centre + Vector3(cos(_t * 0.6) * 2.5, 2.2 + sin(_t * 1.4) * 0.4, sin(_t * 0.6) * 2.5)
	global_position = global_position.lerp(want, clampf(delta * 1.2, 0.0, 1.0))
	face(want - global_position, delta * 3.0)


func _on_charmed() -> void:
	_spot_mat.emission = Charm.COLOR
	_spot_mat.albedo_color = Charm.COLOR
	_light.light_color = Charm.COLOR
	_gloom.emitting = false


func _on_calm() -> void:
	_gloom.emitting = false
	_light.light_color = Color(0.7, 1.0, 0.8)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_wing_mat, "albedo_color", Color(0.8, 1.0, 0.82), 1.5)
	tw.tween_property(_wing_mat, "emission", Color(0.55, 0.95, 0.7), 1.5)
	tw.tween_property(_wing_mat, "emission_energy_multiplier", 0.12, 1.5)
	tw.tween_property(_fur_mat, "albedo_color", Color(0.9, 0.95, 0.85), 1.5)
	tw.tween_property(_spot_mat, "emission", Color(1.0, 0.85, 0.45), 1.5)
	tw.tween_property(_spot_mat, "albedo_color", Color(1.0, 0.85, 0.45), 1.5)
	tw.tween_property(_eye_mat, "emission", Color(0.3, 0.9, 0.6), 1.5)
	_flash_mats.clear()


func _animate(_delta: float) -> void:
	# slow, heavy wingbeats; faster in a swoop, folded back as it dives
	var rate := 7.0
	var amp := 0.6
	var fold := 0.0
	if _s == S.SWOOP and not _calm and _charm == null:
		rate = 3.0
		amp = 0.15
		fold = 0.5
	elif _s == S.FAN and not _calm and _charm == null:
		# wings held wide and trembling
		rate = 16.0
		amp = 0.12
		fold = -0.2
	var beat := sin(_t * rate)
	for i in _wings.size():
		var side := -1.0 if i < 2 else 1.0
		var lag := 0.25 if i % 2 == 1 else 0.0
		var b := sin(_t * rate - lag)
		_wings[i].rotation.z = side * (b * amp + 0.15)
		_wings[i].rotation.y = side * fold
	_visual.position.y = -beat * 0.06
	_visual.rotation.x = sin(_t * 1.1) * 0.08
