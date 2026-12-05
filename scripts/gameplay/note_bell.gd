extends Node3D
## The bell arch on the knoll near the Traveler's Rest: the first thing the
## player plays a note at. Ringing it wakes the sleeping buds nearby.

const ML := preload("res://scripts/world/mesh_lib.gd")
const FL := preload("res://scripts/world/flora.gd")
const FX := preload("res://scripts/gameplay/fx.gd")

var _bell_pivot: Node3D
var _swing := 0.0
var _swing_v := 0.0
var _rung_once := false
var _cd := 0.0


func _ready() -> void:
	add_to_group("note_target")
	var stone := ML.rock_mat(0.55, Color(0.56, 0.55, 0.5))
	var wood := ML.std(Color(0.32, 0.22, 0.15), 0.9)
	var bronze := ML.std(Color(0.74, 0.55, 0.26), 0.32, 0.85)

	for x in [-2.4, 2.4]:
		_static_box(Vector3(1.0, 5.2, 1.0), Vector3(x, 2.6, 0), stone)
		_box(Vector3(1.3, 0.4, 1.3), Vector3(x, 0.2, 0), stone)
		_box(Vector3(1.25, 0.35, 1.25), Vector3(x, 5.3, 0), stone)
	_box(Vector3(6.4, 0.55, 1.0), Vector3(0, 5.7, 0), wood)
	var roof := PrismMesh.new()
	roof.size = Vector3(7.0, 0.9, 1.8)
	var roof_mi := ML.mesh_instance(roof, ML.rock_mat(0.7, Color(0.45, 0.35, 0.3)))
	roof_mi.position = Vector3(0, 6.42, 0)
	add_child(roof_mi)
	# ivy draping over the arch
	for i in 7:
		var leaf := ML.mesh_instance(FL.cluster(1200 + i, 16, FL.CELL_BROAD, 0.7, 0.7), FL.leaf_material("shrub", 1.0, {"sway": 0.0, "leaf_color": Color(0.32, 0.52, 0.22)}))
		leaf.scale = Vector3.ONE * 0.55
		var t := float(i) / 6.0
		leaf.position = Vector3(lerpf(-2.9, 2.9, t), 5.9 - absf(sin(t * PI * 2.0)) * 0.6, 0.35)
		add_child(leaf)

	_bell_pivot = Node3D.new()
	_bell_pivot.position = Vector3(0, 5.4, 0)
	add_child(_bell_pivot)
	var rope := ML.mesh_instance(ML.cylinder(0.04, 0.04, 0.35, 6), wood)
	rope.position = Vector3(0, -0.15, 0)
	_bell_pivot.add_child(rope)
	var cap := ML.mesh_instance(ML.sphere(0.34, 16, 8), bronze)
	cap.position = Vector3(0, -0.5, 0)
	_bell_pivot.add_child(cap)
	var body := ML.mesh_instance(ML.cylinder(0.34, 0.62, 0.85, 20), bronze)
	body.position = Vector3(0, -0.85, 0)
	_bell_pivot.add_child(body)
	var lip := ML.mesh_instance(ML.torus(0.56, 0.68), bronze)
	lip.position = Vector3(0, -1.27, 0)
	_bell_pivot.add_child(lip)
	var clapper := ML.mesh_instance(ML.sphere(0.12, 10, 6), wood)
	clapper.position = Vector3(0, -1.3, 0)
	_bell_pivot.add_child(clapper)

	var area := Area3D.new()
	area.collision_layer = 8
	area.collision_mask = 0
	area.monitoring = false
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = 1.0
	cs.shape = sh
	cs.position = Vector3(0, -0.85, 0)
	area.add_child(cs)
	_bell_pivot.add_child(area)
	# a projectile walks up the tree for on_note_hit: Area -> pivot -> this bell


func _box(size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := ML.mesh_instance(ML.box(size), mat)
	mi.position = pos
	add_child(mi)
	return mi


func _static_box(size: Vector3, pos: Vector3, mat: Material) -> void:
	var mi := _box(size, pos, mat)
	var b := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	b.add_child(cs)
	mi.add_child(b)


func get_target_point() -> Vector3:
	return _bell_pivot.to_global(Vector3(0, -0.85, 0))


func _process(delta: float) -> void:
	_cd = maxf(_cd - delta, 0.0)
	# damped pendulum
	_swing_v += -_swing * 18.0 * delta
	_swing_v *= 1.0 - 1.6 * delta
	_swing += _swing_v * delta
	_bell_pivot.rotation.x = _swing


func on_note_hit(n: int, _pos: Vector3) -> void:
	_swing_v += 2.4
	if _cd > 0.0:
		return
	_cd = 0.6
	Audio.play_at("bell", global_position + Vector3(0, 4.5, 0), 4.0, 1.0 + n * 0.03)
	FX.burst(get_parent(), global_position + Vector3(0, 4.5, 0), Color(1.0, 0.85, 0.5), 30, 5.0)
	# the chime wakes the buds nearby
	for f in get_tree().get_nodes_in_group("bloom_flower"):
		if (f as Node3D).global_position.distance_to(global_position) < 26.0:
			f.call("wake")
			f.call("hint_pulse")
	if not _rung_once:
		_rung_once = true
		GameState.show_message("The bell's chime rolls across the knoll...\nThe sleeping buds stir awake. They answer to C - but they won't stay open for long.\nBloom one, climb on, and bloom the next from up there.", 7.0)
