extends Node3D
## Light returning to the Forgotten Swamp.
##
## Each puzzle you solve brings back the part of the swamp it lies in: the
## fog there thins, a soft light rises, the ground's moss freshens with
## flecks of spore colour, and the first Mooncaps sprout, pink, teal,
## violet and gold. The swamp as a whole warms a little with each one.
##
## When the Mirelord falls the whole swamp blooms into the Mooncap
## Sanctuary: a bright, colourful mushroom biome under a pastel sky, its
## trees in blossom colours, clear turquoise water, giant glowing Mooncaps
## everywhere and spores of every colour drifting in the air.

const FL := preload("res://scripts/world/flora.gd")
const ML := preload("res://scripts/world/mesh_lib.gd")
const FX := preload("res://scripts/gameplay/fx.gd")

# each puzzle's part of the swamp: [centre, radius, name, light colour]
const ZONES := {
	"drift": [Vector2(-86, 34), 30.0, "the Blackwater Drift", Color(0.55, 0.85, 1.0)],
	"spire": [Vector2(104, 12), 34.0, "the Gasworks and the Rot Spire", Color(1.0, 0.8, 0.5)],
	"fen": [Vector2(-98, -82), 40.0, "the Whispering Fen", Color(0.7, 0.75, 1.0)],
	"lake": [Vector2(96, -86), 38.0, "Mossback Lake", Color(0.5, 1.0, 0.85)],
	"grove": [Vector2(-34, -30), 32.0, "the Hollowcap Grove", Color(0.75, 0.55, 1.0)],
	"bones": [Vector2(52, -24), 26.0, "the Giant's Bones", Color(1.0, 0.65, 0.8)],
	"chapel": [Vector2(46, 112), 24.0, "the Sunken Chapel", Color(1.0, 0.9, 0.65)],
}
# where giant Mooncaps mustn't grow: the landing, the villages and every
# puzzle's own ground (the swamp's KEEP_CLEAR)
const NO_GIANTS := [
	[Vector2(0, 142), 15.0], [Vector2(46, 112), 15.0], [Vector2(0, 72), 18.0], [Vector2(-86, 34), 30.0],
	[Vector2(94, 24), 30.0], [Vector2(112, 2), 18.0], [Vector2(-98, -82), 34.0], [Vector2(96, -86), 33.0],
	[Vector2(-34, -30), 31.0], [Vector2(52, -24), 20.0], [Vector2(0, -98), 14.0], [Vector2(0, -134), 38.0],
	[Vector2(-72, -50), 9.0], [Vector2(96, -50), 9.0],
]
const CAP_COLORS := [
	Color(0.95, 0.45, 0.75), Color(0.28, 0.8, 0.78), Color(0.62, 0.46, 0.96),
	Color(1.0, 0.76, 0.32), Color(1.0, 0.55, 0.45), Color(0.42, 0.66, 1.0),
]
const SANCTUARY_SKY := {
	"top_color": Color(0.3, 0.46, 0.86), "mid_color": Color(0.62, 0.66, 0.94),
	"horizon_color": Color(1.0, 0.78, 0.86), "ground_color": Color(0.3, 0.26, 0.36),
	"cloud_light": Color(1.0, 0.93, 0.97), "cloud_shadow": Color(0.62, 0.56, 0.8),
	"sun_tint": Color(1.0, 0.85, 0.75),
}
const LEAF_COLORS := [
	Color(0.86, 0.42, 0.72), Color(0.3, 0.74, 0.68), Color(0.6, 0.48, 0.92),
	Color(0.74, 0.8, 0.36), Color(0.98, 0.6, 0.52),
]

var swamp: Node3D
var _done := {}
var _amt := {}             # zone -> 0..1 how lit it is
var _check_t := 0.0
var _meshes: Array[ArrayMesh] = []
var _cap_mat: ShaderMaterial
var _space: PhysicsDirectSpaceState3D
var _rng := RandomNumberGenerator.new()
var _sanctuary := 0.0
var _spores: GPUParticles3D
var _ready_t := 0.0


func setup(r: Node3D) -> void:
	swamp = r
	name = "SwampBloom"
	_rng.seed = 6161
	_cap_mat = ShaderMaterial.new()
	_cap_mat.shader = load("res://shaders/mooncap.gdshader")
	for k in CAP_COLORS.size():
		_meshes.append(_mooncap_mesh(300 + k, CAP_COLORS[k], false))
		_meshes.append(_mooncap_mesh(400 + k, CAP_COLORS[k], true))


