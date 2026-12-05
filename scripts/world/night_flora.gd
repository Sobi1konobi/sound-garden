extends Node3D
## The night flora: four musical plants that grow about every land region and
## come alive after dark (they glow only faintly by day).
##
##  - Harmonic Ferns (green / blue): big layered ferns whose fronds dip like
##    piano keys. Walking through one plays its cluster's own melody.
##  - Moonbell Mushrooms (blue / purple): giant bell-shaped mushrooms that
##    chime when touched. Their caps pulse slowly, in step with their group,
##    and a touch ripples a chime through the whole group.
##  - Lumen Drifters (gold / yellow): floating plant-like creatures that drift
##    a couple of metres up around old trees; their dangling tendrils sound
##    soft tones as you pass beneath.
##  - Whisper Grass (purple / blue): tall glowing grass that whispers when the
##    wind gusts through it, higher or lower with the wind's direction. Small
##    creatures hide in it, peeking out when you keep your distance.
##
## Placed by raycasting about the region's map places and trees, clear of the
## puzzles themselves, of water and of steep ground.

const FL := preload("res://scripts/world/flora.gd")
const ML := preload("res://scripts/world/mesh_lib.gd")

const FERN_TEAL := Color(0.2, 0.95, 0.85)       # musical plants: turquoise
const BELL_BLUE := Color(0.25, 0.45, 1.0)
const BELL_PURPLE := Color(0.62, 0.32, 1.0)
const DRIFT_GOLD := Color(1.0, 0.78, 0.28)
const WHISPER_VIOLET := Color(0.55, 0.45, 1.0)
const KEY_BASE := 523.25        # the pitch the fern / drifter tones are built at
const BELL_BASE := 392.0
# each fern cluster has its own melody (scale steps of the region's notes)
const MELODIES := [
	[0, 2, 4, 2, 0, 4, 6, 4],
	[4, 3, 2, 1, 0, 1, 2, 4],
	[0, 4, 3, 5, 4, 2, 1, 0],
	[2, 4, 6, 4, 5, 3, 1, 2],
	[6, 5, 4, 2, 4, 5, 6, 4],
	[0, 1, 2, 4, 2, 1, 0, 2],
	[3, 5, 4, 2, 3, 1, 0, 1],
	[1, 3, 5, 6, 5, 3, 2, 0],
]

var region: Node3D
var day_night: Node
var water_y := -1000.0

var _ferns: Array = []      # {pos, r, fronds: [[node, angle, press]], melody, step, cool: []}
var _bells: Array = []      # {group, node, mat, pos, r, note, cool}
var _bell_groups: Array = []    # [ [bell indices], phase ]
var _drifters: Array = []   # {node, tendrils, home, orbit, phase, height, note, cool}
var _patches: Array = []    # {pos, r, mat, critters: [[node, hide]]}
var _wind_angle := 0.0
var _gust_t := 4.0
var _gust := 0.0
var _gust_patch := -1
var _t := 0.0
var _anchors: Array[Vector3] = []
var _avoid: Array[Vector3] = []
var _placed: Array[Vector3] = []
var _space: PhysicsDirectSpaceState3D
var _rng := RandomNumberGenerator.new()
var _why := {}


func setup(r: Node3D, dn: Node) -> void:
	region = r
	day_night = dn
	var wy = r.get("water_y")
	if wy != null:
		water_y = float(wy)
	_space = r.get_world_3d().direct_space_state
	_rng.seed = 4242 + int(GameState.region) * 97
	if r.has_method("map_markers"):
		for mk in r.call("map_markers"):
			var p2: Vector2 = mk[1]
			_avoid.append(Vector3(p2.x, 0, p2.y))
			_anchors.append(Vector3(p2.x, 0, p2.y))
	var sp = r.get("spawn_point")
	if sp is Vector3:
		_anchors.append(sp)
	var trees: Array[Vector3] = []
	var spots = r.get("_tree_spots")
	if spots is Array:
		for t in spots:
			if t is Vector2:
				trees.append(Vector3(t.x, 0, t.y))
	var region_scale := 1.0 if GameState.region != 1 else 0.7    # the islands are smaller
	_build_ferns(int(8 * region_scale))
	_build_moonbells(int(6 * region_scale))
	_build_drifters(int(5 * region_scale), trees)
	_build_whisper_grass(int(6 * region_scale))


# ================================================================ placing

func _ground(p: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, 400.0, p.z), Vector3(p.x, -200.0, p.z))
	q.collision_mask = 1
	q.collide_with_areas = false
	return _space.intersect_ray(q)


