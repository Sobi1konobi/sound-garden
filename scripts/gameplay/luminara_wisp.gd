extends "res://scripts/gameplay/forest_creature.gd"
## The Luminara Wisp: a creature of the night, half jellyfish and half
## flower. A glowing golden core hangs inside a bell of translucent petals,
## long see-through tendrils trail and ripple beneath it, and little music
## notes circle it. Its core takes on the colour of whatever note is played
## nearby. It only comes out after dark (day_night.gd calls them up at dusk
## and lets them fade at dawn).
##
## Its patterns, in turn:
##   Lullaby   - it sways and sings a fan of five glowing notes that weave
##               toward you (a note of your own pops one).
##   Tendril rain - it glides over you and stabs its tendrils down as columns
##               of light, four in a row, each where you stand - keep moving.
##   Bloom pulse - up close, its core swells and the petals flare, then a
##               ring of light bursts out around it (get clear of the ring).
##   Blink     - after a couple of attacks it folds into sparkles and
##               reappears somewhere else around you.
## Play its five-note combo to calm it; calmed, it drifts after you, softly
## lighting your way until morning.

const FoeShot := preload("res://scripts/gameplay/foe_shot.gd")
const FoeBlast := preload("res://scripts/gameplay/foe_blast.gd")

enum S { DRIFT, HOVER, LULLABY, RAIN, PULSE, BLINK_OUT, BLINK_IN, FADE }

const GOLD := Color(1.0, 0.8, 0.35)

var _s := S.DRIFT
var _cd := 2.5
var _pattern := 0
var _attacks := 0
var _alt := 3.4
var _orbit_a := 0.0
var _rain_left := 0
var _rain_t := 0.0
var _shots_left := 0
var _shot_t := 0.0
var _core_col := GOLD
var _core_target := GOLD
var _core_t := 0.0
var _blink_to := Vector3.ZERO
var _fade := 0.0          # 0 visible .. 1 gone (emerging and fading at dawn)
var _leaving := false

var _core: MeshInstance3D
var _core_mat: StandardMaterial3D
var _heart_mat: StandardMaterial3D
var _petal_mat: StandardMaterial3D
var _frill_mat: StandardMaterial3D
var _tendril_mat: StandardMaterial3D
var _bell: Node3D
var _tendrils: Array = []      # Array of Array[Node3D] (joints, root first)
var _glyphs: Array[Node3D] = []
var _light: OmniLight3D
var _halo: MeshInstance3D
var _halo_mat: StandardMaterial3D


func _init() -> void:
	combo_notes = 5
	hp = 3
	dissonance = 3
	flying = true
	target_height = 0.0
	body_radius = 0.75
	aggro_range = 18.0
	aura_color = Color(0.95, 0.75, 0.35, 0.45)


