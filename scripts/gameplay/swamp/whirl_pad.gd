extends AnimatableBody3D
## A giant lily pad caught in the whirlpool around the Drift's islet. It
## circles the islet with the current; stand on it and, after a couple of
## seconds, it ships water and sinks under you. Still it with the violin's
## beam and it stops circling and stays afloat for a few seconds.

const ML := preload("res://scripts/world/mesh_lib.gd")
const FX := preload("res://scripts/gameplay/fx.gd")
const CK := preload("res://scripts/gameplay/creature_kit.gd")

const STILL_NEED := 0.4
const STILL_TIME := 5.0
const SINK_AFTER := 2.0

var centre := Vector3.ZERO     # the islet (world)
var orbit_r := 6.0
var angle := 0.0
var spin := 0.5                # rad/s
var radius := 1.15
var water_y := 0.0
var permanent := false

var _still := 0.0
var _beam := 0.0
var _stood := 0.0
var _sunk := 0.0               # 0 afloat .. 1 under
var _recover := 0.0
var _t := 0.0
var _player: Node3D
var _vis: Node3D
var _pad_mat: StandardMaterial3D
var _glow: MeshInstance3D
var _glow_mat: StandardMaterial3D
var _sparks: GPUParticles3D
var _cs: CollisionShape3D
var _flower: Node3D


func _ready() -> void:
	add_to_group("puzzle_ground")
	add_to_group("violin_target")
	collision_layer = 1
	collision_mask = 0
	_player = get_tree().get_first_node_in_group("player") as Node3D
	_vis = Node3D.new()
	add_child(_vis)
	# the pad: a broad disc with a notch, a raised rim and radiating veins
	_pad_mat = CK.mat("leaf", Color(0.26, 0.46, 0.18))
	var pad := _pad_mesh(radius)
	_vis.add_child(ML.mesh_instance(pad, _pad_mat))
	var vein := ML.std(Color(0.36, 0.56, 0.24), 0.6)
	for k in 9:
		var a := float(k) / 9.0 * TAU + 0.35
		var v := ML.mesh_instance(ML.box(Vector3(0.03, 0.012, radius * 0.9)), vein, false)
		v.position = Vector3(sin(a) * radius * 0.45, 0.06, cos(a) * radius * 0.45)
		v.rotation.y = a
		_vis.add_child(v)
	# a pale bloom on some of them
	_flower = Node3D.new()
	_flower.position = Vector3(radius * 0.45, 0.08, -radius * 0.2)
	_vis.add_child(_flower)
	var petal := CK.mat("petal", Color(1.0, 0.86, 0.92))
	for k in 8:
		var a2 := float(k) / 8.0 * TAU
		var p := ML.mesh_instance(CK.ellipsoid(0.07, 0.03, 0.17, 6, 8), petal, false)
		p.position = Vector3(sin(a2) * 0.12, 0.06, cos(a2) * 0.12)
		p.rotation = Vector3(-0.6, a2, 0)
		_flower.add_child(p)
	_flower.add_child(ML.mesh_instance(ML.sphere(0.06, 8, 6), CK.glow(Color(1.0, 0.85, 0.4), 1.5), false))
	_flower.visible = int(angle * 10.0) % 2 == 0
	_glow_mat = ML.emissive(Color(1.0, 0.62, 0.78), 2.5, true)
	_glow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_glow = ML.mesh_instance(ML.torus(radius * 1.05, radius * 1.18), _glow_mat, false)
	_glow.position.y = 0.06
	_glow.visible = false
	_vis.add_child(_glow)
	_sparks = FX.sparkles(Color(1.0, 0.7, 0.85), radius * 0.8, 14)
	_sparks.emitting = false
	_vis.add_child(_sparks)
	_cs = CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = radius
	cyl.height = 0.3
	_cs.shape = cyl
	_cs.position.y = -0.08
	add_child(_cs)
	_place()


