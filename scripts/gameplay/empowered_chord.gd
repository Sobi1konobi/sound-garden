extends Node3D
## The Empowered Chord: five black staff lines unroll from the traveler,
## rippling as they go, with the chord's notes (golden, like the ones on the
## main menu) riding them out. Every creature the staff reaches has its combo
## broken at once; a boss loses one round.
##
## Set `voices`, `targets` ([[node, distance], ...]) and `on_reach` before
## adding it; place it at the traveler's chest and turn it to face along the
## staff (-Z).

const ML := preload("res://scripts/world/mesh_lib.gd")
const FX := preload("res://scripts/gameplay/fx.gd")

const GOLD := Color(1.0, 0.86, 0.55)
const LINES := 5
const GAP := 0.42          # between staff lines
const SPEED := 15.0        # how fast the staff unrolls (m/s)
const RANGE := 24.0
const SEGS := 80
const START := 0.7         # the staff begins a little in front of you

var voices := 3
var targets: Array = []
var on_reach: Callable

var _t := 0.0
var _head := START
var _hold := -1.0          # >= 0 once the staff is fully out
var _fade := 1.0
var _mesh: ImmediateMesh
var _glow: ImmediateMesh
var _notes: Array[Node3D] = []
var _note_steps: Array[int] = []
var _burst := false


func _ready() -> void:
	var line_mat := StandardMaterial3D.new()
	line_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	line_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	line_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	line_mat.vertex_color_use_as_albedo = true
	line_mat.albedo_color = Color(1, 1, 1)
	var glow_mat := line_mat.duplicate() as StandardMaterial3D
	glow_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	glow_mat.no_depth_test = false
	_glow = ImmediateMesh.new()
	var gmi := MeshInstance3D.new()
	gmi.mesh = _glow
	gmi.material_override = glow_mat
	gmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(gmi)
	_mesh = ImmediateMesh.new()
	var mi := MeshInstance3D.new()
	mi.mesh = _mesh
	mi.material_override = line_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.sorting_offset = 1.0
	add_child(mi)

	# the notes: stacked thirds sit on lines (or in spaces) one above another
	var base := 2 if voices <= 3 else (1 if voices == 4 else 0)
	for k in voices:
		_note_steps.append(base + k * 2)
		var n := Node3D.new()
		add_child(n)
		var glyph := ML.mesh_instance(ML.note_glyph(0.8), ML.emissive(GOLD, 1.7, true), false)
		glyph.position = Vector3(0, -0.12, 0)
		glyph.name = "glyph"
		n.add_child(glyph)
		var halo := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(0.95, 0.95)
		halo.mesh = q
		var hm := FX.glow_quad_material(GOLD, 1.3)
		hm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		halo.material_override = hm
		halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(halo)
		n.add_child(FX.sparkles(GOLD.lightened(0.2), 0.22, 12))
		_notes.append(n)
	var l := OmniLight3D.new()
	l.light_color = GOLD
	l.light_energy = 2.0
	l.omni_range = 7.0
	l.shadow_enabled = false
	l.name = "light"
	add_child(l)
	targets.sort_custom(func(a, b): return float(a[1]) < float(b[1]))


## A point on staff line `line` (0 = bottom) at distance `s` along it. The
## staff unrolls ahead like a sheet of music laid out at a slight tilt (so it
## reads from behind), and the whole of it ripples together like a ribbon.
func _point(s: float, line: float) -> Vector3:
	var env := clampf((s - START) / 3.0, 0.0, 1.0)
	var lat := sin(s * 0.45 - _t * 3.6) * 0.5 * env
	var vert := sin(s * 0.62 - _t * 4.8 + 1.1) * 0.32 * env
	var twist := sin(s * 0.38 - _t * 3.0) * 0.1 * env
	var u := line - 2.0
	return Vector3(u * GAP + lat, vert + u * (0.12 + twist) - 0.2, -s)


func _process(delta: float) -> void:
	if _t == 0.0:
		# the cast: a golden ring rolls out around the traveler
		var world := get_parent()
		FX.sound_wave(world, global_position - Vector3(0, 0.9, 0), GOLD, 5.5, 0.8, 40, 2.2)
		FX.flash(world, global_position, GOLD, 2.2, 0.4, 2.5)
	_t += delta
	if _hold < 0.0:
		_head = minf(_head + SPEED * delta, RANGE)
		if _head >= RANGE:
			_hold = 0.0
	else:
		_hold += delta
		if _hold > 0.45 and not _burst:
			_burst = true
			_burst_notes()
		if _hold > 0.45:
			_fade = maxf(1.0 - (_hold - 0.45) / 1.1, 0.0)
			if _fade <= 0.0:
				queue_free()
				return
	_reach()
	_draw_staff()
	_place_notes()
	var l := get_node_or_null("light") as OmniLight3D
	if l != null:
		l.position = _point(_head, 2.0)
		l.light_energy = 2.0 * _fade * (0.0 if _burst else 1.0)


