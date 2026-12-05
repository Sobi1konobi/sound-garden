extends Node3D
## A walkway of cloud hidden in the sky. A sweep of the harp (right-click)
## nearby makes it solid for a while; it blinks before it fades again.
## Set `points` (global positions of the walkway's centre line) before adding.

const ML := preload("res://scripts/world/mesh_lib.gd")
const FX := preload("res://scripts/gameplay/fx.gd")

var points: Array[Vector3] = []
var width := 4.8
var duration := 11.0
var reveal_range := 30.0

var permanent := false
var _left := 0.0
var _body: StaticBody3D
var _shapes: Array[CollisionShape3D] = []
var _puffs: Array[MeshInstance3D] = []
var _puff_t: Array[float] = []      # distance along the path of each puff
var _mat: ShaderMaterial
var _glints: GPUParticles3D
var _reveal_from_d := 0.0
var _shown := 0.0
var _blink := false
var _ribbon_mat: ShaderMaterial
var _total := 0.0


func _ready() -> void:
	add_to_group("cloud_path")
	_mat = ML.shader_mat("res://shaders/cloud.gdshader", {"opacity": 0.0, "near_fade": 0.0, "lit_color": Color(1.0, 0.99, 0.95), "shade_color": Color(0.78, 0.84, 0.95)})
	_body = StaticBody3D.new()
	_body.add_to_group("unsafe_ground")
	add_child(_body)
	var blob := ML.lumpy_blob(1.0, 333, 0.25, 8, 12, 0.5)
	var total := 0.0
	for i in points.size() - 1:
		var a := points[i]
		var b := points[i + 1]
		var seg := b - a
		var length := seg.length()
		var bas := Basis.looking_at(seg.normalized(), Vector3.UP)
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(width, 0.5, length + 0.6)
		cs.shape = bs
		cs.transform = Transform3D(bas, (a + b) * 0.5 - Vector3(0, 0.25, 0))
		cs.disabled = true
		_body.add_child(cs)
		_shapes.append(cs)
		var steps := maxi(int(length / 2.2), 1)
		for k in steps:
			var t := (float(k) + 0.5) / steps
			var p := a.lerp(b, t)
			for side: float in [-0.6, 0.6]:
				var puff := ML.mesh_instance(blob, _mat, false)
				var s := randf_range(1.0, 1.5)
				puff.scale = Vector3(s * 1.2, s * 0.5, s)
				puff.position = p + bas.x * side * width * 0.85 + Vector3(randf_range(-0.2, 0.2), -0.5, randf_range(-0.2, 0.2))
				puff.visible = false
				add_child(puff)
				_puffs.append(puff)
				_puff_t.append(total + t * length)
		total += length
	# faint glints hint that something is there even while hidden
	_total = total
	_build_ribbon()
	_glints = GPUParticles3D.new()
	_glints.amount = int(clampf(total * 1.2, 16, 90))
	_glints.lifetime = 2.5
	_glints.preprocess = 2.5
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_POINTS
	var pts := PackedVector3Array()
	for i in 200:
		var u := randf() * (points.size() - 1)
		var k := mini(int(u), points.size() - 2)
		pts.append(points[k].lerp(points[k + 1], u - k) + Vector3(randf_range(-1.2, 1.2), randf_range(-0.2, 0.3), randf_range(-1.2, 1.2)))
	var img := Image.create(pts.size(), 1, false, Image.FORMAT_RGBF)
	for i in pts.size():
		img.set_pixel(i, 0, Color(pts[i].x, pts[i].y, pts[i].z))
	pm.emission_point_texture = ImageTexture.create_from_image(img)
	pm.emission_point_count = pts.size()
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 40.0
	pm.initial_velocity_min = 0.05
	pm.initial_velocity_max = 0.2
	pm.gravity = Vector3.ZERO
	pm.scale_min = 0.5
	pm.scale_max = 1.0
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.4, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.9), Color(1, 1, 1, 0)])
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_ramp = gt
	_glints.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(0.16, 0.16)
	quad.material = FX.glow_quad_material(Color(0.85, 0.95, 1.0), 2.4)
	_glints.draw_pass_1 = quad
	_glints.local_coords = false
	_glints.visibility_aabb = AABB(Vector3(-200, -100, -200), Vector3(400, 200, 400))
	add_child(_glints)