func _process(delta: float) -> void:
	_ready_t += delta
	if _space == null:
		_space = get_world_3d().direct_space_state
	_check_t -= delta
	if _check_t <= 0.0 and _ready_t > 1.0:
		_check_t = 0.5
		for k in ZONES.keys():
			if not _done.has(k) and _solved(k):
				_done[k] = true
				_light_zone(k, _ready_t < 2.0)
	_push_zones()
	if _spores != null:
		var cam := get_viewport().get_camera_3d()
		if cam != null:
			_spores.global_position = cam.global_position


func _solved(k: String) -> bool:
	match k:
		"drift":
			return GameState.has_note(2)
		"spire":
			return GameState.has_note(7)
		"fen":
			return GameState.has_note(4)
		"lake":
			return GameState.has_note(5)
		"grove":
			return GameState.has_note(8)
		"bones":
			return GameState.progress.get(GameState.HEARTS[0], false) == true
		"chapel":
			return GameState.has_violin
	return false


func _push_zones() -> void:
	var gm = swamp.get("ground_mat")
	if gm == null:
		return
	var arr := PackedVector4Array()
	for k in ZONES.keys():
		var z: Array = ZONES[k]
		var c: Vector2 = z[0]
		arr.append(Vector4(c.x, c.y, float(z[1]), float(_amt.get(k, 0.0))))
	while arr.size() < 8:
		arr.append(Vector4.ZERO)
	(gm as ShaderMaterial).set_shader_parameter("bloom_zones", arr)
	(gm as ShaderMaterial).set_shader_parameter("sanctuary", _sanctuary)


# ================================================================ one part at a time

func _light_zone(k: String, instant: bool) -> void:
	var z: Array = ZONES[k]
	var c: Vector2 = z[0]
	var r: float = z[1]
	var col: Color = z[3]
	var t := 0.1 if instant else 5.0
	_amt[k] = 0.0
	var tw := create_tween()
	tw.tween_method(func(v: float) -> void: _amt[k] = v, 0.0, 1.0, t)
	var gy: float = swamp.call("ground_y", c.x, c.y)
	# a soft light over the place
	var light := OmniLight3D.new()
	light.light_color = col
	light.omni_range = r * 0.95
	light.omni_attenuation = 0.8
	light.light_energy = 0.0
	light.shadow_enabled = false
	add_child(light)
	light.global_position = Vector3(c.x, maxf(gy, 0.0) + 7.0, c.y)
	create_tween().tween_property(light, "light_energy", 0.9, t)
	# the fog thins there
	var clear := FogVolume.new()
	clear.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
	clear.size = Vector3(r * 2.0, 12.0, r * 2.0)
	var fm := FogMaterial.new()
	fm.density = 0.0
	fm.albedo = col
	fm.edge_fade = 0.7
	clear.material = fm
	add_child(clear)
	clear.global_position = Vector3(c.x, 2.0, c.y)
	create_tween().tween_property(fm, "density", -0.012, t)
	# the first Mooncaps sprout round the edge of it
	_sprout(c, r * 0.55, r * 0.95, 16, 0.5, 2.2, 0.12, t)
	# and the whole swamp warms a little
	var env: Environment = swamp.get("env")
	if env != null:
		var et := create_tween().set_parallel(true)
		et.tween_property(env, "adjustment_saturation", env.adjustment_saturation + 0.035, t)
		et.tween_property(env, "adjustment_brightness", env.adjustment_brightness + 0.012, t)
	if not instant:
		Audio.play("chord_ok", -3.0, 1.1)
		FX.sparkle_burst(swamp, Vector3(c.x, maxf(gy, 0.0) + 2.0, c.y), col, 40, 6.0, 0.2)
		GameState.show_message("Light returns to %s." % z[2], 3.5)


## Grows Mooncaps on the ground in a ring (or a disc, rmin = 0) about c.
func _sprout(c: Vector2, rmin: float, rmax: float, count: int, smin: float, smax: float, giant_chance: float, grow: float) -> void:
	var batch := _new_batch()
	_place(batch, c, rmin, rmax, count, smin, smax, giant_chance)
	_build(batch, grow)


