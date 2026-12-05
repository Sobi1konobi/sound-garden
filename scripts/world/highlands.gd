extends Node3D
## Region II: the Floating Highlands. Islands adrift above a sea of clouds,
## in G major. Builds the whole region procedurally: islands, sky, ruins,
## the Harp, string bridges, sky lifts, cloud paths, wind harps, the
## songbird roost, the Echo Spire (where F# waits) and the Sky Lyre.

signal progress(fraction: float, label: String)

const ML := preload("res://scripts/world/mesh_lib.gd")
const FL := preload("res://scripts/world/flora.gd")
const FX := preload("res://scripts/gameplay/fx.gd")
const SP := preload("res://scripts/gameplay/highlands/sky_props.gd")
const LostNote := preload("res://scripts/gameplay/lost_note.gd")
const LostString := preload("res://scripts/gameplay/highlands/lost_string.gd")
const HarpPedestal := preload("res://scripts/gameplay/highlands/harp_pedestal.gd")
const AnchorStone := preload("res://scripts/gameplay/highlands/anchor_stone.gd")
const SkyLift := preload("res://scripts/gameplay/highlands/sky_lift.gd")
const CloudPath := preload("res://scripts/gameplay/highlands/cloud_path.gd")
const WindHarp := preload("res://scripts/gameplay/highlands/wind_harp.gd")
const SongbirdFlock := preload("res://scripts/gameplay/highlands/songbird_flock.gd")
const Wayshrine := preload("res://scripts/gameplay/highlands/wayshrine.gd")
const SkyLyre := preload("res://scripts/gameplay/highlands/sky_lyre.gd")
const Shrike := preload("res://scripts/gameplay/highlands/discord_shrike.gd")
const Squall := preload("res://scripts/gameplay/highlands/squall_wisp.gd")

const CLOUD_Y := -40.0
const MAP_SIZE := 256

# ---- things the rest of the game reads
var _roost_root: Node3D
var _roost_height := 16.0
var grass_instances: Array[MultiMeshInstance3D] = []
var map_rect := Rect2(-110.0, -130.0, 240.0, 240.0)
var map_texture: ImageTexture
var water_y := -1000.0
var fall_y := -24.0
var fall_damage := true
var rescue_text := "The wind catches you and carries you back to solid ground."
var spawn_point := Vector3.ZERO
var restore_point := Vector3.ZERO
var monument_point := Vector3.ZERO
var listener_target: Node3D
var env: Environment
var sun: DirectionalLight3D
var world_env: WorldEnvironment

var rng := RandomNumberGenerator.new()
var _hn := FastNoiseLite.new()     # island surface bumps
var _on := FastNoiseLite.new()     # island outlines
var _islands: Dictionary = {}      # name -> island spec
var _clear: Array = []             # [Vector2, radius] keep-clear spots for props

# ---- layout points (computed in _plan_layout)
var _p := {}

# ---- gameplay references
var _pedestal = null
var _lyre = null
var _lyre_lift = null
var _flock = null
var _roost_shrikes: Array = []
var _guardians: Array = []
var _guardians_spawned := false
var _cloud_paths: Array = []
var _lifts: Array = []
var _sea_mat: ShaderMaterial
var _rainbow: MeshInstance3D
var _string2 = null
var _fsharp_target := Vector3.ZERO
var _sour_hint := false
var _chime_spots: Array = []
var _chime_t := 5.0
var _bird_t := 4.0
var _restore_ribbons: Array[Node3D] = []
var _bv := PackedVector3Array()    # island mesh build buffers
var _bi := PackedInt32Array()


func _ready() -> void:
	add_to_group("highlands")


# ================================================================ generation

func generate() -> void:
	_slice_us = Time.get_ticks_usec()
	rng.seed = 22071
	_hn.seed = 51
	_hn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_hn.frequency = 0.07
	_hn.fractal_octaves = 3
	_on.seed = 77
	_on.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_on.frequency = 0.35

	_build_environment()
	await _breathe()
	progress.emit(0.05, "Lifting the islands...")
	await get_tree().process_frame
	await _define_islands()
	await _breathe()
	await _plan_layout()
	await _breathe()
	await _build_islands()
	await _breathe()
	progress.emit(0.3, "Spinning the sea of clouds...")
	await get_tree().process_frame
	await _build_cloud_sea()
	await _breathe()
	await _build_far_islands()
	await _breathe()
	await _build_sky_clouds()
	await _breathe()
	progress.emit(0.45, "Planting blossoms on the wind...")
	await get_tree().process_frame
	await _build_vegetation()
	await _breathe()
	progress.emit(0.6, "Raising marble and strings...")
	await get_tree().process_frame
	await _build_landmarks()
	await _breathe()
	progress.emit(0.75, "Teaching the songbirds...")
	await get_tree().process_frame
	await _build_gameplay()
	await _breathe()
	await _build_particles()
	await _breathe()
	progress.emit(0.9, "Drawing the map...")
	await get_tree().process_frame
	await _build_map()
	await _breathe()
	var amb := Audio.make_ambient_player("wind_loop", -15.0)
	add_child(amb)
	GameState.notes_changed.connect(_on_notes_changed)
	progress.emit(1.0, "Ready")


# ================================================================ environment

func _build_environment() -> void:
	world_env = WorldEnvironment.new()
	env = Environment.new()
	var sky_mat := ML.shader_mat("res://shaders/sky.gdshader", {
		"top_color": Color(0.2, 0.42, 0.86), "mid_color": Color(0.48, 0.68, 0.95),
		"horizon_color": Color(0.92, 0.9, 0.88), "ground_color": Color(0.9, 0.9, 0.92),
		"cloud_cover": 0.36, "cloud_scale": 0.55, "cirrus": 0.5, "haze": 0.7,
		"sun_tint": Color(1.0, 0.9, 0.74),
	})
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.75
	env.ambient_light_sky_contribution = 0.85
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.0
	env.tonemap_white = 6.0
	# no bloom (it turned bright sparkles into flashing white balls)
	env.glow_enabled = false
	env.ssao_enabled = true
	env.ssao_radius = 1.4
	env.ssao_intensity = 1.5
	env.fog_enabled = true
	env.fog_light_color = Color(0.82, 0.86, 0.94)
	env.fog_light_energy = 1.0
	env.fog_sun_scatter = 0.35
	env.fog_density = 0.0006
	env.fog_aerial_perspective = 0.25
	env.fog_sky_affect = 0.15
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.0
	env.volumetric_fog_albedo = Color(0.95, 0.97, 1.0)
	env.volumetric_fog_anisotropy = 0.65
	env.volumetric_fog_length = 80.0
	env.volumetric_fog_ambient_inject = 0.2
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.1
	env.adjustment_contrast = 1.08
	world_env.environment = env
	add_child(world_env)

	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38.0, -150.0, 0.0)
	sun.light_color = Color(1.0, 0.92, 0.8)
	sun.light_energy = 1.55
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 150.0
	sun.light_volumetric_fog_energy = 1.4
	add_child(sun)


func set_ground_fog(amount: float, time: float = 0.0) -> void:
	if env == null:
		return
	var target := 0.0025 * amount
	if time <= 0.0:
		env.volumetric_fog_density = target
	else:
		create_tween().tween_property(env, "volumetric_fog_density", target, time)


func apply_quality(q: int) -> void:
	if env == null:
		return
	env.ssao_enabled = q >= 1
	env.volumetric_fog_enabled = q >= 1
	sun.directional_shadow_max_distance = [80.0, 120.0, 160.0][q]
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if q == 0 else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	var density: float = [0.35, 0.65, 1.0][q]
	for mmi in grass_instances:
		mmi.multimesh.visible_instance_count = int(mmi.multimesh.instance_count * density)
		var ranges: Array = mmi.get_meta("ranges", [45.0, 65.0, 85.0])
		mmi.visibility_range_end = ranges[q]


# ================================================================ islands

func _isl(island_name: String, c: Vector2, r: float, top: float, seed_value: int, opts: Dictionary = {}) -> void:
	var spec := {
		"name": island_name, "c": c, "r": r, "top": top, "seed": float(seed_value),
		"depth": opts.get("depth", r * 1.15 + 4.0),
		"bump": opts.get("bump", minf(r * 0.04, 1.0)),
		"dome": opts.get("dome", minf(r * 0.025, 0.7)),
		"lip": opts.get("lip", minf(r * 0.07, 1.1)),
		"wobble": opts.get("wobble", 0.08),
		"plaza_r": opts.get("plaza_r", 0.0),
		"style": opts.get("style", "grass"),
		"grass": opts.get("grass", Color(0.42, 0.62, 0.28)),
		"veg": opts.get("veg", 1.0),
	}
	_islands[island_name] = spec


func _define_islands() -> void:
	_isl("arrival", Vector2(0, 70), 19.0, 0.0, 11, {"plaza_r": 0.0})
	await _breathe()
	_isl("s1", Vector2(-25.5, 61.0), 3.2, 1.2, 12, {"depth": 7.0, "wobble": 0.05, "veg": 0.5})
	await _breathe()
	_isl("s2", Vector2(-34.0, 57.5), 2.6, 2.4, 13, {"depth": 6.0, "wobble": 0.05, "veg": 0.5})
	await _breathe()
	_isl("s3", Vector2(-41.5, 53.0), 3.0, 3.6, 14, {"depth": 7.0, "wobble": 0.05, "veg": 0.5})
	await _breathe()
	_isl("sanctum", Vector2(-60, 42), 15.0, 5.0, 15, {"plaza_r": 7.5, "wobble": 0.06})
	await _breathe()
	_isl("hub", Vector2(-8, -12), 30.0, 9.0, 16, {"plaza_r": 11.0, "wobble": 0.05, "depth": 34.0})
	await _breathe()
	_isl("lookout", Vector2(-50, -18), 5.0, 10.0, 17, {"wobble": 0.05})
	await _breathe()
	_isl("mid", Vector2(47, -20), 4.5, 11.0, 20, {"wobble": 0.04})
	await _breathe()
	_isl("roost", Vector2(88, -4), 17.0, 12.0, 21, {"wobble": 0.06, "grass": Color(0.46, 0.64, 0.3)})
	await _breathe()
	_isl("spire", Vector2(104, -24), 5.0, 46.0, 22, {"depth": 34.0, "style": "rock", "wobble": 0.05, "veg": 0.3})
	await _breathe()
	_isl("g1", Vector2(-62, -58), 10.0, 12.0, 23, {"wobble": 0.05})
	await _breathe()
	_isl("g2", Vector2(-40, -96), 9.0, 28.0, 24, {"wobble": 0.05, "grass": Color(0.5, 0.62, 0.32)})
	await _breathe()
	_isl("crown", Vector2(-8, -64), 14.0, 56.0, 25, {"plaza_r": 9.0, "wobble": 0.04, "depth": 22.0, "grass": Color(0.48, 0.66, 0.32)})
	await _breathe()
	# the ledge and the cliff are placed against the lifts (see _plan_layout)


func _edge_r(isl: Dictionary, ang: float) -> float:
	var s: float = isl["seed"]
	var w: float = isl["wobble"]
	var n := _on.get_noise_2d(cos(ang) * 2.2 + s * 3.1, sin(ang) * 2.2 - s * 1.7)
	return float(isl["r"]) * (1.0 + w * n)


## Height of an island's top at polar position (u = 0 centre .. 1 rim).
func _top_at(isl: Dictionary, x: float, z: float, u: float) -> float:
	var top: float = isl["top"]
	var h := top + _hn.get_noise_2d(x + float(isl["seed"]) * 17.0, z) * float(isl["bump"]) * (1.0 - u * u)
	h += (1.0 - u * u) * float(isl["dome"])
	h -= smoothstep(0.84, 1.0, u) * float(isl["lip"])
	var pr: float = isl["plaza_r"]
	if pr > 0.0:
		var d := Vector2(x, z).distance_to(isl["c"])
		h = lerpf(h, top + 0.15, smoothstep(pr + 3.0, pr, d))
	return h


## Height of an island's surface at (x, z), or -INF outside it.
func island_y(isl: Dictionary, x: float, z: float) -> float:
	var c: Vector2 = isl["c"]
	var p := Vector2(x, z) - c
	var e := _edge_r(isl, atan2(p.y, p.x))
	var u := p.length() / e
	if u > 1.0:
		return -INF
	return _top_at(isl, x, z, u)


## Ground height anywhere (highest island under the point), or -INF.
func ground_y(x: float, z: float) -> float:
	var best := -INF
	for isl in _islands.values():
		best = maxf(best, island_y(isl, x, z))
	return best


func ground_v(p: Vector2, offset: float = 0.0) -> Vector3:
	return Vector3(p.x, ground_y(p.x, p.y) + offset, p.y)


## A point on an island's rim in direction `dir`, pulled `inset` meters inward.
func edge_point(isl_name: String, dir: Vector2, inset: float) -> Vector3:
	var isl: Dictionary = _islands[isl_name]
	var d := dir.normalized()
	var e := _edge_r(isl, atan2(d.y, d.x))
	var p: Vector2 = isl["c"] + d * (e - inset)
	return Vector3(p.x, island_y(isl, p.x, p.y), p.y)