## A good spot for a plant group of radius r near one of the anchors, or null.
func _find_spot(r: float, near: Array[Vector3] = [], min_d := 10.0, max_d := 34.0):
	var pool: Array[Vector3] = near if not near.is_empty() else _anchors
	if pool.is_empty():
		return null
	for attempt in 40:
		var a: Vector3 = pool[_rng.randi() % pool.size()]
		var ang := _rng.randf() * TAU
		var d := _rng.randf_range(min_d, max_d)
		var p := a + Vector3(cos(ang) * d, 0, sin(ang) * d)
		if not _clear(p, r):
			_why["clear"] = int(_why.get("clear", 0)) + 1
			continue
		var h := _ground(p)
		if h.is_empty():
			_why["nohit"] = int(_why.get("nohit", 0)) + 1
			continue
		var at: Vector3 = h["position"]
		if (h["normal"] as Vector3).y < 0.82 or at.y < water_y + 0.25:
			_why["slope_water"] = int(_why.get("slope_water", 0)) + 1
			continue
		var col = h.get("collider")
		if col == null or not (col is StaticBody3D) or (col as Node).is_in_group("puzzle_ground") \
				or (col as Node).is_in_group("interactable") or (col as Node).get_script() != null:
			var cn: String = "null" if col == null else "%s/%s" % [(col as Node).get_class(), (col as Node).name]
			_why[cn] = int(_why.get(cn, 0)) + 1
			continue
		# the ground round it has to be there too, and roughly level
		var ok := true
		for k in 4:
			var o := Vector3(cos(k * PI * 0.5), 0, sin(k * PI * 0.5)) * r * 0.8
			var h2 := _ground(p + o)
			if h2.is_empty() or absf((h2["position"] as Vector3).y - at.y) > 1.2 + r * 0.25 or (h2["position"] as Vector3).y < water_y + 0.2:
				ok = false
				break
		if not ok:
			_why["uneven"] = int(_why.get("uneven", 0)) + 1
			continue
		_placed.append(Vector3(at.x, 0, at.z))
		return at
	return null


func _clear(p: Vector3, r: float) -> bool:
	var flat := Vector3(p.x, 0, p.z)
	for a in _avoid:
		if flat.distance_to(a) < 11.0 + r:
			return false
	for q in _placed:
		if flat.distance_to(q) < 7.0 + r:
			return false
	return true


## The lowest ground in a ring about p (so a tree's own trunk isn't taken for
## the ground), or NAN.
func _ground_round(p: Vector3, r: float) -> float:
	var best := INF
	for k in 6:
		var o := Vector3(cos(k * TAU / 6.0), 0, sin(k * TAU / 6.0)) * r
		var h := _ground(p + o)
		if not h.is_empty() and (h["normal"] as Vector3).y > 0.6:
			best = minf(best, (h["position"] as Vector3).y)
	return NAN if best == INF else best


func _ground_y(p: Vector3, fallback: float) -> float:
	var h := _ground(p)
	if h.is_empty():
		return fallback
	return (h["position"] as Vector3).y


# ================================================================ Harmonic Ferns

func _build_ferns(count: int) -> void:
	var mat := FL.material("glow", {"glow_color": FERN_TEAL, "glow_strength": 2.4, "day_glow": 0.06,
		"pulse": 0.25, "wind_strength": 0.04, "bend_height": 1.6})
	var fronds_long: Array[ArrayMesh] = []
	var fronds_up: Array[ArrayMesh] = []
	for k in 3:
		fronds_long.append(_frond_mesh(1000 + k, 1.9, 0.38))
		fronds_up.append(_frond_mesh(2000 + k, 1.35, 0.85))
	for i in count:
		var at = _find_spot(2.2)
		if at == null:
			continue
		var node := Node3D.new()
		node.name = "HarmonicFern_%d" % i
		add_child(node)
		node.global_position = at
		var fronds: Array = []
		var n := 12
		for k in n:
			var outer := k % 2 == 0
			var ang := TAU * k / n + _rng.randf_range(-0.12, 0.12)
			var pivot := Node3D.new()
			pivot.rotation = Vector3(0, ang, 0)
			node.add_child(pivot)
			var mi := MeshInstance3D.new()
			mi.mesh = (fronds_long if outer else fronds_up)[_rng.randi() % 3]
			mi.material_override = mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.scale = Vector3.ONE * _rng.randf_range(0.9, 1.15)
			pivot.add_child(mi)
			fronds.append([pivot, ang, 0.0])
		# a curled fiddlehead or two in the middle
		var core := MeshInstance3D.new()
		core.mesh = _fiddlehead_mesh(3000 + i)
		core.material_override = mat
		node.add_child(core)
		var cools: Array[float] = []
		cools.resize(n)
		cools.fill(0.0)
		_ferns.append({"pos": at, "r": 2.1, "fronds": fronds, "melody": MELODIES[i % MELODIES.size()],
			"step": 0, "cool": cools, "wave": _rng.randf() * 10.0})


