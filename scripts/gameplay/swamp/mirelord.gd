extends Node3D
## The Mirelord: the Forgotten Swamp's drowned heart gone sour. A hill of
## living mud seven metres tall, studded with roots, bones and the wreck of
## a boat, with a smouldering amber heart showing through the cracks in its
## chest. It swallowed the swamp's notes, and once they are all won back it
## rises in the Heart of the Mire to take them again.
##
## It fights with:
##   Mud volley   it gathers mud in a fist and hurls a spread of mud balls
##                where you're going; they leave sticky puddles behind.
##   Jump slam    it crouches, leaps after you (its shadow shows where it
##                will land) and slams down, sending a shockwave rolling out
##                across the ground: be in the air (or up on a pillar) when
##                it passes. Then its fists are stuck in the mud for a moment.
##   Mud waves    (once hurt) it beats the ground and three walls of mud
##                roll out toward you: jump them.
##   Brood        at half its strength it tears three Mudlings from its
##                body and flings them at you, and fights on enraged.
## Single notes sink into its mud. It takes two combos to break (four notes,
## then five): the first tears away half of it and makes it split.

signal defeated_boss
signal hp_changed(frac: float)

const ML := preload("res://scripts/world/mesh_lib.gd")
const FL := preload("res://scripts/world/flora.gd")
const FX := preload("res://scripts/gameplay/fx.gd")
const CK := preload("res://scripts/gameplay/creature_kit.gd")
const SP := preload("res://scripts/world/swamp_props.gd")
const Lob := preload("res://scripts/gameplay/swamp/lob.gd")
const Mudling := preload("res://scripts/gameplay/swamp/mudling.gd")
const Charm := preload("res://scripts/gameplay/charm.gd")
const Combo := preload("res://scripts/gameplay/combo.gd")
const ROUNDS := 2

enum B { DORMANT, RISING, IDLE, WALK, VOLLEY, CROUCH, LEAP, SLAM, STUCK, WAVES, ROAR, DYING, DEAD }

const MAX_HP := 50.0
const BEAM_DPS := 5.5
const NOTE_DMG := 2.5
const ARENA_PAD := 3.0

var arena_c := Vector3.ZERO
var arena_r := 26.0
var max_hp := MAX_HP
var hp := MAX_HP

var _state := B.DORMANT
var _t := 0.0
var _st := 0.0
var _cd := 2.0
var _attack_i := 0
var _enraged := false
var _split := false
var _player: Node3D
var _swamp: Node
var _rig: Node3D
var _body: Node3D
var _head: Node3D
var _arms: Array[Node3D] = []
var _fists: Array[Node3D] = []
var _heart: MeshInstance3D
var _heart_mat: StandardMaterial3D
var _heart_light: OmniLight3D
var _eye_mat: StandardMaterial3D
var _mud_mat: StandardMaterial3D
var _drips: GPUParticles3D
var _shadow: MeshInstance3D
var _shadow_mat: StandardMaterial3D
var _leap_from := Vector3.ZERO
var _leap_to := Vector3.ZERO
var _volley_left := 0
var _volley_t := 0.0
var _throw_arm := 0
var _flash := 0.0
var _beam_fx := 0.0
var _contact_cd := 0.0
var _rings: Array = []         # [mesh, radius, age, hit_done]
var _waves: Array = []         # [node, dir, dist, hit_done]
var _step_t := 0.0
var _scale := 1.0
var _hint_stuck := false
var _combo: Node


func _ready() -> void:
	add_to_group("boss")
	add_to_group("enemy")
	add_to_group("note_target")
	add_to_group("violin_target")
	_player = get_tree().get_first_node_in_group("player") as Node3D
	_swamp = get_tree().get_first_node_in_group("swamp")
	_build()
	_rig.position.y = -9.0
	visible = false
	_combo = Combo.attach(self, 4, ROUNDS, 3.4)
	var ls: Array[int] = [4, 5]
	_combo.set("lengths", ls)
	set_meta("combo_range", 34.0)
	set_meta("combo_keep", 44.0)


func get_target_point() -> Vector3:
	return _heart.global_position


func is_hostile() -> bool:
	return _state != B.DORMANT and _state != B.DYING and _state != B.DEAD


func is_calm() -> bool:
	return _state == B.DEAD


## Combos only once it has risen and roared.
func combo_ready() -> bool:
	return is_hostile() and _state != B.RISING


func is_active() -> bool:
	return _state != B.DORMANT and _state != B.DEAD


# ================================================================ the model

