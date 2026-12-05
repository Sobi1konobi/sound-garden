extends Node
## Day and night. Moves the sun and moon across the sky, colours the sky
## through sunrise, day, sunset and night, dims the world to moonlight, and
## sets the global shader value `night` (0 by day, 1 at night) that makes the
## plants glow. At night it also lights the puzzle places with luminous
## flora, gives enemies glowing purple and cyan markings, and fills the air
## around the Traveler with silver motes.
##
## Attached to the region after it is built (main.gd); the region's own
## sun, environment and sky are read as the "day" look, so the restoration
## brightening each region does still shows through.

const FL := preload("res://scripts/world/flora.gd")
const ML := preload("res://scripts/world/mesh_lib.gd")
const NightFlora := preload("res://scripts/world/night_flora.gd")
const Wisp := preload("res://scripts/gameplay/luminara_wisp.gd")
## Luminara Wisps called up each night (none under the sea).
const WISPS_PER_NIGHT := 6

## A whole day, in seconds (dawn to dawn): about 13 minutes of daylight and
## 7 of night.
const DAY_LENGTH := 1200.0
const NOON_HEIGHT := deg_to_rad(62.0)
const MOON_HEIGHT := deg_to_rad(55.0)

# the sky at dusk and at night (the day colours are the region's own)
const DUSK := {
	"top_color": Color(0.22, 0.26, 0.52), "mid_color": Color(0.66, 0.46, 0.56),
	"horizon_color": Color(1.0, 0.6, 0.38), "ground_color": Color(0.3, 0.24, 0.26),
	"cloud_light": Color(1.0, 0.72, 0.55), "cloud_shadow": Color(0.46, 0.34, 0.48),
	"sun_tint": Color(1.0, 0.55, 0.3),
}
const NIGHT := {
	"top_color": Color(0.012, 0.024, 0.07), "mid_color": Color(0.025, 0.05, 0.12),
	"horizon_color": Color(0.06, 0.11, 0.18), "ground_color": Color(0.02, 0.04, 0.05),
	"cloud_light": Color(0.2, 0.24, 0.34), "cloud_shadow": Color(0.05, 0.07, 0.12),
	"sun_tint": Color(1.0, 0.55, 0.3),
}
# shader defaults, for sky colours a region leaves unset
const SKY_DEFAULTS := {
	"top_color": Color(0.24, 0.47, 0.85), "mid_color": Color(0.5, 0.7, 0.93),
	"horizon_color": Color(0.88, 0.88, 0.84), "ground_color": Color(0.32, 0.38, 0.34),
	"cloud_light": Color(1.0, 0.98, 0.95), "cloud_shadow": Color(0.58, 0.64, 0.78),
	"sun_tint": Color(1.0, 0.88, 0.68),
}
const MOONLIGHT := Color(0.56, 0.68, 1.0)
const NIGHT_AMBIENT := Color(0.16, 0.3, 0.4)        # deep blue-green
const NIGHT_FOG := Color(0.04, 0.08, 0.12)
const DUSK_LIGHT := Color(1.0, 0.58, 0.34)
const MARK_PURPLE := Color(0.62, 0.3, 1.0)
const MARK_CYAN := Color(0.25, 0.95, 1.0)

var region: Node3D
var env: Environment
var sun: DirectionalLight3D
var sky_mat: ShaderMaterial = null
var underwater := false
## 0 by day, 1 at night (smoothly through dusk and dawn); also the shader global
var night := 0.0
var dusk := 0.0
var paused_clock := false

var _noon_up := Vector3.UP      # where the sun stands at noon
var _moon_up := Vector3.UP      # where the moon stands at midnight
var _east := Vector3.RIGHT
var _base := {}
var _wrote := {}
var _motes: GPUParticles3D
var _beacons: Array = []        # [light, material]
var _mark_mats: Array[StandardMaterial3D] = []
var _mark_t := 0.0
var _save_t := 0.0
var _flora: Node3D
var _lamp: OmniLight3D       # a soft moonlit glow about the Traveler at night
var _debug_i := 0
var _world_built := false
var _wisps: Array = []
var _wisp_night := false
var _wisp_rng := RandomNumberGenerator.new()