## One frond along +Z, its base at the origin: a rising stem with paired
## leaflets, green at the base and teal-blue toward the tip, the veins and
## tips glowing (vertex alpha).
func _frond_mesh(seed_value: int, length: float, rise: float) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var b := FL.Buf.new()
	var steps := 14
	var pts: Array[Vector3] = []
	for i in steps + 1:
		var t := float(i) / steps
		pts.append(Vector3(0, sin(t * PI * 0.8) * length * rise - t * t * 0.25 * length * (1.0 - rise), t * length))
	FL._stem(b, pts, 0.022, 0.006, Color(0.12, 0.3, 0.16, 0.2), Color(0.2, 0.6, 0.55, 0.9), 4)
	for i in range(1, steps):
		var t := float(i) / steps
		var at := pts[i]
		var d := (pts[i + 1] - pts[i - 1]).normalized()
		var side := d.cross(Vector3.UP).normalized()
		var L := sin(t * PI) * 0.3 * length + 0.03
		var base_col := Color(0.14, 0.42, 0.2, 0.08).lerp(Color(0.12, 0.45, 0.62, 0.25), t)
		var tip_col := Color(0.3, 0.75, 0.55, 0.75).lerp(Color(0.35, 0.8, 1.0, 1.0), t)
		for sgn: float in [-1.0, 1.0]:
			var ldir := (side * sgn + d * 0.45 + Vector3(0, -0.1, 0)).normalized()
			FL._leaf(b, at, ldir, Vector3.UP, L, L * 0.3, base_col, tip_col, 3, 0.2, 0.2, 0.4)
	return b.to_mesh()


