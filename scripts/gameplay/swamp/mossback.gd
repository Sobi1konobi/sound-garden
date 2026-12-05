extends AnimatableBody3D
## A mossback: a turtle as big as a hut, so old a little garden grows on
## its shell. Wild, it paddles lazy circles round the lake and dives now
## and then. Hold its three-note melody on the violin - each note for a
## full second, in order, without breaking the beam - and it calms, swims
## to the jetty and ferries you back and forth across the lake on its back.

signal calmed

const ML := preload("res://scripts/world/mesh_lib.gd")
const FL := preload("res://scripts/world/flora.gd")
const FX := preload("res://scripts/gameplay/fx.gd")
const CK := preload("res://scripts/gameplay/creature_kit.gd")
const SP := preload("res://scripts/world/swamp_props.gd")

enum M { WILD, GO, WAIT, FERRY }

const HOLD := 1.0
const FERRY_SPEED := 2.6
const WAIT_TIME := 4.0

var melody: Array = [1, 2, 6]
var loop_c := Vector3.ZERO       # the centre of its wild circle (world)
var loop_r := 9.0
var end_a := Vector3.ZERO        # ferry ends (world, at the water)
var end_b := Vector3.ZERO
var water_y := 0.0
var shell_r := 2.5

var _s := M.WILD
var _t := 0.0
var _ang := 0.0
var _dive := 0.0             # 0 surfaced .. 1 under
var _dive_cd := 9.0
var _diving := false
var _step := 0
var _hold := 0.0
var _beam_t := 0.0
var _at_a := true
var _wait := 0.0
var _player: Node3D
var _vis: Node3D
var _head: Node3D
var _flippers: Array[Node3D] = []
var _labels: Array[Label3D] = []
var _label_root: Node3D
var _eye_mat: StandardMaterial3D
var _cs: CollisionShape3D
var _wake_t := 0.0
var _yaw := 0.0
var _calm_hint := false


func _ready() -> void:
	add_to_group("puzzle_ground")
	add_to_group("violin_target")
	add_to_group("mossback")
	sync_to_physics = true
	collision_layer = 1
	collision_mask = 0
	_player = get_tree().get_first_node_in_group("player") as Node3D
	_build()
	_cs = CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = shell_r
	cyl.height = 1.3
	_cs.shape = cyl
	_cs.position.y = 0.55
	add_child(_cs)
	_ang = randf() * TAU
	global_position = _loop_point()


