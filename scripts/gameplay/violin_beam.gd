extends Node3D
## The violin's sustained beam: a thread of sound bowed out from the
## instrument to whatever it touches. Three strands twist around a bright
## core, a wave travels along them in time with the bow, and where the beam
## lands there is a soft blossom of light and drifting motes.
## The player drives it every frame with set_ends(); hide() when not bowing.

const FX := preload("res://scripts/gameplay/fx.gd")

var color := Color(1, 1, 1)
var _a := Vector3.ZERO
var _b := Vector3.ZERO
var _t := 0.0
var _strength := 0.0
var _want := 0.0
var _im: ImmediateMesh
var _mesh: MeshInstance3D
var _mat: StandardMaterial3D
var _tip: MeshInstance3D
var _tip_mat: StandardMaterial3D
var _light: OmniLight3D
var _motes: GPUParticles3D

static var _edge_tex: GradientTexture2D


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	_im = ImmediateMesh.new()
	_mesh = MeshInstance3D.new()
	_mesh.mesh = _im
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mesh.extra_cull_margin = 40.0
	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat.vertex_color_use_as_albedo = true
	_mat.albedo_texture = _edge_texture()
	_mesh.material_override = _mat
	add_child(_mesh)
	# the blossom where the beam lands
	_tip = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(1.4, 1.4)
	_tip_mat = FX.glow_quad_material(Color(1, 1, 1), 3.0)
	_tip_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_tip_mat.vertex_color_use_as_albedo = false
	q.material = _tip_mat
	_tip.mesh = q
	_tip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_tip)
	_light = OmniLight3D.new()
	_light.omni_range = 5.0
	_light.light_energy = 0.0
	add_child(_light)
	_motes = FX.sparkles(Color(1, 1, 1), 0.35, 26)
	_motes.local_coords = false
	_motes.emitting = false
	add_child(_motes)
	visible = false


static func _edge_texture() -> GradientTexture2D:
	if _edge_tex == null:
		_edge_tex = GradientTexture2D.new()
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
		_edge_tex.gradient = g
		_edge_tex.width = 32
		_edge_tex.height = 4
	return _edge_tex


## Bowing from `a` to `b` in the note's colour.
func set_ends(a: Vector3, b: Vector3, col: Color) -> void:
	_a = a
	_b = b
	if col != color:
		color = col
		_light.light_color = col
		var pm := _motes.process_material as ParticleProcessMaterial
		if pm != null:
			pm.color = col.lightened(0.3)
	_want = 1.0
	visible = true


func stop() -> void:
	_want = 0.0


func _process(delta: float) -> void:
	_t += delta
	_strength = move_toward(_strength, _want, delta * (7.0 if _want > 0.5 else 5.0))
	if _strength <= 0.001:
		visible = false
		_motes.emitting = false
		_im.clear_surfaces()
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var span := _b - _a
	var length := span.length()
	if length < 0.05:
		return
	var dir := span / length
	var side := dir.cross(Vector3.UP)
	if side.length_squared() < 0.01:
		side = dir.cross(Vector3.RIGHT)
	side = side.normalized()
	var up := side.cross(dir).normalized()
	var n := clampi(int(length * 3.0), 12, 90)
	_im.clear_surfaces()
	var col := Color(color.r * 2.2, color.g * 2.2, color.b * 2.2, 1.0)
	# the bright core and three twisting strands
	_strand(cam.global_position, dir, side, up, length, n, 0.0, 0.0, 0.1, col.lightened(0.4), 1.0)
	for k in 3:
		var ph := float(k) / 3.0 * TAU
		_strand(cam.global_position, dir, side, up, length, n, 0.12, ph, 0.05, col, 0.75)
	_tip.global_position = _b
	var pulse := 0.8 + 0.2 * sin(_t * 18.0)
	_tip.scale = Vector3.ONE * (0.7 + 0.5 * _strength) * pulse
	_tip_mat.albedo_color = Color(color.r * 3.0, color.g * 3.0, color.b * 3.0, _strength)
	_light.global_position = _b + Vector3(0, 0.2, 0)
	_light.light_energy = 1.6 * _strength * pulse
	_motes.global_position = _b
	_motes.emitting = _want > 0.5


## One ribbon along the beam: it spirals around the axis at `radius`,
## swells in the middle and pinches at both ends, and a travelling wave
## ripples along it.
func _strand(cam_pos: Vector3, dir: Vector3, side: Vector3, up: Vector3, length: float, n: int, radius: float, phase: float, width: float, col: Color, alpha: float) -> void:
	_im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var prev := _a
	for i in n + 1:
		var u := float(i) / n
		var along := _a + dir * length * u
		var pinch := sin(u * PI)
		var wave := sin(u * length * 2.2 - _t * 16.0 + phase)
		var ang := phase + u * length * 1.3 - _t * 7.0
		var r := (radius * (0.6 + 0.4 * wave) + 0.03 * wave) * pinch * _strength
		var p := along + (side * cos(ang) + up * sin(ang)) * r
		var tangent := (p - prev) if i > 0 else dir
		prev = p
		var to_cam := cam_pos - p
		var w := tangent.cross(to_cam)
		if w.length_squared() < 0.000001:
			w = up
		w = w.normalized() * width * (0.55 + 0.45 * pinch) * _strength
		var a := alpha * _strength * clampf(u * 6.0, 0.0, 1.0)
		var c := Color(col.r, col.g, col.b, a)
		_im.surface_set_color(c)
		_im.surface_set_uv(Vector2(0.0, u))
		_im.surface_add_vertex(p - w)
		_im.surface_set_color(c)
		_im.surface_set_uv(Vector2(1.0, u))
		_im.surface_add_vertex(p + w)
	_im.surface_end()
