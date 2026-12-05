extends Node3D
## A giant sea flower of the Coral Gardens. Closed, it is a tall glowing bud
## the colour of its note. Play that note nearby and it unfurls: its petals
## spread wide into a broad, springy platform you can stand on. Once open it
## stays open.

signal opened

const ML := preload("res://scripts/world/mesh_lib.gd")
const FX := preload("res://scripts/gameplay/fx.gd")
const PitchMark := preload("res://scripts/gameplay/pitch_mark.gd")
const CK := preload("res://scripts/gameplay/creature_kit.gd")

var note := 5
var height := 6.0
var radius := 2.6         # of the open platform
var hear_range := 14.0
## 0: its note in any voice opens it. -1 / 1: only played LOW / HIGH on the Tide Trumpet.
var pitch_need := 0
var _mark: Node3D

var _open := 0.0
var _opening := false
var _petals: Array[Node3D] = []
var _head: Node3D
var _body: AnimatableBody3D
var _shape: CollisionShape3D
var _petal_mat: StandardMaterial3D
var _light: OmniLight3D
var _t := 0.0
var _seed := 0.0
var _hint_cd := 0.0


func _ready() -> void:
	add_to_group("note_flower")
	_seed = randf() * 10.0
	var col: Color = GameState.NOTE_COLORS[note]
	var stem_mat := CK.mat("plant", Color(0.16, 0.36, 0.38), col.darkened(0.3), 0.25)
	# a curving stem with a few leaves
	var pts: Array[Vector3] = []
	for k in 7:
		var t := float(k) / 6.0
		pts.append(Vector3(sin(t * 2.2 + _seed) * 0.5 * t, t * height, cos(t * 1.7 + _seed) * 0.4 * t))
	var radii: Array[float] = CK.taper(7, 0.32, 0.2)
	add_child(ML.mesh_instance(CK.tube(pts, radii, 10), stem_mat))
	for k in 3:
		var leaf := ML.mesh_instance(CK.ellipsoid(0.9, 0.08, 0.35), stem_mat)
		leaf.position = pts[1 + k * 2] + Vector3(0.6, 0, 0).rotated(Vector3.UP, k * 2.2 + _seed)
		leaf.rotation = Vector3(0.3, k * 2.2 + _seed, -0.4)
		add_child(leaf)
	_head = Node3D.new()
	_head.position = pts[6]
	add_child(_head)
	_petal_mat = CK.mat("cap", col.lightened(0.25), col, 0.9)
	_petal_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var petal_mesh := CK.ellipsoid(radius * 0.55, 0.09, radius * 0.24, 8, 14)
	for k in 7:
		var piv := Node3D.new()
		piv.rotation.y = k * TAU / 7.0
		_head.add_child(piv)
		var p := ML.mesh_instance(petal_mesh, _petal_mat)
		p.position = Vector3(radius * 0.5, 0, 0)
		piv.add_child(p)
		_petals.append(piv)
	var core := ML.mesh_instance(ML.sphere(0.45, 14, 8), ML.emissive(Color(1.0, 0.95, 0.8), 2.5))
	core.scale = Vector3(1, 0.6, 1)
	_head.add_child(core)
	_light = OmniLight3D.new()
	_light.light_color = col
	_light.light_energy = 0.6
	_light.omni_range = 6.0
	_light.position = Vector3(0, 1.0, 0)
	_head.add_child(_light)
	# the platform (only solid once open)
	_body = AnimatableBody3D.new()
	_body.add_to_group("puzzle_ground")
	_head.add_child(_body)
	_shape = CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = radius
	cyl.height = 0.5
	_shape.shape = cyl
	_shape.position = Vector3(0, -0.1, 0)
	_shape.disabled = true
	_body.add_child(_shape)
	_pose()
	GameState.note_played.connect(_on_note)
	if pitch_need != 0:
		_mark = PitchMark.make(pitch_need, 1.1)
		_mark.position = Vector3(0, height + 2.2, 0)
		add_child(_mark)


func is_open() -> bool:
	return _opening


func top_point() -> Vector3:
	return _head.global_position + Vector3(0, 0.3, 0)


func open_now() -> void:
	if _opening:
		return
	_opening = true
	_open = 1.0
	_shape.disabled = false
	_pose()


func _on_note(n: int, pos: Vector3) -> void:
	if _opening or pos.distance_to(global_position + Vector3(0, height * 0.5, 0)) > hear_range:
		return
	if n != note:
		if _hint_cd <= 0.0 and pos.distance_to(global_position) < 9.0:
			_hint_cd = 3.0
			FX.burst(get_parent(), _head.global_position, GameState.NOTE_COLORS[note], 6, 1.2, 0.12)
		return
	if pitch_need != 0 and not GameState.heard_pitch(pitch_need):
		if _hint_cd <= 0.0:
			_hint_cd = 5.0
			FX.burst(get_parent(), _head.global_position, Color(1.0, 0.75, 0.35), 8, 1.2, 0.12)
			GameState.show_message("The bud trembles at %s, but it wants it %s, on the Tide Trumpet." % [GameState.NOTE_NAMES[note], GameState.PITCH_NAMES[pitch_need]], 3.5)
		return
	_opening = true
	if _mark != null:
		_mark.call("finish")
		_mark = null
	Audio.play_at("bloom", _head.global_position, 0.0, 0.8 + 0.05 * note)
	FX.sparkle_burst(get_parent(), _head.global_position, GameState.NOTE_COLORS[note], 30, 3.0, 0.16)
	var tw := create_tween()
	tw.tween_property(self, "_open", 1.0, 1.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func() -> void: _shape.disabled = false)
	opened.emit()


func _pose() -> void:
	for k in _petals.size():
		var piv := _petals[k]
		# closed: petals folded up into a tall bud; open: spread almost flat
		piv.rotation.z = lerpf(1.35, 0.08 + 0.05 * sin(_t * 1.5 + k), _open)
	_light.light_energy = lerpf(0.6, 1.6, _open)
	_petal_mat.emission_energy_multiplier = lerpf(0.9, 1.6, _open)


func _process(delta: float) -> void:
	_t += delta
	_hint_cd = maxf(_hint_cd - delta, 0.0)
	_head.rotation.y += delta * (0.05 + 0.1 * (1.0 - _open))
	_head.position.y = height + sin(_t * 0.9 + _seed) * 0.05 * (1.0 - _open)
	_pose()
