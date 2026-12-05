extends Node3D
## Region III: The Forgotten Swamp (B minor).
## A drowned marsh at dusk: tea-dark water under bald cypress hung with
## moss, stilt huts on crooked piles, boardwalks lit by lanterns, a sinking
## chapel, the bones of something enormous, a gasworks of toxic vents, a
## fen of whispering fog, a lake of giant mossbacks, the Hollowcap Grove, and
## in the far north the Heart of the Mire, where the Mirelord waits.
## Builds everything procedurally; the puzzles live in scripts/gameplay/swamp.

signal progress(fraction: float, label: String)

const ML := preload("res://scripts/world/mesh_lib.gd")
const FL := preload("res://scripts/world/flora.gd")
const FX := preload("res://scripts/gameplay/fx.gd")
const CK := preload("res://scripts/gameplay/creature_kit.gd")
const SP := preload("res://scripts/world/swamp_props.gd")
const LostNote := preload("res://scripts/gameplay/lost_note.gd")
const Wayshrine := preload("res://scripts/gameplay/highlands/wayshrine.gd")
const Heartbloom := preload("res://scripts/gameplay/heartbloom.gd")
const Lectern := preload("res://scripts/gameplay/swamp/violin_lectern.gd")
const DriftLog := preload("res://scripts/gameplay/swamp/drift_log.gd")
const LilyPad := preload("res://scripts/gameplay/swamp/whirl_pad.gd")
const Bubble := preload("res://scripts/gameplay/swamp/toxic_bubble.gd")
const Geyser := preload("res://scripts/gameplay/swamp/geyser.gd")
const Wisp := preload("res://scripts/gameplay/swamp/fen_wisp.gd")
const FenStone := preload("res://scripts/gameplay/swamp/fen_stone.gd")
const ToxicFog := preload("res://scripts/gameplay/swamp/toxic_fog.gd")
const Mossback := preload("res://scripts/gameplay/swamp/mossback.gd")
const Swing := preload("res://scripts/gameplay/swamp/vine_swing.gd")
const Shelf := preload("res://scripts/gameplay/swamp/fungus_shelf.gd")
const SwampBloom := preload("res://scripts/world/swamp_bloom.gd")
const HollowcapGrove := preload("res://scripts/gameplay/swamp/hollowcap_grove.gd")
const BoneChimes := preload("res://scripts/gameplay/swamp/bone_chimes.gd")
const SourFrog := preload("res://scripts/gameplay/swamp/sour_frog.gd")
const DrownedGate := preload("res://scripts/gameplay/swamp/drowned_gate.gd")
const Mirelord := preload("res://scripts/gameplay/swamp/mirelord.gd")
const BogLurker := preload("res://scripts/gameplay/swamp/bog_lurker.gd")
const MireToad := preload("res://scripts/gameplay/swamp/mire_toad.gd")
const Bloatfly := preload("res://scripts/gameplay/swamp/bloatfly.gd")
const Mudling := preload("res://scripts/gameplay/swamp/mudling.gd")

# ---------------------------------------------------------------- layout
const HALF := 180.0
const STEP := 2.0
const WATER_Y := 0.0

const SPAWN := Vector2(0, 150)
const LAND_C := Vector2(0, 142)         # Ferryman's Landing
const CHAPEL_C := Vector2(46, 112)      # the Sunken Chapel (the violin)
const VILLAGE_C := Vector2(0, 72)       # Mirewatch, the stilt village
const POOL_C := Vector2(-86, 34)        # the Drift: a deep pool on the Blackwater channel (E)
const ISLE_C := Vector2(-89, 34)        # the islet in the middle of its whirl
const GAS_C := Vector2(94, 24)          # the Gasworks (F#)
const SPIRE_C := Vector2(112, 2)        # the Rot Spire
const FEN_C := Vector2(-98, -82)        # the Whispering Fen (G)
const LAKE_C := Vector2(96, -86)        # Mossback Lake (A)
const GROVE_C := Vector2(-34, -30)      # the Hollowcap Grove (C#)
const RIBS_C := Vector2(52, -24)        # the giant's bones (a Heartbloom)
const GATE_C := Vector2(0, -98)         # the Drowned Gate
const ARENA_C := Vector2(0, -134)       # the Heart of the Mire (the Mirelord)
const ARENA_R := 26.0

const CHANNEL := [Vector2(-136, -70), Vector2(-108, -24), Vector2(-88, 8), Vector2(-86, 34), Vector2(-92, 64), Vector2(-104, 104), Vector2(-114, 150), Vector2(-124, 200)]

## [centre, radius, height] islands of firm ground for the landmarks
const ISLANDS := [
	[LAND_C, 15.0, 0.55], [CHAPEL_C, 13.0, 0.45], [VILLAGE_C, 15.0, 0.5],
	[RIBS_C, 17.0, 0.55], [Vector2(-32, -9), 6.0, 0.45], [Vector2(-72, -50), 7.0, 0.45],
	[Vector2(96, -50), 6.0, 0.45], [GATE_C + Vector2(0, 8), 7.0, 0.5], [Vector2(-58, 34), 6.0, 0.5],
	[Vector2(74, 36), 7.0, 0.5],
	# the Hollowcap Grove's island, and the hummocks of its three rhythm stones
	[GROVE_C, 12.0, 0.45], [Vector2(-15.79, -19.55), 2.6, 0.4],
	[Vector2(-26.97, -49.79), 2.6, 0.4], [Vector2(-50.34, -43.19), 2.6, 0.4],
]
## [centre, radius, depth] deep water
const DEEPS := [
	[POOL_C, 27.0, -3.6], [LAKE_C, 31.0, -4.0], [GROVE_C, 27.0, -0.45], [FEN_C, 36.0, -2.6],
]

## Boardwalks: polylines of (x, z); the deck rides a little above water or ground.
const WALKS := [
	[Vector2(0, 147), Vector2(1, 134), Vector2(5, 120), Vector2(-3, 104), Vector2(0, 88)],
	[Vector2(6, 140), Vector2(20, 132), Vector2(32, 124), Vector2(38, 118)],
	[Vector2(-12, 70), Vector2(-28, 62), Vector2(-42, 50), Vector2(-52, 40), Vector2(-58, 34)],
	[Vector2(-58, 34), Vector2(-61.5, 34)],
	[Vector2(13, 70), Vector2(32, 60), Vector2(52, 48), Vector2(70, 38)],
	[Vector2(-6, 58), Vector2(-14, 40), Vector2(-22, 22), Vector2(-28, 4), Vector2(-32, -8)],
	[Vector2(-38, -14), Vector2(-50, -24), Vector2(-62, -38), Vector2(-70, -48)],
	[Vector2(8, 58), Vector2(22, 32), Vector2(38, 6), Vector2(48, -8)],
	[Vector2(60, -34), Vector2(74, -42), Vector2(88, -47), Vector2(96, -50), Vector2(96, -56.5)],
	[Vector2(0, 58), Vector2(3, 32), Vector2(-3, 4), Vector2(4, -28), Vector2(1, -60), Vector2(0, -90)],
]

const KEEP_CLEAR := [
	[LAND_C, 13.0], [CHAPEL_C, 13.0], [VILLAGE_C, 15.0], [POOL_C, 30.0], [GAS_C, 30.0],
	[SPIRE_C, 16.0], [FEN_C, 34.0], [LAKE_C, 33.0], [GROVE_C, 31.0], [RIBS_C, 18.0],
	[GATE_C, 12.0], [ARENA_C, 36.0], [Vector2(-72, -50), 8.0], [Vector2(96, -50), 8.0],
]

var rng := RandomNumberGenerator.new()
var _na := FastNoiseLite.new()
var _nb := FastNoiseLite.new()
var _nc := FastNoiseLite.new()
var _n := 0
var _heights := PackedFloat32Array()
var _walk_d := PackedFloat32Array()

var env: Environment
var sun: DirectionalLight3D
var world_env: WorldEnvironment
var water_mat: ShaderMaterial
var ground_mat: ShaderMaterial
var grass_instances: Array[MultiMeshInstance3D] = []
var grass_full_counts: Array[int] = []
var map_texture: ImageTexture
var map_rect := Rect2(-HALF, -HALF, HALF * 2.0, HALF * 2.0)
var spawn_point := Vector3.ZERO
var monument_point := Vector3.ZERO
var restore_point := Vector3.ZERO
var listener_target: Node3D
var water_y := 0.0
var fall_y := -30.0
var fall_damage := true
var rescue_text := "The bog drags at you... and spits you back onto firmer ground."

var _tree_spots: Array[Vector2] = []
var _walk_pts: Array = []          # deck polylines in 3D (for the map)
var _fen_fog: FogVolume
var _mists: Array[FogVolume] = []
var _toxic_fogs: Array[Node] = []
var _gate = null
var _boss = null
var _frogs: Array = []
var _frog_t := 6.0
var _amb_t := 3.0
var _wisps_ambient: Array[Node3D] = []
var _p := {}                      # named points for puzzles and debug
var _fen_wisp = null
var _bloom: Node3D
var _lake_beasts: Array = []
var _rib_chimes: Node3D
var _rib_heart = null
var _mire_heart = null
var _fireflies: GPUParticles3D


func _ready() -> void:
	add_to_group("swamp")


# ================================================================ generation

func generate() -> void:
	_slice_us = Time.get_ticks_usec()
	rng.seed = 30331
	_na.seed = 101
	_na.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_na.frequency = 0.011
	_na.fractal_octaves = 3
	_nb.seed = 202
	_nb.frequency = 0.045
	_nc.seed = 303
	_nc.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_nc.frequency = 0.03
	_nc.fractal_octaves = 2

	_build_environment()
	await _breathe()
	progress.emit(0.05, "Thickening the mist...")
	await get_tree().process_frame
	await _build_terrain()
	await _breathe()
	await _build_water()
	await _breathe()
	await _build_far_lands()
	await _breathe()
	progress.emit(0.25, "Sinking the boardwalks...")
	await get_tree().process_frame
	await _build_boardwalks()
	await _breathe()
	progress.emit(0.35, "Growing the bald cypress...")
	await get_tree().process_frame
	await _build_trees()
	await _breathe()
	progress.emit(0.5, "Hanging the moss...")
	await get_tree().process_frame
	await _build_ground_cover()
	await _breathe()
	progress.emit(0.6, "Raising the stilt huts...")
	await get_tree().process_frame
	await _build_landmarks()
	await _breathe()
	progress.emit(0.72, "Waking the frogs...")
	await get_tree().process_frame
	await _build_particles()
	await _breathe()
	progress.emit(0.8, "Drowning the notes...")
	await get_tree().process_frame
	await _build_gameplay()
	await _breathe()
	progress.emit(0.92, "Drawing the map...")
	await get_tree().process_frame
	await _build_map()
	await _breathe()
	_amb_player = Audio.make_ambient_player("swamp_loop", AMB_DB)
	add_child(_amb_player)
	GameState.notes_changed.connect(_on_notes_changed)
	progress.emit(1.0, "Ready")


# ================================================================ height field

func _dist_to_polyline(p: Vector2, pts: Array) -> float:
	var best := INF
	for i in pts.size() - 1:
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		var ab := b - a
		var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		best = minf(best, p.distance_to(a + ab * t))
	return best


func _walk_distance(p: Vector2) -> float:
	var best := INF
	for w in WALKS:
		best = minf(best, _dist_to_polyline(p, w))
	return best


func _height_fn(x: float, z: float) -> float:
	var p := Vector2(x, z)
	# the marsh: shallow water and mud flats, with mossy hummocks rising out
	var h := -0.55 + _na.get_noise_2d(x, z) * 1.25 + _nb.get_noise_2d(x, z) * 0.28
	h += smoothstep(0.12, 0.5, _nc.get_noise_2d(x, z)) * 1.25
	# scattered sink-holes
	h -= smoothstep(-0.35, -0.6, _nc.get_noise_2d(x * 1.7 + 40.0, z * 1.7)) * 1.8
	# the Blackwater channel
	var dc := _dist_to_polyline(p, CHANNEL)
	h = minf(h, lerpf(h, -3.2 + _nb.get_noise_2d(x, z) * 0.3, smoothstep(13.0, 7.0, dc)))
	# deep pools, the lake, the fen basin
	for d in DEEPS:
		var c: Vector2 = d[0]
		var r: float = d[1]
		var dd := p.distance_to(c)
		h = minf(h, lerpf(h, float(d[2]) + _nb.get_noise_2d(x * 2.0, z * 2.0) * 0.2, smoothstep(r + 5.0, r - 3.0, dd)))
	# islands of firm ground for the landmarks
	for isl in ISLANDS:
		var c2: Vector2 = isl[0]
		var r2: float = isl[1]
		var w := smoothstep(r2 + 6.0, r2 - 1.0, p.distance_to(c2))
		h = lerpf(h, float(isl[2]) + _nb.get_noise_2d(x * 1.5, z * 1.5) * 0.12, w)
	# the gasworks: a crusted rise around the Rot Spire
	var dg := p.distance_to(GAS_C)
	h = lerpf(h, 0.75 + _nb.get_noise_2d(x * 2.0, z * 2.0) * 0.18, smoothstep(34.0, 24.0, dg))
	h = lerpf(h, 0.8, smoothstep(18.0, 12.0, p.distance_to(SPIRE_C)))
	# the Heart of the Mire: a flat bowl of firm mud ringed by a bank
	var da := p.distance_to(ARENA_C)
	var bank := smoothstep(ARENA_R + 9.0, ARENA_R + 3.0, da) * smoothstep(ARENA_R - 0.5, ARENA_R + 3.0, da)
	# the way in, from the gate to the south
	var to_gate := p - ARENA_C
	var gap := smoothstep(10.0, 5.0, absf(to_gate.x)) * (1.0 if to_gate.y > 0.0 else 0.0)
	h = lerpf(h, 3.2, bank * (1.0 - gap))
	h = lerpf(h, 0.2 + _nb.get_noise_2d(x * 3.0, z * 3.0) * 0.06, smoothstep(ARENA_R + 0.5, ARENA_R - 2.0, da))
	# the causeway from the gate down into the bowl
	if absf(x) < 6.0 and z > ARENA_C.y + ARENA_R - 2.0 and z < GATE_C.y + 6.0:
		h = lerpf(h, 0.45, smoothstep(6.0, 3.5, absf(x)))
	# mountains and dead forest around the rim
	var edge := maxf(absf(x), absf(z))
	h += smoothstep(148.0, 176.0, edge) * (11.0 + _na.get_noise_2d(x * 2.0, z * 2.0) * 5.0)
	return h


