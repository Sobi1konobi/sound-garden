extends AnimatableBody3D
## A great bubble of marsh gas, swelling up out of a vent on the Rot Spire
## and rising slowly into the sky. Touch one and it bursts in your face
## (toxic: it stings). Rest the violin's beam on it and time stills around
## it: it hangs where it is, its skin firm enough to stand on, for a few
## seconds; then it trembles and drifts on (or bursts, if you're on it).

const ML := preload("res://scripts/world/mesh_lib.gd")
const FX := preload("res://scripts/gameplay/fx.gd")
const Pool := preload("res://scripts/gameplay/swamp/hazard_pool.gd")

const STILL_NEED := 0.4
const STILL_TIME := 5.5
const WARN_TIME := 0.9

var radius := 1.0
var rise := 1.6
var max_y := 26.0

var _still := 0.0
var _beam := 0.0
var _t := 0.0
var _grow := 0.0
var _popped := false
var _player: Node3D
var _mat: StandardMaterial3D
var _core_mat: StandardMaterial3D
var _vis: Node3D
var _cs: CollisionShape3D
var _sparks: GPUParticles3D
var _was_still := false
var _hit_cd := 0.0


func _ready() -> void:
	add_to_group("violin_target")
	add_to_group("puzzle_ground")
	add_to_group("toxic_bubble")
	collision_layer = 1
	collision_mask = 0
	_player = get_tree().get_first_node_in_group("player") as Node3D
	_vis = Node3D.new()
	add_child(_vis)
	_mat = StandardMaterial3D.new()
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.albedo_color = Color(0.55, 0.85, 0.25, 0.32)
	_mat.roughness = 0.05
	_mat.metallic = 0.3
	_mat.rim_enabled = true
	_mat.rim = 1.0
	_mat.rim_tint = 0.2
	_mat.emission_enabled = true
	_mat.emission = Color(0.4, 0.75, 0.15)
	_mat.emission_energy_multiplier = 0.6
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var skin := ML.mesh_instance(ML.sphere(radius, 24, 14), _mat, false)
	_vis.add_child(skin)
	# a sickly swirl of gas inside
	_core_mat = StandardMaterial3D.new()
	_core_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_core_mat.albedo_texture = FX.smoke_texture()
	_core_mat.albedo_color = Color(0.7, 1.0, 0.35, 0.35)
	_core_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	var core := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2.ONE * radius * 1.5
	core.mesh = q
	core.material_override = _core_mat
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_vis.add_child(core)
	# a highlight glint
	var glint := ML.mesh_instance(ML.sphere(radius * 0.16, 8, 6), ML.emissive(Color(1, 1, 0.9), 2.0, true), false)
	glint.position = Vector3(-radius * 0.45, radius * 0.55, -radius * 0.45)
	_vis.add_child(glint)
	_sparks = FX.sparkles(Color(1.0, 0.7, 0.85), radius, 16)
	_sparks.emitting = false
	_vis.add_child(_sparks)
	_cs = CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = radius * 0.92
	cyl.height = radius * 1.8
	_cs.shape = cyl
	_cs.disabled = true
	add_child(_cs)
	_vis.scale = Vector3.ONE * 0.05


func get_target_point() -> Vector3:
	return global_position


func is_still() -> bool:
	return _still > 0.0


func on_violin(_n: int, delta: float, _pos: Vector3) -> void:
	if _popped or _grow < 0.8:
		return
	_beam += delta
	if _beam >= STILL_NEED and _still < STILL_TIME - 0.3:
		if _still <= 0.0:
			Audio.play_at("freeze", global_position, -2.0, 1.35)
			FX.sparkle_burst(get_parent(), global_position, Color(1.0, 0.7, 0.85), 16, 2.0, 0.14)
			if not GameState.get_meta("hint_bubble", false):
				GameState.set_meta("hint_bubble", true)
				GameState.show_message("The bubble hangs, stilled in time - its skin is firm enough to stand on.", 3.5)
		_still = STILL_TIME


func on_violin_end() -> void:
	_beam = 0.0


func _physics_process(delta: float) -> void:
	if _player == null:
		_player = get_tree().get_first_node_in_group("player") as Node3D
	if _popped:
		return
	_t += delta
	_hit_cd = maxf(_hit_cd - delta, 0.0)
	_grow = minf(_grow + delta * 0.8, 1.0)
	var still := _still > 0.0
	if still:
		_still -= delta
		if _still <= 0.0:
			# time catches up with it
			if _player_on():
				_pop(false)
				return
	if not still:
		position.y += rise * delta * _grow
	var s := 0.05 + 0.95 * _grow
	var wob := 0.0 if still and _still > WARN_TIME else sin(_t * (5.0 if not still else 26.0)) * (0.04 if not still else 0.06)
	_vis.scale = Vector3(s * (1.0 + wob), s * (1.0 - wob), s * (1.0 + wob))
	_vis.rotation.y += delta * (0.5 if not still else 0.0)
	_cs.disabled = not still
	_sparks.emitting = still
	var k := 1.0 if still else 0.0
	_mat.albedo_color = Color(0.55, 0.85, 0.25, 0.32).lerp(Color(1.0, 0.68, 0.82, 0.5), k)
	_mat.emission = Color(0.4, 0.75, 0.15).lerp(Color(1.0, 0.5, 0.7), k)
	_core_mat.albedo_color.a = 0.35 if not still else 0.12
	if still != _was_still:
		_was_still = still
	if global_position.y > max_y:
		_pop(false)
		return
	# touching a drifting bubble bursts it in your face
	if not still and _player != null and _grow > 0.5:
		var d := _player.global_position + Vector3(0, 0.9, 0) - global_position
		if d.length() < radius * s + 0.55 and _hit_cd <= 0.0:
			_hit_cd = 1.0
			_player.call("take_hit", global_position, true)
			_pop(true)


func _player_on() -> bool:
	if _player == null:
		return false
	var d := _player.global_position - global_position
	return Vector2(d.x, d.z).length() < radius + 0.3 and d.y > 0.3 and d.y < radius + 1.4


func _pop(toxic: bool) -> void:
	_popped = true
	Audio.play_at("bubble", global_position, -8.0, 0.6)
	FX.burst(get_parent(), global_position, Color(0.6, 0.9, 0.3), 24, 4.0, 0.2)
	FX.smoke_puff(get_parent(), global_position, radius * 1.2, Color(0.6, 0.85, 0.3), 12)
	if toxic:
		var c := Pool.new()
		c.kind = "cloud"
		c.radius = 1.4
		c.life = 2.5
		c.position = global_position
		get_parent().add_child(c)
	queue_free()