func _build() -> void:
	_vis = Node3D.new()
	add_child(_vis)
	var shell_mat := CK.mat("chitin", Color(0.26, 0.24, 0.16))
	var plate_mat := CK.mat("chitin", Color(0.36, 0.32, 0.2))
	var skin := CK.mat("bark", Color(0.34, 0.36, 0.26))
	var moss := CK.mat("velvet", Color(0.24, 0.36, 0.12))
	# the domed shell, ringed with scutes, a carpet of moss on top
	_vis.add_child(_mi(CK.ellipsoid(shell_r * 1.05, 1.1, shell_r * 1.3, 14, 24), shell_mat, Vector3(0, 0.15, 0)))
	for k in 12:
		var a := float(k) / 12.0 * TAU
		var sc := _mi(CK.ellipsoid(0.55, 0.22, 0.7, 6, 10), plate_mat, Vector3(cos(a) * shell_r * 0.92, 0.05, sin(a) * shell_r * 1.15))
		sc.rotation.y = -a
		_vis.add_child(sc)
	for k in 5:
		var a2 := float(k) / 5.0 * TAU + 0.3
		_vis.add_child(_mi(CK.ellipsoid(0.7, 0.3, 0.8, 6, 10), plate_mat, Vector3(cos(a2) * 1.2, 0.85, sin(a2) * 1.4)))
	_vis.add_child(_mi(CK.ellipsoid(shell_r * 0.85, 0.35, shell_r * 1.05, 10, 18), moss, Vector3(0, 0.95, 0)))
	# a little garden: ferns, mushrooms, reeds and a crooked sapling
	var fern_mat := FL.material("plant", {"wind_strength": 0.08, "bend_height": 0.8})
	for k in 5:
		var f := ML.mesh_instance(FL.fern(randi() % 99), fern_mat)
		var a3 := randf() * TAU
		f.position = Vector3(cos(a3) * randf_range(0.4, 1.6), 1.15, sin(a3) * randf_range(0.4, 1.9))
		f.scale = Vector3.ONE * randf_range(0.6, 1.0)
		_vis.add_child(f)
	var caps := ML.mesh_instance(FL.glowcaps(randi() % 99), FL.material("glow", {}))
	caps.position = Vector3(0.9, 1.15, -0.6)
	_vis.add_child(caps)
	var sap := FL.tree("snag", 4400 + randi() % 3, {"sway": 0.0}, {}, {"lengths": [2.6, 1.0, 0.4]})
	var tr := MeshInstance3D.new()
	tr.mesh = sap["lo"]
	tr.position = Vector3(-0.6, 1.1, 0.5)
	tr.scale = Vector3.ONE * 0.6
	_vis.add_child(tr)
	var strands := ML.mesh_instance(SP.moss_strands(randi() % 99, 8, 0.8), SP.moss_material(), false)
	strands.position = Vector3(0, 0.4, shell_r * 1.25)
	_vis.add_child(strands)
	# head and neck, wise old eyes
	_head = Node3D.new()
	_head.position = Vector3(0, 0.0, -shell_r * 1.3)
	_vis.add_child(_head)
	var pts := CK.curve(Vector3(0, -0.1, 0.4), Vector3(0, 0.35, -1), 1.3, Vector3(0, 0.1, 0), 5)
	_head.add_child(ML.mesh_instance(CK.tube(pts, CK.taper(pts.size(), 0.55, 0.42), 12), skin))
	var tip := pts[pts.size() - 1]
	_head.add_child(_mi(CK.ellipsoid(0.55, 0.45, 0.75, 10, 16), skin, tip + Vector3(0, 0.1, -0.3)))
	_head.add_child(_mi(CK.ellipsoid(0.42, 0.12, 0.5, 8, 12), plate_mat, tip + Vector3(0, 0.45, -0.3)))
	_eye_mat = CK.glow(Color(1.0, 0.7, 0.3), 1.5)
	for side: float in [-1.0, 1.0]:
		_head.add_child(_mi(CK.ellipsoid(0.1, 0.09, 0.09, 8, 10), _eye_mat, tip + Vector3(side * 0.42, 0.22, -0.55)))
	# four broad flippers
	for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		var fl := Node3D.new()
		fl.position = Vector3(corner.x * shell_r * 0.85, -0.25, corner.y * shell_r * 0.85)
		_vis.add_child(fl)
		var flip := _mi(CK.ellipsoid(0.9 if corner.y < 0 else 0.6, 0.12, 0.45, 8, 12), skin, Vector3(corner.x * 0.7, 0, 0))
		fl.add_child(flip)
		_flippers.append(fl)
	# its melody, written in the air over it while it's wild
	_label_root = Node3D.new()
	_label_root.position = Vector3(0, 3.6, 0)
	add_child(_label_root)
	for i in melody.size():
		var n: int = melody[i]
		var lb := FX.label(GameState.NOTE_NAMES[n], GameState.NOTE_COLORS[n], 110, 0.008)
		lb.position = Vector3((i - 1) * 0.9, 0, 0)
		lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lb.no_depth_test = true
		_label_root.add_child(lb)
		_labels.append(lb)
	_label_root.visible = false


func _mi(mesh: Mesh, mat: Material, pos: Vector3) -> MeshInstance3D:
	var m := ML.mesh_instance(mesh, mat)
	m.position = pos
	return m


func get_target_point() -> Vector3:
	return global_position + Vector3(0, 1.2, 0)


func is_calm() -> bool:
	return _s != M.WILD


func on_violin(n: int, delta: float, _pos: Vector3) -> void:
	if _s != M.WILD or _dive > 0.5:
		return
	_beam_t = 0.25
	var want: int = melody[_step]
	if n == want:
		_hold += delta
		if _hold >= HOLD:
			_hold = 0.0
			_step += 1
			Audio.play_at("chime_%d" % n, global_position + Vector3(0, 2, 0), -2.0)
			FX.sparkle_burst(get_parent(), _labels[_step - 1].global_position, GameState.NOTE_COLORS[n], 16, 1.6, 0.14)
			if _step >= melody.size():
				_calm()
	elif _step > 0 and n == melody[_step - 1]:
		pass  # still on the last note: move on when you're ready
	else:
		_break()


func on_violin_end() -> void:
	if _s == M.WILD and _step > 0:
		_break()
	_hold = 0.0


func _break() -> void:
	if _step > 0 or _hold > 0.3:
		Audio.play_at("echo_fail", global_position, -8.0, 0.9)
		if not _calm_hint:
			_calm_hint = true
			GameState.show_message("The mossback's melody broke off. Hold each of its notes for a full second,\nin order, without lifting the bow.", 5.0)
	_step = 0
	_hold = 0.0


func _calm() -> void:
	_s = M.GO
	_label_root.visible = false
	_dive = 0.0
	_diving = false
	Audio.play_at("calm", global_position, 2.0, 0.6)
	FX.sparkle_burst(get_parent(), global_position + Vector3(0, 2, 0), Color(0.8, 1.0, 0.7), 50, 3.0, 0.2)
	GameState.show_message("The mossback hums its melody back to you, calm.\nIt swims to the jetty to carry you across.", 4.0)
	calmed.emit()