func _color_fn(x: float, z: float, h: float) -> Color:
	var p := Vector2(x, z)
	var n := _na.get_noise_2d(x * 3.0, z * 3.0)
	var c := Color(0.26, 0.27, 0.17).lerp(Color(0.32, 0.32, 0.2), clampf(n * 0.8 + 0.5, 0.0, 1.0))
	c = c.lerp(Color(0.24, 0.22, 0.13), clampf(_nb.get_noise_2d(x * 2.0, z * 2.0), 0.0, 1.0) * 0.6)
	if h < 0.25:
		c = c.lerp(Color(0.2, 0.17, 0.11), smoothstep(0.25, -0.5, h))
	# the fen is pale and drowned, the gasworks yellowed
	c = c.lerp(Color(0.36, 0.38, 0.3), smoothstep(40.0, 20.0, p.distance_to(FEN_C)) * 0.5)
	c = c.lerp(Color(0.2, 0.16, 0.1), smoothstep(ARENA_R + 6.0, ARENA_R - 4.0, p.distance_to(ARENA_C)) * 0.8)
	return c


## Height of the rendered terrain at any point (exact triangle interpolation).
func ground_y(x: float, z: float) -> float:
	var gx := clampf((x + HALF) / STEP, 0.0, _n - 1.001)
	var gz := clampf((z + HALF) / STEP, 0.0, _n - 1.001)
	var i := int(gx)
	var j := int(gz)
	var fx := gx - i
	var fz := gz - j
	var h00 := _heights[j * _n + i]
	var h10 := _heights[j * _n + i + 1]
	var h01 := _heights[(j + 1) * _n + i]
	var h11 := _heights[(j + 1) * _n + i + 1]
	if fx + fz <= 1.0:
		return h00 + (h10 - h00) * fx + (h01 - h00) * fz
	return h11 + (h01 - h11) * (1.0 - fx) + (h10 - h11) * (1.0 - fz)


func ground_v(p: Vector2, offset: float = 0.0) -> Vector3:
	return Vector3(p.x, ground_y(p.x, p.y) + offset, p.y)


## Ground or water surface, whichever is higher.
func surface_y(x: float, z: float) -> float:
	return maxf(ground_y(x, z), WATER_Y)


func walk_dist(x: float, z: float) -> float:
	var i := clampi(int(round((x + HALF) / STEP)), 0, _n - 1)
	var j := clampi(int(round((z + HALF) / STEP)), 0, _n - 1)
	return _walk_d[j * _n + i]


func _is_clear(p: Vector2, margin: float) -> bool:
	for k in KEEP_CLEAR:
		if p.distance_to(k[0]) < float(k[1]) + margin:
			return false
	if walk_dist(p.x, p.y) < 2.4 + margin:
		return false
	return true


# ================================================================ environment

func _build_environment() -> void:
	world_env = WorldEnvironment.new()
	env = Environment.new()
	var sky_mat := ML.shader_mat("res://shaders/sky.gdshader", {
		"top_color": Color(0.11, 0.12, 0.16), "mid_color": Color(0.26, 0.26, 0.3),
		"horizon_color": Color(0.56, 0.45, 0.38), "ground_color": Color(0.08, 0.08, 0.09),
		"cloud_cover": 0.66, "cloud_scale": 0.6, "cirrus": 0.25, "haze": 0.9,
		"sun_tint": Color(1.0, 0.66, 0.45), "cloud_light": Color(0.72, 0.64, 0.62), "cloud_shadow": Color(0.2, 0.2, 0.25),
	})
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.62
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.0
	env.tonemap_white = 6.0
	# no bloom in the swamp: the gloom reads better crisp, and the glowing
	# motes over the water bloomed into bright smudges
	env.glow_enabled = false
	env.ssao_enabled = true
	env.ssao_radius = 1.6
	env.ssao_intensity = 2.0
	env.fog_enabled = true
	env.fog_light_color = Color(0.27, 0.28, 0.32)
	env.fog_light_energy = 1.0
	env.fog_sun_scatter = 0.45
	env.fog_density = 0.0062
	env.fog_aerial_perspective = 0.4
	env.fog_sky_affect = 0.45
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.0
	env.volumetric_fog_albedo = Color(0.55, 0.56, 0.62)
	env.volumetric_fog_emission = Color(0.012, 0.012, 0.018)
	env.volumetric_fog_anisotropy = 0.55
	env.volumetric_fog_length = 72.0
	env.volumetric_fog_ambient_inject = 0.35
	env.volumetric_fog_sky_affect = 0.2
	env.adjustment_enabled = true
	env.adjustment_saturation = 0.84
	env.adjustment_contrast = 1.14
	env.adjustment_brightness = 0.95
	world_env.environment = env
	add_child(world_env)

	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-17.0, -128.0, 0.0)
	sun.light_color = Color(0.95, 0.7, 0.52)
	sun.light_energy = 1.0
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 130.0
	sun.light_volumetric_fog_energy = 2.2
	add_child(sun)


func set_ground_fog(amount: float, time: float = 0.0) -> void:
	if env == null:
		return
	var target := (0.014 if not GameState.restored else 0.006) * amount
	if time <= 0.0:
		env.volumetric_fog_density = target
	else:
		create_tween().tween_property(env, "volumetric_fog_density", target, time)


func set_menu_view(_on: bool, _time: float = 0.0) -> void:
	pass


func apply_quality(q: int) -> void:
	if env == null:
		return
	env.ssao_enabled = q >= 1
	env.volumetric_fog_enabled = q >= 1
	env.volumetric_fog_length = 72.0 if q >= 2 else 50.0
	sun.directional_shadow_max_distance = [65.0, 100.0, 130.0][q]
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if q == 0 else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	var density: float = [0.35, 0.65, 1.0][q]
	for i in grass_instances.size():
		var mmi := grass_instances[i]
		mmi.multimesh.visible_instance_count = int(grass_full_counts[i] * density)
		var ranges: Array = mmi.get_meta("ranges", [40.0, 60.0, 80.0])
		mmi.visibility_range_end = ranges[q]
	if water_mat != null:
		water_mat.set_shader_parameter("reflection", 0.0 if q == 0 else 1.0)


# ================================================================ terrain and water

func _build_terrain() -> void:
	_n = int(HALF * 2.0 / STEP) + 1
	_heights.resize(_n * _n)
	_walk_d.resize(_n * _n)
	for j in _n:
		await _breathe()
		for i in _n:
			var x := -HALF + i * STEP
			var z := -HALF + j * STEP
			_heights[j * _n + i] = _height_fn(x, z)
			_walk_d[j * _n + i] = _walk_distance(Vector2(x, z))
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	verts.resize(_n * _n)
	normals.resize(_n * _n)
	colors.resize(_n * _n)
	uvs.resize(_n * _n)
	for j in _n:
		await _breathe()
		for i in _n:
			var k := j * _n + i
			var x := -HALF + i * STEP
			var z := -HALF + j * STEP
			var h := _heights[k]
			verts[k] = Vector3(x, h, z)
			var hl := _heights[j * _n + maxi(i - 1, 0)]
			var hr := _heights[j * _n + mini(i + 1, _n - 1)]
			var hd := _heights[maxi(j - 1, 0) * _n + i]
			var hu := _heights[mini(j + 1, _n - 1) * _n + i]
			normals[k] = Vector3(hl - hr, 2.0 * STEP, hd - hu).normalized()
			colors[k] = _color_fn(x, z, h)
			# trails across the hummocks near the boardwalk ends, and the gasworks' crust
			var trail := clampf(1.0 - _walk_d[k] / 3.5, 0.0, 1.0) * smoothstep(0.1, 0.5, h)
			var tox := smoothstep(34.0, 18.0, Vector2(x, z).distance_to(GAS_C))
			uvs[k] = Vector2(trail, tox)
	idx.resize((_n - 1) * (_n - 1) * 6)
	var w := 0
	for j in _n - 1:
		await _breathe()
		for i in _n - 1:
			var v00 := j * _n + i
			var v10 := v00 + 1
			var v01 := v00 + _n
			var v11 := v01 + 1
			idx[w] = v00
			idx[w + 1] = v10
			idx[w + 2] = v01
			idx[w + 3] = v10
			idx[w + 4] = v11
			idx[w + 5] = v01
			w += 6
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	await _breathe()
	ground_mat = ML.shader_mat("res://shaders/swamp_ground.gdshader")
	await _breathe()
	ground_mat.set_shader_parameter("moss_color", Color(0.21, 0.27, 0.14))
	var mi := ML.mesh_instance(mesh, ground_mat)
	await _breathe()
	mi.name = "Terrain"
	add_child(mi)
	var body := StaticBody3D.new()
	body.name = "TerrainBody"
	var shape := CollisionShape3D.new()
	shape.shape = mesh.create_trimesh_shape()
	await _breathe()
	body.add_child(shape)
	add_child(body)
	spawn_point = ground_v(SPAWN, 0.1)
	monument_point = ground_v(VILLAGE_C + Vector2(0, 6), 0.2)
	restore_point = ground_v(ARENA_C + Vector2(0, 14), 0.3)


func _build_water() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(HALF * 2.0, HALF * 2.0)
	plane.subdivide_width = 1
	plane.subdivide_depth = 1
	water_mat = ML.shader_mat("res://shaders/swamp_water.gdshader")
	await _breathe()
	# dark, tea-black water under a dusky sky
	water_mat.set_shader_parameter("deep_color", Color(0.03, 0.032, 0.036))
	water_mat.set_shader_parameter("sky_top", Color(0.22, 0.23, 0.27))
	water_mat.set_shader_parameter("sky_horizon", Color(0.55, 0.46, 0.38))
	water_mat.set_shader_parameter("weed_a", Color(0.16, 0.22, 0.1))
	water_mat.set_shader_parameter("weed_b", Color(0.28, 0.32, 0.14))
	water_mat.set_shader_parameter("scum_color", Color(0.4, 0.4, 0.34))
	var water := ML.mesh_instance(plane, water_mat, false)
	await _breathe()
	water.name = "Water"
	water.position = Vector3(0, WATER_Y, 0)
	add_child(water)


## Low hills of dead forest past the rim, so the swamp never ends at an edge.
func _build_far_lands() -> void:
	var mat := ML.std(Color(0.16, 0.17, 0.12), 1.0)
	await _breathe()
	var crown_mat := FL.leaf_material("cluster", 10.0, {"leaf_color": Color(0.22, 0.26, 0.15)})
	await _breathe()
	var crown := FL.cluster(8181, 40, FL.CELL_NEEDLE, 0.5, 0.7)
	await _breathe()
	var items := []
	for k in 70:
		await _breathe()
		var a := float(k) / 70.0 * TAU
		var r := rng.randf_range(205.0, 260.0)
		var p := Vector3(cos(a) * r, rng.randf_range(-2.0, 6.0), sin(a) * r)
		var hill := ML.mesh_instance(ML.lumpy_blob(rng.randf_range(28.0, 46.0), 900 + k, 0.25, 10, 16, 0.32), mat, false)
		hill.position = p
		add_child(hill)
		for t in 6:
			var q := p + Vector3(rng.randf_range(-24, 24), 9.0 + rng.randf_range(0, 5), rng.randf_range(-24, 24))
			var s := rng.randf_range(4.0, 7.0)
			items.append([Transform3D(Basis().scaled(Vector3(s, s * 1.3, s)), q), Color(0.3, 0.34, 0.2).lerp(Color(0.4, 0.38, 0.22), rng.randf())])
	var mm := FL.multimesh(crown, crown_mat, items, false)
	await _breathe()
	add_child(mm)


# ================================================================ boardwalks

## The deck height along a boardwalk: a hand above the water, or above the
## ground where it crosses a hummock.
func _deck_y(p: Vector2) -> float:
	return maxf(ground_y(p.x, p.y) + 0.45, WATER_Y + 0.62)


func _build_boardwalks() -> void:
	var lights := 0
	for w in WALKS:
		await _breathe()
		var pts: Array = []
		for i in w.size() - 1:
			await _breathe()
			var a: Vector2 = w[i]
			var b: Vector2 = w[i + 1]
			var n := maxi(int(a.distance_to(b) / 4.0), 1)
			for k in n:
				pts.append(a.lerp(b, float(k) / n))
		pts.append(w[w.size() - 1])
		# smooth the deck heights so it never steps
		var ys: Array[float] = []
		for p in pts:
			ys.append(_deck_y(p))
		for _pass in 3:
			await _breathe()
			for i in range(1, ys.size() - 1):
				ys[i] = maxf(ys[i], (ys[i - 1] + ys[i + 1]) * 0.5 - 0.05)
		var p3: Array = []
		for i in pts.size():
			var q: Vector2 = pts[i]
			p3.append(Vector3(q.x, ys[i], q.y))
		_walk_pts.append(p3)
		var lanterns := SP.boardwalk(self, p3, 2.2, rng, true)
		for lp in lanterns:
			if lights < 22 and rng.randf() < 0.55:
				lights += 1
				var l := OmniLight3D.new()
				l.light_color = Color(1.0, 0.7, 0.38)
				l.light_energy = 1.3
				l.omni_range = 8.0
				l.position = lp + Vector3(0, -0.05, 0)
				add_child(l)


# ================================================================ trees

