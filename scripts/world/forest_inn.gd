extends RefCounted
## The Resting Note: a two-storey timber-framed inn at the start of the
## Verdant Forest (it replaces the little Traveler's Rest hut). Plastered
## walls in a dark timber frame, an overhanging upper floor, steep shingled
## roofs with a front cross gable, two stone chimneys, a porch awning over a
## plank deck with tables outside.
##
## Inside, the ground floor is a taproom: a long bar with shelves of bottles
## behind it, kegs, bar stools, round tables with stools, a fireplace and a
## staircase. Upstairs a corridor runs along the back past three guest rooms,
## their doors left open: each has a bed and a nightstand with a lit candle.
## Everything you'd bump into is solid.
##
## Built in the root's own space: +Z is the front (the door), y = 0 is the
## ground under the middle.

const ML := preload("res://scripts/world/mesh_lib.gd")
const FL := preload("res://scripts/world/flora.gd")
const FX := preload("res://scripts/gameplay/fx.gd")

const T := 0.3            # outer wall thickness
const GF_Y := 0.6         # ground floor (top of the boards)
const UF_Y := 4.2         # upper floor (top of the boards)
const TOP_Y := 7.2        # top of the upper walls
const GW := 5.5           # ground floor half width (outer face)
const GD := 4.0           # ground floor half depth
const UW := 6.0           # upper floor half width (it overhangs)
const UD := 4.5           # upper floor half depth
const CORR_Z := -2.8      # upstairs: the corridor wall
const ROOM_X := [-6.0, -2.87, 0.27, 3.4]   # upstairs: room partitions
const STAIR_X0 := 3.5
const STAIR_X1 := 5.2
const STAIR_Z0 := 2.7     # foot of the stairs
const STAIR_Z1 := -2.8    # top of the stairs

var root: Node3D
var m: Dictionary = {}
var ground: Callable      # (local x, local z) -> local ground height
var _rng := RandomNumberGenerator.new()


## `parent` is the positioned, rotated root; `ground_fn(x, z)` gives the
## ground height in that root's space.
static func build(parent: Node3D, ground_fn: Callable) -> void:
	var inn := new()
	inn.ground = ground_fn
	inn._build(parent)


## Where the big chimney's smoke comes out, in the inn's space.
static func smoke_pos() -> Vector3:
	var ridge_y := TOP_Y + (UD + 0.6) * tan(deg_to_rad(52.0))
	return Vector3(-UW - 0.7, ridge_y + 3.4, 0.7)


func gnd(x: float, z: float) -> float:
	return float(ground.call(x, z))


# ---------------------------------------------------------------- helpers

func _mat() -> void:
	var dark := Color(0.3, 0.2, 0.13)
	var darker := Color(0.14, 0.09, 0.06)
	m["frame_y"] = ML.shader_mat("res://shaders/wood.gdshader", {"grain_axis": Vector3(0, 1, 0), "wood_color": dark, "wood_dark": darker})
	m["frame_x"] = ML.shader_mat("res://shaders/wood.gdshader", {"grain_axis": Vector3(1, 0, 0), "wood_color": dark, "wood_dark": darker})
	m["frame_z"] = ML.shader_mat("res://shaders/wood.gdshader", {"grain_axis": Vector3(0, 0, 1), "wood_color": dark, "wood_dark": darker})
	m["boards"] = ML.shader_mat("res://shaders/wood.gdshader", {"grain_axis": Vector3(1, 0, 0), "plank_axis": Vector3(0, 0, 1), "plank_width": 0.22, "wood_color": Color(0.55, 0.38, 0.24), "wood_dark": Color(0.3, 0.2, 0.12)})
	m["boards_z"] = ML.shader_mat("res://shaders/wood.gdshader", {"grain_axis": Vector3(0, 0, 1), "plank_axis": Vector3(1, 0, 0), "plank_width": 0.22, "wood_color": Color(0.55, 0.38, 0.24), "wood_dark": Color(0.3, 0.2, 0.12)})
	m["deck"] = ML.shader_mat("res://shaders/wood.gdshader", {"grain_axis": Vector3(1, 0, 0), "plank_axis": Vector3(0, 0, 1), "plank_width": 0.28, "wood_color": Color(0.5, 0.36, 0.24), "wood_dark": Color(0.26, 0.17, 0.1)})
	m["furn"] = ML.shader_mat("res://shaders/wood.gdshader", {"grain_axis": Vector3(1, 0, 0), "wood_color": Color(0.48, 0.32, 0.19), "wood_dark": Color(0.25, 0.15, 0.08)})
	m["furn_y"] = ML.shader_mat("res://shaders/wood.gdshader", {"grain_axis": Vector3(0, 1, 0), "wood_color": Color(0.48, 0.32, 0.19), "wood_dark": Color(0.25, 0.15, 0.08)})
	m["bar_top"] = ML.shader_mat("res://shaders/wood.gdshader", {"grain_axis": Vector3(1, 0, 0), "wood_color": Color(0.36, 0.22, 0.12), "wood_dark": Color(0.16, 0.09, 0.04)})
	m["plaster"] = ML.shader_mat("res://shaders/rock.gdshader", {"stone_color": Color(0.9, 0.85, 0.74), "moss_amount": 0.04, "bump_strength": 0.5})
	m["plaster_in"] = ML.shader_mat("res://shaders/rock.gdshader", {"stone_color": Color(0.86, 0.79, 0.66), "moss_amount": 0.0, "bump_strength": 0.4})
	m["shingle"] = ML.shader_mat("res://shaders/rock.gdshader", {"stone_color": Color(0.46, 0.38, 0.32), "moss_amount": 0.35, "masonry": 1.0, "block_size": Vector2(0.42, 0.2)})
	m["stone"] = ML.shader_mat("res://shaders/rock.gdshader", {"stone_color": Color(0.6, 0.58, 0.54), "moss_amount": 0.3, "masonry": 1.0, "block_size": Vector2(0.7, 0.34)})
	m["hearth"] = ML.shader_mat("res://shaders/rock.gdshader", {"stone_color": Color(0.56, 0.52, 0.48), "moss_amount": 0.0, "masonry": 1.0, "block_size": Vector2(0.5, 0.25)})
	m["iron"] = ML.std(Color(0.12, 0.11, 0.1), 0.5, 0.7)
	m["brass"] = ML.std(Color(0.78, 0.6, 0.3), 0.3, 0.9)
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.95, 0.82, 0.58, 0.38)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.08
	glass.metallic_specular = 0.9
	glass.emission_enabled = true
	glass.emission = Color(1.0, 0.72, 0.4)
	glass.emission_energy_multiplier = 0.25
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	m["glass"] = glass
	m["flame"] = ML.emissive(Color(1.0, 0.68, 0.3), 2.4)
	m["wax"] = ML.std(Color(0.95, 0.9, 0.78), 0.6)
	m["linen"] = ML.std(Color(0.94, 0.92, 0.86), 0.95)


func box(size: Vector3, pos: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO, solid: bool = false) -> MeshInstance3D:
	var mi := ML.mesh_instance(ML.box(size), mat)
	mi.position = pos
	mi.rotation = rot
	root.add_child(mi)
	if solid:
		sbox(size, pos, rot)
	return mi


func sbox(size: Vector3, pos: Vector3, rot: Vector3 = Vector3.ZERO) -> void:
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	body.add_child(cs)
	body.position = pos
	body.rotation = rot
	root.add_child(body)


func scyl(radius: float, height: float, pos: Vector3) -> void:
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var cy := CylinderShape3D.new()
	cy.radius = radius
	cy.height = height
	cs.shape = cy
	body.add_child(cs)
	body.position = pos
	root.add_child(body)