func _isl_center(isl_name: String, offset: float = 0.0) -> Vector3:
	var isl: Dictionary = _islands[isl_name]
	var c: Vector2 = isl["c"]
	return Vector3(c.x, island_y(isl, c.x, c.y) + offset, c.y)


## Builds one island mesh: a grassy top on a polar grid and a craggy,
## tapering underside that hangs down to a point.
func _island_mesh(isl: Dictionary, lod: float = 1.0) -> ArrayMesh:
	var c: Vector2 = isl["c"]
	var r: float = isl["r"]
	var depth: float = isl["depth"]
	var nr := maxi(3, int(r / (1.5 / lod)))
	var ns := clampi(int(r * 3.4 * lod), 14, 120)
	var nd := maxi(4, int(depth / (3.0 / lod)))
	_bv = PackedVector3Array()
	_bi = PackedInt32Array()
	var cols := PackedColorArray()
	# top
	var center_y := _top_at(isl, c.x, c.y, 0.0)
	_bv.append(Vector3(c.x, center_y, c.y))
	cols.append(_top_color(isl, c.x, c.y, 0.0))
	var ring_start: Array[int] = [0]
	var edges: Array[float] = []
	for s in ns:
		edges.append(_edge_r(isl, float(s) / ns * TAU))
	for i in range(1, nr + 1):
		var u := float(i) / nr
		ring_start.append(_bv.size())
		for s in ns:
			var ang := float(s) / ns * TAU
			var p := c + Vector2(cos(ang), sin(ang)) * edges[s] * u
			_bv.append(Vector3(p.x, _top_at(isl, p.x, p.y, u), p.y))
			cols.append(_top_color(isl, p.x, p.y, u))
	for s in ns:
		_tri(0, ring_start[1] + s, ring_start[1] + (s + 1) % ns, Vector3.UP)
	for i in range(1, nr):
		for s in ns:
			var a := ring_start[i] + s
			var b := ring_start[i] + (s + 1) % ns
			var a2 := ring_start[i + 1] + s
			var b2 := ring_start[i + 1] + (s + 1) % ns
			_tri(a, a2, b, Vector3.UP)
			_tri(b, a2, b2, Vector3.UP)
	# underside
	var rim := ring_start[nr]
	var prev_ring := rim
	var tip_off := Vector2(_on.get_noise_1d(float(isl["seed"]) * 9.0), _on.get_noise_1d(float(isl["seed"]) * 5.0)) * r * 0.15
	var rim_y := float(isl["top"]) - float(isl["lip"])
	for k in range(1, nd + 1):
		var f := float(k) / nd
		var start := _bv.size()
		if k == nd:
			var tip := c + tip_off
			_bv.append(Vector3(tip.x, rim_y - depth, tip.y))
			cols.append(Color(0.4, 0.38, 0.4, 0.0))
			for s in ns:
				_tri(prev_ring + s, start, prev_ring + (s + 1) % ns, Vector3.ZERO, c, rim_y)
			break
		for s in ns:
			var ang := float(s) / ns * TAU
			var dir := Vector2(cos(ang), sin(ang))
			var crag := 1.0 + 0.16 * _hn.get_noise_3d(cos(ang) * 6.0, f * 5.0 + float(isl["seed"]), sin(ang) * 6.0)
			var shape := pow(1.0 - f, 0.85) * (1.0 + 0.12 * sin(f * PI))
			var rr := edges[s] * shape * crag
			if k == 1:
				rr = edges[s] * 1.01
			var p := c + tip_off * f + dir * rr
			var y := rim_y - depth * f + _hn.get_noise_2d(ang * 4.0, f * 7.0) * depth * 0.04
			if k == 1:
				y = rim_y - 0.9
			_bv.append(Vector3(p.x, y, p.y))
			cols.append(Color(0.55, 0.5, 0.45, 0.0))
		for s in ns:
			var a := prev_ring + s
			var b := prev_ring + (s + 1) % ns
			var a2 := start + s
			var b2 := start + (s + 1) % ns
			_tri(a, a2, b, Vector3.ZERO, c, rim_y)
			_tri(b, a2, b2, Vector3.ZERO, c, rim_y)
		prev_ring = start
	# smooth normals
	var normals := PackedVector3Array()
	normals.resize(_bv.size())
	for t in range(0, _bi.size(), 3):
		var a := _bv[_bi[t]]
		var b := _bv[_bi[t + 1]]
		var cc := _bv[_bi[t + 2]]
		var n := -(b - a).cross(cc - a)
		normals[_bi[t]] += n
		normals[_bi[t + 1]] += n
		normals[_bi[t + 2]] += n
	for i in normals.size():
		normals[i] = normals[i].normalized()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _bv
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = _bi
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Adds a triangle facing `out` (or, for the underside, away from the
## island's axis just under the rim).
func _tri(a: int, b: int, c: int, out: Vector3, axis: Vector2 = Vector2.ZERO, rim_y: float = 0.0) -> void:
	var pa := _bv[a]
	var pb := _bv[b]
	var pc := _bv[c]
	var o := out
	if o == Vector3.ZERO:
		var cen := (pa + pb + pc) / 3.0
		o = cen - Vector3(axis.x, rim_y + 2.0, axis.y)
	# Godot's front faces wind clockwise: cross((b-a),(c-a)) must point away
	# from the side we want to see.
	if (pb - pa).cross(pc - pa).dot(o) > 0.0:
		_bi.append(a)
		_bi.append(c)
		_bi.append(b)
	else:
		_bi.append(a)
		_bi.append(b)
		_bi.append(c)


func _top_color(isl: Dictionary, x: float, z: float, u: float) -> Color:
	var grass: Color = isl["grass"]
	var n := _hn.get_noise_2d(x * 2.3, z * 2.3)
	var c := grass.lerp(grass.lightened(0.18), clampf(n * 0.8 + 0.45, 0.0, 1.0))
	c = c.lerp(Color(0.62, 0.62, 0.3), clampf(_hn.get_noise_2d(x * 0.6 + 40.0, z * 0.6) * 1.3 - 0.35, 0.0, 1.0) * 0.5)
	if isl["style"] == "rock":
		c = Color(0.6, 0.58, 0.55).lerp(grass, clampf(n + 0.2, 0.0, 0.6))
	var pr: float = isl["plaza_r"]
	var paved := 0.0
	if pr > 0.0:
		var d := Vector2(x, z).distance_to(isl["c"])
		var stone := Color(0.84, 0.82, 0.76).lerp(Color(0.74, 0.72, 0.68), clampf(_hn.get_noise_2d(x * 5.0, z * 5.0) + 0.5, 0.0, 1.0))
		paved = smoothstep(pr + 1.0, pr - 0.5, d)
		c = c.lerp(stone, paved)
	c = c.lerp(Color(0.55, 0.47, 0.35), smoothstep(0.88, 1.0, u) * 0.7)
	c.a = paved
	return c


func _build_islands() -> void:
	var mat := ML.shader_mat("res://shaders/island.gdshader")
	await _breathe()
	for isl in _islands.values():
		await _breathe()
		var mesh := _island_mesh(isl, 1.0)
		var mi := ML.mesh_instance(mesh, mat)
		mi.name = "Island_" + String(isl["name"])
		add_child(mi)
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		cs.shape = mesh.create_trimesh_shape()
		body.add_child(cs)
		mi.add_child(body)
		await _hanging_roots(isl)


## Roots and vines dangling from an island's rim.
func _hanging_roots(isl: Dictionary) -> void:
	var r: float = isl["r"]
	var c: Vector2 = isl["c"]
	var count := int(r * 1.4)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rim_y: float = float(isl["top"]) - float(isl["lip"])
	for i in count:
		await _breathe()
		var ang := rng.randf() * TAU
		var dir := Vector2(cos(ang), sin(ang))
		var e := _edge_r(isl, ang)
		var start2 := c + dir * (e * rng.randf_range(0.88, 0.99))
		var a := Vector3(start2.x, rim_y - rng.randf_range(0.6, 1.8), start2.y)
		var drop := rng.randf_range(2.5, 3.0 + r * 0.35)
		var b := a + Vector3(dir.x * rng.randf_range(0.3, 1.2), -drop, dir.y * rng.randf_range(0.3, 1.2))
		st.append_from(ML.limb(a, b, rng.randf_range(0.06, 0.16), 0.02, -0.4, 5, 5), 0, Transform3D.IDENTITY)
	var mesh := st.commit()
	await _breathe()
	if mesh.get_surface_count() == 0:
		return
	var mi := ML.mesh_instance(mesh, ML.std(Color(0.3, 0.36, 0.2), 0.9), false)
	await _breathe()
	add_child(mi)


# ================================================================ layout

## Works out where every landmark goes, now that the islands exist on paper.
func _plan_layout() -> void:
	var hub_c: Vector2 = _islands["hub"]["c"]
	# lift 1 hangs off the hub's north-east edge; the ledge pillar beyond it
	var d1 := Vector2(0.6, -0.8)
	var e1 := edge_point("hub", d1, 0.6)
	var lift1_c := Vector2(e1.x, e1.z) + d1 * 2.6
	_p["lift1"] = Vector3(lift1_c.x, e1.y, lift1_c.y)
	var ledge_c := lift1_c + d1 * 7.0
	_isl("ledge", ledge_c, 4.5, e1.y + 13.5, 18, {"depth": 16.0, "wobble": 0.03, "lip": 0.3, "veg": 0.6})
	await _breathe()
	var d2 := Vector2(0.8, -0.6)
	var e2 := edge_point("ledge", d2, 0.4)
	var lift2_c := Vector2(e2.x, e2.z) + d2 * 2.6
	_p["lift2"] = Vector3(lift2_c.x, e2.y, lift2_c.y)
	var cliff_c := lift2_c + d2 * 12.5
	_isl("cliff", cliff_c, 10.0, e2.y + 12.0, 19, {"depth": 26.0, "wobble": 0.05})
	await _breathe()
	# the Lyre Lift hangs off the hub's north edge, under the Crown
	var en := edge_point("hub", Vector2(0, -1), 0.6)
	_p["lyre_lift"] = Vector3(en.x, en.y, en.z - 3.0)
	var crown: Dictionary = _islands["crown"]
	var crown_south := _edge_r(crown, PI * 0.5)
	await _breathe()
	crown["c"] = Vector2(en.x, en.z - 3.0 - 2.9 - crown_south)
	# spawn on the arrival isle, looking north
	spawn_point = Vector3(0, island_y(_islands["arrival"], 0, 78) + 0.2, 78)
	restore_point = spawn_point
	monument_point = spawn_point
	# keep-clear spots for vegetation
	_clear = [
		[Vector2(0, 78), 6.0], [Vector2(0, 86), 6.0], [hub_c, 13.0], [_islands["sanctum"]["c"], 10.0],
		[Vector2(_p["lift1"].x, _p["lift1"].z), 5.0], [Vector2(en.x, en.z), 6.0],
		[_islands["roost"]["c"], 7.0], [crown["c"], 12.0], [_islands["g2"]["c"], 4.0],
	]


func _clear_ok(p: Vector2, margin: float) -> bool:
	for c in _clear:
		if p.distance_to(c[0]) < float(c[1]) + margin:
			return false
	return true


# ================================================================ the sea of clouds and the far sky

func _build_cloud_sea() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(3200, 3200)
	plane.subdivide_width = 160
	plane.subdivide_depth = 160
	_sea_mat = ML.shader_mat("res://shaders/cloud_sea.gdshader")
	await _breathe()
	var sea := ML.mesh_instance(plane, _sea_mat, false)
	await _breathe()
	sea.position = Vector3(0, CLOUD_Y, 0)
	sea.name = "CloudSea"
	add_child(sea)


## A distant archipelago, so the Highlands feel like part of a wider sky.
func _build_far_islands() -> void:
	var mat := ML.shader_mat("res://shaders/island.gdshader")
	await _breathe()
	# far trees use the generator's distant (lo) meshes
	var far_trees: Array = [FL.tree("blossom", 141), FL.tree("birch", 121), FL.tree("cypress", 131), FL.tree("oak", 111)]
	await _breathe()
	var tree_items := [[], [], [], []]
	for i in 46:
		await _breathe()
		var ang := rng.randf() * TAU
		var dist := rng.randf_range(190.0, 720.0)
		var c := Vector2(cos(ang), sin(ang)) * dist + Vector2(0, -10)
		var r := rng.randf_range(8.0, 34.0) * (1.0 + dist / 900.0)
		var top := rng.randf_range(-14.0, 70.0)
		var spec := {
			"name": "far%d" % i, "c": c, "r": r, "top": top, "seed": float(200 + i),
			"depth": r * rng.randf_range(1.0, 1.8), "bump": minf(r * 0.04, 1.2), "dome": r * 0.03,
			"lip": minf(r * 0.06, 1.5), "wobble": 0.12, "plaza_r": 0.0, "style": "grass",
			"grass": Color(0.42, 0.6, 0.3).lerp(Color(0.6, 0.62, 0.34), rng.randf()), "veg": 0.0,
		}
		var mi := ML.mesh_instance(_island_mesh(spec, 0.45), mat, false)
		add_child(mi)
		# a small wood of real trees on top
		for k in int(r / 3.2):
			var a2 := rng.randf() * TAU
			var q := c + Vector2(cos(a2), sin(a2)) * r * sqrt(rng.randf()) * 0.75
			var s := rng.randf_range(0.6, 1.1) * (1.0 + dist / 1200.0)
			var roll := rng.randf()
			var v := 3
			var col := Color(0.44, 0.64, 0.3).lerp(Color(0.56, 0.7, 0.32), rng.randf())
			if roll < 0.35:
				v = 0
				col = Color(0.6, 0.66, 0.38)
			elif roll < 0.55:
				v = 1
				col = Color(0.86, 0.78, 0.42)
			elif roll < 0.72:
				v = 2
				col = Color(0.3, 0.48, 0.28)
			tree_items[v].append([Transform3D(Basis().rotated(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s)), Vector3(q.x, top - 0.3, q.y)), col])
		# some far islands have waterfalls spilling into the clouds
		if rng.randf() < 0.3 and dist < 450.0:
			var wd := Vector2(-c.x, -c.y).normalized()
			var e := r * 0.98
			var wp := c + wd * e
			var pts: Array[Vector3] = []
			for k in 10:
				var t := float(k) / 9.0
				pts.append(Vector3(wp.x + wd.x * t * 3.0, top - 0.5 - t * (top - CLOUD_Y + 6.0), wp.y + wd.y * t * 3.0))
			var wmat := ML.shader_mat("res://shaders/waterfall.gdshader", {"speed": 1.2, "brightness": 1.0})
			add_child(ML.mesh_instance(ML.fall_sheet(pts, r * 0.18, Vector3(-wd.y, 0, wd.x), 0.4, 0.3, 6), wmat, false))
	for v in far_trees.size():
		await _breathe()
		add_child(FL.multimesh(far_trees[v]["lo"], null, tree_items[v], false))


