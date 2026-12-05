extends Node3D
## The Sky Lyre on the Crown, the highest island. Its seven strings are the
## notes of G major; three were torn away and scattered across the Highlands.
## Restrung and freed of dissonance, playing G A B C D E F# here restores
## the Floating Highlands.

signal scale_completed

const ML := preload("res://scripts/world/mesh_lib.gd")
const FX := preload("res://scripts/gameplay/fx.gd")
const SP := preload("res://scripts/gameplay/highlands/sky_props.gd")

const RANGE := 16.0
const MISSING := [1, 3, 5]   # the A, C and E strings were lost

var restrung := false
var armed := false

var _strings: Array[MeshInstance3D] = []
var _string_mats: Array[StandardMaterial3D] = []
var _lights: Array[OmniLight3D] = []
var _progress := 0
var _done := false
var _hint_cd := 0.0
var _rune_mat: ShaderMaterial
var _t := 0.0
var _lyre_node: Node3D
var _labels: Array[Label3D] = []
# the portal the Lyre becomes once its scale is played
var portal_open := false
var _portal: Node3D
var _portal_mat: ShaderMaterial
var _portal_motes: GPUParticles3D
var _portal_light: OmniLight3D
var _entered := false
const PORTAL_C := Vector3(0, 6.25, 0.15)   # in the lyre's own space


func _ready() -> void:
	add_to_group("interactable")
	var marble := SP.marble()
	var gold := SP.gold()
	# the dais
	var d1 := ML.mesh_instance(ML.cylinder(7.5, 8.0, 0.6, 48), marble)
	d1.position = Vector3(0, 0.3, 0)
	add_child(d1)
	var d2 := ML.mesh_instance(ML.cylinder(5.6, 6.0, 0.4, 48), marble)
	d2.position = Vector3(0, 0.8, 0)
	add_child(d2)
	_rune_mat = ML.shader_mat("res://shaders/rune.gdshader", {"color": Color(0.5, 1.0, 0.88), "energy": 0.25})
	var rune := ML.mesh_instance(ML.disc(5.3, 56), _rune_mat, false)
	rune.position = Vector3(0, 1.02, 0)
	add_child(rune)
	var body := StaticBody3D.new()
	for spec in [[8.0, 0.6, 0.3], [6.0, 0.4, 0.8]]:
		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = spec[0]
		cyl.height = spec[1]
		cs.shape = cyl
		cs.position = Vector3(0, spec[2], 0)
		body.add_child(cs)
	add_child(body)

	# the lyre: a soundbox, two curving horns and a yoke, standing at the back
	var lyre := Node3D.new()
	lyre.position = Vector3(0, 1.0, -3.0)
	add_child(lyre)
	_lyre_node = lyre
	var box := ML.mesh_instance(ML.box(Vector3(6.4, 1.6, 1.4)), SP.marble_carved(Color(0.5, 1.0, 0.88), 0.4))
	box.position = Vector3(0, 0.8, 0)
	lyre.add_child(box)
	var lb := StaticBody3D.new()
	var lcs := CollisionShape3D.new()
	var lbs := BoxShape3D.new()
	lbs.size = Vector3(6.6, 1.6, 1.6)
	lcs.shape = lbs
	lcs.position = Vector3(0, 0.8, 0)
	lb.add_child(lcs)
	lyre.add_child(lb)
	for side: float in [-1.0, 1.0]:
		var pts: Array[Vector3] = []
		for k in 13:
			var t := float(k) / 12.0
			var x: float = side * (3.0 + sin(t * PI) * 1.8 - t * 0.5)
			pts.append(Vector3(x, 1.4 + t * 10.5, sin(t * PI) * -0.6))
		lyre.add_child(ML.mesh_instance(SP.polyline_tube(pts, 0.38, 10), marble))
		var tip := ML.mesh_instance(ML.sphere(0.55, 16, 10), gold)
		tip.position = pts[pts.size() - 1] + Vector3(side * 0.2, 0.4, 0)
		lyre.add_child(tip)
		var hb := StaticBody3D.new()
		var hcs := CollisionShape3D.new()
		var hbs := BoxShape3D.new()
		hbs.size = Vector3(1.2, 10.5, 1.2)
		hcs.shape = hbs
		hcs.position = Vector3(side * 4.3, 6.6, -0.3)
		hb.add_child(hcs)
		lyre.add_child(hb)
	var yoke := ML.mesh_instance(ML.cylinder(0.3, 0.3, 6.6, 12), gold)
	yoke.rotation.z = PI * 0.5
	yoke.position = Vector3(0, 11.0, 0)
	lyre.add_child(yoke)
	var bridge := ML.mesh_instance(ML.box(Vector3(5.6, 0.2, 0.3)), gold)
	bridge.position = Vector3(0, 1.7, 0.2)
	lyre.add_child(bridge)
	# seven strings
	var sc: Array = GameState.REGION_SCALES[1]
	for k in 7:
		var x := lerpf(-2.4, 2.4, float(k) / 6.0)
		var a := Vector3(x, 1.75, 0.2)
		var b := Vector3(x, 10.75, 0.05)
		var col: Color = GameState.NOTE_COLORS[sc[k]]
		var m := SP.string_mat(col, 0.6)
		var s := ML.segment(a, b, 0.05, m, 6)
		lyre.add_child(s)
		_strings.append(s)
		_string_mats.append(m)
		var l := OmniLight3D.new()
		l.light_color = col
		l.light_energy = 0.0
		l.omni_range = 5.0
		l.position = (a + b) * 0.5 + Vector3(0, 0, 0.8)
		lyre.add_child(l)
		_lights.append(l)
		var lbl := FX.label(GameState.NOTE_NAMES[sc[k]], col.lightened(0.4), 90, 0.007)
		lbl.position = Vector3(x, 0.6, 1.1)
		lyre.add_child(lbl)
		_labels.append(lbl)
		if MISSING.has(k):
			s.visible = false
	GameState.note_played.connect(_on_note_played)


