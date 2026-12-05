extends RefCounted
## Shared effects that make the creatures' attacks easy to read: a warning
## mark on the ground before a strike lands, a lane showing where a charge
## will go, a swiping arc for bites and claws, and a dusty impact when a
## blow lands. Also the faint aura of dissonance that clings to every hostile
## creature until its combo breaks it.

const ML := preload("res://scripts/world/mesh_lib.gd")
const FX := preload("res://scripts/gameplay/fx.gd")

const DANGER := Color(1.0, 0.38, 0.22)

static var _ring_tex: GradientTexture2D
static var _fill_tex: GradientTexture2D


static func _ring() -> GradientTexture2D:
	if _ring_tex == null:
		_ring_tex = GradientTexture2D.new()
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.78, 0.88, 0.97, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.0), Color(1, 1, 1, 1.0), Color(1, 1, 1, 0.6), Color(1, 1, 1, 0.0)])
		_ring_tex.gradient = g
		_ring_tex.fill = GradientTexture2D.FILL_RADIAL
		_ring_tex.fill_from = Vector2(0.5, 0.5)
		_ring_tex.fill_to = Vector2(1.0, 0.5)
		_ring_tex.width = 128
		_ring_tex.height = 128
	return _ring_tex


static func _fill() -> GradientTexture2D:
	if _fill_tex == null:
		_fill_tex = GradientTexture2D.new()
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.85, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 0.55), Color(1, 1, 1, 0.35), Color(1, 1, 1, 0.0)])
		_fill_tex.gradient = g
		_fill_tex.fill = GradientTexture2D.FILL_RADIAL
		_fill_tex.fill_from = Vector2(0.5, 0.5)
		_fill_tex.fill_to = Vector2(1.0, 0.5)
		_fill_tex.width = 64
		_fill_tex.height = 64
	return _fill_tex


