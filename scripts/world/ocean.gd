extends Node3D
## Region IV: The Ocean of Echoes (A major).
## A vast sea floor under shafts of cyan light, with five reaches to explore:
##   - the Sunken Kingdom: pearl-white towers with glowing windows, statues
##     holding instruments, broken bridges over a dark rift, and the great
##     Palace at the centre, where the Tide Organ waits;
##   - the Luminous Coral Gardens (east): glowing coral, coral trees, and
##     giant flowers that open to their notes and become stepping stones;
##   - the Tidewind Shoals (west): kelp forests and ancient current chimes
##     whose melodies wake currents that blow the sand from a hidden grotto;
##   - the Ship Graveyard (south-west): wrecks, anchors and chains, and a
##     great galleon whose treasure room opens to a song put back together
##     from the fragments its sirens left behind;
##   - the Singing Caverns (north-east): a huge crystal cave where every note
##     echoes, and a sealed chamber that opens to the song the cave remembers.
## Moon Pearls hide all over the sea floor in clams that open to a note.
## Builds everything procedurally; the puzzles live in scripts/gameplay/ocean.

signal progress(fraction: float, label: String)

const ML := preload("res://scripts/world/mesh_lib.gd")
const FL := preload("res://scripts/world/flora.gd")
const FX := preload("res://scripts/gameplay/fx.gd")
const CK := preload("res://scripts/gameplay/creature_kit.gd")
const LostNote := preload("res://scripts/gameplay/lost_note.gd")
const Wayshrine := preload("res://scripts/gameplay/highlands/wayshrine.gd")
const Heartbloom := preload("res://scripts/gameplay/heartbloom.gd")
const SongLock := preload("res://scripts/gameplay/ocean/song_lock.gd")
const Bridge := preload("res://scripts/gameplay/ocean/sunken_bridge.gd")
const Flower := preload("res://scripts/gameplay/ocean/note_flower.gd")
const Chime := preload("res://scripts/gameplay/ocean/current_chime.gd")
const Clam := preload("res://scripts/gameplay/ocean/pearl_clam.gd")
const Shell := preload("res://scripts/gameplay/ocean/siren_shell.gd")
const Jelly := preload("res://scripts/gameplay/ocean/echo_jelly.gd")
const Crab := preload("res://scripts/gameplay/ocean/reef_crab.gd")
const TideTrumpet := preload("res://scripts/gameplay/ocean/tide_trumpet.gd")

# ---------------------------------------------------------------- layout
const HALF := 260.0
const STEP := 2.5
const SURFACE_Y := 78.0

const SPAWN := Vector2(0, 222)
const PALACE_C := Vector2(0, -20)
const PLATEAU_R := 28.0
const PLATEAU_Y := 6.0
const RIFT_IN := 31.0
const RIFT_OUT := 57.0
const RIFT_Y := -17.0
const CITY_Y := 1.2
const CITY_R := 128.0
const SOUTH_PLAZA := Vector2(0, 62)
const EAST_DIST := Vector2(88, -14)
const WEST_DIST := Vector2(-88, -26)
const NORTH_DIST := Vector2(0, -108)
const HALL_C := Vector2(0, -116)
const GARDEN_C := Vector2(170, 62)
const CORAL_TREE := Vector2(180, 48)
const SHOAL_C := Vector2(-168, 70)
const GROTTO_C := Vector2(-198, 30)
const GRAVE_C := Vector2(-150, -146)
const GALLEON_C := Vector2(-166, -160)
const CAVE_C := Vector2(165, -150)
const CAVE_R := 40.0
const CAVE_Y := -1.0
const POOL_C := Vector2(178, -164)

## The notes of each reach (A major: A=5 B=6 C#=8 D=1 E=2 F#=7 G#=9).
const N_GARDEN := 2      # E
const N_SHOALS := 1      # D
const N_GRAVE := 7       # F#
const N_CAVES := 8       # C#
const N_KINGDOM := 9     # G# (the lost note)

var rng := RandomNumberGenerator.new()
var _na := FastNoiseLite.new()
var _nb := FastNoiseLite.new()
var _nc := FastNoiseLite.new()
var _n := 0
var _heights := PackedFloat32Array()

var env: Environment
var sun: DirectionalLight3D
var world_env: WorldEnvironment
var ground_mat: ShaderMaterial
var surface_mat: ShaderMaterial
var map_texture: ImageTexture
var map_rect := Rect2(-HALF, -HALF, HALF * 2.0, HALF * 2.0)
var spawn_point := Vector3.ZERO
var monument_point := Vector3.ZERO
var restore_point := Vector3.ZERO
var listener_target: Node3D
var water_y := -1000.0
var fall_y := -11.0
var fall_damage := true
var rescue_text := "A current catches you in the dark of the rift and lifts you back up."
var underwater := true

var grass_instances: Array[MultiMeshInstance3D] = []
var grass_full_counts: Array[int] = []

# materials shared by many builders
var m_pearl: ShaderMaterial        # pearl-white masonry
var m_lav: ShaderMaterial          # lavender stone
var m_rock: ShaderMaterial         # reef rock
var m_cave: ShaderMaterial         # cave stone
var m_wood: StandardMaterial3D     # drowned timber
var m_gold: StandardMaterial3D
var m_window: StandardMaterial3D
var m_cyan_glow: StandardMaterial3D

var _p := {}                       # named points for puzzles and debug
var _notes := {}
var _note_pos := {}
var _stone_mats: Array[ShaderMaterial] = []
var _plankton: GPUParticles3D
var _amb_player: AudioStreamPlayer
var _bridge_s = null
var _bridge_n = null
var _statues: Array = []           # [node, lock, sung]
var _hall_door: Node3D
var _hall_open := false
var _chimes: Array = []
var _dune: Node3D
var _grotto_open := false
var _shells: Array = []
var _song_lock = null
var _treasure_door: Node3D
var _treasure_open := false
var _crystals: Array = []
var _echo_lock = null
var _echo_door: Node3D
var _echo_open := false
var _organ_lock = null
var _organ_pipes: Array[MeshInstance3D] = []
var _clams: Array = []
var _pearls_needed := 12
var _ambient_jellies: Array[Node3D] = []
var _whale: Node3D
var _whale_t := 0.0
var _windows: Array[StandardMaterial3D] = []
var _flowers: Array = []
var _ship_heart = null
var _pearl_heart_given := false


func _ready() -> void:
	add_to_group("ocean")


# ================================================================ generation

func generate() -> void:
	_slice_us = Time.get_ticks_usec()
	rng.seed = 40441
	_na.seed = 404
	_na.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_na.frequency = 0.008
	_na.fractal_octaves = 4
	_nb.seed = 505
	_nb.frequency = 0.04
	_nc.seed = 606
	_nc.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_nc.frequency = 0.022
	_nc.fractal_octaves = 2

	await _build_materials()
	await _breathe()
	await _build_environment()
	await _breathe()
	progress.emit(0.05, "Filling the sea...")
	await get_tree().process_frame
	await _build_terrain()
	await _breathe()
	await _build_surface()
	await _breathe()
	await _build_far_walls()
	await _breathe()
	progress.emit(0.18, "Raising the Sunken Kingdom...")
	await get_tree().process_frame
	await _build_kingdom()
	await _breathe()
	progress.emit(0.36, "Lighting the coral...")
	await get_tree().process_frame
	await _build_gardens()
	await _breathe()
	progress.emit(0.46, "Planting the kelp...")
	await get_tree().process_frame
	await _build_shoals()
	await _breathe()
	progress.emit(0.56, "Sinking the ships...")
	await get_tree().process_frame
	await _build_graveyard()
	await _breathe()
	progress.emit(0.66, "Hollowing the caverns...")
	await get_tree().process_frame
	await _build_caverns()
	await _breathe()
	progress.emit(0.76, "Waking the sea life...")
	await get_tree().process_frame
	await _build_scatter()
	await _breathe()
	await _build_life()
	await _breathe()
	progress.emit(0.86, "Scattering the echoes...")
	await get_tree().process_frame
	await _build_gameplay()
	await _breathe()
	progress.emit(0.94, "Drawing the map...")
	await get_tree().process_frame
	await _build_map()
	await _breathe()
	_amb_player = Audio.make_ambient_player("ocean_loop", -12.0)
	add_child(_amb_player)
	GameState.notes_changed.connect(_on_notes_changed)
	GameState.note_played.connect(_on_note_played)
	progress.emit(1.0, "Ready")


# ================================================================ height field

func _height_fn(x: float, z: float) -> float:
	var p := Vector2(x, z)
	# rolling dunes and low reefs
	var h := _na.get_noise_2d(x, z) * 4.0 + _nb.get_noise_2d(x, z) * 0.5
	h += smoothstep(0.25, 0.6, _nc.get_noise_2d(x, z)) * 3.0
	# the arrival shelf
	h = lerpf(h, 3.0 + _nb.get_noise_2d(x * 2.0, z * 2.0) * 0.3, smoothstep(34.0, 18.0, p.distance_to(SPAWN)))
	# the Sunken Kingdom: a broad paved basin, the rift ring and the plateau
	var dp := p.distance_to(PALACE_C)
	h = lerpf(h, CITY_Y + _nb.get_noise_2d(x * 1.5, z * 1.5) * 0.2, smoothstep(CITY_R + 25.0, CITY_R, dp))
	var rift := smoothstep(RIFT_IN - 1.0, RIFT_IN + 2.5, dp) * smoothstep(RIFT_OUT + 1.0, RIFT_OUT - 2.5, dp)
	h = lerpf(h, RIFT_Y + _nb.get_noise_2d(x * 2.0, z * 2.0) * 1.2, rift)
	h = lerpf(h, PLATEAU_Y, smoothstep(RIFT_IN - 0.5, RIFT_IN - 3.0, dp))
	# the Tidewind grotto: a flat floor under its dome
	h = lerpf(h, 0.4, smoothstep(17.0, 11.0, p.distance_to(GROTTO_C)))
	# the Coral Gardens: reef mounds
	var dg := p.distance_to(GARDEN_C)
	h += smoothstep(80.0, 40.0, dg) * maxf(_nc.get_noise_2d(x * 2.0, z * 2.0), 0.0) * 6.0
	# the Ship Graveyard: a deep, still basin
	var dw := p.distance_to(GRAVE_C)
	h = lerpf(h, -7.0 + _na.get_noise_2d(x * 2.0, z * 2.0) * 1.5, smoothstep(78.0, 55.0, dw))
	# the Singing Caverns: a flat floor under the dome and a brine pool
	var dc := p.distance_to(CAVE_C)
	h = lerpf(h, CAVE_Y + _nb.get_noise_2d(x * 2.0, z * 2.0) * 0.3, smoothstep(CAVE_R + 8.0, CAVE_R - 2.0, dc))
	h = lerpf(h, CAVE_Y - 2.2, smoothstep(12.0, 9.0, p.distance_to(POOL_C)))
	# the walls of the sea basin
	var edge := maxf(absf(x), absf(z))
	h += smoothstep(212.0, 252.0, edge) * (38.0 + _na.get_noise_2d(x * 3.0, z * 3.0) * 10.0)
	return h


func _color_fn(x: float, z: float, h: float) -> Color:
	var p := Vector2(x, z)
	var n := _na.get_noise_2d(x * 4.0, z * 4.0)
	var sand := Color(0.52, 0.58, 0.66).lerp(Color(0.62, 0.64, 0.68), clampf(n * 0.8 + 0.5, 0.0, 1.0))
	var c := sand
	# lavender sand near the kingdom, pinker in the gardens, grey in the graveyard
	c = c.lerp(Color(0.52, 0.5, 0.66), smoothstep(CITY_R + 20.0, 40.0, p.distance_to(PALACE_C)) * 0.6)
	c = c.lerp(Color(0.62, 0.5, 0.6), smoothstep(85.0, 30.0, p.distance_to(GARDEN_C)) * 0.5)
	c = c.lerp(Color(0.34, 0.37, 0.42), smoothstep(80.0, 30.0, p.distance_to(GRAVE_C)) * 0.7)
	c = c.lerp(Color(0.42, 0.44, 0.56), smoothstep(CAVE_R + 4.0, CAVE_R - 6.0, p.distance_to(CAVE_C)) * 0.8)
	if h < -4.0:
		c = c.lerp(Color(0.3, 0.33, 0.45), smoothstep(-4.0, -15.0, h))
	return c


func _rock_fn(x: float, z: float, h: float) -> float:
	var p := Vector2(x, z)
	var r := smoothstep(0.35, 0.55, _nc.get_noise_2d(x * 1.3, z * 1.3)) * 0.8
	var dp := p.distance_to(PALACE_C)
	r = maxf(r, smoothstep(RIFT_IN + 1.0, RIFT_IN + 5.0, dp) * smoothstep(RIFT_OUT - 1.0, RIFT_OUT - 5.0, dp))
	r = maxf(r, smoothstep(5.0, 25.0, h) * 0.9)
	return clampf(r, 0.0, 1.0)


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


func surface_y(x: float, z: float) -> float:
	return ground_y(x, z)


## Places for scattered things: away from the main structures.
const KEEP_CLEAR := [
	[SPAWN, 14.0], [PALACE_C, RIFT_OUT + 2.0], [HALL_C, 16.0], [CORAL_TREE, 14.0], [GROTTO_C, 18.0],
	[GALLEON_C, 26.0], [CAVE_C, CAVE_R + 6.0], [SOUTH_PLAZA, 10.0], [SOUTH_PLAZA + Vector2(-12, 12), 6.0],
]


func _is_clear(p: Vector2, margin: float) -> bool:
	for k in KEEP_CLEAR:
		if p.distance_to(k[0]) < float(k[1]) + margin:
			return false
	return absf(p.x) < 225.0 and absf(p.y) < 225.0


# ================================================================ materials

func _stone(tint: Color, growth: float = 0.45, sheen: float = 0.35) -> ShaderMaterial:
	var m := ML.shader_mat("res://shaders/ocean/ocean_stone.gdshader", {"tint": tint, "growth": growth, "sheen": sheen})
	_stone_mats.append(m)
	return m


func _build_materials() -> void:
	m_pearl = _stone(Color(0.9, 0.9, 0.95), 0.35, 0.55)
	await _breathe()
	m_lav = _stone(Color(0.72, 0.68, 0.88), 0.4, 0.45)
	await _breathe()
	m_rock = _stone(Color(0.46, 0.48, 0.58), 0.7, 0.15)
	await _breathe()
	m_cave = _stone(Color(0.36, 0.38, 0.5), 0.3, 0.3)
	await _breathe()
	m_cave.set_shader_parameter("darkness", 0.55)
	m_cave.set_shader_parameter("ceiling_glow", 2.2)
	m_wood = CK.mat("bark", Color(0.5, 0.44, 0.4))
	await _breathe()
	m_wood.emission_enabled = false
	m_gold = ML.std(Color(0.95, 0.76, 0.36), 0.3, 0.85)
	await _breathe()
	m_gold.emission_enabled = true
	m_gold.emission = Color(1.0, 0.75, 0.35)
	m_gold.emission_energy_multiplier = 0.25
	m_window = ML.emissive(Color(1.0, 0.8, 0.45), 2.4)
	await _breathe()
	_windows.append(m_window)
	m_cyan_glow = ML.emissive(Color(0.35, 0.95, 1.0), 2.6)
	await _breathe()


# ================================================================ environment

func _build_environment() -> void:
	world_env = WorldEnvironment.new()
	env = Environment.new()
	var sky := Sky.new()
	sky.sky_material = ML.shader_mat("res://shaders/ocean/ocean_sky.gdshader")
	await _breathe()
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.24, 0.44, 0.62)
	env.ambient_light_energy = 0.55
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.0
	env.tonemap_white = 5.0
	# no bloom anywhere in the game: it turned bright sparkles into flashing
	# white balls (the glowing things keep their colour without it)
	env.glow_enabled = false
	env.glow_intensity = 0.4
	env.glow_strength = 0.85
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.2
	env.glow_hdr_scale = 1.5
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.ssao_enabled = true
	env.ssao_radius = 2.0
	env.ssao_intensity = 1.6
	env.fog_enabled = true
	env.fog_light_color = Color(0.02, 0.14, 0.24)
	env.fog_light_energy = 1.0
	env.fog_sun_scatter = 0.2
	env.fog_density = 0.0145
	env.fog_aerial_perspective = 0.0
	env.fog_sky_affect = 0.55
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.008
	env.volumetric_fog_albedo = Color(0.35, 0.72, 0.88)
	env.volumetric_fog_emission = Color(0.0, 0.02, 0.04)
	env.volumetric_fog_anisotropy = 0.65
	env.volumetric_fog_length = 90.0
	env.volumetric_fog_ambient_inject = 0.06
	env.volumetric_fog_sky_affect = 0.0
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.08
	env.adjustment_contrast = 1.06
	env.adjustment_brightness = 1.0
	world_env.environment = env
	add_child(world_env)

	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-72.0, -24.0, 0.0)
	sun.light_color = Color(0.72, 0.95, 1.0)
	sun.light_energy = 0.95
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 140.0
	sun.light_volumetric_fog_energy = 2.6
	add_child(sun)


func set_ground_fog(amount: float, time: float = 0.0) -> void:
	if env == null:
		return
	var target := (0.008 if not GameState.restored else 0.005) * clampf(amount, 0.4, 1.0)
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
	env.volumetric_fog_length = 90.0 if q >= 2 else 60.0
	sun.directional_shadow_max_distance = [70.0, 110.0, 140.0][q]
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if q == 0 else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	var density: float = [0.4, 0.7, 1.0][q]
	for i in grass_instances.size():
		var mmi := grass_instances[i]
		mmi.multimesh.visible_instance_count = int(grass_full_counts[i] * density)


# ================================================================ terrain, surface, walls

func _build_terrain() -> void:
	_n = int(HALF * 2.0 / STEP) + 1
	_heights.resize(_n * _n)
	for j in _n:
		await _breathe()
		for i in _n:
			_heights[j * _n + i] = _height_fn(-HALF + i * STEP, -HALF + j * STEP)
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
			var nrm := Vector3(hl - hr, 2.0 * STEP, hd - hu).normalized()
			normals[k] = nrm
			colors[k] = _color_fn(x, z, h)
			var rock := maxf(_rock_fn(x, z, h), smoothstep(0.75, 0.45, nrm.y))
			var glow := smoothstep(70.0, 20.0, Vector2(x, z).distance_to(GARDEN_C)) + smoothstep(CAVE_R, CAVE_R - 10.0, Vector2(x, z).distance_to(CAVE_C))
			uvs[k] = Vector2(rock, clampf(glow, 0.0, 1.0))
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
	ground_mat = ML.shader_mat("res://shaders/ocean/ocean_floor.gdshader")
	await _breathe()
	var mi := ML.mesh_instance(mesh, ground_mat)
	await _breathe()
	mi.name = "SeaFloor"
	add_child(mi)
	var body := StaticBody3D.new()
	body.name = "SeaFloorBody"
	var shape := CollisionShape3D.new()
	shape.shape = mesh.create_trimesh_shape()
	await _breathe()
	body.add_child(shape)
	add_child(body)
	spawn_point = ground_v(SPAWN, 0.1)
	monument_point = ground_v(PALACE_C + Vector2(0, 14), 0.2)
	restore_point = ground_v(PALACE_C + Vector2(0, 16), 0.3)