func _build() -> void:
	_rig = Node3D.new()
	add_child(_rig)
	_body = Node3D.new()
	_rig.add_child(_body)
	_mud_mat = CK.mat("cap", Color(0.22, 0.16, 0.1))
	_mud_mat.roughness = 0.18
	_mud_mat.emission_enabled = true
	_mud_mat.emission = Color(1.0, 0.55, 0.2)
	var mud_dark := CK.mat("cap", Color(0.12, 0.09, 0.06))
	mud_dark.roughness = 0.25
	var moss := CK.mat("velvet", Color(0.2, 0.3, 0.1))
	var root_mat := FL.bark_material("mangrove", 6.0, {"sway": 0.0})
	# the great mass of the body, hunched forward
	_body.add_child(_mi(ML.lumpy_blob(2.6, 7001, 0.3, 16, 22, 1.0), _mud_mat, Vector3(0, 3.6, 0.2)))
	_body.add_child(_mi(ML.lumpy_blob(2.1, 7002, 0.32, 14, 20, 0.8), mud_dark, Vector3(0, 2.0, 0.3)))
	_body.add_child(_mi(ML.lumpy_blob(1.9, 7003, 0.3, 14, 20, 0.9), _mud_mat, Vector3(0.4, 5.2, 0.6)))
	_body.add_child(_mi(ML.lumpy_blob(1.4, 7004, 0.35, 12, 18, 1.0), _mud_mat, Vector3(-1.6, 5.0, 0.2)))
	_body.add_child(_mi(ML.lumpy_blob(1.3, 7005, 0.35, 12, 18, 1.0), _mud_mat, Vector3(1.8, 4.9, 0.1)))
	# the amber heart, glowing through a split in the chest
	_heart_mat = CK.glow(Color(1.0, 0.55, 0.18), 3.0)
	_heart = _mi(ML.lumpy_blob(0.62, 7010, 0.25, 10, 14, 1.0), _heart_mat, Vector3(0, 3.8, -2.15))
	_body.add_child(_heart)
	for k in 5:
		var a := float(k) / 5.0 * TAU
		var crack := _mi(CK.ellipsoid(0.12, 0.7, 0.08, 6, 10), CK.glow(Color(1.0, 0.5, 0.15), 2.0), Vector3(cos(a) * 0.7, 3.8 + sin(a) * 0.6, -2.0))
		crack.rotation.z = a
		_body.add_child(crack)
	_heart_light = OmniLight3D.new()
	_heart_light.light_color = Color(1.0, 0.55, 0.2)
	_heart_light.light_energy = 2.0
	_heart_light.omni_range = 10.0
	_heart_light.position = Vector3(0, 3.8, -2.8)
	_body.add_child(_heart_light)
	# the head: a sagging lump with a wide glowing maw and too many eyes
	_head = Node3D.new()
	_head.position = Vector3(0, 6.4, -1.0)
	_body.add_child(_head)
	_head.add_child(_mi(ML.lumpy_blob(1.25, 7020, 0.3, 12, 18, 0.85), _mud_mat, Vector3.ZERO))
	_head.add_child(_mi(CK.ellipsoid(0.85, 0.22, 0.35, 10, 16), CK.glow(Color(0.9, 0.42, 0.12), 2.2), Vector3(0, -0.45, -0.95)))
	_eye_mat = CK.glow(Color(1.0, 0.75, 0.25), 5.0)
	for e in [Vector3(-0.45, 0.25, -1.05), Vector3(0.48, 0.3, -1.02), Vector3(0.05, 0.6, -0.98), Vector3(-0.8, 0.0, -0.8)]:
		_head.add_child(_mi(CK.ellipsoid(0.16, 0.12, 0.08, 8, 10), _eye_mat, e))
	# roots, bones and an old boat's ribs stuck through it, reeds growing on top
	var junk := FL.Buf.new()
	for k in 9:
		var a := randf() * TAU
		var base := Vector3(cos(a) * 2.0, randf_range(2.5, 6.0), sin(a) * 1.8 + 0.4)
		var dir := (Vector3(cos(a), randf_range(0.2, 0.9), sin(a)) + Vector3(0, 0, 0.3)).normalized()
		var pts := CK.curve(base, dir, randf_range(1.5, 3.0), Vector3(0, -0.6, 0), 6)
		CK.tube_into(junk, pts, CK.taper(pts.size(), 0.16, 0.02), 6)
	_body.add_child(ML.mesh_instance(junk.to_mesh(), root_mat))
	for k in 5:
		var rib := FL.Buf.new()
		var pts2: Array[Vector3] = []
		for i in 7:
			var t := float(i) / 6.0
			pts2.append(Vector3(-1.4 + k * 0.55, 4.5 + sin(t * PI) * 1.6, 2.2 + t * 1.2))
		CK.tube_into(rib, pts2, CK.taper(pts2.size(), 0.09, 0.07), 6)
		_body.add_child(ML.mesh_instance(rib.to_mesh(), SP.wood(Vector3.UP, Vector3.RIGHT, 0.0, 1)))
	for k in 3:
		var skull := _mi(CK.ellipsoid(0.4, 0.32, 0.5, 8, 12), SP.bone(), Vector3(randf_range(-1.5, 1.5), randf_range(2.0, 5.0), randf_range(1.6, 2.2)))
		_body.add_child(skull)
	var reeds := FL.reeds(77)
	for k in 6:
		var r := ML.mesh_instance(reeds, FL.material("plant", {"wind_strength": 0.1, "bend_height": 1.4}))
		r.position = Vector3(randf_range(-1.8, 1.8), randf_range(5.6, 6.6), randf_range(-0.2, 1.4))
		r.scale = Vector3.ONE * randf_range(0.8, 1.4)
		_body.add_child(r)
	for k in 8:
		_body.add_child(_mi(CK.ellipsoid(randf_range(0.4, 0.8), 0.1, randf_range(0.4, 0.8), 6, 10), moss, Vector3(randf_range(-2, 2), randf_range(4.8, 6.2), randf_range(-0.6, 1.6))))
	# arms: huge, hanging to the ground, ending in boulder fists
	for side: float in [-1.0, 1.0]:
		var sh := Node3D.new()
		sh.position = Vector3(side * 2.5, 5.2, -0.2)
		_body.add_child(sh)
		var pts3 := CK.curve(Vector3.ZERO, Vector3(side * 0.45, -1, -0.35), 4.3, Vector3(0, 0.2, -0.4), 7)
		sh.add_child(ML.mesh_instance(CK.tube(pts3, CK.taper(pts3.size(), 0.95, 0.65), 12), _mud_mat))
		var fist := Node3D.new()
		fist.position = pts3[pts3.size() - 1]
		sh.add_child(fist)
		fist.add_child(_mi(ML.lumpy_blob(1.05, 7030 + int(side), 0.35, 12, 16, 1.0), mud_dark, Vector3.ZERO))
		var claws := FL.Buf.new()
		for c in 4:
			CK.thorn_into(claws, Vector3((c - 1.5) * 0.4, -0.5, -0.7), Vector3((c - 1.5) * 0.2, -0.6, -1).normalized(), 0.7, 0.12, Vector3(0, -0.2, 0), 4)
		fist.add_child(ML.mesh_instance(claws.to_mesh(), root_mat))
		_arms.append(sh)
		_fists.append(fist)
	# stumpy legs
	for side: float in [-1.0, 1.0]:
		_rig.add_child(_mi(ML.lumpy_blob(1.1, 7040 + int(side), 0.3, 10, 14, 1.2), mud_dark, Vector3(side * 1.5, 0.9, 0.4)))
	# mud drips off it constantly
	_drips = GPUParticles3D.new()
	_drips.amount = 60
	_drips.lifetime = 1.2
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(2.4, 2.0, 1.8)
	pm.gravity = Vector3(0, -12.0, 0)
	pm.scale_min = 0.6
	pm.scale_max = 1.6
	_drips.process_material = pm
	_drips.draw_pass_1 = ML.sphere(0.09, 6, 4)
	_drips.material_override = mud_dark
	_drips.position = Vector3(0, 4.2, 0)
	_drips.visibility_aabb = AABB(Vector3(-8, -8, -8), Vector3(16, 16, 16))
	_rig.add_child(_drips)
	# a body for notes and the beam to strike (creature layer only: the
	# traveler is kept off by the contact hurt instead)
	var hb := StaticBody3D.new()
	hb.collision_layer = 4
	hb.collision_mask = 0
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 2.6
	cap.height = 7.5
	cs.shape = cap
	cs.position = Vector3(0, 3.8, 0)
	hb.add_child(cs)
	_rig.add_child(hb)
	# the landing shadow for the leap
	_shadow_mat = StandardMaterial3D.new()
	_shadow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_shadow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_shadow_mat.albedo_texture = FX.soft_dot()
	_shadow_mat.albedo_color = Color(0.05, 0.02, 0.0, 0.0)
	_shadow = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(9.0, 9.0)
	q.orientation = PlaneMesh.FACE_Y
	_shadow.mesh = q
	_shadow.material_override = _shadow_mat
	_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shadow.top_level = true
	add_child(_shadow)


