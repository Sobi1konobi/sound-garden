extends StaticBody3D
## A short-lived cushion of swirling wind summoned by the flute in mid-air.
## A spinning disc of air sits on top of a little funnel of wind streaks,
## with ribbons of breeze and a few leaves circling it. A band around the
## rim shows how long it has left; it dips when you land on it and, when
## its time is up, blows itself out in a puff of soft smoke.

const ML := preload("res://scripts/world/mesh_lib.gd")
const FX := preload("res://scripts/gameplay/fx.gd")

const LIFE := 3.2
const RADIUS := 1.45

var _t := 0.0
var _mat: ShaderMaterial
var _funnel_mat: ShaderMaterial
var _vis: Node3D
var _disc: MeshInstance3D
var _funnel: MeshInstance3D
var _ribbons: Node3D
var _leaves: Node3D
var _light: OmniLight3D
var _player: Node3D
var _dip := 0.0
var _pulse := 0.0
var _was_on := false
var _gone := false
var _puffed := false

const PUFF_AT := 0.28   # seconds before the end when the smoke billows out


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	add_to_group("wind_platform")
	collision_layer = 1
	collision_mask = 0
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 1.3
	cyl.height = 0.3
	cs.shape = cyl
	cs.position = Vector3(0, -0.15, 0)
	add_child(cs)

	_vis = Node3D.new()
	add_child(_vis)
	# the cushion: two discs of spun air, one slightly above the other
	_mat = ML.shader_mat("res://shaders/wind.gdshader")
	_disc = ML.mesh_instance(ML.disc(RADIUS + 0.15, 48), _mat, false)
	_disc.position = Vector3(0, -0.02, 0)
	_vis.add_child(_disc)
	var upper := ML.mesh_instance(ML.disc(RADIUS * 0.8, 40), _mat, false)
	upper.position = Vector3(0, 0.05, 0)
	upper.rotation.y = 1.3
	upper.scale = Vector3(-1, 1, 1)   # mirrored, so it seems to spin the other way
	_vis.add_child(upper)
	# a glowing lip around the edge
	var lip := ML.mesh_instance(ML.torus(RADIUS - 0.04, RADIUS + 0.04), ML.emissive(Color(0.75, 1.0, 0.95), 2.2, true), false)
	lip.scale = Vector3(1, 0.5, 1)
	_vis.add_child(lip)
	# the funnel of wind beneath it
	_funnel_mat = ML.shader_mat("res://shaders/wind_funnel.gdshader")
	_funnel = ML.mesh_instance(_funnel_mesh(RADIUS, 0.12, 2.0, 32, 8), _funnel_mat, false)
	_funnel.position = Vector3(0, -0.05, 0)
	_vis.add_child(_funnel)
	var inner_mat := ML.shader_mat("res://shaders/wind_funnel.gdshader", {"twist": -3.5, "speed": 2.4})
	var inner := ML.mesh_instance(_funnel_mesh(RADIUS * 0.7, 0.05, 1.4, 24, 6), inner_mat, false)
	inner.position = Vector3(0, -0.05, 0)
	_vis.add_child(inner)
	# ribbons of breeze circling the cushion
	_ribbons = Node3D.new()
	_vis.add_child(_ribbons)
	var ribbon_mat := StandardMaterial3D.new()
	ribbon_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ribbon_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	ribbon_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	ribbon_mat.vertex_color_use_as_albedo = true
	ribbon_mat.no_depth_test = false
	for k in 3:
		var rb := ML.mesh_instance(_ribbon_mesh(RADIUS + 0.25 + k * 0.12, 0.08 + k * 0.1, 2.2, float(k) * 2.1), ribbon_mat, false)
		_ribbons.add_child(rb)
	# leaves caught in the wind
	_leaves = Node3D.new()
	_vis.add_child(_leaves)
	var leaf_mat := ML.vertex_color_mat(0.6, true)
	var leaf_mesh := _leaf_mesh()
	for k in 7:
		var lf := ML.mesh_instance(leaf_mesh, leaf_mat, false)
		var a := float(k) / 7.0 * TAU
		var rr := randf_range(0.8, RADIUS + 0.3)
		lf.position = Vector3(cos(a) * rr, randf_range(-0.6, 0.4), sin(a) * rr)
		lf.rotation = Vector3(randf() * TAU, randf() * TAU, randf() * TAU)
		_leaves.add_child(lf)
	var swirl := FX.sparkles(Color(0.75, 1.0, 0.95), 1.0, 26)
	(swirl.process_material as ParticleProcessMaterial).initial_velocity_max = 0.8
	_ribbons.add_child(swirl)
	_light = OmniLight3D.new()
	_light.light_color = Color(0.65, 1.0, 0.95)
	_light.light_energy = 1.2
	_light.omni_range = 4.0
	_light.position = Vector3(0, 0.3, 0)
	add_child(_light)

	# it bursts into being
	_vis.scale = Vector3(0.15, 0.3, 0.15)
	var tw := create_tween()
	tw.tween_property(_vis, "scale", Vector3.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	FX.sparkle_burst(get_parent(), global_position, Color(0.75, 1.0, 0.95), 24, 3.0, 0.18)
	FX.sound_wave(get_parent(), global_position + Vector3(0, 0.05, 0), Color(0.7, 1.0, 0.95), 2.6, 0.5)


func _process(delta: float) -> void:
	if _gone:
		return
	_t += delta
	var remain := clampf(1.0 - _t / LIFE, 0.0, 1.0)
	_disc.rotation.y += delta * 2.5
	_funnel.rotation.y -= delta * 1.5
	_ribbons.rotation.y += delta * 2.2
	_leaves.rotation.y += delta * 3.0
	for lf in _leaves.get_children():
		(lf as Node3D).rotate_x(delta * 4.0)
		(lf as Node3D).position.y = sin(_t * 2.0 + (lf as Node3D).position.x) * 0.4 - 0.1
	# a dip and a flash when you land on it
	if _player == null:
		_player = get_tree().get_first_node_in_group("player") as Node3D
	var on := false
	if _player != null:
		var d := _player.global_position - global_position
		on = Vector2(d.x, d.z).length() < RADIUS and absf(d.y) < 0.35
	if on and not _was_on:
		_dip = 1.0
		_pulse = 1.0
		FX.sparkle_burst(get_parent(), global_position + Vector3(0, 0.1, 0), Color(0.8, 1.0, 0.95), 16, 2.5, 0.16)
	_was_on = on
	_dip = maxf(_dip - delta * 3.0, 0.0)
	_pulse = maxf(_pulse - delta * 3.0, 0.0)
	_vis.position.y = -sin(_dip * PI) * 0.12
	var fade := 1.0
	if _t > LIFE - 0.6:
		fade = clampf((LIFE - _t) / 0.6, 0.0, 1.0)
	if _t > LIFE - PUFF_AT:
		# dispersing: the cushion spreads and thins out inside the smoke
		var k := clampf((_t - (LIFE - PUFF_AT)) / PUFF_AT, 0.0, 1.0)
		_vis.scale = Vector3.ONE * lerpf(1.0, 1.35, k)
		_vis.position.y += k * 0.15
		fade *= 1.0 - k
	if not _puffed and _t >= LIFE - PUFF_AT:
		_puffed = true
		_blow_out()
	_mat.set_shader_parameter("remain", remain)
	_mat.set_shader_parameter("fade", fade)
	_mat.set_shader_parameter("pulse", _pulse)
	_funnel_mat.set_shader_parameter("fade", fade)
	_light.light_energy = (1.0 + _pulse * 1.5) * fade
	if _t >= LIFE:
		_gone = true
		queue_free()


## The wind gives out: a puff of soft smoke billows from the cushion, the
## leaves it carried are tossed out and flutter down.
func _blow_out() -> void:
	var at := global_position + Vector3(0, 0.05, 0)
	FX.smoke_puff(get_parent(), at, RADIUS, Color(0.9, 0.95, 0.94), 18)
	FX.smoke_puff(get_parent(), at - Vector3(0, 0.55, 0), RADIUS * 0.6, Color(0.86, 0.92, 0.92), 8)
	Audio.play_at("puff", global_position, -4.0, 1.25)
	Audio.play_at("wind", global_position, -12.0, 0.7)
	_leaves.visible = false
	var p := GPUParticles3D.new()
	p.amount = 7
	p.lifetime = 1.8
	p.explosiveness = 1.0
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3(0, 1, 0)
	pm.emission_ring_radius = RADIUS * 0.8
	pm.emission_ring_inner_radius = RADIUS * 0.4
	pm.emission_ring_height = 0.4
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 30.0
	pm.initial_velocity_min = 1.5
	pm.initial_velocity_max = 2.8
	pm.radial_velocity_min = 1.5
	pm.radial_velocity_max = 3.0
	pm.gravity = Vector3(0, -2.6, 0)
	pm.damping_min = 1.2
	pm.damping_max = 2.0
	pm.particle_flag_rotate_y = true
	pm.angle_max = 360.0
	pm.angular_velocity_min = -300.0
	pm.angular_velocity_max = 300.0
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 1.4
	pm.scale_min = 1.0
	pm.scale_max = 1.4
	var sc := Curve.new()
	sc.add_point(Vector2(0.0, 1.0))
	sc.add_point(Vector2(0.75, 1.0))
	sc.add_point(Vector2(1.0, 0.0))
	var sct := CurveTexture.new()
	sct.curve = sc
	pm.scale_curve = sct
	p.process_material = pm
	var lm := _leaf_mesh()
	lm.surface_set_material(0, ML.vertex_color_mat(0.6, true))
	p.draw_pass_1 = lm
	p.visibility_aabb = AABB(Vector3(-6, -6, -6), Vector3(12, 10, 12))
	get_parent().add_child(p)
	p.global_position = global_position
	p.one_shot = true
	p.emitting = true
	get_tree().create_timer(2.5).timeout.connect(p.queue_free)

## A downward cone: radius r0 at the top narrowing to r1, `depth` below.
static func _funnel_mesh(r0: float, r1: float, depth: float, segs: int, rings: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in rings:
		for j in segs:
			var quad := [Vector2i(i, j), Vector2i(i + 1, j), Vector2i(i + 1, j + 1), Vector2i(i, j), Vector2i(i + 1, j + 1), Vector2i(i, j + 1)]
			for q: Vector2i in quad:
				var v := float(q.x) / rings
				var u := float(q.y) / segs
				var r := lerpf(r0, r1, pow(v, 0.7))
				var a := u * TAU
				st.set_uv(Vector2(u, v))
				st.set_normal(Vector3(cos(a), 0.3, sin(a)).normalized())
				st.add_vertex(Vector3(cos(a) * r, -v * depth, sin(a) * r))
	return st.commit()


## A curved ribbon of breeze around part of a circle, fading at both ends.
static func _ribbon_mesh(radius: float, y: float, arc: float, start: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 24
	var pts: Array[Vector3] = []
	var cols: Array[Color] = []
	for i in n + 1:
		var t := float(i) / n
		var a := start + arc * t
		var rise := sin(t * PI) * 0.25
		pts.append(Vector3(cos(a) * radius, y + rise - 0.2, sin(a) * radius))
		var f := sin(t * PI)
		cols.append(Color(0.7, 1.0, 0.95) * (0.55 * f * f))
	for i in n:
		var w0 := 0.07 * sin(float(i) / n * PI) + 0.01
		var w1 := 0.07 * sin(float(i + 1) / n * PI) + 0.01
		var p0: Vector3 = pts[i]
		var p1: Vector3 = pts[i + 1]
		var corners := [[p0 + Vector3(0, w0, 0), cols[i]], [p1 + Vector3(0, w1, 0), cols[i + 1]], [p1 - Vector3(0, w1, 0), cols[i + 1]],
			[p0 + Vector3(0, w0, 0), cols[i]], [p1 - Vector3(0, w1, 0), cols[i + 1]], [p0 - Vector3(0, w0, 0), cols[i]]]
		for c in corners:
			st.set_color(c[1])
			st.set_normal(Vector3(p0.x, 0, p0.z).normalized())
			st.add_vertex(c[0])
	return st.commit()


## A small leaf: a pointed diamond with a fold down the middle.
static func _leaf_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c0 := Color(0.45, 0.7, 0.25)
	var c1 := Color(0.7, 0.85, 0.35)
	var tip := Vector3(0, 0, 0.12)
	var base := Vector3(0, 0, -0.1)
	var l := Vector3(-0.05, 0.01, 0.0)
	var r := Vector3(0.05, 0.01, 0.0)
	var mid := Vector3(0, -0.005, 0.0)
	for tri in [[base, l, mid], [mid, l, tip], [base, mid, r], [mid, tip, r]]:
		for p in tri:
			st.set_color(c0 if p == base else c1)
			st.set_normal(Vector3.UP)
			st.add_vertex(p)
	return st.commit()