## Puffy clouds drifting at every height between the islands.
func _build_sky_clouds() -> void:
	var cloud_mat := ML.shader_mat("res://shaders/cloud.gdshader")
	await _breathe()
	var blob := ML.lumpy_blob(1.0, 905, 0.22, 10, 14, 0.6)
	await _breathe()
	var items := []
	for c in 90:
		await _breathe()
		var ang := rng.randf() * TAU
		var dist := rng.randf_range(40.0, 520.0)
		var center := Vector3(cos(ang) * dist, rng.randf_range(-30.0, 95.0), sin(ang) * dist - 10.0)
		if dist < 140.0 and center.y > -18.0 and center.y < 70.0:
			center.y = rng.randf_range(-32.0, -20.0)   # keep the play space clear
		var size := rng.randf_range(8.0, 24.0)
		for k in rng.randi_range(3, 6):
			var off := Vector3(rng.randf_range(-1.2, 1.2), rng.randf_range(-0.2, 0.3), rng.randf_range(-0.8, 0.8)) * size
			var s := size * rng.randf_range(0.5, 0.9)
			items.append([Transform3D(Basis().scaled(Vector3(s * 1.4, s * 0.55, s)), center + off), Color(1, 1, 1)])
	var mmi := _multimesh(blob, cloud_mat, items, false)
	await _breathe()
	mmi.name = "SkyClouds"
	add_child(mmi)


func _multimesh(mesh: Mesh, mat: Material, items: Array, shadows: bool) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = items.size()
	for i in items.size():
		mm.set_instance_transform(i, items[i][0])
		mm.set_instance_color(i, items[i][1])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	if not shadows:
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mmi


# ================================================================ vegetation

func _rand_on(isl: Dictionary, max_u: float) -> Vector2:
	var ang := rng.randf() * TAU
	var u := sqrt(rng.randf()) * max_u
	var c: Vector2 = isl["c"]
	return c + Vector2(cos(ang), sin(ang)) * _edge_r(isl, ang) * u


func _build_vegetation() -> void:
	var grass_mat := FL.material("grass", {"blade_height": 0.7, "dryness": 0.12, "tip_color": Color(0.8, 0.9, 0.5)})
	await _breathe()
	var short_mat := FL.material("grass", {"blade_height": 0.42, "dryness": 0.08, "wind_strength": 0.3, "tip_color": Color(0.8, 0.9, 0.5)})
	await _breathe()
	var plant_mat := FL.material("plant", {"wind_strength": 0.14, "bend_height": 0.5})
	await _breathe()
	var glow_mat := FL.material("glow", {"bend_height": 0.5, "glow_strength": 2.6})
	await _breathe()
	var tufts: Array[Mesh] = [FL.grass_tuft(104, 15), FL.grass_tuft(105, 13, 0.35, 0.8, 0.36)]
	await _breathe()
	var short_tuft := FL.grass_tuft(106, 11, 0.15, 0.4, 0.3)
	await _breathe()
	var meshes := {
		"meadow": FL.meadow_grass(107), "clover": FL.clover(108), "daisy": FL.daisy(109),
		"bell": FL.bellflower(110), "lupine": FL.lupine(111), "tulip": FL.tulip(112),
		"fern": FL.fern(113), "bulbs": FL.glowbulb(114), "lanterns": FL.lantern_flower(115),
		"puffs": FL.spore_puff(116),
	}
	var items := {"grass0": [], "grass1": [], "short": []}
	for k in meshes:
		await _breathe()
		items[k] = []
	var rock_meshes: Array[Mesh] = [ML.lumpy_blob(1.0, 700, 0.3, 10, 14, 0.65), ML.lumpy_blob(1.0, 701, 0.3, 10, 14, 0.65)]
	await _breathe()
	var rock_items := [[], []]
	var rock_hulls: Array[PackedVector3Array] = []
	for v in 2:
		await _breathe()
		rock_hulls.append((rock_meshes[v].create_convex_shape(true, true) as ConvexPolygonShape3D).points)
	var v_blossom: Array = [FL.tree("blossom", 141), FL.tree("blossom", 142), FL.tree("blossom", 143)]
	await _breathe()
	var v_birch: Array = [FL.tree("birch", 121), FL.tree("birch", 122)]
	await _breathe()
	var v_cypress: Array = [FL.tree("cypress", 131), FL.tree("cypress", 132)]
	await _breathe()
	var v_oak: Array = [FL.tree("oak", 111), FL.tree("oak", 112)]
	await _breathe()
	var shrubs: Array = [FL.tree("shrub", 161), FL.tree("shrub", 162)]
	await _breathe()
	var flowering: Array = [FL.tree("flowering_shrub", 171), FL.tree("flowering_shrub", 172)]
	await _breathe()
	var trees: Array = []
	var bushes: Array = []
	var colliders := StaticBody3D.new()
	add_child(colliders)

	for isl in _islands.values():
		await _breathe()
		var veg: float = isl["veg"]
		if veg <= 0.0:
			continue
		var r: float = isl["r"]
		var area := PI * r * r
		var gcol: Color = isl["grass"]
		var pr: float = isl["plaza_r"]
		var cc: Vector2 = isl["c"]
		var tint := gcol.lightened(0.18)
		# --- grass
		for i in int(area * 1.0 * veg):
			var p := _rand_on(isl, 0.94)
			if pr > 0.0 and p.distance_to(cc) < pr + 0.4:
				continue
			var h := island_y(isl, p.x, p.y)
			if h == -INF:
				continue
			var s := rng.randf_range(0.7, 1.3)
			items["grass%d" % (i % 2)].append([_vxf(p, h - 0.03, s), tint.lerp(tint.lightened(0.2), rng.randf())])
		for i in int(area * 1.5 * veg):
			var p := _rand_on(isl, 0.95)
			if pr > 0.0 and p.distance_to(cc) < pr + 0.3:
				continue
			var h := island_y(isl, p.x, p.y)
			if h == -INF:
				continue
			items["short"].append([_vxf(p, h - 0.02, rng.randf_range(0.8, 1.3)), tint.lerp(tint.lightened(0.25), rng.randf())])
		for i in int(area * 0.05 * veg):
			var p := _rand_on(isl, 0.9)
			var h := island_y(isl, p.x, p.y)
			if h == -INF or (pr > 0.0 and p.distance_to(cc) < pr + 1.5):
				continue
			items["meadow"].append([_vxf(p, h - 0.03, rng.randf_range(0.8, 1.2)), tint.lightened(0.15)])
		for i in int(area * 0.04 * veg):
			var p := _rand_on(isl, 0.9)
			var h := island_y(isl, p.x, p.y)
			if h == -INF or (pr > 0.0 and p.distance_to(cc) < pr + 0.5):
				continue
			items["clover"].append([_vxf(p, h - 0.01, rng.randf_range(0.9, 1.5)), Color(1, 1, 1) if rng.randf() < 0.5 else Color(1.0, 0.75, 0.88)])
		# --- flower drifts in the highland palette (white, pink, gold, sky blue)
		for i in int(area * 0.035 * veg) + 1:
			await _breathe()
			var p := _rand_on(isl, 0.88)
			if pr > 0.0 and p.distance_to(cc) < pr + 1.0:
				continue
			var roll := rng.randf()
			var kind := "daisy"
			var col := Color(1, 1, 1)
			if roll < 0.3:
				col = Color(1, 1, 1) if rng.randf() < 0.6 else Color(1.0, 0.9, 0.6)
			elif roll < 0.5:
				kind = "lupine"
				col = [Color(0.98, 0.7, 0.86), Color(0.62, 0.78, 1.0), Color(1.0, 0.95, 0.98)][rng.randi() % 3]
			elif roll < 0.68:
				kind = "bell"
				col = [Color(0.6, 0.75, 1.0), Color(0.9, 0.85, 1.0)][rng.randi() % 2]
			elif roll < 0.82:
				kind = "tulip"
				col = [Color(1.0, 0.86, 0.45), Color(1.0, 0.7, 0.82), Color(1, 1, 0.96)][rng.randi() % 3]
			else:
				kind = "clover"
			for k in rng.randi_range(4, 8):
				var q := p + Vector2(rng.randf_range(-1.6, 1.6), rng.randf_range(-1.6, 1.6))
				var h := island_y(isl, q.x, q.y)
				if h == -INF:
					continue
				items[kind].append([_vxf(q, h - 0.02, rng.randf_range(0.85, 1.3)), col])
		for i in int(area * 0.012 * veg):
			var p := _rand_on(isl, 0.85)
			var h := island_y(isl, p.x, p.y)
			if h == -INF or not _clear_ok(p, 0.5):
				continue
			items["fern"].append([_vxf(p, h - 0.05, rng.randf_range(0.7, 1.3)), Color(1, 1, 1)])
		# --- a few luminous plants: spore puffs drift on the wind up here
		for i in int(area * 0.012 * veg):
			var p := _rand_on(isl, 0.88)
			var h := island_y(isl, p.x, p.y)
			if h == -INF or (pr > 0.0 and p.distance_to(cc) < pr + 1.0):
				continue
			var roll := rng.randf()
			var s := rng.randf_range(0.8, 1.5)
			if roll < 0.5:
				items["puffs"].append([_vxf(p, h - 0.02, s), [Color(0.85, 0.95, 1.0), Color(1.0, 0.85, 0.95), Color(1.0, 0.95, 0.75)][rng.randi() % 3]])
			elif roll < 0.8:
				items["bulbs"].append([_vxf(p, h - 0.02, s), [Color(0.65, 0.9, 1.0), Color(0.8, 1.0, 0.85)][rng.randi() % 2]])
			else:
				items["lanterns"].append([_vxf(p, h - 0.02, s * 0.9), Color(1.0, 0.82, 0.5)])
		# --- rocks
		for i in int(area * 0.006 * veg) + (1 if r > 4.0 else 0):
			var p := _rand_on(isl, 0.85)
			if not _clear_ok(p, 1.0):
				continue
			var h := island_y(isl, p.x, p.y)
			if h == -INF:
				continue
			var s := rng.randf_range(0.5, 1.8)
			var xf := Transform3D(Basis().rotated(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s * 1.2, s, s)), Vector3(p.x, h - s * 0.3, p.y))
			rock_items[i % 2].append([xf, Color(1, 1, 1).darkened(rng.randf() * 0.15)])
			if s > 0.7:
				var rcs := CollisionShape3D.new()
				rcs.shape = _hull_shape(rock_hulls[i % 2], xf.basis)
				rcs.position = xf.origin
				colliders.add_child(rcs)
		# --- shrubs
		for i in int(area * 0.02 * veg):
			var p := _rand_on(isl, 0.88)
			if not _clear_ok(p, 1.0) or (pr > 0.0 and p.distance_to(cc) < pr + 1.5):
				continue
			var h := island_y(isl, p.x, p.y)
			if h == -INF:
				continue
			var s := rng.randf_range(0.7, 1.4)
			var pick: Array = flowering if rng.randf() < 0.4 else shrubs
			bushes.append([pick[rng.randi() % pick.size()], Transform3D(Basis().rotated(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s)), Vector3(p.x, h - 0.05, p.y)), tint.darkened(0.1)])
		# --- trees: blossoms, pale birches, cypress spires and light oaks
		var tree_n := int(area / 85.0 * veg)
		var placed: Array[Vector2] = []
		var tries := 0
		while placed.size() < tree_n and tries < tree_n * 14:
			await _breathe()
			tries += 1
			var p := _rand_on(isl, 0.84)
			if not _clear_ok(p, 2.0) or (pr > 0.0 and p.distance_to(cc) < pr + 3.0):
				continue
			var ok := true
			for q in placed:
				if q.distance_to(p) < 5.0:
					ok = false
					break
			if not ok:
				continue
			placed.append(p)
			var h := island_y(isl, p.x, p.y)
			var roll := rng.randf()
			var variants: Array = v_blossom
			var leaf := Color(0.55, 0.66, 0.34)
			if roll < 0.38:
				leaf = Color(0.6, 0.66, 0.36).lerp(Color(0.7, 0.7, 0.4), rng.randf())
			elif roll < 0.6:
				variants = v_birch
				leaf = Color(0.86, 0.78, 0.4).lerp(Color(0.66, 0.76, 0.34), rng.randf())
			elif roll < 0.78:
				variants = v_cypress
				leaf = Color(0.3, 0.48, 0.28).lerp(Color(0.38, 0.54, 0.3), rng.randf())
			else:
				variants = v_oak
				leaf = Color(0.48, 0.66, 0.3).lerp(Color(0.92, 0.78, 0.4), rng.randf() * 0.4)
			var variant: Dictionary = variants[rng.randi() % variants.size()]
			var s := rng.randf_range(0.62, 0.95) * clampf(r / 14.0, 0.6, 1.0)
			var base := Vector3(p.x, h - 0.15, p.y)
			trees.append([variant, Transform3D(Basis().rotated(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s)), base), leaf])
			var cs := CollisionShape3D.new()
			var cyl := CylinderShape3D.new()
			cyl.radius = maxf(float(variant["trunk_r"]) * s * 1.15, 0.3)
			cyl.height = 4.0
			cs.shape = cyl
			cs.position = base + Vector3(0, 2.0, 0)
			colliders.add_child(cs)

	for i in 2:
		await _breathe()
		for mmi in FL.scatter(self, tufts[i], grass_mat, items["grass%d" % i], false, 95.0):
			grass_instances.append(mmi)
			mmi.set_meta("ranges", [55.0, 75.0, 95.0])
	for mmi in FL.scatter(self, short_tuft, short_mat, items["short"], false, 45.0):
		await _breathe()
		grass_instances.append(mmi)
		mmi.set_meta("ranges", [22.0, 34.0, 45.0])
	for k in meshes:
		await _breathe()
		var mat: Material = glow_mat if k in ["bulbs", "lanterns", "puffs"] else (grass_mat if k == "meadow" else plant_mat)
		FL.scatter(self, meshes[k], mat, items[k], k == "fern", 90.0)
	for v in 2:
		await _breathe()
		add_child(_multimesh(rock_meshes[v], ML.rock_mat(0.45, Color(0.7, 0.66, 0.6)), rock_items[v], true))
	FL.plant_trees(self, trees, 48.0, 110.0)
	await _breathe()
	FL.plant_trees(self, bushes, 48.0, 70.0)
	await _breathe()