func _mi(mesh: Mesh, mat: Material, pos: Vector3) -> MeshInstance3D:
	var m := ML.mesh_instance(mesh, mat)
	m.position = pos
	return m


# ================================================================ the fight

## Rises out of the mire. Called by the swamp when the traveler steps in.
func awaken() -> void:
	if _state != B.DORMANT:
		return
	visible = true
	hp = max_hp
	_scale = 1.0
	scale = Vector3.ONE
	_split = false
	_enraged = false
	_state = B.RISING
	_st = 0.0
	Audio.play_at("roar", global_position + Vector3(0, 5, 0), 6.0, 0.8)
	Audio.play_at("geyser", global_position, 4.0, 0.5)
	FX.smoke_puff(get_parent(), global_position, 6.0, Color(0.4, 0.32, 0.2), 30)
	get_tree().call_group("hud", "show_boss", "The Mirelord")
	hp_changed.emit(1.0)


## Back to sleep (the traveler fell and woke outside): full strength again.
func reset() -> void:
	_state = B.DORMANT
	hp = max_hp
	if _combo != null:
		_combo.call("reset_all")
	_rig.position.y = -9.0
	visible = false
	global_position = arena_c
	_clear_effects()
	for m in get_tree().get_nodes_in_group("mudling"):
		m.queue_free()
	get_tree().call_group("hud", "hide_boss")