static func _ground_mat(tex: Texture2D, color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.no_depth_test = false
	m.albedo_texture = tex
	m.albedo_color = color
	m.render_priority = 2
	return m


## A warning on the ground: a ring the size of the blow, and a glow filling
## it in from the middle until the moment it strikes.
static func warn_ring(parent: Node, pos: Vector3, radius: float, time: float, color: Color = DANGER) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var root := Node3D.new()
	parent.add_child(root)
	root.global_position = pos + Vector3(0, 0.06, 0)
	var q := QuadMesh.new()
	q.size = Vector2(radius * 2.0, radius * 2.0)
	q.orientation = PlaneMesh.FACE_Y
	var ring_mat := _ground_mat(_ring(), Color(color.r, color.g, color.b, 0.0))
	var ring := MeshInstance3D.new()
	ring.mesh = q
	ring.material_override = ring_mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(ring)
	var q2 := QuadMesh.new()
	q2.size = Vector2(radius * 2.0, radius * 2.0)
	q2.orientation = PlaneMesh.FACE_Y
	var fill_mat := _ground_mat(_fill(), Color(color.r, color.g, color.b, 0.0))
	var fill := MeshInstance3D.new()
	fill.mesh = q2
	fill.material_override = fill_mat
	fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fill.scale = Vector3(0.05, 1, 0.05)
	root.add_child(fill)
	var tw := root.create_tween().set_parallel(true)
	tw.tween_property(ring_mat, "albedo_color:a", 0.9, minf(0.15, time * 0.3))
	tw.tween_property(fill_mat, "albedo_color:a", 0.75, time * 0.6)
	tw.tween_property(fill, "scale", Vector3.ONE, time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.chain().tween_property(ring_mat, "albedo_color:a", 0.0, 0.18)
	tw.parallel().tween_property(fill_mat, "albedo_color:a", 0.0, 0.18)
	tw.chain().tween_callback(root.queue_free)


## The path a charge will take: a long glowing strip with chevrons along it.
static func charge_lane(parent: Node, from: Vector3, dir: Vector3, length: float, width: float, time: float, color: Color = DANGER) -> void:
	if parent == null or not parent.is_inside_tree() or dir.length() < 0.01:
		return
	var d := Vector3(dir.x, 0, dir.z).normalized()
	var root := Node3D.new()
	parent.add_child(root)
	root.global_position = from + Vector3(0, 0.07, 0)
	root.rotation.y = atan2(d.x, d.z)
	var strip_mat := StandardMaterial3D.new()
	strip_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	strip_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	strip_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	strip_mat.albedo_color = Color(color.r, color.g, color.b, 0.0)
	strip_mat.render_priority = 2
	var strip := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(width, length)
	q.orientation = PlaneMesh.FACE_Y
	strip.mesh = q
	strip.material_override = strip_mat
	strip.position = Vector3(0, 0, length * 0.5)
	strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(strip)
	var chev_mat := strip_mat.duplicate() as StandardMaterial3D
	var chevs: Array[MeshInstance3D] = []
	var n := maxi(int(length / 1.6), 2)
	for k in n:
		var c := MeshInstance3D.new()
		var cq := QuadMesh.new()
		cq.size = Vector2(width * 0.75, width * 0.22)
		cq.orientation = PlaneMesh.FACE_Y
		c.mesh = cq
		c.material_override = chev_mat
		c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		c.position = Vector3(0, 0.01, (float(k) + 0.6) * length / float(n))
		root.add_child(c)
		chevs.append(c)
	var tw := root.create_tween().set_parallel(true)
	tw.tween_property(strip_mat, "albedo_color:a", 0.28, time * 0.4)
	tw.tween_property(chev_mat, "albedo_color:a", 0.85, time * 0.4)
	tw.chain().tween_property(strip_mat, "albedo_color:a", 0.0, 0.35)
	tw.parallel().tween_property(chev_mat, "albedo_color:a", 0.0, 0.35)
	tw.chain().tween_callback(root.queue_free)


## A bite or claw: a bright crescent that sweeps across in front of the
## creature and fades.
static func swipe(parent: Node, pos: Vector3, dir: Vector3, color: Color, radius: float = 1.1) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var d := Vector3(dir.x, 0, dir.z)
	if d.length() < 0.01:
		d = Vector3.FORWARD
	d = d.normalized()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 14
	for i in segs:
		var a0 := lerpf(-1.1, 1.1, float(i) / segs)
		var a1 := lerpf(-1.1, 1.1, float(i + 1) / segs)
		var w0 := sin(float(i) / segs * PI) * 0.35 * radius
		var w1 := sin(float(i + 1) / segs * PI) * 0.35 * radius
		var o0 := Vector3(sin(a0), 0, cos(a0)) * radius
		var o1 := Vector3(sin(a1), 0, cos(a1)) * radius
		var i0 := Vector3(sin(a0), 0, cos(a0)) * (radius - w0)
		var i1 := Vector3(sin(a1), 0, cos(a1)) * (radius - w1)
		for v in [o0, i0, o1, o1, i0, i1]:
			st.add_vertex(v)
	var mesh := st.commit()
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = Color(color.r * 1.3, color.g * 1.3, color.b * 1.3, 0.9)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.global_position = pos
	mi.rotation = Vector3(0.0, atan2(d.x, d.z) - 0.9, -0.35)
	var tw := mi.create_tween().set_parallel(true)
	tw.tween_property(mi, "rotation:y", mi.rotation.y + 1.8, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(mi, "scale", Vector3.ONE * 1.25, 0.25)
	tw.tween_property(m, "albedo_color:a", 0.0, 0.3).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(mi.queue_free)


## A blow landing on the ground: a quick ring of dust and grit.
static func impact(parent: Node, pos: Vector3, color: Color = Color(0.72, 0.64, 0.52), size: float = 1.0) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	FX.shock_ring(parent, pos + Vector3(0, 0.08, 0), color, 2.2 * size, 0.35, Vector3.UP, 1.2)
	FX.burst(parent, pos + Vector3(0, 0.2, 0), color, int(14 * size), 3.0 * size, 0.2)


## The faint smoke of dissonance that clings to a hostile creature.
static func aura(color: Color, radius: float, height: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = 14
	p.lifetime = 1.8
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = radius
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 25.0
	pm.initial_velocity_min = 0.15
	pm.initial_velocity_max = 0.4
	pm.gravity = Vector3(0, 0.25, 0)
	pm.scale_min = 0.6
	pm.scale_max = 1.3
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.25, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0.0)])
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_ramp = gt
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.32, 0.32)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_texture = FX.soft_dot()
	m.albedo_color = color
	q.material = m
	p.draw_pass_1 = q
	p.position = Vector3(0, height, 0)
	p.visibility_aabb = AABB(Vector3(-3, -2, -3), Vector3(6, 6, 6))
	return p