## A convex collision shape from hull points, turned and scaled by `b`.
static func _hull_shape(points: PackedVector3Array, b: Basis) -> ConvexPolygonShape3D:
	var out := PackedVector3Array()
	out.resize(points.size())
	for i in points.size():
		out[i] = b * points[i]
	var sh := ConvexPolygonShape3D.new()
	sh.points = out
	return sh


func _vxf(p: Vector2, y: float, s: float) -> Transform3D:
	return Transform3D(Basis().rotated(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s)), Vector3(p.x, y, p.y))


# ================================================================ landmarks: ruins, waterfalls, chimes

func _add_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, collide: bool = false) -> MeshInstance3D:
	var mi := ML.mesh_instance(ML.box(size), mat)
	mi.position = pos
	parent.add_child(mi)
	if collide:
		var b := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = size
		cs.shape = bs
		b.add_child(cs)
		mi.add_child(b)
	return mi


func _column(parent: Node3D, pos: Vector3, height: float, radius: float = 0.45, broken: bool = false) -> void:
	var marble := SP.marble()
	await _breathe()
	var white := Color(1, 1, 1, 1)
	# square plinth
	var base := ML.mesh_instance(ML.box(Vector3(radius * 2.7, 0.3, radius * 2.7)), marble)
	await _breathe()
	base.position = pos + Vector3(0, 0.15, 0)
	parent.add_child(base)
	var h := height * (rng.randf_range(0.35, 0.7) if broken else 1.0)
	var r := radius
	var buf := FL.Buf.new()
	# attic base: two tori and a scotia
	FL._lathe(buf, pos + Vector3(0, 0.3, 0), Vector3.UP, [
		Vector2(r * 1.24, 0.0), Vector2(r * 1.3, 0.05), Vector2(r * 1.24, 0.11), Vector2(r * 1.08, 0.14),
		Vector2(r * 1.02, 0.2), Vector2(r * 1.1, 0.24), Vector2(r * 1.13, 0.27), Vector2(r * 1.06, 0.31), Vector2(r, 0.33),
	], 28, white, white)
	# shaft with a gentle entasis
	var shaft_prof: Array = []
	for i in 9:
		await _breathe()
		var t := float(i) / 8.0
		shaft_prof.append(Vector2(r * (1.0 - 0.13 * t + 0.035 * sin(PI * t)), 0.33 + h * t))
	var shaft_buf := FL.Buf.new()
	FL._lathe(shaft_buf, Vector3.ZERO, Vector3.UP, shaft_prof, 32, white, white)
	var shaft := ML.mesh_instance(shaft_buf.to_mesh(), SP.marble_fluted())
	await _breathe()
	shaft.position = pos
	parent.add_child(shaft)
	var top_y := 0.33 + h
	var rt := r * 0.87
	if broken:
		# a jagged break and fallen drums
		FL._lathe(buf, pos + Vector3(0, top_y, 0), Vector3.UP, [Vector2(rt, 0.0), Vector2(rt * 0.7, 0.12), Vector2(rt * 0.35, 0.05), Vector2(0.0, 0.16)], 9, white, white)
		for k in 2:
			await _breathe()
			var drum := ML.mesh_instance(ML.cylinder(rt, rt, rng.randf_range(0.6, 1.0), 20), SP.marble_fluted())
			var ang := rng.randf() * TAU
			drum.position = pos + Vector3(cos(ang), 0, sin(ang)) * (radius * 3.0 + k * 0.9) + Vector3(0, rt, 0)
			drum.rotation = Vector3(PI * 0.5, rng.randf() * TAU, 0)
			parent.add_child(drum)
	else:
		# necking, echinus and abacus
		FL._lathe(buf, pos + Vector3(0, top_y, 0), Vector3.UP, [
			Vector2(rt, 0.0), Vector2(rt * 1.04, 0.04), Vector2(rt, 0.08), Vector2(rt * 1.02, 0.14),
			Vector2(rt * 1.2, 0.26), Vector2(r * 1.32, 0.38), Vector2(r * 1.3, 0.42), Vector2(0.0, 0.42),
		], 28, white, white)
		var abacus := ML.mesh_instance(ML.box(Vector3(radius * 2.8, 0.26, radius * 2.8)), marble)
		await _breathe()
		abacus.position = pos + Vector3(0, top_y + 0.42 + 0.13, 0)
		parent.add_child(abacus)
		var ring := ML.mesh_instance(ML.torus(rt * 0.98, rt * 1.1), SP.gold())
		await _breathe()
		ring.position = pos + Vector3(0, top_y - 0.25, 0)
		parent.add_child(ring)
	parent.add_child(ML.mesh_instance(buf.to_mesh(), marble))
	await _breathe()
	var b := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = radius
	cyl.height = h + 0.35
	cs.shape = cyl
	cs.position = pos + Vector3(0, (h + 0.35) * 0.5, 0)
	b.add_child(cs)
	parent.add_child(b)


func _signpost(pos: Vector3, yaw: float, text: String) -> void:
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = yaw
	add_child(root)
	var wood := ML.std(Color(0.5, 0.36, 0.22), 0.9)
	_add_box(root, Vector3(0.2, 1.8, 0.2), Vector3(0, 0.9, 0), wood, true)
	_add_box(root, Vector3(1.6, 0.8, 0.12), Vector3(0, 1.6, 0), wood, true)
	var area := Area3D.new()
	area.set_meta("prompt", "Read the signpost")
	area.set_meta("text", text)
	area.add_to_group("readable")
	area.collision_layer = 0
	area.collision_mask = 0
	root.add_child(area)


func _build_landmarks() -> void:
	await _build_arrival()
	await _breathe()
	await _build_sanctum()
	await _breathe()
	await _build_hub()
	await _breathe()
	await _build_roost_tree()
	await _breathe()
	await _build_spire_top()
	await _breathe()
	await _build_crown_ruins()
	await _breathe()
	await _build_waterfalls()
	await _breathe()


func _build_arrival() -> void:
	# the gate you stepped through from the Verdant Forest
	var gp := Vector3(0, island_y(_islands["arrival"], 0, 86), 86)
	var root := Node3D.new()
	root.position = gp
	add_child(root)
	var carved := SP.marble_carved(Color(0.35, 0.85, 1.0), 0.35)
	await _breathe()
	for x: float in [-2.9, 2.9]:
		await _breathe()
		_add_box(root, Vector3(1.4, 7.2, 1.4), Vector3(x, 3.6, 0), carved, true)
	_add_box(root, Vector3(8.0, 1.2, 1.7), Vector3(0, 7.8, 0), carved, true)
	await _breathe()
	_add_box(root, Vector3(7.5, 0.4, 3.0), Vector3(0, 0.2, 0), SP.marble(), true)
	await _breathe()
	var disc := ML.mesh_instance(ML.disc(2.6, 48), ML.shader_mat("res://shaders/rune.gdshader", {"color": Color(0.35, 0.85, 1.0), "energy": 1.2, "open_amount": 1.0}), false)
	await _breathe()
	disc.rotation.x = PI * 0.5
	disc.position = Vector3(0, 3.8, 0)
	root.add_child(disc)
	var l := OmniLight3D.new()
	l.light_color = Color(0.4, 0.85, 1.0)
	l.light_energy = 2.0
	l.omni_range = 8.0
	l.position = Vector3(0, 3.8, -1.0)
	root.add_child(l)
	var area := Area3D.new()
	area.set_meta("prompt", "Look through the gate")
	area.set_meta("text", "Through the rune disc you glimpse the Verdant Forest, green and singing.\nThe way home will wait for you.")
	area.add_to_group("readable")
	area.collision_layer = 0
	area.collision_mask = 0
	area.position = Vector3(0, 0, -2.0)
	root.add_child(area)
	_signpost(Vector3(-4.5, island_y(_islands["arrival"], -4.5, 74), 74), PI * 0.25,
		"WELCOME TO THE FLOATING HIGHLANDS\nStepping stones lead west to the Sanctum, where an old instrument waits.\n[Space] in mid-air: double jump   [C]: dash")
	# a little ring of broken columns around the arrival lawn
	for i in 6:
		await _breathe()
		var ang := float(i) / 6.0 * TAU + 0.3
		var p := Vector2(cos(ang), sin(ang)) * 12.5 + Vector2(0, 70)
		if p.distance_to(Vector2(0, 86)) < 6.0 or p.distance_to(Vector2(-12, 66)) < 4.0:
			continue
		await _column(self, Vector3(p.x, island_y(_islands["arrival"], p.x, p.y) - 0.1, p.y), 5.0, 0.45, i % 2 == 0)


func _build_sanctum() -> void:
	var c: Vector3 = _isl_center("sanctum", 0.0)
	await _breathe()
	var root := Node3D.new()
	root.position = c
	add_child(root)
	# a rotunda: eight columns and a floating golden ring above
	for i in 8:
		await _breathe()
		var ang := float(i) / 8.0 * TAU
		await _column(root, Vector3(cos(ang) * 6.0, 0.0, sin(ang) * 6.0), 6.0, 0.42, i == 3)
	var ring := ML.mesh_instance(ML.torus(6.2, 6.8), SP.gold())
	await _breathe()
	ring.position = Vector3(0, 7.2, 0)
	root.add_child(ring)
	var ring2 := ML.mesh_instance(ML.torus(4.4, 4.7), SP.gold())
	await _breathe()
	ring2.position = Vector3(0, 8.6, 0)
	root.add_child(ring2)
	_restore_ribbons.append(ring2)
	var floor_disc := ML.mesh_instance(ML.cylinder(7.2, 7.4, 0.25, 40), SP.marble())
	await _breathe()
	floor_disc.position = Vector3(0, 0.05, 0)
	root.add_child(floor_disc)


