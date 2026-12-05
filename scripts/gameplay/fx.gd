extends RefCounted
## Small shared visual effects (sparkle bursts, soft glow sprites).

const ML := preload("res://scripts/world/mesh_lib.gd")

static var _dot: GradientTexture2D


static func soft_dot() -> GradientTexture2D:
	if _dot == null:
		_dot = GradientTexture2D.new()
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		_dot.gradient = g
		_dot.fill = GradientTexture2D.FILL_RADIAL
		_dot.fill_from = Vector2(0.5, 0.5)
		_dot.fill_to = Vector2(1.0, 0.5)
		_dot.width = 64
		_dot.height = 64
	return _dot


static func glow_quad_material(color: Color, energy: float = 2.5) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.vertex_color_use_as_albedo = true
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_texture = soft_dot()
	# with no bloom in the game, big energies just turn every spark white:
	# keep them bright but still the colour of their note
	var e := _soft_energy(energy)
	m.albedo_color = Color(color.r * e, color.g * e, color.b * e, 1.0)
	return m


static func _soft_energy(energy: float) -> float:
	return minf(0.85 + energy * 0.22, 2.2)


## A one-shot burst of glowing sparks that cleans itself up.
static func burst(parent: Node, pos: Vector3, color: Color, amount: int = 20, speed: float = 4.0, size: float = 0.22) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = amount
	p.lifetime = 0.9
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	quad.material = glow_quad_material(color)
	p.mesh = quad
	p.direction = Vector3(0, 1, 0)
	p.spread = 180.0
	p.initial_velocity_min = speed * 0.4
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -2.0, 0)
	p.damping_min = 1.5
	p.damping_max = 3.0
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.3
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	p.color_ramp = g
	parent.add_child(p)
	p.global_position = pos
	p.emitting = true
	parent.get_tree().create_timer(1.6).timeout.connect(p.queue_free)


## A continuous soft sparkle emitter attached to a node.
static func sparkles(color: Color, extent: float = 0.8, amount: int = 16) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = 1.6
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = extent
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 30.0
	pm.initial_velocity_min = 0.2
	pm.initial_velocity_max = 0.8
	pm.gravity = Vector3(0, 0.3, 0)
	pm.scale_min = 0.5
	pm.scale_max = 1.0
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.25, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_ramp = gt
	p.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(0.14, 0.14)
	quad.material = glow_quad_material(color, 3.0)
	p.draw_pass_1 = quad
	return p


## A billboard text label that always faces the camera.
static func label(text: String, color: Color, font_size: int = 72, pixel: float = 0.006) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = font_size
	l.pixel_size = pixel
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.modulate = color
	l.outline_size = 12
	l.outline_modulate = Color(0.05, 0.08, 0.06, 0.85)
	l.font = load("res://fonts/Cardo-Bold.ttf")
	l.no_depth_test = false
	return l


# ================================================================ richer effects

static func _ramp(stops: Array) -> GradientTexture1D:
	var g := Gradient.new()
	var offs := PackedFloat32Array()
	var cols := PackedColorArray()
	for st in stops:
		offs.append(float(st[0]))
		cols.append(st[1])
	g.offsets = offs
	g.colors = cols
	var t := GradientTexture1D.new()
	t.gradient = g
	return t


static func _glow_quad(color: Color, size: float, energy: float = 3.0) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	q.material = glow_quad_material(color, energy)
	return q


## Glowing note glyphs as particles (billboarded, additive).
static func _glyph_mesh(color: Color, size: float, energy: float = 3.0) -> Mesh:
	var m := ML.note_glyph(size)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.vertex_color_use_as_albedo = true
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var e := _soft_energy(energy)
	mat.albedo_color = Color(color.r * e, color.g * e, color.b * e, 1.0)
	m.surface_set_material(0, mat)
	return m


static func _oneshot(parent: Node, p: GPUParticles3D, pos: Vector3, life: float) -> void:
	if parent == null or not parent.is_inside_tree():
		p.free()
		return
	p.one_shot = true
	p.emitting = false
	parent.add_child(p)
	p.global_position = pos
	p.restart()
	parent.get_tree().create_timer(life + p.lifetime + 0.5).timeout.connect(p.queue_free)