func _fiddlehead_mesh(seed_value: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var b := FL.Buf.new()
	for k in 3:
		var a := rng.randf() * TAU
		var base := Vector3(cos(a), 0, sin(a)) * 0.15
		var pts: Array[Vector3] = []
		var h := rng.randf_range(0.5, 0.8)
		for i in 9:
			var t := float(i) / 8.0
			pts.append(base + Vector3(0, t * h, 0))
		# the curl at the top
		for i in 7:
			var c := float(i) / 6.0 * PI * 1.4
			pts.append(base + Vector3(sin(c) * 0.09, h + (1.0 - cos(c)) * -0.0 + sin(c * 0.5) * 0.08, 0).rotated(Vector3.UP, a))
		FL._stem(b, pts, 0.03, 0.02, Color(0.15, 0.45, 0.25, 0.2), Color(0.3, 0.9, 0.8, 1.0), 5)
	return b.to_mesh()


# ================================================================ Moonbell Mushrooms

func _build_moonbells(groups: int) -> void:
	var shader := load("res://shaders/moonbell.gdshader") as Shader
	var mesh := _moonbell_mesh()
	for g in groups:
		var at = _find_spot(3.5)
		if at == null:
			continue
		var phase := _rng.randf() * TAU
		var members: Array = []
		var n := _rng.randi_range(3, 5)
		for k in n:
			var ang := TAU * k / n + _rng.randf_range(-0.4, 0.4)
			var d := 0.0 if k == 0 else _rng.randf_range(1.8, 3.4)
			var p: Vector3 = at + Vector3(cos(ang) * d, 0, sin(ang) * d)
			p.y = _ground_y(p, at.y) - 0.05
			var h := _rng.randf_range(2.4, 3.4) if k == 0 else _rng.randf_range(1.3, 2.4)
			var mat := ShaderMaterial.new()
			mat.shader = shader
			mat.set_shader_parameter("phase", phase)
			mat.set_shader_parameter("glow_a", BELL_BLUE)
			mat.set_shader_parameter("glow_b", BELL_PURPLE)
			var node := Node3D.new()
			node.name = "Moonbell_%d_%d" % [g, k]
			add_child(node)
			node.global_position = p
			node.rotation = Vector3(_rng.randf_range(-0.06, 0.06), _rng.randf() * TAU, _rng.randf_range(-0.06, 0.06))
			var mi := MeshInstance3D.new()
			mi.mesh = mesh
			mi.material_override = mat
			mi.scale = Vector3.ONE * h
			node.add_child(mi)
			# the stem is solid
			var body := StaticBody3D.new()
			var cs := CollisionShape3D.new()
			var cyl := CylinderShape3D.new()
			cyl.radius = 0.09 * h
			cyl.height = h * 0.8
			cs.shape = cyl
			cs.position = Vector3(0, h * 0.4, 0)
			body.add_child(cs)
			node.add_child(body)
			members.append(_bells.size())
			_bells.append({"group": _bell_groups.size(), "node": mi, "mat": mat, "pos": p, "h": h,
				"note": [0, 2, 4, 5, 6][k % 5], "cool": 0.0, "flash": 0.0})
		var light := OmniLight3D.new()
		light.light_color = BELL_BLUE.lerp(BELL_PURPLE, 0.4)
		light.omni_range = 8.0
		light.light_energy = 0.0
		light.shadow_enabled = false
		add_child(light)
		light.global_position = at + Vector3(0, 1.6, 0)
		_bell_groups.append({"members": members, "phase": phase, "light": light})


## A giant bell-shaped mushroom, 1 unit tall: a slim pale stem and a deep
## bell cap with a flared, glowing rim and glowing gills inside.
func _moonbell_mesh() -> ArrayMesh:
	var b := FL.Buf.new()
	var stem: Array[Vector3] = []
	for i in 9:
		var t := float(i) / 8.0
		stem.append(Vector3(sin(t * 2.0) * 0.03, t * 0.78, 0))
	FL._stem(b, stem, 0.085, 0.06, Color(0.5, 0.55, 0.78, 0.05), Color(0.62, 0.62, 0.9, 0.25), 10)
	var top := stem[-1]
	# the bell: (radius, height) from the crown down to the flared rim
	FL._lathe(b, top + Vector3(0, -0.36, 0), Vector3.UP, [
		Vector2(0.34, -0.02), Vector2(0.3, 0.02), Vector2(0.24, 0.1), Vector2(0.2, 0.2),
		Vector2(0.18, 0.3), Vector2(0.15, 0.38), Vector2(0.09, 0.44), Vector2(0.0, 0.46),
	], 18, Color(0.3, 0.3, 0.85, 1.0), Color(0.42, 0.3, 0.8, 0.3))
	# inside of the bell, glowing gills
	var up := Vector3.UP
	for g in 16:
		var a := float(g) / 16.0 * TAU
		var dir := Vector3(cos(a), 0, sin(a))
		FL._leaf(b, top + Vector3(0, 0.05, 0) + dir * 0.03, (dir * 0.9 - up * 0.85).normalized(), dir, 0.4, 0.035,
			Color(0.55, 0.55, 1.0, 1.0), Color(0.7, 0.5, 1.0, 1.0), 2, 0.0)
	# a ring of dewdrop spots round the cap
	for s in 10:
		var a := float(s) / 10.0 * TAU + 0.3
		var p := top + Vector3(cos(a) * 0.19, -0.12, sin(a) * 0.19)
		FL._ball(b, p, Vector3(0.022, 0.016, 0.022), Color(0.8, 0.85, 1.0, 1.0), 2, 6)
	return b.to_mesh()


# ================================================================ Lumen Drifters

func _build_drifters(groups: int, trees: Array[Vector3]) -> void:
	var mat := FL.material("glow", {"glow_color": DRIFT_GOLD, "glow_strength": 2.8, "day_glow": 0.12,
		"pulse": 0.4, "wind_strength": 0.0, "bend_height": 1.0})
	var body_mesh := _drifter_body()
	var tendril_mesh := _drifter_tendrils()
	# old trees near the region's places are where they gather
	var hosts: Array[Vector3] = []
	if region.has_method("map_markers"):
		for mk in region.call("map_markers"):
			if String(mk[0]).contains("Tree"):
				var p2: Vector2 = mk[1]
				hosts.append(Vector3(p2.x, 0, p2.y))
	var near_trees: Array[Vector3] = []
	for t in trees:
		for a in _anchors:
			if t.distance_to(Vector3(a.x, 0, a.z)) < 40.0:
				near_trees.append(t)
				break
	near_trees.shuffle()
	for g in groups:
		var centre = null
		if g < hosts.size():
			# round a great tree: just outside its trunk
			var h := hosts[g]
			centre = h + Vector3(9.0, 0, 4.0)
			centre.y = _ground_round(centre, 3.0)
			if is_nan(centre.y):
				centre = null
		while centre == null and not near_trees.is_empty():
			var t: Vector3 = near_trees.pop_back()
			if not _clear(t, 3.0):
				continue
			var gy := _ground_round(t, 3.5)
			if is_nan(gy) or gy < water_y + 0.3:
				continue
			centre = Vector3(t.x, gy, t.z)
			_placed.append(Vector3(t.x, 0, t.z))
		if centre == null:
			centre = _find_spot(3.0)
		if centre == null:
			continue
		var light := OmniLight3D.new()
		light.light_color = DRIFT_GOLD
		light.omni_range = 7.5
		light.light_energy = 0.0
		light.shadow_enabled = false
		add_child(light)
		light.global_position = centre + Vector3(0, 2.6, 0)
		var n := _rng.randi_range(5, 8)
		var members: Array = []
		for k in n:
			var node := Node3D.new()
			node.name = "LumenDrifter_%d_%d" % [g, k]
			add_child(node)
			var body := MeshInstance3D.new()
			body.mesh = body_mesh
			body.material_override = mat
			body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.add_child(body)
			var tend := MeshInstance3D.new()
			tend.mesh = tendril_mesh
			tend.material_override = mat
			tend.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.add_child(tend)
			var s := _rng.randf_range(0.7, 1.25)
			node.scale = Vector3.ONE * s
			var d := {"node": node, "tend": tend, "home": centre, "orbit": _rng.randf_range(2.2, 5.5),
				"ang": _rng.randf() * TAU, "speed": _rng.randf_range(0.05, 0.12) * (1.0 if _rng.randf() < 0.5 else -1.0),
				"height": _rng.randf_range(1.8, 3.4), "phase": _rng.randf() * TAU,
				"note": [0, 2, 4, 6, 7, 4, 2, 5][k % 8], "cool": _rng.randf_range(0.0, 3.0), "group": g, "light": light}
			_drifters.append(d)
			members.append(d)
			_place_drifter(d, 0.0)


func _place_drifter(d: Dictionary, t: float) -> void:
	var ang: float = d["ang"] + t * float(d["speed"])
	var home: Vector3 = d["home"]
	var r: float = d["orbit"] + sin(t * 0.21 + float(d["phase"])) * 0.6
	var y: float = home.y + float(d["height"]) + sin(t * 0.7 + float(d["phase"])) * 0.25
	var node: Node3D = d["node"]
	node.global_position = Vector3(home.x + cos(ang) * r, y, home.z + sin(ang) * r)
	node.rotation.y = -ang
	var tend: Node3D = d["tend"]
	tend.rotation = Vector3(sin(t * 1.1 + float(d["phase"])) * 0.12, 0, cos(t * 0.9 + float(d["phase"])) * 0.12)


## The floating body: a soft golden dome with a bright heart, its origin at
## the base of the dome.
func _drifter_body() -> ArrayMesh:
	var b := FL.Buf.new()
	FL._lathe(b, Vector3.ZERO, Vector3.UP, [
		Vector2(0.0, -0.04), Vector2(0.24, -0.02), Vector2(0.3, 0.06), Vector2(0.28, 0.16),
		Vector2(0.2, 0.26), Vector2(0.1, 0.31), Vector2(0.0, 0.32),
	], 14, Color(1.0, 0.82, 0.4, 0.55), Color(1.0, 0.9, 0.55, 0.35))
	FL._ball(b, Vector3(0, 0.1, 0), Vector3(0.1, 0.1, 0.1), Color(1.0, 0.95, 0.7, 1.0), 4, 8)
	# little frills round the rim
	for k in 10:
		var a := float(k) / 10.0 * TAU
		var dir := Vector3(cos(a), 0, sin(a))
		FL._leaf(b, dir * 0.26 + Vector3(0, -0.02, 0), (dir - Vector3.UP * 0.6).normalized(), dir, 0.12, 0.05,
			Color(1.0, 0.75, 0.3, 0.6), Color(1.0, 0.9, 0.5, 0.9), 1, 0.0)
	return b.to_mesh()


## Its dangling tendrils, each with a glowing bead at the tip.
func _drifter_tendrils() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 777
	var b := FL.Buf.new()
	for k in 7:
		var a := float(k) / 7.0 * TAU + rng.randf_range(-0.2, 0.2)
		var start := Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.06, 0.2)
		var length := rng.randf_range(0.9, 1.7)
		var pts: Array[Vector3] = []
		for i in 9:
			var t := float(i) / 8.0
			pts.append(start + Vector3(sin(t * 5.0 + k) * 0.05, -t * length, cos(t * 4.0 + k) * 0.05))
		FL._stem(b, pts, 0.012, 0.005, Color(1.0, 0.8, 0.35, 0.4), Color(1.0, 0.85, 0.45, 0.7), 4)
		FL._ball(b, pts[-1], Vector3(0.03, 0.04, 0.03), Color(1.0, 0.95, 0.6, 1.0), 2, 6)
	return b.to_mesh()