func _build_hub() -> void:
	var c: Vector3 = _isl_center("hub", 0.0)
	await _breathe()
	var root := Node3D.new()
	root.position = c
	add_child(root)
	# a ring of tall columns around the Windward Terrace plaza
	for i in 12:
		await _breathe()
		var ang := float(i) / 12.0 * TAU + 0.13
		var broken := i % 4 == 1
		await _column(root, Vector3(cos(ang) * 10.5, 0.0, sin(ang) * 10.5), 7.0, 0.5, broken)
	var floor_disc := ML.mesh_instance(ML.cylinder(9.0, 9.2, 0.25, 48), SP.marble())
	await _breathe()
	floor_disc.position = Vector3(0, 0.05, 0)
	root.add_child(floor_disc)
	var inlay := ML.mesh_instance(ML.disc(6.0, 48), ML.shader_mat("res://shaders/rune.gdshader", {"color": Color(1.0, 0.85, 0.5), "energy": 0.25}), false)
	await _breathe()
	inlay.position = Vector3(0, 0.2, 0)
	root.add_child(inlay)
	# the chime arch at the heart of the plaza
	await _chime_arch(c + Vector3(0, 0.15, -1.5), 0.0)
	await _breathe()
	_signpost(edge_point("hub", Vector2(-0.69, 0.72), 6.0), PI * 0.75,
		"THE WINDWARD TERRACE\nNorth-east: the Lift Cliffs.   East: the Cloud Walk to the Songbird Roost.\nNorth-west: the Wind Gorge.   Above: the Crown, home of the Sky Lyre.")


## An arch hung with golden chimes that ring the notes of G major on the wind.
func _chime_arch(pos: Vector3, yaw: float) -> void:
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = yaw
	add_child(root)
	var marble := SP.marble()
	await _breathe()
	for x: float in [-2.4, 2.4]:
		await _breathe()
		var post := ML.mesh_instance(ML.cylinder(0.25, 0.32, 4.6, 12), marble)
		post.position = Vector3(x, 2.3, 0)
		root.add_child(post)
		var b := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = 0.32
		cyl.height = 4.6
		cs.shape = cyl
		cs.position = Vector3(x, 2.3, 0)
		b.add_child(cs)
		root.add_child(b)
	var beam := ML.mesh_instance(ML.cylinder(0.18, 0.18, 5.6, 10), SP.gold())
	await _breathe()
	beam.rotation.z = PI * 0.5
	beam.position = Vector3(0, 4.6, 0)
	root.add_child(beam)
	var chimes: Array[Node3D] = []
	for k in 7:
		await _breathe()
		var x := lerpf(-1.8, 1.8, float(k) / 6.0)
		var pivot := Node3D.new()
		pivot.position = Vector3(x, 4.5, 0)
		root.add_child(pivot)
		var tube_len := 1.6 - k * 0.13
		pivot.add_child(ML.segment(Vector3.ZERO, Vector3(0, -0.4, 0), 0.01, SP.string_mat(Color(1.0, 0.9, 0.7), 1.0)))
		var tube := ML.mesh_instance(ML.cylinder(0.07, 0.07, tube_len, 10), SP.gold())
		tube.position = Vector3(0, -0.4 - tube_len * 0.5, 0)
		pivot.add_child(tube)
		chimes.append(pivot)
	_chime_spots.append([root, chimes])


func _build_roost_tree() -> void:
	var c: Vector3 = _isl_center("roost", -0.4)
	await _breathe()
	var root := Node3D.new()
	root.position = c + Vector3(2, 0, 2)
	add_child(root)
	# an ancient blossom tree grown from the flora generator: buttress roots,
	# mossy bark, sprawling limbs and a crown of real blossom sprays
	var tree: Dictionary = FL.tree("roost", 23)
	await _breathe()
	root.add_child(ML.mesh_instance(tree["hi"], null, true))
	await _breathe()
	var leaf := FL.leaf_material("roost", float(tree["height"]), {"sway": 0.2})
	await _breathe()
	var cl := FL.cluster(2323, 56, FL.CELL_BLOSSOM, 0.75, 0.62)
	await _breathe()
	var items := []
	var tips: Array = tree["tips"]
	for tip: Vector3 in tips:
		await _breathe()
		var sc := rng.randf_range(2.6, 3.6)
		items.append([Transform3D(Basis().rotated(Vector3.UP, rng.randf() * TAU).scaled(Vector3(sc, sc * 0.8, sc)), tip + Vector3(0, 0.4, 0)), Color(0.64, 0.66, 0.42).lerp(Color(0.72, 0.7, 0.46), rng.randf())])
	items.append([Transform3D(Basis().scaled(Vector3(4.2, 3.2, 4.2)), Vector3(0.4, float(tree["height"]) - 2.5, -0.3)), Color(0.66, 0.68, 0.44)])
	root.add_child(FL.multimesh(cl, leaf, items, true))
	await _breathe()
	# wind chimes hang from the limb ends
	for tip: Vector3 in tips:
		await _breathe()
		for k in 2:
			_hang_chime(root, tip + Vector3(rng.randf_range(-1.2, 1.2), -1.0 - k * 0.4, rng.randf_range(-1.2, 1.2)))
	# a soft drift of petals, always falling from the crown
	var petals := FX.petals(Color(1.0, 0.8, 0.88), 9.0, float(tree["height"]) * 0.7, 40)
	await _breathe()
	petals.position = Vector3(0, 0, 0)
	root.add_child(petals)
	_roost_root = root
	_roost_height = float(tree["height"])
	var tb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = (tree["bark"] as Mesh).create_trimesh_shape()
	await _breathe()
	tb.add_child(cs)
	root.add_child(tb)
	_chime_spots.append([root, []])
	_p["roost_tree"] = root.position


func _tint(mi: MeshInstance3D, col: Color) -> void:
	# canopy meshes have no vertex colour: the foliage shader multiplies COLOR,
	# so give single canopies their own instance colour through a multimesh-free path
	var m := mi.material_override as ShaderMaterial
	if m != null:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = mi.mesh
		mm.instance_count = 1
		mm.set_instance_color(0, col)
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = m
		mmi.transform = mi.transform
		mi.get_parent().add_child(mmi)
		mi.queue_free()


func _hang_chime(parent: Node3D, pos: Vector3) -> void:
	parent.add_child(ML.segment(pos, pos - Vector3(0, 0.8, 0), 0.01, SP.string_mat(Color(1.0, 0.9, 0.7), 1.0)))
	var tube := ML.mesh_instance(ML.cylinder(0.06, 0.06, 0.8, 8), SP.gold())
	tube.position = pos - Vector3(0, 1.2, 0)
	parent.add_child(tube)


func _build_spire_top() -> void:
	var c: Vector3 = _isl_center("spire", 0.0)
	await _breathe()
	# an old tuning fork of stone at the very top
	var marble := SP.marble()
	await _breathe()
	for x: float in [-0.7, 0.7]:
		await _breathe()
		var prong := ML.mesh_instance(ML.cylinder(0.22, 0.28, 3.6, 10), marble)
		prong.position = c + Vector3(x, 2.4, -2.0)
		add_child(prong)
		ML.make_solid_convex(prong)
	var fork_base := ML.mesh_instance(ML.box(Vector3(1.9, 0.6, 0.6)), marble)
	await _breathe()
	fork_base.position = c + Vector3(0, 0.6, -2.0)
	add_child(fork_base)
	ML.make_solid_convex(fork_base)
	await _breathe()
	var stem := ML.mesh_instance(ML.cylinder(0.3, 0.4, 0.8, 10), marble)
	await _breathe()
	stem.position = c + Vector3(0, 0.2, -2.0)
	add_child(stem)
	ML.make_solid_convex(stem)
	await _breathe()
	_fsharp_target = c + Vector3(0, 1.6, 0)


func _build_crown_ruins() -> void:
	var c: Vector3 = _isl_center("crown", 0.0)
	await _breathe()
	for i in 10:
		await _breathe()
		var ang := float(i) / 10.0 * TAU + 0.31
		if absf(wrapf(ang - PI * 0.5, -PI, PI)) < 0.5:
			continue   # leave the south side open toward the lift
		var p := Vector2(cos(ang), sin(ang)) * 11.0 + Vector2(c.x, c.z)
		await _column(self, Vector3(p.x, island_y(_islands["crown"], p.x, p.y) - 0.1, p.y), 6.5, 0.48, i % 3 == 2)


func _build_waterfalls() -> void:
	var specs := [["arrival", Vector2(1, 0.25), 3.2], ["hub", Vector2(0.2, 1), 4.5], ["roost", Vector2(0.6, 0.8), 3.4], ["sanctum", Vector2(-0.9, 0.3), 2.6], ["g2", Vector2(-0.8, -0.6), 2.2]]
	for spec in specs:
		await _breathe()
		var d: Vector2 = (spec[1] as Vector2).normalized()
		var e := edge_point(spec[0], d, 2.5)
		var pts: Array[Vector3] = []
		pts.append(e + Vector3(0, -0.05, 0))
		for k in 1:
			pts.append(Vector3(e.x + d.x * 2.6, e.y - 0.6, e.z + d.y * 2.6))
		var drop := e.y - CLOUD_Y + 4.0
		for k in 12:
			var t := float(k + 1) / 12.0
			pts.append(Vector3(e.x + d.x * (3.2 + t * 3.0), e.y - 0.8 - t * drop, e.z + d.y * (3.2 + t * 3.0)))
		var mat := ML.shader_mat("res://shaders/waterfall.gdshader", {"speed": rng.randf_range(1.3, 1.8), "brightness": 1.1})
		add_child(ML.mesh_instance(ML.fall_sheet(pts, spec[2], Vector3(-d.y, 0, d.x), 0.45, 0.35), mat, false))
		# a little spring pool where it starts
		var pool := ML.mesh_instance(ML.cylinder(spec[2] * 0.7, spec[2] * 0.7, 0.08, 20), ML.shader_mat("res://shaders/water.gdshader", {"glow": 0.4}), false)
		pool.position = e + Vector3(-d.x, 0.02, -d.y) * 1.2 + Vector3(0, 0.06, 0)
		add_child(pool)
		for k in 5:
			var ang := float(k) / 5.0 * TAU
			var stone := ML.mesh_instance(ML.lumpy_blob(0.45, 900 + k, 0.3, 8, 10, 0.7), ML.rock_mat(0.5))
			stone.position = pool.position + Vector3(cos(ang), 0.1, sin(ang)) * spec[2] * 0.75
			add_child(stone)
		var mist := FX.sparkles(Color(0.9, 0.95, 1.0), 1.5, 14)
		mist.position = e + Vector3(d.x * 3.0, -2.0, d.y * 3.0)
		add_child(mist)
		if spec[0] == "arrival" or spec[0] == "hub":
			var snd := Audio.make_loop_player("water", -2.0)
			snd.position = e + Vector3(0, -1.0, 0)
			add_child(snd)


# ================================================================ gameplay