func _process(delta: float) -> void:
	_t += delta
	_hint_cd = maxf(_hint_cd - delta, 0.0)
	if armed and not _done:
		_rune_mat.set_shader_parameter("energy", 0.35 + sin(_t * 2.0) * 0.1 + _progress * 0.12)
	if _portal != null:
		# the portal's light cycles through the seven notes
		if _portal_light != null:
			var sc: Array = GameState.REGION_SCALES[1]
			var f := fmod(_t * 0.6, 7.0)
			var i := int(f)
			var c: Color = GameState.NOTE_COLORS[sc[i]]
			var c2: Color = GameState.NOTE_COLORS[sc[(i + 1) % 7]]
			_portal_light.light_color = c.lerp(c2, f - float(i))


## Puts the three Lost Strings back, flying in from `from`.
func restring(from: Vector3) -> void:
	if restrung:
		return
	restrung = true
	for idx in MISSING.size():
		var k: int = MISSING[idx]
		var s := _strings[k]
		var spark := ML.mesh_instance(ML.sphere(0.25, 10, 8), ML.emissive(Color(1.0, 0.85, 0.5), 5.0, true), false)
		get_parent().add_child(spark)
		spark.global_position = from + Vector3(0, 1.5, 0)
		var dest := s.global_position
		var tw := spark.create_tween()
		tw.tween_interval(0.4 * idx)
		tw.tween_property(spark, "global_position", dest, 1.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tw.tween_callback(func() -> void:
			s.visible = true
			s.scale = Vector3(1, 0.01, 1)
			var t2 := s.create_tween()
			t2.tween_property(s, "scale", Vector3.ONE, 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			Audio.play_harp_at(GameState.REGION_SCALES[1][k], dest, 2.0)
			FX.burst(get_parent(), dest, Color(1.0, 0.85, 0.5), 30, 4.0)
			spark.queue_free()
		)


## The guardians are calmed: the Lyre listens now.
func arm() -> void:
	armed = true
	for m in _string_mats:
		m.emission_energy_multiplier = 1.4


func get_prompt() -> String:
	if portal_open:
		return "Step into the portal to the Forgotten Swamp"
	return "Read the Lyre's inscription"


func get_interact_point() -> Vector3:
	return global_position + Vector3(0, 1.2, 2.0)


func interact() -> void:
	if portal_open:
		_enter_portal()
		return
	if _done:
		GameState.show_message("The Sky Lyre sings, and the wind carries it everywhere.", 3.0)
	elif not restrung:
		GameState.show_message("\"Seven strings hold up the sky.\" Three hang empty.", 4.0)
	elif not armed:
		GameState.show_message("Dissonance still clings to the Crown. Break it first.", 3.5)
	else:
		GameState.show_message("\"Seven strings hold up the sky.\"\nPlay G, A, B, C, D, E, F♯ in order - on either instrument.", 5.0)


func _on_note_played(n: int, pos: Vector3) -> void:
	if _done or pos.distance_to(global_position) > RANGE:
		return
	if not armed or not restrung:
		if _hint_cd <= 0.0:
			_hint_cd = 5.0
			if not restrung:
				GameState.show_message("The Lyre has only four strings. It cannot answer yet.", 3.0)
			else:
				GameState.show_message("The Lyre trembles, drowned out by the dissonance around it.", 3.0)
		return
	var sc: Array = GameState.scale()
	if n == sc[_progress]:
		_light(_progress)
		_progress += 1
		if _progress >= 7:
			_complete()
	else:
		_reset()
		if n == sc[0]:
			_light(0)
			_progress = 1


func _light(k: int) -> void:
	_string_mats[k].emission_energy_multiplier = 6.0
	_lights[k].light_energy = 3.0
	FX.burst(get_parent(), _strings[k].global_position, GameState.NOTE_COLORS[GameState.scale()[k]], 18, 3.5)
	var s := _strings[k]
	var tw := s.create_tween()
	tw.tween_property(s, "scale", Vector3(2.2, 1, 2.2), 0.08)
	tw.tween_property(s, "scale", Vector3.ONE, 0.4)


func _reset() -> void:
	if _progress > 0:
		Audio.play_at("echo_fail", global_position, -2.0)
	_progress = 0
	for k in 7:
		_string_mats[k].emission_energy_multiplier = 1.4
		_lights[k].light_energy = 0.0


func debug_complete() -> void:
	if not _done:
		_complete()


func _complete() -> void:
	_done = true
	_rune_mat.set_shader_parameter("energy", 1.8)
	GameState.show_message("The Sky Lyre rings out across the clouds...", 5.0)
	await get_tree().create_timer(1.0).timeout
	for k in 7:
		_string_mats[k].emission_energy_multiplier = 8.0
		_lights[k].light_energy = 3.5
	var pillar := ML.mesh_instance(ML.cylinder(3.0, 4.5, 140.0, 24), SP.glow_mat(Color(0.7, 1.0, 0.9), 0.5), false)
	pillar.position = Vector3(0, 70, 0)
	pillar.scale = Vector3(0.01, 1, 0.01)
	add_child(pillar)
	var tw := create_tween()
	tw.tween_property(pillar, "scale", Vector3.ONE, 0.8).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.tween_interval(2.0)
	tw.tween_property(pillar, "transparency", 1.0, 3.0)
	tw.tween_callback(pillar.queue_free)
	scale_completed.emit()
	await get_tree().create_timer(3.2).timeout
	open_portal()


# ================================================================ the portal

## The Lyre turns itself into a portal down to the Forgotten Swamp: its
## seven strings come loose into motes of their own colours, and a spiral
## of all seven notes opens between the horns and turns in toward its heart.
func open_portal() -> void:
	if _portal != null:
		return
	var sc: Array = GameState.REGION_SCALES[1]
	var cols: Array[Color] = []
	for k in 7:
		cols.append(GameState.NOTE_COLORS[sc[k]])
	Audio.play_at("shimmer", global_position + Vector3(0, 6, -3), 2.0)
	Audio.play_at("gust", global_position + Vector3(0, 6, -3), -2.0, 0.7)
	# the strings let go one by one, each in a puff of its own colour
	for k in 7:
		var s := _strings[k]
		var lbl := _labels[k]
		var tw := s.create_tween()
		tw.tween_interval(0.12 * k)
		tw.tween_callback(func() -> void:
			FX.burst(get_parent(), s.global_position, cols[k], 26, 3.0, 0.24)
			Audio.play_harp_at(sc[k], s.global_position, -4.0, 1)
		)
		tw.tween_property(s, "scale", Vector3(0.01, 1.0, 0.01), 0.5).set_trans(Tween.TRANS_SINE)
		tw.tween_callback(s.hide)
		var lt := lbl.create_tween()
		lt.tween_interval(0.12 * k)
		lt.tween_property(lbl, "modulate:a", 0.0, 0.6)
		lt.tween_callback(lbl.hide)
		_lights[k].light_energy = 0.0
	# the spiral itself
	_portal = Node3D.new()
	_portal.position = PORTAL_C
	_lyre_node.add_child(_portal)
	_portal_mat = ShaderMaterial.new()
	_portal_mat.shader = load("res://shaders/portal_vortex.gdshader")
	for k in 7:
		_portal_mat.set_shader_parameter("c%d" % k, cols[k])
	_portal_mat.set_shader_parameter("open_amount", 0.0)
	var quad := QuadMesh.new()
	quad.size = Vector2(5.8, 9.2)
	var disc := MeshInstance3D.new()
	disc.mesh = quad
	disc.material_override = _portal_mat
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_portal.add_child(disc)
	# motes of all seven colours spiralling in to the centre
	_portal_motes = GPUParticles3D.new()
	_portal_motes.amount = 280
	_portal_motes.lifetime = 2.8
	_portal_motes.local_coords = true
	_portal_motes.preprocess = 0.0
	_portal_motes.visibility_aabb = AABB(Vector3(-5, -6, -2), Vector3(10, 12, 4))
	var pm := ShaderMaterial.new()
	pm.shader = load("res://shaders/portal_particles.gdshader")
	for k in 7:
		pm.set_shader_parameter("c%d" % k, cols[k])
	pm.set_shader_parameter("radius", Vector2(2.9, 4.6))
	pm.set_shader_parameter("strength", 0.0)
	_portal_motes.process_material = pm
	var mq := QuadMesh.new()
	mq.size = Vector2(0.32, 0.32)
	var mm := StandardMaterial3D.new()
	mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mm.vertex_color_use_as_albedo = true
	mm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mm.albedo_texture = FX.soft_dot()
	mm.albedo_color = Color(1.25, 1.25, 1.25, 1.0)
	mq.material = mm
	_portal_motes.draw_pass_1 = mq
	_lyre_node.add_child(_portal_motes)
	_portal_motes.position = PORTAL_C
	# a second, wider ring of motes drawn in from beyond the horns
	var outer := _portal_motes.duplicate() as GPUParticles3D
	var pm2 := pm.duplicate() as ShaderMaterial
	pm2.set_shader_parameter("radius", Vector2(5.2, 6.4))
	pm2.set_shader_parameter("turns", 1.1)
	pm2.set_shader_parameter("size", 1.3)
	outer.process_material = pm2
	outer.amount = 140
	outer.lifetime = 3.6
	_lyre_node.add_child(outer)
	outer.position = PORTAL_C
	_portal_light = OmniLight3D.new()
	_portal_light.light_energy = 0.0
	_portal_light.omni_range = 14.0
	_portal_light.position = PORTAL_C + Vector3(0, 0, 1.5)
	_lyre_node.add_child(_portal_light)
	# open from the centre outward, the motes swelling in with it
	var ot := create_tween().set_parallel(true)
	ot.tween_interval(0.6)
	ot.tween_method(func(v: float) -> void: _portal_mat.set_shader_parameter("open_amount", v), 0.0, 1.0, 2.6).set_delay(0.6).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	ot.tween_method(func(v: float) -> void:
		pm.set_shader_parameter("strength", v)
		pm2.set_shader_parameter("strength", v)
	, 0.0, 1.0, 2.0).set_delay(0.3)
	ot.tween_property(_portal_light, "light_energy", 3.0, 2.5).set_delay(0.6)
	FX.flash(get_parent(), _lyre_node.to_global(PORTAL_C), Color(1.0, 0.95, 0.85), 4.0, 0.6, 4.0)
	# step into it to fall through to the swamp
	var area := Area3D.new()
	area.collision_layer = 0
	area.collision_mask = 2
	area.monitorable = false
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(5.6, 10.0, 5.0)
	cs.shape = bs
	area.add_child(cs)
	area.position = Vector3(0, 5.0, 2.3)
	_lyre_node.add_child(area)
	area.body_entered.connect(func(b: Node3D) -> void:
		if b.is_in_group("player") and portal_open:
			_enter_portal())
	await ot.finished
	portal_open = true
	GameState.unlock("swamp_unlocked")
	GameState.objectives_changed.emit()


func _enter_portal() -> void:
	if _entered:
		return
	_entered = true
	Audio.play_at("shimmer", global_position + Vector3(0, 6, -3), 3.0, 0.8)
	FX.flash(get_parent(), _lyre_node.to_global(PORTAL_C), Color(1.0, 0.95, 0.85), 6.0, 0.8, 5.0)
	get_tree().call_group("main", "travel_to_swamp")
