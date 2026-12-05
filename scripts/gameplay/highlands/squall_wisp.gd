extends CharacterBody3D
## A Squall Wisp: a sulking little storm cloud that hovers by island edges
## and blows gusts to push travelers into the sky. Play its four-note combo,
## in order, to blow it apart; each right note snuffs out a gust it is
## gathering.

signal calmed
signal defeated

const ML := preload("res://scripts/world/mesh_lib.gd")
const FX := preload("res://scripts/gameplay/fx.gd")
const Charm := preload("res://scripts/gameplay/charm.gd")
const CK := preload("res://scripts/gameplay/creature_kit.gd")
const Combo := preload("res://scripts/gameplay/combo.gd")
const FL := preload("res://scripts/world/flora.gd")
const EFX := preload("res://scripts/gameplay/enemy_fx.gd")

enum State { IDLE, CHARGE, BLOW, STUN, CALM, ALLY }

const RANGE := 14.0

var home := Vector3.ZERO
var push_strength := 8.5
var hp := 3
var _defeated := false
var _charm: Node3D = null
var state := State.IDLE
var _t := 0.0
var _state_t := 0.0
var _cd := 3.0
var _note := 4
var _note_t := 0.0
var _charge_time := 1.2
var _player: Node3D
var _visual: Node3D
var _cloud_mat: ShaderMaterial
var _core_mat: StandardMaterial3D
var _eyes: Array[MeshInstance3D] = []
var _mouth: MeshInstance3D
var _label: Label3D
var _flicker: OmniLight3D
var _suck: GPUParticles3D



func _ready() -> void:
	add_to_group("squall")
	add_to_group("enemy")
	add_to_group("harp_target")
	add_to_group("note_target")
	Combo.attach(self, 4, 1, 1.5)
	set_meta("combo_range", 20.0)
	set_meta("harp_range", 13.0)
	collision_layer = 4
	collision_mask = 0
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = 1.3
	cs.shape = sh
	add_child(cs)
	if home == Vector3.ZERO:
		home = global_position
	_cd = randf_range(4.5, 6.5)
	_pick_note()
	_build_visual()


