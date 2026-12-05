extends Node3D
## Region 1: The Verdant Forest.
## Builds the whole region procedurally: terrain, water, the Great Tree,
## waterfalls, ruins, foliage, lighting and every gameplay landmark.

signal progress(fraction: float, label: String)

const ML := preload("res://scripts/world/mesh_lib.gd")
const FL := preload("res://scripts/world/flora.gd")
const FI := preload("res://scripts/world/forest_inn.gd")
const LostNote := preload("res://scripts/gameplay/lost_note.gd")
const BloomFlower := preload("res://scripts/gameplay/bloom_flower.gd")
const NoteBell := preload("res://scripts/gameplay/note_bell.gd")
const EchoTree := preload("res://scripts/gameplay/echo_tree.gd")
const FireflyLantern := preload("res://scripts/gameplay/firefly_lantern.gd")
const ScaleMonument := preload("res://scripts/gameplay/scale_monument.gd")
const RuinedPortal := preload("res://scripts/gameplay/ruined_portal.gd")
const CrackedWall := preload("res://scripts/gameplay/cracked_wall.gd")
const Thornling := preload("res://scripts/gameplay/thornling.gd")
const Hollowcap := preload("res://scripts/gameplay/hollowcap.gd")
const BrambleBeetle := preload("res://scripts/gameplay/bramble_beetle.gd")
const GloomMoth := preload("res://scripts/gameplay/gloom_moth.gd")
const PondStone := preload("res://scripts/gameplay/pond_stone.gd")
const FX := preload("res://scripts/gameplay/fx.gd")
const CK := preload("res://scripts/gameplay/creature_kit.gd")

# ---------------------------------------------------------------- layout
const HALF := 337.5          # widened again (1.5x per side, ~2.25x the land): the playable land reaches ~±292
const STEP := 2.0
const WATER_Y := 0.0
const BASE_Y := 1.6

const SPAWN := Vector2(0, 150)
const PLATEAU_C := Vector2(0, -93)
const PLATEAU_R := 34.0
const PLATEAU_TOP := 16.5
const TREE_C := Vector2(0, -101)
const MONUMENT_C := Vector2(0, -77)
# the waterfall pond: its far shore sits right where the three falls land
const POND_C := Vector2(-36.0, -37.8)
const POND_R := 24.0
const RUINS_C := Vector2(-114, -33)
const RUINS_R := 24.0        # the ruins' ring of standing stones
const GROVE_C := Vector2(105, -54)
const ECHO_C := Vector2(-96, 45)
const BELL_C := Vector2(39, 123)
const HUT_C := Vector2(-19.5, 165)
const SPIRE_C := Vector2(-69, -114)
const RAMP_S := Vector2(81, -9)
const RAMP_E := Vector2(21, -71)
const BRIDGE_C := Vector2(-75, 45)
# the outer lands opened up when the region was widened
const HOLLOW_C := Vector2(228, -192)     # Mosslight Hollow: Hollowcaps
const HEATH_C := Vector2(225, 144)       # Bramble Heath: Bramble Beetles
const THICKET_C := Vector2(-225, -183)   # Dusk Thicket: Gloom Moths
const MEADOW_C := Vector2(-180, 171)     # Sunset Meadow, above the stream's lower reach
# the Layout grew by half again; these places are new
const GLADE_C := Vector2(-200, 20)       # Fernwhisper Glade, west of the ruins
const KNOLL_C := Vector2(150, 10)        # Starwatch Knoll, east of the road
const SOUTH_C := Vector2(120, 225)       # Lantern Fields, south-east
# a secret: an old doorway in a rock outcrop in the quiet north woods
const SECRET_C := Vector2(-35, -215)
const SecretGrotto := preload("res://scripts/world/secret_grotto.gd")
var _secret: Node3D

const PATHS := [
	[Vector2(0, 156), Vector2(7.5, 123), Vector2(18, 87), Vector2(33, 48), Vector2(60, 15), Vector2(81, -9)],
	[Vector2(81, -9), Vector2(21, -71)],
	[Vector2(21, -71), Vector2(9, -75), Vector2(0, -77)],
	[Vector2(7.5, 123), Vector2(25.5, 124.5), Vector2(39, 123)],
	[Vector2(18, 87), Vector2(-9, 63), Vector2(-39, 48), Vector2(-75, 45), Vector2(-96, 45)],
	[Vector2(-96, 45), Vector2(-106.5, 6), Vector2(-112, -7)],
	[Vector2(-9, 63), Vector2(-24, 24), Vector2(-34, 2)],
	[Vector2(-120, -58), Vector2(-102, -72), Vector2(-87, -93)],
	[Vector2(60, 15), Vector2(87, -21), Vector2(105, -54)],
	[Vector2(0, 156), Vector2(-19.5, 165)],
	[Vector2(105, -54), Vector2(144, -96), Vector2(186, -147), Vector2(228, -192)],
	[Vector2(60, 15), Vector2(114, 51), Vector2(168, 99), Vector2(225, 144)],
	[Vector2(-87, -93), Vector2(-132, -129), Vector2(-180, -159), Vector2(-225, -183)],
	[Vector2(-19.5, 165), Vector2(-75, 192), Vector2(-135, 186), Vector2(-180, 171)],
	[Vector2(-131, -15), Vector2(-165, 2), Vector2(-200, 20)],
	[Vector2(114, 51), Vector2(136, 28), Vector2(150, 10)],
	[Vector2(39, 123), Vector2(80, 170), Vector2(120, 225)],
]
const STREAM := [Vector2(-36.0, -37.8), Vector2(-50, -22), Vector2(-69, -9), Vector2(-78, 21), Vector2(-73.5, 57), Vector2(-90, 93), Vector2(-138, 120), Vector2(-225, 129), Vector2(-294, 156), Vector2(-375, 168)]
const PLATEAU_STREAM := [Vector2(-7.6, -81.3), Vector2(-18.4, -65.0)]

const CLEARINGS := [
	# center, radius, height offset from BASE_Y
	[SPAWN, 18.0, 0.3],
	[RUINS_C, RUINS_R + 7.0, 0.2],
	[GROVE_C, 15.0, 0.0],
	[ECHO_C, 10.0, 0.3],
	[BELL_C, 7.0, 1.6],
	[Vector2(-75, -102), 13.0, 0.0],
	[HUT_C, 9.0, 0.4],
	[HOLLOW_C, 18.0, -0.3],
	[HEATH_C, 28.0, 0.3],
	[THICKET_C, 17.0, 0.0],
	[MEADOW_C, 19.0, 0.4],
	[GLADE_C, 16.0, 0.2],
	[KNOLL_C, 12.0, 2.4],
	[SOUTH_C, 22.0, 0.3],
]

var _cloud_mat: ShaderMaterial
var rng := RandomNumberGenerator.new()
var _noise_a := FastNoiseLite.new()
var _noise_b := FastNoiseLite.new()
var _noise_c := FastNoiseLite.new()

var _n := 0
var _heights := PackedFloat32Array()
var _path_d := PackedFloat32Array()

# references used by restoration and settings
var env: Environment
var sun: DirectionalLight3D
var world_env: WorldEnvironment
var ribbon_mat: ShaderMaterial
var waterfall_mats: Array[ShaderMaterial] = []
var grove_fog: FogMaterial
var grass_instances: Array[MultiMeshInstance3D] = []
var grass_full_counts: Array[int] = []
var restore_notes: Array[Node3D] = []
var deco_flowers: Array[Node3D] = []
var gate = null
var monument = null
var spawn_point := Vector3.ZERO
var monument_point := Vector3.ZERO
var listener_target: Node3D
var _bird_timer := 3.0
var _ruins_thornlings: Array = []
var _grove_lanterns: Array = []
var _grove_lit := 0
var _grove_done := false
var _grove_msg_cd := 0.0
var _ruins_wave := 0
var _ruins_reward = null
var _spire_flowers: Array = []
var _spire_msg_cd := 0.0
var _tree_spots: Array[Vector2] = []
var map_texture: ImageTexture
var map_rect := Rect2(-HALF, -HALF, HALF * 2.0, HALF * 2.0)


func _ready() -> void:
	add_to_group("forest")


# ================================================================ generation

func generate() -> void:
	_slice_us = Time.get_ticks_usec()
	rng.seed = 7712
	_noise_a.seed = 11
	_noise_a.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise_a.frequency = 0.012
	_noise_a.fractal_octaves = 3
	_noise_b.seed = 23
	_noise_b.frequency = 0.06
	_noise_c.seed = 37
	_noise_c.frequency = 0.09

	_build_environment()
	await _breathe()
	progress.emit(0.05, "Tuning the light...")
	await get_tree().process_frame
	await _build_terrain()
	await _breathe()
	await _build_far_lands()
	await _breathe()
	progress.emit(0.3, "Shaping the land...")
	await get_tree().process_frame
	await _build_water()
	await _breathe()
	await _build_great_tree()
	await _breathe()
	await _build_waterfalls()
	await _breathe()
	progress.emit(0.4, "Growing the Great Tree...")
	await get_tree().process_frame
	await _build_trees()
	await _breathe()
	progress.emit(0.55, "Planting the forest...")
	await get_tree().process_frame
	await _build_rocks_and_bushes()
	await _breathe()
	await _build_path_details()
	await _breathe()
	progress.emit(0.65, "Raising stones...")
	await get_tree().process_frame
	await _build_ground_cover()
	await _breathe()
	progress.emit(0.8, "Scattering flowers...")
	await get_tree().process_frame
	await _build_hut()
	await _breathe()
	await _build_ruins()
	await _breathe()
	await _build_clouds()
	await _breathe()
	await _build_particles()
	await _breathe()
	await _build_boundaries()
	await _breathe()
	progress.emit(0.9, "Hiding the lost notes...")
	await get_tree().process_frame
	await _build_gameplay()
	await _breathe()
	await _build_map()
	await _breathe()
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


func _path_distance(p: Vector2) -> float:
	var best := INF
	for path in PATHS:
		best = minf(best, _dist_to_polyline(p, path))
	return best


## The analytic height function. Used once per grid vertex; everything
## else samples the baked grid with ground_y() so it matches the mesh.
func _height_fn(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var h := BASE_Y + _noise_a.get_noise_2d(x, z) * 2.4 + _noise_b.get_noise_2d(x, z) * 0.35

	# mountain rim around the region
	var edge := maxf(absf(x), absf(z))
	var rim := smoothstep(255.0, 330.0, edge)
	h += rim * (26.0 + _noise_a.get_noise_2d(x * 2.0, z * 2.0) * 10.0)

	# pond basin
	var dpond := p.distance_to(POND_C)
	h = lerpf(h, -3.6, smoothstep(POND_R + 6.0, POND_R - 2.0, dpond))

	# stream channel: steep grassy banks down to a deeper bed (still just wadeable)
	var ds := _dist_to_polyline(p, STREAM)
	var sw := smoothstep(6.0, 2.6, ds)
	var bed := lerpf(-0.35, -1.0, smoothstep(3.4, 0.6, ds)) + _noise_b.get_noise_2d(x * 1.7, z * 1.7) * 0.06
	h = minf(h, lerpf(h, bed, sw))

	# flattened clearings
	for c in CLEARINGS:
		var cd := p.distance_to(c[0])
		var w := smoothstep(c[1] + 8.0, c[1], cd)
		h = lerpf(h, BASE_Y + c[2] + _noise_b.get_noise_2d(x, z) * 0.15, w)

	# the plateau where the Great Tree stands
	var dp := p.distance_to(PLATEAU_C) + _noise_c.get_noise_2d(x, z) * 3.5
	var s := smoothstep(PLATEAU_R + 6.0, PLATEAU_R - 1.0, dp)
	var top := PLATEAU_TOP + _noise_b.get_noise_2d(x, z) * 0.5
	h = lerpf(h, top, s)
	if s > 0.5:
		var dc := _dist_to_polyline(p, PLATEAU_STREAM)
		h -= smoothstep(2.4, 0.9, dc) * 1.1 * s

	# ramp up to the plateau
	var ab := RAMP_E - RAMP_S
	var t := (p - RAMP_S).dot(ab) / ab.length_squared()
	if t > -0.15 and t < 1.15:
		var tc := clampf(t, 0.0, 1.0)
		var d := p.distance_to(RAMP_S + ab * tc)
		var ramp_h := lerpf(BASE_Y + 0.3, PLATEAU_TOP, tc)
		var rw := smoothstep(7.5, 3.6, d)
		if t < 0.0:
			rw *= smoothstep(-0.15, 0.0, t)
		elif t > 1.0:
			rw *= smoothstep(1.15, 1.0, t)
		h = lerpf(h, ramp_h, rw)

	# a gentle knoll for the bell
	h += smoothstep(12.0, 4.0, p.distance_to(BELL_C)) * 0.4
	return h


func _color_fn(x: float, z: float, h: float, pd: float) -> Color:
	var p := Vector2(x, z)
	var n := _noise_a.get_noise_2d(x * 3.0, z * 3.0)
	var grass := Color(0.32, 0.53, 0.2).lerp(Color(0.47, 0.63, 0.24), clampf(n * 0.8 + 0.4, 0.0, 1.0))
	grass = grass.lerp(Color(0.22, 0.4, 0.18), clampf(_noise_c.get_noise_2d(x, z) * 0.9, 0.0, 1.0) * 0.6)
	var c := grass
	# plateau top is lusher
	if h > PLATEAU_TOP - 2.0 and p.distance_to(PLATEAU_C) < PLATEAU_R:
		c = c.lerp(Color(0.4, 0.64, 0.26), 0.5)
	# silent grove: dark moss
	var gd := p.distance_to(GROVE_C)
	c = c.lerp(Color(0.16, 0.27, 0.15), smoothstep(26.0, 12.0, gd))
	# ruins: worn flagstones
	var rd := p.distance_to(RUINS_C)
	c = c.lerp(Color(0.46, 0.47, 0.4), smoothstep(RUINS_R + 2.0, RUINS_R - 6.0, rd) * 0.75)
	# shoreline and riverbed
	if h < 0.9:
		c = c.lerp(Color(0.5, 0.46, 0.34), smoothstep(0.9, 0.3, h))
	if h < -0.2:
		c = c.lerp(Color(0.24, 0.32, 0.26), smoothstep(-0.2, -1.4, h))
	# the stream bed: dark silt and weed, deepest down the middle
	var dstream := _dist_to_polyline(p, STREAM)
	if dstream < 5.0 and p.distance_to(POND_C) > POND_R - 2.0:
		var deep := smoothstep(4.5, 0.8, dstream)
		var weed := clampf(_noise_c.get_noise_2d(x * 2.2, z * 2.2) * 1.2 + 0.4, 0.0, 1.0)
		c = c.lerp(Color(0.13, 0.17, 0.12).lerp(Color(0.16, 0.24, 0.13), weed), deep * 0.85)
	# paths
	var pw := smoothstep(3.0, 1.6, pd)
	var path_col := Color(0.56, 0.47, 0.33).lerp(Color(0.5, 0.5, 0.45), clampf(_noise_b.get_noise_2d(x * 4.0, z * 4.0) + 0.5, 0.0, 1.0))
	c = c.lerp(path_col, pw * 0.6)
	# mountain rim greys out
	var edge := maxf(absf(x), absf(z))
	c = c.lerp(Color(0.38, 0.45, 0.32), smoothstep(267.0, 318.0, edge) * 0.6)
	# the Dusk Thicket is dark and mossy, the Mosslight Hollow soft and blue-green
	c = c.lerp(Color(0.18, 0.26, 0.17), smoothstep(30.0, 12.0, p.distance_to(THICKET_C)) * 0.8)
	c = c.lerp(Color(0.24, 0.4, 0.3), smoothstep(26.0, 10.0, p.distance_to(HOLLOW_C)) * 0.7)
	c = c.lerp(Color(0.52, 0.56, 0.28), smoothstep(30.0, 14.0, p.distance_to(HEATH_C)) * 0.45)
	return c


## Path surface for the terrain shader: x = weight (1 on the centre line),
## y = kind (0 dirt trail, 1 cobbled road, 2 ruin flagstones).
func _path_uv(p: Vector2, pd: float) -> Vector2:
	var rd := p.distance_to(RUINS_C)
	var ruins_w := clampf(1.0 - (rd - RUINS_R * 0.55) / 12.0, 0.0, 1.0)
	if ruins_w > 0.0:
		return Vector2(ruins_w, 2.0)
	var w := clampf(1.0 - pd / 3.7, 0.0, 1.0)
	if w <= 0.0:
		return Vector2.ZERO
	var best := INF
	var kind := 0.0
	for i in PATHS.size():
		var d := _dist_to_polyline(p, PATHS[i])
		if d < best:
			best = d
			kind = 1.0 if i in [0, 1, 2, 9] else 0.0
	return Vector2(w, kind)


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


func path_dist(x: float, z: float) -> float:
	var i := clampi(int(round((x + HALF) / STEP)), 0, _n - 1)
	var j := clampi(int(round((z + HALF) / STEP)), 0, _n - 1)
	return _path_d[j * _n + i]


func slope_at(x: float, z: float) -> float:
	var e := 1.0
	var dx := ground_y(x + e, z) - ground_y(x - e, z)
	var dz := ground_y(x, z + e) - ground_y(x, z - e)
	return Vector2(dx, dz).length() / (2.0 * e)


# ================================================================ environment

func _build_environment() -> void:
	world_env = WorldEnvironment.new()
	env = Environment.new()
	var sky_mat := ML.shader_mat("res://shaders/sky.gdshader", {
		"top_color": Color(0.22, 0.45, 0.82), "mid_color": Color(0.46, 0.66, 0.9),
		"horizon_color": Color(0.84, 0.86, 0.82), "ground_color": Color(0.3, 0.38, 0.32),
		"cloud_cover": 0.42, "haze": 0.55,
	})
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.85
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.05
	env.tonemap_white = 6.0
	# no bloom: it spread the fireflies and glowing plants into big soft
	# white balls that pulsed as they drifted
	env.glow_enabled = false
	env.ssao_enabled = true
	env.ssao_radius = 1.6
	env.ssao_intensity = 1.8
	env.fog_enabled = true
	env.fog_light_color = Color(0.7, 0.8, 0.86)
	env.fog_light_energy = 1.0
	env.fog_sun_scatter = 0.3
	env.fog_density = 0.0016
	env.fog_aerial_perspective = 0.3
	env.fog_sky_affect = 0.3
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.0
	env.volumetric_fog_albedo = Color(0.92, 0.95, 1.0)
	env.volumetric_fog_anisotropy = 0.4
	env.volumetric_fog_length = 90.0
	env.volumetric_fog_ambient_inject = 0.25
	env.volumetric_fog_sky_affect = 0.0
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.05
	env.adjustment_contrast = 1.1
	env.adjustment_brightness = 1.0
	world_env.environment = env
	add_child(world_env)

	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-34.0, -142.0, 0.0)
	sun.light_color = Color(1.0, 0.9, 0.76)
	sun.light_energy = 1.45
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 140.0
	sun.light_volumetric_fog_energy = 1.0
	add_child(sun)


## The menu camera sits high above the clouds, where volumetric fog only
## washes everything white; it fades in as the camera falls into the forest.
func set_ground_fog(amount: float, time: float = 0.0) -> void:
	if env == null:
		return
	var target := 0.009 * amount
	if time <= 0.0:
		env.volumetric_fog_density = target
	else:
		create_tween().tween_property(env, "volumetric_fog_density", target, time)


## Applies quality settings (called from main whenever settings change).
func apply_quality(q: int) -> void:
	if env == null:
		return
	env.ssao_enabled = q >= 1
	env.volumetric_fog_enabled = q >= 1
	env.volumetric_fog_length = 90.0 if q >= 2 else 64.0
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = [70.0, 110.0, 150.0][q]
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if q == 0 else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	var density: float = [0.35, 0.65, 1.0][q]
	for i in grass_instances.size():
		var mmi := grass_instances[i]
		mmi.multimesh.visible_instance_count = int(grass_full_counts[i] * density)
		var ranges: Array = mmi.get_meta("ranges", [45.0, 65.0, 85.0])
		mmi.visibility_range_end = ranges[q]


# ================================================================ terrain

func _build_terrain() -> void:
	_n = int(HALF * 2.0 / STEP) + 1
	_heights.resize(_n * _n)
	_path_d.resize(_n * _n)
	for j in _n:
		await _breathe()
		for i in _n:
			var x := -HALF + i * STEP
			var z := -HALF + j * STEP
			_heights[j * _n + i] = _height_fn(x, z)
			_path_d[j * _n + i] = _path_distance(Vector2(x, z))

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
			colors[k] = _color_fn(x, z, h, _path_d[k])
			uvs[k] = _path_uv(Vector2(x, z), _path_d[k])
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

	var mi := ML.mesh_instance(mesh, ML.shader_mat("res://shaders/terrain.gdshader"))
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
	monument_point = ground_v(MONUMENT_C + Vector2(0, 9), 0.2)


# ================================================================ the lands beyond the rim