func _build_surface() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(2400, 2400)
	plane.flip_faces = true
	surface_mat = ML.shader_mat("res://shaders/ocean/ocean_surface.gdshader")
	await _breathe()
	var s := ML.mesh_instance(plane, surface_mat, false)
	await _breathe()
	s.position = Vector3(0, SURFACE_Y, 0)
	add_child(s)
	# shafts of light slanting down through the water
	var shaft_mat := ML.shader_mat("res://shaders/ocean/light_shaft.gdshader")
	await _breathe()
	for k in 70:
		await _breathe()
		var p := Vector2(rng.randf_range(-230, 230), rng.randf_range(-230, 230))
		var q := QuadMesh.new()
		q.size = Vector2(1, 1)
		var sm := shaft_mat.duplicate() as ShaderMaterial
		sm.set_shader_parameter("seed", rng.randf() * 10.0)
		sm.set_shader_parameter("strength", rng.randf_range(0.07, 0.16))
		sm.set_shader_parameter("color", Color(0.55, 0.9, 1.0).lerp(Color(0.75, 0.75, 1.0), rng.randf() * 0.4))
		q.material = sm
		var mi := MeshInstance3D.new()
		mi.mesh = q
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var top := Vector3(p.x, SURFACE_Y - 4.0, p.y)
		var bottom := ground_v(p + Vector2(rng.randf_range(-6, 6), rng.randf_range(-6, 6)), -1.0)
		var axis := top - bottom
		var w := rng.randf_range(4.0, 11.0)
		mi.transform = Transform3D(Basis(Vector3(w, 0, 0), axis, Vector3(0, 0, 1)), (top + bottom) * 0.5)
		mi.extra_cull_margin = 80.0
		add_child(mi)


## Cliffs and arches past the basin's rim, so the sea never ends at an edge.
func _build_far_walls() -> void:
	for k in 64:
		await _breathe()
		var a := float(k) / 64.0 * TAU
		var r := rng.randf_range(268.0, 300.0)
		var p := Vector3(cos(a) * r, rng.randf_range(-6.0, 14.0), sin(a) * r)
		var rock := ML.mesh_instance(ML.lumpy_blob(rng.randf_range(30.0, 52.0), 1200 + k, 0.35, 10, 16, rng.randf_range(0.6, 1.4)), m_rock, false)
		rock.position = p
		add_child(rock)


# ================================================================ building blocks

func _box_body(pos: Vector3, size: Vector3, mat: Material, yaw: float = 0.0, solid: bool = true, parent: Node3D = null) -> MeshInstance3D:
	var host: Node3D = parent if parent != null else self
	var mi := ML.mesh_instance(ML.box(size), mat)
	mi.position = pos
	mi.rotation.y = yaw
	host.add_child(mi)
	if solid:
		var b := StaticBody3D.new()
		b.position = pos
		b.rotation.y = yaw
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = size
		cs.shape = sh
		b.add_child(cs)
		host.add_child(b)
	return mi


func _cyl_body(pos: Vector3, r_top: float, r_bot: float, h: float, mat: Material, segs: int = 14, solid: bool = true) -> MeshInstance3D:
	var mi := ML.mesh_instance(ML.cylinder(r_top, r_bot, h, segs), mat)
	mi.position = pos
	add_child(mi)
	if solid:
		var b := StaticBody3D.new()
		b.position = pos
		var cs := CollisionShape3D.new()
		var sh := CylinderShape3D.new()
		sh.radius = maxf(r_top, r_bot)
		sh.height = h
		cs.shape = sh
		b.add_child(cs)
		add_child(b)
	return mi


## A dome (half sphere) built by a lathe, open at the bottom.
func _dome_mesh(r: float, squash: float = 1.0) -> ArrayMesh:
	var prof: Array = []
	for k in 9:
		var a := float(k) / 8.0 * PI * 0.5
		prof.append(Vector2(cos(a) * r, sin(a) * r * squash))
	return ML.lathe(prof, 24)


## Glowing windows on the four faces of a box-shaped building.
func _windows_on(host: Node3D, size: Vector3, rows: int, cols: int, y0: float) -> void:
	for face in 4:
		await _breathe()
		var along := size.x if face % 2 == 0 else size.z
		var depth := (size.z if face % 2 == 0 else size.x) * 0.5 + 0.03
		for r in rows:
			await _breathe()
			for c in cols:
				if rng.randf() < 0.22:
					continue
				var u := (float(c) + 0.5) / cols - 0.5
				var w := ML.mesh_instance(ML.box(Vector3(along / cols * 0.38, 1.1, 0.08)), m_window if rng.randf() < 0.75 else m_cyan_glow, false)
				var y := y0 + r * 2.6
				var local := Vector3(u * along, y, depth)
				w.position = local.rotated(Vector3.UP, face * PI * 0.5)
				w.rotation.y = face * PI * 0.5
				host.add_child(w)


## A house or hall of the kingdom: a body with glowing windows and a roof.
## `broken` tilts it and leaves its roof in the sand beside it.
func _building(c: Vector2, size: Vector3, yaw: float, roof: String, broken: bool = false) -> Node3D:
	var g := Node3D.new()
	var base := ground_v(c, -0.4)
	g.position = base
	g.rotation.y = yaw
	add_child(g)
	var mat: Material = m_pearl if rng.randf() < 0.6 else m_lav
	var body := ML.mesh_instance(ML.box(size), mat)
	await _breathe()
	body.position = Vector3(0, size.y * 0.5, 0)
	g.add_child(body)
	# a plinth and a cornice
	var plinth := ML.mesh_instance(ML.box(Vector3(size.x + 0.8, 0.8, size.z + 0.8)), m_lav)
	await _breathe()
	plinth.position = Vector3(0, 0.4, 0)
	g.add_child(plinth)
	var cornice := ML.mesh_instance(ML.box(Vector3(size.x + 0.6, 0.45, size.z + 0.6)), m_pearl)
	await _breathe()
	cornice.position = Vector3(0, size.y, 0)
	g.add_child(cornice)
	await _windows_on(g, size, maxi(int(size.y / 2.8) - 1, 1), maxi(int(size.x / 2.6), 2), 2.2)
	await _breathe()
	# a dark arched doorway
	var door := ML.mesh_instance(ML.box(Vector3(1.6, 2.6, 0.1)), ML.std(Color(0.05, 0.08, 0.12), 1.0), false)
	await _breathe()
	door.position = Vector3(0, 1.3, size.z * 0.5 + 0.04)
	g.add_child(door)
	var roof_node := Node3D.new()
	roof_node.position = Vector3(0, size.y + 0.2, 0)
	g.add_child(roof_node)
	match roof:
		"dome":
			var d := ML.mesh_instance(_dome_mesh(minf(size.x, size.z) * 0.48, 0.9), m_pearl)
			await _breathe()
			roof_node.add_child(d)
			ML.make_solid(d)
			await _breathe()
			var tip := ML.mesh_instance(ML.cylinder(0.02, 0.25, 1.6, 6), m_gold)
			await _breathe()
			tip.position = Vector3(0, minf(size.x, size.z) * 0.44 + 0.8, 0)
			roof_node.add_child(tip)
		"spire":
			var sp := ML.mesh_instance(ML.cylinder(0.05, minf(size.x, size.z) * 0.55, size.y * 0.7, 4), m_lav)
			await _breathe()
			sp.position = Vector3(0, size.y * 0.35, 0)
			sp.rotation.y = PI * 0.25
			roof_node.add_child(sp)
			ML.make_solid_convex(sp)
			await _breathe()
		_:
			for k in 6:
				await _breathe()
				var a := float(k) / 6.0 * TAU
				var cren := ML.mesh_instance(ML.box(Vector3(0.7, 0.8, 0.7)), m_pearl)
				cren.position = Vector3(cos(a) * size.x * 0.45, 0.4, sin(a) * size.z * 0.45)
				roof_node.add_child(cren)
				ML.make_solid_convex(cren)
	if broken:
		g.rotation.z = rng.randf_range(-0.12, 0.12)
		g.rotation.x = rng.randf_range(-0.08, 0.08)
		roof_node.position = Vector3(size.x * 0.7, 0.3, 0.0)
		roof_node.rotation = Vector3(rng.randf_range(-0.6, 0.6), 0, rng.randf_range(0.6, 1.2))
	# collision for the body (an axis box in the building's frame)
	var b := StaticBody3D.new()
	b.transform = g.transform
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(size.x + 0.6, size.y + 0.4, size.z + 0.6)
	cs.shape = sh
	cs.position = Vector3(0, size.y * 0.5, 0)
	b.add_child(cs)
	add_child(b)
	return g


## A round tower with bands of glowing windows and a pointed roof.
func _tower(c: Vector2, h: float, r: float) -> Node3D:
	var g := Node3D.new()
	g.position = ground_v(c, -0.5)
	add_child(g)
	var body := ML.mesh_instance(ML.cylinder(r * 0.92, r, h, 16), m_pearl)
	await _breathe()
	body.position = Vector3(0, h * 0.5, 0)
	g.add_child(body)
	for k in int(h / 4.0):
		await _breathe()
		var band := ML.mesh_instance(ML.torus(r * 0.93, r * 1.02), m_lav)
		band.position = Vector3(0, 3.0 + k * 4.0, 0)
		band.scale = Vector3(1, 0.5, 1)
		g.add_child(band)
		for w in 4:
			var a := w * TAU / 4.0 + k * 0.4
			var win := ML.mesh_instance(ML.box(Vector3(0.5, 1.2, 0.12)), m_window if (k + w) % 3 != 0 else m_cyan_glow, false)
			win.position = Vector3(cos(a) * r * 0.95, 4.6 + k * 4.0, sin(a) * r * 0.95)
			win.rotation.y = -a + PI * 0.5
			if 4.6 + k * 4.0 < h - 1.0:
				g.add_child(win)
	var roof := ML.mesh_instance(ML.cylinder(0.05, r * 1.25, r * 2.4, 16), m_lav)
	await _breathe()
	roof.position = Vector3(0, h + r * 1.2, 0)
	g.add_child(roof)
	ML.make_solid_convex(roof)
	await _breathe()
	var orb := ML.mesh_instance(ML.sphere(0.35, 12, 6), m_cyan_glow, false)
	await _breathe()
	orb.position = Vector3(0, h + r * 2.4 + 0.3, 0)
	g.add_child(orb)
	var b := StaticBody3D.new()
	b.position = g.position + Vector3(0, h * 0.5, 0)
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = r
	sh.height = h
	cs.shape = sh
	b.add_child(cs)
	add_child(b)
	return g


func _column(p: Vector3, h: float, r: float = 0.55, broken: bool = false) -> void:
	var hh := h * (rng.randf_range(0.35, 0.75) if broken else 1.0)
	_cyl_body(p + Vector3(0, hh * 0.5, 0), r * 0.9, r, hh, m_pearl, 12)
	var cap := ML.mesh_instance(ML.box(Vector3(r * 2.6, 0.45, r * 2.6)), m_lav)
	cap.position = p + Vector3(0, hh + 0.2, 0)
	add_child(cap)
	if broken:
		var drum := ML.mesh_instance(ML.cylinder(r * 0.9, r * 0.9, h - hh, 12), m_pearl)
		drum.position = p + Vector3(rng.randf_range(-3, 3), r * 0.9, rng.randf_range(-3, 3))
		drum.rotation = Vector3(PI * 0.5, rng.randf_range(0, TAU), 0)
		add_child(drum)


## A statue on a pedestal: a robed figure holding an instrument.
func _statue(c: Vector2, yaw: float, instrument: String, scale_k: float = 1.0) -> Node3D:
	var g := Node3D.new()
	g.position = ground_v(c, -0.2)
	g.rotation.y = yaw
	g.scale = Vector3.ONE * scale_k
	add_child(g)
	var ped := ML.mesh_instance(ML.box(Vector3(3.2, 2.2, 3.2)), m_lav)
	ped.position = Vector3(0, 1.1, 0)
	g.add_child(ped)
	var robe := ML.mesh_instance(ML.lathe([Vector2(1.3, 0), Vector2(1.15, 1.2), Vector2(0.8, 3.2), Vector2(0.62, 4.4), Vector2(0.0, 4.6)], 16), m_pearl)
	robe.position = Vector3(0, 2.2, 0)
	g.add_child(robe)
	ML.make_solid_convex(robe)
	var head := ML.mesh_instance(ML.sphere(0.48, 16, 10), m_pearl)
	head.position = Vector3(0, 7.25, 0)
	g.add_child(head)
	ML.make_solid_convex(head)
	var hood := ML.mesh_instance(_dome_mesh(0.6, 1.1), m_lav)
	hood.position = Vector3(0, 7.15, 0.04)
	g.add_child(hood)
	for side in [-1.0, 1.0]:
		var arm := ML.mesh_instance(ML.cylinder(0.16, 0.22, 1.7, 8), m_pearl)
		arm.position = Vector3(side * 0.62, 5.6, -0.45)
		arm.rotation = Vector3(1.0, 0, side * 0.35)
		g.add_child(arm)
	var inst := Node3D.new()
	inst.position = Vector3(0, 5.3, -1.0)
	g.add_child(inst)
	match instrument:
		"lyre":
			var frame := ML.mesh_instance(ML.torus(0.62, 0.74), m_gold)
			frame.rotation.x = PI * 0.5
			frame.scale = Vector3(1, 1, 1.35)
			inst.add_child(frame)
			for k in 5:
				var s := ML.mesh_instance(ML.cylinder(0.015, 0.015, 1.4, 4), m_cyan_glow, false)
				s.position = Vector3(-0.4 + k * 0.2, 0, 0)
				inst.add_child(s)
		"horn":
			var horn := ML.mesh_instance(ML.cylinder(0.08, 0.55, 2.0, 14), m_gold)
			horn.rotation = Vector3(-0.9, 0, 0.4)
			horn.position = Vector3(0.3, 0.4, -0.5)
			inst.add_child(horn)
		_:
			var harp := ML.mesh_instance(ML.torus(0.8, 0.92), m_gold)
			harp.rotation.z = PI * 0.5
			harp.scale = Vector3(1.4, 1, 1)
			inst.add_child(harp)
			for k in 6:
				var s2 := ML.mesh_instance(ML.cylinder(0.015, 0.015, 1.2 + k * 0.1, 4), m_cyan_glow, false)
				s2.position = Vector3(0, 0, -0.5 + k * 0.2)
				inst.add_child(s2)
	var b := StaticBody3D.new()
	b.position = g.position + Vector3(0, 1.1 * scale_k, 0)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(3.2, 2.2, 3.2) * scale_k
	cs.shape = sh
	b.add_child(cs)
	add_child(b)
	g.set_meta("instrument", inst)
	return g


# ================================================================ the Sunken Kingdom

