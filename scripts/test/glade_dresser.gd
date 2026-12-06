extends Node3D
## Dresses the style-test glade: loads the Blender assets (assets/glade/),
## swaps their materials for the glade shaders by material name, places the
## hero pieces and scatters grass, ferns and mushrooms over the ground.
## Seeded, so every run looks the same. Regenerate the assets with
## art/blender/build_glade_assets.py.

const ASSET_DIR := "res://assets/glade/"
const SHADER_DIR := "res://shaders/glade/"
const G_SIZE := 48.0  # must match GROUND_SIZE / GROUND_RES in the Blender script
const G_RES := 120

@export var seed := 7
@export var grass_count := 4200
@export var tall_grass_count := 1100
@export var fern_count := 150
@export var mushroom_count := 28

## Hero placement, Godot coordinates (x, z). The path runs in from +Z (south).
const HEROES := [
	# [asset, x, z, yaw, scale]
	["songwood_hero", 3.0, -9.5, 0.4, 1.15],
	["songwood_hero", -11.5, -12.0, 2.1, 0.95],
	["rock_boulder", -4.6, -8.0, 0.6, 1.0],
	["rock_mid", -6.9, -5.4, 1.9, 0.9],
	["rock_slab", 2.3, 0.6, 0.3, 1.0],
	["rock_mid", 7.6, -3.0, 4.0, 1.2],
	["rock_boulder", 10.5, -12.0, 2.5, 1.3],
	["rock_mid", -9.0, 3.0, 0.9, 1.0],
	["rock_slab", -4.2, 6.8, 2.2, 0.8],
	["rock_boulder", -15.0, -2.0, 5.0, 1.4],
	["rock_mid", 13.0, 4.0, 3.3, 1.6],
	["bellcap_giant", -7.4, -7.2, 0.0, 1.0],
	["bellcap_giant", -6.0, -9.6, 1.2, 0.65],
	["bellcap_giant", 8.8, -6.2, 2.0, 0.85],
	["bellcap_cluster", 1.3, -8.0, 0.0, 1.2],
	["bellcap_cluster", 5.0, -7.4, 1.5, 1.0],
	["bellcap_cluster", -3.0, -6.0, 3.0, 1.1],
	["bellcap_cluster", 6.7, -1.8, 4.2, 0.9],
]
const SEEKER_Z := 3.0

## Colours for the plain-coloured parts (the Music Seeker and mushroom stems).
const SOFT := {
	"skin": {"albedo": Color(0.72, 0.52, 0.38), "roughness": 0.55, "translucent": 0.25, "grain": 0.0},
	"hair": {"albedo": Color(0.10, 0.08, 0.09), "roughness": 0.45, "grain": 60.0},
	"cloth_white": {"albedo": Color(0.90, 0.87, 0.80), "roughness": 0.9, "translucent": 0.15},
	"cloth_blue": {"albedo": Color(0.16, 0.32, 0.66), "roughness": 0.85, "translucent": 0.1},
	"leather": {"albedo": Color(0.42, 0.25, 0.13), "roughness": 0.65},
	"leggings": {"albedo": Color(0.13, 0.13, 0.18), "roughness": 0.8},
	"fur": {"albedo": Color(0.80, 0.74, 0.64), "roughness": 1.0, "rim": 0.15, "grain": 80.0},
	"wood": {"albedo": Color(0.38, 0.26, 0.15), "roughness": 0.8},
	"eye": {"albedo": Color(0.05, 0.03, 0.03), "roughness": 0.2, "rim": 0.0, "grain": 0.0},
	"eye_white": {"albedo": Color(0.96, 0.94, 0.9), "roughness": 0.15, "rim": 0.0, "grain": 0.0},
	"iris": {"albedo": Color(0.55, 0.3, 0.12), "roughness": 0.15, "rim": 0.0, "grain": 300.0},
	"lips": {"albedo": Color(0.74, 0.44, 0.40), "roughness": 0.45, "translucent": 0.25, "grain": 0.0},
	"trim_teal": {"albedo": Color(0.18, 0.62, 0.66), "roughness": 0.6},
	"gold": {"albedo": Color(0.92, 0.72, 0.36), "roughness": 0.3, "rim": 0.5, "grain": 0.0},
	"leather_dark": {"albedo": Color(0.24, 0.14, 0.08), "roughness": 0.65},
	"vine": {"albedo": Color(0.32, 0.55, 0.2), "roughness": 0.7, "translucent": 0.4},
	"flower": {"albedo": Color(0.72, 0.5, 0.95), "roughness": 0.6, "translucent": 0.5},
	"stem": {"albedo": Color(0.90, 0.85, 0.76), "roughness": 0.7, "translucent": 0.35},
}