func _build_trees() -> void:
	var tall_cypress := {}
	var v_cyp: Array = [FL.tree("baldcypress", 61, {}, {}, tall_cypress), FL.tree("baldcypress", 62, {}, {}, tall_cypress), FL.tree("baldcypress", 63, {}, {}, {"lengths": [15.0, 5.5, 1.8]})]
	await _breathe()
	var v_man: Array = [FL.tree("mangrove", 71), FL.tree("mangrove", 72)]
	await _breathe()
	var v_snag: Array = [FL.tree("snag", 81), FL.tree("snag", 82), FL.tree("snag", 83, {}, {}, {"lengths": [12.0, 3.0, 1.2]})]
	await _breathe()
	var v_wil: Array = [FL.tree("willow", 91, {}, {}, {"lengths": [4.4, 5.2, 2.4], "card": Vector2(1.35, 3.0)}), FL.tree("willow", 92, {}, {}, {"lengths": [4.0, 5.0, 2.4], "card": Vector2(1.35, 3.2)})]
	await _breathe()
	var colliders := StaticBody3D.new()
	colliders.name = "TreeColliders"
	add_child(colliders)
	var plantings: Array = []
	var moss_items: Array = []
	var knee_items: Array = []
	var root_items: Array = []
	var placed: Array[Vector2] = []
	var attempts := 0
	while placed.size() < 950 and attempts < 30000:
		await _breathe()
		attempts += 1
		var p := Vector2(rng.randf_range(-170, 170), rng.randf_range(-170, 170))
		var h := ground_y(p.x, p.y)
		if h < -1.5 or not _is_clear(p, 0.5):
			continue
		var edge := maxf(absf(p.x), absf(p.y))
		var min_d := 5.2 if edge < 150.0 else 7.0
		var too_close := false
		for q in placed:
			if q.distance_squared_to(p) < min_d * min_d:
				too_close = true
				break
		if too_close:
			continue
		placed.append(p)
		var roll := rng.randf()
		var variants: Array = v_cyp
		var kind := "cyp"
		var tint := Color(0.42, 0.5, 0.26).lerp(Color(0.55, 0.52, 0.3), rng.randf())
		if h < 0.2:
			if roll < 0.22:
				variants = v_man
				kind = "man"
				tint = Color(0.3, 0.44, 0.22).lerp(Color(0.38, 0.5, 0.24), rng.randf())
			elif roll < 0.3:
				variants = v_snag
				kind = "snag"
		else:
			if roll < 0.3:
				variants = v_snag
				kind = "snag"
			elif roll < 0.5:
				variants = v_wil
				kind = "wil"
				tint = Color(0.46, 0.52, 0.28).lerp(Color(0.52, 0.56, 0.3), rng.randf())
			elif roll < 0.62:
				variants = v_man
				kind = "man"
		if edge > 150.0:
			variants = v_snag if rng.randf() < 0.5 else v_cyp
			kind = "snag" if variants == v_snag else "cyp"
		# a little autumn rust in the cypress crowns
		if kind == "cyp" and rng.randf() < 0.18:
			tint = Color(0.66, 0.42, 0.22).lerp(Color(0.6, 0.5, 0.26), rng.randf())
		var variant: Dictionary = variants[rng.randi() % variants.size()]
		var s := rng.randf_range(0.85, 1.2)
		if rng.randf() < 0.15:
			s = rng.randf_range(1.2, 1.55)
		var base := ground_v(p, -0.2)
		if kind == "man":
			base.y = maxf(ground_y(p.x, p.y), WATER_Y - 0.6) + 1.3
		var yaw := rng.randf() * TAU
		var basis := Basis().rotated(Vector3.UP, yaw).scaled(Vector3(s, s, s))
		var xf := Transform3D(basis, base)
		plantings.append([variant, xf, tint])
		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = maxf(float(variant["trunk_r"]) * s * 1.2, 0.3)
		cyl.height = 6.0
		cs.shape = cyl
		cs.position = base + Vector3(0, 3.0, 0)
		colliders.add_child(cs)
		# Spanish moss from the limbs
		if kind != "man":
			var tips: Array = variant["tips"]
			var count := mini(tips.size(), 7 if kind == "cyp" else 5)
			for k in count:
				var tip: Vector3 = tips[(k * 3) % tips.size()]
				var along := tip * rng.randf_range(0.55, 0.95)
				along.y = tip.y * rng.randf_range(0.8, 1.0)
				var ms := rng.randf_range(0.7, 1.3)
				moss_items.append([xf * Transform3D(Basis().rotated(Vector3.UP, rng.randf() * TAU).scaled(Vector3(ms, ms * rng.randf_range(0.8, 1.4), ms)), along), Color(1, 1, 1)])
		# knees around cypress standing in the water
		if kind == "cyp" and h < 0.4:
			for k in rng.randi_range(3, 7):
				var a := rng.randf() * TAU
				var r := rng.randf_range(1.4, 3.8) * s
				var kp := p + Vector2(cos(a), sin(a)) * r
				var ks := rng.randf_range(0.7, 1.4)
				knee_items.append([Transform3D(Basis().rotated(Vector3.UP, rng.randf() * TAU).scaled(Vector3(ks, ks, ks)), ground_v(kp, 0.0)), Color(1, 1, 1)])
				# a knee is a solid stump you step round (or hop over)
				var kcs := CollisionShape3D.new()
				var kcyl := CylinderShape3D.new()
				kcyl.radius = 0.2 * ks
				kcyl.height = 1.4 * ks
				kcs.shape = kcyl
				kcs.position = ground_v(kp, 0.7 * ks - 0.4)
				colliders.add_child(kcs)
		if kind == "man":
			root_items.append([Transform3D(Basis().rotated(Vector3.UP, yaw).scaled(Vector3(s, s, s)), base - Vector3(0, 1.1, 0)), Color(1, 1, 1)])
			# the trunk stands on its roots: keep the collision down to the mud
			var under := CollisionShape3D.new()
			var ucyl := CylinderShape3D.new()
			ucyl.radius = 0.55 * s
			ucyl.height = 2.6
			under.shape = ucyl
			under.position = base + Vector3(0, -1.0, 0)
			colliders.add_child(under)
	_tree_spots = placed
	FL.plant_trees(self, plantings, 48.0, 100.0)
	await _breathe()
	var moss_mesh := SP.moss_strands(4401, 6, 2.6)
	await _breathe()
	FL.scatter(self, moss_mesh, SP.moss_material(), moss_items, false, 85.0, 40.0)
	await _breathe()
	var knee_meshes: Array = [SP.knee(1), SP.knee(2), SP.knee(3)]
	await _breathe()
	var bark := FL.bark_material("baldcypress", 2.0)
	await _breathe()
	for k in 3:
		await _breathe()
		var part_items := []
		for i in range(k, knee_items.size(), 3):
			part_items.append(knee_items[i])
		FL.scatter(self, knee_meshes[k], bark, part_items, true, 70.0)
	var mbark := FL.bark_material("mangrove", 3.0)
	await _breathe()
	var half := int(root_items.size() * 0.5)
	var root_meshes: Array[Mesh] = [SP.prop_roots(55), SP.prop_roots(56)]
	await _breathe()
	FL.scatter(self, root_meshes[0], mbark, root_items.slice(0, half), true, 90.0)
	await _breathe()
	FL.scatter(self, root_meshes[1], mbark, root_items.slice(half), true, 90.0)
	await _breathe()
	# the arching roots are solid too: you climb over them, not through them
	var root_faces: Array[PackedVector3Array] = [root_meshes[0].get_faces(), root_meshes[1].get_faces()]
	for i in root_items.size():
		await _breathe()
		var rxf: Transform3D = root_items[i][0]
		var src: PackedVector3Array = root_faces[0 if i < half else 1]
		var faces := PackedVector3Array()
		faces.resize(src.size())
		for f in src.size():
			faces[f] = rxf.basis * src[f]
		var sh := ConcavePolygonShape3D.new()
		sh.set_faces(faces)
		var rcs := CollisionShape3D.new()
		rcs.shape = sh
		rcs.position = rxf.origin
		colliders.add_child(rcs)


# ================================================================ ground cover

func _xf(p: Vector2, y: float, s: float) -> Transform3D:
	return Transform3D(Basis().rotated(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s)), Vector3(p.x, y, p.y))


func _build_ground_cover() -> void:
	var grass_mat := FL.material("grass", {"blade_height": 0.8, "dryness": 0.45})
	await _breathe()
	var plant_mat := FL.material("plant", {"wind_strength": 0.08, "bend_height": 0.5})
	await _breathe()
	var tall_mat := FL.material("plant", {"wind_strength": 0.12, "bend_height": 1.4})
	await _breathe()
	var pad_mat := FL.material("plant", {"wind_strength": 0.0, "bend_height": 1.0, "translucency": 0.2})
	await _breathe()
	var glow_mat := FL.material("glow", {"bend_height": 0.5, "glow_strength": 1.3})
	await _breathe()
	var tuft := FL.grass_tuft(41, 14, 0.4, 1.0, 0.38)
	await _breathe()
	var fern := FL.fern(42)
	await _breathe()
	var reeds := FL.reeds(43)
	await _breathe()
	var pads := FL.lily_pads(44)
	await _breathe()
	var caps := FL.glowcaps(45)
	await _breathe()
	var lanterns := FL.lantern_flower(46)
	await _breathe()
	var puffs := FL.spore_puff(47)
	await _breathe()
	var pitchers := SP.pitcher(48)
	await _breathe()
	var weed := SP.duckweed(49)
	await _breathe()
	var items := {}
	for k: String in ["grass", "fern", "reeds", "pads", "caps", "lanterns", "puffs", "pitchers", "weed"]:
		await _breathe()
		items[k] = []
	var chunks := 12
	var chunk_size := (HALF * 2.0 - 30.0) / chunks
	for cz in chunks:
		await _breathe()
		for cx in chunks:
			await _breathe()
			var x0 := -HALF + 15.0 + cx * chunk_size
			var z0 := -HALF + 15.0 + cz * chunk_size
			for i in 420:
				var p := Vector2(x0 + rng.randf() * chunk_size, z0 + rng.randf() * chunk_size)
				var h := ground_y(p.x, p.y)
				if h < 0.12 or walk_dist(p.x, p.y) < 1.4:
					continue
				var c := Color(0.48, 0.52, 0.28).lerp(Color(0.6, 0.56, 0.3), rng.randf())
				items["grass"].append([_xf(p, h - 0.03, rng.randf_range(0.8, 1.4)), c])
			for i in 45:
				var p := Vector2(x0 + rng.randf() * chunk_size, z0 + rng.randf() * chunk_size)
				var h := ground_y(p.x, p.y)
				if h < 0.2 or walk_dist(p.x, p.y) < 2.0:
					continue
				items["fern"].append([_xf(p, h - 0.05, rng.randf_range(0.9, 1.8)), Color(0.8, 0.85, 0.6)])
			# reeds and cattails crowd the shallows
			for i in 150:
				var p := Vector2(x0 + rng.randf() * chunk_size, z0 + rng.randf() * chunk_size)
				var h := ground_y(p.x, p.y)
				if h > 0.5 or h < -0.9 or walk_dist(p.x, p.y) < 1.8 or not _is_clear(p, -4.0):
					continue
				items["reeds"].append([_xf(p, h - 0.05, rng.randf_range(0.9, 1.6)), Color(1, 1, 1)])
			# lily pads and duckweed on open water
			for i in 70:
				var p := Vector2(x0 + rng.randf() * chunk_size, z0 + rng.randf() * chunk_size)
				var h := ground_y(p.x, p.y)
				if h > -0.4 or walk_dist(p.x, p.y) < 2.0:
					continue
				if p.distance_to(POOL_C) < 28.0 or p.distance_to(LAKE_C) < 26.0:
					continue
				var lily := Color(1.0, 0.82, 0.9) if rng.randf() < 0.4 else Color(0.95, 0.95, 0.85)
				items["pads"].append([_xf(p, WATER_Y + 0.015, rng.randf_range(0.9, 1.8)), lily])
			for i in 40:
				var p := Vector2(x0 + rng.randf() * chunk_size, z0 + rng.randf() * chunk_size)
				var h := ground_y(p.x, p.y)
				if h > -0.15 or walk_dist(p.x, p.y) < 1.5 or p.distance_to(POOL_C) < 28.0:
					continue
				items["weed"].append([_xf(p, WATER_Y + 0.01, rng.randf_range(0.8, 2.2)), Color(1, 1, 1)])
			# glowing things in the gloom
			for i in 26:
				var p := Vector2(x0 + rng.randf() * chunk_size, z0 + rng.randf() * chunk_size)
				var h := ground_y(p.x, p.y)
				if h < 0.15 or walk_dist(p.x, p.y) < 1.6:
					continue
				var roll := rng.randf()
				var s := rng.randf_range(0.8, 1.7)
				if roll < 0.45:
					items["caps"].append([_xf(p, h - 0.02, s), [Color(0.5, 1.0, 0.6), Color(0.4, 0.9, 1.0), Color(0.8, 0.95, 0.4)][rng.randi() % 3]])
				elif roll < 0.7:
					items["lanterns"].append([_xf(p, h - 0.02, s * 0.9), Color(1.0, 0.7, 0.35)])
				elif roll < 0.85:
					items["puffs"].append([_xf(p, h - 0.02, s), Color(0.7, 1.0, 0.7)])
				else:
					items["pitchers"].append([_xf(p, h - 0.02, s), Color(1, 1, 1)])
	var gm := FL.scatter(self, tuft, grass_mat, items["grass"], false, 75.0)
	await _breathe()
	for mmi in gm:
		await _breathe()
		mmi.set_meta("ranges", [40.0, 60.0, 75.0])
		grass_instances.append(mmi)
		grass_full_counts.append(mmi.multimesh.instance_count)
	FL.scatter(self, fern, plant_mat, items["fern"], true, 90.0)
	await _breathe()
	FL.scatter(self, reeds, tall_mat, items["reeds"], true, 90.0)
	await _breathe()
	FL.scatter(self, pads, pad_mat, items["pads"], false, 110.0)
	await _breathe()
	FL.scatter(self, weed, pad_mat, items["weed"], false, 90.0)
	await _breathe()
	FL.scatter(self, caps, glow_mat, items["caps"], false, 110.0)
	await _breathe()
	FL.scatter(self, lanterns, glow_mat, items["lanterns"], false, 110.0)
	await _breathe()
	FL.scatter(self, puffs, glow_mat, items["puffs"], false, 100.0)
	await _breathe()
	FL.scatter(self, pitchers, plant_mat, items["pitchers"], true, 70.0)
	await _breathe()


