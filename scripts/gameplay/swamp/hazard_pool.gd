extends Node3D
## A short-lived hazard left on the ground or hanging in the air:
##   "toxic"  a bubbling green puddle: stings (1 Harmony) and slows
##   "mud"    a sticky mud puddle: slows you to a crawl, no damage
##   "cloud"  a hanging cloud of toxic gas: stings unless the fog shield is up
## It fades out when its time is up.

const ML := preload("res://scripts/world/mesh_lib.gd")
const FX := preload("res://scripts/gameplay/fx.gd")

var kind := "toxic"
var radius := 1.6
var life := 5.0

var _t := 0.0
var _hit_cd := 0.0
var _player: Node3D
var _mat: StandardMaterial3D
var _vis: Node3D


func _ready() -> void:
	_player = get_tree().get_first_node_in_group("player") as Node3D
	_vis = Node3D.new()
	add_child(_vis)
	match kind:
		"cloud":
			FX.smoke_puff(get_parent(), global_position, radius, Color(0.6, 0.85, 0.3), 16)
			var p := GPUParticles3D.new()
			p.amount = 26
			p.lifetime = 2.2
			var pm := ParticleProcessMaterial.new()
			pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
			pm.emission_sphere_radius = radius * 0.8
			pm.direction = Vector3(0, 1, 0)
			pm.spread = 180.0
			pm.initial_velocity_min = 0.1
			pm.initial_velocity_max = 0.4
			pm.gravity = Vector3(0, 0.1, 0)
			pm.scale_min = 0.8
			pm.scale_max = 1.6
			pm.angle_max = 360.0
			pm.color_ramp = FX._ramp([[0.0, Color(1, 1, 1, 0)], [0.25, Color(1, 1, 1, 0.5)], [1.0, Color(1, 1, 1, 0)]])
			p.process_material = pm
			var q := QuadMesh.new()
			q.size = Vector2.ONE * radius * 1.1
			q.material = FX.smoke_material(Color(0.55, 0.8, 0.25))
			p.draw_pass_1 = q
			_vis.add_child(p)
		_:
			_mat = StandardMaterial3D.new()
			_mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
			_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			_mat.roughness = 0.15
			if kind == "toxic":
				_mat.albedo_color = Color(0.45, 0.62, 0.12, 0.85)
				_mat.emission_enabled = true
				_mat.emission = Color(0.4, 0.7, 0.1)
				_mat.emission_energy_multiplier = 0.8
			else:
				_mat.albedo_color = Color(0.2, 0.14, 0.08, 0.95)
			var disc := ML.mesh_instance(ML.lumpy_blob(radius, randi() % 999, 0.25, 6, 14, 0.08), _mat, false)
			disc.position = Vector3(0, 0.02, 0)
			_vis.add_child(disc)
			if kind == "toxic":
				var b := FX.sparkles(Color(0.6, 1.0, 0.3), radius * 0.7, 10)
				_vis.add_child(b)
	_vis.scale = Vector3.ONE * 0.2
	create_tween().tween_property(_vis, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _process(delta: float) -> void:
	if _player == null:
		_player = get_tree().get_first_node_in_group("player") as Node3D
	_t += delta
	_hit_cd = maxf(_hit_cd - delta, 0.0)
	if _t > life:
		var k := clampf((_t - life) / 0.8, 0.0, 1.0)
		_vis.scale = Vector3.ONE * (1.0 - k)
		if k >= 1.0:
			queue_free()
		return
	if _player == null or not is_instance_valid(_player):
		return
	var d := _player.global_position - global_position
	var inside := false
	if kind == "cloud":
		inside = d.length() < radius + 0.3
	else:
		inside = Vector2(d.x, d.z).length() < radius * 0.9 and absf(d.y) < 0.8
	if not inside:
		return
	if kind == "mud":
		_player.call("apply_slow", 0.45, 0.4)
		return
	if kind == "toxic":
		_player.call("apply_slow", 0.7, 0.4)
	if _hit_cd <= 0.0:
		if kind == "cloud" and bool(_player.call("is_shielded")):
			return
		_hit_cd = 1.2
		_player.call("take_hit", global_position, false, kind == "cloud")