## Low-detail hills and forest canopy that stretch to the horizon, so the
## region never looks like a floating island from the sky.
func _build_far_lands() -> void:
	var step := 25.0
	var extent := 1100.0
	var n := int(extent * 2.0 / step) + 1
	var verts := PackedVector3Array()
	var colors := PackedColorArray()
	var idx := PackedInt32Array()
	verts.resize(n * n)
	colors.resize(n * n)
	for j in n:
		await _breathe()
		for i in n:
			var x := -extent + i * step
			var z := -extent + j * step
			var h := 0.0
			if absf(x) < HALF and absf(z) < HALF:
				h = -40.0
			else:
				h = _height_fn(x, z) - 0.6
				var d := maxf(absf(x), absf(z))
				h += smoothstep(480.0, 1100.0, d) * (25.0 + _noise_a.get_noise_2d(x * 0.5, z * 0.5) * 30.0)
			verts[j * n + i] = Vector3(x, h, z)
			var tone := clampf(_noise_b.get_noise_2d(x * 0.2, z * 0.2) * 0.8 + 0.5, 0.0, 1.0)
			colors[j * n + i] = Color(0.2, 0.36, 0.2).lerp(Color(0.3, 0.45, 0.24), tone)
	for j in n - 1:
		await _breathe()
		for i in n - 1:
			var v00 := j * n + i
			idx.append(v00)
			idx.append(v00 + 1)
			idx.append(v00 + n)
			idx.append(v00 + 1)
			idx.append(v00 + n + 1)
			idx.append(v00 + n)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in verts.size():
		await _breathe()
		st.set_color(colors[k])
		st.add_vertex(verts[k])
	for k in idx:
		await _breathe()
		st.add_index(k)
	st.generate_normals()
	await _breathe()
	var far := ML.mesh_instance(st.commit(), ML.shader_mat("res://shaders/terrain.gdshader"), false)
	await _breathe()
	far.name = "FarLands"
	add_child(far)

	# a skirt hanging from the edge of the playable terrain hides any seam
	var sk := SurfaceTool.new()
	sk.begin(Mesh.PRIMITIVE_TRIANGLES)
	var edge: Array[Vector3] = []
	for i in _n:
		await _breathe()
		edge.append(Vector3(-HALF + i * STEP, _heights[i], -HALF))
	for j in range(1, _n):
		await _breathe()
		edge.append(Vector3(HALF, _heights[j * _n + _n - 1], -HALF + j * STEP))
	for i in range(_n - 2, -1, -1):
		await _breathe()
		edge.append(Vector3(-HALF + i * STEP, _heights[(_n - 1) * _n + i], HALF))
	for j in range(_n - 2, -1, -1):
		await _breathe()
		edge.append(Vector3(-HALF, _heights[j * _n], -HALF + j * STEP))
	var rock := Color(0.36, 0.4, 0.3)
	for k in edge.size() - 1:
		await _breathe()
		var a := edge[k]
		var b := edge[k + 1]
		var a2 := a - Vector3(0, 30, 0)
		var b2 := b - Vector3(0, 30, 0)
		sk.set_color(rock)
		sk.add_vertex(a)
		sk.add_vertex(b)
		sk.add_vertex(b2)
		sk.add_vertex(a)
		sk.add_vertex(b2)
		sk.add_vertex(a2)
	sk.generate_normals()
	await _breathe()
	add_child(ML.mesh_instance(sk.commit(), ML.vertex_color_mat(0.95, true), false))
	await _breathe()

	# endless canopy: leaf-card crowns, so the horizon reads as real forest
	var crowns: Array[Mesh] = [FL.cluster(4242, 40, FL.CELL_BROAD, 0.75, 0.6), FL.cluster(4243, 40, FL.CELL_BROAD, 0.85, 0.6), FL.cluster(4244, 36, FL.CELL_NEEDLE, 1.1, 0.7)]
	await _breathe()
	var crown_items := [[], [], []]
	var count := 0
	while count < 1700:
		await _breathe()
		var ang := rng.randf() * TAU
		var r := rng.randf_range(345.0, 1000.0)
		var p := Vector2(cos(ang), sin(ang)) * r
		if absf(p.x) < HALF + 6.0 and absf(p.y) < HALF + 6.0:
			continue
		count += 1
		var h := _height_fn(p.x, p.y) + smoothstep(480.0, 1100.0, maxf(absf(p.x), absf(p.y))) * (25.0 + _noise_a.get_noise_2d(p.x * 0.5, p.y * 0.5) * 30.0)
		var sz := rng.randf_range(7.0, 15.0)
		var c := Color(0.28, 0.48, 0.22).lerp(Color(0.42, 0.6, 0.26), rng.randf())
		if rng.randf() < 0.05:
			c = Color(0.85, 0.6, 0.7)
		var v := rng.randi() % 3
		if v == 2:
			c = Color(0.24, 0.4, 0.24).lerp(Color(0.32, 0.46, 0.26), rng.randf())
		crown_items[v].append([Transform3D(Basis().rotated(Vector3.UP, rng.randf() * TAU).scaled(Vector3(sz, sz * (1.3 if v == 2 else 0.8), sz)), Vector3(p.x, h + sz * 0.45, p.y)), c])
	var far_leaf := FL.leaf_material("cluster", 1.0, {"alpha_cut": 0.38})
	await _breathe()
	for v in 3:
		await _breathe()
		var canopy := FL.multimesh(crowns[v], far_leaf, crown_items[v], false)
		canopy.name = "FarCanopy%d" % v
		add_child(canopy)


# ================================================================ water

func _build_water() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(HALF * 2.0, HALF * 2.0)
	plane.subdivide_width = 1
	plane.subdivide_depth = 1
	var water_mat := ML.shader_mat("res://shaders/water.gdshader", {
		"use_flow_map": true, "flow_map": _flow_map_texture(),
		"flow_rect": Vector4(-HALF, -HALF, HALF * 2.0, HALF * 2.0), "flow_max": 2.0})
	var water := ML.mesh_instance(plane, water_mat, false)
	await _breathe()
	water.name = "Water"
	water.position = Vector3(0, WATER_Y, 0)
	add_child(water)

	# The little spring stream on top of the plateau.
	var a: Vector2 = PLATEAU_STREAM[0]
	var b: Vector2 = PLATEAU_STREAM[1]
	var dir := (b - a).normalized()
	var mid := (a + b) * 0.5
	var seg_len := a.distance_to(b) + 3.0
	var top_water := PlaneMesh.new()
	top_water.size = Vector2(3.4, seg_len)
	var tw := ML.mesh_instance(top_water, ML.shader_mat("res://shaders/water.gdshader", {
		"glow": 0.25, "flow": dir * 1.1, "absorption": Vector3(0.35, 0.1, 0.08)}), false)
	tw.position = Vector3(mid.x, PLATEAU_TOP - 0.55, mid.y)
	tw.rotation.y = atan2(dir.x, dir.y)
	add_child(tw)
	# the spring itself: a ring of stones with a glow
	var spring := ground_v(a, 0.0)
	for k in 7:
		await _breathe()
		var ang := float(k) / 7.0 * TAU
		var stone := ML.mesh_instance(ML.lumpy_blob(0.55, 300 + k, 0.3, 8, 12, 0.7), ML.rock_mat(0.6))
		stone.position = spring + Vector3(cos(ang) * 2.2, 0.1, sin(ang) * 2.2)
		add_child(stone)


## Bakes which way the water runs: down the stream from the pond, out from
## the foot of each waterfall, and a slow drift across the pond to its outlet.
## rg = flow (m/s, 0.5 = still, +-2 m/s at the extremes), b = churn for foam.
func _flow_map_texture() -> ImageTexture:
	var size := 320
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var to_pond := (POND_C - PLATEAU_C).normalized()
	var bases: Array[Vector2] = []
	for a in [0.0, 0.2, -0.22]:
		bases.append(PLATEAU_C + to_pond.rotated(a) * (PLATEAU_R + 8.0))
	# where the stream leaves the pond
	var outlet := POND_C
	for i in STREAM.size() - 1:
		var a: Vector2 = STREAM[i]
		var b: Vector2 = STREAM[i + 1]
		if a.distance_to(POND_C) <= POND_R and b.distance_to(POND_C) > POND_R:
			var t0 := 0.0
			var t1 := 1.0
			for k in 20:
				var tm := (t0 + t1) * 0.5
				if a.lerp(b, tm).distance_to(POND_C) < POND_R:
					t0 = tm
				else:
					t1 = tm
			outlet = a.lerp(b, t0)
	for py in size:
		for px in size:
			var x := -HALF + (px + 0.5) / size * HALF * 2.0
			var z := -HALF + (py + 0.5) / size * HALF * 2.0
			var p := Vector2(x, z)
			var f := Vector2.ZERO
			var churn := 0.0
			# the stream
			var best := INF
			var tang := Vector2.ZERO
			for i in STREAM.size() - 1:
				var a: Vector2 = STREAM[i]
				var b: Vector2 = STREAM[i + 1]
				var ab := b - a
				var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
				var d := p.distance_to(a + ab * t)
				if d < best:
					best = d
					tang = ab.normalized()
			var in_stream := smoothstep(6.0, 0.8, best) * smoothstep(POND_R - 3.0, POND_R + 4.0, p.distance_to(POND_C))
			f += tang * 1.35 * in_stream
			churn += in_stream * 0.12
			# the pond drifts toward its outlet
			var dp := p.distance_to(POND_C)
			if dp < POND_R + 3.0:
				var to_out := outlet - p
				f += to_out.normalized() * 0.22 * smoothstep(POND_R + 3.0, POND_R - 4.0, dp) * clampf(to_out.length() / 6.0, 0.0, 1.0)
			# churning water where the falls land
			for b in bases:
				var db := p.distance_to(b)
				if db < 9.0:
					var k := smoothstep(9.0, 1.0, db)
					f += (p - b).normalized() * 1.1 * k
					churn += k
			f = f.limit_length(2.0)
			img.set_pixel(px, py, Color(f.x / 4.0 + 0.5, f.y / 4.0 + 0.5, clampf(churn, 0.0, 1.0), 1.0))
	return ImageTexture.create_from_image(img)


# ================================================================ the Great Tree

func _build_great_tree() -> void:
	var base := ground_v(TREE_C, -0.6)
	var root := Node3D.new()
	root.name = "GreatTree"
	root.position = base
	add_child(root)
	# a giant grown from the flora generator: buttress roots, furrowed mossy
	# bark, and a crown of real leaf cards
	var great: Dictionary = FL.tree("great", 7)
	await _breathe()
	var tree_mi := ML.mesh_instance(great["hi"], null, true)
	await _breathe()
	root.add_child(tree_mi)
	# a few extra leafy clusters to keep the crown dense from below
	var leaf := FL.leaf_material("great", float(great["height"]), {"sway": 0.15})
	await _breathe()
	var cl := FL.cluster(77, 60, FL.CELL_BROAD, 0.75, 0.6)
	await _breathe()
	var items := []
	for tip: Vector3 in great["tips"]:
		await _breathe()
		var sc := rng.randf_range(4.0, 5.5)
		items.append([Transform3D(Basis().rotated(Vector3.UP, rng.randf() * TAU).scaled(Vector3(sc, sc * 0.8, sc)), tip + Vector3(0, 0.5, 0)), Color(0.44, 0.63, 0.25).lerp(Color(0.55, 0.7, 0.28), rng.randf())])
	root.add_child(FL.multimesh(cl, leaf, items, true))
	await _breathe()

	# collision that follows the real trunk, its buttress roots and boughs
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = (great["bark"] as Mesh).create_trimesh_shape()
	await _breathe()
	body.add_child(cs)
	root.add_child(body)

	# the golden music-staff ribbon, faint until the forest is restored
	ribbon_mat = ML.shader_mat("res://shaders/ribbon.gdshader", {"energy": 0.18})
	await _breathe()
	var ribbon := ML.mesh_instance(ML.helix_ribbon(10.0, 14.0, 4.0, 31.0, 2.3, 2.6), ribbon_mat, false)
	await _breathe()
	root.add_child(ribbon)

	# floating golden notes that appear on restoration
	var glyph := ML.note_glyph(1.4)
	await _breathe()
	var gold := ML.emissive(Color(1.0, 0.8, 0.4), 3.0)
	await _breathe()
	for i in 14:
		await _breathe()
		var t := float(i) / 14.0
		var ang := t * 2.3 * TAU + 0.3
		var r := lerpf(10.0, 14.0, t)
		var n := ML.mesh_instance(glyph, gold, false)
		n.position = Vector3(cos(ang) * r, lerpf(5.0, 31.0, t) + 1.5, sin(ang) * r)
		n.scale = Vector3.ONE * 0.001
		n.visible = false
		root.add_child(n)
		restore_notes.append(n)

	# warm light pooled beneath the tree
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.85, 0.55)
	glow.light_energy = 0.6
	glow.omni_range = 22.0
	glow.position = Vector3(0, 8, 0)
	root.add_child(glow)


# ================================================================ waterfalls

func _build_waterfalls() -> void:
	var to_pond := (POND_C - PLATEAU_C).normalized()
	var specs := [[0.0, 5.5], [0.2, 3.0], [-0.22, 2.4]]
	var foam_mat := ML.shader_mat("res://shaders/foam_ring.gdshader")
	await _breathe()
	for spec in specs:
		await _breathe()
		var dir := to_pond.rotated(spec[0])
		var pts := _fall_path(dir)
		var side := Vector3(-dir.y, 0, dir.x)
		var w: float = spec[1]
		var spd := rng.randf_range(1.4, 1.9)
		var mat := ML.shader_mat("res://shaders/waterfall.gdshader", {"speed": spd, "brightness": 1.0})
		waterfall_mats.append(mat)
		add_child(ML.mesh_instance(ML.fall_sheet(pts, w, side, 0.45, 0.35), mat, false))
		# a thinner veil a little in front, falling at its own pace, gives the fall body
		var veil_pts: Array[Vector3] = []
		var out := Vector3(dir.x, 0, dir.y)
		for k in pts.size():
			var t := float(k) / (pts.size() - 1)
			veil_pts.append(pts[k] + out * (0.12 + 0.25 * t) + Vector3(0, 0.02, 0))
		var veil_mat := ML.shader_mat("res://shaders/waterfall.gdshader", {"speed": spd * 1.25, "brightness": 0.9})
		waterfall_mats.append(veil_mat)
		add_child(ML.mesh_instance(ML.fall_sheet(veil_pts, w * 0.75, side, 0.5, 0.5, 8), veil_mat, false))
		# foam churning where it lands, and mist rising
		var base: Vector3 = pts[pts.size() - 1]
		var ring := ML.mesh_instance(ML.disc(w * 1.15, 40), foam_mat, false)
		ring.position = Vector3(base.x, WATER_Y + 0.03, base.z) + out * 0.6
		add_child(ring)
		var ring2 := ML.mesh_instance(ML.disc(w * 0.8, 32), ML.shader_mat("res://shaders/foam_ring.gdshader", {"speed": 1.1, "strength": 0.8}), false)
		ring2.position = ring.position + out * 1.2 + Vector3(0, 0.01, 0)
		ring2.rotation.y = 1.3
		add_child(ring2)
		add_child(_mist(base, w))
		if spec[0] == 0.0:
			var snd := Audio.make_loop_player("water", 2.0)
			snd.position = base + Vector3(0, 2, 0)
			add_child(snd)


## The line a waterfall follows: along the spring stream to the lip of the
## plateau, then out over the edge in a falling arc that hugs the cliff only
## where the rock juts out, down to the pond.
func _fall_path(dir: Vector2) -> Array[Vector3]:
	var raw: Array[Vector3] = []
	var lip_r := -1.0
	var lip_y := PLATEAU_TOP - 0.5
	var steps := 44
	for k in steps:
		var r := lerpf(PLATEAU_R - 4.0, PLATEAU_R + 9.0, float(k) / (steps - 1))
		var p := PLATEAU_C + dir * r
		var g := ground_y(p.x, p.y)
		var y := lip_y
		if lip_r < 0.0 and g < PLATEAU_TOP - 1.0:
			lip_r = r
		if lip_r >= 0.0:
			var dt := (r - lip_r) / 2.4
			y = lip_y - 4.9 * dt * dt
			y = maxf(y, g + 0.35)
		y = maxf(y, WATER_Y - 0.1)
		raw.append(Vector3(p.x, y, p.y))
		if y <= WATER_Y - 0.05:
			break
	# smooth out the kinks, keeping it always falling
	for pass_i in 3:
		for k in range(1, raw.size() - 1):
			var v := raw[k]
			v.y = (raw[k - 1].y + raw[k].y * 2.0 + raw[k + 1].y) * 0.25
			raw[k] = v
	for k in range(1, raw.size()):
		var v := raw[k]
		v.y = minf(v.y, raw[k - 1].y - 0.01)
		raw[k] = v
	var last := raw[raw.size() - 1]
	raw[raw.size() - 1] = Vector3(last.x, WATER_Y - 0.08, last.z)
	return raw


func _mist(pos: Vector3, width: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = 40
	p.lifetime = 2.5
	p.position = pos + Vector3(0, 0.4, 0)
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(width * 0.6, 0.3, width * 0.6)
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 60.0
	pm.initial_velocity_min = 0.6
	pm.initial_velocity_max = 1.6
	pm.gravity = Vector3(0, 0.15, 0)
	pm.scale_min = 1.2
	pm.scale_max = 2.6
	pm.color_ramp = _fade_ramp(Color(1, 1, 1, 0.22))
	p.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(1.5, 1.5)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_texture = _soft_dot_texture()
	quad.material = m
	p.draw_pass_1 = quad
	p.visibility_aabb = AABB(Vector3(-10, -2, -10), Vector3(20, 10, 20))
	return p


var _dot_tex: GradientTexture2D

func _soft_dot_texture() -> GradientTexture2D:
	if _dot_tex == null:
		_dot_tex = GradientTexture2D.new()
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		_dot_tex.gradient = g
		_dot_tex.fill = GradientTexture2D.FILL_RADIAL
		_dot_tex.fill_from = Vector2(0.5, 0.5)
		_dot_tex.fill_to = Vector2(1.0, 0.5)
		_dot_tex.width = 64
		_dot_tex.height = 64
	return _dot_tex


func _fade_ramp(c: Color) -> GradientTexture1D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.2, 0.75, 1.0])
	g.colors = PackedColorArray([Color(c.r, c.g, c.b, 0.0), c, c, Color(c.r, c.g, c.b, 0.0)])
	var t := GradientTexture1D.new()
	t.gradient = g
	return t


# ================================================================ forest trees

func _is_open_spot(p: Vector2, margin: float) -> bool:
	if absf(p.x) > 291.0 or absf(p.y) > 291.0:
		return false
	if path_dist(p.x, p.y) < 4.5 + margin:
		return false
	var h := ground_y(p.x, p.y)
	if h < 0.8:
		return false
	if slope_at(p.x, p.y) > 0.8:
		return false
	var keep_clear := [
		[SPAWN, 16.0], [RUINS_C, RUINS_R + 5.0], [BELL_C, 9.0], [ECHO_C, 9.0],
		[MONUMENT_C, 10.0], [TREE_C, 13.0], [POND_C, POND_R + 3.0], [HUT_C, 12.5],
		[SPIRE_C, 9.5], [Vector2(-78, -100.5), 11.0], [GROVE_C, 10.0], [BRIDGE_C, 8.0],
		[BELL_C + Vector2(8.0, -4.0), 9.5],
		[HOLLOW_C, 14.0], [HEATH_C, 24.0], [THICKET_C, 11.0], [MEADOW_C, 15.0],
		[GLADE_C, 9.0], [KNOLL_C, 11.0], [SOUTH_C, 18.0], [SECRET_C + Vector2(0, -6), 15.0],
	]
	for c in keep_clear:
		if p.distance_to(c[0]) < c[1] + margin:
			return false
	# keep the ramp clear
	var ab := RAMP_E - RAMP_S
	var t := clampf((p - RAMP_S).dot(ab) / ab.length_squared(), 0.0, 1.0)
	if p.distance_to(RAMP_S + ab * t) < 6.0 + margin:
		return false
	return true


