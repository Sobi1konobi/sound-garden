extends AnimatableBody3D
## A great bracket fungus on the Weeping Titan's trunk that breathes: it
## swells out from the bark (firm enough to stand on), holds a moment, then
## shrivels back flat against the trunk, and swells out again. The violin's
## beam holds it swollen while you bow (and a moment after).
## The node sits on the bark, facing out along +Z.

const ML := preload("res://scripts/world/mesh_lib.gd")
const FX := preload("res://scripts/gameplay/fx.gd")
const CK := preload("res://scripts/gameplay/creature_kit.gd")
const SP := preload("res://scripts/world/swamp_props.gd")

const OUT := 4.0
const SHRINK := 0.55
const IN := 1.4
const GROW := 0.55

var depth := 2.2                # how far it reaches out
var width := 2.9
var phase := 0.0
var tint := Color(0.85, 0.6, 0.36)

var _clock := 0.0
var _hold := 0.0
var _open := 1.0
var _vis: Node3D
var _cs: CollisionShape3D
var _mat: StandardMaterial3D
var _gill_mat: StandardMaterial3D
var _hold_fx: MeshInstance3D
var _hold_mat: StandardMaterial3D
var _spores: GPUParticles3D
var _was_open := true


func _ready() -> void:
	add_to_group("puzzle_ground")
	add_to_group("violin_target")
	sync_to_physics = true
	collision_layer = 1
	collision_mask = 0
	_clock = phase
	_vis = Node3D.new()
	add_child(_vis)
	_mat = CK.mat("cap", tint)
	_gill_mat = CK.mat("velvet", tint.darkened(0.35))
	# layered half-discs with growth rings and a pale rim
	for k in 3:
		var s := 1.0 - k * 0.22
		var cap := ML.mesh_instance(CK.ellipsoid(width * 0.5 * s, 0.16, depth * 0.55 * s, 8, 18), _mat if k == 0 else _gill_mat)
		cap.position = Vector3(0, -k * 0.16, depth * 0.45 * s)
		_vis.add_child(cap)
	var rim := ML.mesh_instance(CK.ellipsoid(width * 0.5, 0.05, depth * 0.55, 6, 18), CK.glow(tint.lightened(0.4), 0.9))
	rim.position = Vector3(0, 0.03, depth * 0.47)
	_vis.add_child(rim)
	for k in 3:
		var ring := ML.mesh_instance(ML.torus(depth * (0.18 + k * 0.12), depth * (0.2 + k * 0.12)), _gill_mat, false)
		ring.position = Vector3(0, 0.12, depth * 0.1)
		ring.scale = Vector3(width / depth * 0.9, 0.2, 1.0)
		_vis.add_child(ring)
	_hold_mat = ML.emissive(Color(1.0, 0.62, 0.78), 2.0, true)
	_hold_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_hold_fx = ML.mesh_instance(ML.torus(depth * 0.55, depth * 0.62), _hold_mat, false)
	_hold_fx.position = Vector3(0, 0.15, depth * 0.45)
	_hold_fx.scale = Vector3(width / depth, 0.3, 1.0)
	_hold_fx.visible = false
	_vis.add_child(_hold_fx)
	_spores = FX.sparkles(Color(1.0, 0.85, 0.6), depth * 0.5, 10)
	_spores.position = Vector3(0, -0.2, depth * 0.4)
	_vis.add_child(_spores)
	_cs = CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(width * 0.85, 0.36, depth)
	_cs.shape = box
	_cs.position = Vector3(0, -0.08, depth * 0.5)
	add_child(_cs)


func get_target_point() -> Vector3:
	return global_transform * Vector3(0, 0.1, depth * 0.5)


func on_violin(_n: int, _delta: float, _pos: Vector3) -> void:
	if _hold <= 0.0:
		Audio.play_at("freeze", global_position, -6.0, 1.2)
	_hold = 1.6


func _physics_process(delta: float) -> void:
	_hold = maxf(_hold - delta, 0.0)
	var period := OUT + SHRINK + IN + GROW
	if _hold > 0.0:
		# held swollen: if it was shrinking, swell it straight back out
		_open = move_toward(_open, 1.0, delta / GROW)
		if _open >= 1.0:
			_clock = 0.0
	else:
		_clock = fposmod(_clock + delta, period)
		var c := _clock
		var want := 1.0
		if c < OUT:
			want = 1.0
		elif c < OUT + SHRINK:
			want = 1.0 - (c - OUT) / SHRINK
		elif c < OUT + SHRINK + IN:
			want = 0.0
		else:
			want = (c - OUT - SHRINK - IN) / GROW
		_open = want
	var e := _open * _open * (3.0 - 2.0 * _open)
	_vis.scale = Vector3(lerpf(0.55, 1.0, e), lerpf(0.4, 1.0, e), lerpf(0.08, 1.0, e))
	# it shivers just before it goes
	var warn := _hold <= 0.0 and _clock > OUT - 0.6 and _clock < OUT
	_vis.rotation.z = sin(_clock * 50.0) * 0.03 if warn else 0.0
	_cs.disabled = _open < 0.7
	_hold_fx.visible = _hold > 0.0
	_hold_mat.albedo_color.a = clampf(_hold, 0.0, 1.0) * 0.7
	_spores.emitting = _open > 0.9
	var now_open := _open > 0.7
	if now_open != _was_open:
		_was_open = now_open
		Audio.play_at("puff" if not now_open else "bubble", global_position, -12.0, 0.7 if not now_open else 1.2)
		if not now_open:
			FX.burst(get_parent(), global_transform * Vector3(0, 0, depth * 0.5), tint.lightened(0.3), 10, 1.5, 0.12)