## A bright bloom of light that swells and fades, with a brief real light.
static func flash(parent: Node, pos: Vector3, color: Color, size: float = 1.4, time: float = 0.35, light_energy: float = 2.5) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	var mat := glow_quad_material(color, 4.0)
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.vertex_color_use_as_albedo = false
	q.material = mat
	mi.mesh = q
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.global_position = pos
	mi.scale = Vector3.ONE * size * 0.3
	var tw := mi.create_tween().set_parallel(true)
	tw.tween_property(mi, "scale", Vector3.ONE * size, time).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color:a", 0.0, time).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(mi.queue_free)
	if light_energy > 0.0:
		var l := OmniLight3D.new()
		l.light_color = color
		l.light_energy = light_energy
		l.omni_range = 5.0 + size * 2.0
		l.shadow_enabled = false
		parent.add_child(l)
		l.global_position = pos
		var lt := l.create_tween()
		lt.tween_property(l, "light_energy", 0.0, time * 1.6)
		lt.tween_callback(l.queue_free)


## A spray of glowing note glyphs that float up and drift away.
static func note_spray(parent: Node, pos: Vector3, color: Color, amount: int = 4, speed: float = 1.6, size: float = 0.3) -> void:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = 1.6
	p.explosiveness = 0.85
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.25
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 55.0
	pm.initial_velocity_min = speed * 0.5
	pm.initial_velocity_max = speed
	pm.gravity = Vector3(0, 0.4, 0)
	pm.damping_min = 0.6
	pm.damping_max = 1.2
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.6
	pm.turbulence_noise_scale = 2.0
	pm.scale_min = 0.6
	pm.scale_max = 1.2
	pm.angle_min = -25.0
	pm.angle_max = 25.0
	pm.color_ramp = _ramp([[0.0, Color(1, 1, 1, 0)], [0.12, Color(1, 1, 1, 1)], [0.7, Color(1, 1, 1, 0.8)], [1.0, Color(1, 1, 1, 0)]])
	pm.scale_curve = null
	p.process_material = pm
	p.draw_pass_1 = _glyph_mesh(color, size)
	p.visibility_aabb = AABB(Vector3(-4, -2, -4), Vector3(8, 8, 8))
	_oneshot(parent, p, pos, 0.2)


## Twinkling star-sparks that burst out and twirl (a richer burst()).
static func sparkle_burst(parent: Node, pos: Vector3, color: Color, amount: int = 24, speed: float = 3.0, size: float = 0.2) -> void:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = 1.1
	p.explosiveness = 0.9
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.15
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 180.0
	pm.initial_velocity_min = speed * 0.3
	pm.initial_velocity_max = speed
	pm.gravity = Vector3(0, -1.2, 0)
	pm.damping_min = 2.0
	pm.damping_max = 4.0
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.8
	pm.scale_min = 0.4
	pm.scale_max = 1.4
	pm.hue_variation_min = -0.04
	pm.hue_variation_max = 0.04
	pm.color_ramp = _ramp([[0.0, Color(1, 1, 1, 1)], [0.5, Color(1, 1, 1, 0.9)], [1.0, Color(1, 1, 1, 0)]])
	p.process_material = pm
	p.draw_pass_1 = _glow_quad(color.lightened(0.25), size, 4.0)
	p.draw_passes = 2
	p.draw_pass_2 = _glow_quad(Color(1, 1, 1), size * 0.35, 6.0)
	p.visibility_aabb = AABB(Vector3(-6, -6, -6), Vector3(12, 12, 12))
	_oneshot(parent, p, pos, 0.1)