## Builds the cycle for a region (call once it has generated).
func setup(r: Node3D) -> void:
	region = r
	name = "DayNight"
	env = r.get("env")
	sun = r.get("sun")
	underwater = r.get("underwater") == true
	if env != null and env.sky != null and env.sky.sky_material is ShaderMaterial:
		var sm := env.sky.sky_material as ShaderMaterial
		if sm.shader != null and sm.shader.resource_path.ends_with("shaders/sky.gdshader"):
			sky_mat = sm
	# the region's authored sun sets the line the sun travels along
	var d0 := Vector3(0.3, 0.6, 0.7)
	if sun != null:
		d0 = sun.global_transform.basis.z.normalized()
	var h0 := Vector3(d0.x, 0.0, d0.z)
	h0 = h0.normalized() if h0.length() > 0.01 else Vector3.BACK
	_east = Vector3.UP.cross(h0).normalized()
	_noon_up = (Vector3.UP * sin(NOON_HEIGHT) + h0 * cos(NOON_HEIGHT)).normalized()
	_moon_up = (Vector3.UP * sin(MOON_HEIGHT) - h0 * cos(MOON_HEIGHT) * 0.8).normalized()
	if sky_mat != null:
		sky_mat.set_shader_parameter("day_cycle", true)
	_build_motes()
	_lamp = OmniLight3D.new()
	_lamp.light_color = Color(0.72, 0.86, 1.0)
	_lamp.omni_range = 7.0
	_lamp.omni_attenuation = 1.4
	_lamp.light_energy = 0.0
	_lamp.shadow_enabled = false
	_lamp.visible = false
	add_child(_lamp)
	_build_marks()
	_apply(0.0)


## The beacons and the night flora are placed by casting rays onto the
## ground, which only works once the region is switched on (a disabled
## region's ground is out of the physics world), so this runs on the first
## frame the cycle is live.
func _build_world() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	_build_beacons()
	if not underwater:
		_flora = NightFlora.new()
		_flora.name = "NightFlora"
		region.add_child(_flora)
		_flora.call("setup", region, self)


func _process(delta: float) -> void:
	if not _world_built:
		_world_built = true
		_build_world()
	if not paused_clock:
		GameState.time_of_day = fposmod(GameState.time_of_day + delta / DAY_LENGTH, 1.0)
	_apply(delta)
	_save_t += delta
	if _save_t > 60.0:
		_save_t = 0.0
		GameState.save_progress()


## Skips the clock on (debug key): to the next dawn, noon, dusk or midnight.
func skip_ahead() -> String:
	var marks := [0.0, 0.25, 0.5, 0.75]
	var names := ["Midnight", "Sunrise", "Noon", "Sunset"]
	var t := GameState.time_of_day + 0.05
	var best := 0
	var best_d := 2.0
	for i in marks.size():
		var d := fposmod(float(marks[i]) - t - 0.01, 1.0)
		if d < best_d:
			best_d = d
			best = i
	GameState.time_of_day = fposmod(float(marks[best]) - 0.035, 1.0)
	return names[best]


## (Debug) the next of the night flora to look at: [name, position].
func debug_next_flora() -> Array:
	if _flora == null:
		return []
	var spots: Array = _flora.call("debug_spots")
	if spots.is_empty():
		return []
	_debug_i = (_debug_i + 1) % spots.size()
	return spots[_debug_i]


func sun_direction() -> Vector3:
	var a := (GameState.time_of_day - 0.25) * TAU
	return (_east * cos(a) + _noon_up * sin(a)).normalized()


func moon_direction() -> Vector3:
	var a := (GameState.time_of_day - 0.25) * TAU
	return (-_east * cos(a) - _moon_up * sin(a)).normalized()


