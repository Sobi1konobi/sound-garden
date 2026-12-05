extends AnimatableBody3D
## A raft of lashed reeds and old planks floating in the Titan's pool. It
## holds you for a couple of seconds, then the black water creeps over it
## and it sinks right under. The violin's beam slows time around it, so it
## sinks at a crawl while you bow (and a little after). Left alone, it
## bobs back up.

const ML := preload("res://scripts/world/mesh_lib.gd")
const FX := preload("res://scripts/gameplay/fx.gd")
const SP := preload("res://scripts/world/swamp_props.gd")
const CK := preload("res://scripts/gameplay/creature_kit.gd")

const SINK_TIME := 2.2      # seconds from dry to under, unslowed
const SLOW_K := 0.15

var water_y := 0.0
var size := Vector2(2.4, 2.0)
var drift := 0.6            # metres it wanders about its spot

var _rest := Vector3.ZERO
var _sink := 0.0            # 0 dry .. 1 under
var _slow := 0.0
var _t := 0.0
var _seed := 0.0
var _player: Node3D
var _vis: Node3D
var _cs: CollisionShape3D
var _slow_mat: StandardMaterial3D
var _slow_fx: MeshInstance3D
var _sparks: GPUParticles3D
var _drip_t := 0.0
var _under_t := 0.0


func _ready() -> void:
	add_to_group("puzzle_ground")
	add_to_group("violin_target")
	sync_to_physics = true
	collision_layer = 1
	collision_mask = 0
	_player = get_tree().get_first_node_in_group("player") as Node3D
	_seed = position.x * 0.37 + position.z * 0.19
	_vis = Node3D.new()
	add_child(_vis)
	var reed := ML.std(Color(0.55, 0.5, 0.3), 0.9)
	var reed_dark := ML.std(Color(0.42, 0.38, 0.22), 0.95)
	# bundles of reeds side by side, lashed with rope, a couple of planks across
	var n := int(size.x / 0.32)
	for k in n:
		var x := -size.x * 0.5 + (k + 0.5) * size.x / n
		var b := ML.mesh_instance(ML.cylinder(0.16, 0.16, size.y, 7), reed if k % 2 == 0 else reed_dark)
		b.rotation.x = PI * 0.5
		b.position = Vector3(x, 0.0, 0)
		_vis.add_child(b)
	var rope := SP.rope()
	for z: float in [-size.y * 0.35, size.y * 0.35]:
		var r := ML.mesh_instance(ML.box(Vector3(size.x + 0.05, 0.36, 0.06)), rope)
		r.position = Vector3(0, 0, z)
		_vis.add_child(r)
	var plank := SP.wood(Vector3.RIGHT, Vector3.FORWARD, 0.0, 1)
	for k in 2:
		var p := ML.mesh_instance(ML.box(Vector3(size.x * 0.9, 0.06, 0.34)), plank)
		p.position = Vector3(0, 0.19, (k - 0.5) * size.y * 0.4)
		p.rotation.y = (k - 0.5) * 0.18
		_vis.add_child(p)
	_slow_mat = ML.emissive(Color(1.0, 0.62, 0.78), 2.0, true)
	_slow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_slow_fx = ML.mesh_instance(ML.torus(maxf(size.x, size.y) * 0.62, maxf(size.x, size.y) * 0.7), _slow_mat, false)
	_slow_fx.visible = false
	_vis.add_child(_slow_fx)
	_sparks = FX.sparkles(Color(1.0, 0.7, 0.85), size.x * 0.5, 12)
	_sparks.emitting = false
	_vis.add_child(_sparks)
	_cs = CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(size.x, 0.5, size.y)
	_cs.shape = box
	_cs.position.y = -0.03
	add_child(_cs)
	_rest = Vector3(position.x, water_y, position.z)


func get_target_point() -> Vector3:
	return global_position + Vector3(0, 0.3, 0)


func on_violin(_n: int, _delta: float, _pos: Vector3) -> void:
	if _slow <= 0.0:
		Audio.play_at("freeze", global_position, -5.0, 1.0)
	_slow = 2.0


func _physics_process(delta: float) -> void:
	if _player == null:
		_player = get_tree().get_first_node_in_group("player") as Node3D
	_t += delta
	_slow = maxf(_slow - delta, 0.0)
	var k := SLOW_K if _slow > 0.0 else 1.0
	var on := _player_on()
	if on:
		_sink = minf(_sink + delta * k / SINK_TIME, 1.0)
		_drip_t -= delta
		if _drip_t <= 0.0:
			_drip_t = 0.35
			FX.shock_ring(get_parent(), Vector3(global_position.x, water_y + 0.03, global_position.z), Color(0.6, 0.65, 0.55), maxf(size.x, size.y) * 0.8, 0.6, Vector3.UP, 0.3)
	elif _sink >= 1.0:
		_under_t += delta
		if _under_t > 2.0:
			_sink = maxf(_sink - delta * 0.5, 0.0)
	else:
		_under_t = 0.0
		_sink = maxf(_sink - delta * 0.5, 0.0)
	if _sink <= 0.0:
		_under_t = 0.0
	var wander := Vector3(sin(_t * 0.23 + _seed) * drift, 0, cos(_t * 0.19 + _seed * 1.3) * drift)
	var y := water_y + 0.12 - _sink * 0.9 + sin(_t * 1.3 + _seed) * 0.03
	var tilt := Basis(Vector3.FORWARD, sin(_t * 0.8 + _seed) * 0.03).rotated(Vector3.UP, _seed + sin(_t * 0.1) * 0.2)
	global_transform = Transform3D(tilt, _rest + wander + Vector3(0, y - water_y, 0))
	_cs.disabled = _sink >= 0.95
	_slow_fx.visible = _slow > 0.0
	_slow_mat.albedo_color.a = clampf(_slow, 0.0, 1.0) * 0.7
	_slow_fx.rotation.y += delta * 0.6
	_sparks.emitting = _slow > 0.0


func _player_on() -> bool:
	if _player == null or _cs.disabled or not bool(_player.call("is_on_floor")):
		return false
	var local := global_transform.affine_inverse() * _player.global_position
	return absf(local.x) < size.x * 0.5 + 0.3 and absf(local.z) < size.y * 0.5 + 0.3 and local.y > -0.3 and local.y < 1.2