func _new_batch() -> Dictionary:
	var per: Array = []
	for m in _meshes.size():
		per.append([])
	return {"per": per, "giants": []}


func _place(batch: Dictionary, c: Vector2, rmin: float, rmax: float, count: int, smin: float, smax: float, giant_chance: float) -> void:
	var per: Array = batch["per"]
	var giants: Array = batch["giants"]
	var placed := 0
	for i in count * 3:
		if placed >= count:
			break
		var a := _rng.randf() * TAU
		var d := sqrt(_rng.randf_range(rmin * rmin / maxf(rmax * rmax, 0.01), 1.0)) * rmax
		var p := c + Vector2(cos(a), sin(a)) * d
		var at = _ground_at(p)
		if at == null:
			continue
		# never on the paths, nor where you're standing
		var wd: float = swamp.call("walk_dist", p.x, p.y)
		if wd < 3.5 or not _clear_of_people(p):
			continue
		var big := _rng.randf() < giant_chance and wd > 8.0 and _giant_ok(p)
		var s := _rng.randf_range(4.0, 8.5) if big else _rng.randf_range(smin, smax)
		var mi := _rng.randi() % _meshes.size()
		var xf := Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).rotated(Vector3(1, 0, 0), _rng.randf_range(-0.08, 0.08)).scaled(Vector3.ONE * s), at)
		(per[mi] as Array).append(xf)
		placed += 1
		if big:
			giants.append([at, s])


func _build(batch: Dictionary, grow: float) -> void:
	var per: Array = batch["per"]
	var giants: Array = batch["giants"]
	for m in _meshes.size():
		var xfs: Array = per[m]
		if xfs.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.instance_count = xfs.size()
		mm.mesh = _meshes[m]
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = _cap_mat
		add_child(mmi)
		var set_scale := func(k: float) -> void:
			for j in xfs.size():
				var x: Transform3D = xfs[j]
				var f := clampf(k * 1.3 - float(j % 5) * 0.06, 0.0, 1.0)
				f = 1.0 - pow(1.0 - f, 3.0)
				mm.set_instance_transform(j, Transform3D(x.basis.scaled(Vector3.ONE * maxf(f, 0.001)), x.origin))
		set_scale.call(0.0)
		create_tween().tween_method(set_scale, 0.0, 1.0, grow)
	# the giants' stems are solid
	for g in giants:
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		var s: float = g[1]
		cyl.radius = 0.09 * s
		cyl.height = 0.75 * s
		cs.shape = cyl
		cs.position = Vector3(0, 0.375 * s, 0)
		body.add_child(cs)
		add_child(body)
		body.global_position = g[0]


func _clear_of_people(p: Vector2) -> bool:
	var spots: Array[Vector3] = []
	var pl = swamp.get("listener_target")
	if pl is Node3D and is_instance_valid(pl):
		spots.append((pl as Node3D).global_position)
	for k in ["spawn_point", "restore_point"]:
		var v = swamp.get(k)
		if v is Vector3:
			spots.append(v)
	for q in spots:
		if p.distance_to(Vector2(q.x, q.z)) < 7.0:
			return false
	return true


func _giant_ok(p: Vector2) -> bool:
	for a in NO_GIANTS:
		if p.distance_to(a[0]) < float(a[1]):
			return false
	return true


func _ground_at(p: Vector2):
	if _space == null:
		_space = get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, 300.0, p.y), Vector3(p.x, -60.0, p.y))
	q.collision_mask = 1
	var h := _space.intersect_ray(q)
	if h.is_empty():
		return null
	var col = h.get("collider")
	if col == null or (col as Node).name != "TerrainBody":
		return null
	var at: Vector3 = h["position"]
	var wy = swamp.get("water_y")
	if wy != null and at.y < float(wy) + 0.15:
		return null
	if (h["normal"] as Vector3).y < 0.8:
		return null
	return at


# ================================================================ the Mooncap Sanctuary