func _clear_effects() -> void:
	for r in _rings:
		(r[0] as Node).queue_free()
	_rings.clear()
	for w in _waves:
		(w[0] as Node).queue_free()
	_waves.clear()
	_shadow_mat.albedo_color.a = 0.0


func _process(delta: float) -> void:
	if _player == null:
		_player = get_tree().get_first_node_in_group("player") as Node3D
	if _state == B.DORMANT or _state == B.DEAD:
		return
	_t += delta
	_st += delta
	_cd = maxf(_cd - delta, 0.0)
	_flash = maxf(_flash - delta * 3.0, 0.0)
	_beam_fx = maxf(_beam_fx - delta, 0.0)
	_contact_cd = maxf(_contact_cd - delta, 0.0)
	_mud_mat.emission_energy_multiplier = _flash * 1.6
	var low := 1.0 - hp / max_hp
	_heart_mat.emission_energy_multiplier = 3.0 + low * 4.0 + sin(_t * (3.0 + low * 6.0)) * 1.2
	_heart_light.light_energy = 2.0 + low * 2.0
	_update_rings(delta)
	_update_waves(delta)
	match _state:
		B.RISING:
			var k := clampf(_st / 3.0, 0.0, 1.0)
			_rig.position.y = lerpf(-9.0, 0.0, k * k * (3.0 - 2.0 * k))
			_rig.rotation.z = sin(_t * 9.0) * 0.04 * (1.0 - k)
			if _st > 3.4:
				_state = B.ROAR
				_st = 0.0
				Audio.play_at("roar", global_position + Vector3(0, 5, 0), 8.0, 0.75)
				GameState.show_message("The Mirelord rises from the Heart of the Mire!\nPlay the combos that float over it - each one tears away half of its mud.", 5.0)
		B.ROAR:
			_head.rotation.x = -0.35 * sin(clampf(_st / 2.0, 0.0, 1.0) * PI)
			for a in _arms:
				a.rotation.z = (1.0 if a.position.x > 0.0 else -1.0) * 0.5 * sin(clampf(_st / 2.0, 0.0, 1.0) * PI)
			if _st > 2.0:
				_head.rotation.x = 0.0
				for a in _arms:
					a.rotation.z = 0.0
				_state = B.IDLE
				_st = 0.0
				_cd = 0.8
		B.IDLE, B.WALK:
			_think(delta)
		B.VOLLEY:
			_volley(delta)
		B.CROUCH:
			var k2 := clampf(_st / 0.9, 0.0, 1.0)
			_body.scale = Vector3(1.0 + 0.12 * k2, 1.0 - 0.18 * k2, 1.0 + 0.12 * k2)
			_face(_flat_to(_player.global_position), delta * 3.0)
			if _st > 0.9:
				_leap()
		B.LEAP:
			_leap_step()
		B.STUCK:
			_rig.rotation.x = lerpf(_rig.rotation.x, 0.35, delta * 6.0)
			_body.scale = _body.scale.lerp(Vector3.ONE, delta * 3.0)
			if _st > 2.2:
				_state = B.IDLE
				_st = 0.0
				_cd = 0.6 if _enraged else 1.0
		B.WAVES:
			var k3 := clampf(_st / 0.8, 0.0, 1.0)
			for a in _arms:
				a.rotation.x = lerpf(-2.2, 0.4, k3) if _st < 0.8 else lerpf(a.rotation.x, 0.0, delta * 4.0)
			if _st > 0.8 and _attack_i >= 0:
				_attack_i = -1
				_launch_waves()
			if _st > 1.6:
				_state = B.IDLE
				_st = 0.0
				_cd = 1.4 if not _enraged else 0.8
		B.DYING:
			_die_step(delta)
	if _state != B.STUCK and _state != B.DYING:
		_rig.rotation.x = lerpf(_rig.rotation.x, 0.0, delta * 4.0)
	# idle life: breathing, dripping, swaying
	if _state != B.DYING:
		var breathe := sin(_t * 1.4)
		_head.position.y = 6.4 + breathe * 0.08
		_body.rotation.z = sin(_t * 0.7) * 0.03
	# touching it hurts
	if _player != null and is_hostile() and _contact_cd <= 0.0 and _state != B.RISING:
		var d := _player.global_position - global_position
		if Vector2(d.x, d.z).length() < 2.8 * _scale and d.y < 6.0:
			_contact_cd = 1.0
			_player.call("take_hit", global_position)