# ================================================================ Whisper Grass

func _build_whisper_grass(count: int) -> void:
	var meshes: Array[ArrayMesh] = []
	for k in 3:
		meshes.append(_whisper_tuft(5000 + k))
	var critter_mesh := ML.sphere(0.12, 10, 6)
	var critter_mat := StandardMaterial3D.new()
	critter_mat.albedo_color = Color(0.08, 0.06, 0.12)
	critter_mat.roughness = 0.9
	var eye_mat := StandardMaterial3D.new()
	eye_mat.albedo_color = Color(0.7, 1.0, 1.0)
	eye_mat.emission_enabled = true
	eye_mat.emission = Color(0.5, 1.0, 0.95)
	eye_mat.emission_energy_multiplier = 2.5
	for i in count:
		var at = _find_spot(3.6)
		if at == null:
			continue
		var mat := ShaderMaterial.new()
		mat.shader = load("res://shaders/glow_flora.gdshader")
		mat.set_shader_parameter("glow_color", WHISPER_VIOLET)
		mat.set_shader_parameter("glow_strength", 2.2)
		mat.set_shader_parameter("day_glow", 0.06)
		mat.set_shader_parameter("pulse", 0.3)
		mat.set_shader_parameter("wind_strength", 0.12)
		mat.set_shader_parameter("bend_height", 1.7)
		var node := Node3D.new()
		node.name = "WhisperGrass_%d" % i
		add_child(node)
		node.global_position = at
		# tufts over the patch, each on the ground beneath it
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		var spots: Array[Transform3D] = []
		for k in 72:
			var a := _rng.randf() * TAU
			var r := sqrt(_rng.randf()) * 3.4
			var p: Vector3 = at + Vector3(cos(a) * r, 0, sin(a) * r)
			p.y = _ground_y(p, at.y)
			if absf(p.y - at.y) > 1.5 or p.y < water_y:
				continue
			var tb := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * _rng.randf_range(0.8, 1.25))
			spots.append(Transform3D(tb, p - at))
		for v in 3:
			var mmv := MultiMesh.new()
			mmv.transform_format = MultiMesh.TRANSFORM_3D
			var mine: Array[Transform3D] = []
			for k in spots.size():
				if k % 3 == v:
					mine.append(spots[k])
			mmv.instance_count = mine.size()
			for k in mine.size():
				mmv.set_instance_transform(k, mine[k])
			mmv.mesh = meshes[v]
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mmv
			mmi.material_override = mat
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.add_child(mmi)
		# a few small creatures hiding in it
		var critters: Array = []
		for c in 3:
			var a := _rng.randf() * TAU
			var r := _rng.randf_range(0.6, 2.4)
			var p := Vector3(cos(a) * r, 0, sin(a) * r)
			p.y = _ground_y(at + p, at.y) - at.y
			var cr := Node3D.new()
			cr.position = p
			cr.rotation.y = _rng.randf() * TAU
			node.add_child(cr)
			var head := MeshInstance3D.new()
			head.mesh = critter_mesh
			head.material_override = critter_mat
			head.scale = Vector3(1.0, 0.85, 1.1)
			cr.add_child(head)
			for e in [-1.0, 1.0]:
				var eye := MeshInstance3D.new()
				eye.mesh = ML.sphere(0.035, 8, 5)
				eye.material_override = eye_mat
				eye.position = Vector3(e * 0.055, 0.03, -0.1)
				head.add_child(eye)
			critters.append({"node": head, "base": 0.95 + _rng.randf_range(-0.15, 0.2), "hide": 1.0, "phase": _rng.randf() * TAU})
			head.position.y = -0.3
		_patches.append({"pos": at, "r": 3.6, "mat": mat, "critters": critters})