func _build_kingdom() -> void:
	var P := ground_v(PALACE_C, 0.0)
	# the palace plateau: a great round terrace with steps and a rim wall
	var terrace := ML.mesh_instance(ML.lathe([Vector2(PLATEAU_R + 1.0, -4.0), Vector2(PLATEAU_R + 1.0, 0.3), Vector2(PLATEAU_R - 0.5, 0.6), Vector2(0, 0.6)], 48), m_lav)
	await _breathe()
	terrace.position = Vector3(P.x, PLATEAU_Y - 0.4, P.z)
	add_child(terrace)
	var court := ML.mesh_instance(ML.disc(19.0, 48), m_pearl)
	await _breathe()
	court.position = Vector3(P.x, PLATEAU_Y + 0.25, P.z)
	add_child(court)
	# the colonnade ring and the floating dome over the court
	for k in 12:
		await _breathe()
		var a := float(k) / 12.0 * TAU
		var cp := Vector3(P.x + cos(a) * 15.0, PLATEAU_Y + 0.2, P.z + sin(a) * 15.0)
		if absf(wrapf(a - PI * 0.5, -PI, PI)) < 0.2:
			continue   # the way in from the south bridge
		_column(cp, 13.0, 0.75)
	var dome_y := PLATEAU_Y + 13.5
	var ring := ML.mesh_instance(ML.torus(14.2, 16.2), m_pearl)
	await _breathe()
	ring.position = Vector3(P.x, dome_y, P.z)
	ring.scale = Vector3(1, 0.7, 1)
	add_child(ring)
	ML.make_solid(ring)
	await _breathe()
	var dome := ML.mesh_instance(_dome_mesh(15.5, 0.75), m_pearl)
	await _breathe()
	dome.position = Vector3(P.x, dome_y + 0.4, P.z)
	add_child(dome)
	ML.make_solid(dome)
	await _breathe()
	# golden ribs running up the dome from its rim to the oculus
	for k in 12:
		await _breathe()
		var yaw := float(k) / 12.0 * TAU
		for j in 8:
			var a0 := float(j) / 8.0 * PI * 0.5
			var a1 := float(j + 1) / 8.0 * PI * 0.5
			var p0 := Vector3(cos(a0) * 15.7 * cos(yaw), sin(a0) * 15.7 * 0.75, cos(a0) * 15.7 * sin(yaw))
			var p1 := Vector3(cos(a1) * 15.7 * cos(yaw), sin(a1) * 15.7 * 0.75, cos(a1) * 15.7 * sin(yaw))
			var seg := ML.segment(Vector3(P.x, dome_y + 0.4, P.z) + p0, Vector3(P.x, dome_y + 0.4, P.z) + p1, 0.22, m_gold, 6)
			add_child(seg)
	var oculus := ML.mesh_instance(ML.sphere(2.2, 16, 8), ML.emissive(Color(1.0, 0.86, 0.55), 2.2), false)
	await _breathe()
	oculus.position = Vector3(P.x, dome_y + 11.8, P.z)
	add_child(oculus)
	var crown := OmniLight3D.new()
	crown.light_color = Color(1.0, 0.82, 0.5)
	crown.light_energy = 2.0
	crown.omni_range = 30.0
	crown.position = Vector3(P.x, dome_y - 2.0, P.z)
	add_child(crown)
	_p["palace_light"] = crown
	# four great spires at the plateau's edge
	for k in 4:
		await _breathe()
		var a := PI * 0.25 + k * PI * 0.5
		var sp := Vector2(P.x + cos(a) * 24.0, P.z + sin(a) * 24.0)
		await _tower(sp, 26.0, 2.6)
	# the Tide Organ in the middle of the court
	await _build_organ(Vector3(P.x, PLATEAU_Y + 0.3, P.z - 4.0))
	await _breathe()

	# the bridges over the rift (south now, north once the statues sing)
	_bridge_s = _make_bridge(Vector2(PALACE_C.x, PALACE_C.y + RIFT_OUT + 1.5), Vector2(PALACE_C.x, PALACE_C.y + RIFT_IN - 2.5))
	await _breathe()
	_bridge_n = _make_bridge(Vector2(PALACE_C.x, PALACE_C.y - RIFT_IN + 2.5), Vector2(PALACE_C.x, PALACE_C.y - RIFT_OUT - 1.5))
	await _breathe()
	# broken spans that end in the dark (east and west)
	for side in [-1.0, 1.0]:
		await _breathe()
		var sd: float = side
		var a0 := Vector2(PALACE_C.x + sd * (RIFT_OUT + 1.0), PALACE_C.y)
		for k in 3:
			var p := a0 + Vector2(-sd * (3.5 + k * 3.6), 0)
			var seg := ML.mesh_instance(ML.box(Vector3(3.6, 0.7, 4.4)), m_lav)
			seg.position = Vector3(p.x, CITY_Y + 0.3 + k * 0.6, p.y)
			seg.rotation.z = side * k * 0.05
			add_child(seg)
			ML.make_solid_convex(seg)
		var pier := ML.mesh_instance(ML.cylinder(1.4, 2.0, 22.0, 10), m_lav)
		pier.position = Vector3(a0.x - side * 6.0, RIFT_Y + 9.0, a0.y)
		add_child(pier)
		ML.make_solid_convex(pier)
	# the tablet at the south bridge: its phrase raises the span
	var tab_pos := ground_v(Vector2(PALACE_C.x + 5.5, PALACE_C.y + RIFT_OUT + 6.0), 0.0)
	var tablet := ML.mesh_instance(ML.box(Vector3(2.4, 3.0, 0.6)), m_lav)
	await _breathe()
	tablet.position = tab_pos + Vector3(0, 1.5, 0)
	add_child(tablet)
	ML.make_solid_convex(tablet)
	await _breathe()
	var glyph := ML.mesh_instance(ML.note_glyph(1.2), m_cyan_glow, false)
	await _breathe()
	glyph.position = tab_pos + Vector3(-0.2, 1.4, 0.32)
	add_child(glyph)
	var lock := SongLock.new()
	lock.phrase = [5, 6, 5]
	lock.radius = 14.0
	lock.show_height = 4.6
	lock.position = tab_pos
	add_child(lock)
	lock.solved.connect(func() -> void:
		_bridge_s.call("restore")
		GameState.show_message("The bridge stones rise out of the rift and lock into place!", 4.0)
		GameState.objectives_changed.emit())
	_p["bridge_tablet"] = tab_pos
	_p["bridge_s_end"] = ground_v(Vector2(PALACE_C.x, PALACE_C.y + RIFT_OUT + 3.0), 0.3)
	_p["court"] = Vector3(P.x, PLATEAU_Y + 0.6, P.z + 10.0)

	# three statues holding instruments on the plateau: each sings to one note
	var specs := [[Vector2(-10, 6), "lyre", N_CAVES], [Vector2(10, 6), "horn", N_GRAVE], [Vector2(0, -12), "harp", N_GARDEN]]
	for s in specs:
		await _breathe()
		var off: Vector2 = s[0]
		var sp := PALACE_C + off
		var st := _statue(sp, atan2(-off.x, -off.y), s[1], 0.75)
		st.position.y = PLATEAU_Y + 0.25
		var sl := SongLock.new()
		sl.phrase = [s[2]]
		sl.radius = 8.0
		sl.show_height = 8.2
		sl.letter_size = 110
		sl.position = Vector3(sp.x, PLATEAU_Y + 0.3, sp.y)
		add_child(sl)
		var entry := [st, sl, false]
		_statues.append(entry)
		sl.solved.connect(_on_statue_sung.bind(entry))

	# the districts around the rift
	await _build_districts()
	await _breathe()
	await _build_hall()
	await _breathe()


func _make_bridge(a: Vector2, b: Vector2) -> Node3D:
	var br := Bridge.new()
	br.from = Vector3(a.x, ground_y(a.x, a.y) + 0.2, a.y)
	br.to = Vector3(b.x, ground_y(b.x, b.y) + 0.2, b.y)
	br.rubble_y = RIFT_Y + 0.4
	br.stone_mat = m_pearl
	add_child(br)
	return br


func _on_statue_sung(entry: Array) -> void:
	if entry[2]:
		return
	entry[2] = true
	var st: Node3D = entry[0]
	var inst: Node3D = st.get_meta("instrument")
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.85, 0.5)
	light.light_energy = 2.0
	light.omni_range = 9.0
	inst.add_child(light)
	FX.sparkle_burst(self, inst.global_position, Color(1.0, 0.9, 0.6), 40, 3.0, 0.16)
	var sung := 0
	for e in _statues:
		if e[2]:
			sung += 1
	if sung < _statues.size():
		GameState.show_message("The statue's instrument sings back!   (%d / 3 statues)" % sung, 3.5)
	else:
		GameState.show_message("All three statues sing together...\nThe north bridge rises, and far across the rift a great door grinds open!", 6.0)
		_bridge_n.call("restore")
		_open_hall()
	GameState.objectives_changed.emit()


func _build_organ(at: Vector3) -> void:
	var g := Node3D.new()
	g.position = at
	add_child(g)
	var dais := ML.mesh_instance(ML.cylinder(5.2, 5.8, 0.8, 24), m_lav)
	await _breathe()
	dais.position = Vector3(0, 0.4, 0)
	g.add_child(dais)
	for k in 15:
		await _breathe()
		var u := float(k) / 14.0 - 0.5
		var h := 3.0 + (1.0 - absf(u) * 1.6) * 7.0
		var pipe := ML.mesh_instance(ML.cylinder(0.32, 0.36, h, 12), m_gold)
		pipe.position = Vector3(u * 9.0, 0.8 + h * 0.5, -1.6 - absf(u) * 2.0)
		g.add_child(pipe)
		var mouth := ML.mesh_instance(ML.box(Vector3(0.3, 0.35, 0.1)), m_window, false)
		mouth.position = pipe.position + Vector3(0, -h * 0.5 + 1.0, 0.33)
		g.add_child(mouth)
		_organ_pipes.append(pipe)
	var console := ML.mesh_instance(ML.box(Vector3(3.0, 1.6, 1.4)), m_pearl)
	await _breathe()
	console.position = Vector3(0, 1.6, 1.8)
	g.add_child(console)
	var keys := ML.mesh_instance(ML.box(Vector3(2.6, 0.12, 0.6)), m_cyan_glow, false)
	await _breathe()
	keys.position = Vector3(0, 2.45, 2.1)
	g.add_child(keys)
	var b := StaticBody3D.new()
	b.position = g.position + Vector3(0, 0.4, 0)
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = 5.6
	sh.height = 0.8
	cs.shape = sh
	b.add_child(cs)
	add_child(b)
	_organ_lock = SongLock.new()
	_organ_lock.phrase = GameState.REGION_SCALES[3].duplicate()
	_organ_lock.radius = 16.0
	_organ_lock.show_height = 12.5
	_organ_lock.letter_size = 120
	_organ_lock.needs_all_notes = true
	_organ_lock.needs_text = "The Tide Organ waits for every note of A major..."
	_organ_lock.position = at
	add_child(_organ_lock)
	_organ_lock.solved.connect(restore)
	_p["organ"] = at


## The districts of the kingdom around the rift: houses with glowing windows,
## towers, a castle in the east, colonnades, arches and statues.
func _build_districts() -> void:
	# avenues (kept clear): north, south, east and west of the palace
	var placed: Array[Vector2] = []
	for k in 120:
		await _breathe()
		if placed.size() >= 46:
			break
		var a := rng.randf() * TAU
		var r := rng.randf_range(RIFT_OUT + 12.0, CITY_R - 6.0)
		var c := PALACE_C + Vector2(cos(a), sin(a)) * r
		var ang := wrapf(a, 0.0, TAU)
		var on_avenue := false
		for av in [0.0, PI * 0.5, PI, PI * 1.5, TAU]:
			if absf(ang - av) * r < 9.0:
				on_avenue = true
		if on_avenue or c.distance_to(HALL_C) < 20.0 or c.distance_to(SOUTH_PLAZA) < 12.0 or c.distance_to(SOUTH_PLAZA + Vector2(-12, 12)) < 11.0:
			continue
		var ok := true
		for q in placed:
			if q.distance_to(c) < 13.0:
				ok = false
				break
		if not ok:
			continue
		placed.append(c)
		var size := Vector3(rng.randf_range(6.0, 10.0), rng.randf_range(6.0, 14.0), rng.randf_range(6.0, 9.0))
		var roof: String = ["dome", "spire", "flat"][rng.randi() % 3]
		var yaw := atan2(PALACE_C.x - c.x, PALACE_C.y - c.y) + rng.randf_range(-0.2, 0.2)
		await _building(c, size, yaw, roof, rng.randf() < 0.3)
	for k in 9:
		await _breathe()
		var a := rng.randf() * TAU
		var c := PALACE_C + Vector2(cos(a), sin(a)) * rng.randf_range(RIFT_OUT + 10.0, CITY_R)
		var ok := true
		for q in placed:
			if q.distance_to(c) < 9.0:
				ok = false
		if ok:
			await _tower(c, rng.randf_range(16.0, 30.0), rng.randf_range(2.0, 3.0))
			placed.append(c)
	# the eastern castle: curtain walls and four corner towers around a keep
	var E := EAST_DIST + Vector2(18, 0)
	for corner in [Vector2(-14, -14), Vector2(14, -14), Vector2(14, 14), Vector2(-14, 14)]:
		await _breathe()
		await _tower(E + corner, 20.0, 3.2)
	for k in 4:
		await _breathe()
		var a := k * PI * 0.5
		var mid := E + Vector2(cos(a), sin(a)) * 14.0
		var gate := k == 2
		var wlen := 24.0
		var wall_y := ground_y(mid.x, mid.y) + 4.0
		if gate:
			for side in [-1.0, 1.0]:
				var part := Vector2(mid.x, mid.y + float(side) * 8.0)
				_box_body(Vector3(part.x, wall_y, part.y), Vector3(2.2, 9.0, 8.0), m_pearl)
		else:
			_box_body(Vector3(mid.x, wall_y, mid.y), Vector3(2.2, 9.0, wlen) if k % 2 == 0 else Vector3(wlen, 9.0, 2.2), m_pearl)
	await _building(E, Vector3(10.0, 18.0, 10.0), 0.0, "dome")
	await _breathe()
	# the south plaza: a ring of columns around a fountain of light
	for k in 10:
		await _breathe()
		var a := float(k) / 10.0 * TAU
		_column(ground_v(SOUTH_PLAZA + Vector2(cos(a), sin(a)) * 9.0, -0.2), 7.0, 0.5, k % 3 == 1)
	var basin := ML.mesh_instance(ML.cylinder(3.4, 3.8, 1.0, 24), m_lav)
	await _breathe()
	basin.position = ground_v(SOUTH_PLAZA, 0.3)
	add_child(basin)
	ML.make_solid_convex(basin)
	await _breathe()
	var fountain := FX.rising_column(Color(0.5, 0.95, 1.0), 1.6, 9.0, 40)
	await _breathe()
	fountain.position = ground_v(SOUTH_PLAZA, 0.8)
	add_child(fountain)
	_statue(SOUTH_PLAZA + Vector2(-15, -10), PI * 0.8, "lyre", 1.0)
	await _breathe()
	_statue(WEST_DIST + Vector2(4, 10), 0.6, "horn", 1.2)
	await _breathe()
	# arches along the avenues
	for av in [Vector2(0, 1), Vector2(1, 0), Vector2(-1, 0)]:
		await _breathe()
		for k in 2:
			var avv: Vector2 = av
			var c := PALACE_C + avv * (RIFT_OUT + 18.0 + k * 34.0)
			_arch(c, av)
	# rubble and fallen columns
	for k in 40:
		await _breathe()
		var a := rng.randf() * TAU
		var c := PALACE_C + Vector2(cos(a), sin(a)) * rng.randf_range(RIFT_OUT + 6.0, CITY_R + 10.0)
		var blk := ML.mesh_instance(ML.box(Vector3(rng.randf_range(0.8, 2.4), rng.randf_range(0.6, 1.4), rng.randf_range(0.8, 2.4))), m_pearl if k % 2 == 0 else m_lav)
		blk.position = ground_v(c, 0.2)
		blk.rotation = Vector3(rng.randf_range(-0.5, 0.5), rng.randf() * TAU, rng.randf_range(-0.5, 0.5))
		add_child(blk)
		ML.make_solid_convex(blk)


func _arch(c: Vector2, dir: Vector2) -> void:
	var side := Vector2(-dir.y, dir.x)
	for s in [-1.0, 1.0]:
		var p := c + side * 5.0 * float(s)
		_cyl_body(ground_v(p, 4.0), 0.75, 0.9, 8.0, m_pearl, 12)
	# a round arch of cut stone blocks over the two pillars
	var base := ground_v(c, 8.0)
	var yaw := atan2(side.x, side.y)
	for k in 9:
		var a := lerpf(0.0, PI, (float(k) + 0.5) / 9.0)
		var off := Vector3(side.x, 0, side.y) * cos(a) * 5.0 + Vector3(0, sin(a) * 3.6, 0)
		var blk := ML.mesh_instance(ML.box(Vector3(1.9, 1.2, 1.6)), m_lav if k % 2 == 0 else m_pearl)
		blk.position = base + off
		blk.rotation = Vector3(0, yaw - PI * 0.5, 0)
		blk.rotate_object_local(Vector3(0, 0, 1), a - PI * 0.5)
		add_child(blk)
		ML.make_solid_convex(blk)
	var key := ML.mesh_instance(ML.note_glyph(1.0), m_cyan_glow, false)
	key.position = base + Vector3(0, 3.0, 0)
	key.rotation.y = yaw
	add_child(key)


## The Hall of Forgotten Melodies (north): a great sealed hall. Inside, on
## an altar, waits the lost note G#.
func _build_hall() -> void:
	var c := ground_v(HALL_C, -0.3)
	var W := 22.0
	var D := 18.0
	var H := 12.0
	var g := Node3D.new()
	g.position = c
	add_child(g)
	# walls with a doorway in the south face
	_box_body(c + Vector3(0, H * 0.5, -D * 0.5), Vector3(W, H, 1.6), m_pearl)
	await _breathe()
	_box_body(c + Vector3(-W * 0.5, H * 0.5, 0), Vector3(1.6, H, D), m_pearl)
	await _breathe()
	_box_body(c + Vector3(W * 0.5, H * 0.5, 0), Vector3(1.6, H, D), m_pearl)
	await _breathe()
	for s in [-1.0, 1.0]:
		await _breathe()
		_box_body(c + Vector3(s * (W * 0.25 + 1.6), H * 0.5, D * 0.5), Vector3(W * 0.5 - 3.2, H, 1.6), m_pearl)
	_box_body(c + Vector3(0, H - 1.5, D * 0.5), Vector3(6.4, 3.0, 1.6), m_pearl)
	await _breathe()
	_box_body(c + Vector3(0, H + 0.5, 0), Vector3(W + 1.6, 1.2, D + 1.6), m_lav)
	await _breathe()
	var dome := ML.mesh_instance(_dome_mesh(8.0, 0.8), m_pearl)
	await _breathe()
	dome.position = c + Vector3(0, H + 1.0, 0)
	add_child(dome)
	await _windows_on(g, Vector3(W, H, D), 2, 6, 3.2)
	await _breathe()
	for s in [-1.0, 1.0]:
		await _breathe()
		_column(c + Vector3(s * 4.6, 0.1, D * 0.5 + 2.2), H, 0.6)
	# the sealed door: a carved slab that sinks into the floor
	_hall_door = Node3D.new()
	_hall_door.position = c + Vector3(0, (H - 3.0) * 0.5, D * 0.5)
	add_child(_hall_door)
	var slab := ML.mesh_instance(ML.box(Vector3(6.4, H - 3.0, 1.2)), m_lav)
	await _breathe()
	_hall_door.add_child(slab)
	for k in 3:
		await _breathe()
		var gl := ML.mesh_instance(ML.note_glyph(1.6), m_cyan_glow, false)
		gl.position = Vector3(-1.8 + k * 1.8, 0.0, 0.62)
		_hall_door.add_child(gl)
	var db := StaticBody3D.new()
	var dcs := CollisionShape3D.new()
	var dsh := BoxShape3D.new()
	dsh.size = Vector3(6.4, H - 3.0, 1.2)
	dcs.shape = dsh
	db.add_child(dcs)
	_hall_door.add_child(db)
	# inside: an altar under a shaft of gold light
	_cyl_body(c + Vector3(0, 0.4, -3.0), 1.6, 2.0, 0.8, m_lav, 16)
	await _breathe()
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.85, 0.55)
	l.light_energy = 2.5
	l.omni_range = 14.0
	l.position = c + Vector3(0, 6.0, -2.0)
	add_child(l)
	_p["hall_door"] = c + Vector3(0, 0.3, D * 0.5 + 6.0)
	_p["hall_altar"] = c + Vector3(0, 2.4, -3.0)


func _open_hall() -> void:
	if _hall_open:
		return
	_hall_open = true
	Audio.play_at("stone_grind", _hall_door.global_position, 4.0, 0.6)
	var tw := create_tween()
	tw.tween_property(_hall_door, "position:y", _hall_door.position.y - 9.5, 4.0).set_trans(Tween.TRANS_SINE)
	if _notes.has(N_KINGDOM):
		(_notes[N_KINGDOM] as Node).call("reveal")


# ================================================================ caves

func _cave_mat(tint: Color, glow: float, dark: float) -> ShaderMaterial:
	var m := ML.shader_mat("res://shaders/ocean/ocean_stone_ds.gdshader", {"tint": tint, "growth": 0.25, "sheen": 0.3, "darkness": dark, "ceiling_glow": glow})
	_stone_mats.append(m)
	return m