## The swamp is restored: it blooms into the Mooncap Sanctuary.
func sanctuary(time := 9.0) -> void:
	for k in ZONES.keys():
		if not _done.has(k):
			_done[k] = true
			_light_zone(k, true)
	var tw := create_tween().set_parallel(true)
	tw.tween_method(func(v: float) -> void: _sanctuary = v, 0.0, 1.0, time)
	var env: Environment = swamp.get("env")
	if env != null:
		tw.tween_property(env, "fog_light_color", Color(0.72, 0.66, 0.86), time)
		tw.tween_property(env, "volumetric_fog_albedo", Color(0.78, 0.66, 0.96), time)
		tw.tween_property(env, "volumetric_fog_density", 0.0025, time)
		tw.tween_property(env, "fog_density", 0.0016, time)
		tw.tween_property(env, "volumetric_fog_emission", Color(0.03, 0.02, 0.04), time)
		tw.tween_property(env, "ambient_light_energy", 0.95, time)
		tw.tween_property(env, "adjustment_saturation", 1.28, time)
		tw.tween_property(env, "adjustment_brightness", 1.04, time)
		tw.tween_property(env, "adjustment_contrast", 1.1, time)
		if env.sky != null and env.sky.sky_material is ShaderMaterial:
			var sm := env.sky.sky_material as ShaderMaterial
			for key in SANCTUARY_SKY.keys():
				var from = sm.get_shader_parameter(key)
				if from == null:
					continue
				tw.tween_method(func(v: Color) -> void: sm.set_shader_parameter(key, v), from, SANCTUARY_SKY[key], time)
	var sun: DirectionalLight3D = swamp.get("sun")
	if sun != null:
		tw.tween_property(sun, "light_color", Color(1.0, 0.9, 0.8), time)
	# clear turquoise water reflecting the pastel sky
	var wm = swamp.get("water_mat")
	if wm != null:
		var w := wm as ShaderMaterial
		for pair in [["clear_deep", Color(0.03, 0.16, 0.18)], ["sky_top", Color(0.5, 0.62, 0.9)],
				["sky_horizon", Color(1.0, 0.8, 0.86)], ["scum_color", Color(0.9, 0.6, 0.85)],
				["weed_a", Color(0.2, 0.5, 0.45)], ["weed_b", Color(0.5, 0.4, 0.7)]]:
			var from = w.get_shader_parameter(pair[0])
			if from != null:
				tw.tween_method(func(v: Color) -> void: w.set_shader_parameter(pair[0], v), from, pair[1], time)
	# the trees in blossom colours, the moss glowing lavender
	var leaf_i := 0
	var seen := {}
	for n in _all_geometry(swamp):
		var m := (n as GeometryInstance3D).material_override as ShaderMaterial
		if m == null or seen.has(m) or m.shader == null:
			continue
		seen[m] = true
		var path := m.shader.resource_path
		if path.ends_with("leaves.gdshader"):
			var from = m.get_shader_parameter("leaf_color")
			if from == null:
				from = Color(0.36, 0.56, 0.22)
			tw.tween_method(func(v: Color) -> void: m.set_shader_parameter("leaf_color", v), from, LEAF_COLORS[leaf_i % LEAF_COLORS.size()], time)
			leaf_i += 1
		elif path.ends_with("hanging_moss.gdshader"):
			tw.tween_method(func(v: Color) -> void: m.set_shader_parameter("tint", v), Color(1, 1, 1), Color(1.25, 1.0, 1.4), time)
	# Mooncaps everywhere: giants among the trees, clusters by the water
	var batch := _new_batch()
	for ix in range(-8, 9):
		for iz in range(-8, 9):
			var c := Vector2(ix * 18.0 + _rng.randf_range(-5, 5), iz * 18.0 + _rng.randf_range(-5, 5))
			_place(batch, c, 0.0, 8.0, 8, 0.6, 3.2, 0.14)
	_build(batch, time * 0.8)
	_build_spores()


func _all_geometry(root: Node) -> Array:
	var out: Array = []
	var stack: Array = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is GeometryInstance3D:
			out.append(n)
		for ch in n.get_children():
			stack.append(ch)
	return out