# ================================================================ landmarks

func _shrine(shrine_name: String, p: Vector2) -> Node3D:
	var w := Wayshrine.new()
	w.style = "swamp"
	w.shrine_name = shrine_name
	w.position = ground_v(p, 0.0)
	add_child(w)
	return w


func _yaw_to(from: Vector2, to: Vector2) -> float:
	var d := to - from
	return atan2(d.x, d.y)


func _build_landmarks() -> void:
	# --- Ferryman's Landing: a jetty out into the water, a moored boat, a hut
	var dock: Array = []
	for k in 5:
		await _breathe()
		dock.append(Vector3(0, WATER_Y + 0.62, 151.0 + k * 3.0))
	SP.boardwalk(self, dock, 3.2, rng, false)
	await _breathe()
	SP.rowboat(self, Vector3(2.6, WATER_Y + 0.1, 160.0), 0.15, 0.04)
	await _breathe()
	SP.stilt_hut(self, ground_v(LAND_C + Vector2(-10, -1), -0.4), _yaw_to(LAND_C + Vector2(-10, -1), LAND_C), rng)
	await _breathe()
	for k in 4:
		await _breathe()
		var a := float(k) / 4.0 * TAU + 0.6
		SP.lantern_post(self, ground_v(LAND_C + Vector2(cos(a), sin(a)) * 9.0, 0.0), Color(1.0, 0.7, 0.38), k % 2 == 0, rng)
	_shrine("Ferryman's Landing", LAND_C + Vector2(6, 4))
	await _breathe()
	SP.signpost(self, ground_v(LAND_C + Vector2(3, -6), 0.0), 0.2, "Ferryman's Landing\nNorth: Mirewatch, the stilt village.\nEast: the Sunken Chapel.\n\"Mind the deep water. The bog keeps what it takes.\"")
	await _breathe()
	SP.totem(self, ground_v(LAND_C + Vector2(-6, -9), 0.0), PI, rng)
	await _breathe()

	# --- the Sunken Chapel (the violin rests on its lectern)
	var chapel_yaw := _yaw_to(CHAPEL_C, Vector2(38, 118))
	await _breathe()
	_p["lectern"] = SP.chapel(self, ground_v(CHAPEL_C, 0.0), chapel_yaw, rng)
	await _breathe()
	_p["chapel_door"] = ground_v(CHAPEL_C + Vector2(sin(chapel_yaw), cos(chapel_yaw)) * 9.0, 0.1)
	SP.signpost(self, ground_v(Vector2(36, 120), 0.4), chapel_yaw, "The Chapel of the Drowned Choir\n\"Here the marsh-folk sang until the water rose.\nThe last of them left her violin on the lectern.\"")
	await _breathe()

	# --- Mirewatch: a round deck on stilts where the ways meet
	var deck_y := WATER_Y + 0.9
	var deck := ML.mesh_instance(ML.cylinder(6.5, 6.5, 0.24, 24), SP.wood(Vector3.RIGHT, Vector3.FORWARD, 0.3, 0))
	await _breathe()
	deck.position = Vector3(VILLAGE_C.x, deck_y - 0.12, VILLAGE_C.y)
	add_child(deck)
	SP.cyl_body(self, 6.5, 0.4, Vector3(VILLAGE_C.x, deck_y - 0.2, VILLAGE_C.y))
	await _breathe()
	for k in 12:
		await _breathe()
		var a := float(k) / 12.0 * TAU
		var post := ML.mesh_instance(ML.cylinder(0.14, 0.16, 3.6, 7), SP.wood(Vector3.UP, Vector3.RIGHT, 0.0, 1))
		post.position = Vector3(VILLAGE_C.x + cos(a) * 6.2, deck_y - 1.8, VILLAGE_C.y + sin(a) * 6.2)
		add_child(post)
		SP.cyl_body(self, 0.16, 3.6, post.position)
	var fire := Node3D.new()
	fire.position = Vector3(VILLAGE_C.x, deck_y, VILLAGE_C.y)
	add_child(fire)
	SP.part(fire, ML.cylinder(0.9, 1.0, 0.25, 12), SP.stone(0.3), Transform3D(Basis(), Vector3(0, 0.12, 0)))
	await _breathe()
	SP.lantern(fire, Vector3(0, 1.6, 0), Color(1.0, 0.62, 0.3), true, true)
	await _breathe()
	var tripod := SP.wood(Vector3.UP, Vector3.RIGHT, 0.0, 1)
	await _breathe()
	for k in 3:
		await _breathe()
		var a := float(k) / 3.0 * TAU
		SP.part(fire, ML.box(Vector3(0.08, 2.4, 0.08)), tripod, Transform3D(Basis(Vector3(cos(a + PI * 0.5), 0, sin(a + PI * 0.5)), 0.32), Vector3(cos(a) * 0.4, 1.1, sin(a) * 0.4)))
	_shrine("Mirewatch", VILLAGE_C + Vector2(3.5, -3.5))
	await _breathe()
	_p["village_deck"] = Vector3(VILLAGE_C.x, deck_y, VILLAGE_C.y)
	SP.signpost(self, Vector3(VILLAGE_C.x - 3.0, deck_y, VILLAGE_C.y + 3.5), 0.0, "Mirewatch\nWest: the Blackwater Drift.   East: the Gasworks.\nNorth-west: the Hollowcap Grove and the Whispering Fen.\nNorth-east: the Bones and Mossback Lake.\nFar north: the Drowned Gate.")
	await _breathe()
	for k in 3:
		await _breathe()
		SP.rowboat(self, Vector3(VILLAGE_C.x + rng.randf_range(-12, 12), WATER_Y + 0.05, VILLAGE_C.y + rng.randf_range(-12, 12)) + Vector3(0, 0, 0), rng.randf() * TAU, rng.randf_range(0.0, 0.15))

	# --- the giant's bones
	_p["rib_top"] = SP.ribcage(self, ground_v(RIBS_C, -0.8), 0.6, rng)
	await _breathe()
	SP.signpost(self, ground_v(RIBS_C + Vector2(-6, 14), 0.0), 2.6, "The Bones\n\"Whatever this was, the bog finished it long ago.\nSomething still blooms on its back.\"")
	await _breathe()

	# --- shrines along the way
	_shrine("The Drift", Vector2(-56, 37))
	await _breathe()
	_shrine("The Gasworks", Vector2(74, 40))
	await _breathe()
	_shrine("Grove's Edge", Vector2(-30, -6))
	await _breathe()
	_shrine("The Fen's Edge", Vector2(-70, -46))
	await _breathe()
	_shrine("Mossback Shore", Vector2(98, -47))
	await _breathe()
	_shrine("The Drowned Gate", GATE_C + Vector2(5, 9))
	await _breathe()

	# --- lantern posts, totems, wrecks along the walks
	for w in WALKS:
		await _breathe()
		for i in range(1, w.size() - 1):
			if rng.randf() < 0.45:
				var p: Vector2 = w[i]
				var side := Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)).normalized() * 3.2
				var q := p + side
				if ground_y(q.x, q.y) > -0.8:
					if rng.randf() < 0.65:
						SP.lantern_post(self, Vector3(q.x, surface_y(q.x, q.y), q.y), Color(1.0, 0.7, 0.38), false, rng)
					else:
						SP.totem(self, Vector3(q.x, surface_y(q.x, q.y) - 0.2, q.y), rng.randf() * TAU, rng)
	for k in 10:
		await _breathe()
		var p := Vector2(rng.randf_range(-140, 140), rng.randf_range(-140, 140))
		if not _is_clear(p, 2.0) or ground_y(p.x, p.y) > -0.2:
			continue
		SP.rowboat(self, Vector3(p.x, WATER_Y - 0.25, p.y), rng.randf() * TAU, rng.randf_range(0.2, 0.5))
	# drifting low mist over the water
	for k in 26:
		await _breathe()
		var p := Vector2(rng.randf_range(-150, 150), rng.randf_range(-150, 150))
		var fv := FogVolume.new()
		fv.size = Vector3(rng.randf_range(18, 34), 3.2, rng.randf_range(18, 34))
		fv.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
		var fm := FogMaterial.new()
		fm.density = 0.06
		fm.albedo = Color(0.6, 0.62, 0.68)
		fm.height_falloff = 0.6
		fm.edge_fade = 0.6
		fv.material = fm
		fv.position = Vector3(p.x, WATER_Y + 0.8, p.y)
		add_child(fv)
		_mists.append(fv)


# ================================================================ ambience

const MAP_SIZE := 400

var _needles: GPUParticles3D
var _bubble_t := 1.0
var _drift_logs: Array = []
var _drift_pads: Array = []
var _vents: Array = []             # [Vector3 pos, float timer, float period]
var _boss_mud: MeshInstance3D
var _boss_glow: OmniLight3D
var _arena_wall: Array[CollisionShape3D] = []
var _notes := {}                   # note index -> LostNote
var _note_pos := {}                # note index -> Vector3
var _gate_open := false
var _all_found_said := false
var _grove: Node3D
const AMB_DB := -19.0
var _amb_player: AudioStreamPlayer
var _amb_duck := 0.0


func _particle_quad(col: Color, size: Vector2, energy: float) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = size
	q.material = FX.glow_quad_material(col, energy)
	return q


## Makes a mote column's quads smaller and dimmer (`dim` scales their
## additive brightness).
func _soften_motes(p: GPUParticles3D, size: float, dim: float) -> void:
	var q := p.draw_pass_1 as QuadMesh
	if q == null:
		return
	q.size = Vector2(size, size)
	var m := q.material as StandardMaterial3D
	if m != null:
		var c := m.albedo_color
		m.albedo_color = Color(c.r * dim, c.g * dim, c.b * dim, c.a)


func _build_particles() -> void:
	# fireflies blinking around the traveler
	_fireflies = GPUParticles3D.new()
	_fireflies.amount = 55
	_fireflies.lifetime = 7.0
	_fireflies.preprocess = 7.0
	_fireflies.local_coords = false
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(26, 2.4, 26)
	pm.spread = 180.0
	pm.initial_velocity_min = 0.1
	pm.initial_velocity_max = 0.4
	pm.gravity = Vector3.ZERO
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 1.2
	pm.turbulence_influence_min = 0.04
	pm.turbulence_influence_max = 0.12
	pm.color_ramp = FX._ramp([[0.0, Color(1, 1, 1, 0)], [0.12, Color(1, 1, 1, 1)], [0.26, Color(1, 1, 1, 0.1)], [0.42, Color(1, 1, 1, 1)], [0.58, Color(1, 1, 1, 0.08)], [0.75, Color(1, 1, 1, 0.9)], [1.0, Color(1, 1, 1, 0)]])
	_fireflies.process_material = pm
	_fireflies.draw_pass_1 = _particle_quad(Color(1.0, 0.82, 0.5), Vector2(0.07, 0.07), 1.1)
	await _breathe()
	_fireflies.visibility_aabb = AABB(Vector3(-40, -10, -40), Vector3(80, 20, 80))
	add_child(_fireflies)
	# cypress needles and leaves twirling down
	_needles = GPUParticles3D.new()
	_needles.amount = 70
	_needles.lifetime = 9.0
	_needles.preprocess = 9.0
	_needles.local_coords = false
	var nm := ParticleProcessMaterial.new()
	nm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	nm.emission_box_extents = Vector3(24, 0.5, 24)
	nm.gravity = Vector3(0.25, -0.9, 0.1)
	nm.damping_min = 0.5
	nm.damping_max = 1.0
	nm.turbulence_enabled = true
	nm.turbulence_noise_strength = 2.0
	nm.turbulence_influence_min = 0.1
	nm.turbulence_influence_max = 0.25
	nm.angle_max = 360.0
	nm.angular_velocity_min = -180.0
	nm.angular_velocity_max = 180.0
	nm.color_ramp = FX._ramp([[0.0, Color(1, 1, 1, 0)], [0.1, Color(1, 1, 1, 1)], [0.9, Color(1, 1, 1, 1)], [1.0, Color(1, 1, 1, 0)]])
	_needles.process_material = nm
	var nq := QuadMesh.new()
	nq.size = Vector2(0.16, 0.07)
	var nmat := StandardMaterial3D.new()
	nmat.albedo_color = Color(0.62, 0.42, 0.2)
	nmat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	nmat.vertex_color_use_as_albedo = true
	nmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	nmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	nq.material = nmat
	_needles.draw_pass_1 = nq
	_needles.visibility_aabb = AABB(Vector3(-40, -20, -40), Vector3(80, 30, 80))
	add_child(_needles)
	# gnat swarms hanging over the water
	for k in 18:
		await _breathe()
		var p := Vector2(rng.randf_range(-140, 140), rng.randf_range(-140, 140))
		if ground_y(p.x, p.y) > 0.3:
			continue
		var g := GPUParticles3D.new()
		g.amount = 36
		g.lifetime = 1.6
		var gm := ParticleProcessMaterial.new()
		gm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		gm.emission_sphere_radius = 0.8
		gm.spread = 180.0
		gm.initial_velocity_min = 0.4
		gm.initial_velocity_max = 1.2
		gm.gravity = Vector3.ZERO
		gm.turbulence_enabled = true
		gm.turbulence_noise_strength = 6.0
		gm.turbulence_influence_min = 0.4
		gm.turbulence_influence_max = 0.8
		g.process_material = gm
		var gq := QuadMesh.new()
		gq.size = Vector2(0.035, 0.035)
		var gmat := StandardMaterial3D.new()
		gmat.albedo_color = Color(0.08, 0.08, 0.06)
		gmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		gmat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		gq.material = gmat
		g.draw_pass_1 = gq
		g.visibility_range_end = 30.0
		g.position = Vector3(p.x, WATER_Y + 1.4, p.y)
		add_child(g)
	# spores rising over the grove and the fen, gas haze at the gasworks
	# (soft and small: bright, big motes read as blurry balls of light)
	var ts := FX.rising_column(Color(0.55, 0.95, 0.9), 22.0, 22.0, 45)
	await _breathe()
	ts.position = Vector3(GROVE_C.x, 0.5, GROVE_C.y)
	_soften_motes(ts, 0.1, 0.3)
	await _breathe()
	add_child(ts)
	var fs := FX.rising_column(Color(0.72, 0.9, 0.6), 30.0, 6.0, 40)
	await _breathe()
	fs.position = Vector3(FEN_C.x, 0.2, FEN_C.y)
	_soften_motes(fs, 0.1, 0.3)
	await _breathe()
	add_child(fs)
	var gs := FX.rising_column(Color(0.8, 0.95, 0.45), 24.0, 10.0, 35)
	await _breathe()
	gs.position = Vector3(GAS_C.x, 0.8, GAS_C.y)
	_soften_motes(gs, 0.1, 0.3)
	await _breathe()
	add_child(gs)
	var haze := FogVolume.new()
	haze.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
	haze.size = Vector3(70, 10, 70)
	var hm := FogMaterial.new()
	hm.density = 0.045
	hm.albedo = Color(0.82, 0.86, 0.45)
	hm.edge_fade = 0.5
	haze.material = hm
	haze.position = Vector3(GAS_C.x, 2.5, GAS_C.y)
	add_child(haze)
	_mists.append(haze)
	# will-o'-wisps drifting far out over the water
	for k in 9:
		await _breathe()
		var p2 := Vector2(rng.randf_range(-130, 130), rng.randf_range(-130, 130))
		if ground_y(p2.x, p2.y) > 0.0 or not _is_clear(p2, 0.0):
			continue
		var w := Node3D.new()
		w.position = Vector3(p2.x, 1.4, p2.y)
		w.set_meta("home", w.position)
		w.set_meta("seed", rng.randf() * 100.0)
		var col := Color(0.55, 0.9, 1.0) if k % 2 == 0 else Color(0.6, 1.0, 0.7)
		w.add_child(ML.mesh_instance(ML.sphere(0.09, 10, 6), ML.emissive(col, 1.6, true), false))
		var hq := MeshInstance3D.new()
		hq.mesh = _particle_quad(col, Vector2(0.6, 0.6), 0.45)
		hq.material_override = (hq.mesh as QuadMesh).material
		w.add_child(hq)
		var l := OmniLight3D.new()
		l.light_color = col
		l.light_energy = 0.8
		l.omni_range = 6.0
		w.add_child(l)
		var tr := FX.sparkles(col, 0.15, 6)
		tr.local_coords = false
		w.add_child(tr)
		add_child(w)
		_wisps_ambient.append(w)