func _add_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, faces: PackedVector3Array) -> void:
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)
	faces.append(a)
	faces.append(b)
	faces.append(c)


func _finish_shell(st: SurfaceTool, faces: PackedVector3Array, mat: Material) -> MeshInstance3D:
	st.generate_normals()
	await _breathe()
	var mi := ML.mesh_instance(st.commit(), mat)
	await _breathe()
	add_child(mi)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	await _breathe()
	cs.shape = shape
	body.add_child(cs)
	add_child(body)
	return mi


## An arched tunnel of rock along a path over the sea floor, with an inner
## and an outer skin. Open at both ends.
func _cave_tube(path: Array, r: float, mat: Material, seed_value: int) -> void:
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = 0.18
	var pts: Array[Vector3] = []
	for k in path.size() - 1:
		await _breathe()
		var a: Vector2 = path[k]
		var b: Vector2 = path[k + 1]
		var n := maxi(int(a.distance_to(b) / 2.0), 1)
		for j in n:
			var q := a.lerp(b, float(j) / n)
			pts.append(Vector3(q.x, ground_y(q.x, q.y), q.y))
	var last: Vector2 = path[path.size() - 1]
	pts.append(Vector3(last.x, ground_y(last.x, last.y), last.y))
	var segs := 12
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces := PackedVector3Array()
	var inner: Array = []
	var outer: Array = []
	for i in pts.size():
		await _breathe()
		var c: Vector3 = pts[i]
		var t := (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)])
		t.y = 0.0
		t = t.normalized()
		var side := Vector3(-t.z, 0, t.x)
		var ri: Array = []
		var ro: Array = []
		for s in segs + 1:
			var th := float(s) / segs * PI
			var wob := 1.0 + noise.get_noise_2d(float(i) * 3.0, float(s) * 2.0) * 0.22
			var dir := side * cos(th) + Vector3.UP * sin(th) * 1.05
			var base := c + Vector3(0, -0.6, 0)
			ri.append(base + dir * r * wob)
			ro.append(base + dir * (r * wob + 2.4 + absf(noise.get_noise_2d(float(i), float(s) * 5.0)) * 1.5))
		inner.append(ri)
		outer.append(ro)
	for i in pts.size() - 1:
		await _breathe()
		for s in segs:
			var a: Vector3 = inner[i][s]
			var b: Vector3 = inner[i][s + 1]
			var c2: Vector3 = inner[i + 1][s]
			var d: Vector3 = inner[i + 1][s + 1]
			_add_tri(st, a, c2, b, faces)
			_add_tri(st, b, c2, d, faces)
			var oa: Vector3 = outer[i][s]
			var ob: Vector3 = outer[i][s + 1]
			var oc: Vector3 = outer[i + 1][s]
			var od: Vector3 = outer[i + 1][s + 1]
			_add_tri(st, oa, ob, oc, faces)
			_add_tri(st, ob, od, oc, faces)
	# rims joining the skins at both mouths
	for e in [0, pts.size() - 1]:
		await _breathe()
		for s in segs:
			var a2: Vector3 = inner[e][s]
			var b2: Vector3 = inner[e][s + 1]
			var c3: Vector3 = outer[e][s]
			var d2: Vector3 = outer[e][s + 1]
			_add_tri(st, a2, b2, c3, faces)
			_add_tri(st, b2, d2, c3, faces)
	await _finish_shell(st, faces, mat)
	await _breathe()


## A great rock dome over a flat floor, with a doorway facing `door_dir`.
func _cave_dome(c: Vector3, R: float, door_dir: Vector2, door_half: float, door_h: float, mat: Material, seed_value: int) -> void:
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = 0.9
	var rings := 14
	var segs := 48
	var door_a := atan2(door_dir.y, door_dir.x)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces := PackedVector3Array()
	var inner: Array = []
	var outer: Array = []
	for r in rings + 1:
		await _breathe()
		var ph := float(r) / rings * PI * 0.5
		var ri: Array = []
		var ro: Array = []
		for s in segs + 1:
			var th := float(s) / segs * TAU
			var dirv := Vector3(cos(th) * cos(ph), sin(ph) * 0.62, sin(th) * cos(ph))
			var wob := 1.0 + noise.get_noise_3d(dirv.x * 2.0, dirv.y * 2.0, dirv.z * 2.0) * 0.16
			ri.append(c + dirv * R * wob + Vector3(0, -1.2, 0))
			ro.append(c + dirv * (R * wob + 6.0 + absf(noise.get_noise_3d(dirv.x * 5.0, dirv.y * 5.0, dirv.z * 5.0)) * 5.0) + Vector3(0, -1.2, 0))
		inner.append(ri)
		outer.append(ro)
	for r in rings:
		await _breathe()
		for s in segs:
			var th := (float(s) + 0.5) / segs * TAU
			var dtheta := absf(wrapf(th - door_a, -PI, PI))
			var y_mid: float = ((inner[r][s] as Vector3).y + (inner[r + 1][s] as Vector3).y) * 0.5 - c.y
			if dtheta < door_half and y_mid < door_h:
				continue
			var a: Vector3 = inner[r][s]
			var b: Vector3 = inner[r][s + 1]
			var cc: Vector3 = inner[r + 1][s]
			var d: Vector3 = inner[r + 1][s + 1]
			_add_tri(st, a, b, cc, faces)
			_add_tri(st, b, d, cc, faces)
			var oa: Vector3 = outer[r][s]
			var ob: Vector3 = outer[r][s + 1]
			var oc: Vector3 = outer[r + 1][s]
			var od: Vector3 = outer[r + 1][s + 1]
			_add_tri(st, oa, oc, ob, faces)
			_add_tri(st, ob, oc, od, faces)
	# close the doorway's jambs and lintel between the skins
	for r in rings:
		await _breathe()
		for s in segs:
			var th0 := float(s) / segs * TAU
			var th1 := float(s + 1) / segs * TAU
			var in0 := absf(wrapf(th0 - door_a, -PI, PI)) < door_half
			var in1 := absf(wrapf(th1 - door_a, -PI, PI)) < door_half
			var ym: float = ((inner[r][s] as Vector3).y + (inner[r + 1][s] as Vector3).y) * 0.5 - c.y
			if ym >= door_h:
				continue
			if in0 != in1:
				var k := s + 1 if in0 else s
				var a3: Vector3 = inner[r][k]
				var b3: Vector3 = inner[r + 1][k]
				var c4: Vector3 = outer[r][k]
				var d3: Vector3 = outer[r + 1][k]
				_add_tri(st, a3, b3, c4, faces)
				_add_tri(st, b3, d3, c4, faces)
	await _finish_shell(st, faces, mat)
	await _breathe()


# ================================================================ coral, kelp and rock meshes

var _coral_mat: ShaderMaterial
var _coral_solo_mat: ShaderMaterial    # for single meshes (trees, coral on wrecks)
var _coral_meshes: Array[ArrayMesh] = []
const CORAL_TINTS := [Color(0.35, 0.95, 1.0), Color(0.75, 0.55, 1.0), Color(1.0, 0.6, 0.85), Color(0.95, 0.95, 1.0), Color(0.5, 1.0, 0.85), Color(1.0, 0.82, 0.5)]


func _tube_into(st: SurfaceTool, pts: Array[Vector3], radii: Array[float], segs: int, g0: float, g1: float) -> void:
	# a tube whose vertex alpha runs g0 -> g1 along it
	var n := pts.size()
	var rings: Array = []
	for i in n:
		var t := (pts[mini(i + 1, n - 1)] - pts[maxi(i - 1, 0)]).normalized()
		var side := t.cross(Vector3.UP)
		if side.length() < 0.01:
			side = t.cross(Vector3.RIGHT)
		side = side.normalized()
		var up := side.cross(t).normalized()
		var ring: Array = []
		for s in segs + 1:
			var a := float(s) / segs * TAU
			ring.append(pts[i] + (side * cos(a) + up * sin(a)) * radii[i])
		rings.append(ring)
	for i in n - 1:
		var ga := lerpf(g0, g1, float(i) / (n - 1))
		var gb := lerpf(g0, g1, float(i + 1) / (n - 1))
		for s in segs:
			var a: Vector3 = rings[i][s]
			var b: Vector3 = rings[i][s + 1]
			var c: Vector3 = rings[i + 1][s]
			var d: Vector3 = rings[i + 1][s + 1]
			st.set_color(Color(1, 1, 1, ga))
			st.add_vertex(a)
			st.set_color(Color(1, 1, 1, gb))
			st.add_vertex(c)
			st.set_color(Color(1, 1, 1, ga))
			st.add_vertex(b)
			st.add_vertex(b)
			st.set_color(Color(1, 1, 1, gb))
			st.add_vertex(c)
			st.add_vertex(d)
	# a glowing cap on the tip
	var tip := pts[n - 1]
	for s in segs:
		st.set_color(Color(1, 1, 1, g1))
		st.add_vertex(rings[n - 1][s])
		st.add_vertex(rings[n - 1][s + 1])
		st.add_vertex(tip + (pts[n - 1] - pts[n - 2]).normalized() * radii[n - 1])


## A branching (staghorn) colony, about `h` metres tall.
func _branch_coral(seed_value: int, h: float, spread: float = 1.0) -> ArrayMesh:
	var r := RandomNumberGenerator.new()
	r.seed = seed_value
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stack: Array = [[Vector3.ZERO, Vector3.UP, h * 0.45, 0.13 * h, 0]]
	while not stack.is_empty():
		var b: Array = stack.pop_back()
		var start: Vector3 = b[0]
		var dir: Vector3 = b[1]
		var length: float = b[2]
		var rad: float = b[3]
		var depth: int = b[4]
		var pts: Array[Vector3] = []
		var radii: Array[float] = []
		var p := start
		var d := dir
		for k in 5:
			pts.append(p)
			radii.append(lerpf(rad, rad * 0.62, k / 4.0))
			d = (d + Vector3(r.randf_range(-0.25, 0.25), 0.08, r.randf_range(-0.25, 0.25)) * spread).normalized()
			p += d * length / 4.0
		var g0 := clampf(float(depth) * 0.3, 0.0, 1.0)
		var g1 := 1.0 if depth >= 2 else clampf(float(depth + 1) * 0.35, 0.0, 1.0)
		_tube_into(st, pts, radii, 6, g0 * 0.4, g1 * (1.0 if depth >= 2 else 0.5))
		if depth < 3:
			var kids := r.randi_range(2, 3)
			for c in kids:
				var nd := (d + Vector3(r.randf_range(-0.9, 0.9), r.randf_range(0.1, 0.6), r.randf_range(-0.9, 0.9)) * spread).normalized()
				stack.append([p, nd, length * r.randf_range(0.6, 0.78), rad * 0.62, depth + 1])
	st.generate_normals()
	return st.commit()


## A cluster of tube coral: open pipes with glowing lips.
func _tube_coral(seed_value: int) -> ArrayMesh:
	var r := RandomNumberGenerator.new()
	r.seed = seed_value
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in r.randi_range(5, 9):
		var base := Vector3(r.randf_range(-0.5, 0.5), 0, r.randf_range(-0.5, 0.5))
		var h := r.randf_range(0.6, 1.8)
		var lean := Vector3(r.randf_range(-0.3, 0.3), 1.0, r.randf_range(-0.3, 0.3)).normalized()
		var pts: Array[Vector3] = [base, base + lean * h * 0.5, base + lean * h]
		var rr := r.randf_range(0.1, 0.2)
		var radii: Array[float] = [rr * 0.8, rr, rr * 1.2]
		_tube_into(st, pts, radii, 8, 0.1, 1.0)
	st.generate_normals()
	return st.commit()


## A flat sea fan: a lattice of thin branches in one plane.
func _fan_coral(seed_value: int) -> ArrayMesh:
	var r := RandomNumberGenerator.new()
	r.seed = seed_value
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 9:
		var a := lerpf(-1.0, 1.0, float(k) / 8.0)
		var pts: Array[Vector3] = []
		var radii: Array[float] = []
		for j in 5:
			var t := float(j) / 4.0
			pts.append(Vector3(sin(a) * t * 1.5 + r.randf_range(-0.05, 0.05), cos(a) * t * 2.0 + t * 0.3, 0))
			radii.append(lerpf(0.06, 0.02, t))
		_tube_into(st, pts, radii, 4, 0.2, 0.9)
	st.generate_normals()
	return st.commit()


func _kelp_mesh(h: float) -> ArrayMesh:
	# a ribbon that twists as it rises, with blades along it
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 14
	for i in n:
		var t0 := float(i) / n
		var t1 := float(i + 1) / n
		var w0 := 0.18 + 0.22 * sin(t0 * PI)
		var w1 := 0.18 + 0.22 * sin(t1 * PI)
		var a0 := t0 * 5.0
		var a1 := t1 * 5.0
		var p0 := Vector3(sin(t0 * 3.0) * 0.4, t0 * h, cos(t0 * 2.0) * 0.3)
		var p1 := Vector3(sin(t1 * 3.0) * 0.4, t1 * h, cos(t1 * 2.0) * 0.3)
		var s0 := Vector3(cos(a0), 0, sin(a0)) * w0
		var s1 := Vector3(cos(a1), 0, sin(a1)) * w1
		st.set_uv(Vector2(0, t0))
		st.add_vertex(p0 - s0)
		st.set_uv(Vector2(0, t1))
		st.add_vertex(p1 - s1)
		st.set_uv(Vector2(1, t0))
		st.add_vertex(p0 + s0)
		st.add_vertex(p0 + s0)
		st.set_uv(Vector2(0, t1))
		st.add_vertex(p1 - s1)
		st.set_uv(Vector2(1, t1))
		st.add_vertex(p1 + s1)
	st.generate_normals()
	return st.commit()


func _coral_items(c: Vector2, radius: float, count: int, scale_min: float, scale_max: float, sink: float = 0.1) -> Array:
	var items := []
	for k in count:
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf()) * radius
		var p := c + Vector2(cos(a), sin(a)) * r
		if not _is_clear(p, 1.0):
			continue
		var s := rng.randf_range(scale_min, scale_max)
		var tint: Color = CORAL_TINTS[rng.randi() % CORAL_TINTS.size()]
		var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * s), ground_v(p, -sink))
		items.append([xf, tint])
	return items


func _scatter_coral(c: Vector2, radius: float, density: float) -> void:
	_ensure_coral()
	await _breathe()
	var area := PI * radius * radius
	for k in _coral_meshes.size():
		await _breathe()
		var n := int(area * density / 100.0 / _coral_meshes.size())
		var items := _coral_items(c, radius, n, 0.6, 1.6)
		var mmis := FL.scatter(self, _coral_meshes[k], _coral_mat, items, false, 110.0)
		for m in mmis:
			grass_instances.append(m)
			grass_full_counts.append(m.multimesh.instance_count)


func _ensure_coral() -> void:
	if _coral_meshes.is_empty():
		_coral_mat = ML.shader_mat("res://shaders/ocean/coral.gdshader")
		_coral_solo_mat = ML.shader_mat("res://shaders/ocean/coral.gdshader", {"instance_tint": false})
		for k in 4:
			_coral_meshes.append(_branch_coral(700 + k, 2.4, 1.0))
		_coral_meshes.append(_tube_coral(810))
		_coral_meshes.append(_tube_coral(811))
		_coral_meshes.append(_fan_coral(820))


## A giant coral tree: a thick branching trunk with glowing crowns.
func _coral_tree(c: Vector2, h: float, seed_value: int, tint: Color) -> Vector3:
	_ensure_coral()
	var base := ground_v(c, -0.4)
	var mesh := _branch_coral(seed_value, h, 0.65)
	var mi := ML.mesh_instance(mesh, _coral_solo_mat)
	mi.position = base
	add_child(mi)
	# the tree's colour comes through the vertex colour (white): tint it
	_tint_mesh(mi, tint)
	# a solid trunk to climb on
	_cyl_body(base + Vector3(0, h * 0.22, 0), h * 0.07, h * 0.12, h * 0.45, ML.std(Color(0, 0, 0)), 8).visible = false
	return base + Vector3(0, h * 0.45, 0)


func _tint_mesh(mi: MeshInstance3D, tint: Color) -> void:
	var src := mi.mesh as ArrayMesh
	var arrays := src.surface_get_arrays(0)
	var cols: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	for i in cols.size():
		cols[i] = Color(tint.r, tint.g, tint.b, cols[i].a)
	arrays[Mesh.ARRAY_COLOR] = cols
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mi.mesh = m


func _rock(p: Vector3, size: float, seed_value: int, squash: float = 0.8, solid: bool = true) -> MeshInstance3D:
	var mi := ML.mesh_instance(ML.lumpy_blob(size, seed_value, 0.32, 10, 16, squash), m_rock)
	mi.position = p
	mi.rotation.y = rng.randf() * TAU
	add_child(mi)
	if solid:
		var b := StaticBody3D.new()
		b.position = p
		var cs := CollisionShape3D.new()
		var sh := SphereShape3D.new()
		sh.radius = size * 0.85 * minf(squash, 1.0)
		cs.shape = sh
		b.add_child(cs)
		add_child(b)
	return mi


# ================================================================ the Luminous Coral Gardens