## An expanding ripple of sound: a shader disc plus sparks riding its edge.
static func sound_wave(parent: Node, pos: Vector3, color: Color, radius: float, time: float = 0.6, sparks: int = 36, energy: float = 2.5, rays: float = 1.0) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/sound_wave.gdshader")
	mat.set_shader_parameter("color", color)
	mat.set_shader_parameter("energy", energy)
	mat.set_shader_parameter("rays", rays)
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(2, 2)
	mi.mesh = pm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.global_position = pos
	mi.scale = Vector3(radius, 1, radius)
	var tw := mi.create_tween()
	tw.tween_method(func(v: float) -> void: mat.set_shader_parameter("progress", v), 0.0, 1.0, time).set_ease(Tween.EASE_OUT)
	tw.tween_callback(mi.queue_free)
	if sparks <= 0:
		return
	# sparks that start in a ring and are flung outward with the front
	var p := GPUParticles3D.new()
	p.amount = sparks
	p.lifetime = time
	p.explosiveness = 1.0
	var ppm := ParticleProcessMaterial.new()
	ppm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	ppm.emission_ring_axis = Vector3(0, 1, 0)
	ppm.emission_ring_radius = 0.35
	ppm.emission_ring_inner_radius = 0.3
	ppm.emission_ring_height = 0.3
	ppm.direction = Vector3(0, 1, 0)
	ppm.spread = 10.0
	ppm.initial_velocity_min = 0.2
	ppm.initial_velocity_max = 0.8
	ppm.radial_accel_min = radius / (time * time) * 1.4
	ppm.radial_accel_max = radius / (time * time) * 1.8
	ppm.gravity = Vector3.ZERO
	ppm.damping_min = 1.0
	ppm.damping_max = 2.0
	ppm.scale_min = 0.5
	ppm.scale_max = 1.2
	ppm.color_ramp = _ramp([[0.0, Color(1, 1, 1, 1)], [0.7, Color(1, 1, 1, 0.7)], [1.0, Color(1, 1, 1, 0)]])
	p.process_material = ppm
	p.draw_pass_1 = _glow_quad(color.lightened(0.3), 0.22, 4.0)
	p.visibility_aabb = AABB(Vector3(-radius - 2, -3, -radius - 2), Vector3(radius * 2 + 4, 6, radius * 2 + 4))
	_oneshot(parent, p, pos, 0.0)


## Continuous: blossom petals drifting down from a crown (lit, fluttering).
static func petals(color: Color, radius: float, height: float, amount: int = 60) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = 9.0
	p.preprocess = 9.0
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(radius, 1.5, radius)
	pm.direction = Vector3(1, -0.2, 0.3)
	pm.spread = 60.0
	pm.initial_velocity_min = 0.2
	pm.initial_velocity_max = 0.7
	pm.gravity = Vector3(0, -0.45, 0)
	pm.damping_min = 0.2
	pm.damping_max = 0.5
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 1.2
	pm.turbulence_noise_scale = 3.0
	pm.turbulence_noise_speed = Vector3(0.3, 0.1, 0.2)
	pm.angle_min = 0.0
	pm.angle_max = 360.0
	pm.angular_velocity_min = -160.0
	pm.angular_velocity_max = 160.0
	pm.scale_min = 0.7
	pm.scale_max = 1.3
	pm.color_ramp = _ramp([[0.0, Color(1, 1, 1, 0)], [0.08, Color(1, 1, 1, 1)], [0.85, Color(1, 1, 1, 1)], [1.0, Color(1, 1, 1, 0)]])
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.16, 0.11)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = soft_dot()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color * 0.25
	mat.roughness = 0.6
	mat.backlight_enabled = true
	mat.backlight = color * 0.6
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	q.material = mat
	p.draw_pass_1 = q
	p.position = Vector3(0, height, 0)
	p.visibility_aabb = AABB(Vector3(-radius - 6, -height - 4, -radius - 6), Vector3(radius * 2 + 12, height + 10, radius * 2 + 12))
	return p