# ================================================================ gameplay helpers

func _note(i: int, pos: Vector3, hidden: bool = false) -> Node3D:
	var n := LostNote.new()
	n.note = i
	n.start_hidden = hidden
	n.position = pos
	add_child(n)
	_notes[i] = n
	_note_pos[i] = pos
	return n


func _no_wind(c: Vector2, r: float) -> void:
	var z := Node3D.new()
	z.add_to_group("no_wind_zone")
	z.set_meta("radius", r)
	z.position = Vector3(c.x, 0, c.y)
	add_child(z)


## A rock island standing out of deep water, mossy on top. Returns its top centre.
func _rock_isle(c: Vector2, r: float, top: float, seed_value: int, reeds: bool = true) -> Vector3:
	var base := -5.0
	var h := top - base
	var body := StaticBody3D.new()
	body.position = Vector3(c.x, base, c.y)
	add_child(body)
	body.add_child(ML.mesh_instance(ML.trunk(h, r * 1.12, r * 0.92, Vector2.ZERO, seed_value, 14, 6), ML.rock_mat(0.75, Color(0.4, 0.41, 0.37))))
	var cap := ML.mesh_instance(ML.lumpy_blob(r * 0.98, seed_value + 1, 0.1, 8, 16, 0.16), CK.mat("velvet", Color(0.24, 0.34, 0.13)))
	cap.position.y = h - r * 0.1
	body.add_child(cap)
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = r
	cyl.height = h
	cs.shape = cyl
	cs.position.y = h * 0.5
	body.add_child(cs)
	if reeds:
		var rm := FL.material("plant", {"wind_strength": 0.12, "bend_height": 1.2})
		for k in 4:
			var a := rng.randf() * TAU
			var rd := ML.mesh_instance(FL.reeds(seed_value + k), rm)
			rd.position = Vector3(cos(a) * r * 0.85, h - 0.05, sin(a) * r * 0.85)
			rd.scale = Vector3.ONE * rng.randf_range(0.6, 1.0)
			body.add_child(rd)
	return Vector3(c.x, top, c.y)


func _enemy(script: GDScript, pos: Vector3) -> Node3D:
	var e: Node3D = script.new()
	e.set("home", pos)
	e.position = pos
	add_child(e)
	return e


func _bloatfly(home: Vector3, alt: float, radius: float) -> Node3D:
	var b := _enemy(Bloatfly, home)
	await _breathe()
	b.set("_alt", alt)
	b.set("_radius", radius)
	b.position = home + Vector3(radius, alt, 0)
	return b


func _lurker(c: Vector2, roam: float) -> Node3D:
	var l := _enemy(BogLurker, Vector3(c.x, WATER_Y - 0.6, c.y))
	await _breathe()
	l.set("roam", roam)
	return l


func _toad(c: Vector2) -> Node3D:
	return _enemy(MireToad, ground_v(c, 0.0))


# ================================================================ gameplay

func _build_gameplay() -> void:
	# --- the violin, on its lectern in the Sunken Chapel
	var lec := Lectern.new()
	lec.position = _p["lectern"]
	lec.rotation.y = _yaw_to(Vector2(_p["lectern"].x, _p["lectern"].z), CHAPEL_C) + PI
	await _breathe()
	add_child(lec)
	lec.taken.connect(func() -> void:
		GameState.show_message("The Violin! Hold a note to bow a beam: it stills drifting things\nand slows time. R raises a fog shield.\nThe bow tires, so let it rest.", 8.0)
		GameState.objectives_changed.emit()
	)
	SP.signpost(self, ground_v(LAND_C + Vector2(5, -6), 0.0), 0.4, "Mirewatch  north\nSunken Chapel  east\nThe Drift  west")
	await _breathe()
	await _build_drift()
	await _breathe()
	await _build_gasworks()
	await _breathe()
	await _build_fen()
	await _breathe()
	# light returning, a part at a time, and in the end the Mooncap Sanctuary
	_bloom = SwampBloom.new()
	add_child(_bloom)
	_bloom.call("setup", self)
	await _build_lake()
	await _breathe()
	await _build_grove()
	await _breathe()
	await _build_bones()
	await _breathe()
	await _build_wanderers()
	await _breathe()
	await _build_gate_and_arena()
	await _breathe()
	await _build_frogs()
	await _breathe()


# --- E: the Drift ----------------------------------------------------------

func _build_drift() -> void:
	var isle := _rock_isle(ISLE_C, 2.4, 1.3, 4101, false)
	await _breathe()
	_p["islet"] = isle
	# a ring of thorns around the islet, open only on the far (west) side
	var thorn := CK.mat("bark", Color(0.2, 0.18, 0.12))
	await _breathe()
	var tb := FL.Buf.new()
	var body := StaticBody3D.new()
	body.position = isle
	add_child(body)
	for k in 14:
		await _breathe()
		var a := float(k) / 14.0 * TAU
		if absf(wrapf(a - PI, -PI, PI)) < 0.55:
			continue
		var p := Vector3(cos(a), 0, sin(a)) * 2.25
		var cs := CollisionShape3D.new()
		var bx := BoxShape3D.new()
		bx.size = Vector3(1.2, 4.2, 0.6)
		cs.shape = bx
		cs.position = p + Vector3(0, 2.0, 0)
		cs.rotation.y = -a + PI * 0.5
		body.add_child(cs)
		for j in 3:
			await _breathe()
			var base := p + Vector3(rng.randf_range(-0.3, 0.3), 0.0, rng.randf_range(-0.3, 0.3))
			var pts := CK.curve(base, Vector3(rng.randf_range(-0.3, 0.3), 1, rng.randf_range(-0.3, 0.3)).normalized(), rng.randf_range(2.8, 3.8), Vector3(rng.randf_range(-0.6, 0.6), 0, rng.randf_range(-0.6, 0.6)), 6)
			CK.tube_into(tb, pts, CK.taper(pts.size(), 0.12, 0.03), 5)
			for q in range(1, pts.size() - 1):
				CK.thorn_into(tb, pts[q], Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.3, 0.6), rng.randf_range(-1, 1)).normalized(), 0.35, 0.05, Vector3.ZERO, 3)
	body.add_child(ML.mesh_instance(tb.to_mesh(), thorn))
	await _breathe()
	var e := _note(2, isle + Vector3(0, 1.4, 0))
	await _breathe()
	e.connect("collected", _on_drift_done)
	# three lanes of drifting logs, alternating with the current
	var lanes := [[-65.5, 2.2, 1.0], [-71.0, 2.7, -1.0], [-76.5, 2.4, 1.0]]
	for li in lanes.size():
		await _breathe()
		var lane: Array = lanes[li]
		for k in 3:
			var lg := DriftLog.new()
			lg.lane_x = lane[0]
			if float(lane[2]) > 0.0:
				lg.z_from = 18.0
				lg.z_to = 50.0
			else:
				lg.z_from = 50.0
				lg.z_to = 18.0
			lg.speed = lane[1]
			lg.offset = k * 10.7 + li * 3.9
			lg.length = 4.4 + (k % 2) * 0.8
			add_child(lg)
			_drift_logs.append(lg)
	for k in 5:
		await _breathe()
		var pad := LilyPad.new()
		pad.centre = Vector3(isle.x, 0, isle.z)
		pad.orbit_r = 6.0
		pad.angle = float(k) / 5.0 * TAU
		add_child(pad)
		_drift_pads.append(pad)
	_no_wind(POOL_C, 27.0)
	await _breathe()
	SP.signpost(self, ground_v(Vector2(-58, 37.5), 0.0), PI * 0.5, "THE DRIFT\nThe current never rests.\nStill the logs with your bow\nbefore you trust them.")
	await _breathe()


func _on_drift_done() -> void:
	for lg in _drift_logs:
		lg.call("make_permanent")
	for pd in _drift_pads:
		pd.call("make_permanent")
	GameState.show_message("The Drift stills: the logs and lily pads hold fast for your way back.", 4.0)


# --- F#: the Gasworks and the Rot Spire -------------------------------------

const SPIRE_SHELVES := [3.6, 7.6, 11.6, 15.6]
const SPIRE_TOP := 19.6