func _build_visual() -> void:
	_visual = Node3D.new()
	add_child(_visual)
	_cloud_mat = ML.shader_mat("res://shaders/cloud.gdshader", {"lit_color": Color(0.62, 0.6, 0.72), "shade_color": Color(0.25, 0.22, 0.34), "opacity": 0.95, "near_fade": 0.0})
	var blobs: Array[Mesh] = [ML.lumpy_blob(1.0, randi() % 1000, 0.22, 18, 28, 0.8), ML.lumpy_blob(1.0, randi() % 1000, 0.26, 16, 24, 0.85)]
	for k in 9:
		var puff := ML.mesh_instance(blobs[k % 2], _cloud_mat, false)
		var s := 1.2 if k == 0 else randf_range(0.45, 0.85)
		puff.scale = Vector3(s * 1.2, s * 0.85, s)
		if k > 0:
			var ang := float(k) / 8.0 * TAU + randf_range(-0.2, 0.2)
			var rr := randf_range(0.8, 1.05)
			puff.position = Vector3(cos(ang) * rr, randf_range(-0.25, 0.45), sin(ang) * rr * 0.75)
		_visual.add_child(puff)
	# ragged wisps trailing beneath the storm
	var wisp_mat := ML.emissive(Color(0.55, 0.6, 0.85), 0.4)
	wisp_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wisp_mat.albedo_color = Color(0.5, 0.52, 0.66, 0.55)
	var wb := FL.Buf.new()
	for k in 6:
		var ang := float(k) / 6.0 * TAU
		var base := Vector3(cos(ang) * 0.7, -0.55, sin(ang) * 0.5)
		CK.thorn_into(wb, base, Vector3(cos(ang) * 0.3, -1.0, sin(ang) * 0.3), randf_range(0.6, 1.0), 0.12, Vector3(sin(ang) * 0.2, 0.1, cos(ang) * 0.2), 6)
	_visual.add_child(ML.mesh_instance(wb.to_mesh(), wisp_mat, false))
	_core_mat = ML.emissive(Color(0.6, 0.75, 1.0), 1.0, true)
	var core := ML.mesh_instance(ML.sphere(0.55, 12, 8), _core_mat, false)
	core.transparency = 0.55
	_visual.add_child(core)
	# glowing eyes and a mouth on the front (-Z)
	for side: float in [-1.0, 1.0]:
		var eye := ML.mesh_instance(CK.ellipsoid(0.13, 0.13, 0.13, 10, 16), ML.emissive(Color(0.75, 0.95, 1.0), 5.0, true), false)
		eye.scale = Vector3(1.4, 0.55, 0.6)
		eye.position = Vector3(side * 0.38, 0.22, -1.15)
		eye.rotation.z = side * -0.35
		_visual.add_child(eye)
		_eyes.append(eye)
	_mouth = ML.mesh_instance(CK.ellipsoid(0.24, 0.24, 0.24, 10, 20), ML.std(Color(0.06, 0.05, 0.1), 0.9), false)
	_mouth.scale = Vector3(1.2, 0.3, 0.4)
	_mouth.position = Vector3(0, -0.22, -1.12)
	_visual.add_child(_mouth)
	_label = FX.label("", Color.WHITE, 110, 0.007)
	_label.position = Vector3(0, 2.1, 0)
	add_child(_label)
	_refresh_label()
	_flicker = OmniLight3D.new()
	_flicker.light_color = Color(0.7, 0.8, 1.0)
	_flicker.light_energy = 0.0
	_flicker.omni_range = 7.0
	add_child(_flicker)
	_suck = FX.sparkles(Color(0.8, 0.9, 1.0), 2.4, 30)
	(_suck.process_material as ParticleProcessMaterial).gravity = Vector3.ZERO
	(_suck.process_material as ParticleProcessMaterial).radial_accel_min = -6.0
	(_suck.process_material as ParticleProcessMaterial).radial_accel_max = -4.0
	_suck.emitting = false
	add_child(_suck)


func _pick_note() -> void:
	var owned: Array[int] = []
	for n in GameState.scale():
		if GameState.has_note(n) and n != _note and n != Charm.CHARM_NOTE and n != Charm.attack_note():
			owned.append(n)
	if owned.is_empty():
		return
	_note = owned[randi() % owned.size()]
	_note_t = randf_range(2.8, 3.6)
	if _label != null:
		_refresh_label()


## It no longer shows a single note: its combo is drawn by the HUD.
func _refresh_label() -> void:
	_label.visible = false


func get_harp_point() -> Vector3:
	return global_position


func get_target_point() -> Vector3:
	return global_position


func is_calm() -> bool:
	return state == State.CALM or _defeated


func is_defeated() -> bool:
	return _defeated


func is_hostile() -> bool:
	return state != State.CALM and state != State.ALLY and not _defeated and not GameState.restored


## Each note of its combo: a right one shrinks it and snuffs a gathering gust.
func on_combo_note(correct: bool) -> void:
	if not correct:
		_visual.scale = Vector3.ONE * 1.12
		return
	_visual.scale = Vector3.ONE * 0.82
	Audio.play_at("puff", global_position, -8.0, 1.5)
	if state == State.CHARGE:
		_set_state(State.STUN)


func on_combo_complete(_round: int, _of: int) -> void:
	_defeat(true)


func _defeat(fanfare: bool) -> void:
	if _defeated:
		return
	var c := Combo.of(self)
	if c != null:
		c.call("retire")
	_defeated = true
	remove_from_group("harp_target")
	remove_from_group("note_target")
	remove_from_group("enemy")
	remove_from_group("squall")
	collision_layer = 0
	_label.visible = false
	_flicker.light_energy = 0.0
	_suck.emitting = false
	set_physics_process(false)
	if fanfare:
		Charm.defeat_fx(self, global_position, _visual)
	else:
		FX.sparkle_burst(get_parent(), global_position, Color(1.0, 0.95, 0.8), 14, 2.0, 0.14)
		var tw := create_tween()
		tw.tween_property(_visual, "scale", Vector3.ONE * 0.01, 0.6).set_trans(Tween.TRANS_SINE)
		tw.tween_callback(func() -> void: visible = false)
	defeated.emit()
	calmed.emit()