## Continuous: glowing motes swirling around a trunk, as a slowly turning
## pivot. `turns_per_s` < 0 swirls the other way.
static func orbit_motes(color: Color, radius: float, height: float, amount: int = 120, turns_per_s: float = 0.06) -> Node3D:
	var pivot := Node3D.new()
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = 5.0
	p.preprocess = 5.0
	p.local_coords = true
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3(0, 1, 0)
	pm.emission_ring_radius = radius
	pm.emission_ring_inner_radius = radius * 0.55
	pm.emission_ring_height = height * 0.8
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 20.0
	pm.initial_velocity_min = 0.2
	pm.initial_velocity_max = 0.9
	pm.gravity = Vector3(0, 0.15, 0)
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.7
	pm.turbulence_noise_scale = 4.0
	pm.scale_min = 0.5
	pm.scale_max = 1.4
	pm.color_ramp = _ramp([[0.0, Color(1, 1, 1, 0)], [0.2, Color(1, 1, 1, 1)], [0.7, Color(1, 1, 1, 0.8)], [1.0, Color(1, 1, 1, 0)]])
	p.process_material = pm
	p.draw_pass_1 = _glow_quad(color, 0.3, 3.5)
	p.position = Vector3(0, height * 0.5, 0)
	p.visibility_aabb = AABB(Vector3(-radius - 4, -height, -radius - 4), Vector3(radius * 2 + 8, height * 2 + 4, radius * 2 + 8))
	pivot.add_child(p)
	pivot.ready.connect(func() -> void:
		var tw := pivot.create_tween().set_loops()
		tw.tween_property(pivot, "rotation:y", TAU * signf(turns_per_s), 1.0 / absf(turns_per_s)).from(0.0)
	)
	return pivot


## Continuous: sparkles streaming up a column (a beacon of light).
static func rising_column(color: Color, radius: float, height: float, amount: int = 60) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = 3.5
	p.preprocess = 3.5
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3(0, 1, 0)
	pm.emission_ring_radius = radius
	pm.emission_ring_inner_radius = 0.0
	pm.emission_ring_height = 0.5
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 8.0
	pm.initial_velocity_min = height / 3.5 * 0.7
	pm.initial_velocity_max = height / 3.5 * 1.1
	pm.gravity = Vector3.ZERO
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.4
	pm.scale_min = 0.4
	pm.scale_max = 1.1
	pm.color_ramp = _ramp([[0.0, Color(1, 1, 1, 0)], [0.15, Color(1, 1, 1, 1)], [1.0, Color(1, 1, 1, 0)]])
	p.process_material = pm
	p.draw_pass_1 = _glow_quad(color, 0.24, 4.0)
	p.visibility_aabb = AABB(Vector3(-radius - 4, -2, -radius - 4), Vector3(radius * 2 + 8, height + 6, radius * 2 + 8))
	return p


## Continuous: big golden note glyphs drifting up and around a crown.
static func note_fountain(color: Color, radius: float, height: float, amount: int = 16) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = 6.0
	p.preprocess = 6.0
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3(0, 1, 0)
	pm.emission_ring_radius = radius
	pm.emission_ring_inner_radius = radius * 0.4
	pm.emission_ring_height = 2.0
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 25.0
	pm.initial_velocity_min = 0.6
	pm.initial_velocity_max = 1.4
	pm.gravity = Vector3.ZERO
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.8
	pm.angle_min = -20.0
	pm.angle_max = 20.0
	pm.scale_min = 0.8
	pm.scale_max = 1.5
	pm.color_ramp = _ramp([[0.0, Color(1, 1, 1, 0)], [0.2, Color(1, 1, 1, 1)], [0.75, Color(1, 1, 1, 0.8)], [1.0, Color(1, 1, 1, 0)]])
	p.process_material = pm
	p.draw_pass_1 = _glyph_mesh(color, 0.7, 3.0)
	p.position = Vector3(0, height, 0)
	p.visibility_aabb = AABB(Vector3(-radius - 6, -4, -radius - 6), Vector3(radius * 2 + 12, 16, radius * 2 + 12))
	return p


# ================================================================ smoke

static var _smoke_tex: ImageTexture
static var _ring_tex: GradientTexture2D