func _build_gasworks() -> void:
	var gy := ground_y(SPIRE_C.x, SPIRE_C.y)
	var base := Vector3(SPIRE_C.x, gy, SPIRE_C.y)
	# the spire: a colossal rotten stump crowned with a ruined watch-platform
	var bark := FL.bark_material("snag", 6.0, {"sway": 0.0, "moss": 0.5})
	await _breathe()
	var trunk := ML.mesh_instance(ML.trunk(SPIRE_TOP - gy + 0.2, 2.8, 2.1, Vector2(0.05, 0.03), 4711, 18, 10), bark)
	await _breathe()
	trunk.position = base
	add_child(trunk)
	var tbody := StaticBody3D.new()
	tbody.position = base
	add_child(tbody)
	var tcs := CollisionShape3D.new()
	var tcyl := CylinderShape3D.new()
	tcyl.radius = 2.55
	tcyl.height = SPIRE_TOP - gy
	tcs.shape = tcyl
	tcs.position.y = (SPIRE_TOP - gy) * 0.5
	tbody.add_child(tcs)
	for k in 9:
		await _breathe()
		var bf := ML.mesh_instance(SP.bracket(rng.randf_range(0.5, 0.9), Color(0.75, 0.6, 0.32)), CK.mat("cap", Color(0.75, 0.6, 0.32)))
		var a := rng.randf() * TAU
		bf.position = base + Vector3(cos(a) * 2.55, rng.randf_range(2.0, SPIRE_TOP - gy - 1.0), sin(a) * 2.55)
		bf.rotation.y = -a + PI * 0.5
		add_child(bf)
	var plank := SP.wood(Vector3.RIGHT, Vector3.FORWARD, 0.0, 1)
	await _breathe()
	for k in SPIRE_SHELVES.size():
		await _breathe()
		var a := float(k) * PI * 0.5
		var dir := Vector3(cos(a), 0, sin(a))
		var c := base + dir * 3.6
		c.y = SPIRE_SHELVES[k]
		var xf := Transform3D(Basis(Vector3.UP, -a + PI * 0.5), c - Vector3(0, 0.15, 0))
		SP.part(self, ML.box(Vector3(2.6, 0.3, 2.4)), plank, xf)
		SP.box_body(self, Vector3(2.6, 0.3, 2.4), xf)
		var body_n := get_child(get_child_count() - 1)
		if body_n is StaticBody3D:
			body_n.add_to_group("puzzle_ground")
		SP.part(self, ML.box(Vector3(0.18, 1.6, 0.18)), plank, Transform3D(Basis(Vector3.RIGHT, 0.7).rotated(Vector3.UP, -a + PI * 0.5), c + dir * 0.2 - Vector3(0, 0.9, 0)))
	var top := Vector3(base.x, SPIRE_TOP, base.z)
	SP.part(self, ML.cylinder(3.6, 3.4, 0.4, 20), plank, Transform3D(Basis(), top - Vector3(0, 0.2, 0)))
	await _breathe()
	SP.cyl_body(self, 3.6, 0.4, top - Vector3(0, 0.2, 0))
	await _breathe()
	for k in 10:
		await _breathe()
		var a2 := float(k) / 10.0 * TAU
		if k % 4 == 1:
			continue
		SP.part(self, ML.box(Vector3(0.14, 1.0, 0.14)), plank, Transform3D(Basis(Vector3.FORWARD, rng.randf_range(-0.2, 0.2)), top + Vector3(cos(a2) * 3.4, 0.5, sin(a2) * 3.4)))
	SP.lantern_post(self, top + Vector3(2.0, 0, -1.5), Color(0.85, 1.0, 0.45), true, rng)
	await _breathe()
	_note(7, top + Vector3(0, 1.3, 0))
	await _breathe()
	_p["spire_base"] = base + Vector3(-8.5, 0.2, 0.0)
	_p["spire_top"] = top
	# gas vents round the foot: bubbles to ride up between the platforms
	var crust := CK.mat("cap", Color(0.55, 0.52, 0.22))
	await _breathe()
	for k in 4:
		await _breathe()
		var a3 := float(k) * PI * 0.5 + PI * 0.25
		var vp := base + Vector3(cos(a3), 0, sin(a3)) * 6.8
		vp.y = ground_y(vp.x, vp.z)
		var cone := ML.mesh_instance(ML.cylinder(0.7, 1.6, 0.6, 14), crust)
		cone.position = vp + Vector3(0, 0.25, 0)
		add_child(cone)
		var mouth := ML.mesh_instance(ML.cylinder(0.6, 0.6, 0.04, 12), CK.glow(Color(0.75, 0.95, 0.25), 1.6), false)
		mouth.position = vp + Vector3(0, 0.56, 0)
		add_child(mouth)
		_vents.append([vp + Vector3(0, 0.8, 0), float(k) * 0.8, 3.2])
	_no_wind(SPIRE_C, 12.0)
	await _breathe()
	# the crust path through the toxic flats, geysers set right in it
	var path := [Vector2(76, 36), Vector2(84, 30), Vector2(90, 30), Vector2(96, 22), Vector2(100, 16), Vector2(106, 10)]
	var gk := 0
	for i in path.size() - 1:
		await _breathe()
		for t: float in [0.5, 1.0]:
			if i == path.size() - 2 and t > 0.9:
				continue
			var gp: Vector2 = (path[i] as Vector2).lerp(path[i + 1], t)
			var g := Geyser.new()
			g.position = ground_v(gp, -0.25)
			g.phase = float(gk) * 1.1
			g.quiet_time = 2.6 + float(gk % 3) * 0.5
			add_child(g)
			gk += 1
	var placed := 0
	var tries := 0
	while placed < 34 and tries < 600:
		await _breathe()
		tries += 1
		var q := GAS_C + Vector2(rng.randf_range(-30, 30), rng.randf_range(-30, 30))
		if q.distance_to(GAS_C) > 30.0 or q.distance_to(SPIRE_C) < 9.0 or q.distance_to(Vector2(74, 38)) < 10.0:
			continue
		if _dist_to_polyline(q, path) < 3.4:
			continue
		var pool := preload("res://scripts/gameplay/swamp/hazard_pool.gd").new()
		pool.kind = "toxic"
		pool.radius = rng.randf_range(2.4, 4.0)
		pool.life = 1.0e9
		pool.position = ground_v(q, 0.03)
		add_child(pool)
		placed += 1
	# rusted gas tanks and pipes
	var iron := SP.iron()
	await _breathe()
	for tp in [Vector2(84, 44), Vector2(106, 34), Vector2(80, 14)]:
		await _breathe()
		var tq: Vector2 = tp
		var tank := ML.mesh_instance(ML.cylinder(2.6, 2.6, 5.0, 18), iron)
		tank.position = ground_v(tq, 2.3)
		tank.rotation.z = rng.randf_range(-0.12, 0.12)
		add_child(tank)
		SP.cyl_body(self, 2.6, 5.0, ground_v(tq, 2.3))
		var dome := ML.mesh_instance(CK.ellipsoid(2.6, 0.9, 2.6, 8, 18), iron)
		dome.position = ground_v(tq, 4.8)
		add_child(dome)
		SP.rope_between(self, ground_v(tq, 3.5), base + Vector3(0, 5.0, 0), 1.5, 0.22)
	await _bloatfly(Vector3(SPIRE_C.x, gy, SPIRE_C.y), 10.0, 8.0)
	await _breathe()
	await _bloatfly(Vector3(GAS_C.x, 0.8, GAS_C.y), 4.5, 9.0)
	await _breathe()
	SP.signpost(self, ground_v(Vector2(77, 39), 0.0), -0.8, "GASWORKS  -  KEEP TO THE CRUST\nThe vents breathe in turn.\nA slow bow calms them.")
	await _breathe()


# --- G: the Whispering Fen ----------------------------------------------------

const FEN_STATIONS := [Vector2(-76, -56), Vector2(-90, -70), Vector2(-110, -66), Vector2(-118, -86)]
const FEN_GOAL := Vector2(-98, -82)
const FEN_LENGTHS := [3, 4, 4, 5]     # notes in the wisp's melody at each station


func _fen_path(a: Vector2, b: Vector2, ra: float, rb: float, kind_tail: int) -> Array:
	var dir := (b - a).normalized()
	var s := a + dir * (ra + 1.5)
	var e := b - dir * (rb + 1.5)
	var n := maxi(int(s.distance_to(e) / 2.8), 1)
	var out: Array = []
	var side := Vector2(-dir.y, dir.x)
	for k in n + 1:
		var t := float(k) / n
		var p := s.lerp(e, t) + side * sin(t * PI * 2.0 + a.x) * 0.8
		var st := FenStone.new()
		if kind_tail > 0 and k > n - kind_tail:
			st.kind = "sink"
		st.position = Vector3(p.x, 0.38, p.y)
		add_child(st)
		out.append(st)
	return out


func _build_fen() -> void:
	var tops: Array = []
	for i in FEN_STATIONS.size():
		await _breathe()
		var c: Vector2 = FEN_STATIONS[i]
		var top := _rock_isle(c, 2.6, 0.5, 5200 + i * 7)
		tops.append(top)
		var lp := SP.lantern_post(self, top + Vector3(1.6, 0, 0.6), Color(0.7, 0.92, 1.0), i % 2 == 0, rng)
		lp.rotation.y = rng.randf() * TAU
	# a short plank walk from the Fen's Edge out to the first station
	var deck_a := Vector2(-70.5, -48.5)
	var deck_b := Vector2(-74.4, -54.0)
	SP.boardwalk(self, [Vector3(deck_a.x, _deck_y(deck_a), deck_a.y), Vector3(deck_b.x, 0.62, deck_b.y)], 1.6, rng, false)
	await _breathe()
	var goal := _rock_isle(FEN_GOAL, 4.0, 0.7, 5300)
	await _breathe()
	# a ring of leaning standing stones around the goal
	for k in 7:
		await _breathe()
		var a := float(k) / 7.0 * TAU
		var sp := goal + Vector3(cos(a), 0, sin(a)) * 3.3
		var stone := ML.mesh_instance(ML.box(Vector3(0.7, 2.6, 0.45)), SP.stone(0.8, 0.0))
		stone.position = sp + Vector3(0, 1.1, 0)
		stone.rotation = Vector3(rng.randf_range(-0.15, 0.15), -a, rng.randf_range(-0.15, 0.15))
		add_child(stone)
		ML.make_solid_convex(stone)
	SP.part(self, ML.cylinder(0.6, 0.75, 0.8, 12), SP.stone(0.6, 1.0), Transform3D(Basis(), goal + Vector3(0, 0.4, 0)))
	await _breathe()
	SP.cyl_body(self, 0.75, 0.8, goal + Vector3(0, 0.4, 0))
	await _breathe()
	var g := _note(4, goal + Vector3(0, 1.9, 0), true)
	await _breathe()
	# hidden stones: the true way to each next station, and a false way off each
	var true_paths: Array = []
	var false_paths: Array = []
	var pts: Array = FEN_STATIONS.duplicate()
	pts.append(FEN_GOAL)
	for i in FEN_STATIONS.size():
		await _breathe()
		var a2: Vector2 = pts[i]
		var b2: Vector2 = pts[i + 1]
		true_paths.append(_fen_path(a2, b2, 2.6, 4.0 if i == FEN_STATIONS.size() - 1 else 2.6, 0))
		false_paths.append([])
	var wisp := Wisp.new()
	var hover: Array = []
	for t in tops:
		await _breathe()
		hover.append((t as Vector3) + Vector3(0, 1.8, 0))
	hover.append(goal + Vector3(0, 2.4, 0))
	wisp.stations = hover
	wisp.lengths = FEN_LENGTHS
	wisp.reward_note = 4
	wisp.true_paths = true_paths
	wisp.false_paths = false_paths
	add_child(wisp)
	_fen_wisp = wisp
	wisp.solved.connect(func() -> void:
		g.call("reveal")
		GameState.show_message("The story ends, and the wisp sinks into the stone ring...\nSomething glows there: a lost note!", 5.0)
	)
	var pockets: Array = []
	for t2 in tops:
		await _breathe()
		pockets.append([t2, 3.4])
	pockets.append([goal, 4.8])
	var fog := ToxicFog.new()
	fog.radius = 38.0
	fog.pockets = pockets
	fog.position = Vector3(FEN_C.x, 0.0, FEN_C.y)
	add_child(fog)
	_toxic_fogs.append(fog)
	SP.signpost(self, ground_v(Vector2(-68, -44), 0.0), -2.4, "LISTEN TO THE MELODY\nThe Whispering Fen.\nA wisp waits over each stone out in the fog.\nCome close and it sings you a melody.\nPlay the melody back, note for note,\nand hidden stones will rise to the next one.\nA wrong note? Just listen again.")
	await _breathe()
	# and again on the first stone, where the plank walk lands
	SP.signpost(self, (tops[0] as Vector3) + Vector3(-1.5, 0.0, 1.4), PI * 0.25, "Listen to the Melody\nThe wisp sings; you play it back.")
	await _breathe()
	_p["fen_edge"] = ground_v(Vector2(-71, -49), 0.3)
	_p["fen_goal"] = goal


# --- A: Mossback Lake ---------------------------------------------------------

func _build_lake() -> void:
	var rock := _rock_isle(Vector2(98, -86), 3.8, 1.2, 6100)
	await _breathe()
	var far := _rock_isle(Vector2(100, -114), 4.2, 0.9, 6200)
	await _breathe()
	_p["turtle_rock"] = rock
	_p["far_isle"] = far
	var old := FL.tree("snag", 6301, {"sway": 0.0}, {}, {"lengths": [6.0, 2.4, 1.0]})
	await _breathe()
	var tr := MeshInstance3D.new()
	tr.mesh = old["lo"]
	tr.position = rock + Vector3(-1.2, -0.1, 0.8)
	add_child(tr)
	SP.part(self, ML.box(Vector3(1.4, 0.9, 1.0)), SP.stone(0.7, 1.0), Transform3D(Basis(), far + Vector3(0, 0.45, 0)))
	await _breathe()
	_note(5, far + Vector3(0, 2.0, 0))
	await _breathe()
	var m1 := Mossback.new()
	m1.melody = [1, 2, 6]
	m1.loop_c = Vector3(88, 0, -70)
	m1.loop_r = 7.0
	m1.end_a = Vector3(96, 0, -60.5)
	m1.end_b = Vector3(98, 0, -79.4)
	add_child(m1)
	var m2 := Mossback.new()
	m2.melody = [7, 2, 1]
	m2.loop_c = Vector3(106, 0, -100)
	m2.loop_r = 6.0
	m2.end_a = Vector3(98, 0, -92.6)
	m2.end_b = Vector3(100, 0, -107.3)
	add_child(m2)
	_lake_beasts = [m1, m2]
	await _lurker(Vector2(84, -92), 10.0)
	await _breathe()
	await _lurker(Vector2(110, -80), 10.0)
	await _breathe()
	_no_wind(LAKE_C, 31.0)
	await _breathe()
	SP.signpost(self, ground_v(Vector2(99, -51), 0.0), 2.6, "MOSSBACK LAKE\nThe old turtles only answer\ntheir own songs, held long\nand unbroken.")
	await _breathe()


# --- C#: the Hollowcap Grove: mushroom drums ----------------------------------

func _build_grove() -> void:
	var c_sharp := _note(8, Vector3(GROVE_C.x, 2.0, GROVE_C.y), true)
	await _breathe()
	var grove := HollowcapGrove.new()
	grove.position = Vector3(GROVE_C.x, 0.0, GROVE_C.y)
	grove.ground = ground_y
	grove.water_y = WATER_Y
	grove.note_node = c_sharp
	add_child(grove)
	_grove = grove
	_p["grove_edge"] = ground_v(Vector2(-31.5, -12.0), 0.3)
	_p["grove_tablet"] = ground_v(GROVE_C + Vector2(0.0, 12.5), 0.3)
	_p["grove_platform"] = ground_v(GROVE_C + Vector2(0.0, 5.0), 0.7)
	_p["grove_stone"] = ground_v(GROVE_C + Vector2(0.8674, 0.4976) * 15.5, 0.3)


# --- the giant's bones: a Heartbloom behind five swinging chimes ---------------