func _build_trees() -> void:
	# Tree species and their variants (each variant is grown once, then
	# instanced). Seeds are fixed so the forest is the same every visit.
	# The forest's trees grow taller, barer trunks than the species'
	# defaults, so their crowns start well above the camera and you can see
	# where you're going when you run between them.
	var tall_oak := {"trunk_r": 0.5, "lengths": [6.6, 4.6, 2.7, 1.35], "kid_start": [0.76, 0.25, 0.2]}
	var tall_birch := {"lengths": [13.5, 3.3, 1.25], "kid_start": [0.5, 0.3]}
	var tall_pine := {"lengths": [16.5, 4.3, 1.25], "kid_start": [0.38, 0.35]}
	var tall_blossom := {"lengths": [4.3, 3.6, 2.0, 1.0], "kid_start": [0.82, 0.3, 0.25]}
	var tall_willow := {"lengths": [5.0, 5.2, 2.4], "card": Vector2(1.35, 2.7)}
	var v_oak: Array = [FL.tree("oak", 11, {}, {}, tall_oak), FL.tree("oak", 12, {}, {}, tall_oak), FL.tree("oak", 13, {}, {}, tall_oak)]
	await _breathe()
	var v_birch: Array = [FL.tree("birch", 21, {}, {}, tall_birch), FL.tree("birch", 22, {}, {}, tall_birch)]
	await _breathe()
	var v_pine: Array = [FL.tree("pine", 31, {}, {}, tall_pine), FL.tree("pine", 32, {}, {}, tall_pine)]
	await _breathe()
	var v_blossom: Array = [FL.tree("blossom", 41, {}, {}, tall_blossom), FL.tree("blossom", 42, {}, {}, tall_blossom)]
	await _breathe()
	var v_willow: Array = [FL.tree("willow", 51, {}, {}, tall_willow), FL.tree("willow", 52, {}, {}, tall_willow)]
	await _breathe()
	var colliders := StaticBody3D.new()
	colliders.name = "TreeColliders"
	add_child(colliders)

	var plantings: Array = []
	var placed: Array[Vector2] = []
	# a coarse grid of the trees already placed, so spacing checks stay cheap
	# now that the forest holds well over three thousand of them
	var cell := 6.2
	var grid := {}
	var attempts := 0
	while placed.size() < 3400 and attempts < 80000:
		await _breathe()
		attempts += 1
		var p := Vector2(rng.randf_range(-291, 291), rng.randf_range(-291, 291))
		var near_grove := p.distance_to(GROVE_C) < 26.0 or p.distance_to(THICKET_C) < 34.0 or p.distance_to(GLADE_C) < 30.0
		if not _is_open_spot(p, 0.0):
			continue
		var too_close := false
		var min_d := 4.6 if near_grove else 6.2
		var gx := int(floor(p.x / cell))
		var gz := int(floor(p.y / cell))
		for ox in range(-1, 2):
			await _breathe()
			for oz in range(-1, 2):
				await _breathe()
				for q: Vector2 in grid.get(Vector2i(gx + ox, gz + oz), []):
					if q.distance_squared_to(p) < min_d * min_d:
						too_close = true
						break
				if too_close:
					break
			if too_close:
				break
		if too_close:
			continue
		placed.append(p)
		var key := Vector2i(gx, gz)
		if not grid.has(key):
			grid[key] = []
		(grid[key] as Array).append(p)
		var on_plateau := p.distance_to(PLATEAU_C) < PLATEAU_R
		var wet := minf(_dist_to_polyline(p, STREAM), p.distance_to(POND_C) - POND_R) < 9.0
		var edge := maxf(absf(p.x), absf(p.y))
		var roll := rng.randf()
		var variants: Array = v_oak
		var tint := _tree_color(p)
		if wet and roll < 0.55:
			variants = v_willow
			tint = Color(0.52, 0.66, 0.3).lerp(Color(0.6, 0.7, 0.32), rng.randf())
		elif near_grove:
			variants = v_pine if roll < 0.45 else v_oak
			tint = Color(0.2, 0.36, 0.26).lerp(Color(0.26, 0.42, 0.32), rng.randf())
		elif on_plateau:
			if roll < 0.4:
				variants = v_birch
				tint = Color(0.54, 0.68, 0.28).lerp(Color(0.72, 0.72, 0.3), rng.randf() * 0.5)
			elif roll < 0.62:
				variants = v_blossom
				tint = Color(0.5, 0.6, 0.32)
		elif edge > 225.0 and roll < 0.55:
			variants = v_pine
			tint = Color(0.22, 0.38, 0.22).lerp(Color(0.3, 0.44, 0.24), rng.randf())
		elif roll < 0.2:
			variants = v_birch
			tint = Color(0.5, 0.66, 0.26).lerp(Color(0.62, 0.7, 0.3), rng.randf())
		elif roll < 0.32:
			variants = v_pine
			tint = Color(0.22, 0.38, 0.22).lerp(Color(0.3, 0.44, 0.24), rng.randf())
		elif roll < 0.37:
			variants = v_blossom
			tint = Color(0.5, 0.6, 0.32)
		var variant: Dictionary = variants[rng.randi() % variants.size()]
		var s := rng.randf_range(0.86, 1.18)
		if rng.randf() < 0.18:
			s = rng.randf_range(1.2, 1.5)
		if on_plateau:
			s *= 0.88
		var base := ground_v(p, -0.15)
		var yaw := rng.randf() * TAU
		var xf := Transform3D(Basis().rotated(Vector3.UP, yaw).scaled(Vector3(s, s, s)), base)
		plantings.append([variant, xf, tint])
		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = maxf(float(variant["trunk_r"]) * s * 1.15, 0.3)
		cyl.height = 5.0
		cs.shape = cyl
		cs.position = base + Vector3(0, 2.5, 0)
		colliders.add_child(cs)

	_tree_spots = placed
	FL.plant_trees(self, plantings, 48.0, 100.0)
	await _breathe()


## A convex collision shape from hull points, turned and scaled by `b`
## (baked in, since physics shapes don't like non-uniform scale).
static func _hull_shape(points: PackedVector3Array, b: Basis) -> ConvexPolygonShape3D:
	var out := PackedVector3Array()
	out.resize(points.size())
	for i in points.size():
		out[i] = b * points[i]
	var sh := ConvexPolygonShape3D.new()
	sh.points = out
	return sh


func _tree_color(p: Vector2) -> Color:
	var roll := rng.randf()
	if roll < 0.06:
		return Color(0.86, 0.68, 0.3)   # golden oak
	if roll < 0.09:
		return Color(0.82, 0.44, 0.26)  # russet oak
	var c := Color(0.36, 0.56, 0.22).lerp(Color(0.52, 0.66, 0.26), rng.randf())
	if p.distance_to(GROVE_C) < 26.0:
		c = Color(0.2, 0.36, 0.26).lerp(Color(0.25, 0.42, 0.32), rng.randf())
	return c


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


# ================================================================ rocks, bushes, spires

func _build_rocks_and_bushes() -> void:
	var rock_meshes: Array[Mesh] = []
	for v in 3:
		await _breathe()
		rock_meshes.append(ML.lumpy_blob(1.0, 500 + v, 0.32, 10, 14, 0.65))
	var rock_items := [[], [], []]
	var rock_hulls: Array[PackedVector3Array] = []
	for v in 3:
		await _breathe()
		rock_hulls.append((rock_meshes[v].create_convex_shape(true, true) as ConvexPolygonShape3D).points)
	var rock_body := StaticBody3D.new()
	add_child(rock_body)
	for i in 820:
		await _breathe()
		var p := Vector2(rng.randf_range(-285, 285), rng.randf_range(-285, 285))
		if not _is_open_spot(p, -1.5):
			continue
		var s := rng.randf_range(0.5, 2.4)
		var base := ground_v(p, -s * 0.25)
		var xf := Transform3D(Basis().rotated(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s * rng.randf_range(0.9, 1.4), s, s)), base)
		rock_items[i % 3].append([xf, Color(1, 1, 1).darkened(rng.randf() * 0.2)])
		if s > 0.7:
			# the rock's own shape (its hull, turned and scaled like the rock)
			var cs := CollisionShape3D.new()
			cs.shape = _hull_shape(rock_hulls[i % 3], xf.basis)
			cs.position = xf.origin
			rock_body.add_child(cs)
	var shrubs: Array = [FL.tree("shrub", 61), FL.tree("shrub", 62), FL.tree("shrub", 63)]
	await _breathe()
	var flowering: Array = [FL.tree("flowering_shrub", 71), FL.tree("flowering_shrub", 72)]
	await _breathe()
	var shrub_items: Array = []
	for i in 4500:
		await _breathe()
		var p := Vector2(rng.randf_range(-285, 285), rng.randf_range(-285, 285))
		if not _is_open_spot(p, -2.0):
			continue
		var s := rng.randf_range(0.8, 1.7)
		var xf := Transform3D(Basis().rotated(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.8, 1.1), s)), ground_v(p, -0.05))
		var c := Color(0.32, 0.52, 0.2).lerp(Color(0.48, 0.62, 0.24), rng.randf())
		if p.distance_to(GROVE_C) < 26.0:
			c = Color(0.2, 0.34, 0.24)
		var pick: Array = flowering if (rng.randf() < 0.16 and p.distance_to(GROVE_C) > 26.0) else shrubs
		shrub_items.append([pick[rng.randi() % pick.size()], xf, c])
	FL.plant_trees(self, shrub_items, 48.0, 70.0)
	await _breathe()
	var rock_mat := ML.rock_mat(0.5)
	await _breathe()
	for v in 3:
		await _breathe()
		add_child(_multimesh(rock_meshes[v], rock_mat, rock_items[v], true))


## Kerb stones along the cobbled road and loose stones along the trails.
func _build_path_details() -> void:
	var kerb_meshes: Array[Mesh] = [ML.lumpy_blob(1.0, 820, 0.18, 8, 12, 0.5), ML.lumpy_blob(1.0, 821, 0.2, 8, 12, 0.45)]
	await _breathe()
	var kerb_items := [[], []]
	var pebble_items := [[], []]
	for i in PATHS.size():
		await _breathe()
		var pts: Array = PATHS[i]
		var cobbled: bool = i in [0, 1, 2, 9]
		for k in pts.size() - 1:
			await _breathe()
			var a: Vector2 = pts[k]
			var b: Vector2 = pts[k + 1]
			var seg := b - a
			var length := seg.length()
			var dir := seg / length
			var side := Vector2(-dir.y, dir.x)
			var step := 0.85 if cobbled else 2.2
			var t := 0.0
			while t < length:
				await _breathe()
				var c := a + dir * t
				t += step * rng.randf_range(0.85, 1.2)
				if c.distance_to(RUINS_C) < RUINS_R - 1.0 or c.distance_to(BRIDGE_C) < 7.0:
					continue
				for sgn: float in [-1.0, 1.0]:
					if cobbled:
						if rng.randf() < 0.22:
							continue
						var q := c + side * sgn * rng.randf_range(2.45, 2.75)
						if path_dist(q.x, q.y) < 1.8:
							continue
						var s := rng.randf_range(0.28, 0.42)
						var yaw := atan2(dir.x, dir.y) + rng.randf_range(-0.25, 0.25)
						var xf := Transform3D(Basis().rotated(Vector3.UP, yaw).scaled(Vector3(s * 1.5, s * 0.75, s)), ground_v(q, -s * 0.2))
						kerb_items[rng.randi() % 2].append([xf, Color(1, 1, 1).darkened(rng.randf() * 0.25)])
					elif rng.randf() < 0.5:
						var q := c + side * sgn * rng.randf_range(1.8, 3.2)
						var s := rng.randf_range(0.12, 0.3)
						var xf := Transform3D(Basis().rotated(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * 0.6, s)), ground_v(q, -s * 0.15))
						pebble_items[rng.randi() % 2].append([xf, Color(1, 1, 1).darkened(rng.randf() * 0.3)])
	var mat := ML.rock_mat(0.4, Color(0.56, 0.55, 0.5))
	await _breathe()
	for v in 2:
		await _breathe()
		var kerb := _multimesh(kerb_meshes[v], mat, kerb_items[v], true)
		kerb.visibility_range_end = 110.0
		add_child(kerb)
		var peb := _multimesh(kerb_meshes[v], mat, pebble_items[v], false)
		peb.visibility_range_end = 70.0
		add_child(peb)


# ================================================================ ground cover

func _build_ground_cover() -> void:
	var grass_mat := FL.material("grass", {"blade_height": 0.75, "dryness": 0.22})
	await _breathe()
	var short_mat := FL.material("grass", {"blade_height": 0.45, "dryness": 0.15, "wind_strength": 0.22})
	await _breathe()
	var plant_mat := FL.material("plant", {"wind_strength": 0.1, "bend_height": 0.5})
	await _breathe()
	var tall_mat := FL.material("plant", {"wind_strength": 0.12, "bend_height": 1.4})
	await _breathe()
	var pad_mat := FL.material("plant", {"wind_strength": 0.0, "bend_height": 1.0, "translucency": 0.2})
	await _breathe()
	var glow_mat := FL.material("glow", {"bend_height": 0.5, "glow_strength": 2.0})
	await _breathe()

	var tufts: Array[Mesh] = [FL.grass_tuft(4, 16), FL.grass_tuft(5, 14, 0.4, 0.9, 0.38)]
	await _breathe()
	var short_tuft := FL.grass_tuft(6, 11, 0.16, 0.42, 0.3)
	await _breathe()
	var meadow := FL.meadow_grass(7)
	await _breathe()
	var clover := FL.clover(8)
	await _breathe()
	var daisy := FL.daisy(9)
	await _breathe()
	var bell := FL.bellflower(10)
	await _breathe()
	var lupine := FL.lupine(11)
	await _breathe()
	var tulip := FL.tulip(12)
	await _breathe()
	var wild := ML.wildflower()
	await _breathe()
	var fern := FL.fern(13)
	await _breathe()
	var reeds := FL.reeds(14)
	await _breathe()
	var pads := FL.lily_pads(15)
	await _breathe()
	var glowcaps := FL.glowcaps(16)
	await _breathe()
	var bulbs := FL.glowbulb(17)
	await _breathe()
	var lanterns := FL.lantern_flower(18)
	await _breathe()
	var puffs := FL.spore_puff(19)
	await _breathe()

	var items := {}
	for k: String in ["grass0", "grass1", "short", "meadow", "clover", "daisy", "bell", "lupine", "tulip", "wild", "fern", "reeds", "pads", "caps", "bulbs", "lanterns", "puffs"]:
		await _breathe()
		items[k] = []

	var chunks := 18
	var chunk_size := 576.0 / chunks
	for cz in chunks:
		await _breathe()
		for cx in chunks:
			await _breathe()
			var x0 := -288.0 + cx * chunk_size
			var z0 := -288.0 + cz * chunk_size
			var cc := Vector2(x0 + chunk_size * 0.5, z0 + chunk_size * 0.5)
			# --- grass: a tall layer plus a dense short layer near the camera
			for i in 760:
				var p := Vector2(x0 + rng.randf() * chunk_size, z0 + rng.randf() * chunk_size)
				if _in_inn(p):
					continue
				var h := ground_y(p.x, p.y)
				if h < 0.25 or slope_at(p.x, p.y) > 0.8:
					continue
				var pd := path_dist(p.x, p.y)
				if pd < 1.5 and rng.randf() > 0.15:
					continue
				var s := rng.randf_range(0.75, 1.3) * (0.6 if pd < 2.2 else 1.0)
				var c := _grass_tint(p)
				items["grass%d" % (i % 2)].append([_xf(p, h - 0.03, s), c])
			for i in 1100:
				var p := Vector2(x0 + rng.randf() * chunk_size, z0 + rng.randf() * chunk_size)
				if _in_inn(p):
					continue
				var h := ground_y(p.x, p.y)
				if h < 0.2 or slope_at(p.x, p.y) > 0.85 or path_dist(p.x, p.y) < 1.2:
					continue
				items["short"].append([_xf(p, h - 0.02, rng.randf_range(0.8, 1.3)), _grass_tint(p)])
			# --- meadows: tall seeding grass where the noise says "open field"
			for i in 70:
				var p := Vector2(x0 + rng.randf() * chunk_size, z0 + rng.randf() * chunk_size)
				if _in_inn(p):
					continue
				var h := ground_y(p.x, p.y)
				if h < 0.5 or slope_at(p.x, p.y) > 0.6 or path_dist(p.x, p.y) < 2.5:
					continue
				if _noise_c.get_noise_2d(p.x * 0.5, p.y * 0.5) < 0.05 or p.distance_to(GROVE_C) < 28.0:
					continue
				items["meadow"].append([_xf(p, h - 0.03, rng.randf_range(0.8, 1.25)), _grass_tint(p).lightened(0.1)])
			# --- clover carpets
			for i in 55:
				var p := Vector2(x0 + rng.randf() * chunk_size, z0 + rng.randf() * chunk_size)
				if _in_inn(p):
					continue
				var h := ground_y(p.x, p.y)
				if h < 0.4 or slope_at(p.x, p.y) > 0.6:
					continue
				if _noise_b.get_noise_2d(p.x * 0.7, p.y * 0.7) < 0.1:
					continue
				var flower := Color(1, 1, 1) if rng.randf() < 0.6 else Color(1.0, 0.72, 0.85)
				items["clover"].append([_xf(p, h - 0.01, rng.randf_range(0.9, 1.5)), flower])
			# --- flower drifts: each drift is one species in one colour
			for i in 16:
				await _breathe()
				var p := Vector2(x0 + rng.randf() * chunk_size, z0 + rng.randf() * chunk_size)
				if _in_inn(p):
					continue
				var h := ground_y(p.x, p.y)
				if h < 0.5 or slope_at(p.x, p.y) > 0.6 or path_dist(p.x, p.y) < 2.4:
					continue
				var in_grove := p.distance_to(GROVE_C) < 26.0
				if in_grove:
					continue
				var roll := rng.randf()
				var kind := "daisy"
				var col := Color(1, 1, 1)
				if roll < 0.24:
					kind = "daisy"
					col = Color(1, 1, 1) if rng.randf() < 0.75 else Color(1.0, 0.95, 0.7)
				elif roll < 0.44:
					kind = "bell"
					col = [Color(0.55, 0.55, 1.0), Color(0.72, 0.5, 0.98), Color(0.85, 0.75, 1.0)][rng.randi() % 3]
				elif roll < 0.64:
					kind = "lupine"
					col = [Color(0.6, 0.45, 0.98), Color(0.95, 0.55, 0.8), Color(0.5, 0.6, 1.0), Color(0.98, 0.9, 0.95)][rng.randi() % 4]
				elif roll < 0.74:
					kind = "tulip"
					col = [Color(1.0, 0.35, 0.3), Color(1.0, 0.85, 0.35), Color(1.0, 0.6, 0.75), Color(0.98, 0.98, 0.95)][rng.randi() % 4]
				else:
					kind = "wild"
					col = [Color(0.62, 0.42, 0.95), Color(0.48, 0.55, 1.0), Color(0.98, 0.6, 0.78), Color(1.0, 0.92, 0.55)][rng.randi() % 4]
				var n := rng.randi_range(4, 9)
				for k in n:
					var q := p + Vector2(rng.randf_range(-2.0, 2.0), rng.randf_range(-2.0, 2.0))
					var qh := ground_y(q.x, q.y)
					if qh < 0.4 or path_dist(q.x, q.y) < 1.8:
						continue
					var s := rng.randf_range(0.85, 1.35)
					if kind == "wild":
						items[kind].append([_xf(q, qh - 0.02, s * 1.3), col])
					else:
						items[kind].append([_xf(q, qh - 0.02, s), col])
			# --- ferns like shade: more of them in the grove and under the rim
			var fern_n := 30
			if cc.distance_to(GROVE_C) < 36.0 or cc.distance_to(THICKET_C) < 36.0 or cc.distance_to(GLADE_C) < 34.0 or maxf(absf(cc.x), absf(cc.y)) > 240.0:
				fern_n = 70
			for i in fern_n:
				var p := Vector2(x0 + rng.randf() * chunk_size, z0 + rng.randf() * chunk_size)
				if _in_inn(p):
					continue
				var h := ground_y(p.x, p.y)
				if h < 0.4 or path_dist(p.x, p.y) < 2.5 or slope_at(p.x, p.y) > 1.0:
					continue
				items["fern"].append([_xf(p, h - 0.05, rng.randf_range(0.8, 1.7)), Color(1, 1, 1)])
			# --- the water's edge: reeds on the banks, lily pads on still water
			for i in 120:
				var p := Vector2(x0 + rng.randf() * chunk_size, z0 + rng.randf() * chunk_size)
				if _in_inn(p):
					continue
				var h := ground_y(p.x, p.y)
				if h > 0.6 or h < -0.5:
					continue
				var near_water := minf(_dist_to_polyline(p, STREAM), p.distance_to(POND_C) - POND_R) < 7.0
				if not near_water or path_dist(p.x, p.y) < 2.0:
					continue
				items["reeds"].append([_xf(p, h - 0.05, rng.randf_range(0.75, 1.3)), Color(1, 1, 1)])
			for i in 30:
				var p := Vector2(x0 + rng.randf() * chunk_size, z0 + rng.randf() * chunk_size)
				if _in_inn(p):
					continue
				var h := ground_y(p.x, p.y)
				if h > -0.7 or p.distance_to(POND_C) > POND_R + 1.0:
					continue
				var lily := Color(1.0, 0.78, 0.88) if rng.randf() < 0.6 else Color(1, 1, 1)
				items["pads"].append([_xf(p, WATER_Y + 0.015, rng.randf_range(0.9, 1.6)), lily])
			# --- luminous plants: everywhere a little, thick in the magical places
			var magic := 0.25
			if cc.distance_to(GROVE_C) < 40.0 or cc.distance_to(RUINS_C) < 36.0 or cc.distance_to(POND_C) < 32.0 or cc.distance_to(HOLLOW_C) < 40.0 or cc.distance_to(THICKET_C) < 36.0 or cc.distance_to(GLADE_C) < 34.0 or cc.distance_to(SOUTH_C) < 30.0:
				magic = 1.0
			elif cc.distance_to(SPIRE_C) < 30.0 or cc.distance_to(ECHO_C) < 26.0:
				magic = 0.7
			for i in int(46 * magic):
				var p := Vector2(x0 + rng.randf() * chunk_size, z0 + rng.randf() * chunk_size)
				if _in_inn(p):
					continue
				var h := ground_y(p.x, p.y)
				if h < 0.3 or path_dist(p.x, p.y) < 2.0 or slope_at(p.x, p.y) > 0.8:
					continue
				var roll := rng.randf()
				var s := rng.randf_range(0.8, 1.8)
				if roll < 0.36:
					items["caps"].append([_xf(p, h - 0.02, s), [Color(0.45, 0.8, 1.0), Color(0.55, 1.0, 0.85), Color(0.75, 0.6, 1.0)][rng.randi() % 3]])
				elif roll < 0.6:
					items["bulbs"].append([_xf(p, h - 0.02, s), [Color(0.5, 0.95, 1.0), Color(0.7, 1.0, 0.6)][rng.randi() % 2]])
				elif roll < 0.8:
					items["lanterns"].append([_xf(p, h - 0.02, s * 0.9), [Color(1.0, 0.75, 0.4), Color(1.0, 0.6, 0.75)][rng.randi() % 2]])
				else:
					items["puffs"].append([_xf(p, h - 0.02, s), [Color(0.75, 1.0, 0.9), Color(1.0, 0.8, 1.0), Color(0.8, 0.85, 1.0)][rng.randi() % 3]])

	var g0 := FL.scatter(self, tufts[0], grass_mat, items["grass0"], false, 90.0)
	await _breathe()
	var g1 := FL.scatter(self, tufts[1], grass_mat, items["grass1"], false, 90.0)
	await _breathe()
	var gs := FL.scatter(self, short_tuft, short_mat, items["short"], false, 45.0)
	await _breathe()
	for mmi in g0 + g1:
		await _breathe()
		mmi.set_meta("ranges", [50.0, 70.0, 90.0])
		grass_instances.append(mmi)
		grass_full_counts.append(mmi.multimesh.instance_count)
	for mmi in gs:
		await _breathe()
		mmi.set_meta("ranges", [22.0, 34.0, 45.0])
		grass_instances.append(mmi)
		grass_full_counts.append(mmi.multimesh.instance_count)
	FL.scatter(self, meadow, grass_mat, items["meadow"], false, 85.0)
	await _breathe()
	FL.scatter(self, clover, plant_mat, items["clover"], false, 45.0)
	await _breathe()
	for k: String in ["daisy", "bell", "lupine", "tulip"]:
		await _breathe()
		FL.scatter(self, {"daisy": daisy, "bell": bell, "lupine": lupine, "tulip": tulip}[k], plant_mat, items[k], false, 75.0)
	# the old wildflower mesh uses instance colour, so give it the plain path
	var wild_items: Array = items["wild"]
	for c in range(0, wild_items.size(), 400):
		await _breathe()
		var f := _multimesh(wild, ML.vertex_color_mat(0.7, true), wild_items.slice(c, c + 400), false)
		f.visibility_range_end = 80.0
		add_child(f)
	FL.scatter(self, fern, plant_mat, items["fern"], true, 100.0)
	await _breathe()
	FL.scatter(self, reeds, tall_mat, items["reeds"], true, 90.0)
	await _breathe()
	FL.scatter(self, pads, pad_mat, items["pads"], false, 120.0)
	await _breathe()
	FL.scatter(self, glowcaps, glow_mat, items["caps"], false, 120.0)
	await _breathe()
	FL.scatter(self, bulbs, glow_mat, items["bulbs"], false, 110.0)
	await _breathe()
	FL.scatter(self, lanterns, glow_mat, items["lanterns"], false, 110.0)
	await _breathe()
	FL.scatter(self, puffs, glow_mat, items["puffs"], false, 100.0)
	await _breathe()