func _build_gardens() -> void:
	await _scatter_coral(GARDEN_C, 72.0, 10.0)
	await _breathe()
	await _scatter_coral(GARDEN_C + Vector2(-40, -40), 30.0, 5.0)
	await _breathe()
	# giant coral trees
	var top := _coral_tree(CORAL_TREE, 34.0, 901, Color(0.35, 0.95, 1.0))
	await _breathe()
	_coral_tree(Vector2(146, 86), 24.0, 902, Color(0.75, 0.55, 1.0))
	await _breathe()
	_coral_tree(Vector2(202, 92), 20.0, 903, Color(1.0, 0.6, 0.85))
	await _breathe()
	var t4 := _coral_tree(Vector2(140, 36), 22.0, 904, Color(0.95, 0.95, 1.0))
	await _breathe()
	# the crown shelf of the great tree, where the note E waits
	var shelf_c := ground_v(CORAL_TREE, 24.5)
	_cyl_body(shelf_c, 5.2, 4.2, 1.4, m_lav, 18)
	await _breathe()
	var shelf_top := shelf_c + Vector3(0, 0.75, 0)
	var crown_light := OmniLight3D.new()
	crown_light.light_color = Color(0.4, 0.95, 1.0)
	crown_light.light_energy = 2.0
	crown_light.omni_range = 12.0
	crown_light.position = shelf_top + Vector3(0, 3, 0)
	add_child(crown_light)
	_p["shelf_top"] = shelf_top
	_p["tree_top"] = top
	# the giant flowers that spiral up around the tree
	var steps := [[0.0, 5.5, 5], [1.4, 10.5, 6], [2.8, 15.5, 5], [4.2, 20.5, 6]]
	for s in steps:
		await _breathe()
		var a: float = s[0]
		var fp := CORAL_TREE + Vector2(cos(a), sin(a)) * 10.0
		var f := Flower.new()
		f.note = s[2]
		f.height = float(s[1]) + ground_y(CORAL_TREE.x, CORAL_TREE.y) - ground_y(fp.x, fp.y)
		f.position = ground_v(fp, -0.2)
		add_child(f)
		_flowers.append(f)
		f.opened.connect(func() -> void:
			if not GameState.get_meta("hint_flower", false):
				GameState.set_meta("hint_flower", true)
				GameState.show_message("The flower unfurls into a platform! Each bud opens to its own note:\nwatch the colour of its petals.", 5.0))
	# a bonus flower (D) up to the white tree's crown, where a pearl hides
	var bonus := Flower.new()
	bonus.note = 1
	bonus.height = 9.0
	bonus.pitch_need = -1     # this one only opens to a LOW D on the trumpet
	bonus.position = ground_v(Vector2(140, 36) + Vector2(7, 0), -0.2)
	add_child(bonus)
	_flowers.append(bonus)
	var crown2 := t4 + Vector3(0, 0.5, 0)
	_cyl_body(crown2, 2.6, 2.0, 0.8, m_lav, 12)
	await _breathe()
	_p["tree4_crown"] = crown2 + Vector3(0, 0.45, 0)
	# decorative closed buds of every colour around the gardens
	for k in 10:
		await _breathe()
		var a := rng.randf() * TAU
		var fp := GARDEN_C + Vector2(cos(a), sin(a)) * rng.randf_range(20.0, 60.0)
		if not _is_clear(fp, 3.0):
			continue
		var f2 := Flower.new()
		f2.note = [5, 6, 8, 1, 2, 7, 9][k % 7]
		f2.height = rng.randf_range(3.0, 6.0)
		f2.radius = 1.8
		if k in [1, 4, 7]:
			f2.pitch_need = 1 if k != 4 else -1
		f2.position = ground_v(fp, -0.2)
		add_child(f2)
		_flowers.append(f2)
	# the coral tunnel through the reef ridge, toward the kingdom
	var tunnel_mat := _cave_mat(Color(0.85, 0.62, 0.8), 1.6, 0.35)
	await _breathe()
	await _cave_tube([Vector2(146, 18), Vector2(132, 8), Vector2(118, -2), Vector2(106, -8)], 5.0, tunnel_mat, 31)
	await _breathe()
	_p["coral_tunnel"] = ground_v(Vector2(126, 4), 0.3)
	await _scatter_coral(Vector2(126, 4), 9.0, 18.0)
	await _breathe()
	for k in 3:
		await _breathe()
		var l := OmniLight3D.new()
		l.light_color = [Color(1.0, 0.6, 0.85), Color(0.4, 0.95, 1.0), Color(0.75, 0.55, 1.0)][k]
		l.light_energy = 1.4
		l.omni_range = 9.0
		l.position = ground_v(Vector2(146, 18).lerp(Vector2(106, -8), (k + 0.5) / 3.0), 3.0)
		add_child(l)
	# anemones: bright clusters of tentacles
	var anem := _anemone_mesh()
	await _breathe()
	var items := _coral_items(GARDEN_C, 60.0, 90, 0.8, 1.6, 0.0)
	await _breathe()
	FL.scatter(self, anem, _coral_mat, items, false, 90.0)
	await _breathe()


func _anemone_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r := RandomNumberGenerator.new()
	r.seed = 77
	for k in 22:
		var a := r.randf() * TAU
		var rr := r.randf_range(0.05, 0.35)
		var base := Vector3(cos(a) * rr, 0.25, sin(a) * rr)
		var out := Vector3(cos(a), 1.6, sin(a)).normalized()
		var pts: Array[Vector3] = [base, base + out * 0.35 + Vector3(0, 0.05, 0), base + out * 0.7 + Vector3(cos(a), 0, sin(a)) * 0.15]
		var radii: Array[float] = [0.05, 0.04, 0.02]
		_tube_into(st, pts, radii, 5, 0.4, 1.0)
	var body_pts: Array[Vector3] = [Vector3.ZERO, Vector3(0, 0.15, 0), Vector3(0, 0.28, 0)]
	var body_r: Array[float] = [0.35, 0.42, 0.38]
	_tube_into(st, body_pts, body_r, 10, 0.0, 0.3)
	st.generate_normals()
	return st.commit()


# ================================================================ the Tidewind Shoals

func _build_shoals() -> void:
	# a kelp forest swaying over the dunes
	var kelp_mat := ML.shader_mat("res://shaders/ocean/kelp.gdshader")
	await _breathe()
	var meshes := [_kelp_mesh(9.0), _kelp_mesh(14.0), _kelp_mesh(19.0)]
	await _breathe()
	for k in meshes.size():
		await _breathe()
		var items := []
		for j in 260:
			var a := rng.randf() * TAU
			var r := sqrt(rng.randf()) * 62.0
			var p := SHOAL_C + Vector2(cos(a), sin(a)) * r
			if p.distance_to(GROTTO_C) < 20.0 or not _is_clear(p, 1.0):
				continue
			var s := rng.randf_range(0.7, 1.25)
			items.append([Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(1, s, 1)), ground_v(p, -0.2)), Color(1, 1, 1)])
		var mmis := FL.scatter(self, meshes[k], kelp_mat, items, false, 120.0)
		for m in mmis:
			grass_instances.append(m)
			grass_full_counts.append(m.multimesh.instance_count)
	# kelp also sways around the arrival shelf
	var items2 := []
	for j in 120:
		await _breathe()
		var a := rng.randf() * TAU
		var p := SPAWN + Vector2(cos(a), sin(a)) * rng.randf_range(18.0, 45.0)
		items2.append([Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(1, rng.randf_range(0.6, 1.1), 1)), ground_v(p, -0.2)), Color(1, 1, 1)])
	FL.scatter(self, meshes[1], kelp_mat, items2, false, 110.0)
	await _breathe()
	# rock stacks rising out of the sand
	for k in 12:
		await _breathe()
		var a := rng.randf() * TAU
		var p := SHOAL_C + Vector2(cos(a), sin(a)) * rng.randf_range(15.0, 58.0)
		if p.distance_to(GROTTO_C) < 22.0 or not _is_clear(p, 3.0):
			continue
		var y := ground_y(p.x, p.y)
		for j in rng.randi_range(2, 4):
			_rock(Vector3(p.x + rng.randf_range(-1, 1), y + 2.0 + j * 4.2, p.y + rng.randf_range(-1, 1)), rng.randf_range(2.6, 3.6) - j * 0.3, 3000 + k * 10 + j, 0.9)
	# the grotto: a little dome of rock, its mouth buried under a drift of sand
	var G := ground_v(GROTTO_C, 0.0)
	await _cave_dome(G, 12.0, Vector2(1, 0), 0.42, 6.5, _cave_mat(Color(0.5, 0.52, 0.62), 1.8, 0.45), 91)
	await _breathe()
	_dune = Node3D.new()
	_dune.position = G + Vector3(12.5, 0.0, 0)
	add_child(_dune)
	var sand := ML.std(Color(0.82, 0.8, 0.78), 1.0)
	await _breathe()
	var mound := ML.mesh_instance(ML.lumpy_blob(7.5, 4400, 0.18, 12, 18, 0.65), sand)
	await _breathe()
	_dune.add_child(mound)
	var db := StaticBody3D.new()
	var dcs := CollisionShape3D.new()
	var dsh := SphereShape3D.new()
	dsh.radius = 6.5
	dcs.shape = dsh
	db.add_child(dcs)
	_dune.add_child(db)
	var gl := OmniLight3D.new()
	gl.light_color = Color(1.0, 0.68, 0.32)
	gl.light_energy = 1.8
	gl.omni_range = 10.0
	gl.position = G + Vector3(-3, 4, 0)
	add_child(gl)
	_p["grotto_note"] = G + Vector3(-3.5, 1.8, 0)
	_p["grotto_mouth"] = G + Vector3(22.0, 0.4, 0)
	# three current chimes around the drift: their currents blow it away
	var specs := [[Vector2(-158, 30), [5, 6, 6]], [Vector2(-168, 66), [6, 5, 5]], [Vector2(-170, -4), [5, 5, 6]]]
	var target := GROTTO_C + Vector2(12.5, 0)
	for s in specs:
		await _breathe()
		var cp: Vector2 = s[0]
		var ch := Chime.new()
		ch.phrase = s[1]
		if (s[1] as Array) == [5, 5, 6]:
			# the southern chime's phrase must be played HIGH, middle, LOW on the trumpet
			ch.pitches = [1, 0, -1]
		ch.stone_mat = m_lav
		var dv := target - cp
		ch.flow_dir = Vector3(dv.x, 0, dv.y).normalized()
		ch.flow_length = dv.length() - 4.0
		ch.position = ground_v(cp, -0.2)
		ch.rotation.y = atan2(dv.x, dv.y)
		add_child(ch)
		_chimes.append(ch)
		ch.activated.connect(_on_chime)
	_p["chime_0"] = ground_v(specs[0][0] + Vector2(4, 0), 0.3)


func _on_chime() -> void:
	var n := 0
	for c in _chimes:
		if c.call("is_active"):
			n += 1
	if n < _chimes.size():
		GameState.show_message("A current wakes and rushes toward the sand drift by the cliffs.   (%d / 3 chimes)\nRide it: it carries you along." % n, 4.5)
	else:
		_clear_dune()
	GameState.objectives_changed.emit()


func _clear_dune() -> void:
	if _grotto_open:
		return
	_grotto_open = true
	GameState.show_message("The three currents meet and blow the drift apart!\nA grotto opens in the rock behind it.", 5.0)
	Audio.play_at("gust", _dune.global_position, 4.0, 0.6)
	FX.smoke_puff(self, _dune.global_position + Vector3(0, 2, 0), 7.0, Color(0.85, 0.83, 0.8), 40)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_dune, "scale", Vector3(1.6, 0.05, 1.6), 3.0).set_trans(Tween.TRANS_SINE)
	tw.tween_property(_dune, "position:y", _dune.position.y - 1.5, 3.0)
	tw.chain().tween_callback(func() -> void:
		for c in _dune.get_children():
			if c is StaticBody3D:
				c.queue_free())


# ================================================================ the Ship Graveyard

func _hull_mesh(length: float, beam: float, depth: float) -> ArrayMesh:
	# an open hull: U-shaped ribs along the length, narrowing to bow and stern
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nl := 18
	var nc := 10
	var rows: Array = []
	for i in nl + 1:
		var u := float(i) / nl
		var z := (u - 0.5) * length
		var taper := pow(sin(clampf(u * 1.08, 0.0, 1.0) * PI), 0.55)
		var row: Array = []
		for j in nc + 1:
			var th := lerpf(-PI * 0.5, PI * 0.5, float(j) / nc)
			row.append(Vector3(sin(th) * beam * 0.5 * maxf(taper, 0.06), -cos(th) * depth * (0.35 + 0.65 * maxf(taper, 0.1)) + (1.0 - taper) * depth * 0.35, z))
		rows.append(row)
	for i in nl:
		for j in nc:
			var a: Vector3 = rows[i][j]
			var b: Vector3 = rows[i][j + 1]
			var c: Vector3 = rows[i + 1][j]
			var d: Vector3 = rows[i + 1][j + 1]
			st.add_vertex(a)
			st.add_vertex(b)
			st.add_vertex(c)
			st.add_vertex(b)
			st.add_vertex(d)
			st.add_vertex(c)
	st.generate_normals()
	return st.commit()


func _hull_mat() -> ShaderMaterial:
	return _cave_mat(Color(0.62, 0.52, 0.46), 0.0, 0.0)


## A small wreck: a broken hull rolled on its side, or just its ribs.
func _wreck(c: Vector2, yaw: float, length: float, ribs_only: bool) -> Node3D:
	var g := Node3D.new()
	g.position = ground_v(c, 0.8)
	g.rotation = Vector3(rng.randf_range(-0.12, 0.12), yaw, rng.randf_range(0.4, 1.1) * (1.0 if rng.randf() < 0.5 else -1.0) * (0.3 if ribs_only else 1.0))
	add_child(g)
	if ribs_only:
		for k in 9:
			var rib := ML.mesh_instance(ML.torus(length * 0.13, length * 0.15), m_wood)
			rib.position = Vector3(0, 0, (float(k) / 8.0 - 0.5) * length)
			rib.rotation.x = PI * 0.5
			rib.scale = Vector3(1.0 - absf(float(k) / 8.0 - 0.5) * 0.8, 1.3, 1)
			g.add_child(rib)
		var keel := ML.mesh_instance(ML.box(Vector3(0.6, 0.6, length)), m_wood)
		keel.position = Vector3(0, -length * 0.13, 0)
		g.add_child(keel)
	else:
		var hull := ML.mesh_instance(_hull_mesh(length, length * 0.3, length * 0.18), _hull_mat())
		g.add_child(hull)
		var mast := ML.mesh_instance(ML.cylinder(0.25, 0.32, length * 0.5, 8), m_wood)
		mast.position = Vector3(0, length * 0.2, length * 0.05)
		mast.rotation.x = 0.3
		g.add_child(mast)
		ML.make_solid_convex(mast)
	# coral has taken root on it
	_ensure_coral()
	for k in 4:
		var cm := ML.mesh_instance(_coral_meshes[k % 4], _coral_solo_mat)
		cm.position = Vector3(rng.randf_range(-1, 1), 0.2, rng.randf_range(-length * 0.35, length * 0.35))
		cm.scale = Vector3.ONE * rng.randf_range(0.5, 0.9)
		g.add_child(cm)
	var b := StaticBody3D.new()
	b.transform = g.transform
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(length * 0.28, length * 0.14, length * 0.9)
	cs.shape = sh
	cs.position = Vector3(0, -length * 0.06, 0)
	b.add_child(cs)
	add_child(b)
	return g


func _anchor(p: Vector3, yaw: float, s: float) -> void:
	var g := Node3D.new()
	g.position = p
	g.rotation = Vector3(0, yaw, 0.35)
	g.scale = Vector3.ONE * s
	add_child(g)
	var iron := ML.std(Color(0.3, 0.28, 0.3), 0.6, 0.6)
	await _breathe()
	var shank := ML.mesh_instance(ML.cylinder(0.25, 0.25, 6.0, 10), iron)
	await _breathe()
	shank.position = Vector3(0, 3.0, 0)
	g.add_child(shank)
	ML.make_solid_convex(shank)
	await _breathe()
	var crown := ML.mesh_instance(ML.torus(1.8, 2.25), iron)
	await _breathe()
	crown.rotation.x = PI * 0.5
	crown.position = Vector3(0, 1.4, 0)
	crown.scale = Vector3(1, 1, 1)
	g.add_child(crown)
	ML.make_solid(crown)
	await _breathe()
	var stock := ML.mesh_instance(ML.box(Vector3(4.4, 0.35, 0.35)), iron)
	await _breathe()
	stock.position = Vector3(0, 5.4, 0)
	stock.rotation.y = PI * 0.5
	g.add_child(stock)
	ML.make_solid_convex(stock)
	await _breathe()
	var ring := ML.mesh_instance(ML.torus(0.4, 0.62), iron)
	await _breathe()
	ring.position = Vector3(0, 6.3, 0)
	ring.rotation.z = PI * 0.5
	g.add_child(ring)
	# a chain trailing off across the sand
	var start := p + Vector3(0, 6.0 * s, 0).rotated(Vector3.FORWARD, 0.35)
	var dirv := Vector3(cos(yaw), 0, sin(yaw))
	for k in 26:
		await _breathe()
		var t := float(k) / 25.0
		var q := start + dirv * t * 14.0 * s
		q.y = lerpf(start.y, ground_y(q.x, q.z) + 0.25, sqrt(t))
		var link := ML.mesh_instance(ML.torus(0.18 * s, 0.32 * s), iron)
		link.position = q
		link.rotation = Vector3(0, yaw, PI * 0.5 * float(k % 2))
		add_child(link)