func _build() -> void:
	add_to_group("luminara_wisp")
	# --- the core: a golden heart with a white-hot centre and a soft halo
	_core_mat = CK.glow(GOLD, 3.2)
	_core = ML.mesh_instance(ML.sphere(0.3, 20, 12), _core_mat, false)
	_core.position = Vector3(0, -0.08, 0)
	_visual.add_child(_core)
	_heart_mat = CK.glow(Color(1.0, 0.97, 0.85), 5.0)
	var heart := ML.mesh_instance(ML.sphere(0.14, 14, 8), _heart_mat, false)
	_visual.add_child(heart)
	_halo_mat = StandardMaterial3D.new()
	_halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_halo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_halo_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_halo_mat.albedo_color = Color(GOLD.r, GOLD.g, GOLD.b, 0.16)
	_halo = ML.mesh_instance(ML.sphere(0.46, 18, 10), _halo_mat, false)
	_visual.add_child(_halo)
	# --- the bell: a dome of translucent petals, like a flower turned down
	_petal_mat = StandardMaterial3D.new()
	_petal_mat.vertex_color_use_as_albedo = true
	_petal_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_petal_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_petal_mat.albedo_color = Color(1, 1, 1, 0.34)
	_petal_mat.emission_enabled = true
	_petal_mat.emission = Color(1.0, 0.7, 0.55)
	_petal_mat.emission_energy_multiplier = 0.22
	_petal_mat.roughness = 0.3
	_petal_mat.rim_enabled = true
	_petal_mat.rim = 0.8
	_flash_mats.append(_petal_mat)
	_bell = Node3D.new()
	_visual.add_child(_bell)
	var petals := FL.Buf.new()
	for k in 9:
		var a := float(k) / 9.0 * TAU
		var out := Vector3(cos(a), 0, sin(a))
		# the bell: petals spread from a crown above the core and curl down
		# over it, overlapping like the cap of a jellyfish
		CK.blade_into(petals, Vector3(0, 0.62, 0) + out * 0.04, (out * 0.85 + Vector3(0, -0.3, 0)).normalized(), (out * 0.4 + Vector3(0, 1, 0)).normalized(),
			0.78, 0.6, Color(1.0, 0.86, 0.6), Color(1.0, 0.6, 0.78), 0.3, 0.55, 0.85)
	var skirt := FL.Buf.new()
	for k in 9:
		# a sheer skirt of petals hanging from the bell's rim, like a flower turned down
		var b := float(k + 0.5) / 9.0 * TAU
		var o2 := Vector3(cos(b), 0, sin(b))
		CK.blade_into(skirt, Vector3(0, 0.22, 0) + o2 * 0.6, (o2 * 0.5 + Vector3(0, -1, 0)).normalized(), o2,
			0.5, 0.3, Color(1.0, 0.72, 0.82), Color(0.95, 0.55, 0.95), 0.35, -0.2, 0.9)
	var skirt_mat := _petal_mat.duplicate() as StandardMaterial3D
	skirt_mat.albedo_color = Color(1, 1, 1, 0.2)
	_bell.add_child(ML.mesh_instance(skirt.to_mesh(), skirt_mat, false))
	_bell.add_child(ML.mesh_instance(petals.to_mesh(), _petal_mat, false))
	# an inner frill of smaller petals cupping the core
	_frill_mat = _petal_mat.duplicate() as StandardMaterial3D
	_frill_mat.emission = Color(1.0, 0.88, 0.5)
	_frill_mat.emission_energy_multiplier = 1.1
	var frill := FL.Buf.new()
	for k in 10:
		var a := float(k) / 10.0 * TAU + 0.3
		var out := Vector3(cos(a), 0, sin(a))
		CK.blade_into(frill, Vector3(0, -0.12, 0), (out * 0.6 + Vector3(0, 0.8, 0)).normalized(), Vector3(-sin(a), 0, cos(a)).cross(out).normalized(),
			0.5, 0.28, Color(1.0, 0.95, 0.75), Color(1.0, 0.75, 0.5), 0.4, 0.2, 0.8)
	_bell.add_child(ML.mesh_instance(frill.to_mesh(), _frill_mat, false))
	# --- long translucent tendrils, each a chain of joints that ripples
	_tendril_mat = StandardMaterial3D.new()
	_tendril_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_tendril_mat.albedo_color = Color(1.0, 0.9, 0.7, 0.42)
	_tendril_mat.emission_enabled = true
	_tendril_mat.emission = Color(1.0, 0.75, 0.45)
	_tendril_mat.emission_energy_multiplier = 0.9
	_tendril_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var seg_mesh := ML.cylinder(0.022, 0.032, 0.26, 6)
	var bead_mat := CK.glow(Color(1.0, 0.9, 0.6), 3.0)
	for k in 9:
		var a := float(k) / 9.0 * TAU
		var r := 0.22 if k % 2 == 0 else 0.38
		var parent: Node3D = _visual
		var chain: Array[Node3D] = []
		var n := 9 if k % 2 == 0 else 12
		for j in n:
			var joint := Node3D.new()
			joint.position = Vector3(cos(a) * r, -0.15, sin(a) * r) if j == 0 else Vector3(0, -0.24, 0)
			parent.add_child(joint)
			var seg := ML.mesh_instance(seg_mesh, _tendril_mat, false)
			seg.position = Vector3(0, -0.12, 0)
			seg.scale = Vector3.ONE * lerpf(1.0, 0.45, float(j) / n)
			joint.add_child(seg)
			chain.append(joint)
			parent = joint
		var bead := ML.mesh_instance(ML.sphere(0.035, 8, 6), bead_mat, false)
		bead.position = Vector3(0, -0.25, 0)
		parent.add_child(bead)
		_tendrils.append(chain)
	# --- little music notes circling it
	var glyph := ML.note_glyph(0.3)
	for k in 4:
		var g := ML.mesh_instance(glyph, CK.glow(Color(1.0, 0.92, 0.7), 3.5), false)
		_visual.add_child(g)
		_glyphs.append(g)
	_light = OmniLight3D.new()
	_light.light_color = GOLD
	_light.light_energy = 1.6
	_light.omni_range = 7.0
	add_child(_light)
	var sp := FX.sparkles(Color(1.0, 0.88, 0.5), 1.2, 22)
	add_child(sp)
	GameState.note_played.connect(_on_any_note)
	# it rises out of the dark
	_fade = 1.0
	_orbit_a = randf() * TAU
	Audio.play_at("wisp_chime", global_position, -4.0, randf_range(0.9, 1.1))