func _flat_to(p: Vector3) -> Vector3:
	var d := p - global_position
	d.y = 0.0
	return d.normalized() if d.length() > 0.05 else -global_basis.z


func _face(dir: Vector3, k: float) -> void:
	if dir == Vector3.ZERO:
		return
	rotation.y = lerp_angle(rotation.y, atan2(-dir.x, -dir.z), clampf(k, 0.0, 1.0))


func _ground(p: Vector3) -> float:
	if _swamp == null:
		return arena_c.y
	return _swamp.call("ground_y", p.x, p.z)


func _think(delta: float) -> void:
	if _player == null:
		return
	var to := _flat_to(_player.global_position)
	var dist := Vector2(_player.global_position.x - global_position.x, _player.global_position.z - global_position.z).length()
	_face(to, delta * 2.0)
	if dist > 11.0:
		_state = B.WALK
		var step := to * (2.3 if not _enraged else 3.2) * delta
		var next := global_position + step
		if Vector2(next.x - arena_c.x, next.z - arena_c.z).length() < arena_r - ARENA_PAD:
			global_position = next
		global_position.y = _ground(global_position)
		_step_t -= delta
		if _step_t <= 0.0:
			_step_t = 0.75
			Audio.play_at("thud", global_position, 0.0, 0.45)
			FX.burst(get_parent(), global_position + Vector3(0, 0.3, 0), Color(0.3, 0.22, 0.12), 8, 2.0, 0.3)
		for k in _arms.size():
			_arms[k].rotation.x = sin(_t * 4.2 + k * PI) * 0.25
	else:
		_state = B.IDLE
	if _cd > 0.0:
		return
	# pick an attack: volleys and slams, with waves once hurt
	var frac := hp / max_hp
	var roll := randf()
	_attack_i += 1
	if frac < 0.6 and roll < 0.3:
		_state = B.WAVES
		_st = 0.0
		_attack_i = 1
		Audio.play_at("roar_short", global_position + Vector3(0, 5, 0), 4.0, 1.0)
	elif dist > 9.0 and roll < 0.6 or roll < 0.35:
		_state = B.VOLLEY
		_st = 0.0
		_volley_left = 3 + (2 if frac < 0.6 else 0) + (2 if _enraged else 0)
		_volley_t = 0.75
		_throw_arm = randi() % 2
		Audio.play_at("gloop", global_position + Vector3(0, 4, 0), 4.0, 0.5)
	else:
		_state = B.CROUCH
		_st = 0.0
		Audio.play_at("roar_short", global_position + Vector3(0, 5, 0), 2.0, 1.2)


func _volley(delta: float) -> void:
	var arm := _arms[_throw_arm]
	_face(_flat_to(_player.global_position), delta * 4.0)
	_volley_t -= delta
	# the fist rises, swelling with gathered mud, then flings
	arm.rotation.x = lerpf(arm.rotation.x, -2.4 if _volley_t > 0.0 else 0.6, delta * 10.0)
	_fists[_throw_arm].scale = _fists[_throw_arm].scale.lerp(Vector3.ONE * (1.35 if _volley_t > 0.0 else 1.0), delta * 8.0)
	if _volley_t <= 0.0:
		_throw_ball(_volley_left)
		_volley_left -= 1
		_volley_t = 0.22 if _enraged else 0.3
		if _volley_left <= 0:
			_state = B.IDLE
			_st = 0.0
			_cd = randf_range(1.6, 2.4) * (0.65 if _enraged else 1.0)


