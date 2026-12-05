extends Node3D
## A bank of toxic fog lying over part of the swamp (the Whispering Fen).
## Breathing it stings every couple of seconds, unless the violin's fog
## shield is up; small pockets of clean air hang around the wisp-lanterns.
## Thick and yellow-green from outside, it swirls around you inside.

const ML := preload("res://scripts/world/mesh_lib.gd")
const FX := preload("res://scripts/gameplay/fx.gd")

var radius := 38.0
var height := 7.0
var tick := 2.5
## [Vector3 centre, radius] of clean air
var pockets: Array = []

var _player: Node3D
var _t := 0.0
var _inside_t := 0.0
var _vol: FogVolume
var _fog_mat: FogMaterial
var _swirl: GPUParticles3D
var _clearing := false
var _hinted := false
var _was_inside := false
var _pocket_fx: Array[Node3D] = []


func _ready() -> void:
	add_to_group("toxic_fog")
	_player = get_tree().get_first_node_in_group("player") as Node3D
	_vol = FogVolume.new()
	_vol.shape = RenderingServer.FOG_VOLUME_SHAPE_CYLINDER
	_vol.size = Vector3(radius * 2.0, height, radius * 2.0)
	_fog_mat = FogMaterial.new()
	_fog_mat.density = 0.12
	_fog_mat.albedo = Color(0.66, 0.74, 0.46)
	_fog_mat.emission = Color(0.05, 0.08, 0.01)
	_fog_mat.height_falloff = 0.35
	_fog_mat.edge_fade = 0.25
	_vol.material = _fog_mat
	_vol.position.y = height * 0.5 - 0.5
	add_child(_vol)
	# drifting curls of fog that follow the traveler while inside
	_swirl = GPUParticles3D.new()
	_swirl.amount = 70
	_swirl.lifetime = 5.0
	_swirl.local_coords = false
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(12, 1.6, 12)
	pm.direction = Vector3(1, 0.1, 0.4)
	pm.spread = 50.0
	pm.initial_velocity_min = 0.2
	pm.initial_velocity_max = 0.6
	pm.gravity = Vector3.ZERO
	pm.angle_max = 360.0
	pm.angular_velocity_min = -12.0
	pm.angular_velocity_max = 12.0
	pm.scale_min = 1.0
	pm.scale_max = 2.4
	pm.color_ramp = FX._ramp([[0.0, Color(1, 1, 1, 0)], [0.3, Color(1, 1, 1, 0.35)], [0.7, Color(1, 1, 1, 0.3)], [1.0, Color(1, 1, 1, 0)]])
	_swirl.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(3.2, 3.2)
	q.material = FX.smoke_material(Color(0.62, 0.78, 0.3))
	_swirl.draw_pass_1 = q
	_swirl.visibility_aabb = AABB(Vector3(-20, -5, -20), Vector3(40, 12, 40))
	_swirl.emitting = false
	add_child(_swirl)
	# clean-air pockets: a ring of pale light you can see through the murk
	for pk in pockets:
		var c: Vector3 = pk[0]
		var r: float = pk[1]
		var ring := ML.mesh_instance(ML.torus(r - 0.08, r), ML.emissive(Color(0.75, 0.95, 1.0), 1.2, true), false)
		ring.position = c + Vector3(0, 0.08, 0)
		ring.scale.y = 0.25
		add_child(ring)
		ring.global_position = c + Vector3(0, 0.08, 0)
		var clean := FogVolume.new()
		clean.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
		clean.size = Vector3(r * 2.2, 5.0, r * 2.2)
		var cm := FogMaterial.new()
		cm.density = -0.25
		clean.material = cm
		add_child(clean)
		clean.global_position = c + Vector3(0, 1.5, 0)
		_pocket_fx.append(ring)


func contains(p: Vector3) -> bool:
	if _clearing:
		return false
	var d := Vector2(p.x - global_position.x, p.z - global_position.z).length()
	return d < radius - 1.0 and p.y < global_position.y + height


func in_pocket(p: Vector3) -> bool:
	for pk in pockets:
		var c: Vector3 = pk[0]
		if Vector2(p.x - c.x, p.z - c.z).length() < float(pk[1]):
			return true
	return false


## The marsh is healed: the fog thins away.
func clear(time: float = 6.0) -> void:
	_clearing = true
	_swirl.emitting = false
	var tw := create_tween()
	tw.tween_property(_fog_mat, "density", 0.0, time)
	tw.parallel().tween_property(_fog_mat, "albedo", Color(0.8, 0.86, 0.8), time)
	for r in _pocket_fx:
		tw.parallel().tween_property(r, "transparency", 1.0, time)


func _process(delta: float) -> void:
	if _player == null:
		_player = get_tree().get_first_node_in_group("player") as Node3D
	_t += delta
	if _player == null or not is_instance_valid(_player):
		return
	var p := _player.global_position
	var inside := contains(p)
	if inside != _was_inside:
		_was_inside = inside
		_swirl.emitting = inside
		if inside and not _hinted:
			_hinted = true
			GameState.show_message("The fog is poison! Raise the fog shield (R with the violin),\nor catch your breath in the clean air around the wisp-lanterns.", 6.0)
	if inside:
		_swirl.global_position = p + Vector3(0, 0.8, 0)
	if not _clearing:
		_fog_mat.density = 0.12 + sin(_t * 0.4) * 0.02
	if not inside or in_pocket(p) or bool(_player.call("is_shielded")):
		_inside_t = minf(_inside_t, tick * 0.6)
		return
	_inside_t += delta
	if _inside_t >= tick:
		_inside_t = 0.0
		_player.call("take_hit", p, false, true)
		Audio.play_at("hiss", p, -4.0, 0.8)
		FX.smoke_puff(get_parent(), p + Vector3(0, 1.0, 0), 0.8, Color(0.6, 0.8, 0.3), 8)