func ally_hit(_from: Vector3) -> void:
	pass


func _physics_process(delta: float) -> void:
	_t += delta
	_state_t += delta
	if _player == null:
		_player = get_tree().get_first_node_in_group("player") as Node3D
	var player_active: bool = _player != null and GameState.in_game and _player.get("control_enabled") == true
	var to_player := Vector3.ZERO
	var dist := 999.0
	if _player != null:
		to_player = _player.global_position + Vector3(0, 1.0, 0) - global_position
		dist = to_player.length()

	if state == State.ALLY:
		# charmed: drift toward whatever it is fighting (or stay by you)
		var centre: Vector3 = home
		var tgt = _charm.get("ally_target") if _charm != null else null
		if tgt != null and is_instance_valid(tgt):
			centre = (tgt as Node3D).global_position
			var away := (global_position - centre)
			away.y = 0.0
			centre += away.normalized() * 7.0 + Vector3(0, 2.0, 0)
		elif _player != null:
			centre = _player.global_position + Vector3(2.5, 3.0, 2.5)
		global_position = global_position.lerp(centre, clampf(delta * 0.9, 0.0, 1.0))
		_visual.scale = _visual.scale.lerp(Vector3.ONE * 0.85, clampf(delta * 4.0, 0.0, 1.0))
	elif state != State.CALM:
		global_position = global_position.lerp(home + Vector3(sin(_t * 0.6) * 0.8, sin(_t * 1.3) * 0.4, cos(_t * 0.5) * 0.8), clampf(delta * 2.0, 0.0, 1.0))
		if dist < 25.0:
			var yaw := atan2(-to_player.x, -to_player.z)
			_visual.rotation.y = lerp_angle(_visual.rotation.y, yaw, clampf(delta * 4.0, 0.0, 1.0))
		_note_t -= delta
		if _note_t <= 0.0 and state == State.IDLE:
			_pick_note()
		_label.position.y = 2.1 + sin(_t * 2.5) * 0.08
		# random lightning flickers
		if randf() < delta * 0.6:
			_flicker.light_energy = 3.0
		_flicker.light_energy = maxf(_flicker.light_energy - delta * 12.0, 0.0)

	match state:
		State.IDLE:
			_visual.scale = _visual.scale.lerp(Vector3.ONE, clampf(delta * 4.0, 0.0, 1.0))
			_cd -= delta
			if _cd <= 0.0 and player_active and dist < RANGE and not GameState.restored:
				_charge_time = 1.2
				_set_state(State.CHARGE)
				# the gust's path, drawn on the ground while it gathers its breath
				var gust_dir := Vector3(to_player.x, 0, to_player.z)
				var lane_from := Vector3(global_position.x, _player.global_position.y, global_position.z)
				EFX.charge_lane(get_parent(), lane_from, gust_dir, RANGE, 3.0, _charge_time, Color(0.55, 0.85, 1.0))
		State.CHARGE:
			var k := clampf(_state_t / _charge_time, 0.0, 1.0)
			_visual.scale = Vector3.ONE * (1.0 + 0.4 * k)
			_mouth.scale = Vector3(1.2, 0.3 + k * 0.9, 0.4)
			_suck.emitting = true
			if _state_t >= _charge_time:
				_blow(to_player, dist)
		State.BLOW:
			_visual.scale = _visual.scale.lerp(Vector3.ONE * 0.85, clampf(delta * 6.0, 0.0, 1.0))
			if _state_t > 0.7:
				_mouth.scale = Vector3(1.2, 0.3, 0.4)
				_cd = randf_range(4.5, 6.5)
				_set_state(State.IDLE)
		State.STUN:
			_visual.rotation.z = sin(_t * 14.0) * 0.25
			for e in _eyes:
				e.scale = Vector3(1.4, 0.15, 0.6)
			if _state_t > 2.0:
				_visual.rotation.z = 0.0
				for e in _eyes:
					e.scale = Vector3(1.4, 0.55, 0.6)
				_cd = 1.5
				_set_state(State.IDLE)
		State.CALM:
			global_position += Vector3(0.4, 0.6, 0.2) * delta
			_visual.rotation.y += delta * 0.5