func _throw_ball(i: int) -> void:
	var vel: Vector3 = _player.get("velocity")
	vel.y = 0.0
	var spread := Vector3(randf_range(-2.5, 2.5), 0, randf_range(-2.5, 2.5)) if i % 2 == 0 else Vector3.ZERO
	var tgt := _player.global_position + vel * 0.7 + spread
	var off := tgt - arena_c
	off.y = 0.0
	if off.length() > arena_r - 1.0:
		tgt = arena_c + off.normalized() * (arena_r - 1.0)
	tgt.y = _ground(tgt) + 0.05
	var from := _fists[_throw_arm].global_position + Vector3(0, 1.0, 0)
	var lob := Lob.new()
	lob.kind = "mud"
	lob.size = 0.65
	lob.splash = 2.0
	lob.leaves = "mud"
	lob.pool_radius = 2.0
	lob.pool_life = 5.0
	lob.start = from
	lob.target = tgt
	lob.flight = clampf(from.distance_to(tgt) / 15.0, 0.8, 1.6)
	lob.arc = 4.0 + from.distance_to(tgt) * 0.2
	get_parent().add_child(lob)
	Audio.play_at("splat", from, 0.0, 0.7)


func _leap() -> void:
	_state = B.LEAP
	_st = 0.0
	_leap_from = global_position
	var vel: Vector3 = _player.get("velocity")
	vel.y = 0.0
	var tgt := _player.global_position + vel * 0.6
	var off := tgt - arena_c
	off.y = 0.0
	if off.length() > arena_r - ARENA_PAD:
		tgt = arena_c + off.normalized() * (arena_r - ARENA_PAD)
	tgt.y = _ground(tgt)
	_leap_to = tgt
	_body.scale = Vector3.ONE
	Audio.play_at("roar_short", global_position + Vector3(0, 5, 0), 4.0, 0.9)
	FX.burst(get_parent(), global_position + Vector3(0, 0.4, 0), Color(0.3, 0.22, 0.12), 40, 6.0, 0.4)


func _leap_step() -> void:
	var dur := 1.35 if not _enraged else 1.1
	var k := clampf(_st / dur, 0.0, 1.0)
	var p := _leap_from.lerp(_leap_to, k) + Vector3(0, sin(k * PI) * 13.0, 0)
	global_position = p
	_shadow.global_position = _leap_to + Vector3(0, 0.08, 0)
	_shadow_mat.albedo_color.a = 0.25 + 0.6 * k
	_shadow.scale = Vector3.ONE * (0.5 + 0.6 * k) * _scale
	for a in _arms:
		a.rotation.x = lerpf(-1.8, 0.8, k)
	if k >= 1.0:
		_slam()


func _slam() -> void:
	_state = B.STUCK
	_st = 0.0
	_shadow_mat.albedo_color.a = 0.0
	global_position = _leap_to
	Audio.play_at("slam", global_position, 8.0, 0.8)
	Audio.play_at("splat", global_position, 4.0, 0.6)
	FX.burst(get_parent(), global_position + Vector3(0, 0.5, 0), Color(0.3, 0.22, 0.12), 70, 9.0, 0.5)
	FX.smoke_puff(get_parent(), global_position, 5.0, Color(0.45, 0.36, 0.24), 26)
	var hud := get_tree().get_first_node_in_group("hud")
	if hud != null:
		hud.call("flash_white", 0.18)
	# right under it: crushed
	if _player != null:
		var d := _player.global_position - global_position
		if Vector2(d.x, d.z).length() < 4.0 * _scale and d.y < 2.5:
			_player.call("take_hit", global_position)
	# the shockwave rolls out across the ground
	var ring := ML.mesh_instance(ML.torus(0.85, 1.0), ML.emissive(Color(0.75, 0.5, 0.25), 2.0, true), false)
	ring.position = global_position + Vector3(0, 0.25, 0)
	ring.scale = Vector3(1.0, 0.6, 1.0)
	get_parent().add_child(ring)
	_rings.append([ring, 1.0, 0.0, false])
	if _enraged:
		_rings.append([ring.duplicate(), 1.0, -0.45, false])
		get_parent().add_child(_rings[_rings.size() - 1][0])
	if not _hint_stuck:
		_hint_stuck = true
		GameState.show_message("Its fists are stuck in the mud - a moment to play its combo in peace!", 3.0)