## A lily pad mesh: a flat disc with a notch cut out and a little curl at the rim.
func _pad_mesh(r: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 28
	var notch := 0.35
	for k in segs + 1:
		var a := notch * 0.5 + float(k) / segs * (TAU - notch)
		var a2 := notch * 0.5 + float(k + 1) / segs * (TAU - notch)
		if k == segs:
			break
		var r1 := r * (1.0 + sin(a * 5.0) * 0.02)
		var r2 := r * (1.0 + sin(a2 * 5.0) * 0.02)
		var c := Vector3(0, 0.05, 0)
		var p1 := Vector3(sin(a) * r1, 0.0, cos(a) * r1)
		var p2 := Vector3(sin(a2) * r2, 0.0, cos(a2) * r2)
		var rim1 := p1 * 1.04 + Vector3(0, 0.08, 0)
		var rim2 := p2 * 1.04 + Vector3(0, 0.08, 0)
		st.set_normal(Vector3.UP)
		st.add_vertex(c)
		st.add_vertex(p2)
		st.add_vertex(p1)
		st.add_vertex(p1)
		st.add_vertex(p2)
		st.add_vertex(rim2)
		st.add_vertex(p1)
		st.add_vertex(rim2)
		st.add_vertex(rim1)
	st.generate_normals()
	return st.commit()


func get_target_point() -> Vector3:
	return global_position + Vector3(0, 0.2, 0)


func is_still() -> bool:
	return _still > 0.0 or permanent


func on_violin(_n: int, delta: float, _pos: Vector3) -> void:
	if permanent or _sunk > 0.5:
		return
	_beam += delta
	if _beam >= STILL_NEED and _still < STILL_TIME - 0.3:
		if _still <= 0.0:
			Audio.play_at("freeze", global_position, -3.0, 1.25)
			FX.sparkle_burst(get_parent(), global_position + Vector3(0, 0.3, 0), Color(1.0, 0.7, 0.85), 14, 1.6, 0.14)
		_still = STILL_TIME
		_stood = 0.0


func on_violin_end() -> void:
	_beam = 0.0


func make_permanent() -> void:
	permanent = true
	_sunk = 0.0
	_stood = 0.0


func _place() -> void:
	var p := centre + Vector3(cos(angle), 0, sin(angle)) * orbit_r
	p.y = water_y + 0.05 + sin(_t * 1.6 + angle) * 0.03 - _sunk * 0.9
	global_transform = Transform3D(Basis(Vector3.UP, -angle * 0.6 + _t * 0.15), p)
	_cs.disabled = _sunk > 0.45


func _physics_process(delta: float) -> void:
	if _player == null:
		_player = get_tree().get_first_node_in_group("player") as Node3D
	_t += delta
	var stilled := is_still()
	if _still > 0.0:
		_still = maxf(_still - delta, 0.0)
	if not stilled:
		angle += spin * delta
	var on := _player_on()
	if on and not stilled:
		_stood += delta
	elif not on:
		_stood = maxf(_stood - delta * 0.5, 0.0)
	# sinking: shudder, then go under; come back up a few seconds later
	if _stood > SINK_AFTER and _recover <= 0.0:
		_recover = 4.0
		Audio.play_at("gloop", global_position, -4.0, 1.2)
		FX.burst(get_parent(), global_position + Vector3(0, 0.1, 0), Color(0.6, 0.7, 0.55), 14, 2.0, 0.15)
	if _recover > 0.0:
		_recover -= delta
		_sunk = move_toward(_sunk, 1.0 if _recover > 1.2 else 0.0, delta * 1.6)
		if _recover <= 0.0:
			_stood = 0.0
	else:
		_sunk = move_toward(_sunk, 0.0, delta)
	var shudder := 0.0
	if _stood > SINK_AFTER * 0.5 and _recover <= 0.0 and not stilled:
		shudder = sin(_t * 40.0) * 0.06 * (_stood / SINK_AFTER)
	_vis.rotation.z = shudder
	_pad_mat.albedo_color = Color(0.26, 0.46, 0.18).lerp(Color(0.2, 0.3, 0.12), clampf(_stood / SINK_AFTER, 0.0, 1.0))
	_place()
	var still_k := 0.0 if permanent else clampf(_still / 1.2, 0.0, 1.0)
	if _still > 0.0 and _still < 1.2:
		still_k *= 0.5 + 0.5 * sin(_t * 18.0)
	_glow.visible = still_k > 0.01
	_glow_mat.albedo_color.a = 0.7 * still_k
	_sparks.emitting = _still > 0.0


func _player_on() -> bool:
	if _player == null or _cs.disabled or not bool(_player.call("is_on_floor")):
		return false
	var d := _player.global_position - global_position
	return Vector2(d.x, d.z).length() < radius + 0.35 and d.y > -0.2 and d.y < 1.2
