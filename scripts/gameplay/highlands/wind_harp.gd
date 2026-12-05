extends Node3D
## A great wind harp on a turntable at a cliff's edge. Each of its strings
## is tuned to a note and points the harp's wind stream a different way.
## Pluck one of its notes nearby to turn it; then step into the stream and
## ride the current. Set `bearings` = [[note, target_global], ...] first.
## While F# is still lost, the harp's idle hum ends on a sour F.

const ML := preload("res://scripts/world/mesh_lib.gd")
const FX := preload("res://scripts/gameplay/fx.gd")
const SP := preload("res://scripts/gameplay/highlands/sky_props.gd")

const SPEED := 14.0

var bearings: Array = []
var current := 0
var mouth_height := 1.5
## How far beyond the harp (toward the target) the catchable stream begins.
var mouth_offset := 3.4

var _turn: Node3D
var _stream: Node3D
var _tube: MeshInstance3D
var _flow_mat: ShaderMaterial
var _area: Area3D
var _area_shape: CollisionShape3D
var _particles: GPUParticles3D
var _flow_dir := Vector3.FORWARD
var _flow_len := 10.0
var _labels: Array[Label3D] = []
var _string_meshes: Array = []
var _hum_t := 4.0
var _snd: AudioStreamPlayer3D
var _hint_cd := 0.0


func _ready() -> void:
	add_to_group("harp_target")
	add_to_group("interactable")
	set_meta("harp_range", 13.0)
	_hum_t = randf_range(3.0, 7.0)
	var marble := SP.marble()
	# base and turntable
	var base := ML.mesh_instance(ML.cylinder(2.4, 2.7, 0.6, 32), marble)
	base.position = Vector3(0, 0.3, 0)
	add_child(base)
	var ring := ML.mesh_instance(ML.torus(2.2, 2.4), SP.gold())
	ring.position = Vector3(0, 0.62, 0)
	add_child(ring)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 2.6
	cyl.height = 0.6
	cs.shape = cyl
	cs.position = Vector3(0, 0.3, 0)
	body.add_child(cs)
	add_child(body)

	_turn = Node3D.new()
	_turn.position = Vector3(0, 0.6, 0)
	add_child(_turn)
	var cols: Array = []
	for b in bearings:
		cols.append(GameState.NOTE_COLORS[b[0]])
	var strings: Array = []
	var harp := SP.harp(8.5, bearings.size(), cols, strings, ML.std(Color(0.88, 0.86, 0.8), 0.6))
	harp.rotation.y = PI * 0.5   # strings face the stream direction (-Z)
	_turn.add_child(harp)
	_string_meshes = strings
	for k in bearings.size():
		var note: int = bearings[k][0]
		var l := FX.label(GameState.NOTE_NAMES[note], GameState.NOTE_COLORS[note].lightened(0.3), 110, 0.007)
		var spread := 1.1 * (bearings.size() - 1)
		l.position = Vector3(-spread * 0.5 + k * 1.1, 6.0, 0.3)
		_turn.add_child(l)
		_labels.append(l)
	# string collision so the player can't walk through the frame
	var hb := StaticBody3D.new()
	var hcs := CollisionShape3D.new()
	var hbs := BoxShape3D.new()
	hbs.size = Vector3(0.8, 4.6, 2.6)
	hcs.shape = hbs
	hcs.position = Vector3(0, 2.3, 0)
	hb.add_child(hcs)
	_turn.add_child(hb)

	# the wind stream (in world space, rebuilt whenever the harp turns)
	_stream = Node3D.new()
	add_child(_stream)
	_flow_mat = ML.shader_mat("res://shaders/flow.gdshader", {"active": 0.0})
	_tube = ML.mesh_instance(ML.tube(1.0, 1.5, 18, 16), _flow_mat, false)
	_stream.add_child(_tube)
	_area = Area3D.new()
	_area.collision_layer = 0
	_area.collision_mask = 2
	_area.monitorable = false
	_area_shape = CollisionShape3D.new()
	_area_shape.shape = CylinderShape3D.new()
	_area.add_child(_area_shape)
	_stream.add_child(_area)
	_particles = _make_particles()
	_stream.add_child(_particles)
	_snd = Audio.make_loop_player("wind_loop", -2.0)
	_snd.max_distance = 45.0
	_stream.add_child(_snd)
	_stream.top_level = true
	call_deferred("_aim", current, true)


func _make_particles() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = 90
	p.lifetime = 2.2
	p.local_coords = true
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 1.3
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 4.0
	pm.initial_velocity_min = SPEED * 0.8
	pm.initial_velocity_max = SPEED * 1.1
	pm.gravity = Vector3.ZERO
	pm.scale_min = 0.6
	pm.scale_max = 1.4
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.2, 0.8, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.8), Color(1, 1, 1, 0.6), Color(1, 1, 1, 0)])
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_ramp = gt
	p.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(0.12, 0.5)
	quad.material = FX.glow_quad_material(Color(0.8, 1.0, 0.96), 1.6)
	p.draw_pass_1 = quad
	p.visibility_aabb = AABB(Vector3(-6, -2, -6), Vector3(12, 70, 12))
	return p