var rng := RandomNumberGenerator.new()
var noise := FastNoiseLite.new()
var glow_materials: Array[ShaderMaterial] = []
var fireflies: GPUParticles3D
var pollen: GPUParticles3D

var _heights := PackedFloat32Array()
var _path := PackedFloat32Array()
var _mats := {}
var _meshes := {}
var _blockers: Array[Vector3] = []  # x, z, radius


func _ready() -> void:
	rng.seed = seed
	noise.seed = seed
	noise.frequency = 0.07
	var ground := _spawn("glade_ground", Vector3.ZERO, 0.0, 1.0)
	_read_ground(ground)
	_place_heroes()
	_scatter_all()
	_add_motes()


# ------------------------------------------------------------- materials

func _note(i: int) -> Color:
	return GameState.NOTE_COLORS[i]


func _shader_mat(shader: String, params: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(SHADER_DIR + shader + ".gdshader")
	for k in params:
		m.set_shader_parameter(k, params[k])
	return m


func _material_for(mat_name: String, asset: String, tree_h: float) -> Material:
	var key := asset + "/" + mat_name
	if _mats.has(key):
		return _mats[key]
	var m: ShaderMaterial
	match mat_name:
		"ground":
			m = _shader_mat("glade_ground", {})
		"rock":
			m = _shader_mat("glade_rock", {})
		"bark":
			m = _shader_mat("glade_bark", {"tree_height": tree_h})
		"leaf":
			m = _shader_mat("glade_foliage", {"tree_height": tree_h, "sway": 0.05, "flutter": 0.03, "variation": 0.22})
		"grass":
			m = _shader_mat("glade_foliage", {
				"color_deep": Color(0.12, 0.22, 0.07), "color_lit": Color(0.56, 0.68, 0.22),
				"color_var": Color(0.80, 0.70, 0.30), "variation": 0.45,
				"sway": 0.16, "flutter": 0.015, "backlight_amount": 0.9, "ao_strength": 0.8,
			})
		"fern":
			m = _shader_mat("glade_foliage", {
				"color_deep": Color(0.07, 0.18, 0.10), "color_lit": Color(0.36, 0.60, 0.24),
				"color_var": Color(0.20, 0.55, 0.42), "variation": 0.5,
				"sway": 0.08, "flutter": 0.02, "backlight_amount": 0.8,
			})
		"glow":  # songwood pods glow E (gold)
			m = _shader_mat("glade_glow", {"tree_height": tree_h, "glow_color": _note(2), "energy": 3.0})
			glow_materials.append(m)
		"cap":  # giant bellcaps glow A (indigo), small ones B (violet)
			var c := _note(5) if asset == "bellcap_giant" else _note(6)
			m = _shader_mat("glade_cap", {"glow_color": c, "energy": 2.0})
			glow_materials.append(m)
		"crystal":  # the Seeker's staff, G (sky blue) like the character sheet
			m = _shader_mat("glade_glow", {"glow_color": _note(4), "body_color": Color(0.6, 0.9, 1.0), "energy": 4.0, "pulse_speed": 1.6})
			glow_materials.append(m)
		_:
			m = _shader_mat("glade_soft", SOFT.get(mat_name, {}))
	_mats[key] = m
	return m


func _dress_mesh(mesh: Mesh, asset: String) -> void:
	var tree_h := mesh.get_aabb().size.y
	for i in mesh.get_surface_count():
		var old := mesh.surface_get_material(i)
		var mat_name := old.resource_name if old else ""
		mesh.surface_set_material(i, _material_for(mat_name, asset, tree_h))


func _mesh_instances(node: Node, out: Array[MeshInstance3D]) -> Array[MeshInstance3D]:
	if node is MeshInstance3D:
		out.append(node)
	for c in node.get_children():
		_mesh_instances(c, out)
	return out


## The asset's mesh, with glade materials, for MultiMesh scattering.
func _mesh(asset: String) -> Mesh:
	if not _meshes.has(asset):
		var inst: Node = load(ASSET_DIR + asset + ".glb").instantiate()
		var found: Array[MeshInstance3D] = []
		var mi: MeshInstance3D = _mesh_instances(inst, found)[0]
		_dress_mesh(mi.mesh, asset)
		_meshes[asset] = mi.mesh
		inst.free()
	return _meshes[asset]


func _spawn(asset: String, pos: Vector3, yaw: float, s: float) -> MeshInstance3D:
	var mesh := _mesh(asset)
	var mi := MeshInstance3D.new()
	mi.name = asset
	mi.mesh = mesh
	mi.transform = Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * s), pos)
	add_child(mi)
	return mi


