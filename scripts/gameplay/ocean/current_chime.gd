extends Node3D
## An ancient current chime of the Tidewind Shoals: a stone arch hung with
## long bronze tubes. Play the phrase carved over it and the tubes ring and
## spin, and the chime wakes a current: a rushing stream of bubbles that
## flows from the arch along `flow_dir`. The current carries the traveler
## along it, and it blows away the sand where it ends.

signal activated

const ML := preload("res://scripts/world/mesh_lib.gd")
const FX := preload("res://scripts/gameplay/fx.gd")
const SongLock := preload("res://scripts/gameplay/ocean/song_lock.gd")

var phrase: Array = [5, 6, 6]
## Optional trumpet pitch for each note of the phrase (see song_lock.gd).
var pitches: Array = []
var flow_dir := Vector3(1, 0, 0)      # world direction of the current
var flow_length := 40.0
var flow_rise := 0.0                  # metres it climbs along its length
var flow_speed := 11.0
var stone_mat: Material

var _active := false
var _tubes: Array[Node3D] = []
var _t := 0.0
var _stream: GPUParticles3D
var _area: Area3D
var _lock: Node3D
var _player: Node3D


func _ready() -> void:
	add_to_group("current_chime")
	var bronze := ML.std(Color(0.62, 0.48, 0.24), 0.35, 0.8)
	# the arch: two pillars and a lintel, crusted with growth
	for side in [-1.0, 1.0]:
		var pil := ML.mesh_instance(ML.cylinder(0.55, 0.75, 7.5, 10), stone_mat)
		pil.position = Vector3(side * 3.2, 3.75, 0)
		add_child(pil)
		ML.make_solid_convex(pil)
	var lintel := ML.mesh_instance(ML.box(Vector3(8.2, 1.0, 1.4)), stone_mat)
	lintel.position = Vector3(0, 7.8, 0)
	add_child(lintel)
	ML.make_solid_convex(lintel)
	var cap := ML.mesh_instance(ML.cylinder(0.2, 1.2, 1.0, 4), stone_mat)
	cap.position = Vector3(0, 8.8, 0)
	cap.rotation.y = PI * 0.25
	add_child(cap)
	# the chime tubes
	for k in 5:
		var piv := Node3D.new()
		piv.position = Vector3(-2.0 + k * 1.0, 7.2, 0)
		add_child(piv)
		var tlen := 2.6 + 0.5 * absf(2.0 - k)
		var tube := ML.mesh_instance(ML.cylinder(0.12, 0.12, tlen, 10), bronze)
		tube.position = Vector3(0, -tlen * 0.5, 0)
		piv.add_child(tube)
		var ring := ML.mesh_instance(ML.torus(0.1, 0.16), ML.emissive(Color(0.45, 0.95, 1.0), 0.6))
		ring.position = Vector3(0, -tlen + 0.1, 0)
		piv.add_child(ring)
		_tubes.append(piv)
	_lock = SongLock.new()
	_lock.set("phrase", phrase)
	_lock.set("pitches", pitches)
	_lock.set("show_height", 10.2)
	_lock.set("radius", 14.0)
	add_child(_lock)
	_lock.connect("solved", _activate)
	# the current (dormant)
	_area = Area3D.new()
	_area.collision_layer = 0
	_area.collision_mask = 2
	_area.monitoring = false
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(5.0, 5.0, flow_length)
	cs.shape = box
	_area.add_child(cs)
	add_child(_area)
	_stream = GPUParticles3D.new()
	_stream.amount = 260
	_stream.lifetime = flow_length / flow_speed
	_stream.local_coords = false
	_stream.emitting = false
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 1.6
	pm.spread = 4.0
	pm.initial_velocity_min = flow_speed * 0.9
	pm.initial_velocity_max = flow_speed * 1.1
	pm.gravity = Vector3.ZERO
	pm.scale_min = 0.5
	pm.scale_max = 1.3
	pm.color_ramp = FX._ramp([[0.0, Color(1, 1, 1, 0)], [0.1, Color(1, 1, 1, 0.9)], [0.85, Color(1, 1, 1, 0.6)], [1.0, Color(1, 1, 1, 0)]])
	_stream.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.16, 0.16)
	q.material = FX.glow_quad_material(Color(0.7, 0.95, 1.0), 1.1)
	_stream.draw_pass_1 = q
	_stream.visibility_aabb = AABB(Vector3(-60, -20, -60), Vector3(120, 40, 120))
	add_child(_stream)


func is_active() -> bool:
	return _active


func activate_now() -> void:
	if _active:
		return
	_lock.call("solve_now")


func _activate() -> void:
	if _active:
		return
	_active = true
	var dir := flow_dir.normalized()
	var mid := global_position + Vector3(0, 2.5, 0) + dir * flow_length * 0.5 + Vector3(0, flow_rise * 0.5, 0)
	var along := (dir * flow_length + Vector3(0, flow_rise, 0)).normalized()
	_area.global_transform = Transform3D(Basis.looking_at(along, Vector3.UP), mid)
	_area.monitoring = true
	_stream.global_transform = Transform3D(Basis.looking_at(along, Vector3.UP), global_position + Vector3(0, 2.5, 0))
	(_stream.process_material as ParticleProcessMaterial).direction = Vector3(0, 0, -1)
	_stream.emitting = true
	for k in 6:
		Audio.play_harp_at(int(phrase[k % phrase.size()]), global_position + Vector3(0, 6, 0), -4.0, 1)
	Audio.play_at("gust", global_position, 2.0, 0.7)
	FX.sparkle_burst(get_parent(), global_position + Vector3(0, 7, 0), Color(0.6, 0.95, 1.0), 40, 4.0, 0.16)
	activated.emit()


func _physics_process(delta: float) -> void:
	_t += delta
	var spin := 3.0 if _active else 0.4
	for k in _tubes.size():
		_tubes[k].rotation.z = sin(_t * (1.2 + k * 0.3) + k) * (0.22 if _active else 0.05)
		_tubes[k].rotation.y += delta * spin * (0.5 + k * 0.1)
	if not _active:
		return
	if _player == null:
		_player = get_tree().get_first_node_in_group("player") as Node3D
	if _player != null:
		for b in _area.get_overlapping_bodies():
			if b == _player:
				var along := (flow_dir.normalized() * flow_length + Vector3(0, flow_rise, 0)).normalized()
				_player.call("apply_flow", along * flow_speed + Vector3(0, 1.2, 0))