func _xf(p: Vector2, y: float, s: float) -> Transform3D:
	return Transform3D(Basis().rotated(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s)), Vector3(p.x, y, p.y))


## Inside the inn's footprint (walls, porch and steps): keep plants out.
func _in_inn(p: Vector2) -> bool:
	var d := p - HUT_C
	if d.length_squared() > 170.0:
		return false
	var th := atan2(SPAWN.x - HUT_C.x, SPAWN.y - HUT_C.y)
	var lx := d.x * cos(th) - d.y * sin(th)
	var lz := d.x * sin(th) + d.y * cos(th)
	return absf(lx) < 7.8 and lz > -5.3 and lz < 9.8


func _grass_tint(p: Vector2) -> Color:
	if p.distance_to(GROVE_C) < 24.0:
		return Color(0.26, 0.4, 0.26).lerp(Color(0.3, 0.46, 0.3), rng.randf())
	var n := _noise_a.get_noise_2d(p.x * 3.0, p.y * 3.0)
	var c := Color(0.5, 0.7, 0.3).lerp(Color(0.64, 0.78, 0.36), clampf(n * 0.8 + 0.5, 0.0, 1.0))
	if p.distance_to(PLATEAU_C) < PLATEAU_R:
		c = c.lerp(Color(0.56, 0.8, 0.34), 0.4)
	return c.lerp(c.darkened(0.15), rng.randf())


# ================================================================ the Traveler's Rest (hut at spawn)

func _build_hut() -> void:
	var root := Node3D.new()
	root.name = "RestingNote"
	_inn = root
	root.position = ground_v(HUT_C, 0.0)
	root.rotation.y = atan2(SPAWN.x - HUT_C.x, SPAWN.y - HUT_C.y)   # door (+Z) faces the spawn
	add_child(root)
	var wood := ML.shader_mat("res://shaders/wood.gdshader", {"grain_axis": Vector3(0, 1, 0)})
	await _breathe()
	var wood_dark := ML.shader_mat("res://shaders/wood.gdshader", {"grain_axis": Vector3(0, 1, 0), "wood_color": Color(0.36, 0.25, 0.17), "wood_dark": Color(0.17, 0.11, 0.07)})
	await _breathe()
	var beam := ML.shader_mat("res://shaders/wood.gdshader", {"grain_axis": Vector3(1, 0, 0), "wood_color": Color(0.36, 0.25, 0.17), "wood_dark": Color(0.17, 0.11, 0.07)})
	await _breathe()
	var beam_z := ML.shader_mat("res://shaders/wood.gdshader", {"grain_axis": Vector3(0, 0, 1), "wood_color": Color(0.36, 0.25, 0.17), "wood_dark": Color(0.17, 0.11, 0.07)})
	await _breathe()
	# the Resting Note inn (see forest_inn.gd). Lift it if the slope under
	# its footprint rises above the floor, then let it measure the ground.
	var hi := root.position.y
	for ix in 5:
		await _breathe()
		for iz in 5:
			var lp := Vector3(lerpf(-6.0, 6.0, ix / 4.0), 0.0, lerpf(-4.5, 4.5, iz / 4.0))
			var wp := root.transform * lp
			hi = maxf(hi, ground_y(wp.x, wp.z))
	root.position.y = maxf(root.position.y, hi - 0.45)
	var xf := root.transform
	var inv := xf.affine_inverse()
	var gfn := func(lx: float, lz: float) -> float:
		var wp2: Vector3 = xf * Vector3(lx, 0.0, lz)
		return (inv * Vector3(wp2.x, ground_y(wp2.x, wp2.z), wp2.z)).y
	FI.build(root, gfn)
	await _breathe()

	# smoke from the chimney
	var smoke := _mist(Vector3.ZERO, 0.4)
	await _breathe()
	smoke.position = FI.smoke_pos()
	await _breathe()
	smoke.amount = 18
	smoke.lifetime = 5.0
	(smoke.process_material as ParticleProcessMaterial).color_ramp = _fade_ramp(Color(0.85, 0.85, 0.85, 0.18))
	await _breathe()
	(smoke.process_material as ParticleProcessMaterial).initial_velocity_min = 1.0
	(smoke.process_material as ParticleProcessMaterial).initial_velocity_max = 1.6
	root.add_child(smoke)

	# lamp posts in matching pairs either side of the road from the spawn,
	# off the cobbles, their lanterns hanging out over the road; a fence
	var road: Array = PATHS[0]
	for k in 6:
		await _breathe()
		var at := _along(road, 9.0 + k * 11.0)
		var c: Vector2 = at[0]
		var dir: Vector2 = at[1]
		var side := Vector2(-dir.y, dir.x)
		for sg: float in [-1.0, 1.0]:
			_lamp_post(c + side * sg * 3.4, Vector2(-side.x, -side.y) * sg, 600 + k * 2 + int(sg > 0.0))
	var fence_a := Vector2(-4.0, 143)
	var fence_b := Vector2(3.5, 112)
	var fence_dir := (fence_b - fence_a)
	var fence_n := 10
	var seg := fence_dir.length() / fence_n
	for i in fence_n + 1:
		await _breathe()
		var t := float(i) / fence_n
		var fp := fence_a.lerp(fence_b, t)
		var post := Node3D.new()
		post.position = ground_v(fp, 0.0)
		post.rotation.y = atan2(fence_dir.x, fence_dir.y)
		add_child(post)
		_add_static_box(post, Vector3(0.2, 1.2, 0.2), Vector3(0, 0.6, 0), wood)
		if i < fence_n:
			_add_static_box(post, Vector3(0.12, 0.12, seg), Vector3(0, 0.95, seg * 0.5), beam_z)
			_add_static_box(post, Vector3(0.12, 0.12, seg), Vector3(0, 0.5, seg * 0.5), beam_z)


## A framed, mullioned window with a sill and two open shutters. `yaw` turns
## it to face +X (PI/2) instead of +Z.
func _window(parent: Node3D, pos: Vector3, yaw: float, glass: Material, frame: Material, sill: Material, shutter: Material) -> void:
	var w := Node3D.new()
	w.position = pos
	w.rotation.y = yaw
	parent.add_child(w)
	_add_box(w, Vector3(1.2, 1.05, 0.08), Vector3(0, 0, 0.0), glass)
	for y in [-0.6, 0.6]:
		_add_box(w, Vector3(1.5, 0.15, 0.2), Vector3(0, y, 0.04), frame)
	for x in [-0.68, 0.68]:
		_add_box(w, Vector3(0.15, 1.35, 0.2), Vector3(x, 0, 0.04), frame)
	_add_box(w, Vector3(0.07, 1.1, 0.12), Vector3(0, 0, 0.06), frame)
	_add_box(w, Vector3(1.25, 0.07, 0.12), Vector3(0, 0.05, 0.06), frame)
	_add_box(w, Vector3(1.7, 0.12, 0.34), Vector3(0, -0.7, 0.12), sill)
	for side in [-1.0, 1.0]:
		var sh := _add_box(w, Vector3(0.62, 1.25, 0.06), Vector3(side * 1.12, 0, 0.3), shutter)
		sh.rotation.y = side * -0.55


## The point `dist` metres along a polyline, and the direction it runs.
func _along(pts: Array, dist: float) -> Array:
	var left := dist
	for i in pts.size() - 1:
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		var l := a.distance_to(b)
		if left <= l:
			return [a.lerp(b, left / l), (b - a).normalized()]
		left -= l
	var e: Vector2 = pts[pts.size() - 1]
	return [e, (e - (pts[pts.size() - 2] as Vector2)).normalized()]


## A tall lamp post: a stone footing, a carved wooden post with iron bands,
## and an iron arm (pointing `toward`, the road) from which hangs a glass
## lantern lit by fireflies drifting about inside it.
func _lamp_post(at: Vector2, toward: Vector2, seed_value: int) -> void:
	var lp := Node3D.new()
	lp.position = ground_v(at, 0.0)
	lp.rotation.y = atan2(toward.x, toward.y)     # local +Z points at the road
	add_child(lp)
	var wood := ML.shader_mat("res://shaders/wood.gdshader", {"grain_axis": Vector3(0, 1, 0), "wood_color": Color(0.34, 0.23, 0.15), "wood_dark": Color(0.17, 0.11, 0.07)})
	var iron := ML.std(Color(0.11, 0.1, 0.1), 0.45, 0.75)
	var stone := ML.rock_mat(0.5, Color(0.55, 0.54, 0.5))
	# footing
	var foot := ML.mesh_instance(ML.lumpy_blob(0.5, seed_value, 0.16, 8, 14, 0.55), stone)
	foot.position = Vector3(0, 0.12, 0)
	lp.add_child(foot)
	_solid_cyl(lp, Vector3(0, 0.25, 0), 0.42, 0.5)
	# the post, a cap and finial, iron bands
	_add_static_box(lp, Vector3(0.28, 3.7, 0.28), Vector3(0, 1.95, 0), wood)
	_add_box(lp, Vector3(0.4, 0.14, 0.4), Vector3(0, 3.85, 0), wood)
	var fin := ML.mesh_instance(ML.cylinder(0.0, 0.16, 0.3, 4), iron)
	fin.position = Vector3(0, 4.07, 0)
	fin.rotation.y = PI * 0.25
	lp.add_child(fin)
	for by in [0.55, 3.55]:
		_add_box(lp, Vector3(0.33, 0.07, 0.33), Vector3(0, float(by), 0), iron)
	# the arm out over the road, braced, with a little scroll at its end
	_add_box(lp, Vector3(0.08, 0.08, 1.15), Vector3(0, 3.62, 0.62), iron)
	var brace := _add_box(lp, Vector3(0.05, 0.05, 0.85), Vector3(0, 3.33, 0.34), iron)
	brace.rotation.x = 0.72
	var scroll := ML.mesh_instance(ML.torus(0.05, 0.08), iron)
	scroll.position = Vector3(0, 3.62, 1.22)
	scroll.rotation.z = PI * 0.5
	lp.add_child(scroll)
	# the lantern on a short chain
	var lt := Node3D.new()
	lt.position = Vector3(0, 2.95, 1.1)
	lp.add_child(lt)
	_add_box(lt, Vector3(0.025, 0.3, 0.025), Vector3(0, 0.6, 0), iron)
	var roof := ML.mesh_instance(ML.cylinder(0.02, 0.3, 0.24, 4), iron)
	roof.position = Vector3(0, 0.42, 0)
	roof.rotation.y = PI * 0.25
	lt.add_child(roof)
	var ring := ML.mesh_instance(ML.torus(0.03, 0.05), iron)
	ring.position = Vector3(0, 0.56, 0)
	ring.rotation.x = PI * 0.5
	lt.add_child(ring)
	_add_box(lt, Vector3(0.44, 0.06, 0.44), Vector3(0, -0.32, 0), iron)
	var drip := ML.mesh_instance(ML.cylinder(0.08, 0.0, 0.12, 4), iron)
	drip.position = Vector3(0, -0.41, 0)
	drip.rotation.y = PI * 0.25
	lt.add_child(drip)
	for cx in [-0.19, 0.19]:
		for cz in [-0.19, 0.19]:
			_add_box(lt, Vector3(0.035, 0.66, 0.035), Vector3(float(cx), 0.0, float(cz)), iron)
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.55, 0.5, 0.36, 0.3)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.05
	glass.metallic_specular = 1.0
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	glass.render_priority = -1
	_add_box(lt, Vector3(0.36, 0.6, 0.36), Vector3.ZERO, glass)
	# a soft glow at the heart of the lantern, and the glow bugs themselves
	var halo := MeshInstance3D.new()
	var hq := QuadMesh.new()
	hq.size = Vector2(0.5, 0.5)
	halo.mesh = hq
	var hm := FX.glow_quad_material(Color(0.35, 0.32, 0.14), 0.3)
	hm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	halo.material_override = hm
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lt.add_child(halo)
	var bugs := GPUParticles3D.new()
	bugs.amount = 18
	bugs.lifetime = 2.8
	bugs.preprocess = 3.0
	bugs.local_coords = true
	bugs.randomness = 0.6
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(0.12, 0.2, 0.12)
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 180.0
	pm.initial_velocity_min = 0.02
	pm.initial_velocity_max = 0.07
	pm.gravity = Vector3.ZERO
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.6
	pm.turbulence_noise_scale = 1.2
	pm.turbulence_influence_min = 0.02
	pm.turbulence_influence_max = 0.06
	pm.scale_min = 0.6
	pm.scale_max = 1.2
	var ramp := Gradient.new()
	ramp.set_offset(0, 0.0)
	ramp.set_color(0, Color(1, 1, 1, 0))
	ramp.set_offset(1, 1.0)
	ramp.set_color(1, Color(1, 1, 1, 0))
	for k in 4:
		ramp.add_point(0.15 + k * 0.22, Color(1, 1, 1, 1.0 if k % 2 == 0 else 0.25))
	var gt := GradientTexture1D.new()
	gt.gradient = ramp
	pm.color_ramp = gt
	bugs.process_material = pm
	var bq := QuadMesh.new()
	bq.size = Vector2(0.07, 0.07)
	var bm := FX.glow_quad_material(Color(0.95, 1.0, 0.45), 4.0)
	bm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	bm.vertex_color_use_as_albedo = true
	bm.render_priority = 1
	bq.material = bm
	bugs.draw_pass_1 = bq
	lt.add_child(bugs)
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.88, 0.55)
	l.light_energy = 1.7
	l.omni_range = 9.0
	l.shadow_enabled = false
	lt.add_child(l)
	if is_inside_tree():
		# the light wavers as the bugs drift
		var tw := l.create_tween().set_loops()
		var rng2 := RandomNumberGenerator.new()
		rng2.seed = seed_value
		for k in 4:
			tw.tween_property(l, "light_energy", rng2.randf_range(1.35, 2.0), rng2.randf_range(0.35, 0.8)).set_trans(Tween.TRANS_SINE)


func _lantern(parent: Node3D, pos: Vector3, with_light: bool) -> void:
	var frame := ML.std(Color(0.2, 0.16, 0.12), 0.7, 0.3)
	await _breathe()
	_add_box(parent, Vector3(0.36, 0.08, 0.36), pos + Vector3(0, 0.3, 0), frame)
	await _breathe()
	_add_box(parent, Vector3(0.3, 0.45, 0.3), pos, ML.emissive(Color(1.0, 0.75, 0.4), 3.0))
	await _breathe()
	_add_box(parent, Vector3(0.36, 0.06, 0.36), pos - Vector3(0, 0.26, 0), frame)
	await _breathe()
	if with_light:
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.72, 0.42)
		l.light_energy = 1.4
		l.omni_range = 7.0
		l.position = pos
		parent.add_child(l)


func _add_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := ML.mesh_instance(ML.box(size), mat)
	mi.position = pos
	parent.add_child(mi)
	return mi


## An invisible solid box (for a group of small things that should block as one).
func _solid_box_at(parent: Node3D, size: Vector3, pos: Vector3, rot: Vector3 = Vector3.ZERO) -> void:
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	body.add_child(cs)
	body.position = pos
	body.rotation = rot
	parent.add_child(body)


## An invisible solid upright cylinder centred at `pos`.
func _solid_cyl(parent: Node3D, pos: Vector3, radius: float, height: float, rot: Vector3 = Vector3.ZERO) -> void:
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var cy := CylinderShape3D.new()
	cy.radius = radius
	cy.height = height
	cs.shape = cy
	body.add_child(cs)
	body.position = pos
	body.rotation = rot
	parent.add_child(body)


func _add_static_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := _add_box(parent, size, pos, mat)
	mi.rotation = rot
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	body.add_child(cs)
	mi.add_child(body)
	return mi


# ================================================================ ruins