## A tuft of tall grass: long slender blades, dark violet at the root to a
## glowing blue-violet at the tips.
func _whisper_tuft(seed_value: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var b := FL.Buf.new()
	for k in 11:
		var base := Vector3(rng.randf_range(-0.12, 0.12), 0, rng.randf_range(-0.12, 0.12))
		var lean := Vector3(rng.randf_range(-0.25, 0.25), 0, rng.randf_range(-0.25, 0.25))
		var h := rng.randf_range(1.1, 1.9)
		var c0 := Color(0.16, 0.1, 0.3, 0.05)
		var c1 := Color(0.4, 0.42, 0.95, 0.95).lerp(Color(0.62, 0.36, 0.95, 0.95), rng.randf())
		FL._blade(b, base, lean, h, rng.randf_range(0.03, 0.05), 6, c0, c1, rng.randf_range(-0.6, 0.6))
	return b.to_mesh()


## (Debug) where each kind of plant grows: [name, position].
func debug_spots() -> Array:
	var out: Array = []
	for f in _ferns:
		out.append(["Harmonic Ferns", f["pos"]])
	for g in _bell_groups:
		var m: Array = g["members"]
		if not m.is_empty():
			out.append(["Moonbell Mushrooms", _bells[m[0]]["pos"]])
	var seen := {}
	for d in _drifters:
		if not seen.has(d["group"]):
			seen[d["group"]] = true
			out.append(["Lumen Drifters", d["home"]])
	for p in _patches:
		out.append(["Whisper Grass", p["pos"]])
	return out


# ================================================================ alive

func tick(delta: float, night: float) -> void:
	_t += delta
	var pl = region.get("listener_target")
	var pp := Vector3(0, -1000, 0)
	var moving := false
	if pl is Node3D and is_instance_valid(pl):
		pp = (pl as Node3D).global_position
		var v = (pl as Node3D).get("velocity")
		moving = v is Vector3 and Vector2((v as Vector3).x, (v as Vector3).z).length() > 0.6
	_tick_ferns(delta, pp, moving, night)
	_tick_bells(delta, pp, night)
	_tick_drifters(delta, pp, night)
	_tick_grass(delta, pp, night)


func _tick_ferns(delta: float, pp: Vector3, moving: bool, night: float) -> void:
	for f in _ferns:
		var pos: Vector3 = f["pos"]
		var d := Vector2(pp.x - pos.x, pp.z - pos.z)
		var near := d.length() < 30.0
		if not near:
			continue
		var fronds: Array = f["fronds"]
		var cool: Array = f["cool"]
		# the keys ripple round the fern on their own at night, like a hand
		# running over them
		f["wave"] = float(f["wave"]) + delta
		var wave_i := int(float(f["wave"]) * 3.0) % fronds.size()
		var inside := d.length() < float(f["r"]) and absf(pp.y - pos.y) < 2.5
		var hit_i := -1
		if inside and moving:
			var ang := atan2(d.x, d.y)
			var best := 9.0
			for k in fronds.size():
				var diff := absf(wrapf(ang - float(fronds[k][1]), -PI, PI))
				if diff < best:
					best = diff
					hit_i = k
		for k in fronds.size():
			cool[k] = maxf(float(cool[k]) - delta, 0.0)
			var target := 0.0
			if k == hit_i and float(cool[k]) <= 0.0:
				cool[k] = 0.45
				fronds[k][2] = 1.0
				var mel: Array = f["melody"]
				var step: int = f["step"]
				var note: int = mel[step % mel.size()]
				f["step"] = step + 1
				var pitch := Audio.note_freq(note) / KEY_BASE
				Audio.play_at("fern_key", pos + Vector3(0, 0.8, 0), -4.0, pitch)
			if night > 0.3 and k == wave_i:
				target = 0.12
			var press: float = fronds[k][2]
			press = maxf(press - delta * 2.4, 0.0)
			fronds[k][2] = press
			var node: Node3D = fronds[k][0]
			var want := maxf(press * 0.45, target)
			node.rotation.x = lerpf(node.rotation.x, want, minf(delta * 14.0, 1.0))


func _tick_bells(delta: float, pp: Vector3, night: float) -> void:
	for g in _bell_groups:
		var l: OmniLight3D = g["light"]
		var ph: float = g["phase"]
		l.light_energy = night * (0.9 + 0.5 * sin(_t * 0.8 + ph))
		l.visible = night > 0.03
	for i in _bells.size():
		var b: Dictionary = _bells[i]
		b["cool"] = maxf(float(b["cool"]) - delta, 0.0)
		b["flash"] = maxf(float(b["flash"]) - delta * 0.9, 0.0)
		var mat: ShaderMaterial = b["mat"]
		mat.set_shader_parameter("flash", b["flash"])
		var pos: Vector3 = b["pos"]
		var h: float = b["h"]
		var d := Vector2(pp.x - pos.x, pp.z - pos.z).length()
		if d < 0.09 * h + 0.75 and pp.y < pos.y + h and pp.y > pos.y - 1.0 and float(b["cool"]) <= 0.0:
			_ring_bell(i, 0.0)
			# the rest of its group answers, one after another
			var members: Array = _bell_groups[int(b["group"])]["members"]
			var k := 1
			for m in members:
				if m != i:
					get_tree().create_timer(0.18 * k, false).timeout.connect(_ring_bell.bind(m, -7.0))
					k += 1


func _ring_bell(i: int, vol: float) -> void:
	var b: Dictionary = _bells[i]
	b["cool"] = 1.4
	b["flash"] = 1.0
	var pitch := Audio.note_freq(int(b["note"])) * 0.5 / BELL_BASE
	Audio.play_at("moonbell", (b["pos"] as Vector3) + Vector3(0, float(b["h"]) * 0.8, 0), vol - 2.0, pitch)
	var node: Node3D = b["node"]
	var base := Vector3.ONE * float(b["h"])
	var tw := node.create_tween()
	tw.tween_property(node, "scale", base * Vector3(1.05, 0.96, 1.05), 0.08)
	tw.tween_property(node, "scale", base, 0.5).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


func _tick_drifters(delta: float, pp: Vector3, night: float) -> void:
	var lit := {}
	for d in _drifters:
		var home: Vector3 = d["home"]
		var far := Vector2(pp.x - home.x, pp.z - home.z).length()
		if not lit.has(d["group"]):
			lit[d["group"]] = true
			var l: OmniLight3D = d["light"]
			l.light_energy = night * 1.3
			l.visible = night > 0.03
		if far > 60.0:
			continue
		_place_drifter(d, _t)
		d["cool"] = maxf(float(d["cool"]) - delta, 0.0)
		var node: Node3D = d["node"]
		var dd := node.global_position - pp
		# the tendrils sing when you pass beneath (or brush them)
		if Vector2(dd.x, dd.z).length() < 2.2 and dd.y > -0.5 and dd.y < 4.0 and float(d["cool"]) <= 0.0:
			d["cool"] = 2.5
			var pitch := Audio.note_freq(int(d["note"]) % GameState.NOTE_COUNT) / KEY_BASE
			Audio.play_at("drifter", node.global_position, -6.0, pitch)
			var tend: Node3D = d["tend"]
			var tw := tend.create_tween()
			tw.tween_property(tend, "scale", Vector3(1.1, 0.85, 1.1), 0.15)
			tw.tween_property(tend, "scale", Vector3.ONE, 1.2).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


func _tick_grass(delta: float, pp: Vector3, night: float) -> void:
	# the wind turns slowly; every so often a gust sweeps through
	_wind_angle = sin(_t * 0.031) * PI + sin(_t * 0.11) * 0.6
	_gust_t -= delta
	if _gust_t <= 0.0:
		_gust_t = _rng.randf_range(5.0, 10.0)
		_gust = 1.0
		# the nearest patch within earshot whispers
		var best := -1
		var best_d := 28.0
		for i in _patches.size():
			var d := (_patches[i]["pos"] as Vector3).distance_to(pp)
			if d < best_d:
				best_d = d
				best = i
		_gust_patch = best
		if best >= 0:
			# the wind's direction sets the pitch: from the north it's low, from the south high
			var pitch := 0.72 + 0.6 * (0.5 + 0.5 * cos(_wind_angle))
			Audio.play_at("whisper", (_patches[best]["pos"] as Vector3) + Vector3(0, 1.0, 0), -3.0, pitch)
	_gust = maxf(_gust - delta * 0.35, 0.0)
	for i in _patches.size():
		var p: Dictionary = _patches[i]
		var pos: Vector3 = p["pos"]
		var g := _gust if i == _gust_patch else _gust * 0.3
		(p["mat"] as ShaderMaterial).set_shader_parameter("wind_strength", 0.1 + g * 0.35)
		var far := Vector2(pp.x - pos.x, pp.z - pos.z).length()
		if far > 40.0:
			continue
		# the creatures in it duck down when you come close, and peek out
		# again once you keep your distance
		for c in p["critters"]:
			var near := far < float(p["r"]) + 3.5
			c["hide"] = move_toward(float(c["hide"]), 1.0 if near else 0.0, delta * (3.0 if near else 0.5))
			var head: Node3D = c["node"]
			var peek: float = c["base"]
			head.position.y = lerpf(peek, -0.35, float(c["hide"])) + sin(_t * 2.0 + float(c["phase"])) * 0.02
			if not near:
				head.rotation.y = lerp_angle(head.rotation.y, atan2(-(pp.x - pos.x), -(pp.z - pos.z)) - (head.get_parent() as Node3D).rotation.y, delta * 2.0)
