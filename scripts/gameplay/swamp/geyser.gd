extends Node3D
## A gas geyser in the Gasworks' crust: a crusted, yellowed cone that
## gurgles, shudders and then blasts a column of scalding marsh gas into
## the air on its own rhythm. Caught in the blast you're stung and thrown.
## The violin's beam slows its time: while you bow on it (and a little
## after) its whole cycle crawls, so you can slip past.

const ML := preload("res://scripts/world/mesh_lib.gd")
const FX := preload("res://scripts/gameplay/fx.gd")
const CK := preload("res://scripts/gameplay/creature_kit.gd")

enum G { QUIET, RUMBLE, BLAST }

var quiet_time := 3.2
var blast_time := 1.6
var phase := 0.0
var height := 7.5
var radius := 1.3

var _s := G.QUIET
var _t := 0.0
var _clock := 0.0
var _slow := 0.0
var _player: Node3D
var _column: GPUParticles3D
var _steam: GPUParticles3D
var _bubbles: GPUParticles3D
var _light: OmniLight3D
var _mouth_mat: StandardMaterial3D
var _shroud: MeshInstance3D
var _shroud_mat: StandardMaterial3D
var _hit_cd := 0.0
var _slow_ring: MeshInstance3D
var _slow_mat: StandardMaterial3D


func _ready() -> void:
	add_to_group("violin_target")
	add_to_group("geyser")
	_player = get_tree().get_first_node_in_group("player") as Node3D
	_clock = phase
	# the crusted cone
	var crust := CK.mat("cap", Color(0.55, 0.52, 0.22))
	var cone := ML.mesh_instance(ML.cylinder(radius * 0.7, radius * 2.0, 0.9, 18), crust)
	cone.position.y = 0.3
	add_child(cone)
	var rim := ML.mesh_instance(ML.torus(radius * 0.55, radius * 0.85), CK.mat("cap", Color(0.7, 0.64, 0.25)))
	rim.position.y = 0.78
	add_child(rim)
	for k in 7:
		var a := float(k) / 7.0 * TAU + randf() * 0.4
		var lump := ML.mesh_instance(ML.lumpy_blob(randf_range(0.25, 0.45), randi() % 999, 0.35, 6, 10, 0.6), crust)
		lump.position = Vector3(cos(a) * radius * 1.5, 0.15, sin(a) * radius * 1.5)
		add_child(lump)
	_mouth_mat = CK.glow(Color(0.75, 0.95, 0.25), 1.0)
	var mouth := ML.mesh_instance(ML.cylinder(radius * 0.55, radius * 0.55, 0.05, 16), _mouth_mat, false)
	mouth.position.y = 0.76
	add_child(mouth)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = radius * 1.6
	cyl.height = 0.7
	cs.shape = cyl
	cs.position.y = 0.2
	body.add_child(cs)
	add_child(body)
	# the blast: a dense column and a wider billow of steam
	_column = _gas(Color(0.82, 0.95, 0.5), 120, 1.2, radius * 0.5, height / 1.2, 1.0)
	add_child(_column)
	_steam = _gas(Color(0.9, 0.95, 0.75), 40, 2.4, radius * 0.9, 2.2, 2.4)
	add_child(_steam)
	# gurgling bubbles in the mouth
	_bubbles = FX.sparkles(Color(0.7, 1.0, 0.3), radius * 0.4, 10)
	_bubbles.position.y = 0.9
	_bubbles.emitting = false
	add_child(_bubbles)
	# a sickly glow column you can see coming
	_shroud_mat = ML.emissive(Color(0.7, 0.95, 0.3), 1.5, true)
	_shroud_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_shroud_mat.albedo_color.a = 0.0
	_shroud = ML.mesh_instance(ML.cylinder(radius * 0.8, radius * 0.5, height, 14), _shroud_mat, false)
	_shroud.position.y = height * 0.5 + 0.8
	add_child(_shroud)
	_light = OmniLight3D.new()
	_light.light_color = Color(0.75, 1.0, 0.35)
	_light.light_energy = 0.0
	_light.omni_range = 9.0
	_light.position.y = 2.0
	add_child(_light)
	_slow_mat = ML.emissive(Color(1.0, 0.62, 0.78), 2.0, true)
	_slow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_slow_ring = ML.mesh_instance(ML.torus(radius * 1.9, radius * 2.05), _slow_mat, false)
	_slow_ring.position.y = 0.4
	_slow_ring.visible = false
	add_child(_slow_ring)