## A soft, lumpy cloud blob (made once): a noisy round puff that fades out
## at its edges, for smoke, dust and mist.
static func smoke_texture() -> ImageTexture:
	if _smoke_tex == null:
		var n := FastNoiseLite.new()
		n.seed = 77
		n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		n.frequency = 0.075
		n.fractal_octaves = 4
		var sz := 96
		var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
		for y in sz:
			for x in sz:
				var u := (x + 0.5) / sz * 2.0 - 1.0
				var v := (y + 0.5) / sz * 2.0 - 1.0
				var r := sqrt(u * u + v * v)
				var lobes := clampf(n.get_noise_2d(x, y) * 0.75 + 0.5, 0.0, 1.0)
				var edge := 1.0 - smoothstep(0.25 + lobes * 0.4, 0.98, r)
				var a := clampf(edge * (0.5 + 0.5 * lobes), 0.0, 1.0)
				var shade := 0.84 + 0.16 * lobes
				img.set_pixel(x, y, Color(shade, shade, shade, a * a * (3.0 - 2.0 * a)))
		_smoke_tex = ImageTexture.create_from_image(img)
	return _smoke_tex


static func smoke_material(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_texture = smoke_texture()
	m.albedo_color = color
	m.proximity_fade_enabled = true
	m.proximity_fade_distance = 0.6
	return m


static func _curve_tex(points: Array) -> CurveTexture:
	var c := Curve.new()
	for pt in points:
		c.add_point(pt as Vector2)
	var t := CurveTexture.new()
	t.curve = c
	return t


## A puff of soft smoke that billows out from a ring of `radius`, swells
## and thins away (about 1.6 s). Used when a wind platform blows itself out.
static func smoke_puff(parent: Node, pos: Vector3, radius: float = 1.4, color: Color = Color(0.9, 0.95, 0.94), amount: int = 18) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	# the main billows: big soft blobs pushed outward, slowing as they swell
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = 1.7
	p.explosiveness = 0.92
	p.randomness = 0.35
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3(0, 1, 0)
	pm.emission_ring_radius = radius * 0.75
	pm.emission_ring_inner_radius = radius * 0.2
	pm.emission_ring_height = 0.25
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 25.0
	pm.initial_velocity_min = 0.4
	pm.initial_velocity_max = 1.3
	pm.radial_velocity_min = 0.9
	pm.radial_velocity_max = 1.9
	pm.damping_min = 2.2
	pm.damping_max = 3.6
	pm.gravity = Vector3(0, 0.55, 0)
	pm.angle_min = 0.0
	pm.angle_max = 360.0
	pm.angular_velocity_min = -45.0
	pm.angular_velocity_max = 45.0
	pm.scale_min = 0.75
	pm.scale_max = 1.35
	pm.scale_curve = _curve_tex([Vector2(0.0, 0.35), Vector2(0.25, 0.85), Vector2(1.0, 1.25)])
	pm.color_ramp = _ramp([[0.0, Color(1, 1, 1, 0.0)], [0.07, Color(1, 1, 1, 0.78)], [0.4, Color(0.96, 0.96, 0.96, 0.5)], [1.0, Color(0.9, 0.9, 0.92, 0.0)]])
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2.ONE * radius * 1.05
	q.material = smoke_material(color)
	p.draw_pass_1 = q
	p.visibility_aabb = AABB(Vector3(-radius * 4, -2, -radius * 4), Vector3(radius * 8, 6, radius * 8))
	_oneshot(parent, p, pos, 0.1)
	# quick little wisps that shoot out further and vanish first
	var w := GPUParticles3D.new()
	w.amount = maxi(int(amount * 0.5), 4)
	w.lifetime = 0.9
	w.explosiveness = 1.0
	var wm := ParticleProcessMaterial.new()
	wm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	wm.emission_ring_axis = Vector3(0, 1, 0)
	wm.emission_ring_radius = radius * 0.9
	wm.emission_ring_inner_radius = radius * 0.6
	wm.emission_ring_height = 0.1
	wm.direction = Vector3(0, 1, 0)
	wm.spread = 15.0
	wm.initial_velocity_min = 0.2
	wm.initial_velocity_max = 0.8
	wm.radial_velocity_min = 2.4
	wm.radial_velocity_max = 3.8
	wm.damping_min = 4.0
	wm.damping_max = 6.0
	wm.gravity = Vector3(0, 0.3, 0)
	wm.angle_max = 360.0
	wm.scale_min = 0.6
	wm.scale_max = 1.0
	wm.scale_curve = _curve_tex([Vector2(0.0, 0.5), Vector2(1.0, 1.2)])
	wm.color_ramp = _ramp([[0.0, Color(1, 1, 1, 0.0)], [0.1, Color(1, 1, 1, 0.55)], [1.0, Color(1, 1, 1, 0.0)]])
	w.process_material = wm
	var wq := QuadMesh.new()
	wq.size = Vector2.ONE * radius * 0.45
	wq.material = smoke_material(color.lightened(0.1))
	w.draw_pass_1 = wq
	w.visibility_aabb = p.visibility_aabb
	_oneshot(parent, w, pos, 0.1)


# ================================================================ flute notes

## A thin glowing ring texture (made once), for shock rings.
static func ring_texture() -> GradientTexture2D:
	if _ring_tex == null:
		_ring_tex = GradientTexture2D.new()
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.62, 0.8, 0.88, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.04), Color(1, 1, 1, 1), Color(1, 1, 1, 0.25), Color(1, 1, 1, 0)])
		_ring_tex.gradient = g
		_ring_tex.fill = GradientTexture2D.FILL_RADIAL
		_ring_tex.fill_from = Vector2(0.5, 0.5)
		_ring_tex.fill_to = Vector2(1.0, 0.5)
		_ring_tex.width = 128
		_ring_tex.height = 128
	return _ring_tex