# ------------------------------------------------------------- ground

func _read_ground(ground: MeshInstance3D) -> void:
	var n := G_RES + 1
	_heights.resize(n * n)
	_path.resize(n * n)
	var arrays := ground.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var cols = arrays[Mesh.ARRAY_COLOR]
	var step := G_SIZE / G_RES
	for k in verts.size():
		var v := verts[k]
		var i := clampi(roundi((v.x + G_SIZE * 0.5) / step), 0, G_RES)
		var j := clampi(roundi((v.z + G_SIZE * 0.5) / step), 0, G_RES)
		_heights[j * n + i] = v.y
		if cols != null and cols.size() == verts.size():
			_path[j * n + i] = cols[k].b
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = ground.mesh.create_trimesh_shape()
	body.add_child(shape)
	ground.add_child(body)


func _sample(arr: PackedFloat32Array, x: float, z: float) -> float:
	var step := G_SIZE / G_RES
	var fx := clampf((x + G_SIZE * 0.5) / step, 0.0, G_RES - 0.001)
	var fz := clampf((z + G_SIZE * 0.5) / step, 0.0, G_RES - 0.001)
	var i := int(fx)
	var j := int(fz)
	var tx := fx - i
	var tz := fz - j
	var n := G_RES + 1
	var a := lerpf(arr[j * n + i], arr[j * n + i + 1], tx)
	var b := lerpf(arr[(j + 1) * n + i], arr[(j + 1) * n + i + 1], tx)
	return lerpf(a, b, tz)


func height_at(x: float, z: float) -> float:
	return _sample(_heights, x, z)


func path_at(x: float, z: float) -> float:
	return _sample(_path, x, z)


## The path's centre line (mirrors path_center_x in the Blender script).
func path_x(z: float) -> float:
	return 2.6 * sin(-z * 0.11) - 1.0


# ------------------------------------------------------------- heroes

func _place_heroes() -> void:
	for h in HEROES:
		var asset: String = h[0]
		var x: float = h[1]
		var z: float = h[2]
		var s: float = h[4]
		var node := _spawn(asset, Vector3(x, height_at(x, z), z), h[3], s)
		var size := _mesh(asset).get_aabb().size
		var r := (0.18 if asset.begins_with("songwood") else 0.42) * maxf(size.x, size.z) * s
		_blockers.append(Vector3(x, z, r))
		if asset == "bellcap_giant":
			var light := OmniLight3D.new()
			light.light_color = _note(5)
			light.light_energy = 0.6
			light.omni_range = 4.0 * s
			light.shadow_enabled = false
			light.position = Vector3(0, 0.9, 0)
			node.add_child(light)
	# a ring of songwoods closing the glade in, leaving the path's way open
	var ring := 34
	for k in ring:
		var a := TAU * k / ring + rng.randf_range(-0.08, 0.08)
		if absf(wrapf(a - PI * 0.5, -PI, PI)) < 0.22:
			continue  # +Z (south), where the path comes in
		var r := rng.randf_range(15.0, 18.5) if k % 2 == 0 else rng.randf_range(19.5, 22.5)
		var p := Vector2(cos(a), sin(a)) * r
		var hero := k % 4 == 0
		var asset := "songwood_hero" if hero else "songwood_small"
		var s := rng.randf_range(0.75, 1.0) if hero else rng.randf_range(1.2, 1.75)
		_spawn(asset, Vector3(p.x, height_at(p.x, p.y) - 0.1, p.y), rng.randf() * TAU, s)
		_blockers.append(Vector3(p.x, p.y, 0.9 * s))
	# the Music Seeker, standing on the path facing the camera
	var sx := path_x(SEEKER_Z)
	_spawn("music_seeker", Vector3(sx, height_at(sx, SEEKER_Z) - 0.04, SEEKER_Z), 0.3, 1.0)
	_blockers.append(Vector3(sx, SEEKER_Z, 0.5))


func _blocked(p: Vector2, pad: float) -> bool:
	for b in _blockers:
		if p.distance_to(Vector2(b.x, b.y)) < b.z + pad:
			return true
	return false