func cyl(r_top: float, r_bot: float, h: float, pos: Vector3, mat: Material, segs: int = 12, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := ML.mesh_instance(ML.cylinder(r_top, r_bot, h, segs), mat)
	mi.position = pos
	mi.rotation = rot
	root.add_child(mi)
	return mi


func light(pos: Vector3, color: Color, energy: float, rng: float) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = rng
	l.shadow_enabled = false
	l.position = pos
	root.add_child(l)
	return l


## A wall along X (at depth z) from x0 to x1, y0 up by h, with openings
## [x_centre, width, bottom (above y0), height]. Solid, plastered.
func wall_x(z: float, x0: float, x1: float, y0: float, h: float, openings: Array, thick: float = T, mat_key: String = "plaster") -> void:
	var cuts := openings.duplicate()
	cuts.sort_custom(func(a, b): return a[0] < b[0])
	var cur := x0
	for o in cuts:
		var oc: float = o[0]
		var ow: float = o[1]
		var ob: float = o[2]
		var oh: float = o[3]
		var a := oc - ow * 0.5
		var b := oc + ow * 0.5
		if a - cur > 0.01:
			box(Vector3(a - cur, h, thick), Vector3((cur + a) * 0.5, y0 + h * 0.5, z), m[mat_key], Vector3.ZERO, true)
		if ob > 0.01:
			box(Vector3(ow, ob, thick), Vector3(oc, y0 + ob * 0.5, z), m[mat_key], Vector3.ZERO, true)
		var top := h - ob - oh
		if top > 0.01:
			box(Vector3(ow, top, thick), Vector3(oc, y0 + ob + oh + top * 0.5, z), m[mat_key], Vector3.ZERO, true)
		cur = b
	if x1 - cur > 0.01:
		box(Vector3(x1 - cur, h, thick), Vector3((cur + x1) * 0.5, y0 + h * 0.5, z), m[mat_key], Vector3.ZERO, true)


## A wall along Z (at x) from z0 to z1; openings are [z_centre, width, bottom, height].
func wall_z(x: float, z0: float, z1: float, y0: float, h: float, openings: Array, thick: float = T, mat_key: String = "plaster") -> void:
	var cuts := openings.duplicate()
	cuts.sort_custom(func(a, b): return a[0] < b[0])
	var cur := z0
	for o in cuts:
		var oc: float = o[0]
		var ow: float = o[1]
		var ob: float = o[2]
		var oh: float = o[3]
		var a := oc - ow * 0.5
		var b := oc + ow * 0.5
		if a - cur > 0.01:
			box(Vector3(thick, h, a - cur), Vector3(x, y0 + h * 0.5, (cur + a) * 0.5), m[mat_key], Vector3.ZERO, true)
		if ob > 0.01:
			box(Vector3(thick, ob, ow), Vector3(x, y0 + ob * 0.5, oc), m[mat_key], Vector3.ZERO, true)
		var top := h - ob - oh
		if top > 0.01:
			box(Vector3(thick, top, ow), Vector3(x, y0 + ob + oh + top * 0.5, oc), m[mat_key], Vector3.ZERO, true)
		cur = b
	if z1 - cur > 0.01:
		box(Vector3(thick, h, z1 - cur), Vector3(x, y0 + h * 0.5, (cur + z1) * 0.5), m[mat_key], Vector3.ZERO, true)


## The dark timber frame on the outside of a wall: sill, plate, posts either
## side of every opening and between, a mid rail, and braces in the wide
## panels. `axis` "x" walls face +/-Z (out = sign), "z" walls face +/-X.
func frame(axis: String, at: float, out: float, a0: float, a1: float, y0: float, h: float, openings: Array) -> void:
	var off := at + out * (T * 0.5 + 0.04)
	var posts: Array[float] = [a0 + 0.12, a1 - 0.12]
	for o in openings:
		var oc: float = o[0]
		var ow: float = o[1]
		posts.append(oc - ow * 0.5 - 0.1)
		posts.append(oc + ow * 0.5 + 0.1)
	posts.sort()
	# fill wide gaps with more posts (and braces)
	var extra: Array[float] = []
	var braces: Array = []
	for i in posts.size() - 1:
		var gap := posts[i + 1] - posts[i]
		var inside_opening := false
		for o in openings:
			var oc2: float = o[0]
			if absf((posts[i] + posts[i + 1]) * 0.5 - oc2) < 0.05 + float(o[1]) * 0.5:
				inside_opening = true
		if inside_opening:
			continue
		if gap > 1.9:
			var n := int(gap / 1.5)
			for k in range(1, n + 1):
				extra.append(lerpf(posts[i], posts[i + 1], float(k) / (n + 1)))
		if gap > 0.9:
			braces.append([posts[i], posts[i + 1]])
	posts.append_array(extra)
	var fy := "frame_y"
	for p in posts:
		if axis == "x":
			box(Vector3(0.22, h, 0.12), Vector3(p, y0 + h * 0.5, off), m[fy])
		else:
			box(Vector3(0.12, h, 0.22), Vector3(off, y0 + h * 0.5, p), m[fy])
	# sill, plate and a mid rail (broken around openings)
	var span_len := a1 - a0
	var mid := (a0 + a1) * 0.5
	if axis == "x":
		box(Vector3(span_len, 0.22, 0.14), Vector3(mid, y0 + h - 0.1, off), m["frame_x"])
	else:
		box(Vector3(0.14, 0.22, span_len), Vector3(off, y0 + h - 0.1, mid), m["frame_z"])
	var cur := a0
	var spans: Array = []
	for o in openings:
		if float(o[2]) < 0.05:
			spans.append([cur, float(o[0]) - float(o[1]) * 0.5])
			cur = float(o[0]) + float(o[1]) * 0.5
	spans.append([cur, a1])
	for sp in spans:
		var s0: float = sp[0]
		var s1: float = sp[1]
		if s1 - s0 < 0.05:
			continue
		if axis == "x":
			box(Vector3(s1 - s0, 0.22, 0.14), Vector3((s0 + s1) * 0.5, y0 + 0.1, off), m["frame_x"])
		else:
			box(Vector3(0.14, 0.22, s1 - s0), Vector3(off, y0 + 0.1, (s0 + s1) * 0.5), m["frame_z"])
	# braces across the plain panels
	for br in braces:
		var p0: float = br[0]
		var p1: float = br[1]
		var w := p1 - p0
		var ang := atan2(h - 0.3, w)
		var blen := sqrt(w * w + (h - 0.3) * (h - 0.3))
		var c := (p0 + p1) * 0.5
		var flip := 1.0 if int(c * 3.0) % 2 == 0 else -1.0
		if axis == "x":
			box(Vector3(blen, 0.16, 0.1), Vector3(c, y0 + h * 0.5, off), m["frame_x"], Vector3(0, 0, ang * flip))
		else:
			box(Vector3(0.1, 0.16, blen), Vector3(off, y0 + h * 0.5, c), m["frame_z"], Vector3(ang * flip, 0, 0))


## Glass, a dark frame with a cross of glazing bars, and a sill, set in an
## opening. `axis` as above; `out` is the outward side.
func window(axis: String, at: float, out: float, c: float, y: float, w: float, h: float, flush: bool = false) -> void:
	var g := Node3D.new()
	g.position = Vector3(c, y, at) if axis == "x" else Vector3(at, y, c)
	g.rotation.y = (0.0 if out > 0.0 else PI) if axis == "x" else (PI * 0.5 if out > 0.0 else -PI * 0.5)
	root.add_child(g)
	var pane := ML.mesh_instance(ML.box(Vector3(w, h, 0.04)), m["glass"], false)
	if flush:
		# set into a solid wall: a dark backing with the glass on the face
		pane.position.z = T * 0.5 + 0.03
		var back := ML.mesh_instance(ML.box(Vector3(w, h, 0.02)), ML.emissive(Color(0.55, 0.36, 0.18), 0.5), false)
		back.position.z = T * 0.5 + 0.005
		g.add_child(back)
	else:
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(w, h, T)
		cs.shape = bs
		body.add_child(cs)
		g.add_child(body)
	g.add_child(pane)
	for s in [-1.0, 1.0]:
		var sv: float = s
		var fz := sv * (T * 0.5 + 0.03)
		for yy in [-h * 0.5, h * 0.5]:
			var bar := ML.mesh_instance(ML.box(Vector3(w + 0.2, 0.12, 0.1)), m["frame_x"])
			bar.position = Vector3(0, yy, fz)
			g.add_child(bar)
		for xx in [-w * 0.5, w * 0.5]:
			var bar2 := ML.mesh_instance(ML.box(Vector3(0.12, h + 0.2, 0.1)), m["frame_y"])
			bar2.position = Vector3(xx, 0, fz)
			g.add_child(bar2)
	# glazing bars (both faces) and an outside sill
	for k in 3:
		var gx := lerpf(-w * 0.5, w * 0.5, float(k + 1) / 4.0)
		var mb := ML.mesh_instance(ML.box(Vector3(0.04, h, 0.06)), m["frame_y"])
		mb.position = Vector3(gx, 0, pane.position.z)
		g.add_child(mb)
	var tb := ML.mesh_instance(ML.box(Vector3(w, 0.04, 0.06)), m["frame_x"])
	tb.position.z = pane.position.z
	g.add_child(tb)
	var sill := ML.mesh_instance(ML.box(Vector3(w + 0.4, 0.1, 0.32)), m["frame_x"])
	sill.position = Vector3(0, -h * 0.5 - 0.1, T * 0.5 + 0.12)
	g.add_child(sill)


func candle(pos: Vector3, with_light: bool = true, energy: float = 0.75) -> void:
	cyl(0.12, 0.14, 0.03, pos + Vector3(0, 0.015, 0), m["brass"], 12)
	cyl(0.04, 0.04, 0.2, pos + Vector3(0, 0.13, 0), m["wax"], 8)
	var fl := ML.mesh_instance(ML.sphere(0.03, 8, 6), m["flame"], false)
	fl.position = pos + Vector3(0, 0.26, 0)
	fl.scale = Vector3(1, 1.8, 1)
	root.add_child(fl)
	if with_light:
		light(pos + Vector3(0, 0.45, 0), Color(1.0, 0.7, 0.4), energy, 3.6)


func stool(pos: Vector3, h: float) -> void:
	cyl(0.24, 0.24, 0.07, pos + Vector3(0, h, 0), m["furn"], 14)
	for k in 3:
		var a := float(k) / 3.0 * TAU
		var leg := box(Vector3(0.06, h, 0.06), pos + Vector3(cos(a) * 0.15, h * 0.5, sin(a) * 0.15), m["furn_y"])
		leg.rotation = Vector3(sin(a) * 0.08, 0, -cos(a) * 0.08)
	box(Vector3(0.36, 0.04, 0.04), pos + Vector3(0, h * 0.35, 0), m["furn"])
	scyl(0.24, h + 0.05, pos + Vector3(0, (h + 0.05) * 0.5, 0))


func round_table(pos: Vector3, stools: int) -> void:
	cyl(0.6, 0.6, 0.07, pos + Vector3(0, 0.78, 0), m["furn"], 20)
	cyl(0.07, 0.09, 0.75, pos + Vector3(0, 0.38, 0), m["furn_y"], 10)
	cyl(0.32, 0.36, 0.06, pos + Vector3(0, 0.03, 0), m["furn"], 14)
	scyl(0.62, 0.82, pos + Vector3(0, 0.41, 0))
	for k in stools:
		var a := float(k) / stools * TAU + 0.4
		stool(pos + Vector3(cos(a) * 0.95, 0, sin(a) * 0.95), 0.5)
	# a mug or two and a candle
	mug(pos + Vector3(0.22, 0.815, 0.12))
	if stools > 2:
		mug(pos + Vector3(-0.25, 0.815, -0.1))
	candle(pos + Vector3(-0.05, 0.815, 0.25), false)


func mug(pos: Vector3) -> void:
	cyl(0.07, 0.065, 0.16, pos + Vector3(0, 0.08, 0), m["furn_y"], 10)
	var foam := cyl(0.068, 0.068, 0.02, pos + Vector3(0, 0.165, 0), ML.std(Color(0.97, 0.94, 0.86), 0.9), 10)
	foam.name = "foam"
	var h := ML.mesh_instance(ML.torus(0.04, 0.06), m["iron"])
	h.position = pos + Vector3(0.075, 0.08, 0)
	h.rotation.x = PI * 0.5
	root.add_child(h)


# ---------------------------------------------------------------- the build

func _build(parent: Node3D) -> void:
	_rng.seed = 4717
	root = parent
	_mat()
	_shell()
	_roof()
	_porch()
	_taproom()
	_stairs()
	_upstairs()
	_details()


func _shell() -> void:
	# stone footing: deep enough to meet the ground even on the slope
	var low := minf(minf(gnd(-GW, -GD), gnd(GW, -GD)), minf(gnd(-GW, GD), gnd(GW, GD)))
	var fh := GF_Y - low + 0.8
	box(Vector3(GW * 2.0 + 0.6, fh, GD * 2.0 + 0.6), Vector3(0, GF_Y - fh * 0.5, 0), m["stone"], Vector3.ZERO, true)
	# ground floor boards
	box(Vector3(GW * 2.0 - 0.4, 0.04, GD * 2.0 - 0.4), Vector3(0, GF_Y + 0.01, 0), m["boards"])
	var gh := UF_Y - 0.25 - GF_Y   # up to the underside of the upper floor
	# ground floor walls (door in front, windows all round)
	var front := [[0.0, 1.7, 0.0, 2.7], [-3.4, 1.5, 0.95, 1.35], [3.0, 1.2, 0.95, 1.35]]
	var back := [[1.4, 1.0, 1.1, 1.2], [4.4, 1.0, 1.0, 1.1]]
	var left := [[2.9, 1.0, 1.0, 1.3]]
	var right := []
	wall_x(GD - T * 0.5, -GW, GW, GF_Y, gh, front)
	wall_x(-GD + T * 0.5, -GW, GW, GF_Y, gh, back)
	wall_z(-GW + T * 0.5, -GD + T, GD - T, GF_Y, gh, left)
	wall_z(GW - T * 0.5, -GD + T, GD - T, GF_Y, gh, right)
	frame("x", GD - T * 0.5, 1.0, -GW, GW, GF_Y, gh, front)
	frame("x", -GD + T * 0.5, -1.0, -GW, GW, GF_Y, gh, back)
	frame("z", -GW + T * 0.5, -1.0, -GD, GD, GF_Y, gh, left)
	frame("z", GW - T * 0.5, 1.0, -GD, GD, GF_Y, gh, right)
	for o in front.slice(1):
		window("x", GD - T * 0.5, 1.0, o[0], GF_Y + float(o[2]) + float(o[3]) * 0.5, o[1], o[3])
	for o in back:
		window("x", -GD + T * 0.5, -1.0, o[0], GF_Y + float(o[2]) + float(o[3]) * 0.5, o[1], o[3])
	for o in left:
		window("z", -GW + T * 0.5, -1.0, o[0], GF_Y + float(o[2]) + float(o[3]) * 0.5, o[1], o[3])
	for o in right:
		window("z", GW - T * 0.5, 1.0, o[0], GF_Y + float(o[2]) + float(o[3]) * 0.5, o[1], o[3])
	# the door: frame, and the door itself swung open against the wall inside
	box(Vector3(0.2, 2.8, 0.36), Vector3(-0.95, GF_Y + 1.4, GD - T * 0.5), m["frame_y"])
	box(Vector3(0.2, 2.8, 0.36), Vector3(0.95, GF_Y + 1.4, GD - T * 0.5), m["frame_y"])
	box(Vector3(2.1, 0.22, 0.36), Vector3(0, GF_Y + 2.8, GD - T * 0.5), m["frame_x"])
	var door := box(Vector3(1.6, 2.6, 0.08), Vector3(-0.85 + 0.06, GF_Y + 1.3, GD - T - 0.8), m["boards_z"], Vector3(0, PI * 0.5 + 0.1, 0))
	door.position.x = -0.85 + 0.04
	for dy in [0.5, 2.1]:
		box(Vector3(0.05, 0.07, 1.0), Vector3(-0.76, GF_Y + float(dy), GD - T - 0.6), m["iron"])

	# the upper floor: boards over a slab (with the stairwell left open)
	var hole_x0: float = ROOM_X[3]
	var slab_y := UF_Y - 0.13
	box(Vector3(hole_x0 + UW, 0.26, UD * 2.0), Vector3((hole_x0 - UW) * 0.5, slab_y, 0), m["boards"], Vector3.ZERO, true)
	box(Vector3(UW - hole_x0, 0.26, UD + CORR_Z), Vector3((hole_x0 + UW) * 0.5, slab_y, (-UD + CORR_Z) * 0.5), m["boards"], Vector3.ZERO, true)
	# ceiling joists under it
	for k in 7:
		var jx := lerpf(-GW + 0.6, GW - 0.6, float(k) / 6.0)
		if jx > hole_x0 - 0.1 and jx < UW:
			box(Vector3(0.22, 0.26, CORR_Z + GD - 0.3), Vector3(jx, UF_Y - 0.39, (-GD + 0.3 + CORR_Z) * 0.5), m["frame_z"])
			continue
		box(Vector3(0.22, 0.26, GD * 2.0 - 0.6), Vector3(jx, UF_Y - 0.39, 0), m["frame_z"])
	# jetty brackets under the overhang
	for bx in [-GW + 0.3, -3.2, 3.2, GW - 0.3]:
		box(Vector3(0.2, 0.2, 0.75), Vector3(bx, UF_Y - 0.45, GD + 0.2), m["frame_z"], Vector3(-0.6, 0, 0))
	for k in 4:
		var bz := lerpf(-GD + 0.4, GD - 0.4, float(k) / 3.0)
		for s in [-1.0, 1.0]:
			box(Vector3(0.75, 0.2, 0.2), Vector3(float(s) * (GW + 0.2), UF_Y - 0.45, bz), m["frame_x"], Vector3(0, 0, float(s) * 0.6))

	# the upper floor's outer walls
	var uh := TOP_Y - UF_Y
	var room_c: Array[float] = []
	for i in 3:
		room_c.append((float(ROOM_X[i]) + float(ROOM_X[i + 1])) * 0.5)
	var ufront := [[room_c[0], 1.2, 0.9, 1.3], [room_c[1], 1.2, 0.9, 1.3], [room_c[2], 1.2, 0.9, 1.3], [4.7, 0.9, 0.9, 1.3]]
	var uback := [[-3.4, 1.0, 1.0, 1.1], [1.2, 1.0, 1.0, 1.1]]
	var uleft := [[3.0, 1.0, 0.9, 1.3]]
	var uright := [[0.6, 1.0, 1.4, 1.1]]
	wall_x(UD - T * 0.5, -UW, UW, UF_Y, uh, ufront)
	wall_x(-UD + T * 0.5, -UW, UW, UF_Y, uh, uback)
	wall_z(-UW + T * 0.5, -UD + T, UD - T, UF_Y, uh, uleft)
	wall_z(UW - T * 0.5, -UD + T, UD - T, UF_Y, uh, uright)
	frame("x", UD - T * 0.5, 1.0, -UW, UW, UF_Y, uh, ufront)
	frame("x", -UD + T * 0.5, -1.0, -UW, UW, UF_Y, uh, uback)
	frame("z", -UW + T * 0.5, -1.0, -UD, UD, UF_Y, uh, uleft)
	frame("z", UW - T * 0.5, 1.0, -UD, UD, UF_Y, uh, uright)
	for o in ufront:
		window("x", UD - T * 0.5, 1.0, o[0], UF_Y + float(o[2]) + float(o[3]) * 0.5, o[1], o[3])
	for o in uback:
		window("x", -UD + T * 0.5, -1.0, o[0], UF_Y + float(o[2]) + float(o[3]) * 0.5, o[1], o[3])
	for o in uleft:
		window("z", -UW + T * 0.5, -1.0, o[0], UF_Y + float(o[2]) + float(o[3]) * 0.5, o[1], o[3])
	for o in uright:
		window("z", UW - T * 0.5, 1.0, o[0], UF_Y + float(o[2]) + float(o[3]) * 0.5, o[1], o[3])
	# a flat ceiling upstairs (the roof space above is closed off)
	box(Vector3(UW * 2.0, 0.16, UD * 2.0), Vector3(0, TOP_Y + 0.02, 0), m["boards"], Vector3.ZERO, true)
	for k in 6:
		var cx := lerpf(-UW + 0.6, UW - 0.6, float(k) / 5.0)
		box(Vector3(0.2, 0.22, UD * 2.0 - 0.6), Vector3(cx, TOP_Y - 0.12, 0), m["frame_z"])


func _roof() -> void:
	var pitch := deg_to_rad(52.0)
	var run := UD + 0.6
	var rise := run * tan(pitch)
	var ridge_y := TOP_Y + rise
	var slope_len := run / cos(pitch) + 0.5
	for s in [-1.0, 1.0]:
		var sv: float = s
		var c := Vector3(0, TOP_Y + rise * 0.5 + 0.12, sv * run * 0.5)
		box(Vector3(UW * 2.0 + 1.2, 0.32, slope_len), c, m["shingle"], Vector3(sv * pitch, 0, 0), true)
		# a timber barge board along the eaves
		var eave := box(Vector3(UW * 2.0 + 1.3, 0.18, 0.28), Vector3(0, TOP_Y - 0.05, sv * (run + 0.15)), m["frame_x"])
		eave.rotation.x = sv * pitch
	box(Vector3(UW * 2.0 + 1.4, 0.36, 0.42), Vector3(0, ridge_y + 0.2, 0), m["frame_x"], Vector3.ZERO, true)
	# gable ends: plastered triangles in the timber frame
	for s in [-1.0, 1.0]:
		var sv2: float = s
		var pm := PrismMesh.new()
		pm.size = Vector3(run * 2.0 - 0.6, rise - 0.3, T)
		var gable := ML.mesh_instance(pm, m["plaster"])
		gable.position = Vector3(sv2 * (UW - T * 0.5), TOP_Y + (rise - 0.3) * 0.5, 0)
		gable.rotation.y = PI * 0.5
		root.add_child(gable)
		# king post and collar in the gable
		box(Vector3(0.14, rise - 0.6, 0.22), Vector3(sv2 * (UW + 0.02), TOP_Y + (rise - 0.6) * 0.5, 0), m["frame_y"])
		box(Vector3(0.14, 0.2, run * 1.1), Vector3(sv2 * (UW + 0.02), TOP_Y + rise * 0.4, 0), m["frame_z"])
		# a small window high in each gable
		window("z", sv2 * (UW - T * 0.5), sv2, -1.5, TOP_Y + 1.4, 0.8, 0.9, true)
	# the cross gable over the middle of the front
	var cg_half := 2.7
	var cg_rise := cg_half * tan(pitch)
	var pm2 := PrismMesh.new()
	pm2.size = Vector3(cg_half * 2.0, cg_rise, T)
	var cg := ML.mesh_instance(pm2, m["plaster"])
	cg.position = Vector3(0, TOP_Y + cg_rise * 0.5, UD - T * 0.5)
	root.add_child(cg)
	box(Vector3(cg_half * 2.0 + 0.2, 0.2, 0.16), Vector3(0, TOP_Y + 0.1, UD + 0.05), m["frame_x"])
	box(Vector3(0.18, cg_rise - 0.4, 0.14), Vector3(-0.75, TOP_Y + (cg_rise - 0.4) * 0.5, UD + 0.05), m["frame_y"])
	box(Vector3(0.18, cg_rise - 0.4, 0.14), Vector3(0.75, TOP_Y + (cg_rise - 0.4) * 0.5, UD + 0.05), m["frame_y"])
	window("x", UD - T * 0.5, 1.0, 0.0, TOP_Y + 1.35, 0.9, 1.0, true)
	var cg_slope := cg_half / cos(pitch) + 0.45
	var cg_len := 4.6
	for s in [-1.0, 1.0]:
		var sv3: float = s
		var c2 := Vector3(sv3 * cg_half * 0.5, TOP_Y + cg_rise * 0.5 + 0.12, UD + 0.55 - cg_len * 0.5)
		box(Vector3(cg_slope, 0.3, cg_len), c2, m["shingle"], Vector3(0, 0, -sv3 * pitch), true)
	box(Vector3(0.34, 0.3, cg_len), Vector3(0, TOP_Y + cg_rise + 0.18, UD + 0.55 - cg_len * 0.5), m["frame_z"])
	# a finial on the cross gable and on each end of the main ridge
	for p in [Vector3(0, TOP_Y + cg_rise + 0.5, UD + 0.5), Vector3(-UW - 0.6, ridge_y + 0.5, 0), Vector3(UW + 0.6, ridge_y + 0.5, 0)]:
		cyl(0.03, 0.09, 0.9, p, m["frame_y"], 8)

	# chimneys: a big one on the left end (the fireplace), a small one at the back right
	box(Vector3(1.5, ridge_y + 3.2, 1.6), Vector3(-UW - 0.7, (ridge_y + 3.2) * 0.5 - 0.6, 0.7), m["stone"], Vector3.ZERO, true)
	box(Vector3(0.6, 4.0, 1.6), Vector3(-GW - 0.25, GF_Y + 1.8, 0.7), m["stone"], Vector3.ZERO, true)
	box(Vector3(1.8, 0.25, 1.9), Vector3(-UW - 0.7, ridge_y + 2.65, 0.7), m["stone"])
	for pz in [0.4, 1.0]:
		cyl(0.17, 0.21, 0.55, Vector3(-UW - 0.7, ridge_y + 3.05, pz), ML.std(Color(0.55, 0.3, 0.22), 0.8))
	# a little pennant on a rod above the big chimney
	cyl(0.03, 0.03, 1.8, Vector3(-UW - 1.25, ridge_y + 3.5, 1.35), m["iron"], 6)
	var pennant := box(Vector3(0.7, 0.34, 0.03), Vector3(-UW - 0.9, ridge_y + 4.15, 1.35), ML.std(Color(0.7, 0.18, 0.15), 0.8))
	pennant.rotation.y = 0.2
	box(Vector3(1.0, 4.4, 1.0), Vector3(3.6, ridge_y - 1.5, -2.6), m["stone"], Vector3.ZERO, true)
	box(Vector3(1.2, 0.2, 1.2), Vector3(3.6, ridge_y + 0.75, -2.6), m["stone"])


func _porch() -> void:
	# the plank deck in front, on stout posts, with steps down
	var dz0 := GD
	var dz1 := GD + 3.8
	box(Vector3(GW * 2.0 + 2.0, 0.22, dz1 - dz0), Vector3(0, GF_Y - 0.11, (dz0 + dz1) * 0.5), m["deck"], Vector3.ZERO, true)
	box(Vector3(GW * 2.0 + 2.0, 0.3, 0.2), Vector3(0, GF_Y - 0.3, dz1 - 0.1), m["frame_x"])
	for x in [-GW - 0.9, -2.0, 2.0, GW + 0.9]:
		for z in [dz0 + 0.3, dz1 - 0.2]:
			var ph := GF_Y - gnd(float(x), float(z)) + 0.3
			box(Vector3(0.28, ph, 0.28), Vector3(float(x), GF_Y - ph * 0.5, float(z)), m["frame_y"])
	var drop := maxf(GF_Y - gnd(0.0, dz1 + 1.0), 0.2)
	var n_steps := maxi(int(ceil(drop / 0.2)), 1)
	var tread := 0.36
	for k in n_steps:
		var top := GF_Y - drop * float(k + 1) / (n_steps + 1)
		var sh := top - (GF_Y - drop) + 0.3
		box(Vector3(3.0, sh, tread), Vector3(0, top - sh * 0.5, dz1 + tread * (k + 0.5)), m["deck"])
	# walkable ramp over the steps
	var srun := tread * n_steps + 0.2
	var sang := atan2(drop, srun)
	var slen := sqrt(drop * drop + srun * srun)
	sbox(Vector3(3.0, 0.2, slen), Vector3(0, GF_Y - drop * 0.5 - 0.1, dz1 + srun * 0.5), Vector3(sang, 0, 0))
	# the awning over it on carved posts
	var aw_pitch := deg_to_rad(16.0)
	var aw_len := 3.4
	var aw_y := UF_Y - 0.4
	box(Vector3(GW * 2.0 + 2.2, 0.16, aw_len), Vector3(0, aw_y - sin(aw_pitch) * aw_len * 0.5, GD + 0.5 + aw_len * 0.5 * cos(aw_pitch)), m["shingle"], Vector3(aw_pitch, 0, 0), true)
	var post_z := GD + 3.3
	var post_top := aw_y - sin(aw_pitch) * (post_z - GD - 0.5) - 0.08
	for x in [-GW - 0.6, -1.9, 1.9, GW + 0.6]:
		var xv: float = x
		var ph := post_top - GF_Y
		box(Vector3(0.24, ph, 0.24), Vector3(xv, GF_Y + ph * 0.5, post_z), m["frame_y"], Vector3.ZERO, true)
		for s in [-1.0, 1.0]:
			box(Vector3(0.12, 0.7, 0.12), Vector3(xv + float(s) * 0.3, post_top - 0.3, post_z), m["frame_y"], Vector3(0, 0, -float(s) * 0.7))
	box(Vector3(GW * 2.0 + 1.6, 0.22, 0.24), Vector3(0, post_top - 0.05, post_z), m["frame_x"])
	# tables and benches out on the deck, barrels by the wall
	for sx in [-1.0, 1.0]:
		var tx: float = sx * 4.4
		var tz := GD + 1.8
		box(Vector3(1.6, 0.08, 0.85), Vector3(tx, GF_Y + 0.78, tz), m["furn"], Vector3.ZERO, true)
		for lx in [-0.65, 0.65]:
			box(Vector3(0.1, 0.74, 0.7), Vector3(tx + float(lx), GF_Y + 0.37, tz), m["furn_y"])
		for bz in [-0.75, 0.75]:
			box(Vector3(1.6, 0.07, 0.32), Vector3(tx, GF_Y + 0.46, tz + float(bz)), m["furn"], Vector3.ZERO, true)
			for lx2 in [-0.6, 0.6]:
				box(Vector3(0.07, 0.44, 0.26), Vector3(tx + float(lx2), GF_Y + 0.22, tz + float(bz)), m["furn_y"])
		mug(Vector3(tx - 0.3, GF_Y + 0.82, tz + 0.1))
		mug(Vector3(tx + 0.35, GF_Y + 0.82, tz - 0.15))
	for k in 3:
		_barrel(Vector3(GW + 0.3 + (k % 2) * 0.1, GF_Y, GD + 0.45 + k * 0.85))
	_barrel(Vector3(-GW - 0.3, GF_Y, GD + 0.5))
	# lanterns under the awning either side of the door
	for x in [-1.3, 1.3]:
		var lp := Vector3(float(x), GF_Y + 2.45, GD + 0.45)
		box(Vector3(0.36, 0.08, 0.36), lp + Vector3(0, 0.3, 0), m["iron"])
		box(Vector3(0.05, 0.05, 0.45), lp + Vector3(0, 0.36, -0.22), m["iron"])
		box(Vector3(0.3, 0.45, 0.3), lp, ML.emissive(Color(1.0, 0.75, 0.4), 1.8))
		box(Vector3(0.36, 0.06, 0.36), lp - Vector3(0, 0.26, 0), m["iron"])
		light(lp + Vector3(0, 0, 0.3), Color(1.0, 0.72, 0.42), 1.2, 6.5)


func _barrel(base: Vector3) -> void:
	var bb := FL.Buf.new()
	FL._lathe(bb, Vector3.ZERO, Vector3.UP, [Vector2(0.0, 0.0), Vector2(0.36, 0.0), Vector2(0.42, 0.25), Vector2(0.45, 0.5), Vector2(0.42, 0.75), Vector2(0.36, 1.0), Vector2(0.0, 1.0)], 16, Color(1, 1, 1), Color(1, 1, 1))
	var barrel := ML.mesh_instance(bb.to_mesh(), ML.shader_mat("res://shaders/wood.gdshader", {"grain_axis": Vector3(0, 1, 0), "plank_axis": Vector3(1, 0, 0.6), "plank_width": 0.16, "wood_color": Color(0.6, 0.42, 0.26)}))
	barrel.position = base
	root.add_child(barrel)
	for hy in [0.15, 0.85]:
		var ring := ML.mesh_instance(ML.torus(0.38, 0.44), m["iron"])
		ring.position = base + Vector3(0, float(hy), 0)
		root.add_child(ring)
	scyl(0.45, 1.0, base + Vector3(0, 0.5, 0))


func _taproom() -> void:
	var f := GF_Y
	var back_in := -GD + T     # inner face of the back wall
	# the bar: a long counter across the back left, a brass rail, taps and mugs
	var bar_x0 := -GW + T + 0.2
	var bar_x1 := 0.9
	var bar_z := -2.05
	var bl := bar_x1 - bar_x0
	var bc := (bar_x0 + bar_x1) * 0.5
	box(Vector3(bl, 1.02, 0.62), Vector3(bc, f + 0.51, bar_z), m["boards_z"], Vector3.ZERO, true)
	box(Vector3(bl + 0.12, 0.08, 0.78), Vector3(bc, f + 1.06, bar_z), m["bar_top"])
	for k in int(bl / 0.9) + 1:
		box(Vector3(0.12, 0.9, 0.06), Vector3(bar_x0 + 0.1 + k * 0.9, f + 0.5, bar_z + 0.33), m["frame_y"])
	cyl(0.025, 0.025, bl, Vector3(bc, f + 0.18, bar_z + 0.42), m["brass"], 6, Vector3(0, 0, PI * 0.5))
	for k in 3:
		var tx := bar_x0 + 1.0 + k * 0.45
		cyl(0.05, 0.05, 0.38, Vector3(tx, f + 1.29, bar_z - 0.18), m["brass"], 8)
		var spout := cyl(0.025, 0.025, 0.18, Vector3(tx, f + 1.43, bar_z - 0.1), m["brass"], 6)
		spout.rotation.x = PI * 0.5
		box(Vector3(0.06, 0.22, 0.06), Vector3(tx, f + 1.58, bar_z - 0.18), ML.std(Color(0.12, 0.08, 0.05), 0.6))
	for k in 4:
		mug(Vector3(bar_x0 + 2.6 + k * 0.55, f + 1.1, bar_z + 0.12))
	# behind the bar: shelves of bottles on the back wall
	var sh_x0 := -GW + T + 0.1
	var sh_x1 := 0.7
	var sw := sh_x1 - sh_x0
	var sc := (sh_x0 + sh_x1) * 0.5
	var shelf_ys := [1.45, 2.05, 2.65]
	for sy in shelf_ys:
		box(Vector3(sw, 0.05, 0.36), Vector3(sc, f + float(sy), back_in + 0.18), m["furn"])
	for k in 5:
		box(Vector3(0.06, 1.45, 0.34), Vector3(lerpf(sh_x0 + 0.05, sh_x1 - 0.05, float(k) / 4.0), f + 2.05, back_in + 0.18), m["furn_y"])
	box(Vector3(sw, 0.9, 0.34), Vector3(sc, f + 0.45, back_in + 0.18), m["boards_z"], Vector3.ZERO, true)
	box(Vector3(sw, 0.05, 0.38), Vector3(sc, f + 0.92, back_in + 0.18), m["bar_top"])
	_bottles(sh_x0 + 0.1, sh_x1 - 0.1, shelf_ys, back_in + 0.18)
	# kegs racked on their sides at the end of the bar
	var keg_mat := ML.shader_mat("res://shaders/wood.gdshader", {"grain_axis": Vector3(0, 0, 1), "plank_axis": Vector3(1, 0, 0), "plank_width": 0.14, "wood_color": Color(0.58, 0.4, 0.24)})
	for k in 2:
		var kp := Vector3(2.6, f + 0.42 + k * 0.8, back_in + 0.5)
		cyl(0.36, 0.36, 0.8, kp, keg_mat, 14, Vector3(PI * 0.5, 0, 0))
		for hz in [-0.28, 0.28]:
			var hoop := ML.mesh_instance(ML.torus(0.36, 0.4), m["iron"])
			hoop.position = kp + Vector3(0, 0, float(hz))
			hoop.rotation.x = PI * 0.5
			root.add_child(hoop)
		cyl(0.03, 0.03, 0.14, kp + Vector3(0, 0, 0.45), m["brass"], 6, Vector3(PI * 0.5, 0, 0))
	box(Vector3(0.9, 0.08, 0.9), Vector3(2.6, f + 0.04, back_in + 0.5), m["frame_x"])
	sbox(Vector3(0.8, 1.6, 0.9), Vector3(2.6, f + 0.8, back_in + 0.5))
	# bar stools along the counter
	for k in 5:
		stool(Vector3(bar_x0 + 0.5 + k * 0.85, f, bar_z + 0.85), 0.78)
	# round tables with stools
	round_table(Vector3(-3.1, f, 2.45), 3)
	round_table(Vector3(-0.8, f, 0.75), 4)
	round_table(Vector3(1.6, f, 2.3), 3)
	# the fireplace on the left wall
	var fz := 0.7
	var wx := -GW + T
	box(Vector3(0.2, 1.35, 2.0), Vector3(wx + 0.1, f + 0.675, fz), m["hearth"])
	for s in [-1.0, 1.0]:
		box(Vector3(0.7, 1.35, 0.45), Vector3(wx + 0.35, f + 0.675, fz + float(s) * 0.775), m["hearth"])
	box(Vector3(0.7, 0.45, 1.1), Vector3(wx + 0.35, f + 1.125, fz), m["hearth"])
	box(Vector3(0.04, 0.9, 1.1), Vector3(wx + 0.22, f + 0.45, fz), ML.std(Color(0.05, 0.04, 0.035), 1.0))
	sbox(Vector3(0.75, 1.35, 2.0), Vector3(wx + 0.37, f + 0.675, fz))
	box(Vector3(0.9, 0.16, 2.3), Vector3(wx + 0.45, f + 1.42, fz), m["bar_top"])
	box(Vector3(0.55, 1.9, 1.5), Vector3(wx + 0.28, f + 2.35, fz), m["hearth"])
	box(Vector3(1.2, 0.1, 2.4), Vector3(wx + 0.6, f + 0.05, fz), m["hearth"])
	for k in 3:
		var lg := cyl(0.07, 0.07, 0.7, Vector3(wx + 0.42, f + 0.1 + k * 0.06, fz - 0.15 + k * 0.15), ML.std(Color(0.3, 0.2, 0.12), 0.9), 7)
		lg.rotation = Vector3(PI * 0.5, 0.5 * k - 0.5, 0.0)
	# the fire: tongues of flame, orange at the root and yellow at the tips
	var fire_cols := [Color(1.0, 0.42, 0.1), Color(1.0, 0.55, 0.14), Color(1.0, 0.7, 0.2), Color(1.0, 0.85, 0.4)]
	for k in 7:
		var fh := 0.28 + 0.22 * sin(k * 2.3 + 0.5) * sin(k * 2.3 + 0.5) + (0.12 if k == 3 else 0.0)
		var fzk := fz - 0.33 + k * 0.11
		var col: Color = fire_cols[k % 4]
		var tongue := cyl(0.0, 0.085, fh, Vector3(wx + 0.42 + (k % 2) * 0.06, f + 0.16 + fh * 0.5, fzk), ML.emissive(col, 2.4, true), 8)
		tongue.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tongue.rotation.z = (k % 3 - 1) * 0.12
	var core := cyl(0.0, 0.16, 0.32, Vector3(wx + 0.44, f + 0.3, fz), ML.emissive(Color(1.0, 0.95, 0.7), 3.0, true), 10)
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var embers := FX.sparkles(Color(1.0, 0.6, 0.25), 0.35, 14)
	embers.position = Vector3(wx + 0.45, f + 0.55, fz)
	root.add_child(embers)
	light(Vector3(wx + 1.1, f + 0.7, fz), Color(1.0, 0.55, 0.25), 1.6, 6.0)
	candle(Vector3(wx + 0.45, f + 1.5, fz - 0.8), false)
	candle(Vector3(wx + 0.45, f + 1.5, fz + 0.8), false)
	# rugs, and the taproom's lights (lanterns hung from the joists)
	box(Vector3(2.6, 0.02, 1.8), Vector3(-1.0, f + 0.01, 1.4), ML.std(Color(0.55, 0.18, 0.14), 1.0))
	box(Vector3(1.6, 0.02, 2.2), Vector3(wx + 1.6, f + 0.01, fz), ML.std(Color(0.28, 0.3, 0.45), 1.0))
	for lp in [Vector3(-2.4, UF_Y - 0.9, -0.7), Vector3(1.2, UF_Y - 0.9, 1.4)]:
		var lv: Vector3 = lp
		cyl(0.015, 0.015, 0.45, lv + Vector3(0, 0.42, 0), m["iron"], 4)
		box(Vector3(0.3, 0.4, 0.3), lv, ML.emissive(Color(1.0, 0.75, 0.42), 1.6))
		box(Vector3(0.34, 0.06, 0.34), lv + Vector3(0, 0.23, 0), m["iron"])
		light(lv - Vector3(0, 0.2, 0), Color(1.0, 0.74, 0.46), 1.4, 8.0)


func _bottles(x0: float, x1: float, shelf_ys: Array, z: float) -> void:
	# one bottle shape, several glass colours, set out along each shelf
	var bb := FL.Buf.new()
	FL._lathe(bb, Vector3.ZERO, Vector3.UP, [Vector2(0.0, 0.0), Vector2(0.065, 0.0), Vector2(0.07, 0.03), Vector2(0.07, 0.2), Vector2(0.05, 0.25), Vector2(0.024, 0.29), Vector2(0.024, 0.37), Vector2(0.03, 0.38), Vector2(0.0, 0.39)], 10, Color(1, 1, 1), Color(1, 1, 1))
	var bottle := bb.to_mesh()
	var cols := [Color(0.18, 0.42, 0.16), Color(0.42, 0.22, 0.08), Color(0.75, 0.48, 0.12), Color(0.72, 0.8, 0.82), Color(0.35, 0.12, 0.2)]
	var groups: Array = [[], [], [], [], []]
	for sy in shelf_ys:
		var x := x0
		while x < x1:
			var ci := _rng.randi() % cols.size()
			var s := _rng.randf_range(0.85, 1.25)
			var p := Vector3(x, GF_Y + float(sy) + 0.025, z + _rng.randf_range(-0.07, 0.07))
			groups[ci].append(Transform3D(Basis().scaled(Vector3(s, s, s)), p))
			x += _rng.randf_range(0.15, 0.24)
	for ci in cols.size():
		var mat := StandardMaterial3D.new()
		var c: Color = cols[ci]
		mat.albedo_color = Color(c.r, c.g, c.b, 0.82)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.roughness = 0.08
		mat.metallic_specular = 1.0
		mat.rim_enabled = true
		mat.rim = 0.4
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = bottle
		var arr: Array = groups[ci]
		mm.instance_count = arr.size()
		for i in arr.size():
			mm.set_instance_transform(i, arr[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = mat
		root.add_child(mmi)


func _stairs() -> void:
	var rise := UF_Y - GF_Y
	var run := STAIR_Z0 - STAIR_Z1
	var steps := 18
	var w := STAIR_X1 - STAIR_X0
	var cx := (STAIR_X0 + STAIR_X1) * 0.5
	for k in steps:
		var top := GF_Y + rise * float(k + 1) / steps
		var z0 := STAIR_Z0 - run * float(k) / steps
		var z1 := STAIR_Z0 - run * float(k + 1) / steps
		var h := top - GF_Y
		box(Vector3(w, h, z0 - z1), Vector3(cx, GF_Y + h * 0.5, (z0 + z1) * 0.5), m["boards"])
		box(Vector3(w + 0.04, 0.05, z0 - z1 + 0.04), Vector3(cx, top - 0.02, (z0 + z1) * 0.5 + 0.02), m["bar_top"])
	# one smooth ramp to walk on
	var ang := atan2(rise, run)
	var length := sqrt(rise * rise + run * run)
	var mid := Vector3(cx, GF_Y + rise * 0.5, (STAIR_Z0 + STAIR_Z1) * 0.5)
	var normal := Vector3(0, cos(ang), sin(ang))
	sbox(Vector3(w, 0.3, length + 0.2), mid - normal * 0.14, Vector3(ang, 0, 0))
	# a banister down the open side
	var rail_h := 0.95
	var rx := STAIR_X0 - 0.06
	var rz0 := STAIR_Z0 - 1.6          # the banister starts a few steps up
	var rz1 := STAIR_Z1 + 0.1
	var ry0 := GF_Y + rise * (STAIR_Z0 - rz0) / run
	var ry1 := GF_Y + rise * (STAIR_Z0 - rz1) / run
	for k in 6:
		var t := float(k) / 5.0
		var pz := lerpf(rz0, rz1, t)
		var py := GF_Y + rise * (STAIR_Z0 - pz) / run
		box(Vector3(0.08, rail_h, 0.08), Vector3(rx, py + rail_h * 0.5, pz), m["furn_y"])
	cyl(0.07, 0.07, rail_h + 0.25, Vector3(rx, ry0 + (rail_h + 0.25) * 0.5, rz0), m["frame_y"], 8)
	var rlen := sqrt((rz0 - rz1) * (rz0 - rz1) + (ry1 - ry0) * (ry1 - ry0))
	var rail_mid := Vector3(rx, (ry0 + ry1) * 0.5 + rail_h, (rz0 + rz1) * 0.5)
	box(Vector3(0.1, 0.08, rlen), rail_mid, m["bar_top"], Vector3(ang, 0, 0))
	sbox(Vector3(0.12, 1.0, rlen), rail_mid - Vector3(0, 0.45, 0), Vector3(ang, 0, 0))
	# railing round the stairwell up top (the gap beside the stairs)
	var ry := UF_Y
	box(Vector3(UW - T - STAIR_X1, 0.08, 0.08), Vector3((STAIR_X1 + UW - T) * 0.5, ry + 0.95, CORR_Z + 0.05), m["bar_top"], Vector3.ZERO, true)
	box(Vector3(0.08, 0.95, 0.08), Vector3(STAIR_X1 + 0.05, ry + 0.47, CORR_Z + 0.05), m["furn_y"])
	sbox(Vector3(UW - T - STAIR_X1, 1.0, 0.1), Vector3((STAIR_X1 + UW - T) * 0.5, ry + 0.5, CORR_Z + 0.05))


func _upstairs() -> void:
	var f := UF_Y
	var h := TOP_Y - UF_Y
	var it := 0.16    # inner wall thickness
	# the corridor wall with three open doorways
	var room_c: Array[float] = []
	for i in 3:
		room_c.append((float(ROOM_X[i]) + float(ROOM_X[i + 1])) * 0.5)
	var doors := []
	for c in room_c:
		doors.append([c, 1.1, 0.0, 2.3])
	wall_x(CORR_Z, -UW + T, ROOM_X[3] + it * 0.5, f, h, doors, it, "plaster_in")
	# partitions between the rooms and beside the stairwell
	for i in range(1, 4):
		wall_z(float(ROOM_X[i]), CORR_Z + it * 0.5, UD - T, f, h, [], it, "plaster_in")
	var blankets := [Color(0.62, 0.16, 0.14), Color(0.18, 0.3, 0.55), Color(0.2, 0.42, 0.24)]
	for i in 3:
		var x0: float = float(ROOM_X[i]) + (T if i == 0 else it * 0.5)
		var x1: float = float(ROOM_X[i + 1]) - it * 0.5
		var c: float = room_c[i]
		# door frame and the door standing open into the room
		box(Vector3(0.14, 2.4, it + 0.1), Vector3(c - 0.6, f + 1.2, CORR_Z), m["frame_y"])
		box(Vector3(0.14, 2.4, it + 0.1), Vector3(c + 0.6, f + 1.2, CORR_Z), m["frame_y"])
		box(Vector3(1.34, 0.14, it + 0.1), Vector3(c, f + 2.37, CORR_Z), m["frame_x"])
		var door := box(Vector3(1.0, 2.25, 0.07), Vector3(c - 0.55 + 0.06, f + 1.14, CORR_Z + 0.55), m["boards_z"], Vector3(0, PI * 0.5 - 0.15, 0))
		door.position.x = c - 0.55 + 0.08
		cyl(0.035, 0.035, 0.05, Vector3(c - 0.5, f + 1.1, CORR_Z + 0.95), m["brass"], 8, Vector3(0, 0, PI * 0.5))
		# the bed against the far side, head to the partition
		var bed_len := 2.05
		var bed_w := 1.3
		var bz := 2.35
		var head_x := x1 - 0.05
		var bcx := head_x - bed_len * 0.5
		box(Vector3(bed_len, 0.32, bed_w), Vector3(bcx, f + 0.3, bz), m["furn"], Vector3.ZERO, true)
		for lx in [bcx - bed_len * 0.5 + 0.06, bcx + bed_len * 0.5 - 0.06]:
			for lz in [bz - bed_w * 0.5 + 0.06, bz + bed_w * 0.5 - 0.06]:
				box(Vector3(0.1, 0.16, 0.1), Vector3(float(lx), f + 0.08, float(lz)), m["furn_y"])
		box(Vector3(bed_len - 0.1, 0.2, bed_w - 0.08), Vector3(bcx, f + 0.56, bz), m["linen"])
		box(Vector3(1.25, 0.08, bed_w - 0.02), Vector3(bcx - 0.35, f + 0.68, bz), ML.std(blankets[i], 0.95))
		box(Vector3(0.12, 0.2, bed_w - 0.02), Vector3(bcx - 0.35 - 0.62, f + 0.58, bz), ML.std(blankets[i], 0.95))
		var pillow := box(Vector3(0.42, 0.14, 0.85), Vector3(head_x - 0.3, f + 0.72, bz), m["linen"])
		pillow.rotation.z = 0.12
		box(Vector3(0.1, 1.15, bed_w + 0.1), Vector3(head_x, f + 0.58, bz), m["furn_y"], Vector3.ZERO, true)
		box(Vector3(0.1, 0.62, bed_w + 0.1), Vector3(bcx - bed_len * 0.5, f + 0.31, bz), m["furn_y"])
		# the nightstand at the bed's head, with a candle burning on it
		var ns := Vector3(head_x - 0.3, f, bz - bed_w * 0.5 - 0.38)
		box(Vector3(0.5, 0.6, 0.45), ns + Vector3(0, 0.3, 0), m["furn"], Vector3.ZERO, true)
		box(Vector3(0.56, 0.05, 0.5), ns + Vector3(0, 0.625, 0), m["bar_top"])
		box(Vector3(0.4, 0.14, 0.02), ns + Vector3(0, 0.42, 0.23), m["furn_y"])
		candle(ns + Vector3(0, 0.65, 0), true, 0.85)
		# a rug and a chest at the foot of the bed
		box(Vector3(1.6, 0.02, 1.1), Vector3((x0 + x1) * 0.5, f + 0.01, 0.6), ML.std(blankets[i].lightened(0.25), 1.0))
	# the corridor: a runner, a wall sconce and a lantern at the far end
	box(Vector3(ROOM_X[3] + UW - 1.0, 0.02, 0.9), Vector3((ROOM_X[3] - UW) * 0.5 + 0.5, f + 0.01, (CORR_Z - UD + T) * 0.5), ML.std(Color(0.5, 0.17, 0.14), 1.0))
	for sx in [-4.6, -1.3, 1.9]:
		var sp := Vector3(float(sx), f + 1.75, -UD + T + 0.08)
		box(Vector3(0.18, 0.06, 0.16), sp, m["brass"])
		candle(sp + Vector3(0, 0.03, 0.02), false)
	light(Vector3(-1.5, f + 2.3, (CORR_Z - UD + T) * 0.5), Color(1.0, 0.72, 0.45), 1.0, 8.0)
	light(Vector3(4.5, f + 2.3, -3.6), Color(1.0, 0.72, 0.45), 0.9, 6.0)


func _details() -> void:
	# the hanging sign on a bracket at the front right corner
	var bp := Vector3(UW + 0.1, UF_Y + 0.5, UD - 0.3)
	box(Vector3(1.4, 0.14, 0.14), bp + Vector3(0.6, 0, 0), m["frame_x"])
	box(Vector3(0.1, 0.9, 0.1), bp + Vector3(0.15, -0.35, 0), m["frame_y"], Vector3(0, 0, -0.7))
	for cx in [0.75, 1.15]:
		cyl(0.012, 0.012, 0.35, bp + Vector3(float(cx), -0.18, 0), m["iron"], 4)
	box(Vector3(0.9, 0.62, 0.07), bp + Vector3(0.95, -0.66, 0), ML.std(Color(0.42, 0.28, 0.16), 0.85))
	for s in [-1.0, 1.0]:
		var lbl := Label3D.new()
		lbl.text = "The\nResting\nNote"
		lbl.font_size = 34
		lbl.pixel_size = 0.0042
		lbl.modulate = Color(1.0, 0.86, 0.5)
		lbl.outline_size = 0
		lbl.double_sided = false
		lbl.position = bp + Vector3(0.95, -0.66, float(s) * 0.045)
		lbl.rotation.y = 0.0 if s > 0 else PI
		root.add_child(lbl)
	# a painted tankard over the door
	var lbl2 := Label3D.new()
	lbl2.text = "THE RESTING NOTE  ~  INN"
	lbl2.font_size = 48
	lbl2.pixel_size = 0.0055
	lbl2.modulate = Color(1.0, 0.88, 0.55)
	lbl2.position = Vector3(0, GF_Y + 3.0, GD + 0.2)
	lbl2.double_sided = false
	root.add_child(lbl2)
	box(Vector3(3.2, 0.34, 0.05), Vector3(0, GF_Y + 3.0, GD + 0.16), ML.std(Color(0.3, 0.19, 0.11), 0.9))
	# flower boxes under the upstairs front windows
	for x in [-4.43, -1.3, 1.83]:
		box(Vector3(1.3, 0.28, 0.36), Vector3(float(x), UF_Y + 0.68, UD + 0.2), m["furn"])
		for k in 5:
			var col: Color = [Color(1.0, 0.4, 0.35), Color(1.0, 0.85, 0.4), Color(0.98, 0.6, 0.78)][(k + int(absf(float(x)))) % 3]
			var bloom := ML.mesh_instance(ML.sphere(0.09, 8, 6), ML.std(col, 0.8))
			bloom.position = Vector3(float(x) - 0.48 + k * 0.24, UF_Y + 0.9, UD + 0.22)
			root.add_child(bloom)
			box(Vector3(0.2, 0.1, 0.2), Vector3(float(x) - 0.48 + k * 0.24, UF_Y + 0.84, UD + 0.2), ML.std(Color(0.25, 0.5, 0.22), 0.9))