func _build_ruins() -> void:
	var root := Node3D.new()
	root.name = "Ruins"
	root.position = ground_v(RUINS_C, 0.0)
	add_child(root)
	var R := RUINS_R
	var gy := func(p: Vector2) -> float:
		return ground_y(RUINS_C.x + p.x, RUINS_C.y + p.y) - root.position.y
	var stone := ML.shader_mat("res://shaders/rock.gdshader", {"moss_amount": 0.5, "stone_color": Color(0.62, 0.61, 0.56), "ruin_detail": 1.0})
	await _breathe()
	var paving := ML.shader_mat("res://shaders/rock.gdshader", {"moss_amount": 0.35, "stone_color": Color(0.6, 0.58, 0.53), "ruin_detail": 0.8, "bump_strength": 1.4})
	await _breathe()
	var blocks := ML.shader_mat("res://shaders/rock.gdshader", {"moss_amount": 0.55, "stone_color": Color(0.64, 0.63, 0.58), "masonry": 1.0, "block_size": Vector2(0.9, 0.45), "ruin_detail": 1.0, "bump_strength": 1.5})
	await _breathe()
	var wall_mat := ML.shader_mat("res://shaders/rock.gdshader", {"moss_amount": 0.6, "stone_color": Color(0.58, 0.57, 0.52), "masonry": 1.0, "block_size": Vector2(0.7, 0.36), "ruin_detail": 1.0, "bump_strength": 1.8})
	await _breathe()
	var fluted := ML.shader_mat("res://shaders/rock.gdshader", {"moss_amount": 0.5, "stone_color": Color(0.66, 0.65, 0.6), "flutes": 16.0, "drum_height": 1.1, "ruin_detail": 1.0})
	await _breathe()
	var carved := ML.shader_mat("res://shaders/rock.gdshader", {"moss_amount": 0.45, "rune_glow": 0.22, "stone_color": Color(0.6, 0.6, 0.56), "ruin_detail": 1.0, "bump_strength": 1.3})
	await _breathe()
	var ivy_mat := FL.leaf_material("shrub", 4.0, {"leaf_color": Color(0.3, 0.48, 0.2), "sway": 0.0, "flutter": 0.025})
	await _breathe()
	var gate_dir := Vector2(-1, 0)    # the broken portal stands on the west side of the ring
	var gate_p := gate_dir * (R - 4.0)

	# --- flagstones: a worn plaza, more of them missing toward the edge
	var flag_items := []
	var flag_mesh := ML.box(Vector3(1, 1, 1))
	await _breathe()
	for i in 340:
		await _breathe()
		var ang := rng.randf() * TAU
		var r := sqrt(rng.randf()) * (R - 1.0)
		var p := Vector2(cos(ang), sin(ang)) * r
		if rng.randf() < smoothstep(R * 0.55, R, r) * 0.55:
			continue
		if p.distance_to(gate_p) < 6.5:
			continue
		var s := rng.randf_range(1.1, 2.1)
		var tilt := Vector3(rng.randf_range(-0.04, 0.04), rng.randf() * PI, rng.randf_range(-0.04, 0.04))
		var b := Basis.from_euler(tilt).scaled(Vector3(s, 0.22, s * rng.randf_range(0.65, 1.0)))
		flag_items.append([Transform3D(b, Vector3(p.x, gy.call(p) + 0.02, p.y)), Color(1, 1, 1).darkened(rng.randf() * 0.25)])
	var flags := _multimesh(flag_mesh, paving, flag_items, false)
	await _breathe()
	root.add_child(flags)

	# --- the outer ring: sixteen standing stones, four of the pairs still
	# bridged by lintels, two fallen flat, and a gap where the portal stood
	var n_ring := 16
	var standing := {}
	for i in n_ring:
		await _breathe()
		var ang := float(i) / n_ring * TAU + PI / n_ring
		var p := Vector2(cos(ang), sin(ang)) * R
		if p.distance_to(gate_dir * R) < 8.0:
			continue
		var y: float = gy.call(p)
		if i == 3 or i == 11:
			# toppled: lying on the ground, half sunk, cracked in two
			for half in 2:
				var piece := _add_static_box(root, Vector3(1.6, 2.4, 1.1), Vector3(p.x, y + 0.35, p.y) + Vector3(cos(ang), 0, sin(ang)) * (1.4 + half * 2.6), carved, Vector3(PI * 0.5 + rng.randf_range(-0.1, 0.1), -ang + rng.randf_range(-0.25, 0.25), 0))
				piece.name = "Fallen%d_%d" % [i, half]
			continue
		var h := rng.randf_range(4.6, 6.4)
		if i in [1, 2, 6, 7, 13, 14]:
			h = 6.2
		var mono := _add_static_box(root, Vector3(1.7, h, 1.15), Vector3(p.x, y + h * 0.5 - 0.3, p.y), carved, Vector3(rng.randf_range(-0.04, 0.04), -ang, rng.randf_range(-0.05, 0.05)))
		mono.name = "Monolith%d" % i
		standing[i] = Vector3(p.x, y + h - 0.3, p.y)
		var ivy := ML.mesh_instance(FL.ivy(1.4, h * rng.randf_range(0.5, 0.9), 900 + i), ivy_mat, false)
		ivy.position = Vector3(0, h * 0.5 - 0.05, -0.6)
		ivy.rotation.y = PI
		mono.add_child(ivy)
	for pair in [[1, 2], [6, 7], [13, 14]]:
		await _breathe()
		if standing.has(pair[0]) and standing.has(pair[1]):
			var a: Vector3 = standing[pair[0]]
			var b: Vector3 = standing[pair[1]]
			var mid := (a + b) * 0.5 + Vector3(0, 0.45, 0)
			var span := Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z)) + 1.8
			var yaw := atan2(b.x - a.x, b.z - a.z)
			_add_static_box(root, Vector3(1.3, 0.9, span), mid, blocks, Vector3(0, yaw, 0))

	# --- broken walls between the rings: courses of blocks with ragged tops
	for w in 6:
		await _breathe()
		var a0 := float(w) / 6.0 * TAU + 0.35
		if absf(wrapf(a0 - PI, -PI, PI)) < 0.6:
			continue   # leave the portal's side open
		var arc := rng.randf_range(0.28, 0.42)
		var wr := R - 5.5
		var segs := 7
		for k in segs:
			var t := float(k) / (segs - 1)
			var ang := a0 + arc * (t - 0.5)
			var p := Vector2(cos(ang), sin(ang)) * wr
			var y: float = gy.call(p)
			var hgt := 3.2 * sin(t * PI) * rng.randf_range(0.55, 1.0) + rng.randf_range(0.4, 0.9)
			if rng.randf() < 0.2:
				hgt = rng.randf_range(0.3, 0.7)
			var seg_len := wr * arc / (segs - 1) + 0.3
			_add_static_box(root, Vector3(seg_len, hgt, 0.9), Vector3(p.x, y + hgt * 0.5 - 0.15, p.y), wall_mat, Vector3(0, -ang + PI * 0.5, 0))
			# a few blocks tumbled off the top
			if rng.randf() < 0.45:
				var fb := _add_static_box(root, Vector3(0.7, 0.36, 0.5), Vector3(p.x, 0, p.y) + Vector3(cos(ang), 0, sin(ang)) * rng.randf_range(1.0, 2.2) * (1.0 if rng.randf() < 0.5 else -1.0), blocks, Vector3(rng.randf_range(-0.3, 0.3), rng.randf() * TAU, rng.randf_range(-0.3, 0.3)))
				fb.position.y = ground_y(RUINS_C.x + fb.position.x, RUINS_C.y + fb.position.z) - root.position.y + 0.12

	# --- the inner colonnade: twelve fluted columns, some whole with
	# capitals, some snapped off, drums scattered where they fell
	var n_col := 12
	for i in n_col:
		await _breathe()
		var ang := float(i) / n_col * TAU
		var p := Vector2(cos(ang), sin(ang)) * (R * 0.55)
		if p.distance_to(gate_p) < 7.0:
			continue
		var y: float = gy.call(p)
		var whole := i % 3 == 0
		var h := 6.4 if whole else rng.randf_range(1.2, 4.2)
		_add_static_box(root, Vector3(1.7, 0.45, 1.7), Vector3(p.x, y + 0.15, p.y), blocks)
		var col := ML.mesh_instance(ML.cylinder(0.55, 0.62, h, 24), fluted)
		col.position = Vector3(p.x, y + 0.35 + h * 0.5, p.y)
		root.add_child(col)
		_solid_cyl(root, col.position, 0.62, h)
		if whole:
			var capital := ML.mesh_instance(ML.lathe([Vector2(0.0, 0.0), Vector2(0.58, 0.0), Vector2(0.78, 0.25), Vector2(0.95, 0.42), Vector2(0.95, 0.62), Vector2(0.0, 0.62)], 20), stone)
			capital.position = Vector3(p.x, y + 0.35 + h, p.y)
			root.add_child(capital)
			_add_box(root, Vector3(2.1, 0.35, 2.1), Vector3(p.x, y + 0.35 + h + 0.78, p.y), blocks)
		else:
			# a jagged break on top, and drums lying nearby
			var stub := ML.mesh_instance(ML.lumpy_blob(0.6, 1800 + i, 0.35, 8, 12, 0.6), stone)
			stub.position = Vector3(p.x, y + 0.35 + h, p.y)
			stub.scale = Vector3(0.95, 0.45, 0.95)
			root.add_child(stub)
			for k in rng.randi_range(1, 3):
				var da := rng.randf() * TAU
				var drum := ML.mesh_instance(ML.cylinder(0.55, 0.58, 1.1, 24), fluted)
				var dp := p + Vector2(cos(da), sin(da)) * rng.randf_range(1.6, 3.6)
				drum.position = Vector3(dp.x, gy.call(dp) + 0.48, dp.y)
				drum.rotation = Vector3(0, rng.randf() * TAU, PI * 0.5 + rng.randf_range(-0.15, 0.15))
				root.add_child(drum)
				ML.make_solid_convex(drum)
		if h > 2.0:
			var vine := ML.mesh_instance(FL.ivy(0.9, h * 0.8, 950 + i), ivy_mat, false)
			vine.position = Vector3(p.x, y + 0.35 + h * 0.55, p.y)
			vine.rotation.y = -ang + PI * 0.5
			vine.translate_object_local(Vector3(0, 0, 0.6))
			root.add_child(vine)

	# --- the avenue in from the south: paired column stumps and two guardian plinths
	for k in 4:
		await _breathe()
		for sg: float in [-1.0, 1.0]:
			var p := Vector2(sg * 3.4, R + 2.5 + k * 4.0)
			var y: float = gy.call(p)
			var h := rng.randf_range(0.8, 2.4)
			_add_static_box(root, Vector3(1.2, 0.3, 1.2), Vector3(p.x, y + 0.1, p.y), blocks)
			var c := ML.mesh_instance(ML.cylinder(0.42, 0.48, h, 20), fluted)
			c.position = Vector3(p.x, y + 0.25 + h * 0.5, p.y)
			root.add_child(c)
			_solid_cyl(root, c.position, 0.48, h)

	# --- the stepped altar at the heart
	_add_static_box(root, Vector3(9.0, 0.5, 9.0), Vector3(0, 0.25, 0), blocks)
	await _breathe()
	_add_static_box(root, Vector3(6.6, 0.5, 6.6), Vector3(0, 0.75, 0), blocks)
	await _breathe()
	_add_static_box(root, Vector3(4.4, 0.5, 4.4), Vector3(0, 1.25, 0), blocks)
	await _breathe()
	_add_static_box(root, Vector3(2.2, 1.0, 1.4), Vector3(0, 2.0, 0), carved)
	await _breathe()
	for k in 4:
		await _breathe()
		var ang := float(k) / 4.0 * TAU + PI * 0.25
		var cp := Vector2(cos(ang), sin(ang)) * 5.6
		_add_static_box(root, Vector3(0.9, 1.6, 0.9), Vector3(cp.x, 0.8, cp.y), carved, Vector3(0, -ang, 0))
		var bowl := ML.mesh_instance(ML.lathe([Vector2(0.0, 0.0), Vector2(0.35, 0.0), Vector2(0.62, 0.25), Vector2(0.66, 0.4), Vector2(0.5, 0.42), Vector2(0.0, 0.2)], 16), stone)
		bowl.position = Vector3(cp.x, 1.6, cp.y)
		root.add_child(bowl)

	# --- rubble everywhere: loose blocks and broken stone
	var rubble_items := [[], []]
	var rub_meshes: Array[Mesh] = [ML.box(Vector3(1, 1, 1)), ML.lumpy_blob(0.5, 1900, 0.3, 8, 12, 0.7)]
	await _breathe()
	for i in 150:
		await _breathe()
		var ang := rng.randf() * TAU
		var r := rng.randf_range(4.0, R + 5.0)
		var p := Vector2(cos(ang), sin(ang)) * r
		if p.distance_to(gate_p) < 7.0 or absf(p.x) < 4.5 and p.y > R - 2.0:
			continue
		var s := rng.randf_range(0.25, 0.7)
		var v := i % 2
		var b := Basis.from_euler(Vector3(rng.randf_range(-0.4, 0.4), rng.randf() * TAU, rng.randf_range(-0.4, 0.4))).scaled(Vector3(s * rng.randf_range(1.0, 1.8), s * 0.7, s))
		rubble_items[v].append([Transform3D(b, Vector3(p.x, gy.call(p) + s * 0.2, p.y)), Color(1, 1, 1).darkened(rng.randf() * 0.3)])
	for v in 2:
		await _breathe()
		root.add_child(_multimesh(rub_meshes[v], stone, rubble_items[v], true))

	# the broken portal to the Floating Highlands: a heap of its own pieces,
	# west side of the ring, facing the altar
	gate = RuinedPortal.new()
	gate.position = Vector3(gate_p.x, gy.call(gate_p), gate_p.y)
	gate.rotation.y = atan2(-gate_p.x, -gate_p.y)
	gate.ground_fn = func(lx: float, lz: float) -> float:
		var wp: Vector3 = gate.to_global(Vector3(lx, 0, lz))
		return gate.to_local(Vector3(wp.x, ground_y(wp.x, wp.z), wp.z)).y
	root.add_child(gate)

	# the cracked wall: a rock mound north of the ruins with a sealed vault
	var wall := CrackedWall.new()
	var wp := RUINS_C + Vector2(-9, -36)
	wall.position = ground_v(wp, 0.0)
	wall.rotation.y = atan2(RUINS_C.x - wp.x, RUINS_C.y - wp.y)
	add_child(wall)


# ================================================================ clouds

func _build_clouds() -> void:
	_cloud_mat = ML.shader_mat("res://shaders/cloud.gdshader")
	await _breathe()
	var cloud_mat := _cloud_mat
	var blob := ML.lumpy_blob(1.0, 901, 0.2, 14, 20, 0.6)
	await _breathe()
	var items := []
	# the title-screen camera looks from MENU_EYE toward MENU_AIM: keep a
	# clear window through the cloud layer along that line
	var eye := Vector3(70.0, 140.0, 170.0)
	var aim := Vector3(-30.0, 116.0, -120.0)
	var placed := 0
	var tries := 0
	while placed < 70 and tries < 400:
		await _breathe()
		tries += 1
		var center := Vector3(rng.randf_range(-320, 320), rng.randf_range(92.0, 112.0), rng.randf_range(-320, 320))
		var to := Vector2(center.x - eye.x, center.z - eye.z)
		var dir := Vector2(aim.x - eye.x, aim.z - eye.z).normalized()
		var along := to.dot(dir)
		var off_line := absf(to.dot(Vector2(-dir.y, dir.x)))
		if along > -20.0 and along < 340.0 and off_line < 45.0 + along * 0.35:
			continue
		placed += 1
		var size := rng.randf_range(10.0, 26.0)
		for k in rng.randi_range(3, 6):
			var off := Vector3(rng.randf_range(-1.2, 1.2), rng.randf_range(-0.2, 0.3), rng.randf_range(-0.8, 0.8)) * size
			var s := size * rng.randf_range(0.5, 0.9)
			items.append([Transform3D(Basis().scaled(Vector3(s * 1.4, s * 0.55, s)), center + off), Color(1, 1, 1)])
	var mmi := _multimesh(blob, cloud_mat, items, false)
	await _breathe()
	mmi.name = "Clouds"
	add_child(mmi)


## The title screen sits high above the forest: thin the haze and the cloud
## layer so the view reads clearly, then blend back to ground-level fog as
## the camera falls in.
func set_menu_view(on: bool, time: float = 0.0) -> void:
	if env == null:
		return
	var fog := 0.00035 if on else 0.0016
	var aerial := 0.12 if on else 0.3
	var cloud_alpha := 0.6 if on else 0.85
	if time <= 0.0:
		env.fog_density = fog
		env.fog_aerial_perspective = aerial
		if _cloud_mat != null:
			_cloud_mat.set_shader_parameter("opacity", cloud_alpha)
		return
	var tw := create_tween().set_parallel(true)
	tw.tween_property(env, "fog_density", fog, time)
	tw.tween_property(env, "fog_aerial_perspective", aerial, time)
	if _cloud_mat != null:
		tw.tween_method(func(v: float) -> void: _cloud_mat.set_shader_parameter("opacity", v), 0.6 if not on else 0.85, cloud_alpha, time)


# ================================================================ particles

func _build_particles() -> void:
	# fireflies and drifting light motes at the main landmarks
	var spots := [
		[SPAWN, 30.0, Color(1.0, 0.95, 0.55)],
		[POND_C, 22.0, Color(0.6, 1.0, 0.85)],
		[RUINS_C, 24.0, Color(0.55, 0.85, 1.0)],
		[ECHO_C, 18.0, Color(1.0, 0.9, 0.6)],
		[TREE_C, 30.0, Color(1.0, 0.85, 0.5)],
		[Vector2(21, 75), 30.0, Color(1.0, 0.95, 0.6)],
		[Vector2(-40, -91), 24.0, Color(0.8, 1.0, 0.7)],
		[SOUTH_C, 26.0, Color(1.0, 0.85, 0.55)],
		[GLADE_C, 22.0, Color(0.7, 1.0, 0.85)],
		[HOLLOW_C, 22.0, Color(0.5, 0.95, 1.0)],
		[THICKET_C, 20.0, Color(0.8, 0.6, 1.0)],
		[MEADOW_C, 24.0, Color(1.0, 0.8, 0.5)],
	]
	for s in spots:
		await _breathe()
		add_child(_fireflies(ground_v(s[0], 2.5), s[1], s[2], 50))


func _fireflies(pos: Vector3, extent: float, color: Color, amount: int) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = 7.0
	p.position = pos
	p.preprocess = 7.0
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(extent, 2.5, extent)
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 180.0
	pm.initial_velocity_min = 0.1
	pm.initial_velocity_max = 0.4
	pm.gravity = Vector3.ZERO
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 1.2
	pm.turbulence_noise_scale = 4.0
	pm.turbulence_influence_min = 0.05
	pm.turbulence_influence_max = 0.15
	pm.scale_min = 0.6
	pm.scale_max = 1.2
	pm.color_ramp = _fade_ramp(color)
	p.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(0.16, 0.16)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.vertex_color_use_as_albedo = true
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_texture = _soft_dot_texture()
	m.albedo_color = Color(1.0, 1.0, 1.0, 0.75)
	quad.material = m
	p.draw_pass_1 = quad
	p.visibility_aabb = AABB(Vector3(-extent - 5, -5, -extent - 5), Vector3(extent * 2 + 10, 12, extent * 2 + 10))
	return p


# ================================================================ boundaries

func _build_boundaries() -> void:
	var body := StaticBody3D.new()
	body.name = "Boundaries"
	add_child(body)
	for side in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
		await _breathe()
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(4, 200, HALF * 2.0) if side.x != 0 else Vector3(HALF * 2.0, 200, 4)
		cs.shape = bs
		cs.position = side * 298.0 + Vector3(0, 50, 0)
		body.add_child(cs)


# ================================================================ gameplay landmarks

func _build_gameplay() -> void:
	# --- the monument where the full scale is played
	monument = ScaleMonument.new()
	monument.position = ground_v(MONUMENT_C, 0.0)
	add_child(monument)
	monument.scale_completed.connect(restore)

	# --- note D: the bell knoll. The buds here sleep until the bell is rung;
	# then they answer to C, but each stays open for only a few seconds.
	# Climb the spiral of them around a tall boulder, blooming the next one
	# from on top of the last.
	var bell := NoteBell.new()
	bell.position = ground_v(BELL_C, 0.0)
	bell.rotation.y = deg_to_rad(-90.0)
	add_child(bell)
	var boulder_c := BELL_C + Vector2(8.0, -4.0)
	var boulder_g := ground_y(boulder_c.x, boulder_c.y)
	var boulder_top := _rock_pillar(boulder_c, boulder_g + 8.3, 2.2)
	await _breathe()
	var knoll_a0 := atan2(0.89, 0.45)   # the first bud stands clear of the bell arch
	for k in 4:
		await _breathe()
		var a := knoll_a0 - deg_to_rad(76.0) * k
		var bp := boulder_c + Vector2(cos(a), sin(a)) * 5.3
		var f := _flower_abs(0, bp, boulder_g + 1.75 * (k + 1))
		f.set("asleep", true)
		f.set("asleep_text", "This bud is fast asleep. The bell nearby might wake it.")
		f.set("wilt_time", 9.0)
		f.set("hear_range", 11.0)
	_note(1, boulder_top + Vector3(0, 1.4, 0), false)
	await _breathe()
	await _signpost(ground_v(BELL_C + Vector2(-3.0, 6.5), 0.0), "The knoll's buds sleep until the bell rings.\nThey close again quickly - and only hear a note played close by.")
	await _breathe()

	# --- note E: the Echo Tree across the stone bridge
	await _build_bridge()
	await _breathe()
	var echo := EchoTree.new()
	echo.position = ground_v(ECHO_C, -0.2)
	echo.ground_fn = ground_y
	echo.rotation.y = PI * 0.5   # the singing hollow faces the bridge
	add_child(echo)
	echo.reward_note = _note(2, ground_v(ECHO_C + Vector2(3.5, 2.0), 1.6), true)
	await _breathe()

	# --- note F: the Silent Grove. Light three firefly lanterns (C, D, E).
	grove_fog = FogMaterial.new()
	grove_fog.density = 0.32
	grove_fog.albedo = Color(0.12, 0.1, 0.18)
	grove_fog.height_falloff = 0.25
	grove_fog.edge_fade = 0.4
	var fog := FogVolume.new()
	fog.size = Vector3(48, 14, 48)
	fog.material = grove_fog
	fog.position = ground_v(GROVE_C, 4.0)
	add_child(fog)
	var grove_reward = _note(3, ground_v(GROVE_C, 1.6), true)
	await _breathe()
	# five lanterns hidden around the grove, two of them up on rock stumps.
	# Each holds its fireflies for only a short while; all five must glow at
	# once. Their notes can only be read from close by in the fog.
	var lantern_specs := [
		[2, Vector2(10.0, 3.5), 0.0],
		[0, Vector2(-3.5, 12.5), 0.0],
		[1, Vector2(-12.5, -2.0), 3.2],
		[2, Vector2(2.0, -13.0), 5.6],
		[0, Vector2(13.0, -8.5), 0.0],
	]
	for spec in lantern_specs:
		await _breathe()
		var lp := _away_from_trees(GROVE_C + (spec[1] as Vector2), 2.4)
		var base := ground_v(lp, 0.0)
		var lift: float = spec[2]
		if lift > 0.0:
			base = _rock_pillar(lp, base.y + lift, 0.95) - Vector3(0, 0.1, 0)
		var lantern := FireflyLantern.new()
		lantern.required_note = int(spec[0])
		lantern.lit_time = 20.0
		lantern.label_range = 11.0
		lantern.position = base
		add_child(lantern)
		_grove_lanterns.append(lantern)
		lantern.lit.connect(_on_grove_lantern_changed.bind(grove_reward, true))
		lantern.dimmed.connect(_on_grove_lantern_changed.bind(grove_reward, false))
	await _signpost(ground_v(GROVE_C + Vector2(-4.0, 17.5), 0.0), "Silent Grove\nFireflies never stay long in this fog.\nWake every lantern before the first goes dark.")
	await _breathe()

	# --- note G: the ruins' trial. Quiet the Thornlings, then the creatures
	# that stir after them, then the Thorn Warden itself.
	_ruins_reward = _note(4, ground_v(RUINS_C, 3.6), true)
	await _breathe()
	for i in 4:
		await _breathe()
		var ang := float(i) / 4.0 * TAU + 0.5
		var t := Thornling.new()
		t.position = ground_v(RUINS_C + Vector2(cos(ang), sin(ang)) * 9.0, 1.0)
		t.home = t.position
		add_child(t)
		_ruins_thornlings.append(t)
		t.calmed.connect(_on_ruins_foe_quiet)
	# a few more wandering Thornlings along the paths, in the grove and out in the wider forest
	for sp in [Vector2(45, 30), Vector2(-30, 36), Vector2(90, -30), Vector2(96, -66), Vector2(-93, -75),
			Vector2(-90, 210), Vector2(144, 210), Vector2(240, -30), Vector2(-240, 45), Vector2(60, 240),
			Vector2(-30, 110), Vector2(70, 80), Vector2(-160, 90), Vector2(200, 60), Vector2(-60, -150),
			Vector2(150, -120), Vector2(-250, -60), Vector2(250, 220)]:
		var t := Thornling.new()
		t.position = ground_v(sp, 1.0)
		t.home = t.position
		add_child(t)

	await _build_outer_lands()
	await _breathe()

	# --- note A: across the great pond to the high island under the falls.
	# A long, climbing route of stepping stones: cracked ones that sink when
	# stood on, mossy ones that bob under with the swell, drifting ones that
	# wander across the water, and sunken song stones that rise only while C
	# rings over them. One mossy islet halfway is solid ground - the only
	# place the wind gathers again - and the island is too high to reach
	# without it, so keep it for the last leap.
	# [kind, pond-local position, top height, phase, extra]
	var stone_specs := [
		["sink", Vector2(0.0, 20.8), 0.8, 0.0, null],
		["bob", Vector2(3.2, 17.4), 0.5, 0.0, null],
		["drift", Vector2(1.4, 13.6), 0.7, 0.0, Vector3(-5.6, 0, 0)],
		["sink", Vector2(-6.0, 10.2), 1.1, 0.0, null],
		["song", Vector2(-3.4, 6.6), 1.0, 0.0, null],
		["bob", Vector2(0.4, 3.6), 0.6, 1.8, null],
		# (the islet sits at (4.6, 0.0))
		["drift", Vector2(8.2, -3.2), 1.3, 1.2, Vector3(-4.2, 0, -2.0)],
		["sink", Vector2(1.0, -7.2), 1.6, 0.0, null],
		["song", Vector2(-3.0, -9.6), 1.9, 0.0, null],
		["bob", Vector2(-1.0, -13.4), 1.9, 2.4, null],
		["sink", Vector2(3.0, -16.4), 2.4, 0.0, null],
	]
	for spec in stone_specs:
		await _breathe()
		var ps := PondStone.new()
		ps.kind = spec[0]
		ps.radius = 1.05
		ps.top_y = WATER_Y + float(spec[2])
		ps.phase = float(spec[3])
		ps.amplitude = float(spec[2]) + 0.85
		match ps.kind:
			"bob":
				ps.period = 3.9
			"drift":
				ps.drift = spec[4]
				ps.period = 6.5
			"sink":
				ps.grace = 0.32
				ps.sink_speed = 1.15
				ps.sink_depth = float(spec[2]) + 1.6
			"song":
				ps.song_time = 5.0
		var sp2 := POND_C + (spec[1] as Vector2)
		ps.position = Vector3(sp2.x, ps.top_y, sp2.y)
		add_child(ps)
	# the islet halfway: solid, mossy ground with a lone lantern
	var islet_c := POND_C + Vector2(4.6, 0.0)
	var islet_top := _rock_pillar(islet_c, WATER_Y + 1.3, 1.7, true)
	await _breathe()
	await _lantern(self, islet_top + Vector3(0.9, 0.27, 0.6), true)
	await _breathe()
	var island_c := POND_C - (POND_C - PLATEAU_C).normalized() * 16.0
	var island_top := _rock_pillar(island_c, WATER_Y + 6.4, 2.0, true)
	await _breathe()
	_note(5, island_top + Vector3(0, 1.4, 0), false)
	await _breathe()
	var sign_pos := ground_v(POND_C + Vector2(3.5, 25.5), 0.0)
	await _signpost(sign_pos, "The Great Pond\nCracked stones sink beneath you. Mossy ones ride the swell. Some stones drift.\nGlowing rings hide sunken song stones: play C over one to raise it - it won't stay up long.\nThe wind only gathers on solid ground (the islet halfway too). Save it for the last leap.\n[Q] / [R] in mid-air: Wind Platform")
	await _breathe()

	# --- note B: the spire. Five buds spiral up its side, one for each note
	# from D to A. Each opens only if the bud just below it is open, hears
	# only a note played close by, and soon closes again.
	var spire_g := ground_y(SPIRE_C.x, SPIRE_C.y)
	var spire_top := _rock_pillar(SPIRE_C, spire_g + 11.6, 1.9)
	await _breathe()
	var spire_a0 := atan2(0.8, -0.6)
	var notes_needed := [1, 2, 3, 4, 5]
	for k in 5:
		await _breathe()
		var a := spire_a0 + deg_to_rad(68.0) * k
		var fp := SPIRE_C + Vector2(cos(a), sin(a)) * 5.1
		var f := _flower_abs(notes_needed[k], fp, spire_g + 1.9 + 1.95 * k)
		f.set("wilt_time", 11.0)
		f.set("hear_range", 8.0)
		f.set("guard", _spire_guard)
		_spire_flowers.append(f)
	_note(6, spire_top + Vector3(0, 1.4, 0), false)
	await _breathe()
	await _signpost(ground_v(SPIRE_C + Vector2(-0.6, 0.8) * 11.0 + Vector2(0.8, 0.6) * 4.0, 0.0), "The spire's buds rise with the scale: D, E, F, G, A.\nEach opens only above an open bud - out of order, the melody falls apart.")
	await _breathe()

	# decorative giant buds that bloom when the forest is restored
	for i in 40:
		await _breathe()
		var p := Vector2(rng.randf_range(-150, 150), rng.randf_range(-150, 150))
		if not _is_open_spot(p, 0.0):
			continue
		var f := BloomFlower.new()
		f.note = rng.randi() % 7
		f.decorative = true
		f.platform_height = rng.randf_range(1.0, 2.2)
		f.position = ground_v(p, 0.0)
		add_child(f)
		deco_flowers.append(f)