func _near_blocker(p: Vector2, within: float) -> bool:
	for b in _blockers:
		if p.distance_to(Vector2(b.x, b.y)) < b.z + within:
			return true
	return false


# ------------------------------------------------------------- scatter

func _scatter_all() -> void:
	var clumps := func(p: Vector2) -> bool:
		var n := noise.get_noise_2d(p.x, p.y) * 0.5 + 0.5
		return path_at(p.x, p.y) < 0.2 and rng.randf() < 0.3 + 0.7 * n
	_scatter("grass_short", grass_count, 23.0, clumps, Vector2(0.9, 1.5), 0.1, false)
	var tall := func(p: Vector2) -> bool:
		var n := noise.get_noise_2d(p.x + 50.0, p.y) * 0.5 + 0.5
		return path_at(p.x, p.y) < 0.05 and n > 0.45 and rng.randf() < n
	_scatter("grass_tall", tall_grass_count, 23.0, tall, Vector2(0.8, 1.3), 0.15, false)
	var ferny := func(p: Vector2) -> bool:
		if path_at(p.x, p.y) > 0.05:
			return false
		return _near_blocker(p, 2.2) or (p.length() > 12.0 and rng.randf() < 0.35)
	_scatter("scrollfern", fern_count, 22.0, ferny, Vector2(0.7, 1.2), 0.3, true)
	var shroomy := func(p: Vector2) -> bool:
		return path_at(p.x, p.y) < 0.05 and (_near_blocker(p, 1.5) or rng.randf() < 0.15)
	_scatter("bellcap_cluster", mushroom_count, 21.0, shroomy, Vector2(0.6, 1.1), 0.25, true)


func _scatter(asset: String, count: int, area_r: float, accept: Callable, scale_range: Vector2, pad: float, shadows: bool) -> void:
	var xforms: Array[Transform3D] = []
	var tries := 0
	while xforms.size() < count and tries < count * 25:
		tries += 1
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf()) * area_r
		var p := Vector2(cos(a), sin(a)) * r
		if _blocked(p, pad) or not accept.call(p):
			continue
		var s := rng.randf_range(scale_range.x, scale_range.y)
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * s)
		xforms.append(Transform3D(b, Vector3(p.x, height_at(p.x, p.y) - 0.02, p.y)))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _mesh(asset)
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = asset + "_scatter"
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)


# ------------------------------------------------------------- motes

func _add_motes() -> void:
	pollen = _particles("Pollen", 600, 14.0, Vector3(18, 3.5, 18), Vector3(0, 3.0, -2), 0.035,
			Color(1.0, 0.9, 0.62), 2.2, 0.0, 0.25)
	fireflies = _particles("Fireflies", 110, 9.0, Vector3(14, 1.4, 14), Vector3(0, 1.3, -2), 0.08,
			Color(0.82, 1.0, 0.45), 6.0, 1.0, 0.9)


func _particles(pname: String, amount: int, life: float, extents: Vector3, center: Vector3, size: float,
		col: Color, energy: float, flicker: float, turbulence: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.name = pname
	p.amount = amount
	p.lifetime = life
	p.preprocess = life
	p.position = center
	p.visibility_aabb = AABB(-extents - Vector3.ONE * 3.0, (extents + Vector3.ONE * 3.0) * 2.0)
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = extents
	pm.gravity = Vector3(0, -0.01, 0)
	pm.direction = Vector3(0.8, 0.2, 0.6)
	pm.spread = 180.0
	pm.initial_velocity_min = 0.05
	pm.initial_velocity_max = 0.25
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 1.0
	pm.turbulence_noise_scale = 4.0
	pm.turbulence_influence_min = turbulence * 0.3
	pm.turbulence_influence_max = turbulence
	pm.scale_min = 0.5
	pm.scale_max = 1.3
	pm.color = col
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.2, 0.8, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_ramp = gt
	p.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	quad.material = _shader_mat("glade_mote", {"energy": energy, "flicker": flicker})
	p.draw_pass_1 = quad
	add_child(p)
	return p


## Brightens every glowing thing (pods, gills, crystal) for dusk.
func set_glow_boost(f: float) -> void:
	for m in glow_materials:
		if not m.has_meta("base_energy"):
			m.set_meta("base_energy", m.get_shader_parameter("energy"))
		m.set_shader_parameter("energy", float(m.get_meta("base_energy")) * f)