func _apply(delta: float) -> void:
	var sd := sun_direction()
	var md := moon_direction()
	var s := sd.y
	night = smoothstep(0.06, -0.16, s)
	dusk = clampf(1.0 - absf(s - 0.03) / 0.26, 0.0, 1.0) * (1.0 - night * 0.7)
	RenderingServer.global_shader_parameter_set(&"night", night)

	# ---- the light: the sun by day, the moon by night
	if sun != null:
		var src := sd
		var moon := s < -0.04
		if moon:
			src = md
		if not underwater:
			var up := Vector3.UP if absf(src.y) < 0.98 else Vector3.BACK
			sun.global_transform.basis = Basis.looking_at(-src, up)
		var sun_e := smoothstep(-0.04, 0.14, s)
		var moon_e := smoothstep(-0.04, -0.16, s) * smoothstep(0.0, 0.18, md.y) if not underwater else smoothstep(-0.04, -0.16, s)
		_drive(sun, &"light_energy", func(b): return b * sun_e + 0.6 * moon_e if not moon else 0.6 * moon_e)
		_drive(sun, &"light_color", func(b): return (b as Color).lerp(DUSK_LIGHT, dusk * 0.85) if not moon else MOONLIGHT)

	# ---- the air and the ambient light
	if env != null:
		if env.ambient_light_source == Environment.AMBIENT_SOURCE_SKY:
			_drive(env, &"ambient_light_sky_contribution", func(b): return lerpf(b, 0.2, night))
		_drive(env, &"ambient_light_color", func(b): return (b as Color).lerp(NIGHT_AMBIENT, night))
		_drive(env, &"ambient_light_energy", func(b): return b * lerpf(1.0, 0.75, night) * lerpf(1.0, 0.9, dusk))
		_drive(env, &"fog_light_color", func(b): return (b as Color).lerp(Color(0.95, 0.62, 0.5), dusk * 0.45).lerp(NIGHT_FOG, night))
		_drive(env, &"tonemap_exposure", func(b): return b * lerpf(1.0, 1.45, night))
		_drive(env, &"volumetric_fog_albedo", func(b): return (b as Color).lerp(Color(0.35, 0.45, 0.6), night))

	# ---- the sky
	if sky_mat != null:
		sky_mat.set_shader_parameter("sun_dir", sd)
		sky_mat.set_shader_parameter("moon_dir", md)
		sky_mat.set_shader_parameter("night", night)
		for k in DUSK.keys():
			var key: String = "shader_parameter/" + str(k)
			if sky_mat.get(key) == null:
				sky_mat.set(key, SKY_DEFAULTS[k])
			_drive(sky_mat, StringName(key), func(b): return (b as Color).lerp(DUSK[k], dusk * 0.8).lerp(NIGHT[k], night))

	# ---- night lights: puzzle beacons, enemy markings, silver motes
	var pulse := 0.8 + 0.2 * sin(Time.get_ticks_msec() * 0.0014)
	for bc in _beacons:
		var l: OmniLight3D = bc[0]
		l.light_energy = night * 1.6 * pulse
		l.visible = night > 0.02
		(bc[1] as StandardMaterial3D).emission_energy_multiplier = night * 3.0 * pulse
		(bc[2] as Node3D).visible = night > 0.02
	for i in _mark_mats.size():
		_mark_mats[i].emission_energy_multiplier = night * (2.4 + 0.8 * sin(Time.get_ticks_msec() * 0.003 + i * 2.0))
	_mark_t -= delta
	if _mark_t <= 0.0:
		_mark_t = 1.0
		_mark_enemies()
	if _motes != null:
		_motes.amount_ratio = night
		_motes.emitting = night > 0.05
		var cam := get_viewport().get_camera_3d()
		if cam != null:
			_motes.global_position = cam.global_position
	var pl = region.get("listener_target")
	if pl is Node3D and is_instance_valid(pl):
		_lamp.global_position = (pl as Node3D).global_position + Vector3(0, 2.4, 0.6)
		_lamp.light_energy = night * 0.9
		_lamp.visible = night > 0.03
	if _flora != null:
		_flora.call("tick", delta, night)
	_tick_wisps()


# ================================================================ Luminara Wisps

## At full dark the Luminara Wisps rise around the region's landmarks (and
## one not far from the Traveler); at first light they fade away.
func _tick_wisps() -> void:
	if underwater or region == null or not _world_built:
		return
	if night > 0.7 and not _wisp_night:
		_wisp_night = true
		if not GameState.restored and GameState.in_game:
			_spawn_wisps()
	elif night < 0.3 and _wisp_night:
		_wisp_night = false
		for w in _wisps:
			if is_instance_valid(w):
				w.call("dissipate")
		_wisps.clear()


func _spawn_wisps() -> void:
	var spots: Array[Vector3] = []
	var space := region.get_world_3d().direct_space_state
	var pl = region.get("listener_target")
	if pl is Node3D and is_instance_valid(pl):
		var pp := (pl as Node3D).global_position
		var a := _wisp_rng.randf() * TAU
		spots.append(pp + Vector3(cos(a), 0, sin(a)) * 22.0)
	if region.has_method("map_markers"):
		var markers: Array = region.call("map_markers")
		markers.shuffle()
		for mk in markers:
			if spots.size() >= WISPS_PER_NIGHT:
				break
			var p2: Vector2 = mk[1]
			var a := _wisp_rng.randf() * TAU
			spots.append(Vector3(p2.x, 0, p2.y) + Vector3(cos(a), 0, sin(a)) * _wisp_rng.randf_range(6.0, 11.0))
	for s in spots:
		var hit := _ground(space, s)
		if hit.is_empty():
			continue
		var at: Vector3 = (hit["position"] as Vector3) + Vector3(0, 3.6, 0)
		var w = Wisp.new()
		w.position = at
		w.home = at
		region.add_child(w)
		_wisps.append(w)