func _build_bones() -> void:
	var root := Transform3D(Basis(Vector3.UP, 0.6), ground_v(RIBS_C, -0.8))
	var prev := Vector3.ZERO
	for i in 15:
		await _breathe()
		var t := float(i) / 14.0
		var p := root * Vector3(0, -1.0 + sin(t * PI) * 9.5, -16.0 + t * 32.0)
		if i > 0 and i <= 7:
			# a walkable ridge up the spine from the skull to its top
			var mid := (prev + p) * 0.5
			var seg := p - prev
			var cs := CollisionShape3D.new()
			var cap := CapsuleShape3D.new()
			cap.radius = 0.75
			cap.height = seg.length() + 1.4
			cs.shape = cap
			var y_axis := seg.normalized()
			var x_axis := y_axis.cross(Vector3.UP).normalized()
			var z_axis := x_axis.cross(y_axis).normalized()
			var b := StaticBody3D.new()
			b.transform = Transform3D(Basis(x_axis, y_axis, z_axis), mid)
			b.add_child(cs)
			add_child(b)
		prev = p
	var top_pt := root * Vector3(0, 8.5, 0)
	var dais := top_pt + Vector3(0, 0.4, 0)
	SP.cyl_body(self, 1.8, 0.4, dais - Vector3(0, 0.2, 0))
	await _breathe()
	SP.part(self, ML.lumpy_blob(1.8, 7301, 0.2, 8, 14, 0.35), SP.bone(), Transform3D(Basis(), dais - Vector3(0, 0.2, 0)))
	await _breathe()
	var hb := Heartbloom.new()
	hb.key = GameState.HEARTS[0]
	hb.place_name = "the Giant's Bones"
	hb.petal_color = Color(0.95, 0.9, 0.75)
	hb.position = dais
	add_child(hb)
	hb.claimed.connect(func(k: String) -> void: GameState.claim_heart(k))
	_rib_heart = hb
	_p["rib_dais"] = dais
	# five vertebrae hang from the spine on sinew, swinging at their own pace
	var chimes := BoneChimes.new()
	chimes.yaw = 0.6
	for z in [-11.5, -6.0, 0.0, 5.5, 10.5]:
		await _breathe()
		var t2 := (float(z) + 16.0) / 32.0
		var under := root * Vector3(0, -1.0 + sin(t2 * PI) * 9.5 - 0.7, float(z))
		chimes.pivots.append(under)
		chimes.ground.append(ground_y(under.x, under.z))
	add_child(chimes)
	chimes.solved.connect(_on_rib_chimes)
	_rib_chimes = chimes
	if GameState.progress.get(GameState.HEARTS[0], false) == true:
		hb.visible = false
		chimes.call("settle")
	SP.signpost(self, ground_v(RIBS_C + Vector2(-10, 12), 0.0), 2.2, "THE GIANT'S CHIMES\nIts heart still beats up there, but its bones won't hold still.\nStep in between the ribs. Bow a chime with the violin and it slows;\nlet go and it holds. Hold all five straight down over their rings at once.")
	await _breathe()


func _on_rib_chimes() -> void:
	if _rib_heart != null and _rib_heart.visible:
		_rib_heart.call("bloom")
		GameState.show_message("Five bones ring true. High on the giant's spine, something blooms.", 4.0)


# --- wandering creatures along the ways --------------------------------------

func _build_wanderers() -> void:
	await _lurker(Vector2(-14, 96), 9.0)
	await _breathe()
	_toad(Vector2(-22, 44))
	await _breathe()
	_toad(Vector2(36, 62))
	await _breathe()
	_toad(Vector2(22, 12))
	await _breathe()
	_toad(Vector2(14, -46))
	await _breathe()
	await _bloatfly(ground_v(Vector2(-8, 30), 0.0), 4.5, 6.0)
	await _breathe()
	await _bloatfly(ground_v(Vector2(42, 0), 0.0), 4.5, 7.0)
	await _breathe()
	for c in [Vector2(-8, -72), Vector2(8, -76)]:
		await _breathe()
		var m := _enemy(Mudling, ground_v(c, 0.2))
		m.set("aggro_range", 12.0)


# --- the Drowned Gate and the Heart of the Mire -----------------------------

func _build_gate_and_arena() -> void:
	var gz := ARENA_C.y + 33.0
	var gate := DrownedGate.new()
	gate.position = ground_v(Vector2(0, gz), -0.2)
	add_child(gate)
	_gate = gate
	gate.opened.connect(func() -> void:
		_gate_open = true
		GameState.objectives_changed.emit()
	)
	# a wall of giant roots and thorns around the bowl, broken only by the gate
	var ac := Vector3(ARENA_C.x, 0.0, ARENA_C.y)
	var wall := StaticBody3D.new()
	add_child(wall)
	var rb := FL.Buf.new()
	var wr := 33.0
	var segs := 44
	for k in segs:
		await _breathe()
		var a := float(k) / segs * TAU
		var dir := Vector3(sin(a), 0, cos(a))
		if absf(wrapf(a, -PI, PI)) < 0.25:
			continue
		var p := ac + dir * wr
		p.y = ground_y(p.x, p.z)
		var cs := CollisionShape3D.new()
		var bx := BoxShape3D.new()
		bx.size = Vector3(wr * TAU / segs + 0.6, 12.0, 2.0)
		cs.shape = bx
		cs.position = p + Vector3(0, 5.0, 0)
		cs.rotation.y = a
		wall.add_child(cs)
		for j in 2:
			await _breathe()
			var b0 := p + dir.cross(Vector3.UP) * rng.randf_range(-2.0, 2.0)
			var pts := CK.curve(b0, (Vector3(0, 1, 0) - dir * rng.randf_range(0.1, 0.5)).normalized(), rng.randf_range(7.0, 11.0), Vector3(rng.randf_range(-1, 1), -0.4, rng.randf_range(-1, 1)), 6)
			CK.tube_into(rb, pts, CK.taper(pts.size(), 0.9, 0.12), 7)
			for q in range(1, pts.size() - 1, 2):
				CK.thorn_into(rb, pts[q], Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.2, 0.5), rng.randf_range(-1, 1)).normalized(), 0.9, 0.12, Vector3.ZERO, 3)
	wall.add_child(ML.mesh_instance(rb.to_mesh(), FL.bark_material("mangrove", 6.0, {"sway": 0.0})))
	await _breathe()
	# four stone pillars to climb out of the shockwaves
	for k in 4:
		await _breathe()
		var a2 := PI * 0.25 + k * PI * 0.5
		var pp := Vector2(ARENA_C.x + cos(a2) * 13.0, ARENA_C.y + sin(a2) * 13.0)
		_rock_isle(pp, 2.6, 1.8, 7700 + k, false)
	# the dormant mud at the heart, bubbling, a dull glow beneath
	var mud := StandardMaterial3D.new()
	mud.albedo_color = Color(0.12, 0.09, 0.06)
	mud.roughness = 0.12
	_boss_mud = ML.mesh_instance(ML.cylinder(6.5, 6.5, 0.05, 32), mud, false)
	await _breathe()
	_boss_mud.position = ground_v(ARENA_C, 0.04)
	add_child(_boss_mud)
	_boss_glow = OmniLight3D.new()
	_boss_glow.light_color = Color(1.0, 0.5, 0.2)
	_boss_glow.light_energy = 1.2
	_boss_glow.omni_range = 9.0
	_boss_glow.position = ground_v(ARENA_C, 0.6)
	add_child(_boss_glow)
	var boss := Mirelord.new()
	boss.arena_c = ground_v(ARENA_C, 0.0)
	boss.arena_r = ARENA_R
	boss.position = ground_v(ARENA_C, 0.0)
	add_child(boss)
	boss.defeated_boss.connect(_on_boss_defeated)
	_boss = boss
	var hb := Heartbloom.new()
	hb.key = GameState.HEARTS[1]
	hb.place_name = "the Heart of the Mire"
	hb.petal_color = Color(1.0, 0.62, 0.3)
	hb.position = ground_v(ARENA_C, 0.1)
	hb.visible = false
	add_child(hb)
	hb.claimed.connect(func(k: String) -> void: GameState.claim_heart(k))
	_mire_heart = hb
	restore_point = ground_v(ARENA_C + Vector2(0, 14), 0.3)
	monument_point = restore_point
	_p["gate_front"] = ground_v(Vector2(0, gz + 9.0), 0.3)


func _on_boss_defeated() -> void:
	GameState.boss_defeated = true
	Audio.set_music_mode("swamp")
	if _gate != null:
		_gate.call("set_doors", false)
	_boss_mud.visible = false
	_boss_glow.light_energy = 0.0
	GameState.show_message("The Mirelord melts back into the mire. The swamp's heart is free!", 5.0)
	await get_tree().create_timer(2.5).timeout
	if _mire_heart != null and GameState.progress.get(GameState.HEARTS[1], false) != true:
		_mire_heart.visible = true
		_mire_heart.call("bloom")
	restore()


# --- the sour frogs -----------------------------------------------------------

func _build_frogs() -> void:
	var tries := 0
	var spots := [Vector2(-12, 118), Vector2(20, 96), Vector2(-40, 72), Vector2(34, 30), Vector2(-20, 10), Vector2(14, -40), Vector2(-50, 0), Vector2(30, -60)]
	for s in spots:
		await _breathe()
		var p: Vector2 = s
		tries = 0
		while ground_y(p.x, p.y) > -0.35 and tries < 30:
			p = (s as Vector2) + Vector2(rng.randf_range(-10, 10), rng.randf_range(-10, 10))
			tries += 1
		var f := SourFrog.new()
		f.seed_value = _frogs.size()
		f.clue_target = _note_pos.get(8, Vector3.ZERO)
		f.position = Vector3(p.x, WATER_Y, p.y)
		add_child(f)
		_frogs.append(f)


# ================================================================ the run of it

func _on_notes_changed() -> void:
	GameState.objectives_changed.emit()
	var all := true
	for i in GameState.scale():
		if not GameState.has_note(i):
			all = false
	if all and not _all_found_said:
		_all_found_said = true
		GameState.show_message("All seven notes of B minor sing again!\nThe Drowned Gate waits at the far north of the swamp.", 6.0)


func _process(delta: float) -> void:
	if listener_target == null or not is_instance_valid(listener_target):
		return
	var pp := listener_target.global_position
	# hush the swamp's atmosphere inside the fen, so the wisp and your notes carry
	var in_fen := Vector2(pp.x - FEN_C.x, pp.z - FEN_C.y).length() < 44.0 and not GameState.restored
	_amb_duck = move_toward(_amb_duck, -12.0 if in_fen else 0.0, delta * 8.0)
	if _amb_player != null:
		_amb_player.volume_db = AMB_DB + _amb_duck
	_fireflies.global_position = pp + Vector3(0, 1.6, 0)
	_needles.global_position = pp + Vector3(0, 10.0, 0)
	var t := Time.get_ticks_msec() * 0.001
	for w in _wisps_ambient:
		var h: Vector3 = w.get_meta("home")
		var sd: float = w.get_meta("seed")
		w.position = h + Vector3(sin(t * 0.13 + sd) * 9.0, sin(t * 0.7 + sd) * 0.5, cos(t * 0.11 + sd * 1.3) * 9.0)
	if not GameState.in_game:
		return
	# bubbles pop on the water here and there
	_bubble_t -= delta
	if _bubble_t <= 0.0:
		_bubble_t = rng.randf_range(0.4, 1.0)
		var q := pp + Vector3(rng.randf_range(-16, 16), 0, rng.randf_range(-16, 16))
		if ground_y(q.x, q.z) < -0.3:
			q.y = WATER_Y + 0.03
			FX.shock_ring(self, q, Color(0.6, 0.7, 0.55), rng.randf_range(0.6, 1.4), 0.9, Vector3.UP, 0.25)
			if rng.randf() < 0.4:
				Audio.play_at("bubble", q, -26.0 + _amb_duck, rng.randf_range(0.7, 1.3))
	# the frog chorus and the swamp's other voices
	_amb_t -= delta
	if _amb_t <= 0.0 and _amb_duck > -6.0:
		_amb_t = rng.randf_range(1.5, 4.0)
		var off := Vector3(rng.randf_range(-28, 28), 0.3, rng.randf_range(-28, 28))
		var snd := "croak_%d" % (rng.randi() % 3)
		var vol := -21.0
		if rng.randf() < 0.15:
			snd = "drip"
			vol = -30.0
		Audio.play_at(snd, pp + off, vol + _amb_duck, rng.randf_range(0.85, 1.2))
	# gas bubbles swell from the Rot Spire's vents
	if pp.distance_to(Vector3(SPIRE_C.x, 8.0, SPIRE_C.y)) < 70.0:
		for v in _vents:
			v[1] = float(v[1]) - delta
			if float(v[1]) <= 0.0:
				v[1] = float(v[2])
				var b := Bubble.new()
				b.max_y = SPIRE_TOP + 5.0
				b.position = v[0]
				add_child(b)
	# the Heart of the Mire
	if _boss != null and not GameState.boss_defeated:
		var ac := ground_v(ARENA_C, 0.0)
		var d := Vector2(pp.x - ac.x, pp.z - ac.z).length()
		if _gate_open and not bool(_boss.call("is_active")) and d < ARENA_R - 6.0:
			_boss_mud.visible = false
			_boss.call("awaken")
			listener_target.set("checkpoint", _p["gate_front"])
			_gate.call("set_doors", true)
			Audio.set_music_mode("swamp_boss")
		elif bool(_boss.call("is_active")) and d > ARENA_R + 12.0:
			_boss.call("reset")
			_boss_mud.visible = true
			_gate.call("set_doors", false)
			Audio.set_music_mode("swamp")
		if not bool(_boss.call("is_active")) and _boss_mud.visible:
			_boss_glow.light_energy = 1.0 + sin(t * 1.7) * 0.4
			if rng.randf() < delta * 1.5 and d < 60.0:
				var bp := ac + Vector3(rng.randf_range(-5, 5), 0.1, rng.randf_range(-5, 5))
				FX.shock_ring(self, bp, Color(0.4, 0.3, 0.2), 1.0, 0.8, Vector3.UP, 0.4)
				Audio.play_at("gloop", bp, -18.0, rng.randf_range(0.6, 0.9))