func _galleon(c: Vector2, yaw: float) -> void:
	var L := 44.0
	var B := 13.0
	var D := 7.5
	var g := Node3D.new()
	var deck_y := ground_y(c.x, c.y) + 4.2
	g.position = Vector3(c.x, deck_y, c.y)
	g.rotation = Vector3(0.0, yaw, 0.05)
	add_child(g)
	var hull := ML.mesh_instance(_hull_mesh(L, B, D), _hull_mat())
	await _breathe()
	g.add_child(hull)
	var deck_mat := m_wood
	# the deck, gunwales and the stern castle (all solid)
	var solids: Array = [
		[Vector3(0, -0.2, -2.0), Vector3(B * 0.82, 0.4, L * 0.72)],
		[Vector3(-B * 0.42, 0.7, -2.0), Vector3(0.5, 1.4, L * 0.7)],
		[Vector3(B * 0.42, 0.7, -2.0), Vector3(0.5, 1.4, L * 0.7)],
	]
	var stern_z := L * 0.3
	var room_w := 9.0
	var room_d := 9.0
	var room_h := 5.5
	solids.append([Vector3(0, -0.2, stern_z), Vector3(room_w + 0.4, 0.4, room_d + 0.4)])
	solids.append([Vector3(0, room_h * 0.5, stern_z + room_d * 0.5), Vector3(room_w, room_h, 0.5)])
	solids.append([Vector3(-room_w * 0.5, room_h * 0.5, stern_z), Vector3(0.5, room_h, room_d)])
	solids.append([Vector3(room_w * 0.5, room_h * 0.5, stern_z), Vector3(0.5, room_h, room_d)])
	for s in [-1.0, 1.0]:
		await _breathe()
		solids.append([Vector3(s * (room_w * 0.25 + 1.0), room_h * 0.5, stern_z - room_d * 0.5), Vector3(room_w * 0.5 - 2.0, room_h, 0.5)])
	solids.append([Vector3(0, room_h + 0.2, stern_z), Vector3(room_w + 0.6, 0.4, room_d + 0.6)])
	for sd in solids:
		await _breathe()
		var mi := ML.mesh_instance(ML.box(sd[1]), deck_mat)
		mi.position = sd[0]
		g.add_child(mi)
		var b := StaticBody3D.new()
		b.position = sd[0]
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = sd[1]
		cs.shape = sh
		b.add_child(cs)
		g.add_child(b)
	# glowing stern windows
	for k in 5:
		await _breathe()
		var w := ML.mesh_instance(ML.box(Vector3(1.0, 1.4, 0.1)), m_window, false)
		w.position = Vector3(-3.6 + k * 1.8, 3.0, stern_z + room_d * 0.5 + 0.3)
		g.add_child(w)
	# masts, broken, with a tattered sail or two
	var sail_mat := StandardMaterial3D.new()
	sail_mat.albedo_color = Color(0.78, 0.74, 0.9, 0.55)
	sail_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sail_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	sail_mat.roughness = 0.9
	for k in 3:
		await _breathe()
		var mz := -L * 0.3 + k * L * 0.22
		var mh: float = [22.0, 15.0, 9.0][k]
		var mast := ML.mesh_instance(ML.cylinder(0.32, 0.5, mh, 10), m_wood)
		mast.position = Vector3(0, mh * 0.5, mz)
		mast.rotation.z = [0.04, -0.12, 0.0][k]
		if k == 2:
			mast.rotation.x = -0.32
		g.add_child(mast)
		ML.make_solid_convex(mast)
		if k < 2:
			var yard := ML.mesh_instance(ML.cylinder(0.15, 0.15, 9.0, 6), m_wood)
			yard.rotation.z = PI * 0.5
			yard.position = Vector3(0, mh * 0.78, mz)
			g.add_child(yard)
			var sail := ML.mesh_instance(ML.quad(8.0, mh * 0.5), sail_mat, false)
			sail.position = Vector3(0, mh * 0.52, mz + 0.4)
			sail.rotation.x = 0.12
			g.add_child(sail)
	var nest := ML.mesh_instance(ML.torus(0.9, 1.3), m_wood)
	await _breathe()
	nest.position = Vector3(0, 18.5, -L * 0.3)
	g.add_child(nest)
	ML.make_solid(nest)
	await _breathe()
	# the figurehead: a carved siren at the bow
	var fig := ML.mesh_instance(ML.lathe([Vector2(0.5, 0), Vector2(0.6, 1.0), Vector2(0.4, 2.2), Vector2(0.0, 2.6)], 12), m_pearl)
	await _breathe()
	fig.position = Vector3(0, -0.5, -L * 0.5 + 0.5)
	fig.rotation.x = -0.9
	g.add_child(fig)
	# the treasure room's door (a timber hatch that swings down)
	_treasure_door = Node3D.new()
	_treasure_door.position = Vector3(0, 0.0, stern_z - room_d * 0.5)
	g.add_child(_treasure_door)
	var door := ML.mesh_instance(ML.box(Vector3(4.0, room_h, 0.4)), m_wood)
	await _breathe()
	door.position = Vector3(0, room_h * 0.5, 0)
	_treasure_door.add_child(door)
	var lock_glyph := ML.mesh_instance(ML.note_glyph(1.2), m_cyan_glow, false)
	await _breathe()
	lock_glyph.position = Vector3(-0.2, room_h * 0.5, -0.25)
	lock_glyph.rotation.y = PI
	_treasure_door.add_child(lock_glyph)
	var tdb := StaticBody3D.new()
	var tdcs := CollisionShape3D.new()
	var tdsh := BoxShape3D.new()
	tdsh.size = Vector3(4.0, room_h, 0.4)
	tdcs.shape = tdsh
	tdcs.position = Vector3(0, room_h * 0.5, 0)
	tdb.add_child(tdcs)
	_treasure_door.add_child(tdb)
	# treasure: chests and heaps of gold, lit warm
	for k in 3:
		await _breathe()
		var chest := ML.mesh_instance(ML.box(Vector3(1.6, 1.0, 1.0)), m_wood)
		chest.position = Vector3(-2.8 + k * 2.8, 0.5, stern_z + 2.8)
		g.add_child(chest)
		var lid := ML.mesh_instance(ML.box(Vector3(1.7, 0.2, 1.1)), m_gold)
		lid.position = chest.position + Vector3(0, 0.6, -0.3)
		lid.rotation.x = -0.8
		g.add_child(lid)
		var heap := ML.mesh_instance(ML.sphere(0.9, 16, 8), m_gold)
		heap.scale = Vector3(1.2, 0.35, 1.0)
		heap.position = chest.position + Vector3(0.6, -0.3, -1.6)
		g.add_child(heap)
	var tl := OmniLight3D.new()
	tl.light_color = Color(1.0, 0.8, 0.45)
	tl.light_energy = 2.2
	tl.omni_range = 9.0
	tl.position = Vector3(0, 3.5, stern_z)
	g.add_child(tl)
	_p["treasure"] = g.to_global(Vector3(0, 1.6, stern_z + 0.5))
	_p["bell"] = g.to_global(Vector3(3.0, 0.2, stern_z - room_d * 0.5 - 4.0))
	_p["galleon_deck"] = g.to_global(Vector3(0, 0.4, -6.0))
	_p["galleon_side"] = ground_v(c + Vector2(cos(yaw), -sin(yaw)) * 14.0, 0.4)
	# the ship's bell: the song the sirens left behind opens the room
	var bell := ML.mesh_instance(_dome_mesh(0.9, 1.4), m_gold)
	await _breathe()
	bell.position = g.to_local(_p["bell"]) + Vector3(0, 2.2, 0)
	g.add_child(bell)
	var post := ML.mesh_instance(ML.box(Vector3(0.3, 3.2, 0.3)), m_wood)
	await _breathe()
	post.position = g.to_local(_p["bell"]) + Vector3(0, 1.6, 0.6)
	g.add_child(post)


func _build_graveyard() -> void:
	await _galleon(GALLEON_C, 0.6)
	await _breathe()
	# lesser wrecks around it; three of them hold a siren's conch
	var spots := [[Vector2(-118, -132), 0.9, 16.0, false], [Vector2(-182, -112), -0.4, 14.0, true], [Vector2(-128, -178), 2.1, 18.0, false],
		[Vector2(-196, -150), 1.6, 12.0, true], [Vector2(-140, -104), -1.2, 13.0, false], [Vector2(-104, -160), 0.3, 11.0, true]]
	var shell_at := [0, 2, 4]
	var frags := [[5, 6], [2, 5], [1, 6]]
	var roman := ["I", "II", "III"]
	for k in spots.size():
		await _breathe()
		var s: Array = spots[k]
		var w := _wreck(s[0], s[1], s[2], s[3])
		var idx := shell_at.find(k)
		if idx >= 0:
			var sh := Shell.new()
			sh.notes = frags[idx]
			sh.index = idx
			sh.title = "Siren's song  -  fragment %s" % roman[idx]
			sh.position = ground_v(s[0] + Vector2(cos(float(s[1]) + 1.6), sin(float(s[1]) + 1.6)) * 4.5, 0.0)
			add_child(sh)
			_shells.append(sh)
			sh.learned.connect(_on_fragment)
		_p["wreck_%d" % k] = w.global_position
	# the song lock at the bell (its letters stay hidden until the fragments are found)
	_song_lock = SongLock.new()
	_song_lock.phrase = [5, 6, 2, 5, 1, 6]
	_song_lock.hidden = true
	_song_lock.radius = 12.0
	_song_lock.show_height = 4.6
	_song_lock.position = _p["bell"]
	add_child(_song_lock)
	_song_lock.solved.connect(_open_treasure)
	for k in 5:
		await _breathe()
		var a := rng.randf() * TAU
		var p := GRAVE_C + Vector2(cos(a), sin(a)) * rng.randf_range(20.0, 62.0)
		await _anchor(ground_v(p, -0.6), rng.randf() * TAU, rng.randf_range(0.8, 1.6))
	# a hidden cave under the rocks to the south-east
	var cave_mat := _cave_mat(Color(0.42, 0.44, 0.52), 1.4, 0.5)
	await _breathe()
	await _cave_tube([Vector2(-96, -172), Vector2(-104, -186), Vector2(-116, -196), Vector2(-130, -200)], 4.2, cave_mat, 51)
	await _breathe()
	_p["grave_cave"] = ground_v(Vector2(-112, -192), 0.3)
	for k in 30:
		await _breathe()
		var a := rng.randf() * TAU
		var p := GRAVE_C + Vector2(cos(a), sin(a)) * rng.randf_range(10.0, 75.0)
		if p.distance_to(GALLEON_C) < 26.0:
			continue
		_rock(ground_v(p, 0.0), rng.randf_range(1.2, 4.0), 5000 + k, rng.randf_range(0.5, 0.9), rng.randf() < 0.5)
	await _scatter_coral(GRAVE_C, 70.0, 2.5)
	await _breathe()


func _on_fragment(_index: int) -> void:
	var known := 0
	for s in _shells:
		if s.call("is_known"):
			known += 1
	if known < _shells.size():
		GameState.show_message("A fragment of a drowned song!   (%d / 3)\nThe galleon's bell might know the whole of it." % known, 4.5)
	else:
		_song_lock.call("reveal_letters")
		GameState.show_message("The three fragments fit together: A B, E A, D B.\nPlay the whole song at the galleon's bell.", 6.0)
	GameState.objectives_changed.emit()


func _open_treasure() -> void:
	if _treasure_open:
		return
	_treasure_open = true
	GameState.show_message("The bell rings out the sirens' song... the treasure room's hatch falls open!", 5.0)
	Audio.play_at("bell", _treasure_door.global_position, 2.0, 1.12)
	var tw := create_tween()
	tw.tween_property(_treasure_door, "rotation:x", -PI * 0.5, 1.6).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	if _ship_heart != null:
		_ship_heart.call("bloom")
	GameState.objectives_changed.emit()


# ================================================================ the Singing Caverns

func _crystal_mesh(h: float, r: float) -> ArrayMesh:
	# a six-sided prism with a pointed tip
	return ML.lathe([Vector2(r * 0.8, 0.0), Vector2(r, h * 0.15), Vector2(r * 0.95, h * 0.8), Vector2(0.0, h)], 6)


func _crystal_mat(col: Color, energy: float = 1.6) -> StandardMaterial3D:
	var m := CK.mat("glass", col.lightened(0.3), col, energy)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color.a = 0.72
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


func _crystal_cluster(p: Vector3, size: float, col: Color, solid: bool = false) -> void:
	var mat := _crystal_mat(col)
	await _breathe()
	for k in rng.randi_range(4, 7):
		await _breathe()
		var h := size * rng.randf_range(0.5, 1.4)
		var mi := ML.mesh_instance(_crystal_mesh(h, size * rng.randf_range(0.12, 0.22)), mat, false)
		mi.position = p + Vector3(rng.randf_range(-0.4, 0.4), 0, rng.randf_range(-0.4, 0.4)) * size
		mi.rotation = Vector3(rng.randf_range(-0.6, 0.6), rng.randf() * TAU, rng.randf_range(-0.6, 0.6))
		add_child(mi)
	if solid:
		var b := StaticBody3D.new()
		b.position = p + Vector3(0, size * 0.4, 0)
		var cs := CollisionShape3D.new()
		var sh := SphereShape3D.new()
		sh.radius = size * 0.45
		cs.shape = sh
		b.add_child(cs)
		add_child(b)


func _build_caverns() -> void:
	var C := Vector3(CAVE_C.x, CAVE_Y, CAVE_C.y)
	var door := Vector2(-1, 1).normalized()
	await _cave_dome(C, CAVE_R, door, 0.2, 11.0, m_cave, 77)
	await _breathe()
	# the narrow tunnel in, from the north-west
	var mouth := CAVE_C + door * (CAVE_R - 3.0)
	var outside := CAVE_C + door * (CAVE_R + 32.0)
	await _cave_tube([outside, outside.lerp(mouth, 0.5) + Vector2(4, 4), mouth], 5.5, m_cave, 78)
	await _breathe()
	_p["cave_mouth"] = ground_v(outside, 0.3)
	_p["cave_inside"] = ground_v(CAVE_C + door * (CAVE_R - 10.0), 0.3)
	# crystals: on the floor, the walls, hanging from the dome
	var cols := [Color(0.35, 0.95, 1.0), Color(0.75, 0.55, 1.0), Color(0.95, 0.95, 1.0), Color(1.0, 0.78, 0.45)]
	for k in 34:
		await _breathe()
		var a := rng.randf() * TAU
		var r := rng.randf_range(8.0, CAVE_R - 3.0)
		var p2 := CAVE_C + Vector2(cos(a), sin(a)) * r
		if p2.distance_to(POOL_C) < 11.0 or p2.distance_to(CAVE_C + door * (CAVE_R - 6.0)) < 9.0:
			continue
		await _crystal_cluster(ground_v(p2, -0.2), rng.randf_range(1.2, 3.6), cols[k % cols.size()], k % 3 == 0)
	for k in 18:
		await _breathe()
		var a := rng.randf() * TAU
		var r := rng.randf_range(6.0, CAVE_R * 0.75)
		var hang := Vector3(CAVE_C.x + cos(a) * r, CAVE_Y + sqrt(maxf(CAVE_R * CAVE_R - r * r, 0.0)) * 0.62 - 2.5, CAVE_C.y + sin(a) * r)
		var mi := ML.mesh_instance(_crystal_mesh(rng.randf_range(2.0, 5.0), 0.5), _crystal_mat(cols[k % 2]), false)
		mi.position = hang
		mi.rotation.x = PI
		add_child(mi)
		ML.make_solid_convex(mi)
	# lights inside (the caves glow from within)
	for k in 7:
		await _breathe()
		var a := float(k) / 7.0 * TAU
		var l := OmniLight3D.new()
		l.light_color = cols[k % cols.size()]
		l.light_energy = 1.6
		l.omni_range = 22.0
		l.position = C + Vector3(cos(a) * 22.0, 6.0, sin(a) * 22.0)
		add_child(l)
	var top_l := OmniLight3D.new()
	top_l.light_color = Color(0.6, 0.85, 1.0)
	top_l.light_energy = 1.2
	top_l.omni_range = 40.0
	top_l.position = C + Vector3(0, 18, 0)
	add_child(top_l)
	# the brine pool: a mirror of dense water lying on the cave floor
	var pool_mat := StandardMaterial3D.new()
	pool_mat.albedo_color = Color(0.06, 0.16, 0.24)
	pool_mat.metallic = 1.0
	pool_mat.roughness = 0.04
	pool_mat.emission_enabled = true
	pool_mat.emission = Color(0.1, 0.35, 0.45)
	pool_mat.emission_energy_multiplier = 0.4
	var pool := ML.mesh_instance(ML.disc(9.6, 48), pool_mat, false)
	await _breathe()
	pool.position = Vector3(POOL_C.x, CAVE_Y - 1.4, POOL_C.y)
	add_child(pool)
	var rim := ML.mesh_instance(ML.torus(9.4, 10.6), m_pearl)
	await _breathe()
	rim.position = pool.position + Vector3(0, 0.05, 0)
	rim.scale = Vector3(1, 0.25, 1)
	add_child(rim)
	ML.make_solid(rim)
	await _breathe()
	var probe := ReflectionProbe.new()
	probe.size = Vector3(CAVE_R * 2.0, 30.0, CAVE_R * 2.0)
	probe.position = C + Vector3(0, 8, 0)
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	probe.interior = true
	probe.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
	add_child(probe)
	_p["pool"] = Vector3(POOL_C.x, CAVE_Y, POOL_C.y)
	# instruments sealed inside giant crystals
	for spec in [[CAVE_C + Vector2(-20, -16), "harp", cols[0]], [CAVE_C + Vector2(24, 8), "lyre", cols[1]]]:
		await _breathe()
		var cp: Vector2 = spec[0]
		var base := ground_v(cp, -0.3)
		var cm := ML.mesh_instance(_crystal_mesh(13.0, 2.8), _crystal_mat(spec[2], 0.8), false)
		cm.position = base
		add_child(cm)
		var inst := Node3D.new()
		inst.position = base + Vector3(0, 5.0, 0)
		add_child(inst)
		var frame := ML.mesh_instance(ML.torus(1.2, 1.4), m_gold)
		frame.rotation.z = PI * 0.5 if spec[1] == "harp" else 0.0
		frame.rotation.x = 0.0 if spec[1] == "harp" else PI * 0.5
		frame.scale = Vector3(1.4, 1, 1)
		inst.add_child(frame)
		for k in 7:
			var s2 := ML.mesh_instance(ML.cylinder(0.03, 0.03, 2.0, 4), ML.emissive(spec[2], 3.0), false)
			s2.position = Vector3(0, 0, -0.9 + k * 0.3) if spec[1] == "harp" else Vector3(-0.9 + k * 0.3, 0, 0)
			inst.add_child(s2)
		var b := StaticBody3D.new()
		b.position = base + Vector3(0, 5.0, 0)
		var cs := CollisionShape3D.new()
		var sh := CylinderShape3D.new()
		sh.radius = 2.6
		sh.height = 10.0
		cs.shape = sh
		b.add_child(cs)
		add_child(b)
	# a tall crystal pillar with a flat top (a pearl waits up there)
	var pil_c := CAVE_C + Vector2(6, 26)
	var pil := ML.mesh_instance(ML.cylinder(1.8, 2.4, 12.0, 6), _crystal_mat(cols[2], 0.6), false)
	await _breathe()
	pil.position = ground_v(pil_c, 6.0)
	add_child(pil)
	_cyl_body(ground_v(pil_c, 6.0), 1.8, 2.4, 12.0, m_cave, 6).visible = false
	await _breathe()
	_p["pillar_top"] = ground_v(pil_c, 12.2)
	# four memory crystals: each sings its note and shows its place in the song
	var mem := [[CAVE_C + Vector2(-26, 10), 5, "I"], [CAVE_C + Vector2(14, -27), 2, "II"], [CAVE_C + Vector2(28, -6), 6, "III"], [CAVE_C + Vector2(-8, 30), 1, "IV"]]
	for m in mem:
		await _breathe()
		var sh2 := Shell.new()
		sh2.style = "crystal"
		sh2.notes = [m[1]]
		sh2.title = "Memory  %s" % m[2]
		sh2.trigger_range = 6.0
		sh2.position = ground_v(m[0], -0.1)
		add_child(sh2)
		_crystals.append(sh2)
		sh2.learned.connect(_on_crystal)
	# the sealed chamber at the back: a cage of crystal pillars around C#
	var cage_c := CAVE_C + Vector2(1, -1).normalized() * (CAVE_R - 11.0)
	_echo_door = Node3D.new()
	_echo_door.position = ground_v(cage_c, -0.2)
	add_child(_echo_door)
	var cm2 := _crystal_mat(Color(0.75, 0.55, 1.0), 2.0)
	await _breathe()
	for k in 10:
		await _breathe()
		var a := float(k) / 10.0 * TAU
		var pillar := ML.mesh_instance(_crystal_mesh(8.0, 0.75), cm2, false)
		pillar.position = Vector3(cos(a) * 4.2, 0, sin(a) * 4.2)
		_echo_door.add_child(pillar)
		var pb := StaticBody3D.new()
		pb.position = pillar.position + Vector3(0, 3.5, 0)
		var pcs := CollisionShape3D.new()
		var psh := CylinderShape3D.new()
		psh.radius = 0.95
		psh.height = 7.0
		pcs.shape = psh
		pb.add_child(pcs)
		_echo_door.add_child(pb)
	var lid := ML.mesh_instance(ML.cylinder(0.1, 5.0, 2.5, 10), cm2, false)
	await _breathe()
	lid.position = Vector3(0, 8.8, 0)
	_echo_door.add_child(lid)
	_p["cage"] = _echo_door.global_position + Vector3(0, 1.6, 0)
	_echo_lock = SongLock.new()
	_echo_lock.phrase = [5, 2, 6, 1]
	_echo_lock.hidden = true
	_echo_lock.radius = 14.0
	_echo_lock.show_height = 11.5
	_echo_lock.position = _echo_door.global_position + (Vector3(CAVE_C.x, CAVE_Y, CAVE_C.y) - _echo_door.global_position).normalized() * 6.0
	add_child(_echo_lock)
	_echo_lock.solved.connect(_open_cage)
	_p["cage_front"] = _echo_lock.position + Vector3(0, 0.3, 0)