func calm_instantly() -> void:
	if _s == M.WILD:
		_step = melody.size()
		_calm()


func _loop_point() -> Vector3:
	var p := loop_c + Vector3(cos(_ang), 0, sin(_ang)) * loop_r
	p.y = water_y - 0.45 - _dive * 2.2
	return p


func _physics_process(delta: float) -> void:
	if _player == null:
		_player = get_tree().get_first_node_in_group("player") as Node3D
	_t += delta
	_beam_t = maxf(_beam_t - delta, 0.0)
	if _beam_t <= 0.0 and _hold > 0.0 and _s == M.WILD:
		_break()
	var from := global_position
	var to := from
	match _s:
		M.WILD:
			_ang += delta * 1.6 / loop_r
			_dive_cd -= delta
			if _dive_cd <= 0.0:
				_diving = not _diving
				_dive_cd = 3.5 if _diving else randf_range(9.0, 13.0)
				Audio.play_at("gloop", global_position, 0.0, 0.5)
				FX.burst(get_parent(), global_position + Vector3(0, 0.3, 0), Color(0.7, 0.8, 0.7), 24, 3.0, 0.2)
				if _diving:
					_break()
			_dive = move_toward(_dive, 1.0 if _diving else 0.0, delta * 0.8)
			to = _loop_point()
			var near := _player != null and _player.global_position.distance_to(from) < 34.0 and _dive < 0.5
			_label_root.visible = near
			if near:
				for i in _labels.size():
					var lb := _labels[i]
					var done := i < _step
					var cur := i == _step
					var k := clampf(_hold / HOLD, 0.0, 1.0) if cur else (1.0 if done else 0.0)
					lb.modulate = (GameState.NOTE_COLORS[melody[i]] as Color).lightened(0.15 + 0.5 * k)
					lb.modulate.a = 0.55 + 0.45 * maxf(k, 1.0 if cur else 0.0)
					lb.scale = Vector3.ONE * (1.0 + 0.5 * k)
		M.GO:
			to = _swim_toward(from, end_a, delta)
			if Vector2(to.x - end_a.x, to.z - end_a.z).length() < 0.1:
				_s = M.WAIT
				_at_a = true
				_wait = WAIT_TIME
		M.WAIT:
			to = Vector3(from.x, water_y - 0.45, from.z)
			# wait while you're climbing aboard or off; set off once you've been aboard a moment
			_wait -= delta
			if _wait <= 0.0 and (_player_on() or _wait < -6.0):
				_s = M.FERRY
		M.FERRY:
			var goal := end_b if _at_a else end_a
			to = _swim_toward(from, goal, delta)
			if Vector2(to.x - goal.x, to.z - goal.z).length() < 0.1:
				_at_a = not _at_a
				_s = M.WAIT
				_wait = WAIT_TIME
	# face the way it swims
	var mv := to - from
	mv.y = 0.0
	if mv.length() > 0.001:
		_yaw = lerp_angle(_yaw, atan2(-mv.x, -mv.z), clampf(delta * 1.5, 0.0, 1.0))
	var bob := sin(_t * 0.9) * 0.05
	global_transform = Transform3D(Basis(Vector3.UP, _yaw), to + Vector3(0, bob, 0))
	_cs.disabled = _dive > 0.4
	# paddling and a wake
	var spd := mv.length() / maxf(delta, 0.001)
	for i in _flippers.size():
		var fl := _flippers[i]
		fl.rotation.y = sin(_t * 2.2 + i * PI * 0.5) * 0.35 * clampf(spd, 0.3, 1.0)
		fl.rotation.z = sin(_t * 2.2 + i * PI * 0.5 + 1.0) * 0.12
	_head.rotation.y = sin(_t * 0.4) * 0.3
	_head.rotation.x = sin(_t * 0.6) * 0.08 - (0.2 if _s == M.WAIT else 0.0)
	_eye_mat.emission_energy_multiplier = 1.5 + (1.0 if _s != M.WILD else 0.0)
	_wake_t -= delta
	if _wake_t <= 0.0 and _dive < 0.5 and spd > 0.3:
		_wake_t = 0.7
		FX.shock_ring(get_parent(), Vector3(global_position.x, water_y + 0.03, global_position.z), Color(0.75, 0.85, 0.75), shell_r * 1.6, 1.2, Vector3.UP, 0.35)


func _swim_toward(from: Vector3, goal: Vector3, delta: float) -> Vector3:
	var flat := Vector3(goal.x, water_y - 0.45, goal.z)
	return Vector3(from.x, water_y - 0.45, from.z).move_toward(flat, FERRY_SPEED * delta)


func _player_on() -> bool:
	if _player == null or not bool(_player.call("is_on_floor")):
		return false
	var d := _player.global_position - global_position
	return Vector2(d.x, d.z).length() < shell_r + 0.4 and d.y > 0.3 and d.y < 2.5