## Whatever note sounds nearby, its core takes on that colour for a while.
func _on_any_note(i: int, pos: Vector3) -> void:
	if not is_inside_tree() or _defeated:
		return
	if pos.distance_to(global_position) < 30.0:
		_core_target = GameState.NOTE_COLORS[i]
		_core_t = 3.0


func get_target_point() -> Vector3:
	return global_position


## Dawn: it dims into sparkles and is gone.
func dissipate() -> void:
	if _leaving:
		return
	_leaving = true
	if combo != null and not _calm and not _defeated:
		combo.call("retire")
	remove_from_group("enemy")
	remove_from_group("note_target")
	collision_layer = 0
	_s = S.FADE
	set_state_time()


func _think(delta: float) -> void:
	_cd -= delta
	_orbit_a += delta * 0.35
	var want := home + Vector3(sin(_t * 0.25) * 5.0, _alt + sin(_t * 0.9) * 0.4, cos(_t * 0.2) * 5.0)
	var pp := _player.global_position if _player != null else home
	match _s:
		S.DRIFT:
			if player_active() and player_dist() < aggro_range:
				_go(S.HOVER)
				Audio.play_at("wisp_chime", global_position, -6.0, 0.8)
		S.HOVER:
			if not player_active() or player_dist() > aggro_range + 10.0 or global_position.distance_to(home) > 40.0:
				_go(S.DRIFT)
			else:
				want = pp + Vector3(cos(_orbit_a) * 7.0, _alt, sin(_orbit_a) * 7.0)
				if _cd <= 0.0:
					_next_attack()
		S.LULLABY:
			want = global_position
			_shot_t -= delta
			if _state_t > 0.8 and _shot_t <= 0.0 and _shots_left > 0:
				_shot_t = 0.12
				_shots_left -= 1
				_fire_note(4 - _shots_left)
			if _shots_left <= 0 and _state_t > 1.6:
				_after_attack(2.2)
		S.RAIN:
			# glide over the traveler, stabbing light down where they stand
			want = pp + Vector3(0, _alt + 1.2, 0)
			_rain_t -= delta
			if _rain_t <= 0.0 and _rain_left > 0:
				_rain_left -= 1
				_rain_t = 0.5
				FoeBlast.strike(get_parent(), _player.global_position if _player != null else global_position, 1.5, 0.8, _core_col.lerp(GOLD, 0.4), "light")
			if _rain_left <= 0 and _rain_t <= -0.6:
				_after_attack(2.6)
		S.PULSE:
			want = global_position
			if _state_t > 1.0 and _state_t - delta <= 1.0:
				_bloom_pulse()
			if _state_t > 1.6:
				_after_attack(2.4)
		S.BLINK_OUT:
			want = global_position
			_fade = clampf(_state_t / 0.35, 0.0, 1.0)
			if _state_t > 0.4:
				global_position = _blink_to
				FX.sparkle_burst(get_parent(), global_position, GOLD, 24, 2.5, 0.16)
				Audio.play_at("wisp_chime", global_position, -6.0, 1.3)
				_go(S.BLINK_IN)
		S.BLINK_IN:
			want = global_position
			_fade = 1.0 - clampf(_state_t / 0.4, 0.0, 1.0)
			if _state_t > 0.45:
				_go(S.HOVER)
		S.FADE:
			_fade_away(delta)
			return
	if _s != S.BLINK_OUT and _s != S.BLINK_IN:
		_fade = maxf(_fade - delta / 1.5, 0.0)
	global_position = global_position.lerp(want, clampf(delta * 1.4, 0.0, 1.0))
	if _player != null and _s != S.DRIFT:
		face(_player.global_position - global_position, delta * 3.0)