func _build_gameplay() -> void:
	# --- wayshrines (checkpoints)
	_shrine("Arrival", Vector2(5, 75))
	await _breathe()
	_shrine("The Sanctum", Vector2(_islands["sanctum"]["c"]) + Vector2(4.5, 8.0))
	await _breathe()
	_shrine("Windward Terrace", Vector2(_islands["hub"]["c"]) + Vector2(0, 6.0))
	await _breathe()
	_shrine("The Lift Cliffs", Vector2(_islands["cliff"]["c"]) + Vector2(-3.5, 3.5))
	await _breathe()
	_shrine("Songbird Roost", Vector2(_islands["roost"]["c"]) + Vector2(-9.0, -2.0))
	await _breathe()
	_shrine("Wind Gorge", Vector2(_islands["g1"]["c"]) + Vector2(3.5, 3.0))
	await _breathe()
	_shrine("Gorge Heights", Vector2(_islands["g2"]["c"]) + Vector2(3.0, 3.5))
	await _breathe()
	_shrine("The Crown", Vector2(_islands["crown"]["c"]) + Vector2(5.5, 9.0))
	await _breathe()

	# --- the Harp on its pedestal in the Sanctum
	_pedestal = HarpPedestal.new()
	_pedestal.position = _isl_center("sanctum", 0.18)
	await _breathe()
	add_child(_pedestal)
	_pedestal.taken.connect(_on_harp_taken)

	# --- string bridge: Sanctum -> Windward Terrace (pluck G then D)
	await _bridge_pair("sanctum", "hub", [4, 1])
	await _breathe()
	# --- a shortcut home: Windward Terrace -> Arrival (pluck D, B, G)
	await _bridge_pair("hub", "arrival", [1, 6, 4])
	await _breathe()

	# --- the Lift Cliffs: two sky lifts up to the cliff top (Lost String 1)
	var l1: Vector3 = _p["lift1"]
	var ledge_top: float = _islands["ledge"]["top"]
	var ledge_in := edge_point("ledge", -Vector2(0.6, -0.8), 0.4).y - 0.05
	var lift1 := SkyLift.new()
	var base1 := l1.y - 0.05
	lift1.levels = [base1, lerpf(base1, ledge_in, 1.0 / 3.0), lerpf(base1, ledge_in, 2.0 / 3.0), ledge_in]
	lift1.level = 0
	lift1.post_offset = Vector3(-3.2, 0, -1.0)
	lift1.position = Vector3(l1.x, 0, l1.z)
	add_child(lift1)
	_lifts.append(lift1)
	var l2: Vector3 = _p["lift2"]
	var cliff_top := edge_point("cliff", -Vector2(0.8, -0.6), 0.5).y - 0.05
	var lift2 := SkyLift.new()
	lift2.levels = [l2.y - 6.0, l2.y - 0.05, lerpf(l2.y, cliff_top, 0.5), cliff_top]
	lift2.level = 3
	lift2.post_offset = Vector3(1.5, 0, 3.3)
	lift2.position = Vector3(l2.x, 0, l2.z)
	add_child(lift2)
	_lifts.append(lift2)
	_signpost(edge_point("hub", Vector2(0.45, -0.89), 5.0), -PI * 0.15,
		"THE LIFT CLIFFS\nThe lifts hang from the sky on strings.\nPluck a note, then a HIGHER one to raise a lift - a LOWER one to bring it down.")
	var s1 := LostString.new()
	s1.position = _isl_center("cliff", 1.6) + Vector3(1.5, 0, -1.5)
	await _breathe()
	add_child(s1)
	await _gazebo(_isl_center("cliff", 0.0) + Vector3(1.5, 0, -1.5))
	await _breathe()
	_shrike(Vector3(_p["lift2"].x - 4.0, ledge_top - 3.0, _p["lift2"].z + 2.0), 10.0, 7.0, 16.0)
	await _breathe()

	# --- the Cloud Walk: hidden paths east to the Songbird Roost
	var e_hub := edge_point("hub", Vector2(1, 0.05), 1.2)
	var mid := _isl_center("mid", 0.0)
	await _breathe()
	var e_mid_w := edge_point("mid", Vector2(-1, 0.3), 1.0)
	var e_mid_e := edge_point("mid", Vector2(1, 0.2), 1.0)
	var e_roost := edge_point("roost", Vector2(-1, -0.15), 1.5)
	_cloud_path([e_hub + Vector3(0, -0.05, 0), Vector3(e_hub.x + 7.5, lerpf(e_hub.y, mid.y, 0.3), e_hub.z + 2.0),
		Vector3(e_hub.x + 14.5, lerpf(e_hub.y, mid.y, 0.65), e_hub.z - 3.0), e_mid_w + Vector3(0, -0.05, 0)])
	_cloud_path([e_mid_e + Vector3(0, -0.05, 0), Vector3(e_mid_e.x + 6.5, lerpf(mid.y, e_roost.y, 0.3), e_mid_e.z + 2.5),
		Vector3(e_mid_e.x + 13.0, lerpf(mid.y, e_roost.y, 0.6), e_mid_e.z - 0.5), e_roost + Vector3(0, -0.05, 0)])
	_signpost(edge_point("hub", Vector2(1, -0.3), 4.0), -PI * 0.5,
		"THE CLOUD WALK\nThe old road east is woven of cloud, and only strings can see it.\nSweep the harp [R] at the edge to reveal the way.")
	_squall(mid + Vector3(0, 3.0, -7.5))
	await _breathe()

	# --- the Songbird Roost: calm the shrikes, the flock returns (Lost String 2),
	#     then sing with them to ride up to the Echo Spire (F#)
	var roost_c := _isl_center("roost", 0.0)
	await _breathe()
	var tree: Vector3 = _p["roost_tree"]
	_string2 = LostString.new()
	_string2.start_hidden = true
	_string2.position = tree + Vector3(-3.5, 1.6, 3.0)
	add_child(_string2)
	var spire_top := _isl_center("spire", 0.0)
	await _breathe()
	var flock := SongbirdFlock.new()
	_flock = flock
	_flock.roost = tree + Vector3(0, 15.0, 0)
	_flock.listen_point = roost_c + Vector3(-4.0, 0.5, 2.0)
	flock.phrase = [4, 6, 1]
	flock.path_up = [roost_c + Vector3(-2, 8, -2), roost_c.lerp(spire_top, 0.55) + Vector3(-2, 12, 4), spire_top + Vector3(0, 6, 3), spire_top + Vector3(0, 1.2, 2.5)]
	flock.path_down = [spire_top + Vector3(-2, 6, 4), roost_c.lerp(spire_top, 0.45) + Vector3(-4, 8, 6), roost_c + Vector3(-5, 1.0, 3)]
	add_child(_flock)
	for i in 3:
		await _breathe()
		var sh = _shrike(roost_c + Vector3(0, -1.0, 0), 10.0 + i * 1.5, 8.0 + i * 1.5, 26.0)
		sh.calm_target = tree + Vector3(0, 16.0, 0)
		_roost_shrikes.append(sh)
		sh.calmed.connect(_on_roost_shrike_calmed)
	var fs := LostNote.new()
	fs.note = 7
	fs.position = _fsharp_target
	add_child(fs)
	fs.collected.connect(_on_fsharp)

	# --- the Wind Gorge: wind harps to the high isle (Lost String 3)
	var g1 := _isl_center("g1", 0.0)
	await _breathe()
	var g2 := _isl_center("g2", 0.0)
	await _breathe()
	var hub_c := _isl_center("hub", 0.0)
	await _breathe()
	var to_g1 := Vector2(g1.x - hub_c.x, g1.z - hub_c.z).normalized()
	var wh1_pos := edge_point("hub", to_g1, 4.5)
	_p["wh1"] = wh1_pos
	var lookout := _isl_center("lookout", 0.0)
	await _breathe()
	_wind_harp(wh1_pos, [[5, _stream_target("g1", wh1_pos)], [2, _stream_target("lookout", wh1_pos)]])
	await _breathe()
	var to_g2 := Vector2(g2.x - g1.x, g2.z - g1.z).normalized()
	var wh2_pos := edge_point("g1", to_g2, 3.5)
	_wind_harp(wh2_pos, [[1, _stream_target("g2", wh2_pos)], [5, _stream_target("hub", wh2_pos)]])
	await _breathe()
	var to_hub := Vector2(hub_c.x - g2.x, hub_c.z - g2.z).normalized()
	var wh3_pos := edge_point("g2", to_hub, 3.0)
	_p["wh3"] = wh3_pos
	# the way home starts beyond the rim: you have to mean to leap into it
	_wind_harp(wh3_pos, [[4, _stream_target("hub", wh3_pos)]], 4.8)
	await _breathe()
	var s3 := LostString.new()
	s3.position = g2 + Vector3(-1.5, 1.8, -2.0)
	add_child(s3)
	await _altar(g2 + Vector3(-1.5, 0.0, -2.0))
	await _breathe()
	# the Heights' squalls hover out over the drop, away from the altar and
	# the stream home, and their gusts are gentler up here
	var q1 := _squall(g2 + Vector3(7.5, 3.0, -6.0) - Vector3(to_hub.x, 0, to_hub.y) * 2.0)
	await _breathe()
	q1.set("push_strength", 5.0)
	var q2 := _squall(g2 + Vector3(-8.5, 3.5, 3.0) - Vector3(to_hub.x, 0, to_hub.y) * 2.0)
	await _breathe()
	q2.set("push_strength", 5.0)
	_squall(lookout + Vector3(0, 2.5, -5.5))
	await _breathe()
	_signpost(lookout + Vector3(1.5, -0.1, 2.0), PI * 0.6,
		"THE WIND GORGE LOOKOUT\nThe gorge winds north-west, island to island, on roads of wind.\nWind harps turn when you pluck one of their strings.")

	# --- a shrike circles the Windward Terrace
	_shrike(hub_c + Vector3(6, 0, -6), 13.0, 10.0, 15.0)
	await _breathe()

	# --- the Lyre Lift and the Crown
	var ll: Vector3 = _p["lyre_lift"]
	var crown_top := edge_point("crown", Vector2(0, 1), 0.5).y - 0.05
	_lyre_lift = SkyLift.new()
	var lv: Array[float] = []
	for k in 7:
		await _breathe()
		lv.append(lerpf(ll.y - 0.05, crown_top, float(k) / 6.0))
	_lyre_lift.levels = lv
	_lyre_lift.level = 0
	_lyre_lift.deck_size = Vector2(5.0, 4.6)
	_lyre_lift.dormant = true
	_lyre_lift.dormant_text = "The great lift hangs from the Sky Lyre's own strings - three of them are missing.\nBring back the three Lost Strings."
	_lyre_lift.post_offset = Vector3(3.6, 0, 0)
	_lyre_lift.position = Vector3(ll.x, 0, ll.z)
	_lyre_lift.scale_mode = true
	add_child(_lyre_lift)
	_lifts.append(_lyre_lift)
	# a gentle marble ramp from the lift's top landing up onto the Crown, so
	# nobody has to hop the lip of the island
	var crown_isl: Dictionary = _islands["crown"]
	var rz0: float = ll.z - float(_lyre_lift.deck_size.y) * 0.5 + 0.5
	var rz1 := ll.z - 2.9 - 3.0
	var ra := Vector3(ll.x, crown_top, rz0)
	var rb := Vector3(ll.x, maxf(island_y(crown_isl, ll.x, rz1), crown_top - 0.5) + 0.03, rz1)
	var rlen := ra.distance_to(rb)
	var rtheta := asin(clampf((rb.y - ra.y) / rlen, -1.0, 1.0))
	var rbasis := Basis(Vector3.RIGHT, rtheta)
	var rup := rbasis * Vector3.UP
	var ramp := _add_box(self, Vector3(3.8, 0.3, rlen), (ra + rb) * 0.5 - rup * 0.15, SP.marble(), true)
	await _breathe()
	ramp.basis = rbasis
	for sx: float in [-1.0, 1.0]:
		await _breathe()
		var rail := _add_box(self, Vector3(0.18, 0.18, rlen), (ra + rb) * 0.5 + rup * 0.06 + Vector3(sx * 1.85, 0, 0), SP.gold())
		rail.basis = rbasis
	_lyre = SkyLyre.new()
	_lyre.position = _isl_center("crown", -0.1) + Vector3(0, 0, -1.5)
	await _breathe()
	add_child(_lyre)
	_lyre.scale_completed.connect(restore)
	restore_point = _isl_center("crown", 1.0) + Vector3(0, 0, 8.0)
	await _breathe()
	var trigger := Area3D.new()
	trigger.collision_layer = 0
	trigger.collision_mask = 2
	var tcs := CollisionShape3D.new()
	var tcyl := CylinderShape3D.new()
	tcyl.radius = 12.0
	tcyl.height = 8.0
	tcs.shape = tcyl
	trigger.add_child(tcs)
	add_child(trigger)
	trigger.global_position = _isl_center("crown", 3.0)
	await _breathe()
	trigger.body_entered.connect(_on_crown_entered)


func _shrine(shrine_name: String, p: Vector2) -> void:
	var w := Wayshrine.new()
	w.shrine_name = shrine_name
	w.position = ground_v(p, -0.05)
	add_child(w)


## A pair of anchor stones on two islands, facing each other.
func _bridge_pair(near_isl: String, far_isl: String, seq: Array) -> void:
	var a: Vector2 = _islands[near_isl]["c"]
	var b: Vector2 = _islands[far_isl]["c"]
	var d := (b - a).normalized()
	var from := edge_point(near_isl, d, 0.6)
	var to := edge_point(far_isl, -d, 0.6)
	var side := Vector3(-d.y, 0, d.x)
	var far := AnchorStone.new()
	far.position = to + side * 2.8 + Vector3(d.x, 0, d.y) * 1.6
	far.position.y = ground_y(far.position.x, far.position.z) - 0.1
	far.rotation.y = atan2(d.x, d.y)
	add_child(far)
	var near := AnchorStone.new()
	var typed: Array[int] = []
	for n in seq:
		await _breathe()
		typed.append(n)
	near.sequence = typed
	near.partner = far
	near.deck_from = from + Vector3(0, -0.05, 0)
	near.deck_to = to + Vector3(0, -0.05, 0)
	near.position = from + side * 2.8 - Vector3(d.x, 0, d.y) * 1.6
	near.position.y = ground_y(near.position.x, near.position.z) - 0.1
	near.rotation.y = atan2(-d.x, -d.y)
	add_child(near)


func _cloud_path(pts: Array) -> void:
	# two small marble posts with glowing caps mark where each end touches land
	for end in [pts[0], pts[pts.size() - 1]]:
		var e: Vector3 = end
		var nxt: Vector3 = pts[1] if end == pts[0] else pts[pts.size() - 2]
		var d := Vector3(nxt.x - e.x, 0, nxt.z - e.z).normalized()
		var side := Vector3(-d.z, 0, d.x)
		for sgn: float in [-1.0, 1.0]:
			var pp := e - d * 0.8 + side * sgn * 2.8
			pp.y = ground_y(pp.x, pp.z)
			if pp.y == -INF:
				continue
			var post := ML.mesh_instance(ML.cylinder(0.16, 0.22, 1.5, 8), SP.marble())
			post.position = pp + Vector3(0, 0.75, 0)
			add_child(post)
			var orb := ML.mesh_instance(ML.sphere(0.2, 10, 8), ML.emissive(Color(0.85, 0.95, 1.0), 2.5), false)
			orb.position = pp + Vector3(0, 1.65, 0)
			add_child(orb)
	var cp := CloudPath.new()
	var typed: Array[Vector3] = []
	for p in pts:
		typed.append(p)
	cp.points = typed
	add_child(cp)
	_cloud_paths.append(cp)