func _on_crystal(_index: int) -> void:
	var known := 0
	for c in _crystals:
		if c.call("is_known"):
			known += 1
	if known == 1:
		GameState.show_message("The crystal sings its note, and the whole cavern sings it back.\nEvery note you play in here echoes...", 5.0)
	if known >= _crystals.size():
		_echo_lock.call("reveal_letters")
		GameState.show_message("Four memories: A, E, B, D. The cavern remembers a song!\nSing it to the crystal cage.", 5.5)
	GameState.objectives_changed.emit()


func _open_cage() -> void:
	if _echo_open:
		return
	_echo_open = true
	GameState.show_message("The cavern sings your song back to you... and the crystal cage melts away!", 5.0)
	Audio.play_at("shimmer", _echo_door.global_position, 4.0, 0.8)
	var tw := create_tween()
	tw.tween_property(_echo_door, "position:y", _echo_door.position.y - 9.0, 3.5).set_trans(Tween.TRANS_SINE)
	GameState.objectives_changed.emit()


# ================================================================ scattered rocks, coral and sea grass

func _build_scatter() -> void:
	# reef patches all over the sea floor
	for k in 26:
		await _breathe()
		var p := Vector2(rng.randf_range(-215, 215), rng.randf_range(-215, 215))
		if not _is_clear(p, 6.0) or p.distance_to(GARDEN_C) < 80.0:
			continue
		await _scatter_coral(p, rng.randf_range(8.0, 16.0), rng.randf_range(4.0, 9.0))
	# boulders and arches of rock
	for k in 70:
		await _breathe()
		var p := Vector2(rng.randf_range(-225, 225), rng.randf_range(-225, 225))
		if not _is_clear(p, 4.0) or p.distance_to(PALACE_C) < CITY_R + 5.0:
			continue
		_rock(ground_v(p, rng.randf_range(-0.8, 0.4)), rng.randf_range(1.4, 5.5), 6000 + k, rng.randf_range(0.45, 0.95), true)
	for k in 6:
		await _breathe()
		var p := Vector2(rng.randf_range(-200, 200), rng.randf_range(-200, 200))
		if not _is_clear(p, 12.0) or p.distance_to(PALACE_C) < CITY_R + 10.0:
			continue
		var a := rng.randf() * TAU
		var d := Vector2(cos(a), sin(a)) * 7.0
		_rock(ground_v(p + d, 3.0), 4.0, 7000 + k, 1.6)
		_rock(ground_v(p - d, 3.0), 4.0, 7100 + k, 1.6)
		var top := ML.mesh_instance(ML.lumpy_blob(5.0, 7200 + k, 0.3, 10, 16, 0.5), m_rock)
		top.position = ground_v(p, 8.5)
		top.scale = Vector3(2.2, 1.0, 1.0)
		top.rotation.y = -a
		add_child(top)
		ML.make_solid_convex(top)
	# brain coral domes
	var brain := ML.lumpy_blob(1.0, 8100, 0.12, 10, 16, 0.6)
	await _breathe()
	_ensure_coral()
	await _breathe()
	var bmat := _coral_mat.duplicate() as ShaderMaterial
	bmat.set_shader_parameter("glow", 0.25)
	bmat.set_shader_parameter("base_dark", 0.8)
	var items := []
	for k in 260:
		await _breathe()
		var p := Vector2(rng.randf_range(-220, 220), rng.randf_range(-220, 220))
		if not _is_clear(p, 1.0):
			continue
		var s := rng.randf_range(0.6, 2.2)
		var tint: Color = [Color(0.95, 0.85, 1.0), Color(0.8, 0.95, 1.0), Color(1.0, 0.85, 0.85)][k % 3]
		items.append([Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * 0.7, s)), ground_v(p, -0.3)), tint])
	FL.scatter(self, brain, bmat, items, true, 120.0)
	await _breathe()
	var brain_hull := (brain.create_convex_shape(true, true) as ConvexPolygonShape3D).points
	await _breathe()
	var brain_body := StaticBody3D.new()
	add_child(brain_body)
	for it in items:
		await _breathe()
		var bxf: Transform3D = it[0]
		if bxf.basis.get_scale().x < 0.9:
			continue
		var pts := PackedVector3Array()
		pts.resize(brain_hull.size())
		for i in brain_hull.size():
			pts[i] = bxf.basis * brain_hull[i]
		var sh := ConvexPolygonShape3D.new()
		sh.points = pts
		var bcs := CollisionShape3D.new()
		bcs.shape = sh
		bcs.position = bxf.origin
		brain_body.add_child(bcs)
	# sea grass tufts (short kelp) across the sand
	var grass_mat := ML.shader_mat("res://shaders/ocean/kelp.gdshader", {"base_color": Color(0.18, 0.38, 0.34), "tip_color": Color(0.45, 0.75, 0.6), "sway": 0.25})
	await _breathe()
	var tuft := _kelp_mesh(1.4)
	await _breathe()
	var g_items := []
	for k in 2400:
		await _breathe()
		var p := Vector2(rng.randf_range(-225, 225), rng.randf_range(-225, 225))
		if not _is_clear(p, 0.0) or _nc.get_noise_2d(p.x * 3.0, p.y * 3.0) < 0.05:
			continue
		g_items.append([Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.6, 1.4)), ground_v(p, -0.1)), Color(1, 1, 1)])
	var mmis := FL.scatter(self, tuft, grass_mat, g_items, false, 70.0)
	await _breathe()
	for m in mmis:
		await _breathe()
		grass_instances.append(m)
		grass_full_counts.append(m.multimesh.instance_count)


# ================================================================ sea life

func _fish_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var body := CK.ellipsoid(0.09, 0.14, 0.38, 6, 10)
	st.append_from(body, 0, Transform3D.IDENTITY)
	# tail fin
	st.add_vertex(Vector3(0, 0, -0.32))
	st.add_vertex(Vector3(0, 0.16, -0.55))
	st.add_vertex(Vector3(0, -0.16, -0.55))
	st.generate_normals()
	return st.commit()


func _build_life() -> void:
	# schools of fish circling over the reefs
	var fish := _fish_mesh()
	await _breathe()
	var schools := [[GARDEN_C, Color(0.4, 0.95, 1.0), 0.8], [SHOAL_C, Color(0.85, 0.9, 1.0), 0.2], [PALACE_C + Vector2(40, 60), Color(0.8, 0.65, 1.0), 0.6],
		[GRAVE_C + Vector2(20, 10), Color(0.7, 0.8, 0.85), 0.1], [SPAWN + Vector2(0, -30), Color(1.0, 0.85, 0.55), 0.4], [PALACE_C + Vector2(-60, -40), Color(0.6, 1.0, 0.9), 0.5],
		[GARDEN_C + Vector2(-30, 40), Color(1.0, 0.65, 0.85), 0.7], [Vector2(-60, 140), Color(0.85, 0.9, 1.0), 0.2], [Vector2(90, 150), Color(0.4, 0.95, 1.0), 0.6], [CAVE_C + Vector2(-60, 30), Color(0.75, 0.6, 1.0), 0.5]]
	for s in schools:
		await _breathe()
		var c: Vector2 = s[0]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = fish
		var n := rng.randi_range(28, 46)
		mm.instance_count = n
		var radius := rng.randf_range(7.0, 14.0)
		var speed := rng.randf_range(0.18, 0.32) * (1.0 if rng.randf() < 0.5 else -1.0)
		var y := ground_y(c.x, c.y) + rng.randf_range(4.0, 9.0)
		for i in n:
			var off := Vector3(rng.randf_range(-1.6, 1.6), rng.randf_range(-1.2, 1.2), rng.randf_range(-1.6, 1.6))
			mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * rng.randf_range(0.8, 1.5)), Vector3(c.x, y, c.y) + off))
			mm.set_instance_custom_data(i, Color(radius + rng.randf_range(-1.5, 1.5), speed * rng.randf_range(0.9, 1.1), rng.randf() * 0.8, rng.randf_range(0.2, 0.6)))
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = ML.shader_mat("res://shaders/ocean/fish.gdshader", {"body_color": s[1], "glow_color": s[1], "glow": s[2]})
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.custom_aabb = AABB(Vector3(c.x - 30, y - 10, c.y - 30), Vector3(60, 20, 60))
		mmi.visibility_range_end = 120.0
		add_child(mmi)
	# little glowing jellies drifting up and down (harmless)
	var jm := StandardMaterial3D.new()
	jm.albedo_color = Color(0.85, 0.8, 1.0, 0.45)
	jm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	jm.emission_enabled = true
	jm.emission = Color(0.7, 0.6, 1.0)
	jm.emission_energy_multiplier = 1.4
	jm.cull_mode = BaseMaterial3D.CULL_DISABLED
	var jm2 := jm.duplicate() as StandardMaterial3D
	jm2.emission = Color(0.35, 0.95, 1.0)
	jm2.albedo_color = Color(0.7, 0.95, 1.0, 0.45)
	for k in 46:
		await _breathe()
		var p := Vector2(rng.randf_range(-210, 210), rng.randf_range(-210, 210))
		var j := Node3D.new()
		j.position = ground_v(p, rng.randf_range(3.0, 16.0))
		j.set_meta("base", j.position)
		j.set_meta("seed", rng.randf() * 10.0)
		var bell := ML.mesh_instance(_dome_mesh(0.35, 0.9), jm if k % 2 == 0 else jm2, false)
		j.add_child(bell)
		for t in 4:
			var ten := ML.mesh_instance(ML.cylinder(0.01, 0.02, 0.9, 3), jm if k % 2 == 0 else jm2, false)
			ten.position = Vector3(cos(t * 1.57) * 0.15, -0.45, sin(t * 1.57) * 0.15)
			j.add_child(ten)
		add_child(j)
		_ambient_jellies.append(j)
	# manta rays gliding in slow loops
	for k in 3:
		await _breathe()
		var m := _manta()
		m.set_meta("c", [GARDEN_C, PALACE_C + Vector2(0, 70), SHOAL_C][k])
		m.set_meta("r", rng.randf_range(30.0, 50.0))
		m.set_meta("y", rng.randf_range(14.0, 24.0))
		m.set_meta("ph", rng.randf() * TAU)
		add_child(m)
		_ambient_jellies.append(m)
	# far off, a whale
	_whale = _make_whale()
	await _breathe()
	add_child(_whale)
	# marine snow drifting around the traveler
	_plankton = GPUParticles3D.new()
	_plankton.amount = 420
	_plankton.lifetime = 8.0
	_plankton.preprocess = 8.0
	_plankton.local_coords = false
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(22, 10, 22)
	pm.gravity = Vector3(0.05, -0.12, 0.0)
	pm.initial_velocity_min = 0.0
	pm.initial_velocity_max = 0.15
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.6
	pm.turbulence_influence_min = 0.02
	pm.turbulence_influence_max = 0.06
	pm.color_ramp = FX._ramp([[0.0, Color(1, 1, 1, 0)], [0.15, Color(1, 1, 1, 0.8)], [0.85, Color(1, 1, 1, 0.6)], [1.0, Color(1, 1, 1, 0)]])
	_plankton.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.05, 0.05)
	q.material = FX.glow_quad_material(Color(0.75, 0.95, 1.0), 0.9)
	await _breathe()
	_plankton.draw_pass_1 = q
	_plankton.visibility_aabb = AABB(Vector3(-40, -20, -40), Vector3(80, 40, 80))
	add_child(_plankton)
	# streams of bubbles from vents in the sea floor
	for k in 14:
		await _breathe()
		var p := Vector2(rng.randf_range(-210, 210), rng.randf_range(-210, 210))
		if not _is_clear(p, 2.0):
			continue
		var b := FX.rising_column(Color(0.85, 0.97, 1.0), 0.6, 22.0, 24)
		b.position = ground_v(p, 0.0)
		add_child(b)
		var vent := ML.mesh_instance(ML.cylinder(0.4, 1.2, 0.8, 10), m_rock)
		vent.position = ground_v(p, 0.1)
		add_child(vent)


func _manta() -> Node3D:
	var g := Node3D.new()
	var mat := CK.mat("velvet", Color(0.16, 0.2, 0.3), Color(0.35, 0.95, 1.0), 0.3)
	var body := ML.mesh_instance(CK.ellipsoid(0.9, 0.3, 1.5), mat, false)
	g.add_child(body)
	for side in [-1.0, 1.0]:
		var piv := Node3D.new()
		piv.position = Vector3(side * 0.6, 0, 0)
		g.add_child(piv)
		var wing := ML.mesh_instance(CK.ellipsoid(1.8, 0.1, 1.0), mat, false)
		wing.position = Vector3(side * 1.6, 0, 0.2)
		piv.add_child(wing)
		piv.set_meta("side", side)
	var tail := ML.mesh_instance(ML.cylinder(0.01, 0.06, 2.4, 4), mat, false)
	tail.rotation.x = PI * 0.5
	tail.position = Vector3(0, 0, 2.4)
	g.add_child(tail)
	g.scale = Vector3.ONE * 1.6
	return g


func _make_whale() -> Node3D:
	var g := Node3D.new()
	var mat := CK.mat("velvet", Color(0.16, 0.2, 0.28), Color(0.4, 0.7, 1.0), 0.15)
	var belly := CK.mat("velvet", Color(0.6, 0.65, 0.72))
	var body := ML.mesh_instance(CK.ellipsoid(3.2, 2.8, 12.0, 14, 24), mat, false)
	g.add_child(body)
	var under := ML.mesh_instance(CK.ellipsoid(2.6, 1.4, 10.0, 10, 20), belly, false)
	under.position = Vector3(0, -1.6, -1.0)
	g.add_child(under)
	for side in [-1.0, 1.0]:
		var fin := ML.mesh_instance(CK.ellipsoid(4.5, 0.25, 1.2), mat, false)
		fin.position = Vector3(side * 4.0, -1.4, -3.5)
		fin.rotation = Vector3(0, side * 0.5, side * -0.35)
		g.add_child(fin)
	var fluke := ML.mesh_instance(CK.ellipsoid(4.2, 0.25, 1.6), mat, false)
	fluke.position = Vector3(0, 0, 13.0)
	g.add_child(fluke)
	g.set_meta("fluke", fluke)
	g.scale = Vector3.ONE * 1.4
	return g


# ================================================================ gameplay

func _note(i: int, pos: Vector3, hidden: bool = false) -> Node3D:
	var n := LostNote.new()
	n.note = i
	n.start_hidden = hidden
	n.position = pos
	add_child(n)
	_notes[i] = n
	_note_pos[i] = pos
	return n


func _shrine(p: Vector2, shrine_name: String) -> void:
	var w := Wayshrine.new()
	w.shrine_name = shrine_name
	w.position = ground_v(p, 0.0)
	add_child(w)


func _clam(pos: Vector3, pitch: int = 0) -> void:
	var c := Clam.new()
	c.pitch_need = pitch
	c.position = pos
	c.rotation.y = rng.randf() * TAU
	add_child(c)
	_clams.append(c)
	c.collected.connect(_on_pearl)


func _enemy(script: GDScript, p: Vector2, y_off: float = 0.0, pitched: int = 0) -> Node3D:
	var e = script.new()
	e.pitched_combo = pitched
	e.position = ground_v(p, 0.6 + y_off)
	e.home = e.position
	add_child(e)
	return e