## The next move in its pattern: weave a lullaby, rain light, and when you
## crowd it, bloom.
func _next_attack() -> void:
	if player_dist() < 5.5:
		_go(S.PULSE)
		windup(1.0)
		Audio.play_at("wisp_pulse", global_position, -2.0, 0.8)
		var ground := Vector3(global_position.x, _player.global_position.y if _player != null else global_position.y - _alt, global_position.z)
		FoeBlast.strike(get_parent(), ground, 4.6, 1.0, GOLD, "light")
		return
	_pattern = (_pattern + 1) % 2
	if _pattern == 1:
		_go(S.LULLABY)
		windup(0.8)
		_shots_left = 5
		_shot_t = 0.0
		Audio.play_at("wisp_chime", global_position, -2.0, 1.0)
	else:
		_go(S.RAIN)
		windup(0.6)
		_rain_left = 4
		_rain_t = 0.6
		show_hint("The Luminara Wisp rains light where you stand - keep moving!", "hint_wisp_rain")


func _after_attack(cd: float) -> void:
	_attacks += 1
	_cd = cd + randf_range(0.0, 1.2)
	if _attacks % 2 == 0 and _player != null:
		# fold into sparkles and reappear elsewhere around the traveler
		var a := randf() * TAU
		_blink_to = _player.global_position + Vector3(cos(a) * 7.5, _alt, sin(a) * 7.5)
		_go(S.BLINK_OUT)
		FX.sparkle_burst(get_parent(), global_position, GOLD, 20, 2.0, 0.16)
	else:
		_go(S.HOVER)


## One of the lullaby's notes, weaving toward the traveler.
func _fire_note(k: int) -> void:
	if _player == null:
		return
	var to := (_player.global_position + Vector3(0, 1.0, 0) - global_position).normalized()
	var side := to.cross(Vector3.UP).normalized()
	var s = FoeShot.new()
	s.look = "note"
	s.color = _core_col.lerp(GOLD, 0.3)
	s.radius = 0.16
	s.speed = 5.0
	s.homing = 0.5
	s.life = 4.5
	s.wobble = 0.7
	s.wobble_rate = 3.0
	s.velocity = (to + side * (k - 2) * 0.28).normalized() * 5.0
	get_parent().add_child(s)
	s.global_position = global_position + side * (k - 2) * 0.4
	Audio.play_note(GameState.scale()[(k * 2) % 7], -14.0)


## The bloom: the petals fling open and a ring of light bursts out.
func _bloom_pulse() -> void:
	Audio.play_at("wisp_pulse", global_position, 2.0, 1.1)
	FX.flash(get_parent(), global_position, _core_col.lerp(GOLD, 0.5), 3.0, 0.4, 3.0)
	FX.shock_ring(get_parent(), global_position, GOLD, 4.6, 0.45, Vector3.UP, 3.0)
	FX.sparkle_burst(get_parent(), global_position, GOLD, 40, 5.0, 0.2)


func _go(s: S) -> void:
	_s = s
	set_state_time()


func _fade_away(delta: float) -> void:
	_fade = minf(_fade + delta / 2.0, 1.0)
	global_position += Vector3(0, delta * 0.8, 0)
	if _fade >= 1.0:
		FX.sparkle_burst(get_parent(), global_position, GOLD, 16, 1.5, 0.14)
		queue_free()


func _ally_move(delta: float) -> void:
	var tgt = _charm.get("ally_target")
	var centre: Vector3 = _player.global_position if _player != null else home
	if tgt != null and is_instance_valid(tgt):
		centre = (tgt as Node3D).global_position
	var want := centre + Vector3(cos(_t * 0.8) * 4.0, 3.0 + sin(_t * 1.5) * 0.4, sin(_t * 0.8) * 4.0)
	global_position = global_position.lerp(want, clampf(delta * 1.6, 0.0, 1.0))
	_fade = maxf(_fade - delta, 0.0)
	if _leaving:
		_fade_away(delta)