## A thin ring of light that snaps outward and fades. Faces `normal`
## (or the camera, if normal is zero).
static func shock_ring(parent: Node, pos: Vector3, color: Color, size: float = 1.2, time: float = 0.3, normal: Vector3 = Vector3.ZERO, energy: float = 3.0) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_texture = ring_texture()
	mat.albedo_color = Color(color.r * energy, color.g * energy, color.b * energy, 1.0)
	if normal == Vector3.ZERO:
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	q.material = mat
	mi.mesh = q
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.global_position = pos
	if normal != Vector3.ZERO:
		var n := normal.normalized()
		var up := Vector3.UP if absf(n.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
		mi.global_basis = Basis.looking_at(n, up)
	mi.scale = Vector3.ONE * size * 0.2
	var tw := mi.create_tween().set_parallel(true)
	tw.tween_property(mi, "scale", Vector3.ONE * size, time).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color:a", 0.0, time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(mi.queue_free)


## The flute's breath leaving the instrument: a small ring that opens
## along the shot, a soft glow and a single note glyph lifting away.
static func note_cast(parent: Node, pos: Vector3, dir: Vector3, color: Color) -> void:
	# two rings open along the shot like ripples of breath
	shock_ring(parent, pos + dir * 0.3, color.lightened(0.35), 0.6, 0.22, dir, 1.8)
	shock_ring(parent, pos + dir * 0.8, color, 0.42, 0.3, dir, 1.4)
	flash(parent, pos, color, 0.4, 0.16, 0.9)
	# a little puff of sparkles from the flute's tip, and two notes that
	# lift away and drift off like a phrase being played
	sparkle_burst(parent, pos + dir * 0.15, color, 8, 1.1, 0.1)
	note_spray(parent, pos + Vector3(0, 0.12, 0), color, 2, 1.1, 0.2)


## A note striking something. `strong` for a hit on a target (it rings
## out); otherwise a soft fizzle where it met a wall or ran out of breath.
static func note_impact(parent: Node, pos: Vector3, color: Color, strong: bool, normal: Vector3 = Vector3.ZERO) -> void:
	if strong:
		flash(parent, pos, color, 1.5, 0.3, 2.0)
		shock_ring(parent, pos, color.lightened(0.35), 2.4, 0.35, Vector3.ZERO, 3.5)
		shock_ring(parent, pos, color, 1.4, 0.45, Vector3.ZERO, 2.0)
		sparkle_burst(parent, pos, color, 14, 3.0, 0.17)
		note_spray(parent, pos, color, 3, 1.8, 0.24)
	else:
		flash(parent, pos, color, 0.8, 0.22, 0.8)
		shock_ring(parent, pos, color, 1.0, 0.3, normal, 2.0)
		sparkle_burst(parent, pos, color, 8, 1.6, 0.13)