# ---------------------------------------------------------------- the outer lands
# Three wilder places opened up when the forest was widened, each home to
# a new kind of creature, plus a quiet meadow on the stream's lower reach.

func _build_outer_lands() -> void:
	# --- the Mosslight Hollow: giant glowing toadstools and Hollowcaps
	var cap_mat := CK.mat("cap", Color(0.3, 0.36, 0.5))
	await _breathe()
	var stem_mat := CK.mat("cap", Color(0.82, 0.8, 0.74))
	await _breathe()
	var glow_spot := CK.glow(Color(0.45, 0.9, 1.0), 2.2)
	await _breathe()
	for k in 7:
		await _breathe()
		var ang := float(k) / 7.0 * TAU + 0.3
		var r := rng.randf_range(10.0, 16.0)
		var p := HOLLOW_C + Vector2(cos(ang), sin(ang)) * r
		await _giant_toadstool(ground_v(p, -0.1), rng.randf_range(2.2, 4.6), cap_mat, stem_mat, glow_spot)
	var hollow_light := OmniLight3D.new()
	hollow_light.light_color = Color(0.5, 0.9, 1.0)
	hollow_light.light_energy = 1.2
	hollow_light.omni_range = 22.0
	hollow_light.position = ground_v(HOLLOW_C, 6.0)
	add_child(hollow_light)
	for k in 4:
		await _breathe()
		var ang := float(k) / 4.0 * TAU + 0.8
		var h := Hollowcap.new()
		h.position = ground_v(HOLLOW_C + Vector2(cos(ang), sin(ang)) * rng.randf_range(4.0, 8.0), 0.6)
		h.home = h.position
		add_child(h)
	await _signpost(ground_v(Vector2(177, -138), 0.0), "Mosslight Hollow\nThe toadstools here sulk and puff spores.\nPop the spores with a note, and play each cap its combo.")
	await _breathe()

	# --- the Bramble Heath: open ground, thorn thickets, and Bramble Beetles
	var thorn_mat := CK.mat("bark", Color(0.26, 0.15, 0.2))
	await _breathe()
	var thorn_tip := CK.mat("chitin", Color(0.4, 0.12, 0.25))
	await _breathe()
	for k in 9:
		await _breathe()
		var ang := float(k) / 9.0 * TAU + 0.15
		var p := HEATH_C + Vector2(cos(ang), sin(ang)) * rng.randf_range(20.0, 27.0)
		await _bramble_thicket(ground_v(p, -0.1), rng.randf_range(1.4, 2.6), thorn_mat, thorn_tip)
	for k in 3:
		await _breathe()
		var ang := float(k) / 3.0 * TAU + 0.5
		var b := BrambleBeetle.new()
		b.position = ground_v(HEATH_C + Vector2(cos(ang), sin(ang)) * 9.0, 0.8)
		b.home = b.position
		add_child(b)
	# a few standing stones to lure a charging beetle into
	for k in 4:
		await _breathe()
		var ang := float(k) / 4.0 * TAU + 1.1
		var c := HEATH_C + Vector2(cos(ang), sin(ang)) * 14.0
		var stone := ML.mesh_instance(ML.lumpy_blob(1.0, 2600 + k, 0.18, 14, 22, 1.0), ML.rock_mat(0.5))
		stone.scale = Vector3(0.75, 1.5, 0.55)
		stone.position = ground_v(c, 0.9)
		stone.rotation = Vector3(rng.randf_range(-0.08, 0.08), rng.randf() * TAU, rng.randf_range(-0.08, 0.08))
		add_child(stone)
		var sb := StaticBody3D.new()
		var scs := CollisionShape3D.new()
		var sbox := BoxShape3D.new()
		sbox.size = Vector3(1.3, 2.8, 0.95)
		scs.shape = sbox
		sb.add_child(scs)
		sb.position = stone.position
		sb.rotation = stone.rotation
		add_child(sb)
	await _signpost(ground_v(Vector2(174, 105), 0.0), "Bramble Heath\nBeetles charge in straight lines. Their heads are armoured -\nstep aside, or let one butt into a standing stone.")
	await _breathe()

	# --- the Dusk Thicket: violet haze, dark pines and Gloom Moths
	var dusk := FogMaterial.new()
	dusk.density = 0.08
	dusk.albedo = Color(0.22, 0.14, 0.3)
	dusk.emission = Color(0.06, 0.02, 0.1)
	dusk.height_falloff = 0.2
	dusk.edge_fade = 0.5
	var fog := FogVolume.new()
	fog.size = Vector3(46, 12, 46)
	fog.material = dusk
	fog.position = ground_v(THICKET_C, 4.0)
	add_child(fog)
	for k in 4:
		await _breathe()
		var ang := float(k) / 4.0 * TAU + 0.2
		var m := GloomMoth.new()
		m.position = ground_v(THICKET_C + Vector2(cos(ang), sin(ang)) * rng.randf_range(4.0, 9.0), 3.0)
		m.home = ground_v(THICKET_C + Vector2(cos(ang), sin(ang)) * rng.randf_range(4.0, 9.0), 0.0)
		add_child(m)
	await _signpost(ground_v(Vector2(-177, -156), 0.0), "Dusk Thicket\nThe moths flit and dodge.\nKeep your nerve and play their combos to the end.")
	await _breathe()

	# --- the Sunset Meadow: a calm spot by the lower stream, with a beetle and a moth that wander in
	var mb := BrambleBeetle.new()
	mb.position = ground_v(MEADOW_C + Vector2(10, -6), 0.8)
	mb.home = mb.position
	add_child(mb)
	var mm := GloomMoth.new()
	mm.position = ground_v(MEADOW_C + Vector2(-8, 8), 3.0)
	mm.home = ground_v(MEADOW_C + Vector2(-8, 8), 0.0)
	add_child(mm)
	var mh := Hollowcap.new()
	mh.position = ground_v(MEADOW_C + Vector2(6, 9), 0.6)
	mh.home = mh.position
	add_child(mh)
	var mt := Thornling.new()
	mt.position = ground_v(MEADOW_C + Vector2(-9, -6), 1.0)
	mt.home = mt.position
	add_child(mt)
	await _signpost(ground_v(Vector2(-138, 192), 0.0), "Sunset Meadow\nThe stream runs on to the edge of the world from here.")
	await _breathe()

	await _build_new_lands()
	await _breathe()


# ---------------------------------------------------------------- the newest lands
# Opened when the forest grew again: a fern glade beyond the ruins, a knoll
# with a ring of singing stones, and fields of lantern flowers in the south.

func _build_new_lands() -> void:
	# --- Fernwhisper Glade: green haze, rune-carved boulders, moths and Thornlings
	var haze := FogMaterial.new()
	haze.density = 0.05
	haze.albedo = Color(0.5, 0.75, 0.55)
	haze.emission = Color(0.02, 0.06, 0.03)
	haze.height_falloff = 0.3
	haze.edge_fade = 0.5
	var fog := FogVolume.new()
	fog.size = Vector3(44, 10, 44)
	fog.material = haze
	fog.position = ground_v(GLADE_C, 3.0)
	add_child(fog)
	var rune_rock := ML.shader_mat("res://shaders/rock.gdshader", {"moss_amount": 0.7, "rune_glow": 0.5, "rune_color": Color(0.5, 1.0, 0.7), "stone_color": Color(0.5, 0.52, 0.48), "ruin_detail": 1.0})
	await _breathe()
	for k in 6:
		await _breathe()
		var ang := float(k) / 6.0 * TAU + 0.4
		var c := GLADE_C + Vector2(cos(ang), sin(ang)) * rng.randf_range(9.0, 13.0)
		var b := ML.mesh_instance(ML.lumpy_blob(1.0, 3100 + k, 0.2, 12, 18, 0.9), rune_rock)
		var s := rng.randf_range(1.2, 2.0)
		b.scale = Vector3(s, s * 1.3, s)
		b.position = ground_v(c, s * 0.5)
		b.rotation.y = rng.randf() * TAU
		add_child(b)
		ML.make_solid_convex(b)
	var glade_light := OmniLight3D.new()
	glade_light.light_color = Color(0.55, 1.0, 0.7)
	glade_light.light_energy = 0.9
	glade_light.omni_range = 20.0
	glade_light.position = ground_v(GLADE_C, 5.0)
	add_child(glade_light)
	for k in 3:
		await _breathe()
		var ang := float(k) / 3.0 * TAU + 0.9
		var m := GloomMoth.new()
		m.position = ground_v(GLADE_C + Vector2(cos(ang), sin(ang)) * 6.0, 3.0)
		m.home = ground_v(GLADE_C + Vector2(cos(ang), sin(ang)) * 6.0, 0.0)
		add_child(m)
	for k in 2:
		await _breathe()
		var t := Thornling.new()
		t.position = ground_v(GLADE_C + Vector2(-8.0 + 16.0 * k, 7.0), 1.0)
		t.home = t.position
		add_child(t)
	await _signpost(ground_v(GLADE_C + Vector2(18, -6), 0.0), "Fernwhisper Glade\nThe old stones here still hum with the forest's runes.\nMoths and Thornlings guard the ferns.")
	await _breathe()

	# --- Starwatch Knoll: a ring of seven singing stones, each in its note's colour
	var knoll_c := ground_v(KNOLL_C, 0.0)
	for k in 7:
		await _breathe()
		var ang := float(k) / 7.0 * TAU
		var c := KNOLL_C + Vector2(cos(ang), sin(ang)) * 8.5
		var glow_stone := ML.shader_mat("res://shaders/rock.gdshader", {"moss_amount": 0.45, "rune_glow": 0.8, "rune_color": GameState.NOTE_COLORS[k], "stone_color": Color(0.6, 0.6, 0.57), "ruin_detail": 1.0})
		var h := 2.6 + 0.35 * k
		_add_static_box(self, Vector3(1.1, h, 0.8), ground_v(c, h * 0.5 - 0.3), glow_stone, Vector3(0, -ang, rng.randf_range(-0.05, 0.05)))
	var star_light := OmniLight3D.new()
	star_light.light_color = Color(0.8, 0.85, 1.0)
	star_light.light_energy = 0.8
	star_light.omni_range = 16.0
	star_light.position = knoll_c + Vector3(0, 6, 0)
	add_child(star_light)
	for k in 2:
		await _breathe()
		var b := BrambleBeetle.new()
		b.position = ground_v(KNOLL_C + Vector2(-14.0 + 28.0 * k, 12.0), 0.8)
		b.home = b.position
		add_child(b)
	await _signpost(ground_v(KNOLL_C + Vector2(-10, 13), 0.0), "Starwatch Knoll\nSeven stones, seven notes.\nOn clear nights the stars hum the scale back to them.")
	await _breathe()

	# --- the Lantern Fields: lamp posts in a loop, lantern flowers and Hollowcaps
	for k in 6:
		await _breathe()
		var ang := float(k) / 6.0 * TAU + 0.25
		var c := SOUTH_C + Vector2(cos(ang), sin(ang)) * 17.0
		_lamp_post(c, (SOUTH_C - c).normalized(), 700 + k)
	var cap_mat := CK.mat("cap", Color(0.62, 0.38, 0.28))
	await _breathe()
	var stem_mat := CK.mat("cap", Color(0.86, 0.82, 0.74))
	await _breathe()
	var glow_spot := CK.glow(Color(1.0, 0.8, 0.45), 2.0)
	await _breathe()
	for k in 5:
		await _breathe()
		var ang := float(k) / 5.0 * TAU + 0.7
		await _giant_toadstool(ground_v(SOUTH_C + Vector2(cos(ang), sin(ang)) * rng.randf_range(24.0, 30.0), -0.1), rng.randf_range(2.6, 4.2), cap_mat, stem_mat, glow_spot)
	for k in 4:
		await _breathe()
		var ang := float(k) / 4.0 * TAU + 0.4
		var h := Hollowcap.new()
		h.position = ground_v(SOUTH_C + Vector2(cos(ang), sin(ang)) * 9.0, 0.6)
		h.home = h.position
		add_child(h)
	for k in 2:
		await _breathe()
		var t := Thornling.new()
		t.position = ground_v(SOUTH_C + Vector2(-6.0 + 12.0 * k, -12.0), 1.0)
		t.home = t.position
		add_child(t)
	# the hidden doorway (no signpost: it's a secret)
	var sg = SecretGrotto.new()
	sg.door_c = SECRET_C
	sg.facing = (PLATEAU_C - SECRET_C).normalized()
	sg.ground_fn = func(x: float, z: float) -> float: return ground_y(x, z)
	add_child(sg)
	_secret = sg
	await _signpost(ground_v(SOUTH_C + Vector2(-20, -16), 0.0), "Lantern Fields\nThe lamps were lit for travellers long ago.\nThe Hollowcaps have taken the fields since.")
	await _breathe()


## A giant toadstool: a pale stem, a wide domed cap and glowing spots.
func _giant_toadstool(pos: Vector3, height: float, cap_mat: Material, stem_mat: Material, spot_mat: Material) -> void:
	var root := Node3D.new()
	root.position = pos
	root.rotation = Vector3(rng.randf_range(-0.08, 0.08), rng.randf() * TAU, rng.randf_range(-0.08, 0.08))
	add_child(root)
	var w := height * 0.16
	root.add_child(ML.mesh_instance(ML.lathe([Vector2(0.0, 0.0), Vector2(w * 1.5, 0.0), Vector2(w * 1.2, height * 0.12), Vector2(w, height * 0.5), Vector2(w * 0.85, height * 0.95), Vector2(0.0, height)], 24), stem_mat))
	await _breathe()
	var cr := height * 0.55
	var cap := ML.mesh_instance(ML.lathe([Vector2(0.0, -0.02), Vector2(cr * 0.9, -0.08 * cr), Vector2(cr, 0.0), Vector2(cr * 0.92, 0.18 * cr), Vector2(cr * 0.62, 0.42 * cr), Vector2(cr * 0.3, 0.55 * cr), Vector2(0.0, 0.58 * cr)], 32), cap_mat)
	await _breathe()
	cap.position = Vector3(0, height * 0.9, 0)
	root.add_child(cap)
	ML.make_solid_convex(cap)
	await _breathe()
	var spot := CK.ellipsoid(1.0, 0.2, 1.0, 6, 12)
	await _breathe()
	for k in 9:
		await _breathe()
		var a := rng.randf() * TAU
		var r := rng.randf_range(0.15, 0.8) * cr
		var y := 0.58 * cr * (1.0 - pow(r / cr, 2.0)) + 0.01
		var sm := ML.mesh_instance(spot, spot_mat, false)
		var sz := rng.randf_range(0.07, 0.13) * cr
		sm.basis = Basis(Quaternion(Vector3.UP, Vector3(cos(a) * r / cr, 1.2, sin(a) * r / cr).normalized())).scaled(Vector3(sz, sz, sz))
		sm.position = cap.position + Vector3(cos(a) * r, y, sin(a) * r)
		root.add_child(sm)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = w * 1.2
	cyl.height = height
	cs.shape = cyl
	cs.position = Vector3(0, height * 0.5, 0)
	body.add_child(cs)
	root.add_child(body)


## A tangle of thorny brambles arching out of the ground.
func _bramble_thicket(pos: Vector3, size: float, mat: Material, tip_mat: Material) -> void:
	var vines := FL.Buf.new()
	var thorns := FL.Buf.new()
	for k in 9:
		await _breathe()
		var a := rng.randf() * TAU
		var d := Vector3(cos(a), 0, sin(a))
		var pts := CK.curve(d * rng.randf_range(0.0, 0.4) * size, d + Vector3(0, rng.randf_range(1.2, 2.2), 0), size * rng.randf_range(0.8, 1.3), d * size * 0.9 + Vector3(0, -size * 1.3, 0), 9)
		var r := rng.randf_range(0.03, 0.05) * size
		CK.tube_into(vines, pts, CK.taper(pts.size(), r, r * 0.4), 7)
		for i in range(1, pts.size() - 1, 2):
			var along := (pts[i + 1] - pts[i - 1]).normalized()
			var out := along.cross(Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1))).normalized()
			CK.thorn_into(thorns, pts[i], out, 0.12 * size, r * 0.8, along * 0.03, 3)
	var root := Node3D.new()
	root.position = pos
	add_child(root)
	root.add_child(ML.mesh_instance(vines.to_mesh(), mat))
	await _breathe()
	root.add_child(ML.mesh_instance(thorns.to_mesh(), tip_mat))
	await _breathe()
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = size * 0.75
	cs.shape = sph
	cs.position = Vector3(0, size * 0.3, 0)
	body.add_child(cs)
	root.add_child(body)