func _update_rings(delta: float) -> void:
	var i := 0
	while i < _rings.size():
		var r: Array = _rings[i]
		r[2] = float(r[2]) + delta
		var age: float = r[2]
		var mesh: MeshInstance3D = r[0]
		if age < 0.0:
			mesh.visible = false
			i += 1
			continue
		mesh.visible = true
		var radius := 1.0 + age * 12.0
		r[1] = radius
		mesh.global_position = Vector3(global_position.x if age < 0.05 else mesh.global_position.x, mesh.global_position.y, global_position.z if age < 0.05 else mesh.global_position.z)
		mesh.scale = Vector3(radius, 0.7, radius)
		mesh.transparency = clampf(age / 1.0, 0.0, 1.0)
		if not bool(r[3]) and _player != null:
			var d := _player.global_position - mesh.global_position
			var fd := Vector2(d.x, d.z).length()
			var gy := _ground(_player.global_position)
			var grounded := _player.global_position.y < gy + 0.7 and bool(_player.call("is_on_floor"))
			if absf(fd - radius) < 1.1 and grounded:
				r[3] = true
				_player.call("take_hit", mesh.global_position)
		if radius > 13.0:
			mesh.queue_free()
			_rings.remove_at(i)
		else:
			i += 1


func _launch_waves() -> void:
	Audio.play_at("slam", global_position, 6.0, 1.0)
	var to := _flat_to(_player.global_position)
	for k in 3:
		var dir := to.rotated(Vector3.UP, (k - 1) * 0.42)
		var wall := Node3D.new()
		var mat := _mud_mat
		for j in 5:
			var lump := ML.mesh_instance(ML.lumpy_blob(0.9, 7100 + j + k * 5, 0.35, 8, 12, 0.9), mat)
			lump.position = Vector3((j - 2) * 0.9, 0.6, 0)
			wall.add_child(lump)
		get_parent().add_child(wall)
		wall.global_position = global_position + dir * 3.0
		wall.rotation.y = atan2(-dir.x, -dir.z)
		_waves.append([wall, dir, 3.0, false])


func _update_waves(delta: float) -> void:
	var i := 0
	while i < _waves.size():
		var w: Array = _waves[i]
		var wall: Node3D = w[0]
		var dir: Vector3 = w[1]
		var dist: float = float(w[2]) + delta * 9.0
		w[2] = dist
		var p := global_position + dir * dist
		if wall.get_meta("origin", null) == null:
			wall.set_meta("origin", global_position)
		var o: Vector3 = wall.get_meta("origin")
		p = o + dir * dist
		p.y = _ground(p)
		wall.global_position = p
		wall.scale = Vector3(1.0, 1.0 + 0.2 * sin(dist), 1.0)
		if int(dist * 3.0) % 2 == 0:
			FX.burst(get_parent(), p + Vector3(0, 0.4, 0), Color(0.3, 0.22, 0.12), 2, 1.5, 0.3)
		if not bool(w[3]) and _player != null:
			var local := (_player.global_position - p)
			var along := local.dot(dir)
			var side := absf(local.dot(dir.cross(Vector3.UP)))
			if absf(along) < 0.8 and side < 2.6 and _player.global_position.y < p.y + 1.5:
				w[3] = true
				_player.call("take_hit", p - dir)
		var out := Vector2(p.x - arena_c.x, p.z - arena_c.z).length() > arena_r + 2.0
		if dist > 30.0 or out:
			wall.queue_free()
			_waves.remove_at(i)
		else:
			i += 1


# ================================================================ taking damage

## The violin's beam and single notes just sink into the mud.
func on_violin(_n: int, _delta: float, _pos: Vector3) -> void:
	pass


func on_note_hit(n: int, pos: Vector3) -> void:
	if not is_hostile() or _state == B.RISING:
		return
	FX.sparkle_burst(get_parent(), pos, GameState.NOTE_COLORS[n], 5, 1.6, 0.12)


## Each note of the combo: a right one makes its heart flare and its mud ripple.
func on_combo_note(correct: bool) -> void:
	if correct:
		_flash = 1.0
		Audio.play_at("splat", get_target_point(), -6.0, 1.5)
	else:
		_flash = 0.3
		Audio.play_at("gloop", get_target_point(), -2.0, 0.6)