func _set_state(s: State) -> void:
	state = s
	_state_t = 0.0
	if s != State.CHARGE:
		_suck.emitting = false


func _blow(to_player: Vector3, dist: float) -> void:
	_set_state(State.BLOW)
	Audio.play_at("gust", global_position, 3.0, randf_range(0.9, 1.1))
	var fwd := Vector3(-sin(_visual.rotation.y), 0, -cos(_visual.rotation.y))
	_gust_visual(fwd)
	if _player == null or dist > RANGE + 2.0:
		return
	var flat := Vector3(to_player.x, 0, to_player.z).normalized()
	if flat.dot(fwd) < 0.7:
		return
	_player.call("apply_push", flat * push_strength + Vector3(0, 2.5, 0))


func _gust_visual(fwd: Vector3) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.6
	p.amount = 60
	p.lifetime = 0.9
	var quad := QuadMesh.new()
	quad.size = Vector2(0.12, 0.7)
	quad.material = FX.glow_quad_material(Color(0.85, 0.92, 1.0), 1.4)
	p.mesh = quad
	p.direction = fwd
	p.spread = 18.0
	p.initial_velocity_min = 14.0
	p.initial_velocity_max = 22.0
	p.gravity = Vector3.ZERO
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.8
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0.8))
	g.set_color(1, Color(1, 1, 1, 0))
	p.color_ramp = g
	get_parent().add_child(p)
	p.global_position = global_position + fwd * 1.2
	p.emitting = true
	get_tree().create_timer(1.5).timeout.connect(p.queue_free)


## A harp sweep still scatters the gust it is gathering; notes on their own
## do nothing (only its combo counts).
func on_harp(_n: int, _origin: Vector3, sweep: bool) -> void:
	if not is_hostile():
		return
	if sweep:
		Audio.play_at("puff", global_position, -6.0, 1.4)
		_set_state(State.STUN)


func on_note_hit(n: int, pos: Vector3) -> void:
	if _defeated:
		return
	FX.sparkle_burst(get_parent(), pos, GameState.NOTE_COLORS[n], 4, 1.4, 0.1)


func _calm() -> void:
	_charm = null
	_set_state(State.CALM)
	remove_from_group("harp_target")
	collision_layer = 0
	_label.visible = false
	_flicker.light_energy = 0.0
	Audio.play_at("puff", global_position, 3.0)
	FX.burst(get_parent(), global_position, Color(1.0, 1.0, 1.0), 50, 5.0, 0.35)
	_cloud_mat.set_shader_parameter("lit_color", Color(1.0, 0.99, 0.96))
	_cloud_mat.set_shader_parameter("shade_color", Color(0.8, 0.85, 0.95))
	_core_mat.albedo_color = Color(1.0, 0.95, 0.8)
	_core_mat.emission = Color(1.0, 0.9, 0.6)
	_mouth.visible = false
	for e in _eyes:
		e.scale = Vector3(1.4, 0.18, 0.6)   # contented, closed eyes
	var tw := create_tween()
	tw.tween_property(_visual, "scale", Vector3.ONE * 0.55, 0.8).set_trans(Tween.TRANS_BACK)
	tw.tween_interval(6.0)
	tw.tween_property(_visual, "scale", Vector3.ONE * 0.01, 2.0)
	tw.tween_callback(func() -> void: visible = false)
	calmed.emit()


func calm_instantly() -> void:
	_defeat(false)