## A flat, soft-edged ribbon along the path: the walkway's readable surface.
func _build_ribbon() -> void:
	_ribbon_mat = ML.shader_mat("res://shaders/cloud_path.gdshader", {"opacity": 0.0})
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts: Array[Vector3] = []
	var dists: Array[float] = []
	var acc := 0.0
	for i in points.size() - 1:
		var a := points[i]
		var b := points[i + 1]
		var steps := maxi(int(a.distance_to(b) / 0.8), 1)
		for k in steps:
			var p := a.lerp(b, float(k) / steps)
			if pts.size() > 0:
				acc += pts[pts.size() - 1].distance_to(p)
			pts.append(p)
			dists.append(acc)
	acc += pts[pts.size() - 1].distance_to(points[points.size() - 1])
	pts.append(points[points.size() - 1])
	dists.append(acc)
	for i in pts.size() - 1:
		var d0 := (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)])
		var d1 := (pts[mini(i + 2, pts.size() - 1)] - pts[i])
		var s0 := Vector3(-d0.z, 0, d0.x).normalized() * width * 0.56
		var s1 := Vector3(-d1.z, 0, d1.x).normalized() * width * 0.56
		var a0 := pts[i] - s0 + Vector3(0, 0.02, 0)
		var b0 := pts[i] + s0 + Vector3(0, 0.02, 0)
		var a1 := pts[i + 1] - s1 + Vector3(0, 0.02, 0)
		var b1 := pts[i + 1] + s1 + Vector3(0, 0.02, 0)
		st.set_uv(Vector2(0, dists[i])); st.add_vertex(a0)
		st.set_uv(Vector2(1, dists[i])); st.add_vertex(b0)
		st.set_uv(Vector2(1, dists[i + 1])); st.add_vertex(b1)
		st.set_uv(Vector2(0, dists[i])); st.add_vertex(a0)
		st.set_uv(Vector2(1, dists[i + 1])); st.add_vertex(b1)
		st.set_uv(Vector2(0, dists[i + 1])); st.add_vertex(a1)
	var mi := ML.mesh_instance(st.commit(), _ribbon_mat, false)
	add_child(mi)


func _nearest_distance(pos: Vector3) -> Array:
	# returns [distance to the path, distance along the path of that point]
	var best := INF
	var along := 0.0
	var acc := 0.0
	for i in points.size() - 1:
		var a := points[i]
		var b := points[i + 1]
		var ab := b - a
		var t := clampf((pos - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		var d := pos.distance_to(a + ab * t)
		if d < best:
			best = d
			along = acc + t * ab.length()
		acc += ab.length()
	return [best, along]


func reveal_from(pos: Vector3) -> void:
	var r := _nearest_distance(pos)
	var d: float = r[0]
	if d > reveal_range:
		return
	_reveal_from_d = r[1]
	var was_hidden := _left <= 0.0
	_left = duration
	_blink = false
	for cs in _shapes:
		cs.disabled = false
	if was_hidden:
		_shown = 0.0
		Audio.play_at("string_form", pos, -6.0, 1.3)


func make_permanent() -> void:
	permanent = true
	reveal_from(points[0])
	_left = 1e9


func _process(delta: float) -> void:
	if _left <= 0.0:
		return
	_left -= delta
	_shown += delta
	# puffs bloom outward from where the sweep touched the path
	var spread := _shown * 22.0
	var fade := 1.0
	if _left < 2.0 and not permanent:
		_blink = true
		fade = 0.45 + 0.55 * absf(sin(_left * 9.0))
	for i in _puffs.size():
		var p := _puffs[i]
		var on := absf(_puff_t[i] - _reveal_from_d) <= spread
		if on and not p.visible:
			p.visible = true
	_mat.set_shader_parameter("opacity", clampf(_shown * 3.0, 0.0, 0.92) * fade)
	_ribbon_mat.set_shader_parameter("opacity", clampf(_shown * 3.0, 0.0, 1.0) * fade)
	_ribbon_mat.set_shader_parameter("reveal_d", _reveal_from_d)
	_ribbon_mat.set_shader_parameter("spread", spread + 2.0)
	if _left <= 0.0:
		_hide()


func _hide() -> void:
	_left = 0.0
	for cs in _shapes:
		cs.disabled = true
	for p in _puffs:
		p.visible = false
	_mat.set_shader_parameter("opacity", 0.0)
	_ribbon_mat.set_shader_parameter("opacity", 0.0)


func is_solid() -> bool:
	return _left > 0.0