## Where a wind stream from `from` should drop you on island `isl_name`.
func _stream_target(isl_name: String, from: Vector3) -> Vector3:
	var c: Vector2 = _islands[isl_name]["c"]
	var d := (Vector2(from.x, from.z) - c).normalized()
	var r: float = _islands[isl_name]["r"]
	var p := edge_point(isl_name, d, minf(r * 0.45, 5.0))
	return p + Vector3(0, 4.0, 0)


func _wind_harp(pos: Vector3, bearings: Array, mouth: float = 3.4) -> void:
	var wh := WindHarp.new()
	wh.bearings = bearings
	wh.mouth_offset = mouth
	wh.position = pos + Vector3(0, -0.15, 0)
	add_child(wh)


func _shrike(home: Vector3, radius: float, altitude: float, aggro: float) -> Node:
	var s := Shrike.new()
	s.home = home
	s.radius = radius
	s.altitude = altitude
	s.aggro_range = aggro
	add_child(s)
	return s


func _squall(pos: Vector3) -> Node:
	var q := Squall.new()
	q.home = pos
	q.position = pos
	add_child(q)
	return q


func _gazebo(pos: Vector3) -> void:
	for i in 4:
		await _breathe()
		var ang := float(i) / 4.0 * TAU + PI * 0.25
		await _column(self, pos + Vector3(cos(ang) * 3.0, -0.1, sin(ang) * 3.0), 4.2, 0.3)
	var roof := ML.mesh_instance(ML.cylinder(0.4, 3.8, 1.4, 16), SP.marble())
	await _breathe()
	roof.position = pos + Vector3(0, 5.6, 0)
	add_child(roof)
	ML.make_solid_convex(roof)
	await _breathe()
	var orb := ML.mesh_instance(ML.sphere(0.35, 12, 8), SP.gold())
	await _breathe()
	orb.position = pos + Vector3(0, 6.5, 0)
	add_child(orb)


func _altar(pos: Vector3) -> void:
	var a := ML.mesh_instance(ML.cylinder(1.1, 1.3, 0.6, 16), SP.marble())
	await _breathe()
	a.position = pos + Vector3(0, 0.3, 0)
	add_child(a)
	ML.make_solid_convex(a)
	await _breathe()
	var r := ML.mesh_instance(ML.torus(1.0, 1.15), SP.gold())
	await _breathe()
	r.position = pos + Vector3(0, 0.62, 0)
	add_child(r)


# ================================================================ progress events

func _on_harp_taken() -> void:
	GameState.show_message("You take up the Harp of the Highlands!\nIts seven strings are tuned to G major: G A B C D E... and a seventh string that will not sound.", 7.0)
	await get_tree().create_timer(7.5).timeout
	GameState.show_message("[%s] switches between flute and harp. Each pluck sends a wave of sound around you.\n[R] with the harp sweeps every string at once." % GameState.binding_text("switch_instrument"), 7.0)
	await get_tree().create_timer(7.5).timeout
	GameState.show_message("The anchor stone at the Sanctum's edge waits for G, then D.\nPluck them nearby to string a bridge to the Windward Terrace.", 6.5)


func _on_roost_shrike_calmed() -> void:
	var left := 0
	for s in _roost_shrikes:
		if not s.is_calm():
			left += 1
	if left > 0:
		if not GameState.restored:
			GameState.show_message("A Shrike shatters. %d still circle the Roost." % left, 3.0)
		return
	GameState.show_message("The Roost falls quiet... and the songbirds come home.", 4.5)
	_roost_celebration()
	_flock.gather()
	await get_tree().create_timer(2.5).timeout
	if is_instance_valid(_string2):
		_string2.reveal()
	await get_tree().create_timer(4.0).timeout
	GameState.show_message("The flock sings G - B - D from the roost tree.\nPlay their song back on the harp and they may carry you somewhere high.", 6.0)


## The Roost is healed: the old tree lights up with swirling motes, a column
## of sparkles, drifting blossom and a warm glow that stays.
func _roost_celebration() -> void:
	if _roost_root == null:
		return
	var h := _roost_height
	var gold := Color(1.0, 0.85, 0.5)
	var pink := Color(1.0, 0.7, 0.85)
	FX.sound_wave(self, _roost_root.global_position + Vector3(0, 0.5, 0), gold, 22.0, 1.6)
	FX.sound_wave(self, _roost_root.global_position + Vector3(0, h * 0.6, 0), pink, 16.0, 1.3)
	for k in 6:
		FX.burst(self, _roost_root.global_position + Vector3(rng.randf_range(-6, 6), rng.randf_range(h * 0.45, h * 0.9), rng.randf_range(-6, 6)), [gold, pink, Color(0.7, 1.0, 0.9)][k % 3], 40, 6.0, 0.3)
	var swirl := FX.orbit_motes(gold, 8.0, h, 160)
	_roost_root.add_child(swirl)
	var swirl2 := FX.orbit_motes(pink, 5.0, h * 0.8, 90, -0.09)
	_roost_root.add_child(swirl2)
	var rise := FX.rising_column(Color(1.0, 0.95, 0.75), 3.0, h + 6.0, 70)
	_roost_root.add_child(rise)
	var notes := FX.note_fountain(gold, 9.0, h * 0.75, 18)
	_roost_root.add_child(notes)
	var petals := FX.petals(pink, 11.0, h * 0.85, 120)
	_roost_root.add_child(petals)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.82, 0.6)
	light.light_energy = 0.0
	light.omni_range = 24.0
	light.position = Vector3(0, h * 0.6, 0)
	_roost_root.add_child(light)
	create_tween().tween_property(light, "light_energy", 2.2, 3.0)
	Audio.play("restore", -6.0)


func _on_fsharp() -> void:
	Audio.play("restore", -4.0)
	GameState.show_message("F♯! The missing string sings at last - every melody in the sky resolves.\nThe songbirds will carry you back down when you're ready.", 7.0)


func _on_notes_changed() -> void:
	GameState.objectives_changed.emit()


func _on_crown_entered(body: Node3D) -> void:
	if not body.is_in_group("player") or _guardians_spawned or GameState.restored:
		return
	if not _lyre.restrung:
		return
	_guardians_spawned = true
	GameState.show_message("The last of the dissonance gathers around the Sky Lyre!\nBreak every Shrike and Squall on the Crown with their combos.", 5.0)
	Audio.play("shriek", 0.0, 0.8)
	var c := _isl_center("crown", 0.0)
	for i in 3:
		var s := _shrike(c + Vector3(0, -1.0, -1.0), 9.0 + i * 1.5, 7.0 + i * 1.2, 30.0)
		s.set("_attack_cd", 4.0 + i * 2.0)
		_guardians.append(s)
		s.connect("calmed", _on_guardian_calmed)
	for p: Vector3 in [Vector3(7.5, 3.0, -4.0), Vector3(-7.5, 3.0, -3.0)]:
		var q := _squall(c + p)
		q.set("push_strength", 6.0)
		q.set("_cd", 6.0 + _guardians.size())
		_guardians.append(q)
		q.connect("calmed", _on_guardian_calmed)


var _parade: Array[Node3D] = []

## Debug (Y): a Shrike and a Squall frozen in front of you to look at; press
## again to see them calmed, and again to clear them away.
func debug_parade(at: Vector3, yaw: float) -> void:
	if not _parade.is_empty():
		if _parade[0].call("is_calm"):
			for c in _parade:
				c.queue_free()
			_parade.clear()
			return
		for c in _parade:
			c.call("calm_instantly")
		return
	var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
	var right := Vector3(cos(yaw), 0, -sin(yaw))
	var sh := Shrike.new()
	sh.home = at + fwd * 5.0 - right * 1.8 + Vector3(0, 1.6, 0)
	sh.radius = 0.0
	sh.altitude = 0.0
	add_child(sh)
	sh.set_physics_process(false)
	sh.rotation.y = yaw + PI * 0.75
	_parade.append(sh)
	var q := Squall.new()
	q.home = at + fwd * 6.0 + right * 2.4 + Vector3(0, 1.8, 0)
	q.position = q.home
	add_child(q)
	q.set_physics_process(false)
	q.rotation.y = yaw + PI
	_parade.append(q)


## Debug (U): restring and arm the Sky Lyre and play its scale, to see it
## open into the portal.
func debug_selftest() -> void:
	if not _lyre.restrung:
		_lyre.restring(_lyre.global_position + Vector3(0, 2, 6))
	_lyre.arm()
	_lyre.call("debug_complete")


## Debug (K): calm every creature at once.
func debug_calm_all() -> void:
	for e in get_tree().get_nodes_in_group("shrike"):
		e.call("calm_instantly")
	for e in get_tree().get_nodes_in_group("squall"):
		e.call("calm_instantly")


func _on_guardian_calmed() -> void:
	var left := 0
	for g in _guardians:
		if not g.call("is_calm"):
			left += 1
	if left > 0:
		GameState.show_message("%d still resist the song." % left, 2.0)
		return
	GameState.show_message("The Crown is quiet. The Sky Lyre waits for its scale:\nG, A, B, C, D, E, F♯.", 6.0)
	_lyre.arm()
	GameState.objectives_changed.emit()


## Interacting with the dormant Lyre Lift while carrying all three strings.
func offer_strings() -> void:
	if not _lyre_lift.dormant or GameState.strings_found < 3:
		return
	_lyre_lift.wake()
	_lyre.restring(_lyre_lift.deck_top())
	Audio.play("string_form", 2.0)
	GameState.show_message("The three Lost Strings fly up into the sky, back to the Sky Lyre.\nThe great lift's strings pull taut: climb the scale to rise - G, A, B, C, D, E, F♯.", 7.0)
	GameState.objectives_changed.emit()


## The F# clue: while F# is lost, every sour F in the sky sends a mint wisp
## drifting toward the Echo Spire.
func sour_clue(from: Vector3) -> void:
	if GameState.has_note(7) or _fsharp_target == Vector3.ZERO:
		return
	var orb := Node3D.new()
	add_child(orb)
	orb.global_position = from
	orb.add_child(ML.mesh_instance(ML.sphere(0.18, 10, 8), ML.emissive(Color(0.5, 1.0, 0.85), 5.0, true), false))
	var trail := FX.sparkles(Color(0.5, 1.0, 0.85), 0.3, 20)
	trail.local_coords = false
	orb.add_child(trail)
	var l := OmniLight3D.new()
	l.light_color = Color(0.5, 1.0, 0.85)
	l.light_energy = 1.5
	l.omni_range = 5.0
	orb.add_child(l)
	var to := _fsharp_target
	var dist := from.distance_to(to)
	var travel := minf(dist, 70.0)
	var end := from + (to - from).normalized() * travel
	var dur := travel / 9.0
	var tw := orb.create_tween()
	tw.tween_method(func(k: float) -> void:
		orb.global_position = from.lerp(end, k) + Vector3(0, sin(k * PI) * travel * 0.15, 0)
	, 0.0, 1.0, dur).set_trans(Tween.TRANS_SINE)
	tw.tween_property(orb, "scale", Vector3.ONE * 0.01, 1.0)
	tw.tween_callback(orb.queue_free)
	if not _sour_hint and GameState.has_harp:
		_sour_hint = true
		GameState.show_message("That note sounded... wrong. A sour F where the melody wanted something brighter.\nThe sour note drifts away as a mint-green light - toward where the missing note waits?", 7.0)


# ================================================================ the HUD's view of this region

func objective_text() -> String:
	if GameState.restored:
		if _lyre != null and _lyre.portal_open:
			return "Enter the Sky Lyre's portal"
		return "The Floating Highlands are restored"
	if not GameState.has_harp:
		return "Seek the instrument in the Sanctum (west)"
	var fs := "found" if GameState.has_note(7) else "?"
	if GameState.strings_found >= 3 and GameState.has_note(7):
		if _lyre_lift != null and _lyre_lift.dormant:
			return "Offer the Lost Strings at the great lift"
		return "Climb the scale to the Crown"
	return "Lost Strings  %d / 3     F♯  %s" % [GameState.strings_found, fs]


func map_markers() -> Array:
	return [
		["Start", Vector2(0, 78), Color(1.0, 0.8, 0.5)],
		["Sanctum", _islands["sanctum"]["c"], Color(0.55, 1.0, 0.88)],
		["Windward Terrace", _islands["hub"]["c"], Color(1.0, 0.9, 0.55)],
		["Lift Cliffs", _islands["cliff"]["c"], Color(1.0, 0.78, 0.45)],
		["Songbird Roost", _islands["roost"]["c"], Color(1.0, 0.85, 0.9)],
		["Echo Spire", _islands["spire"]["c"], Color(0.5, 1.0, 0.85)],
		["Wind Gorge", _islands["g1"]["c"], Color(0.75, 0.95, 1.0)],
		["The Crown", _islands["crown"]["c"], Color(1.0, 0.95, 0.7)],
	]


