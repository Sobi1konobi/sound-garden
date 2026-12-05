extends Node3D
## A swing of twisted vines hanging from one of the Weeping Titan's great
## limbs: a little platform of woven roots that sways back and forth on its
## own, wide and quick. The violin's beam slows its time, so it eases to a
## crawl while you bow on it (and a little after) - time your jump.
## The node sits at the pivot; the platform hangs `length` below.

const ML := preload("res://scripts/world/mesh_lib.gd")
const FX := preload("res://scripts/gameplay/fx.gd")
const CK := preload("res://scripts/gameplay/creature_kit.gd")
const FL := preload("res://scripts/world/flora.gd")
const SP := preload("res://scripts/world/swamp_props.gd")

const SLOW_K := 0.2

var length := 10.0
var swing_dir := Vector3.RIGHT     # world direction it swings along
var amplitude := 0.34              # radians
var period := 4.0
var phase := 0.0

var _clock := 0.0
var _slow := 0.0
var _angle := 0.0
var _plat: AnimatableBody3D
var _vines: Node3D
var _vine_mesh: MeshInstance3D
var _slow_mat: StandardMaterial3D
var _slow_fx: MeshInstance3D
var _sparks: GPUParticles3D
var _creak_t := 0.0
var _dir_sign := 1.0


func _ready() -> void:
	add_to_group("violin_target")
	_clock = phase
	swing_dir = Vector3(swing_dir.x, 0, swing_dir.z).normalized()
	var vine_mat := CK.mat("bark", Color(0.28, 0.32, 0.18))
	_vines = Node3D.new()
	add_child(_vines)
	# two twisted vines from the pivot down to the seat, with leaves and moss
	var b := FL.Buf.new()
	for side: float in [-1.0, 1.0]:
		var pts: Array[Vector3] = []
		var perp := swing_dir.cross(Vector3.UP).normalized() * 0.55 * side
		for i in 13:
			var t := float(i) / 12.0
			pts.append(perp * t + Vector3(sin(t * 18.0 + side) * 0.05, -length * t, cos(t * 15.0) * 0.05))
		CK.tube_into(b, pts, CK.taper(pts.size(), 0.09, 0.06), 6)
	_vine_mesh = ML.mesh_instance(b.to_mesh(), vine_mat)
	_vines.add_child(_vine_mesh)
	var leaf_mat := FL.leaf_material("willow", 6.0, {"sway": 0.0})
	for k in 6:
		var lf := ML.mesh_instance(FL.cluster(700 + k, 8, FL.CELL_WILLOW, 0.6, 0.4), leaf_mat, false)
		lf.position = Vector3(0, -length * randf_range(0.1, 0.8), 0)
		lf.scale = Vector3.ONE * 0.5
		_vines.add_child(lf)
	var moss := ML.mesh_instance(SP.moss_strands(int(phase * 100.0) + 3, 4, 1.2), SP.moss_material(), false)
	moss.position = Vector3(0, -length + 0.2, 0)
	_vines.add_child(moss)
	# the seat: a disc of woven roots
	_plat = AnimatableBody3D.new()
	_plat.add_to_group("puzzle_ground")
	_plat.sync_to_physics = true
	_plat.collision_layer = 1
	_plat.collision_mask = 0
	_plat.top_level = true
	add_child(_plat)
	var weave := CK.mat("bark", Color(0.36, 0.3, 0.2))
	_plat.add_child(_mi(ML.cylinder(0.95, 0.85, 0.22, 14), weave, Vector3(0, -0.11, 0)))
	_plat.add_child(_mi(ML.torus(0.82, 0.98), CK.mat("bark", Color(0.3, 0.26, 0.16)), Vector3(0, -0.02, 0)))
	for k in 5:
		var a := float(k) / 5.0 * TAU
		var knot := _mi(ML.lumpy_blob(0.14, 900 + k, 0.3, 5, 8, 1.0), weave, Vector3(cos(a) * 0.9, -0.12, sin(a) * 0.9))
		_plat.add_child(knot)
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 1.0
	cyl.height = 0.4
	cs.shape = cyl
	cs.position.y = -0.18
	_plat.add_child(cs)
	_slow_mat = ML.emissive(Color(1.0, 0.62, 0.78), 2.0, true)
	_slow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_slow_fx = _mi(ML.torus(1.15, 1.25), _slow_mat, Vector3(0, -0.05, 0))
	_slow_fx.visible = false
	_plat.add_child(_slow_fx)
	_sparks = FX.sparkles(Color(1.0, 0.7, 0.85), 0.9, 10)
	_sparks.emitting = false
	_plat.add_child(_sparks)
	_pose()


func _mi(mesh: Mesh, mat: Material, pos: Vector3) -> MeshInstance3D:
	var m := ML.mesh_instance(mesh, mat)
	m.position = pos
	return m


func get_target_point() -> Vector3:
	return _plat.global_position + Vector3(0, 0.2, 0)


func on_violin(_n: int, _delta: float, _pos: Vector3) -> void:
	if _slow <= 0.0:
		Audio.play_at("freeze", _plat.global_position, -5.0, 0.9)
	_slow = 2.5


func _physics_process(delta: float) -> void:
	_slow = maxf(_slow - delta, 0.0)
	var k := SLOW_K if _slow > 0.0 else 1.0
	_clock += delta * k
	var prev := _angle
	_angle = amplitude * sin(_clock * TAU / period)
	_pose()
	_slow_fx.visible = _slow > 0.0
	_slow_mat.albedo_color.a = clampf(_slow, 0.0, 1.0) * 0.7
	_slow_fx.rotation.y += delta
	_sparks.emitting = _slow > 0.0
	# a creak at each end of the swing
	_creak_t -= delta
	var sgn := signf(_angle - prev)
	if sgn != 0.0 and sgn != _dir_sign:
		_dir_sign = sgn
		if _creak_t <= 0.0:
			_creak_t = 0.6
			Audio.play_at("snap", _plat.global_position, -16.0, 0.5)


func _pose() -> void:
	var axis := swing_dir.cross(Vector3.UP).normalized()
	var rot := Basis(axis, -_angle)
	_vines.transform = Transform3D(rot, Vector3.ZERO)
	var seat := global_position + rot * Vector3(0, -length, 0)
	# the seat tilts only a little with the swing, so it's standable
	_plat.global_transform = Transform3D(Basis(axis, -_angle * 0.35), seat)