## Calmed, it drifts along with the traveler, lighting the way.
func _calm_move(delta: float) -> void:
	if _leaving:
		_fade_away(delta)
		return
	var centre := home
	if _player != null and player_dist() < 40.0:
		centre = _player.global_position
	var want := centre + Vector3(cos(_t * 0.5) * 3.0, 2.8 + sin(_t * 1.2) * 0.3, sin(_t * 0.5) * 3.0)
	global_position = global_position.lerp(want, clampf(delta * 1.0, 0.0, 1.0))
	_fade = maxf(_fade - delta, 0.0)


func _on_charmed() -> void:
	_core_target = Charm.COLOR
	_core_t = 999.0


func _on_calm() -> void:
	_core_target = Color(1.0, 0.95, 0.75)
	_core_t = 999.0
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_petal_mat, "emission", Color(0.85, 0.95, 1.0), 1.5)
	tw.tween_property(_tendril_mat, "emission", Color(0.8, 0.95, 1.0), 1.5)
	_flash_mats.clear()


func defeat() -> void:
	super.defeat()
	set_physics_process(true)


func _physics_process(delta: float) -> void:
	if _defeated:
		# a defeated wisp keeps drifting up and fades away
		_t += delta
		_fade_away(delta)
		_animate(delta)
		return
	super._physics_process(delta)


func _animate(delta: float) -> void:
	# the core breathes and takes on the colour of the notes it hears
	_core_t -= delta
	if _core_t <= 0.0:
		_core_target = GOLD
	_core_col = _core_col.lerp(_core_target, clampf(delta * 3.0, 0.0, 1.0))
	var swell := 1.0
	if _s == S.PULSE and not _calm:
		swell = 1.0 + 0.6 * smoothstep(0.0, 1.0, _state_t)
	var breath := 1.0 + sin(_t * 2.4) * 0.08
	_core.scale = Vector3.ONE * breath * swell
	_core_mat.albedo_color = _core_col
	_core_mat.emission = _core_col
	_core_mat.emission_energy_multiplier = 3.0 + sin(_t * 3.1) * 0.6 + (swell - 1.0) * 6.0
	_halo_mat.albedo_color = Color(_core_col.r, _core_col.g, _core_col.b, 0.09 * (1.0 - _fade))
	_halo.scale = Vector3.ONE * (1.0 + sin(_t * 1.7) * 0.12) * swell
	_light.light_color = _core_col
	_light.light_energy = (1.6 + (swell - 1.0) * 3.0) * (1.0 - _fade)
	# the bell pulses like a swimming jellyfish; it flings open for a bloom
	var pump := sin(_t * 2.2)
	var open := 0.0
	if _s == S.PULSE and not _calm:
		open = smoothstep(0.6, 1.0, _state_t) * 0.5
	_bell.scale = Vector3(1.0 + pump * 0.08 + open, 1.0 - pump * 0.06 - open * 0.3, 1.0 + pump * 0.08 + open)
	_bell.rotation.y += delta * 0.4
	# tendrils ripple, a wave running down each one; they reach down in the rain
	var reach := 1.0
	if _s == S.RAIN and not _calm:
		reach = 1.6
	for k in _tendrils.size():
		var chain: Array = _tendrils[k]
		var ph := float(k) * 0.9
		for j in chain.size():
			var joint: Node3D = chain[j]
			var u := float(j) / chain.size()
			joint.rotation.x = sin(_t * 2.1 - j * 0.55 + ph) * (0.1 + u * 0.18)
			joint.rotation.z = cos(_t * 1.7 - j * 0.5 + ph * 1.3) * (0.08 + u * 0.15)
			if j > 0:
				joint.position.y = lerpf(joint.position.y, -0.24 * reach, clampf(delta * 3.0, 0.0, 1.0))
	# the little notes circle on a tilted ring
	for k in _glyphs.size():
		var a := _t * 0.9 + k * TAU / _glyphs.size()
		var g := _glyphs[k]
		g.position = Vector3(cos(a) * 1.05, 0.25 + sin(a * 2.0 + k) * 0.25, sin(a) * 1.05)
		g.rotation.y = -a
	# emerging, blinking and fading: shrink to a spark
	var vis := 1.0 - _fade
	_visual.scale = Vector3.ONE * maxf(vis, 0.01)
	_visual.position.y = sin(_t * 1.3) * 0.12
