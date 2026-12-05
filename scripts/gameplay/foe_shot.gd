extends Node3D
## A creature's projectile: a thorn dart, a gloom orb, a wisp's lullaby note.
## Flies straight or curls after the traveler, may wobble, stings on touch,
## and (if `poppable`) bursts when a note strikes it.

const ML := preload("res://scripts/world/mesh_lib.gd")
const FX := preload("res://scripts/gameplay/fx.gd")

var velocity := Vector3.ZERO
## How hard it turns toward the traveler (0 = straight).
var homing := 0.0
var speed := 6.0
var life := 4.0
var color := Color(1, 0.5, 0.4)
var radius := 0.18
var hit_radius := 0.55
var poppable := true
## "dart" (a thorn), "orb" (a soft ball of gloom) or "note" (a glowing music note).
var look := "orb"
## Side-to-side wobble (m) and how fast.
var wobble := 0.0
var wobble_rate := 4.0
var gravity := 0.0

var _t := 0.0
var _player: Node3D
var _vis: Node3D
var _side := Vector3.RIGHT
var _phase := 0.0


func _ready() -> void:
	if poppable:
		add_to_group("note_target")
	_phase = randf() * TAU
	_vis = Node3D.new()
	add_child(_vis)
	match look:
		"dart":
			var m := ML.mesh_instance(ML.cylinder(0.0, radius * 0.45, radius * 4.0, 8), ML.emissive(color, 1.2), false)
			m.rotation.x = -PI * 0.5
			_vis.add_child(m)
			var tail := ML.mesh_instance(ML.sphere(radius * 0.5, 8, 6), ML.emissive(color.darkened(0.3), 0.8), false)
			tail.position = Vector3(0, 0, radius * 1.8)
			_vis.add_child(tail)
		"note":
			var g := ML.mesh_instance(ML.note_glyph(radius * 4.0), ML.emissive(color, 3.0), false)
			_vis.add_child(g)
		_:
			var core := ML.mesh_instance(ML.sphere(radius, 14, 10), ML.emissive(color, 1.6), false)
			_vis.add_child(core)
			var halo := ML.mesh_instance(ML.sphere(radius * 1.7, 12, 8), _halo_mat(), false)
			_vis.add_child(halo)
	var sp := FX.sparkles(color, radius * 2.0, 8)
	add_child(sp)
	var area := Area3D.new()
	area.collision_layer = 8 if poppable else 0
	area.collision_mask = 0
	area.monitorable = poppable
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = maxf(radius * 2.0, 0.3)
	cs.shape = sh
	area.add_child(cs)
	add_child(area)
	if velocity.length() > 0.01:
		_side = velocity.cross(Vector3.UP).normalized()


func _halo_mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(color.r, color.g, color.b, 0.22)
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	return m


func get_target_point() -> Vector3:
	return global_position


func is_hostile() -> bool:
	return true


func on_note_hit(_n: int, _pos: Vector3) -> void:
	if poppable:
		_pop(true)


func _physics_process(delta: float) -> void:
	_t += delta
	life -= delta
	if _player == null:
		_player = get_tree().get_first_node_in_group("player") as Node3D
	if _player != null and homing > 0.0:
		var to := _player.global_position + Vector3(0, 1.0, 0) - global_position
		velocity = velocity.lerp(to.normalized() * speed, clampf(delta * homing, 0.0, 1.0))
	velocity.y -= gravity * delta
	var step := velocity * delta
	if wobble > 0.0:
		var w0 := sin((_t - delta) * wobble_rate + _phase)
		var w1 := sin(_t * wobble_rate + _phase)
		step += _side * (w1 - w0) * wobble
	global_position += step
	if velocity.length() > 0.1:
		var fwd := velocity.normalized()
		if absf(fwd.dot(Vector3.UP)) < 0.98:
			_vis.look_at(global_position + fwd, Vector3.UP)
	if look == "note":
		_vis.rotation.z = sin(_t * 5.0) * 0.3
	elif look == "orb":
		_vis.scale = Vector3.ONE * (1.0 + sin(_t * 9.0) * 0.12)
	if _player != null and GameState.in_game and _player.get("control_enabled") == true:
		if (_player.global_position + Vector3(0, 0.9, 0)).distance_to(global_position) < hit_radius + 0.35:
			_player.call("take_hit", global_position)
			_pop(false)
			return
	if life <= 0.0 or GameState.restored:
		_pop(false)
		return
	# breaks on the ground
	if _t > 0.15 and global_position.y < -5.0:
		_pop(false)


func _pop(by_note: bool) -> void:
	if is_queued_for_deletion():
		return
	FX.burst(get_parent(), global_position, color.lightened(0.2) if by_note else color.darkened(0.2), 12, 2.4, 0.16)
	if by_note:
		Audio.play_at("puff", global_position, -6.0, 1.5)
	queue_free()