## Debug: wisps right now, close by.
func debug_spawn_wisps() -> void:
	_wisp_night = true
	_spawn_wisps()


## Drives a property from the region's own (day) value. If something else
## changes it (a restoration tween, say), that becomes the new day value.
func _drive(obj: Object, prop: StringName, f: Callable) -> void:
	var key := "%d:%s" % [obj.get_instance_id(), prop]
	var cur = obj.get(prop)
	if cur == null:
		return
	if not _base.has(key) or not _same(cur, _wrote[key]):
		_base[key] = cur
	var v = f.call(_base[key])
	obj.set(prop, v)
	_wrote[key] = obj.get(prop)


static func _same(a, b) -> bool:
	if a is float and b is float:
		return is_equal_approx(a, b)
	if a is Color and b is Color:
		return (a as Color).is_equal_approx(b)
	return a == b


# ================================================================ silver motes

func _build_motes() -> void:
	_motes = GPUParticles3D.new()
	_motes.amount = 140
	_motes.lifetime = 7.0
	_motes.preprocess = 4.0
	_motes.visibility_aabb = AABB(Vector3(-20, -8, -20), Vector3(40, 16, 40))
	_motes.local_coords = false
	_motes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(16, 4, 16)
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 180.0
	pm.initial_velocity_min = 0.05
	pm.initial_velocity_max = 0.25
	pm.gravity = Vector3(0, 0.04, 0)
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.6
	pm.turbulence_noise_scale = 3.0
	pm.scale_min = 0.5
	pm.scale_max = 1.3
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0))
	fade.set_color(1, Color(1, 1, 1, 0))
	fade.add_point(0.2, Color(1, 1, 1, 1))
	fade.add_point(0.8, Color(1, 1, 1, 1))
	var ft := GradientTexture1D.new()
	ft.gradient = fade
	pm.color_ramp = ft
	_motes.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.07, 0.07)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color(0.92, 0.95, 1.0)
	m.albedo_texture = _dot_texture()
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	q.material = m
	_motes.draw_pass_1 = q
	_motes.emitting = false
	add_child(_motes)


static func _dot_texture() -> Texture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.35, Color(0.9, 0.93, 1.0, 0.7))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 32
	t.height = 32
	return t


# ================================================================ puzzle places

## Every place on the region's map gets a ring of luminous caps and bulbs and
## a soft light that come up at night.
func _build_beacons() -> void:
	if not region.has_method("map_markers"):
		return
	var markers: Array = region.call("map_markers")
	var space := region.get_world_3d().direct_space_state
	var i := 0
	for mk in markers:
		var p2: Vector2 = mk[1]
		var col: Color = mk[2]
		var hit := _ground(space, Vector3(p2.x, 0, p2.y))
		if hit.is_empty():
			continue
		var at: Vector3 = hit["position"]
		var node := Node3D.new()
		node.name = "NightBeacon_%d" % i
		region.add_child(node)
		node.global_position = at
		var glow_col := col.lerp(Color(0.25, 0.95, 0.85), 0.35)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = glow_col.darkened(0.5)
		mat.emission_enabled = true
		mat.emission = glow_col
		mat.emission_energy_multiplier = 0.0
		mat.roughness = 0.5
		var fm := FL.material("glow", {"glow_color": glow_col, "glow_strength": 2.6, "day_glow": 0.08})
		var rng := RandomNumberGenerator.new()
		rng.seed = 900 + i
		var n := 9
		for k in n:
			var a := TAU * k / n + rng.randf_range(-0.2, 0.2)
			var r := rng.randf_range(3.2, 5.0)
			var q := at + Vector3(cos(a) * r, 0, sin(a) * r)
			var h := _ground(space, q)
			if h.is_empty() or absf((h["position"] as Vector3).y - at.y) > 2.5 or (h["normal"] as Vector3).y < 0.7:
				continue
			var mi := MeshInstance3D.new()
			mi.mesh = FL.glowcaps(rng.randi()) if k % 3 != 0 else FL.glowbulb(rng.randi())
			mi.material_override = fm
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.add_child(mi)
			mi.global_position = h["position"]
			mi.rotation.y = rng.randf() * TAU
			mi.scale = Vector3.ONE * rng.randf_range(0.9, 1.4)
		# a few motes hovering over the place
		var motes := Node3D.new()
		node.add_child(motes)
		for k in 7:
			var orb := MeshInstance3D.new()
			orb.mesh = ML.sphere(0.06, 8, 5)
			orb.material_override = mat
			orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			orb.position = Vector3(rng.randf_range(-3, 3), rng.randf_range(0.8, 2.6), rng.randf_range(-3, 3))
			motes.add_child(orb)
			var tw := orb.create_tween().set_loops()
			tw.tween_property(orb, "position:y", orb.position.y + 0.5, rng.randf_range(1.6, 2.6)).set_trans(Tween.TRANS_SINE)
			tw.tween_property(orb, "position:y", orb.position.y, rng.randf_range(1.6, 2.6)).set_trans(Tween.TRANS_SINE)
		var light := OmniLight3D.new()
		light.light_color = glow_col
		light.omni_range = 9.0
		light.light_energy = 0.0
		light.shadow_enabled = false
		light.position = Vector3(0, 1.6, 0)
		light.visible = false
		node.add_child(light)
		_beacons.append([light, mat, motes])
		i += 1