func _note(index: int, pos: Vector3, hidden: bool):
	var n := LostNote.new()
	n.note = index
	n.start_hidden = hidden
	n.position = pos
	add_child(n)
	return n


## A bloom flower whose platform top ends up at the absolute height `top_y`.
func _flower_abs(note_index: int, p: Vector2, top_y: float) -> Node3D:
	return _flower(note_index, p, top_y - ground_y(p.x, p.y))


func _flower(note_index: int, p: Vector2, height: float) -> Node3D:
	var f := BloomFlower.new()
	f.note = note_index
	f.platform_height = height
	f.position = ground_v(p, -0.05)
	add_child(f)
	return f


## A tall mossy rock pillar with a flat top at `top_y`; returns the top centre.
func _rock_pillar(c: Vector2, top_y: float, radius: float, in_water: bool = false) -> Vector3:
	var bottom := ground_y(c.x, c.y) - 1.5
	if in_water:
		bottom = -4.5
	var h := top_y - bottom
	var root := Node3D.new()
	root.position = Vector3(c.x, bottom, c.y)
	add_child(root)
	var mat := ML.rock_mat(0.65)
	var mi := ML.mesh_instance(ML.trunk(h, radius * 1.05, radius * 0.95, Vector2(0.0, 0.0), int(c.x * 7.0 + c.y), 12, 6), mat)
	root.add_child(mi)
	# flat mossy cap
	var cap := ML.mesh_instance(ML.cylinder(radius * 0.97, radius * 1.02, 0.3, 16), ML.std(Color(0.33, 0.5, 0.2), 0.95))
	cap.position = Vector3(0, h - 0.05, 0)
	root.add_child(cap)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = radius
	cyl.height = h
	cs.shape = cyl
	cs.position = Vector3(0, h * 0.5 + 0.05, 0)
	body.add_child(cs)
	root.add_child(body)
	return Vector3(c.x, top_y + 0.1, c.y)


# ---------------------------------------------------------------- the stone bridge
# An old arched footbridge over the stream: a single segmental arch of wedge
# stones (with a keystone), coursed masonry spandrels, a cornice, a flagstone
# deck that rises and falls with the arch, low parapets with capstones, end
# posts with ball finials, ivy trailing down the faces and boulders bedding
# the abutments into the banks.

const BRIDGE_RISE := 1.45      # deck height at the crown
const BRIDGE_HALF := 8.6       # where the deck curve would reach zero
const BRIDGE_WALK := 1.55      # half width of the walkway
const BRIDGE_WALL := 0.32      # parapet thickness

func _bridge_top(x: float) -> float:
	var u := x / BRIDGE_HALF
	return BRIDGE_RISE * (1.0 - u * u)


func _bridge_slope(x: float) -> float:
	return -2.0 * BRIDGE_RISE * x / (BRIDGE_HALF * BRIDGE_HALF)


## Adds one triangle, turned so its front faces along `n` (Godot: clockwise).
static func _tri_facing(bf: FL.Buf, a: Vector3, b: Vector3, c: Vector3, n: Vector3, col: Color, na: Vector3 = Vector3.ZERO, nb: Vector3 = Vector3.ZERO, nc: Vector3 = Vector3.ZERO) -> void:
	if na == Vector3.ZERO:
		na = n
		nb = n
		nc = n
	var i0 := bf.add(a, na, Vector2(a.x, a.y), col)
	var i1 := bf.add(b, nb, Vector2(b.x, b.y), col)
	var i2 := bf.add(c, nc, Vector2(c.x, c.y), col)
	if (b - a).cross(c - a).dot(n) > 0.0:
		bf.tri(i0, i2, i1)
	else:
		bf.tri(i0, i1, i2)


static func _quad_facing(bf: FL.Buf, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, col: Color) -> void:
	_tri_facing(bf, a, b, c, n, col)
	_tri_facing(bf, a, c, d, n, col)


static func _spow(v: float, e: float) -> float:
	return signf(v) * pow(absf(v), e)


## A dressed stone: a rounded box (superellipsoid) on the axes bx, by, bz,
## with half-sizes `half`, slightly irregular.
static func _stone(bf: FL.Buf, ctr: Vector3, bx: Vector3, by: Vector3, bz: Vector3, half: Vector3, col: Color, seed_value: int, e: float = 0.32) -> void:
	var rings := 6
	var segs := 12
	var base := bf.count()
	for i in rings + 1:
		var ph := -PI * 0.5 + PI * float(i) / rings
		for j in segs + 1:
			var th := TAU * float(j) / segs
			var cx := _spow(cos(ph), e) * _spow(cos(th), e)
			var cy := _spow(sin(ph), e)
			var cz := _spow(cos(ph), e) * _spow(sin(th), e)
			var wob := 1.0 + (sg_hash3(seed_value, i % rings, j % segs) - 0.5) * 0.06
			var lp := Vector3(cx * half.x, cy * half.y, cz * half.z) * wob
			var nx := _spow(cos(ph), 2.0 - e) * _spow(cos(th), 2.0 - e) / half.x
			var ny := _spow(sin(ph), 2.0 - e) / half.y
			var nz := _spow(cos(ph), 2.0 - e) * _spow(sin(th), 2.0 - e) / half.z
			var ln := Vector3(nx, ny, nz).normalized()
			var wp := ctr + bx * lp.x + by * lp.y + bz * lp.z
			var wn := (bx * ln.x + by * ln.y + bz * ln.z).normalized()
			bf.add(wp, wn, Vector2(wp.x + wp.z, wp.y), col)
	for i in rings:
		for j in segs:
			var a := base + i * (segs + 1) + j
			var d := a + segs + 1
			# outward-facing, clockwise as seen from outside
			var pa: Vector3 = bf.v[a]
			var pb: Vector3 = bf.v[d + 1]
			var pc: Vector3 = bf.v[d]
			var out := (pa + pb + pc) / 3.0 - ctr
			if (pb - pa).cross(pc - pa).dot(out) > 0.0:
				bf.tri(a, d, d + 1)
			else:
				bf.tri(a, d + 1, d)
			pb = bf.v[a + 1]
			pc = bf.v[d + 1]
			if (pb - pa).cross(pc - pa).dot(out) > 0.0:
				bf.tri(a, d + 1, a + 1)
			else:
				bf.tri(a, a + 1, d + 1)


static func sg_hash3(a: int, b: int, c: int) -> float:
	var h := (a * 73856093) ^ (b * 19349663) ^ (c * 83492791)
	h = (h ^ (h >> 13)) * 1274126177
	return float(h & 0xffff) / 65535.0


func _build_bridge() -> void:
	var root := Node3D.new()
	root.name = "StoneBridge"
	var y0 := maxf(ground_y(BRIDGE_C.x - 7.0, BRIDGE_C.y), ground_y(BRIDGE_C.x + 7.0, BRIDGE_C.y))
	root.position = Vector3(BRIDGE_C.x, y0, BRIDGE_C.y)
	add_child(root)
	var brng := RandomNumberGenerator.new()
	brng.seed = 4242
	var gl := func(x: float) -> float:
		return ground_y(BRIDGE_C.x + x, BRIDGE_C.y) - y0

	# where the deck meets each bank
	var ends: Array[float] = []
	for sgn in [-1.0, 1.0]:
		await _breathe()
		var xe := BRIDGE_HALF
		var xs := BRIDGE_HALF - 2.0
		while xs < BRIDGE_HALF + 3.5:
			var g: float = gl.call(xs * sgn)
			if _bridge_top(xs) <= g + 0.02:
				xe = xs
				break
			xs += 0.05
		ends.append(xe)
	var xl: float = -ends[0]
	var xr: float = ends[1]

	var zf := BRIDGE_WALK + BRIDGE_WALL           # outer faces
	var yw := WATER_Y - y0                        # water level, local
	var yb := minf(yw, minf(gl.call(xl), gl.call(xr))) - 1.4   # foundations
	# the arch: a circle through the crown of the opening and the banks at the waterline
	var apex := BRIDGE_RISE - 0.98
	var span := 4.5
	var rise := maxf(apex - yw, 0.8)
	var ra := (span * span + rise * rise) / (2.0 * rise)
	var yc := apex - ra
	var arch_y := func(x: float) -> float:
		if absf(x) >= ra:
			return -1000.0
		return yc + sqrt(ra * ra - x * x)

	var masonry := ML.shader_mat("res://shaders/rock.gdshader", {
		"moss_amount": 0.42, "stone_color": Color(0.5, 0.48, 0.43), "masonry": 1.0,
		"block_size": Vector2(0.78, 0.38), "bump_strength": 1.8})
	var dressed := ML.shader_mat("res://shaders/rock.gdshader", {
		"moss_amount": 0.22, "stone_color": Color(0.52, 0.5, 0.45), "bump_strength": 1.3})
	var paving := ML.shader_mat("res://shaders/rock.gdshader", {
		"moss_amount": 0.07, "stone_color": Color(0.5, 0.47, 0.42), "bump_strength": 1.5})
	var grey := Color(1, 1, 1)

	# ---- the core: spandrel walls, the underside of the arch, the top
	var core := FL.Buf.new()
	var cols := 72
	var xa := xl - 0.6
	var xb := xr + 0.6
	for i in cols:
		await _breathe()
		var x0 := lerpf(xa, xb, float(i) / cols)
		var x1 := lerpf(xa, xb, float(i + 1) / cols)
		var t0 := maxf(_bridge_top(x0) - 0.1, yb + 0.2)
		var t1 := maxf(_bridge_top(x1) - 0.1, yb + 0.2)
		var b0 := maxf(yb, arch_y.call(x0))
		var b1 := maxf(yb, arch_y.call(x1))
		for sz in [-1.0, 1.0]:
			var z: float = sz * zf
			if t0 > b0 or t1 > b1:
				_quad_facing(core, Vector3(x0, b0, z), Vector3(x1, b1, z), Vector3(x1, t1, z), Vector3(x0, t0, z), Vector3(0, 0, sz), grey)
		# top under the flagstones
		_quad_facing(core, Vector3(x0, t0, -zf), Vector3(x1, t1, -zf), Vector3(x1, t1, zf), Vector3(x0, t0, zf), Vector3(0, 1, 0), Color(0.7, 0.7, 0.7))
		# the barrel of the arch
		if b0 > yb + 0.001 or b1 > yb + 0.001:
			var xm := (x0 + x1) * 0.5
			var nrm := Vector3(-xm, yc - (b0 + b1) * 0.5, 0).normalized()
			_quad_facing(core, Vector3(x0, b0, -zf + 0.02), Vector3(x1, b1, -zf + 0.02), Vector3(x1, b1, zf - 0.02), Vector3(x0, b0, zf - 0.02), nrm, Color(0.8, 0.8, 0.78))
	root.add_child(ML.mesh_instance(core.to_mesh(), masonry))
	await _breathe()

	# ---- parapets and the cornice along each face
	var walls := FL.Buf.new()
	var pa := xl + 0.62
	var pb := xr - 0.62
	var wcols := 48
	for i in wcols:
		await _breathe()
		var x0 := lerpf(pa, pb, float(i) / wcols)
		var x1 := lerpf(pa, pb, float(i + 1) / wcols)
		var d0 := _bridge_top(x0)
		var d1 := _bridge_top(x1)
		for sz in [-1.0, 1.0]:
			var zo: float = sz * zf
			var zi: float = sz * (zf - BRIDGE_WALL)
			var n_out := Vector3(0, 0, sz)
			_quad_facing(walls, Vector3(x0, d0 - 0.12, zo), Vector3(x1, d1 - 0.12, zo), Vector3(x1, d1 + 0.6, zo), Vector3(x0, d0 + 0.6, zo), n_out, grey)
			_quad_facing(walls, Vector3(x0, d0 - 0.02, zi), Vector3(x1, d1 - 0.02, zi), Vector3(x1, d1 + 0.6, zi), Vector3(x0, d0 + 0.6, zi), -n_out, grey)
	for i in cols:
		await _breathe()
		var x0 := lerpf(xl + 0.1, xr - 0.1, float(i) / cols)
		var x1 := lerpf(xl + 0.1, xr - 0.1, float(i + 1) / cols)
		var y00 := _bridge_top(x0) - 0.26
		var y01 := _bridge_top(x1) - 0.26
		for sz in [-1.0, 1.0]:
			var zo: float = sz * (zf + 0.09)
			var zw: float = sz * zf
			var n_out := Vector3(0, 0, sz)
			# a projecting band of stone just below the parapet
			_quad_facing(walls, Vector3(x0, y00, zo), Vector3(x1, y01, zo), Vector3(x1, y01 + 0.15, zo), Vector3(x0, y00 + 0.15, zo), n_out, Color(0.92, 0.9, 0.86))
			_quad_facing(walls, Vector3(x0, y00 + 0.15, zw), Vector3(x1, y01 + 0.15, zw), Vector3(x1, y01 + 0.15, zo), Vector3(x0, y00 + 0.15, zo), Vector3(0, 1, 0), Color(0.92, 0.9, 0.86))
			_quad_facing(walls, Vector3(x0, y00, zw), Vector3(x1, y01, zw), Vector3(x1, y01, zo), Vector3(x0, y00, zo), Vector3(0, -1, 0), Color(0.6, 0.6, 0.58))
	root.add_child(ML.mesh_instance(walls.to_mesh(), masonry))
	await _breathe()

	# ---- dressed stones: voussoirs, capstones, flagstones, posts
	var st := FL.Buf.new()
	var seed_i := 0
	var tint := func() -> Color:
		var k := brng.randf_range(0.82, 1.1)
		return Color(k, k * brng.randf_range(0.97, 1.0), k * brng.randf_range(0.92, 0.99))
	# the arch ring on both faces, keystone at the crown
	var phi0 := asin(clampf(sqrt(maxf(ra * ra - (yb - yc) * (yb - yc), 0.0)) / ra, 0.0, 1.0))
	var count := 23
	var arc_w := 2.0 * phi0 * ra / count
	for k in count:
		await _breathe()
		var ph := -phi0 + (float(k) + 0.5) / count * 2.0 * phi0
		var radial := Vector3(sin(ph), cos(ph), 0.0)
		var tang := Vector3(cos(ph), -sin(ph), 0.0)
		var key := k == (count - 1) >> 1
		var depth := 0.68 if key else brng.randf_range(0.48, 0.56)
		var c := Vector3(0, yc, 0) + radial * (ra + depth * 0.5 - 0.02)
		if c.y + depth * 0.5 < yb:
			continue
		for sz in [-1.0, 1.0]:
			var zc: float = sz * (zf - 0.06)
			var h := Vector3(arc_w * 0.5 - 0.018, depth * 0.5, 0.15 + (0.04 if key else 0.0))
			_stone(st, c + Vector3(0, 0, zc + sz * (0.04 if key else 0.0)), tang, radial, Vector3(0, 0, 1), h, tint.call() * (0.98 if key else 0.88), seed_i, 0.16)
			seed_i += 1
	# capstones riding along the parapets
	var cx := pa + 0.05
	while cx < pb - 0.2:
		await _breathe()
		var ln := brng.randf_range(0.62, 0.82)
		var xm := cx + ln * 0.5
		if xm + ln * 0.5 > pb:
			break
		var sl := _bridge_slope(xm)
		var ax := Vector3(1, sl, 0).normalized()
		var ay := Vector3(-sl, 1, 0).normalized()
		for sz in [-1.0, 1.0]:
			var c := Vector3(xm, _bridge_top(xm) + 0.67, sz * (zf - BRIDGE_WALL * 0.5))
			_stone(st, c, ax, ay, Vector3(0, 0, 1), Vector3(ln * 0.5 - 0.02, 0.075, BRIDGE_WALL * 0.5 + 0.07), tint.call() * 0.92, seed_i, 0.2)
			seed_i += 1
		cx += ln * cos(atan(sl)) + 0.015
	# the deck: staggered flagstones following the curve
	var deck := FL.Buf.new()
	var fx0 := xl + 0.05
	var row := 0
	while fx0 < xr - 0.1:
		await _breathe()
		var ln := brng.randf_range(0.5, 0.68)
		var xm := fx0 + ln * 0.5
		var sl := _bridge_slope(xm)
		var ax := Vector3(1, sl, 0).normalized()
		var ay := Vector3(-sl, 1, 0).normalized()
		var z := -BRIDGE_WALK - (0.0 if row % 2 == 0 else 0.25)
		while z < BRIDGE_WALK - 0.1:
			var w := brng.randf_range(0.45, 0.85)
			var z0 := maxf(z, -BRIDGE_WALK + 0.02)
			var z1 := minf(z + w, BRIDGE_WALK - 0.02)
			if z1 - z0 > 0.18:
				var c := Vector3(xm, _bridge_top(xm) - 0.035 + brng.randf_range(-0.012, 0.012), (z0 + z1) * 0.5)
				var ay2 := (ay + Vector3(brng.randf_range(-0.02, 0.02), 0, brng.randf_range(-0.03, 0.03))).normalized()
				_stone(deck, c, ax, ay2, Vector3(0, 0, 1), Vector3(ln * 0.5 - 0.035, 0.075, (z1 - z0) * 0.5 - 0.035), tint.call() * 0.95, seed_i, 0.22)
				seed_i += 1
			z += w
		fx0 += ln * cos(atan(sl))
		row += 1
	# end posts with ball finials
	var lantern_spots: Array[Vector3] = []
	for xe in [xl + 0.32, xr - 0.32]:
		await _breathe()
		for sz in [-1.0, 1.0]:
			var g := minf(gl.call(xe), _bridge_top(xe))
			var top := _bridge_top(xe) + 1.0
			var zc: float = sz * (zf - BRIDGE_WALL * 0.5 + 0.02)
			var hh := (top - (g - 0.3)) * 0.5
			_stone(st, Vector3(xe, g - 0.3 + hh, zc), Vector3.RIGHT, Vector3.UP, Vector3.BACK, Vector3(0.3, hh, 0.3), tint.call(), seed_i)
			_stone(st, Vector3(xe, top + 0.06, zc), Vector3.RIGHT, Vector3.UP, Vector3.BACK, Vector3(0.37, 0.08, 0.37), tint.call() * 1.05, seed_i + 1)
			_stone(st, Vector3(xe, top + 0.2, zc), Vector3.RIGHT, Vector3.UP, Vector3.BACK, Vector3(0.19, 0.07, 0.19), tint.call(), seed_i + 2, 0.5)
			_stone(st, Vector3(xe, top + 0.42, zc), Vector3.RIGHT, Vector3.UP, Vector3.BACK, Vector3(0.17, 0.17, 0.17), tint.call() * 1.05, seed_i + 3, 1.0)
			seed_i += 4
			lantern_spots.append(Vector3(xe, top, zc))
	root.add_child(ML.mesh_instance(st.to_mesh(), dressed))
	await _breathe()
	root.add_child(ML.mesh_instance(deck.to_mesh(), paving))
	await _breathe()

	# ---- ivy trailing down the faces, ferns and boulders at the banks
	var ivy_mat := FL.leaf_material("shrub", 4.0, {"leaf_color": Color(0.3, 0.5, 0.2), "sway": 0.0, "flutter": 0.03})
	await _breathe()
	for k in 9:
		await _breathe()
		var sz := 1.0 if k % 2 == 0 else -1.0
		var ix := brng.randf_range(pa + 0.8, pb - 0.8)
		var hgt := brng.randf_range(1.0, 2.4)
		var vine := ML.mesh_instance(FL.ivy(brng.randf_range(0.6, 1.2), hgt, 1300 + k), ivy_mat, false)
		vine.position = Vector3(ix, _bridge_top(ix) + 0.72 - hgt * 0.5, sz * (zf + 0.05))
		vine.rotation.y = 0.0 if sz > 0.0 else PI
		root.add_child(vine)
	var plant_mat := FL.material("plant", {"wind_strength": 0.1, "bend_height": 0.5})
	await _breathe()
	var fern := FL.fern(77)
	await _breathe()
	for xe in [xl, xr]:
		await _breathe()
		var out := signf(xe)
		for k in 4:
			var fz := brng.randf_range(zf + 0.3, zf + 1.4) * (1.0 if k % 2 == 0 else -1.0)
			var fx: float = xe + out * brng.randf_range(-0.6, 0.9)
			var f := ML.mesh_instance(fern, plant_mat, false)
			f.position = Vector3(fx, gl.call(fx) - 0.05, fz)
			f.rotation.y = brng.randf() * TAU
			f.scale = Vector3.ONE * brng.randf_range(0.9, 1.5)
			root.add_child(f)
		for k in 3:
			var bz := (zf + brng.randf_range(0.2, 0.9)) * (1.0 if k != 1 else -1.0)
			var bx: float = xe - out * brng.randf_range(0.4, 1.8)
			var rock := ML.mesh_instance(ML.lumpy_blob(brng.randf_range(0.5, 0.85), 4300 + k + int(xe), 0.3, 8, 12, 0.6), ML.rock_mat(0.6))
			rock.position = Vector3(bx, maxf(gl.call(bx), yw) - 0.1, bz)
			rock.rotation.y = brng.randf() * TAU
			root.add_child(rock)

	# ---- collision: the curved deck in short slabs, parapets and posts
	var segs := 18
	for i in segs:
		await _breathe()
		var x0 := lerpf(xl - 0.2, xr + 0.2, float(i) / segs)
		var x1 := lerpf(xl - 0.2, xr + 0.2, float(i + 1) / segs)
		var p0 := Vector2(x0, _bridge_top(x0) + 0.04)
		var p1 := Vector2(x1, _bridge_top(x1) + 0.04)
		var d := p1 - p0
		var ang := atan2(d.y, d.x)
		var nrm := Vector2(-sin(ang), cos(ang))
		var mid := (p0 + p1) * 0.5 - nrm * 0.25
		_bridge_box(root, Vector3(d.length() + 0.12, 0.5, zf * 2.0), Vector3(mid.x, mid.y, 0), ang)
		var px0 := clampf(x0, pa, pb)
		var px1 := clampf(x1, pa, pb)
		if px1 - px0 > 0.05:
			var q0 := Vector2(px0, _bridge_top(px0) + 0.4)
			var q1 := Vector2(px1, _bridge_top(px1) + 0.4)
			var qd := q1 - q0
			for sz in [-1.0, 1.0]:
				var qm := (q0 + q1) * 0.5
				_bridge_box(root, Vector3(qd.length() + 0.1, 0.9, BRIDGE_WALL), Vector3(qm.x, qm.y, sz * (zf - BRIDGE_WALL * 0.5)), atan2(qd.y, qd.x))
	for lp in lantern_spots:
		await _breathe()
		_bridge_box(root, Vector3(0.6, 1.4, 0.6), lp + Vector3(0, -0.5, 0), 0.0)