## Points the harp and its stream at bearing k.
func _aim(k: int, instant: bool) -> void:
	current = k
	var target: Vector3 = bearings[k][1]
	var flat := target - global_position
	flat.y = 0.0
	var yaw := atan2(-flat.x, -flat.z)
	var tw := create_tween()
	if instant:
		_turn.rotation.y = yaw
	else:
		_flow_mat.set_shader_parameter("active", 0.0)
		_particles.emitting = false
		_area.monitoring = false
		tw.tween_property(_turn, "rotation:y", _turn.rotation.y + wrapf(yaw - _turn.rotation.y, -PI, PI), 1.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		Audio.play_at("lift", global_position, -2.0, 1.2)
	tw.tween_callback(_build_stream.bind(target))
	for i in _labels.size():
		_labels[i].modulate.a = 1.0 if i == k else 0.45


func _build_stream(target: Vector3) -> void:
	var start := global_position + Vector3(0, mouth_height, 0)
	var flat := Vector3(target.x - start.x, 0, target.z - start.z).normalized()
	start += flat * mouth_offset
	var d := target - start
	_flow_len = d.length()
	_flow_dir = d.normalized()
	var basis := ML.up_to(_flow_dir)
	_stream.global_transform = Transform3D(basis, start)
	_tube.scale = Vector3(1, _flow_len, 1)
	var cyl := _area_shape.shape as CylinderShape3D
	cyl.radius = 2.1
	cyl.height = maxf(_flow_len - 2.5, 1.0)
	_area_shape.position = Vector3(0, cyl.height * 0.5, 0)
	_particles.lifetime = _flow_len / SPEED
	_particles.visibility_aabb = AABB(Vector3(-4, -2, -4), Vector3(8, _flow_len + 4, 8))
	_particles.emitting = true
	_area.monitoring = true
	_snd.position = Vector3(0, _flow_len * 0.3, 0)
	var tw := create_tween()
	tw.tween_method(func(v: float) -> void: _flow_mat.set_shader_parameter("active", v), 0.0, 1.0, 0.8)


func _physics_process(delta: float) -> void:
	_hint_cd = maxf(_hint_cd - delta, 0.0)
	if _area.monitoring:
		for b in _area.get_overlapping_bodies():
			if b.is_in_group("player") and b.has_method("apply_flow"):
				# carried along the stream, easing off near its end so riders
				# land on the island instead of sailing past it
				var body_c: Vector3 = b.global_position + Vector3(0, 0.9, 0)
				var along := (body_c - _stream.global_position).dot(_flow_dir)
				var ease_k := clampf((_flow_len - along) / 7.0, 0.3, 1.0)
				# draw riders toward the stream's centre line so they arrive on top
				var axis_pt := _stream.global_position + _flow_dir * along
				var centre := (axis_pt - body_c) * 3.0
				b.call("apply_flow", _flow_dir * SPEED * ease_k + centre + Vector3(0, 0.4, 0))
	_hum_t -= delta
	if _hum_t <= 0.0:
		_hum_t = randf_range(8.0, 12.0)
		_hum()


## The harp hums its strings to itself, ending on F# - or, while F# is
## lost, on a sour F that drifts away toward where the missing note waits.
func _hum() -> void:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null or player.global_position.distance_to(global_position) > 60.0 or not GameState.in_game:
		return
	var notes: Array = []
	for b in bearings:
		notes.append(b[0])
	var sharp := GameState.has_note(7)
	notes.append(7 if sharp else 3)
	var top := global_position + Vector3(0, 5.0, 0)
	for k in notes.size():
		var n: int = notes[k]
		get_tree().create_timer(0.42 * k).timeout.connect(func() -> void:
			Audio.play_harp_at(n, top, -4.0, -1)
			if n == 3:
				get_tree().call_group("highlands", "sour_clue", top)
		)


func get_harp_point() -> Vector3:
	return global_position + Vector3(0, 2.5, 0)


func get_prompt() -> String:
	return "Read the wind harp's plaque"


func get_interact_point() -> Vector3:
	return global_position + Vector3(0, 1.0, 0)


func interact() -> void:
	var parts: Array[String] = []
	for b in bearings:
		parts.append(GameState.NOTE_NAMES[b[0]])
	GameState.show_message("\"Each string, a road of wind.\"\nPluck %s on the harp to turn it, then step into the current and ride it." % ", ".join(parts), 5.5)


func on_harp(note: int, _origin: Vector3, sweep: bool) -> void:
	if sweep:
		for s in _string_meshes:
			FX.burst(get_parent(), (s as Node3D).global_position, Color(0.8, 1.0, 0.95), 6, 2.0)
		return
	for k in bearings.size():
		if bearings[k][0] == note:
			if k != current:
				_aim(k, false)
				FX.burst(get_parent(), global_position + Vector3(0, 4.0, 0), GameState.NOTE_COLORS[note], 24, 4.0)
			return
	if _hint_cd <= 0.0:
		_hint_cd = 4.0
		var parts: Array[String] = []
		for b in bearings:
			parts.append(GameState.NOTE_NAMES[b[0]])
		GameState.show_message("This wind harp is strung only with %s." % ", ".join(parts), 2.5)