func _reach() -> void:
	while not targets.is_empty() and _head >= float(targets[0][1]):
		var e = targets.pop_front()[0]
		if not is_instance_valid(e):
			continue
		var tp: Vector3 = e.call("get_target_point") if e.has_method("get_target_point") else (e as Node3D).global_position
		var world := get_parent()
		FX.sparkle_burst(world, tp, GOLD, 34, 4.5, 0.22)
		FX.note_spray(world, tp, GOLD, 6, 2.4, 0.34)
		FX.flash(world, tp, GOLD, 2.6, 0.45, 2.6)
		FX.shock_ring(world, tp, GOLD, 2.6, 0.45)
		if on_reach.is_valid():
			on_reach.call(e)


func _draw_staff() -> void:
	_mesh.clear_surfaces()
	_glow.clear_surfaces()
	var span := _head - START
	if span < 0.05:
		return
	var cam := get_viewport().get_camera_3d()
	var eye := to_local(cam.global_position) if cam != null else Vector3(0, 2, 4)
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	_glow.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := maxi(int(SEGS * span / RANGE), 2)
	for line in LINES:
		var prev := _point(START, line)
		for i in n:
			var s := START + span * float(i + 1) / n
			var cur := _point(s, line)
			var s0 := START + span * float(i) / n
			# soft at both ends: it grows in at you and thins at the head
			var a0 := clampf((s0 - START) / 0.6, 0.0, 1.0) * clampf((_head - s0) / 1.2, 0.0, 1.0)
			var a1 := clampf((s - START) / 0.6, 0.0, 1.0) * clampf((_head - s) / 1.2, 0.0, 1.0)
			_ribbon(_mesh, prev, cur, eye, 0.065, Color(0.02, 0.015, 0.01, 0.95 * a0 * _fade), Color(0.02, 0.015, 0.01, 0.95 * a1 * _fade))
			_ribbon(_glow, prev, cur, eye, 0.16, Color(GOLD.r, GOLD.g, GOLD.b, 0.2 * a0 * _fade), Color(GOLD.r, GOLD.g, GOLD.b, 0.2 * a1 * _fade))
			prev = cur
	_mesh.surface_end()
	_glow.surface_end()


func _ribbon(m: ImmediateMesh, a: Vector3, b: Vector3, eye: Vector3, w: float, ca: Color, cb: Color) -> void:
	var side := (b - a).cross(eye - a)
	if side.length_squared() < 1e-8:
		return
	side = side.normalized() * w
	m.surface_set_color(ca)
	m.surface_add_vertex(a - side)
	m.surface_set_color(ca)
	m.surface_add_vertex(a + side)
	m.surface_set_color(cb)
	m.surface_add_vertex(b + side)
	m.surface_set_color(ca)
	m.surface_add_vertex(a - side)
	m.surface_set_color(cb)
	m.surface_add_vertex(b + side)
	m.surface_set_color(cb)
	m.surface_add_vertex(b - side)


func _place_notes() -> void:
	for k in _notes.size():
		var n := _notes[k]
		if _burst:
			n.visible = false
			continue
		# the low notes lead a touch, like the rolled chord you hear
		var s := maxf(_head - 0.6 - k * 0.45, START)
		var step := float(_note_steps[k])
		n.position = _point(s, step * 0.5)
		var bob := sin(_t * 9.0 + k * 1.3)
		n.scale = Vector3.ONE * clampf((_head - START) / 1.5, 0.2, 1.0) * (1.0 + 0.08 * bob)
		var g := n.get_node("glyph") as Node3D
		g.rotation.y = sin(_t * 3.0 + k) * 0.6
		g.rotation.z = bob * 0.15


func _burst_notes() -> void:
	var world := get_parent()
	for n in _notes:
		var p := n.global_position
		FX.sparkle_burst(world, p, GOLD, 18, 3.0, 0.18)
		FX.note_spray(world, p, GOLD, 3, 2.0, 0.3)
	FX.flash(world, _notes[int(_notes.size() * 0.5)].global_position, GOLD, 2.0, 0.4, 2.0)