func _bridge_box(root: Node3D, size: Vector3, pos: Vector3, ang_z: float) -> void:
	var body := StaticBody3D.new()
	body.position = pos
	body.rotation.z = ang_z
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	body.add_child(cs)
	root.add_child(body)


func _signpost(pos: Vector3, text: String) -> void:
	var root := Node3D.new()
	root.position = pos
	add_child(root)
	var wood := ML.std(Color(0.45, 0.32, 0.2), 0.9)
	await _breathe()
	_add_static_box(root, Vector3(0.2, 1.8, 0.2), Vector3(0, 0.9, 0), wood)
	await _breathe()
	_add_static_box(root, Vector3(1.6, 0.8, 0.12), Vector3(0, 1.6, 0), wood)
	await _breathe()
	var area := Area3D.new()
	area.set_meta("prompt", "Read the signpost")
	area.set_meta("text", text)
	area.add_to_group("readable")
	area.collision_layer = 0
	area.collision_mask = 0
	root.add_child(area)


# ================================================================ minimap

const MAP_SIZE := 400

## Paints a top-down map of the region into a texture for the HUD minimap.
func _build_map() -> void:
	var img := Image.create(MAP_SIZE, MAP_SIZE, false, Image.FORMAT_RGBA8)
	var light := Vector3(-0.5, 1.0, -0.6).normalized()
	for py in MAP_SIZE:
		await _breathe()
		for px in MAP_SIZE:
			var x := -HALF + (px + 0.5) / MAP_SIZE * HALF * 2.0
			var z := -HALF + (py + 0.5) / MAP_SIZE * HALF * 2.0
			var h := ground_y(x, z)
			var c := _color_fn(x, z, h, path_dist(x, z))
			# hill shading
			var e := 1.2
			var n := Vector3(ground_y(x - e, z) - ground_y(x + e, z), 2.0 * e, ground_y(x, z - e) - ground_y(x, z + e)).normalized()
			var shade := clampf(n.dot(light), 0.0, 1.0)
			c = c * (0.55 + 0.6 * shade)
			# paths read a little brighter on the map
			c = c.lerp(Color(0.86, 0.76, 0.56), smoothstep(2.6, 1.2, path_dist(x, z)) * 0.6)
			if h < WATER_Y - 0.05:
				var depth := clampf((WATER_Y - h) / 3.0, 0.0, 1.0)
				c = Color(0.36, 0.78, 0.82).lerp(Color(0.12, 0.38, 0.5), depth)
			c.a = 1.0
			img.set_pixel(px, py, c)
	# tree canopies as soft dark dots
	for t in _tree_spots:
		await _breathe()
		var cx := int((t.x + HALF) / (HALF * 2.0) * MAP_SIZE)
		var cy := int((t.y + HALF) / (HALF * 2.0) * MAP_SIZE)
		for oy in range(-2, 3):
			await _breathe()
			for ox in range(-2, 3):
				if ox * ox + oy * oy > 5:
					continue
				var qx := cx + ox
				var qy := cy + oy
				if qx < 0 or qy < 0 or qx >= MAP_SIZE or qy >= MAP_SIZE:
					continue
				img.set_pixel(qx, qy, img.get_pixel(qx, qy).darkened(0.28))
	map_texture = ImageTexture.create_from_image(img)
	await _breathe()


## Landmarks shown on the minimap: [label, world position (x, z), color].
func map_markers() -> Array:
	var list := [
		["Start", HUT_C, Color(1.0, 0.8, 0.5)],
		["Bell", BELL_C, Color(1.0, 0.86, 0.5)],
		["Echo Tree", ECHO_C, Color(1.0, 0.78, 0.45)],
		["Silent Grove", GROVE_C, Color(0.75, 0.6, 1.0)],
		["Ruins", RUINS_C, Color(0.5, 0.85, 1.0)],
		["Monument", MONUMENT_C, Color(1.0, 0.9, 0.55)],
		["Great Tree", TREE_C, Color(0.6, 1.0, 0.55)],
		["Great Pond", POND_C, Color(0.55, 0.85, 1.0)],
		["Fernwhisper Glade", GLADE_C, Color(0.6, 1.0, 0.75)],
		["Starwatch Knoll", KNOLL_C, Color(0.8, 0.85, 1.0)],
		["Lantern Fields", SOUTH_C, Color(1.0, 0.8, 0.5)],
	]
	return list


# ================================================================ debug helpers

## Landmarks for the debug teleport (T key, editor runs only):
## [name, stand-at point, look-at point]
## Debug: wake the three whisper stones, opening the secret doorway.
func debug_open_secret() -> void:
	if _secret == null:
		return
	if _secret.get("door_open"):
		_secret.call("debug_to_exit")
		return
	for k in 3:
		_secret.call("wake_stone", k, 0)


func debug_spots() -> Array:
	return [
		["Bell knoll", ground_v(BELL_C + Vector2(-2, 13), 0.3), ground_v(BELL_C + Vector2(6, -3), 3.5)],
		["Echo Tree", ground_v(ECHO_C + Vector2(9, 1), 0.3), ground_v(ECHO_C, 2.5)],
		["Stone bridge", ground_v(BRIDGE_C + Vector2(7, 10), 0.3), ground_v(BRIDGE_C, 1.0)],
		["Silent Grove", ground_v(GROVE_C + Vector2(-4, 15), 0.3), ground_v(GROVE_C, 1.5)],
		["Ruins", ground_v(RUINS_C + Vector2(5, 30), 0.3), ground_v(RUINS_C, 1.5)],
		["Secret doorway", ground_v(SECRET_C + (PLATEAU_C - SECRET_C).normalized() * 9.0, 0.3), ground_v(SECRET_C, 2.0)],
		["Broken portal", ground_v(RUINS_C + Vector2(-8, 4), 0.3), ground_v(RUINS_C + Vector2(-20, 0), 3.0)],
		["Waterfall pond", ground_v(POND_C + Vector2(1, 27), 0.3), ground_v(POND_C + Vector2(0, 8), 1.5)],
		["Spire flowers", ground_v(SPIRE_C + Vector2(-0.6, 0.8) * 14.0, 0.3), ground_v(SPIRE_C, 4.5)],
		["Monument", ground_v(MONUMENT_C + Vector2(0, 11), 0.3), ground_v(MONUMENT_C, 1.5)],
		["Cracked wall", ground_v(RUINS_C + Vector2(-9, -26), 0.3), ground_v(RUINS_C + Vector2(-9, -36), 2.5)],
		["Mosslight Hollow", ground_v(HOLLOW_C + Vector2(-10, 9), 0.3), ground_v(HOLLOW_C, 1.5)],
		["Bramble Heath", ground_v(HEATH_C + Vector2(-13, -10), 0.3), ground_v(HEATH_C, 1.0)],
		["Dusk Thicket", ground_v(THICKET_C + Vector2(8, 7), 0.3), ground_v(THICKET_C, 2.5)],
		["Sunset Meadow", ground_v(MEADOW_C + Vector2(10, -3), 0.3), ground_v(MEADOW_C, 1.0)],
		["Inn taproom", _inn.to_global(Vector3(-1.2, FI.GF_Y + 0.2, 2.9)), _inn.to_global(Vector3(-2.5, FI.GF_Y + 1.6, -3.0))],
		["Inn upstairs", _inn.to_global(Vector3(-1.3, FI.UF_Y + 0.2, -2.3)), _inn.to_global(Vector3(-0.4, FI.UF_Y + 0.2, 2.2))],
	]


var _parade: Array[Node3D] = []
var _inn: Node3D


## Debug (U): drives the note puzzles' rules directly and prints what
## happened to the Output panel (no aiming needed).
func debug_selftest() -> void:
	var knoll: Array = []
	for f in get_tree().get_nodes_in_group("bloom_flower"):
		if f.get("wilt_time") == 9.0:
			knoll.append(f)
	print("SELFTEST knoll buds: ", knoll.size(), " asleep: ", knoll.map(func(f): return f.get("asleep")))
	for f in knoll:
		f.set("hear_range", 0.0)
	knoll[0].call("on_note_hit", 0, Vector3.ZERO)
	print("SELFTEST knoll bud hit while asleep -> bloomed: ", knoll[0].get("bloomed"))
	for b in get_children():
		if b.get_script() == NoteBell:
			b.call("on_note_hit", 0, Vector3.ZERO)
	print("SELFTEST after bell, asleep: ", knoll.map(func(f): return f.get("asleep")))
	knoll[0].call("on_note_hit", 0, Vector3.ZERO)
	knoll[1].call("on_note_hit", 1, Vector3.ZERO)
	print("SELFTEST knoll C -> bloomed: ", knoll[0].get("bloomed"), "  wrong note D -> bloomed: ", knoll[1].get("bloomed"))
	for f in _spire_flowers:
		f.set("hear_range", 0.0)
	_spire_flowers[2].call("on_note_hit", 3, Vector3.ZERO)
	print("SELFTEST spire F first -> bloomed: ", _spire_flowers[2].get("bloomed"))
	_spire_flowers[0].call("on_note_hit", 1, Vector3.ZERO)
	_spire_flowers[1].call("on_note_hit", 2, Vector3.ZERO)
	print("SELFTEST spire D,E -> ", _spire_flowers[0].get("bloomed"), _spire_flowers[1].get("bloomed"))
	_spire_flowers[3].call("on_note_hit", 4, Vector3.ZERO)
	print("SELFTEST spire G skipping F -> G:", _spire_flowers[3].get("bloomed"), " D:", _spire_flowers[0].get("bloomed"), " E:", _spire_flowers[1].get("bloomed"))
	for k in 5:
		_spire_flowers[k].call("on_note_hit", [1, 2, 3, 4, 5][k], Vector3.ZERO)
	print("SELFTEST spire in order -> ", _spire_flowers.map(func(f): return f.get("bloomed")))
	var lit_first: Node = _grove_lanterns[0]
	lit_first.call("on_note_hit", lit_first.get("required_note"), Vector3.ZERO)
	print("SELFTEST grove one lit, time left: ", lit_first.call("time_left"))
	for l in _grove_lanterns:
		l.call("on_note_hit", l.get("required_note"), Vector3.ZERO)
	print("SELFTEST grove all lit -> done: ", _grove_done, " held time left: ", lit_first.call("time_left"))
	print("SELFTEST echo phrases: ", EchoTree._make_phrase(4), EchoTree._make_phrase(6), EchoTree._make_phrase(7))
	var stones := 0
	for c in get_children():
		if c.get_script() == PondStone:
			stones += 1
	print("SELFTEST pond stones: ", stones)
	await get_tree().create_timer(9.6).timeout
	print("SELFTEST knoll after 9.6 s -> bloomed: ", knoll[0].get("bloomed"))
	await get_tree().create_timer(2.0).timeout
	print("SELFTEST spire after 11.6 s -> ", _spire_flowers.map(func(f): return f.get("bloomed")))
	print("SELFTEST grove after 11.6 s -> lit: ", _grove_lanterns.map(func(l): return l.get("is_lit")))

## Debug (Y): line up one of each creature in front of you, frozen, to look
## at them; press again to see them calmed, and again to clear them away.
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
	var kinds := [Thornling, Hollowcap, BrambleBeetle, GloomMoth, load("res://scripts/gameplay/luminara_wisp.gd")]
	for i in kinds.size():
		var c: Node3D = kinds[i].new()
		var p := at + fwd * 5.5 + right * (float(i) - 2.0) * 2.6
		c.position = Vector3(p.x, ground_y(p.x, p.z) + ([0.05, 0.05, 0.05, 1.4, 2.2][i]), p.z)
		c.set("home", c.position)
		add_child(c)
		c.set_physics_process(false)
		c.rotation.y = yaw + PI
		_parade.append(c)
	# and the Thorn Warden, a little further back
	var w := Thornling.new()
	w.warden = true
	var wp := at + fwd * 11.0
	w.position = Vector3(wp.x, ground_y(wp.x, wp.z) + 0.05, wp.z)
	w.home = w.position
	add_child(w)
	w.set_physics_process(false)
	w.rotation.y = yaw + PI
	_parade.append(w)


# ================================================================ progress callbacks

func _on_grove_lantern_changed(reward, became_lit: bool) -> void:
	var lit := 0
	for l in _grove_lanterns:
		if l.get("is_lit") == true:
			lit += 1
	var total := _grove_lanterns.size()
	var target_density := lerpf(0.32, 0.03, float(lit) / float(total))
	var tw := create_tween()
	tw.tween_property(grove_fog, "density", target_density, 2.5)
	_grove_lit = lit
	if _grove_done or GameState.restored:
		return
	if lit == total:
		_grove_done = true
		for l in _grove_lanterns:
			l.call("hold")
		GameState.show_message("Every lantern glows at once - the Silent Grove remembers its song.", 4.5)
		if is_instance_valid(reward):
			reward.reveal()
	elif became_lit:
		GameState.show_message("The fireflies wake (%d / %d)... but they won't stay for long." % [lit, total], 3.0)
	else:
		var now := Time.get_ticks_msec() / 1000.0
		if now > _grove_msg_cd:
			_grove_msg_cd = now + 6.0
			GameState.show_message("A lantern's fireflies drift away into the fog... (%d / %d lit)" % [lit, total], 3.0)


## A creature of the ruins' trial falls quiet. When the whole wave is quiet,
## the next one stirs: Thornlings, then Thornlings with Bramble Beetles,
## then the Thorn Warden. Quieting the Warden raises the note.
func _on_ruins_foe_quiet() -> void:
	if GameState.restored:
		return
	var left := _restless_count()
	if left > 0:
		var what := "Thorn Warden" if _ruins_wave == 2 else "creature"
		if _ruins_wave < 2:
			GameState.show_message("Quiet falls on one... %d %s%s still restless in the ruins." % [left, what, "" if left == 1 else "s"], 3.0)
		return
	_ruins_wave += 1
	if _ruins_wave == 1:
		GameState.show_message("The ground of the ruins trembles... more creatures are stirring!", 3.5)
		get_tree().create_timer(2.2).timeout.connect(_spawn_ruins_wave_two)
	elif _ruins_wave == 2:
		GameState.show_message("The altar cracks. Something huge is waking beneath the ruins...", 4.0)
		get_tree().create_timer(3.0).timeout.connect(_spawn_ruins_warden)
	elif is_instance_valid(_ruins_reward):
		GameState.show_message("The ruins fall quiet at last... and a note rises from the altar.", 4.0)
		_ruins_reward.reveal()


func _ruins_emerge(c: Node3D, at: Vector2, lift: float) -> void:
	c.position = ground_v(at, lift)
	c.set("home", c.position)
	add_child(c)
	_ruins_thornlings.append(c)
	c.connect("calmed", _on_ruins_foe_quiet)
	FX.smoke_puff(self, ground_v(at, 0.2), 1.2, Color(0.55, 0.47, 0.4), 12)
	FX.burst(self, ground_v(at, 0.4), Color(0.45, 0.32, 0.25), 18, 3.5, 0.3)


func _spawn_ruins_wave_two() -> void:
	_ruins_thornlings.clear()
	for i in 3:
		var ang := float(i) / 3.0 * TAU + 1.2
		_ruins_emerge(Thornling.new(), RUINS_C + Vector2(cos(ang), sin(ang)) * 10.0, 1.0)
	for i in 2:
		var ang := float(i) * PI + 0.3
		_ruins_emerge(BrambleBeetle.new(), RUINS_C + Vector2(cos(ang), sin(ang)) * 12.0, 0.8)
	Audio.play_at("hiss", ground_v(RUINS_C, 1.0), 4.0, 0.8)


func _spawn_ruins_warden() -> void:
	_ruins_thornlings.clear()
	var w := Thornling.new()
	w.warden = true
	_ruins_emerge(w, RUINS_C + Vector2(0.0, 8.5), 1.6)
	FX.smoke_puff(self, ground_v(RUINS_C + Vector2(0.0, 8.5), 0.3), 2.6, Color(0.5, 0.42, 0.36), 20)
	Audio.play_at("hiss", w.global_position, 6.0, 0.45)
	Audio.play_at("thud", w.global_position, 2.0, 0.5)
	GameState.show_message("The Thorn Warden rises! It takes two combos to break.", 4.0)


## The spire's rule: a bud opens only if the bud just below it is open.
## Out of order, every open bud on the spire closes at once.
func _spire_guard(f: Node3D) -> bool:
	var i := _spire_flowers.find(f)
	if i <= 0:
		return true
	if _spire_flowers[i - 1].get("bloomed") == true:
		return true
	var any_open := false
	for g in _spire_flowers:
		if g.get("bloomed") == true:
			any_open = true
			g.call("wilt", true)
	Audio.play_at("echo_fail", f.global_position, 2.0, 0.7)
	var now := Time.get_ticks_msec() / 1000.0
	if now > _spire_msg_cd or any_open:
		_spire_msg_cd = now + 4.0
		GameState.show_message("The melody falls apart%s\nThe spire's buds must open in order, rising up the scale: D, E, F, G, A." % ("! The open buds close." if any_open else "."), 4.0)
	return false


## Nudges a point out from under the trees' trunks.
func _away_from_trees(p: Vector2, clearance: float) -> Vector2:
	var q := p
	for _pass in 4:
		var moved := false
		for t in _tree_spots:
			var d := q - t
			var dl := d.length()
			if dl < clearance:
				q = t + (d / maxf(dl, 0.01)) * clearance if dl > 0.01 else q + Vector2(clearance, 0.0)
				moved = true
		if not moved:
			break
	return q


func _restless_count() -> int:
	var n := 0
	for t in _ruins_thornlings:
		if not t.is_calm():
			n += 1
	return n


# ================================================================ restoration

func restore() -> void:
	GameState.mark_restored()
	Audio.play("restore", 2.0)
	Audio.set_music_mode("restored")
	var tw := create_tween().set_parallel(true)
	tw.tween_property(env, "adjustment_saturation", 1.15, 6.0)
	tw.tween_property(env, "tonemap_exposure", 1.15, 6.0)
	tw.tween_property(sun, "light_energy", 1.8, 6.0)
	tw.tween_property(ribbon_mat, "shader_parameter/energy", 1.25, 5.0)
	tw.tween_property(grove_fog, "density", 0.0, 4.0)
	for m in waterfall_mats:
		tw.tween_property(m, "shader_parameter/brightness", 1.35, 4.0)
	for i in restore_notes.size():
		var n := restore_notes[i]
		n.visible = true
		tw.tween_property(n, "scale", Vector3.ONE, 1.2).set_delay(0.8 + i * 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	for f in deco_flowers:
		f.call_deferred("bloom", true)
	for t in get_tree().get_nodes_in_group("thornling"):
		t.call("calm_instantly")
	for c in get_tree().get_nodes_in_group("forest_creature"):
		c.call("calm_instantly")
	# a ring of light that sweeps out from the monument
	var ring := ML.mesh_instance(ML.torus(0.9, 1.0), ML.emissive(Color(1.0, 0.85, 0.5), 6.0, true), false)
	ring.position = monument.global_position + Vector3(0, 1.0, 0)
	add_child(ring)
	var rt := create_tween().set_parallel(true)
	rt.tween_property(ring, "scale", Vector3(240, 4, 240), 6.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	rt.tween_property(ring, "transparency", 1.0, 6.5)
	rt.chain().tween_callback(ring.queue_free)


# ================================================================ ambience

func _process(delta: float) -> void:
	# The Great Tree's golden notes drift around it after restoration.
	if GameState.restored:
		for i in restore_notes.size():
			var n := restore_notes[i]
			n.rotate_y(delta * 0.8)
			n.position.y += sin(Time.get_ticks_msec() * 0.002 + i) * delta * 0.4
	_bird_timer -= delta
	if _bird_timer <= 0.0 and listener_target != null and GameState.in_game:
		_bird_timer = rng.randf_range(3.5, 9.0)
		if GameState.restored:
			_bird_timer *= 0.5
		var off := Vector3(rng.randf_range(-25, 25), rng.randf_range(6, 14), rng.randf_range(-25, 25))
		Audio.play_at("bird_%d" % (rng.randi() % 3), listener_target.global_position + off, -6.0, rng.randf_range(0.9, 1.15))


# ---------------------------------------------------------------- loading in slices

var _slice_us := 0

## Hands a frame back to the engine once a slice of generation work has run,
## so the loading screen keeps drawing while the world is built.
func _breathe() -> void:
	if Time.get_ticks_usec() - _slice_us > 12000:
		await get_tree().process_frame
		_slice_us = Time.get_ticks_usec()
