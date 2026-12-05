extends MeshInstance3D
## A ribbon of light left behind by a flying note. The note pushes its
## position every frame; the ribbon turns to face the camera, tapers and
## fades along its length, and lingers a moment after the note is gone.

var color := Color(1, 1, 1)
var width := 0.16
var max_age := 0.24
var energy := 3.0

var _pts: Array[Vector3] = []
var _ages: Array[float] = []
var _released := false
var _im: ImmediateMesh

static var _edge_tex: GradientTexture2D


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	top_level = true
	global_transform = Transform3D.IDENTITY
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	extra_cull_margin = 8.0
	_im = ImmediateMesh.new()
	mesh = _im
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _edge_texture()
	m.albedo_color = Color(color.r * energy, color.g * energy, color.b * energy, 1.0)
	material_override = m


## Soft across the ribbon's width: bright down the middle, clear at the edges.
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


func push(p: Vector3) -> void:
	if _released:
		return
	_pts.append(p)
	_ages.append(0.0)
	if _pts.size() > 48:
		_pts.pop_front()
		_ages.pop_front()


## The note is gone: stop growing and fade out.
func release() -> void:
	_released = true


func _process(delta: float) -> void:
	for i in _ages.size():
		_ages[i] += delta
	while _ages.size() > 0 and _ages[0] > max_age:
		_ages.pop_front()
		_pts.pop_front()
	_im.clear_surfaces()
	if _pts.size() < 2:
		if _released:
			queue_free()
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var cam_pos := cam.global_position
	var n := _pts.size()
	_im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in n:
		var p := _pts[i]
		var tangent := _pts[mini(i + 1, n - 1)] - _pts[maxi(i - 1, 0)]
		if tangent.length_squared() < 0.000001:
			tangent = Vector3.FORWARD
		var side := tangent.cross(cam_pos - p)
		if side.length_squared() < 0.000001:
			side = Vector3.UP
		var life := 1.0 - clampf(_ages[i] / max_age, 0.0, 1.0)
		var w := width * pow(life, 0.6)
		side = side.normalized() * w
		var c := Color(1, 1, 1, life * life)
		var v := float(i) / float(n - 1)
		_im.surface_set_color(c)
		_im.surface_set_uv(Vector2(0.0, v))
		_im.surface_add_vertex(p - side)
		_im.surface_set_color(c)
		_im.surface_set_uv(Vector2(1.0, v))
		_im.surface_add_vertex(p + side)
	_im.surface_end()