## A combo finished: half of its mud is torn away.
func on_combo_complete(round_i: int, of: int) -> void:
	_flash = 1.0
	FX.burst(get_parent(), get_target_point(), Color(1.0, 0.6, 0.3), 40, 7.0, 0.35)
	FX.burst(get_parent(), global_position + Vector3(0, 3.0, 0), Color(0.3, 0.22, 0.12), 50, 8.0, 0.45)
	Audio.play_at("splat", get_target_point(), 6.0, 0.7)
	Audio.play_at("roar", global_position + Vector3(0, 5, 0), 2.0, 1.2)
	if round_i >= of:
		_damage(hp)
	else:
		_damage(maxf(hp - max_hp * (1.0 - float(round_i) / float(of)), 0.0))


## Debug (K): finishes the current combo round.
func debug_hurt() -> void:
	if _combo != null:
		_combo.call("debug_finish_round")


func ally_hit(_from: Vector3) -> void:
	pass


func _damage(amount: float) -> void:
	if not is_hostile():
		return
	hp = maxf(hp - amount, 0.0)
	hp_changed.emit(hp / max_hp)
	get_tree().call_group("hud", "set_boss_hp", hp / max_hp)
	if hp <= max_hp * 0.5 and hp > 0.0 and not _split:
		_split = true
		_spawn_brood()
	if hp <= 0.0:
		_begin_death()


func _spawn_brood() -> void:
	_enraged = true
	_state = B.ROAR
	_st = 0.0
	_clear_effects()
	_body.scale = Vector3.ONE
	Audio.play_at("roar", global_position + Vector3(0, 5, 0), 8.0, 1.05)
	GameState.show_message("The Mirelord tears Mudlings from its own body!", 3.5)
	for k in 3:
		var m := Mudling.new()
		var a := rotation.y + (k - 1) * 1.3 + PI
		var land := _player.global_position + Vector3(cos(a), 0, sin(a)) * 5.0
		var off := land - arena_c
		off.y = 0.0
		if off.length() > arena_r - 2.0:
			land = arena_c + off.normalized() * (arena_r - 2.0)
		land.y = _ground(land) + 0.2
		m.fling_from = global_position + Vector3(0, 4.5, 0)
		m.fling_to = land
		m.home = land
		m.position = m.fling_from
		get_parent().add_child(m)
		FX.burst(get_parent(), m.fling_from, Color(0.3, 0.22, 0.12), 30, 5.0, 0.35)
	_scale = 0.85
	create_tween().tween_property(self, "scale", Vector3.ONE * _scale, 0.8)


func _begin_death() -> void:
	_state = B.DYING
	_st = 0.0
	_clear_effects()
	for m in get_tree().get_nodes_in_group("mudling"):
		if m.has_method("defeat"):
			m.call("defeat")
	Audio.play_at("roar", global_position + Vector3(0, 5, 0), 8.0, 0.6)
	get_tree().call_group("hud", "hide_boss")


func _die_step(delta: float) -> void:
	# it sags, shudders and melts back into the mire, and the heart rises free
	var k := clampf(_st / 4.0, 0.0, 1.0)
	_body.scale = Vector3(1.0 + k * 0.6, maxf(1.0 - k * 0.95, 0.05), 1.0 + k * 0.6)
	_rig.rotation.z = sin(_t * 14.0) * 0.06 * (1.0 - k)
	_eye_mat.emission_energy_multiplier = 5.0 * (1.0 - k)
	_heart_mat.emission_energy_multiplier = 6.0 + k * 6.0
	_heart.position.y = 3.8 + k * 1.5
	if int(_st * 6.0) != int((_st - delta) * 6.0):
		FX.burst(get_parent(), global_position + Vector3(randf_range(-2, 2), randf_range(1, 5), randf_range(-2, 2)), Color(0.3, 0.22, 0.12), 20, 5.0, 0.35)
		Audio.play_at("gloop", global_position, 2.0, randf_range(0.5, 0.8))
	if _st > 4.2:
		_state = B.DEAD
		remove_from_group("enemy")
		remove_from_group("note_target")
		remove_from_group("violin_target")
		FX.flash(get_parent(), _heart.global_position, Color(1.0, 0.8, 0.5), 6.0, 1.2, 6.0)
		FX.smoke_puff(get_parent(), global_position, 6.0, Color(0.6, 0.5, 0.35), 30)
		_drips.emitting = false
		var tw := create_tween()
		tw.tween_property(_rig, "scale", Vector3(1.2, 0.01, 1.2), 1.0)
		tw.tween_callback(func() -> void: visible = false)
		defeated_boss.emit()