func _gas(col: Color, amount: int, life: float, r: float, up: float, size: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.emitting = false
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = r
	pm.direction = Vector3.UP
	pm.spread = 8.0
	pm.initial_velocity_min = up * 0.8
	pm.initial_velocity_max = up * 1.1
	pm.damping_min = 0.5
	pm.damping_max = 1.5
	pm.gravity = Vector3(0, -0.6, 0)
	pm.scale_min = 0.6
	pm.scale_max = 1.4
	pm.angle_max = 360.0
	pm.scale_curve = FX._curve_tex([Vector2(0.0, 0.3), Vector2(0.4, 0.75), Vector2(1.0, 1.0)])
	pm.color_ramp = FX._ramp([[0.0, Color(1, 1, 1, 0)], [0.1, Color(1, 1, 1, 0.55)], [1.0, Color(1, 1, 1, 0)]])
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2.ONE * size
	q.material = FX.smoke_material(col)
	p.draw_pass_1 = q
	p.position.y = 0.8
	p.visibility_aabb = AABB(Vector3(-4, -1, -4), Vector3(8, height + 4, 8))
	return p


func get_target_point() -> Vector3:
	return global_position + Vector3(0, 0.9, 0)


func is_blasting() -> bool:
	return _s == G.BLAST


func on_violin(_n: int, _delta: float, _pos: Vector3) -> void:
	if _slow <= 0.0:
		Audio.play_at("freeze", global_position, -6.0, 0.8)
	_slow = 3.0


func _process(delta: float) -> void:
	if _player == null:
		_player = get_tree().get_first_node_in_group("player") as Node3D
	_t += delta
	_hit_cd = maxf(_hit_cd - delta, 0.0)
	_slow = maxf(_slow - delta, 0.0)
	var k := 0.18 if _slow > 0.0 else 1.0
	_slow_ring.visible = _slow > 0.0
	_slow_mat.albedo_color.a = clampf(_slow, 0.0, 1.0) * 0.8
	_slow_ring.rotation.y += delta * 0.8
	_light.visible = _light.light_energy > 0.02
	var dt := delta * k
	_clock += dt
	_column.speed_scale = k
	_steam.speed_scale = k
	match _s:
		G.QUIET:
			_mouth_mat.emission_energy_multiplier = 0.6 + sin(_t * 2.0) * 0.2
			if _clock > quiet_time:
				_s = G.RUMBLE
				_clock = 0.0
				_bubbles.emitting = true
				Audio.play_at("gloop", global_position, -12.0, 0.6)
		G.RUMBLE:
			_mouth_mat.emission_energy_multiplier = 1.0 + _clock * 4.0
			_shroud_mat.albedo_color.a = _clock * 0.06
			if int(_clock * 8.0) != int((_clock - dt) * 8.0):
				FX.burst(get_parent(), global_position + Vector3(0, 0.9, 0), Color(0.7, 0.85, 0.3), 3, 1.5, 0.12)
			if _clock > 0.9:
				_s = G.BLAST
				_clock = 0.0
				_column.emitting = true
				_steam.emitting = true
				_bubbles.emitting = false
				Audio.play_at("geyser", global_position, -6.0, 0.9 + randf() * 0.2)
		G.BLAST:
			_mouth_mat.emission_energy_multiplier = 4.0
			_shroud_mat.albedo_color.a = 0.12 * (1.0 - _clock / blast_time)
			_light.light_energy = 2.5 * (1.0 - _clock / blast_time)
			_hurt()
			if _clock > blast_time:
				_s = G.QUIET
				_clock = 0.0
				_column.emitting = false
				_steam.emitting = false
				_light.light_energy = 0.0
				_shroud_mat.albedo_color.a = 0.0


func _hurt() -> void:
	if _player == null or _hit_cd > 0.0:
		return
	var d := _player.global_position - global_position
	if Vector2(d.x, d.z).length() < radius + 0.45 and d.y > -0.5 and d.y < height:
		_hit_cd = 1.2
		_player.call("take_hit", global_position - Vector3(0, 1, 0), true)
		var v: Vector3 = _player.get("velocity")
		v.y = 13.0
		_player.set("velocity", v)