## Spores of every colour drifting about you.
func _build_spores() -> void:
	_spores = GPUParticles3D.new()
	_spores.amount = 160
	_spores.lifetime = 8.0
	_spores.preprocess = 4.0
	_spores.local_coords = false
	_spores.visibility_aabb = AABB(Vector3(-24, -8, -24), Vector3(48, 20, 48))
	_spores.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(18, 3, 18)
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 60.0
	pm.initial_velocity_min = 0.1
	pm.initial_velocity_max = 0.35
	pm.gravity = Vector3(0, 0.02, 0)
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.5
	pm.scale_min = 0.6
	pm.scale_max = 1.4
	var g := Gradient.new()
	g.set_color(0, CAP_COLORS[0])
	g.set_color(1, CAP_COLORS[1])
	g.add_point(0.33, CAP_COLORS[2])
	g.add_point(0.66, CAP_COLORS[3])
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_initial_ramp = gt
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0))
	fade.set_color(1, Color(1, 1, 1, 0))
	fade.add_point(0.2, Color(1, 1, 1, 1))
	fade.add_point(0.8, Color(1, 1, 1, 1))
	var ft := GradientTexture1D.new()
	ft.gradient = fade
	pm.color_ramp = ft
	_spores.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.09, 0.09)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.vertex_color_use_as_albedo = true
	var dot := GradientTexture2D.new()
	var dg := Gradient.new()
	dg.set_color(0, Color(1, 1, 1, 1))
	dg.set_color(1, Color(1, 1, 1, 0))
	dot.gradient = dg
	dot.fill = GradientTexture2D.FILL_RADIAL
	dot.fill_from = Vector2(0.5, 0.5)
	dot.fill_to = Vector2(1.0, 0.5)
	dot.width = 32
	dot.height = 32
	m.albedo_texture = dot
	q.material = m
	_spores.draw_pass_1 = q
	add_child(_spores)


# ================================================================ the Mooncap

## A Mooncap, 1 unit tall: a pale stem, a cap in `col` (a round dome, or a
## broad flat parasol), glowing gills beneath and bright spots on top.
func _mooncap_mesh(seed_value: int, col: Color, flat: bool) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var b := FL.Buf.new()
	var stem_h := 0.62 if not flat else 0.72
	var bend := rng.randf_range(-0.06, 0.06)
	var pts: Array[Vector3] = []
	for i in 8:
		var t := float(i) / 7.0
		pts.append(Vector3(sin(t * 2.2) * bend, t * stem_h, 0))
	var stem_col := Color(0.95, 0.9, 0.86).lerp(col, 0.15)
	FL._stem(b, pts, 0.075, 0.05, Color(stem_col.r, stem_col.g, stem_col.b, 0.02), Color(stem_col.r, stem_col.g, stem_col.b, 0.1), 10)
	var top := pts[-1]
	var r := 0.36 if not flat else 0.46
	var prof: Array = []
	if flat:
		prof = [Vector2(r, -0.02), Vector2(r * 0.96, 0.03), Vector2(r * 0.8, 0.08), Vector2(r * 0.5, 0.12), Vector2(0.0, 0.14)]
	else:
		prof = [Vector2(r, -0.04), Vector2(r * 0.98, 0.04), Vector2(r * 0.88, 0.14), Vector2(r * 0.7, 0.24), Vector2(r * 0.42, 0.31), Vector2(0.0, 0.34)]
	var cap_c := Color(col.r, col.g, col.b, 0.12)
	FL._lathe(b, top + Vector3(0, -0.02, 0), Vector3.UP, prof, 18, cap_c, Color(col.lightened(0.15).r, col.lightened(0.15).g, col.lightened(0.15).b, 0.18))
	# glowing gills under the cap
	var gill := col.lightened(0.45)
	FL._lathe(b, top + Vector3(0, -0.04, 0), Vector3.DOWN, [Vector2(r * 0.95, 0.0), Vector2(r * 0.55, 0.03), Vector2(0.06, 0.05)], 18,
		Color(gill.r, gill.g, gill.b, 0.9), Color(gill.r, gill.g, gill.b, 0.6))
	# spots
	var spot := col.lightened(0.6)
	for k in 9:
		var a := rng.randf() * TAU
		var t := rng.randf_range(0.15, 0.8)
		var pr: Vector2
		var idx := int(t * (prof.size() - 1))
		var f := t * (prof.size() - 1) - idx
		pr = (prof[idx] as Vector2).lerp(prof[mini(idx + 1, prof.size() - 1)], f)
		var p := top + Vector3(cos(a) * pr.x, pr.y - 0.015, sin(a) * pr.x)
		var sr := rng.randf_range(0.025, 0.05)
		FL._ball(b, p, Vector3(sr, sr * 0.45, sr), Color(spot.r, spot.g, spot.b, 1.0), 2, 6)
	return b.to_mesh()