func debug_spots() -> Array:
	var hub := _isl_center("hub", 0.3)
	return [
		["Sanctum (Harp)", _isl_center("sanctum", 0.3) + Vector3(0, 0, 9), _isl_center("sanctum", 1.5)],
		["Windward Terrace", hub + Vector3(0, 0, 8), hub + Vector3(0, 2, -10)],
		["Lift 1", Vector3(_p["lift1"].x, _p["lift1"].y, _p["lift1"].z) - Vector3(3.5, -0.3, -4.0), _p["lift1"]],
		["Ledge (lift 2)", _isl_center("ledge", 0.3), _p["lift2"] + Vector3(0, 6, 0)],
		["Cloud Walk edge", edge_point("hub", Vector2(1, 0.05), 3.0) + Vector3(0, 0.3, 0), _isl_center("mid", 0.0)],
		["Songbird Roost", _isl_center("roost", 0.3) + Vector3(-6, 0, 4), _p["roost_tree"] + Vector3(0, 8.0, 0)],
		["Echo Spire", _isl_center("spire", 0.5) + Vector3(0, 0, 2.5), _fsharp_target],
		["Wind harp (Terrace)", _p["wh1"] + (hub - _p["wh1"]).normalized() * 6.0 + Vector3(0, 0.4, 0), _p["wh1"] + Vector3(0, 3, 0)],
		["Wind stream (Terrace)", _p["wh1"] + (_isl_center("g1", 0.0) - _p["wh1"]).normalized() * Vector3(1, 0, 1) * 3.6 + Vector3(0, 0.5, 0), _isl_center("g1", 2.0)],
		["Wind Gorge 1", _isl_center("g1", 0.3), _isl_center("g2", 0.0)],
		["Gorge Heights", _isl_center("g2", 0.3) - Vector3(to_hub_flat().x, 0, to_hub_flat().y) * 2.5, _isl_center("g2", 1.8) + Vector3(-1.5, 0, -2.0)],
		["Lyre Lift", _p["lyre_lift"] + Vector3(0, 0.3, 6.0), _p["lyre_lift"]],
		["The Crown", restore_point, _isl_center("crown", 4.0)],
	]


func to_hub_flat() -> Vector2:
	var g2: Vector2 = _islands["g2"]["c"]
	var hub: Vector2 = _islands["hub"]["c"]
	return (hub - g2).normalized()


## Camera path for the arrival flyover: [position, look-at] pairs.
func flyover_points() -> Array:
	var hub := _isl_center("hub", 0.0)
	var crown := _isl_center("crown", 0.0)
	return [
		[Vector3(170, 70, 120), hub + Vector3(0, 10, 0)],
		[Vector3(90, 62, -110), crown + Vector3(0, 6, 0)],
		[Vector3(-70, 44, -60), hub + Vector3(0, 12, 0)],
		[Vector3(-40, 22, 95), spawn_point + Vector3(0, 2, -10)],
	]


# ================================================================ minimap

func _build_map() -> void:
	var img := Image.create(MAP_SIZE, MAP_SIZE, false, Image.FORMAT_RGBA8)
	var bg_noise := FastNoiseLite.new()
	bg_noise.seed = 9
	bg_noise.frequency = 0.02
	for py in MAP_SIZE:
		await _breathe()
		for px in MAP_SIZE:
			var x := map_rect.position.x + (px + 0.5) / MAP_SIZE * map_rect.size.x
			var z := map_rect.position.y + (py + 0.5) / MAP_SIZE * map_rect.size.y
			var n := bg_noise.get_noise_2d(x, z)
			img.set_pixel(px, py, Color(0.62, 0.72, 0.86).lerp(Color(0.86, 0.9, 0.96), clampf(n + 0.5, 0.0, 1.0)))
	var order: Array = _islands.values()
	order.sort_custom(func(a, b) -> bool: return float(a["top"]) < float(b["top"]))
	for isl in order:
		await _breathe()
		var c: Vector2 = isl["c"]
		var r: float = float(isl["r"]) * 1.15
		var x0 := int((c.x - r - map_rect.position.x) / map_rect.size.x * MAP_SIZE)
		var x1 := int((c.x + r - map_rect.position.x) / map_rect.size.x * MAP_SIZE) + 1
		var z0 := int((c.y - r - map_rect.position.y) / map_rect.size.y * MAP_SIZE)
		var z1 := int((c.y + r - map_rect.position.y) / map_rect.size.y * MAP_SIZE) + 1
		var lift := clampf((float(isl["top"]) + 5.0) / 70.0, 0.0, 1.0)
		for py in range(maxi(z0, 0), mini(z1, MAP_SIZE)):
			await _breathe()
			for px in range(maxi(x0, 0), mini(x1, MAP_SIZE)):
				var x := map_rect.position.x + (px + 0.5) / MAP_SIZE * map_rect.size.x
				var z := map_rect.position.y + (py + 0.5) / MAP_SIZE * map_rect.size.y
				var p := Vector2(x, z) - c
				var e := _edge_r(isl, atan2(p.y, p.x))
				var u := p.length() / e
				if u > 1.0:
					if u < 1.08:
						img.set_pixel(px, py, img.get_pixel(px, py).darkened(0.35))
					continue
				var col := _top_color(isl, x, z, u)
				col = col.lightened(lift * 0.25) * (0.85 + 0.25 * (1.0 - u))
				if u > 0.92:
					col = col.darkened(0.3)
				col.a = 1.0
				img.set_pixel(px, py, col)
	map_texture = ImageTexture.create_from_image(img)
	await _breathe()


# ================================================================ ambience

func _build_particles() -> void:
	# drifting petals and light motes over the main islands
	for spec in [["hub", Color(1.0, 0.9, 0.95)], ["arrival", Color(1.0, 0.95, 0.7)], ["roost", Color(1.0, 0.85, 0.9)], ["sanctum", Color(0.7, 1.0, 0.9)], ["crown", Color(1.0, 0.95, 0.75)]]:
		await _breathe()
		var isl: Dictionary = _islands[spec[0]]
		var p := GPUParticles3D.new()
		p.amount = 60
		p.lifetime = 9.0
		p.preprocess = 9.0
		var pm := ParticleProcessMaterial.new()
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		var r: float = isl["r"]
		pm.emission_box_extents = Vector3(r, 4.0, r)
		pm.direction = Vector3(1, -0.2, 0.3)
		pm.spread = 40.0
		pm.initial_velocity_min = 0.4
		pm.initial_velocity_max = 1.2
		pm.gravity = Vector3(0.1, -0.08, 0)
		pm.turbulence_enabled = true
		pm.turbulence_noise_strength = 1.0
		pm.turbulence_influence_min = 0.03
		pm.turbulence_influence_max = 0.1
		pm.scale_min = 0.6
		pm.scale_max = 1.2
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.2, 0.8, 1.0])
		var col: Color = spec[1]
		g.colors = PackedColorArray([Color(col.r, col.g, col.b, 0), col, col, Color(col.r, col.g, col.b, 0)])
		var gt := GradientTexture1D.new()
		gt.gradient = g
		pm.color_ramp = gt
		p.process_material = pm
		var quad := QuadMesh.new()
		quad.size = Vector2(0.12, 0.12)
		quad.material = FX.glow_quad_material(Color(1, 1, 1), 1.5)
		p.draw_pass_1 = quad
		p.position = _isl_center(spec[0], 4.0)
		p.visibility_aabb = AABB(Vector3(-r - 10, -10, -r - 10), Vector3(r * 2 + 20, 20, r * 2 + 20))
		add_child(p)
	# small rocks drifting around the bigger islands
	var rock := ML.rock_mat(0.4, Color(0.7, 0.66, 0.6))
	await _breathe()
	var blob := ML.lumpy_blob(1.0, 4545, 0.35, 8, 10, 0.8)
	await _breathe()
	var items := []
	for isl_name in ["arrival", "sanctum", "hub", "roost", "crown", "g2", "cliff"]:
		await _breathe()
		var isl: Dictionary = _islands[isl_name]
		var c: Vector2 = isl["c"]
		var r: float = isl["r"]
		for k in int(r * 0.5):
			var ang := rng.randf() * TAU
			var d := r + rng.randf_range(4.0, 14.0)
			var s := rng.randf_range(0.3, 1.4)
			var pos := Vector3(c.x + cos(ang) * d, float(isl["top"]) + rng.randf_range(-12.0, 4.0), c.y + sin(ang) * d)
			items.append([Transform3D(Basis().rotated(Vector3(rng.randf(), rng.randf(), rng.randf()).normalized(), rng.randf() * TAU).scaled(Vector3(s, s * 0.8, s)), pos), Color(1, 1, 1)])
	add_child(_multimesh(blob, rock, items, true))
	await _breathe()


func _process(delta: float) -> void:
	if listener_target == null or not GameState.in_game:
		return
	# chimes sway and ring on the wind
	var t := Time.get_ticks_msec() * 0.001
	for spot in _chime_spots:
		var chimes: Array = spot[1]
		for k in chimes.size():
			(chimes[k] as Node3D).rotation.z = sin(t * 1.7 + k * 0.9) * 0.12
			(chimes[k] as Node3D).rotation.x = sin(t * 1.3 + k * 1.3) * 0.08
	_chime_t -= delta
	if _chime_t <= 0.0:
		_chime_t = rng.randf_range(5.0, 9.0)
		_ring_chimes()
	_bird_t -= delta
	if _bird_t <= 0.0:
		_bird_t = rng.randf_range(4.0, 9.0) * (0.5 if GameState.restored else 1.0)
		var off := Vector3(rng.randf_range(-25, 25), rng.randf_range(4, 12), rng.randf_range(-25, 25))
		Audio.play_at("bird_%d" % (rng.randi() % 3), listener_target.global_position + off, -8.0, rng.randf_range(1.0, 1.25))
	if _rainbow != null:
		_rainbow.rotation.y += delta * 0.01


## The nearest chime arch rings a few notes of G major. While F# is lost,
## a sour F slips in where F# belongs.
func _ring_chimes() -> void:
	var best = null
	var best_d := 55.0
	for spot in _chime_spots:
		var n: Node3D = spot[0]
		var d := n.global_position.distance_to(listener_target.global_position)
		if d < best_d:
			best_d = d
			best = spot
	if best == null:
		return
	var at: Vector3 = (best[0] as Node3D).global_position + Vector3(0, 4.0, 0)
	var sc: Array = GameState.scale()
	var count := rng.randi_range(2, 4)
	for k in count:
		var n: int = sc[rng.randi() % 7]
		if k == count - 1 and rng.randf() < 0.55:
			n = 7
		var played := n
		if n == 7 and not GameState.has_note(7):
			played = 3
		var delay := 0.35 * k + rng.randf_range(0.0, 0.1)
		get_tree().create_timer(delay).timeout.connect(func() -> void:
			Audio.play_at("chime_%d" % played, at, -6.0)
			if played == 3:
				sour_clue(at)
		)


# ================================================================ restoration

func restore() -> void:
	GameState.mark_restored()
	GameState.unlock("highlands_restored")
	Audio.play("restore", 2.0)
	Audio.set_music_mode("highlands_restored")
	var tw := create_tween().set_parallel(true)
	tw.tween_property(env, "adjustment_saturation", 1.18, 6.0)
	tw.tween_property(env, "tonemap_exposure", 1.16, 6.0)
	tw.tween_property(sun, "light_energy", 1.9, 6.0)
	tw.tween_property(sun, "light_color", Color(1.0, 0.88, 0.7), 6.0)
	_sea_mat.set_shader_parameter("warmth", 0.25)
	tw.tween_method(func(v: float) -> void: _sea_mat.set_shader_parameter("warmth", v), 0.25, 0.6, 6.0)
	for cp in _cloud_paths:
		cp.call("make_permanent")
	for e in get_tree().get_nodes_in_group("shrike"):
		e.call("calm_instantly")
	for e in get_tree().get_nodes_in_group("squall"):
		e.call("calm_instantly")
	if _flock != null:
		_flock.gather()
	for r in _restore_ribbons:
		var m := r as MeshInstance3D
		if m != null:
			m.material_override = ML.emissive(Color(1.0, 0.85, 0.5), 3.0)
	# a rainbow arcs over the islands
	var rb_mat := ML.shader_mat("res://shaders/rainbow.gdshader", {"alpha": 0.0})
	_rainbow = ML.mesh_instance(ML.torus(150.0, 165.0), rb_mat, false)
	_rainbow.rotation.x = PI * 0.5
	_rainbow.position = Vector3(-10, -40, -20)
	add_child(_rainbow)
	tw.tween_method(func(v: float) -> void: rb_mat.set_shader_parameter("alpha", v), 0.0, 0.45, 8.0)
	# a ring of light sweeps out from the Lyre
	var ring := ML.mesh_instance(ML.torus(0.9, 1.0), ML.emissive(Color(0.7, 1.0, 0.9), 6.0, true), false)
	ring.position = _lyre.global_position + Vector3(0, 1.0, 0)
	add_child(ring)
	var rt := create_tween().set_parallel(true)
	rt.tween_property(ring, "scale", Vector3(260, 6, 260), 6.0).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	rt.tween_property(ring, "transparency", 1.0, 6.0)
	rt.chain().tween_callback(ring.queue_free)
	GameState.objectives_changed.emit()


# ---------------------------------------------------------------- loading in slices

var _slice_us := 0

## Hands a frame back to the engine once a slice of generation work has run,
## so the loading screen keeps drawing while the world is built.
func _breathe() -> void:
	if Time.get_ticks_usec() - _slice_us > 12000:
		await get_tree().process_frame
		_slice_us = Time.get_ticks_usec()