func _ground(space: PhysicsDirectSpaceState3D, p: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, 400.0, p.z), Vector3(p.x, -200.0, p.z))
	q.collision_mask = 1
	q.collide_with_areas = false
	return space.intersect_ray(q)


# ================================================================ enemy markings

func _build_marks() -> void:
	for c in [MARK_PURPLE, MARK_CYAN]:
		var m := StandardMaterial3D.new()
		m.albedo_color = (c as Color).darkened(0.6)
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = 0.0
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color.a = 0.85
		_mark_mats.append(m)


## Enemies wear glowing purple and cyan rings at night: one on the ground
## beneath them and one turning about them.
func _mark_enemies() -> void:
	if night < 0.02:
		return
	for e in get_tree().get_nodes_in_group("enemy"):
		if not (e is Node3D) or (e as Node3D).has_meta("night_mark"):
			continue
		var en := e as Node3D
		en.set_meta("night_mark", true)
		var size := _extent(en)
		var mark := Node3D.new()
		mark.name = "NightMark"
		en.add_child(mark)
		var ground := MeshInstance3D.new()
		var t := TorusMesh.new()
		t.inner_radius = size * 0.82
		t.outer_radius = size * 0.9
		t.rings = 48
		t.ring_segments = 4
		ground.mesh = t
		ground.material_override = _mark_mats[0]
		ground.position = Vector3(0, 0.06, 0)
		ground.scale = Vector3(1, 0.25, 1)
		ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mark.add_child(ground)
		var band := MeshInstance3D.new()
		var t2 := TorusMesh.new()
		t2.inner_radius = size * 0.62
		t2.outer_radius = size * 0.66
		t2.rings = 48
		t2.ring_segments = 4
		band.mesh = t2
		band.material_override = _mark_mats[1]
		band.position = Vector3(0, size * 0.55, 0)
		band.rotation = Vector3(0.35, 0, 0.2)
		band.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mark.add_child(band)
		var tw := band.create_tween().set_loops()
		tw.tween_property(band, "rotation:y", TAU, 6.0).from(0.0)


static func _extent(n: Node3D) -> float:
	var best := 0.5
	for c in n.get_children():
		if c is MeshInstance3D and (c as MeshInstance3D).mesh != null:
			var ab := (c as MeshInstance3D).get_aabb()
			var sc := (c as Node3D).scale
			best = maxf(best, maxf(ab.size.x * sc.x, ab.size.z * sc.z) * 0.5 + absf((c as Node3D).position.x) * 0.3)
		elif c is Node3D and not c is Light3D:
			for g in c.get_children():
				if g is MeshInstance3D and (g as MeshInstance3D).mesh != null:
					var ab2 := (g as MeshInstance3D).get_aabb()
					best = maxf(best, maxf(ab2.size.x, ab2.size.z) * 0.5)
	return clampf(best, 0.5, 5.0)