func _build_gameplay() -> void:
	# the notes of the five reaches
	_note(N_GARDEN, _p["shelf_top"] + Vector3(0, 1.6, 0))
	await _breathe()
	_note(N_SHOALS, _p["grotto_note"])
	await _breathe()
	_note(N_GRAVE, _p["treasure"])
	await _breathe()
	_note(N_CAVES, _p["cage"])
	await _breathe()
	_note(N_KINGDOM, _p["hall_altar"], true)
	await _breathe()
	# a Heartbloom in the galleon's treasure room
	var hb := Heartbloom.new()
	hb.key = "heart_ocean_ship"
	hb.place_name = "the galleon's treasure room"
	hb.petal_color = Color(1.0, 0.85, 0.5)
	hb.position = _p["treasure"] + Vector3(2.2, -1.4, 1.5)
	add_child(hb)
	hb.claimed.connect(func(k: String) -> void: GameState.claim_heart(k))
	_ship_heart = hb
	# pearl shrines (they restore Harmony)
	_shrine(SPAWN + Vector2(8, -6), "Shrine of the Shallows")
	await _breathe()
	_shrine(SOUTH_PLAZA + Vector2(12, 12), "Shrine of the Plaza")
	await _breathe()
	_shrine(GARDEN_C + Vector2(-34, 6), "Shrine of the Gardens")
	await _breathe()
	_shrine(SHOAL_C + Vector2(24, -14), "Shrine of the Shoals")
	await _breathe()
	_shrine(GRAVE_C + Vector2(40, 30), "Shrine of the Graveyard")
	await _breathe()
	_shrine(CAVE_C + Vector2(-1, 1).normalized() * (CAVE_R + 36.0), "Shrine of the Caverns")
	await _breathe()
	# twelve Moon Pearls in clams
	var spots: Array[Vector3] = [
		ground_v(SPAWN + Vector2(-9, -10), 0.0),
		ground_v(SOUTH_PLAZA + Vector2(0, 0), 0.85),
		ground_v(EAST_DIST + Vector2(18, 0) + Vector2(5, 5), 0.0),
		ground_v(WEST_DIST + Vector2(4, 15), 0.0),
		_p["tree4_crown"],
		_p["coral_tunnel"],
		ground_v(SHOAL_C + Vector2(-20, 30), 0.0),
		ground_v(GROTTO_C + Vector2(-4, -5), 0.0),
		_p["grave_cave"],
		_p["wreck_3"] + Vector3(0, -0.4, 0),
		ground_v(POOL_C + Vector2(-11, 3), 0.0),
		_p["pillar_top"],
	]
	# four of them are pitched: they open only to a LOW or HIGH trumpet note
	var clam_pitch := {3: 1, 6: -1, 9: 1, 10: -1}
	for k in spots.size():
		await _breathe()
		_clam(spots[k], clam_pitch.get(k, 0))
	_pearls_needed = spots.size()
	# creatures
	var jellies := [GARDEN_C + Vector2(-20, 10), GARDEN_C + Vector2(25, -15), GARDEN_C + Vector2(5, 40), GARDEN_C + Vector2(-45, -30),
		SHOAL_C + Vector2(10, 20), SHOAL_C + Vector2(-25, -20), SHOAL_C + Vector2(30, 40),
		CAVE_C + Vector2(-10, 8), CAVE_C + Vector2(12, -14), CAVE_C + Vector2(-1, 1).normalized() * (CAVE_R + 20.0),
		PALACE_C + Vector2(70, 50), PALACE_C + Vector2(-70, 60)]
	# a few jellies and crabs wear a brass crest: two notes of their combo
	# must be played at a set pitch on the trumpet
	for k in jellies.size():
		await _breathe()
		_enemy(Jelly, jellies[k], 3.0, 2 if k in [1, 5, 9] else 0)
	var crabs := [GRAVE_C + Vector2(15, 20), GRAVE_C + Vector2(-25, 10), GRAVE_C + Vector2(30, -20), GRAVE_C + Vector2(-10, -40),
		EAST_DIST + Vector2(-10, 20), WEST_DIST + Vector2(-15, -20), NORTH_DIST + Vector2(20, 10),
		SHOAL_C + Vector2(40, -30), SHOAL_C + Vector2(-35, 35)]
	for k in crabs.size():
		await _breathe()
		_enemy(Crab, crabs[k], 0.0, 2 if k in [2, 6] else 0)
	# the Tide Trumpet, in a great conch at the edge of the South Plaza
	var tt := TideTrumpet.new()
	var tp := SOUTH_PLAZA + Vector2(-12, 12)
	tt.position = ground_v(tp, -0.1)
	tt.rotation.y = atan2(SPAWN.x - tp.x, SPAWN.y - tp.y)
	add_child(tt)
	tt.taken.connect(func() -> void: GameState.objectives_changed.emit())
	_p["trumpet"] = tt.position
	# an arch of pearl stone to welcome the traveler
	var arch_c := SPAWN + Vector2(0, -14)
	_arch(arch_c, Vector2(0, -1))
	await _breathe()


func _on_pearl() -> void:
	GameState.pearls += 1
	var n := GameState.pearls
	if n < _pearls_needed:
		GameState.show_message("A Moon Pearl!   (%d / %d)" % [n, _pearls_needed], 3.0)
	elif not _pearl_heart_given:
		_pearl_heart_given = true
		GameState.show_message("All twelve Moon Pearls! They melt together into a Heartbloom...", 4.0)
		get_tree().create_timer(2.5).timeout.connect(func() -> void: GameState.claim_heart("heart_ocean_pearls"))
	GameState.objectives_changed.emit()


func _on_notes_changed() -> void:
	GameState.objectives_changed.emit()


## In the Singing Caverns every note echoes back, twice, fainter each time.
func _on_note_played(n: int, pos: Vector3) -> void:
	if Vector2(pos.x, pos.z).distance_to(CAVE_C) > CAVE_R + 2.0:
		return
	var inst := GameState.instrument
	var pitch := GameState.trumpet_pitch
	for k in 2:
		get_tree().create_timer(0.42 * (k + 1)).timeout.connect(func() -> void:
			if inst == "harp":
				Audio.play_harp(n, -9.0 - k * 7.0, pitch)
			elif inst == "trumpet":
				Audio.play_trumpet(n, pitch, -9.0 - k * 7.0)
			else:
				Audio.play_note(n, -9.0 - k * 7.0, pitch)
			for cr in _crystals:
				if (cr as Node3D).global_position.distance_to(pos) < 30.0:
					FX.sparkle_burst(self, (cr as Node3D).global_position + Vector3(0, 3.0, 0), GameState.NOTE_COLORS[n], 3, 0.8, 0.1))


var _t := 0.0

func _process(delta: float) -> void:
	_t += delta
	if _whale == null or _plankton == null:
		return
	if listener_target != null and is_instance_valid(listener_target):
		_plankton.global_position = listener_target.global_position + Vector3(0, 2.0, 0)
	for j in _ambient_jellies:
		if j.has_meta("base"):
			var base: Vector3 = j.get_meta("base")
			var sd: float = j.get_meta("seed")
			j.position = base + Vector3(sin(_t * 0.2 + sd) * 2.0, sin(_t * 0.35 + sd * 2.0) * 1.5, cos(_t * 0.17 + sd) * 2.0)
			j.scale = Vector3(1.0 + sin(_t * 2.2 + sd) * 0.08, 1.0 - sin(_t * 2.2 + sd) * 0.1, 1.0 + sin(_t * 2.2 + sd) * 0.08)
		else:
			# a manta
			var c: Vector2 = j.get_meta("c")
			var r: float = j.get_meta("r")
			var ph: float = j.get_meta("ph") + _t * 0.08
			var p := Vector3(c.x + cos(ph) * r, ground_y(c.x, c.y) + float(j.get_meta("y")) + sin(_t * 0.3 + ph) * 2.0, c.y + sin(ph) * r)
			var fwd := Vector3(-sin(ph), 0, cos(ph))
			j.position = p
			j.basis = Basis.looking_at(fwd, Vector3.UP).scaled(Vector3.ONE * 1.6)
			for w in j.get_children():
				if w.has_meta("side"):
					(w as Node3D).rotation.z = sin(_t * 1.4 + ph) * 0.45 * float(w.get_meta("side"))
	# the whale's long, slow circle
	_whale_t += delta * 0.022
	var wc := Vector3(cos(_whale_t) * 150.0, 46.0 + sin(_whale_t * 2.0) * 6.0, sin(_whale_t) * 150.0)
	_whale.position = wc
	_whale.basis = Basis.looking_at(Vector3(-sin(_whale_t), 0, cos(_whale_t)), Vector3.UP).scaled(Vector3.ONE * 1.4)
	var fluke: Node3D = _whale.get_meta("fluke")
	fluke.rotation.x = sin(_t * 0.7) * 0.25


# ================================================================ HUD, map and debug

func arrival_event(player: Node3D) -> void:
	await get_tree().create_timer(1.4).timeout
	if not is_instance_valid(player):
		return
	var from := player.global_position + Vector3(0, 1.4, 0)
	Audio.play("whale", -6.0, 1.1)
	for i in [8, 1, 2, 7]:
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
		var end := from + dirv.normalized() * minf(dirv.length(), 45.0) + Vector3(0, 10.0, 0)
		var tw := g.create_tween()
		tw.tween_method(func(k: float) -> void:
			g.global_position = from.lerp(end, k) + Vector3(sin(k * 9.0) * 1.5, sin(k * PI) * 6.0, cos(k * 7.0) * 1.5)
			g.rotation.y = k * 8.0
		, 0.0, 1.0, 3.0).set_trans(Tween.TRANS_SINE)
		tw.tween_callback(func() -> void:
			FX.burst(self, g.global_position, col, 20, 3.0, 0.2)
			g.queue_free())
	await get_tree().create_timer(3.4).timeout
	GameState.show_message("The sea's echoes scatter your notes! C♯, D, E and F♯ drift away into the deep...\nand somewhere down here, a note you have never heard waits: G♯.", 7.5)


func objective_text() -> String:
	if GameState.restored:
		return "The Ocean of Echoes is restored"
	var lost := [N_GARDEN, N_SHOALS, N_GRAVE, N_CAVES, N_KINGDOM]
	var got := 0
	var missing: Array[String] = []
	for i in lost:
		if GameState.has_note(i):
			got += 1
		else:
			missing.append(GameState.NOTE_NAMES[i])
	var pearls := "     Pearls %d / %d" % [GameState.pearls, _pearls_needed]
	if not GameState.has_trumpet:
		return "Open the great conch at the South Plaza and take the Tide Trumpet" + pearls
	if _bridge_s != null and not _bridge_s.call("is_restored"):
		return "Play the tablet's phrase by the broken bridge (north of the plaza)" + pearls
	if got < lost.size():
		return "Lost notes  %d / 5     still lost: %s" % [got, " ".join(PackedStringArray(missing))] + pearls
	return "Play the scale of A major at the Tide Organ in the Palace" + pearls


func map_markers() -> Array:
	return [
		["The Shallows", SPAWN, Color(1.0, 0.9, 0.7)],
		["The Palace", PALACE_C, Color(1.0, 0.82, 0.5)],
		["Hall of Melodies", HALL_C, GameState.NOTE_COLORS[N_KINGDOM]],
		["Coral Gardens", CORAL_TREE, GameState.NOTE_COLORS[N_GARDEN]],
		["Tidewind Shoals", GROTTO_C, GameState.NOTE_COLORS[N_SHOALS]],
		["Ship Graveyard", GALLEON_C, GameState.NOTE_COLORS[N_GRAVE]],
		["Singing Caverns", CAVE_C, GameState.NOTE_COLORS[N_CAVES]],
		["The Plaza", SOUTH_PLAZA, Color(0.6, 0.95, 1.0)],
		["Tide Trumpet", SOUTH_PLAZA + Vector2(-12, 12), Color(1.0, 0.75, 0.35)],
	]


func debug_spots() -> Array:
	return [
		["Shallows", spawn_point, spawn_point + Vector3(0, 2, -14)],
		["South plaza", ground_v(SOUTH_PLAZA + Vector2(0, 14), 0.3), ground_v(SOUTH_PLAZA, 3.0)],
		["Tide Trumpet", ground_v(SOUTH_PLAZA + Vector2(-12, 22), 0.3), ground_v(SOUTH_PLAZA + Vector2(-12, 12), 3.0)],
		["Bridge tablet", _p["bridge_tablet"] + Vector3(-3, 0.3, 4), _p["bridge_tablet"] + Vector3(0, 3, -20)],
		["Palace court", _p["court"], _p["organ"] + Vector3(0, 5, 0)],
		["Hall door", _p["hall_door"], _p["hall_altar"]],
		["East castle", ground_v(EAST_DIST + Vector2(18, 26), 0.3), ground_v(EAST_DIST + Vector2(18, 0), 8.0)],
		["Coral tree", ground_v(CORAL_TREE + Vector2(14, 10), 0.3), _p["shelf_top"]],
		["Tree shelf (E)", _p["shelf_top"] + Vector3(2, 0.2, 0), _p["shelf_top"] + Vector3(0, 1.5, 0)],
		["Coral tunnel", _p["coral_tunnel"], ground_v(Vector2(106, -8), 2.0)],
		["Shoals chime", _p["chime_0"], ground_v(GROTTO_C, 3.0)],
		["Grotto (D)", _p["grotto_mouth"], _p["grotto_note"]],
		["Galleon", _p["galleon_side"], _p["galleon_deck"]],
		["Galleon bell", _p["bell"] + Vector3(0, 0.3, -3), _p["treasure"]],
		["Graveyard cave", _p["grave_cave"], _p["grave_cave"] + Vector3(-8, 1, -4)],
		["Cavern mouth", _p["cave_mouth"], _p["cave_inside"]],
		["Inside the caverns", _p["cave_inside"], _p["pool"] + Vector3(0, 3, 0)],
		["Crystal cage (C#)", _p["cage_front"], _p["cage"]],
	]


func flyover_points() -> Array:
	var P := ground_v(PALACE_C, 0.0)
	return [
		[Vector3(60, 40, 200), P + Vector3(0, 14, 0)],
		[Vector3(150, 34, 110), ground_v(CORAL_TREE, 16.0)],
		[Vector3(50, 30, 30), P + Vector3(0, 18, 0)],
		[spawn_point + Vector3(0, 8, 22), spawn_point + Vector3(0, 2, -12)],
	]


var _parade: Array[Node3D] = []

## Debug (Y): one of each ocean creature in front of you.
func debug_parade(at: Vector3, yaw: float) -> void:
	if not _parade.is_empty():
		for c in _parade:
			if is_instance_valid(c):
				c.queue_free()
		_parade.clear()
		return
	var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
	var right := Vector3(cos(yaw), 0, -sin(yaw))
	var kinds := [Jelly, Crab]
	for k in kinds.size():
		var p := at + fwd * 7.0 + right * (k - 0.5) * 6.0
		var e = kinds[k].new()
		e.position = Vector3(p.x, ground_y(p.x, p.z) + (3.0 if k == 0 else 0.6), p.z)
		e.home = e.position
		add_child(e)
		_parade.append(e)


func debug_calm_all() -> void:
	for e in get_tree().get_nodes_in_group("enemy"):
		if e.has_method("calm_instantly"):
			e.call("calm_instantly")


func debug_selftest() -> void:
	print("SELFTEST ocean notes placed: ", _note_pos.keys(), "  pearls: ", _clams.size())
	_bridge_s.call("restore", true)
	for c in _chimes:
		c.call("activate_now")
	for s in _statues:
		(s[1] as Node).call("solve_now")
	_song_lock.call("solve_now")
	_echo_lock.call("solve_now")
	for f in _flowers:
		f.call("open_now")
	print("SELFTEST ocean: bridge ", _bridge_s.call("is_restored"), "  grotto ", _grotto_open, "  hall ", _hall_open, "  treasure ", _treasure_open, "  cage ", _echo_open)


func restore() -> void:
	GameState.mark_restored()
	GameState.unlock("ocean_restored")
	Audio.play("restore", 2.0)
	Audio.play("whale", 0.0, 1.0)
	Audio.set_music_mode("ocean_restored")
	var tw := create_tween().set_parallel(true)
	tw.tween_property(env, "adjustment_saturation", 1.22, 8.0)
	tw.tween_property(env, "tonemap_exposure", 1.28, 8.0)
	tw.tween_property(env, "fog_density", 0.007, 8.0)
	tw.tween_property(env, "volumetric_fog_density", 0.007, 8.0)
	tw.tween_property(sun, "light_energy", 1.5, 8.0)
	tw.tween_property(env, "ambient_light_energy", 1.15, 8.0)
	tw.tween_method(func(v: float) -> void:
		ground_mat.set_shader_parameter("restored", v)
		if _coral_mat != null:
			_coral_mat.set_shader_parameter("restored", v)
			_coral_solo_mat.set_shader_parameter("restored", v)
		for m in _stone_mats:
			m.set_shader_parameter("restored", v)
	, 0.0, 1.0, 8.0)
	for w in _windows:
		tw.tween_property(w, "emission_energy_multiplier", 4.0, 6.0)
	for p in _organ_pipes:
		FX.note_spray(self, p.global_position + Vector3(0, 4, 0), Color(1.0, 0.9, 0.6), 4, 2.0, 0.3)
	for e in get_tree().get_nodes_in_group("enemy"):
		if e.has_method("calm_instantly"):
			e.call("calm_instantly")
	for f in _flowers:
		f.call("open_now")
	var ring := ML.mesh_instance(ML.torus(0.9, 1.0), ML.emissive(Color(1.0, 0.85, 0.55), 6.0, true), false)
	ring.position = ground_v(PALACE_C, PLATEAU_Y - ground_y(PALACE_C.x, PALACE_C.y) + 1.0)
	add_child(ring)
	var rt := create_tween().set_parallel(true)
	rt.tween_property(ring, "scale", Vector3(320, 8, 320), 8.0).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	rt.tween_property(ring, "transparency", 1.0, 8.0)
	rt.chain().tween_callback(ring.queue_free)
	var light: OmniLight3D = _p["palace_light"]
	create_tween().tween_property(light, "light_energy", 5.0, 4.0)
	GameState.objectives_changed.emit()


# ---------------------------------------------------------------- the map

const MAP_SIZE := 400

func _build_map() -> void:
	var img := Image.create(MAP_SIZE, MAP_SIZE, false, Image.FORMAT_RGBA8)
	var scale_k := HALF * 2.0 / MAP_SIZE
	for py in MAP_SIZE:
		await _breathe()
		for px in MAP_SIZE:
			var x := -HALF + (px + 0.5) * scale_k
			var z := -HALF + (py + 0.5) * scale_k
			var h := ground_y(x, z)
			var hx := ground_y(x + 2.0, z)
			var hz := ground_y(x, z + 2.0)
			var shade := clampf(0.5 + ((h - hx) - (h - hz)) * 0.35, 0.0, 1.0)
			var deep := smoothstep(4.0, -16.0, h)
			var c := Color(0.42, 0.6, 0.72).lerp(Color(0.08, 0.16, 0.32), deep)
			c = c.lerp(Color(0.78, 0.82, 0.88), smoothstep(2.0, 12.0, h) * 0.5)
			var p := Vector2(x, z)
			c = c.lerp(Color(0.55, 0.85, 0.9), smoothstep(70.0, 30.0, p.distance_to(GARDEN_C)) * 0.35)
			c = c.lerp(Color(0.72, 0.68, 0.88), smoothstep(CITY_R, CITY_R - 30.0, p.distance_to(PALACE_C)) * 0.4)
			c = c.lerp(Color(0.3, 0.3, 0.45), smoothstep(CAVE_R + 2.0, CAVE_R - 2.0, p.distance_to(CAVE_C)) * 0.6)
			c = c * (0.75 + shade * 0.5)
			c.a = 1.0
			img.set_pixel(px, py, c)
	map_texture = ImageTexture.create_from_image(img)
	await _breathe()


# ---------------------------------------------------------------- loading in slices

var _slice_us := 0

## Hands a frame back to the engine once a slice of generation work has run,
## so the loading screen keeps drawing while the world is built.
func _breathe() -> void:
	if Time.get_ticks_usec() - _slice_us > 12000:
		await get_tree().process_frame
		_slice_us = Time.get_ticks_usec()