## Five notes fly out of the traveler and sink into the swamp, toward
## where each of them waits.
func arrival_event(player: Node3D) -> void:
	await get_tree().create_timer(1.2).timeout
	if not is_instance_valid(player):
		return
	var from := player.global_position + Vector3(0, 1.4, 0)
	Audio.play("roar_short", -8.0, 1.6)
	for i in [2, 7, 4, 5, 8]:
		if not _note_pos.has(i):
			continue
		var col: Color = GameState.NOTE_COLORS[i]
		var g := Node3D.new()
		add_child(g)
		g.global_position = from
		g.add_child(ML.mesh_instance(ML.note_glyph(0.5), ML.emissive(col, 4.0, true), false))
		var tr := FX.sparkles(col, 0.2, 18)
		tr.local_coords = false
		g.add_child(tr)
		var target: Vector3 = _note_pos[i]
		var dirv := target - from
		dirv.y = 0.0
		var end := from + dirv.normalized() * minf(dirv.length(), 40.0)
		end.y = surface_y(end.x, end.z) - 0.5
		var tw := g.create_tween()
		tw.tween_method(func(k: float) -> void:
			g.global_position = from.lerp(end, k) + Vector3(0, sin(k * PI) * 9.0, 0)
			g.rotation.y = k * 8.0
		, 0.0, 1.0, 2.6).set_trans(Tween.TRANS_SINE)
		tw.tween_callback(func() -> void:
			FX.burst(self, g.global_position + Vector3(0, 0.5, 0), col, 20, 3.0, 0.2)
			Audio.play_at("gloop", g.global_position, 0.0, 0.8)
			g.queue_free()
		)
	await get_tree().create_timer(3.2).timeout
	GameState.show_message("The swamp swallows your notes! E, F♯, G and A sink into the mire...\nand a note you have never heard, C♯, is drowned out here too.", 7.0)


# ================================================================ HUD and debug

func objective_text() -> String:
	if GameState.restored:
		return "The Mooncap Sanctuary blooms"
	if not GameState.has_violin:
		return "Find the humming in the Sunken Chapel (east)"
	var lost := [2, 7, 4, 5, 8]
	var got := 0
	var missing: Array[String] = []
	for i in lost:
		if GameState.has_note(i):
			got += 1
		else:
			missing.append(GameState.NOTE_NAMES[i])
	if got < lost.size():
		return "Lost notes  %d / 5     still lost: %s" % [got, " ".join(PackedStringArray(missing))]
	if not _gate_open:
		return "Play the scale of B minor at the Drowned Gate (north)"
	return "Face what waits in the Heart of the Mire"


func map_markers() -> Array:
	return [
		["Ferryman's Landing", LAND_C, Color(1.0, 0.8, 0.5)],
		["Sunken Chapel", CHAPEL_C, Color(1.0, 0.6, 0.8)],
		["Mirewatch", VILLAGE_C, Color(1.0, 0.75, 0.45)],
		["The Drift", POOL_C, GameState.NOTE_COLORS[2]],
		["Rot Spire", SPIRE_C, GameState.NOTE_COLORS[7]],
		["Whispering Fen", FEN_C, GameState.NOTE_COLORS[4]],
		["Mossback Lake", LAKE_C, GameState.NOTE_COLORS[5]],
		["Hollowcap Grove", GROVE_C, GameState.NOTE_COLORS[8]],
		["Giant's Bones", RIBS_C, Color(0.95, 0.9, 0.75)],
		["Drowned Gate", Vector2(0, ARENA_C.y + 33.0), Color(0.6, 0.9, 0.8)],
		["Heart of the Mire", ARENA_C, Color(1.0, 0.5, 0.25)],
	]


func debug_spots() -> Array:
	var T := Vector3(GROVE_C.x, 0, GROVE_C.y)
	return [
		["Landing", spawn_point, spawn_point + Vector3(0, 1, -10)],
		["Chapel (violin)", _p["chapel_door"], _p["lectern"] + Vector3(0, 1.5, 0)],
		["Mirewatch", _p["village_deck"] + Vector3(0, 0.3, 4), _p["village_deck"] + Vector3(0, 2, -10)],
		["Drift jetty", Vector3(-60.5, 1.0, 34.0), _p["islet"]],
		["Drift islet (E)", _p["islet"] + Vector3(-1.2, 0.2, 0), _p["islet"] + Vector3(5, 0, 0)],
		["Gasworks path", ground_v(Vector2(76, 37), 0.3), ground_v(Vector2(100, 16), 2.0)],
		["Rot Spire base", _p["spire_base"], _p["spire_top"]],
		["Rot Spire top (F#)", _p["spire_top"] + Vector3(-2, 0.3, 0), _p["spire_top"] + Vector3(0, 1.3, 0)],
		["Fen's Edge", _p["fen_edge"], ground_v(FEN_STATIONS[0], 1.5)],
		["Fen goal (G)", _p["fen_goal"] + Vector3(2, 0.2, 0), _p["fen_goal"] + Vector3(0, 1.8, 0)],
		["Mossback jetty", Vector3(96, 1.0, -55.0), _p["turtle_rock"]],
		["Turtle Rock", _p["turtle_rock"] + Vector3(0, 0.3, 0), _p["far_isle"]],
		["Far isle (A)", _p["far_isle"] + Vector3(0, 0.3, 2), _p["far_isle"] + Vector3(0, 2, 0)],
		["Grove's Edge", _p["grove_edge"], T + Vector3(0, 4, 0)],
		["Grove tablet", _p["grove_tablet"], T + Vector3(0, 1.5, 9.2)],
		["Grove drums", _p["grove_platform"], T + Vector3(0, 1.5, 0)],
		["Rhythm stone I", _p["grove_stone"], ground_v(GROVE_C + Vector2(0.8674, 0.4976) * 21.0, 1.5)],
		["Giant's Bones", _p["rib_dais"] + Vector3(1.0, 0.4, 0), _p["rib_dais"] + Vector3(0, 1, 0)],
		["Giant's Chimes", ground_v(RIBS_C + Vector2(0.825, -0.565) * 3.5 + Vector2(0.565, 0.825) * -6.0, 0.3), ground_v(RIBS_C + Vector2(0.565, 0.825) * 2.0, 3.5)],
		["Drowned Gate", _p["gate_front"], _p["gate_front"] + Vector3(0, 5, -10)],
		["Heart of the Mire", restore_point, ground_v(ARENA_C, 3.0)],
	]


func flyover_points() -> Array:
	var T := Vector3(GROVE_C.x, 0, GROVE_C.y)
	return [
		[Vector3(150, 46, 150), _p["lectern"] + Vector3(0, 6, 0)],
		[Vector3(130, 40, -40), Vector3(SPIRE_C.x, 14, SPIRE_C.y)],
		[Vector3(-20, 38, -100), T + Vector3(0, 16, 0)],
		[Vector3(-40, 20, 160), spawn_point + Vector3(0, 2, -10)],
	]


var _parade: Array[Node3D] = []

## Debug (Y): one of each swamp creature frozen in front of you.
func debug_parade(at: Vector3, yaw: float) -> void:
	if not _parade.is_empty():
		if bool(_parade[0].call("is_calm")):
			for c in _parade:
				c.queue_free()
			_parade.clear()
			return
		for c in _parade:
			c.call("calm_instantly")
		return
	var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
	var right := Vector3(cos(yaw), 0, -sin(yaw))
	var kinds := [BogLurker, MireToad, Bloatfly, Mudling]
	for k in kinds.size():
		var p := at + fwd * 7.0 + right * (k - 1.5) * 3.2
		p.y = surface_y(p.x, p.z) + (1.6 if k == 2 else 0.2)
		var c: Node3D = (kinds[k] as GDScript).new()
		c.set("home", p)
		c.position = p
		add_child(c)
		c.set_physics_process(false)
		c.rotation.y = yaw + PI
		_parade.append(c)


## Debug (K): calm every creature (and the mossbacks) at once.
func debug_calm_all() -> void:
	for e in get_tree().get_nodes_in_group("enemy"):
		if e.has_method("calm_instantly") and e != _boss:
			e.call("calm_instantly")
	for m in _lake_beasts:
		m.call("calm_instantly")


## Debug (U): checks the swamp's puzzles and prints what it finds.
func debug_selftest() -> void:
	print("SELFTEST swamp notes placed: ", _notes.keys(), "  violin: ", GameState.has_violin)
	print("SELFTEST drift logs ", _drift_logs.size(), " pads ", _drift_pads.size(), " vents ", _vents.size())
	print("SELFTEST fen stones ", get_tree().get_nodes_in_group("fen_stone").size(), " melodies ", FEN_LENGTHS)
	if _grove != null:
		print("SELFTEST ", _grove.call("debug_check"))
		_grove.call("debug_rhythm_test")
	var w = _fen_wisp
	for k in FEN_LENGTHS.size():
		w.global_position = w.stations[k]
		print("SELFTEST fen melody ", k, ": ", w.call("melody", k))
		w.call("debug_pass")
		w.global_position = w.stations[k + 1]
		w.set("_s", 0)
		w.set("idx", k + 1)
	print("SELFTEST fen wisp idx after melodies: ", w.get("idx"))
	for m in _lake_beasts:
		m.call("calm_instantly")
	print("SELFTEST mossbacks calm: ", _lake_beasts.map(func(m): return m.call("is_calm")))
	for i in GameState.scale():
		GameState.collect_note(i)
	for n in DrownedGate.ORDER:
		GameState.note_played.emit(n, _gate.global_position)
	print("SELFTEST gate open after scale (needs you within 18 m): ", _gate.call("is_open"))
	print("SELFTEST boss hp ", _boss.get("hp"), " active ", _boss.call("is_active"))


# ================================================================ minimap

func _build_map() -> void:
	var n := MAP_SIZE
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var light := Vector3(-0.5, 1.0, -0.6).normalized()
	for py in n:
		await _breathe()
		for px in n:
			var x := map_rect.position.x + (px + 0.5) / n * map_rect.size.x
			var z := map_rect.position.y + (py + 0.5) / n * map_rect.size.y
			var h := ground_y(x, z)
			var e := 1.4
			var nrm := Vector3(ground_y(x - e, z) - ground_y(x + e, z), 2.0 * e, ground_y(x, z - e) - ground_y(x, z + e)).normalized()
			var shade := clampf(nrm.dot(light), 0.0, 1.0)
			var col: Color
			if h < WATER_Y:
				var depth := clampf(-h / 4.0, 0.0, 1.0)
				col = Color(0.27, 0.34, 0.26).lerp(Color(0.07, 0.12, 0.11), depth)
				# lily mats and weed near the banks
				var weed := _nb.get_noise_2d(x * 1.5, z * 1.5)
				if depth < 0.3 and weed > 0.2:
					col = col.lerp(Color(0.34, 0.42, 0.2), 0.45)
				# a faint shoreline
				col = col.lerp(Color(0.5, 0.5, 0.36), smoothstep(-0.25, -0.02, h) * 0.5)
			else:
				col = _color_fn(x, z, h) * (0.6 + 0.55 * shade)
				col = col.lerp(Color(0.52, 0.5, 0.34), clampf(h / 4.0, 0.0, 1.0) * 0.3)
			if walk_dist(x, z) < 1.4:
				col = Color(0.78, 0.64, 0.44)
			col.a = 1.0
			img.set_pixel(px, py, col)
	# tree canopies as soft dark dots
	for t in _tree_spots:
		await _breathe()
		var cx := int((t.x - map_rect.position.x) / map_rect.size.x * n)
		var cy := int((t.y - map_rect.position.y) / map_rect.size.y * n)
		for oy in range(-2, 3):
			await _breathe()
			for ox in range(-2, 3):
				if ox * ox + oy * oy > 5:
					continue
				var qx := cx + ox
				var qy := cy + oy
				if qx < 0 or qy < 0 or qx >= n or qy >= n:
					continue
				img.set_pixel(qx, qy, img.get_pixel(qx, qy).darkened(0.22))
	map_texture = ImageTexture.create_from_image(img)
	await _breathe()


# ================================================================ restoration

func restore() -> void:
	GameState.mark_restored()
	GameState.unlock("swamp_restored")
	Audio.play("restore", 2.0)
	Audio.set_music_mode("swamp_restored")
	var tw := create_tween().set_parallel(true)
	tw.tween_property(env, "adjustment_saturation", 1.12, 8.0)
	tw.tween_property(env, "tonemap_exposure", 1.12, 8.0)
	tw.tween_property(env, "fog_density", 0.0025, 8.0)
	tw.tween_property(sun, "light_energy", 1.5, 8.0)
	tw.tween_property(sun, "light_color", Color(1.0, 0.86, 0.66), 8.0)
	tw.tween_method(func(v: float) -> void: water_mat.set_shader_parameter("clarity", v), 0.0, 1.0, 8.0)
	tw.tween_method(func(v: float) -> void: ground_mat.set_shader_parameter("restored", v), 0.0, 1.0, 8.0)
	for m in _mists:
		var fm := m.material as FogMaterial
		if fm != null:
			tw.tween_property(fm, "density", fm.density * 0.3, 8.0)
	for f in _toxic_fogs:
		f.call("clear", 6.0)
	for e in get_tree().get_nodes_in_group("enemy"):
		if e.has_method("calm_instantly") and e != _boss:
			e.call("calm_instantly")
	for m in _lake_beasts:
		m.call("calm_instantly")
	for lg in _drift_logs:
		lg.call("make_permanent")
	for pd in _drift_pads:
		pd.call("make_permanent")
	_vents.clear()
	for w in _wisps_ambient:
		for c in w.get_children():
			if c is OmniLight3D:
				(c as OmniLight3D).light_color = Color(1.0, 0.85, 0.5)
	var ring := ML.mesh_instance(ML.torus(0.9, 1.0), ML.emissive(Color(1.0, 0.8, 0.5), 6.0, true), false)
	ring.position = ground_v(ARENA_C, 1.0)
	add_child(ring)
	var rt := create_tween().set_parallel(true)
	rt.tween_property(ring, "scale", Vector3(300, 6, 300), 7.0).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	rt.tween_property(ring, "transparency", 1.0, 7.0)
	rt.chain().tween_callback(ring.queue_free)
	if _bloom != null:
		_bloom.call("sanctuary")
	GameState.objectives_changed.emit()


# ---------------------------------------------------------------- loading in slices

var _slice_us := 0

## Hands a frame back to the engine once a slice of generation work has run,
## so the loading screen keeps drawing while the world is built.
func _breathe() -> void:
	if Time.get_ticks_usec() - _slice_us > 12000:
		await get_tree().process_frame
		_slice_us = Time.get_ticks_usec()
