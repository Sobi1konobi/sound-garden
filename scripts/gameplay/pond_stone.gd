extends AnimatableBody3D
## A mossy stepping stone in the pond. Two kinds:
##   "sink"  sits still until you stand on it, then (after a moment's
##           shudder) sinks under the water; it rises again once you're off.
##   "bob"   rises and falls with the water on a slow cycle, dipping fully
##           under at the bottom of it - time your jump.
##   "drift" slides back and forth across the water between two points.
##   "song"  rests sunk under the water, marked by a glowing ring; play C at
##           it and it rises for a few seconds, then sinks again.
## Stones are puzzle ground: the wind doesn't gather on them and you are
## never rescued back onto one.

const ML := preload("res://scripts/world/mesh_lib.gd")
const FX := preload("res://scripts/gameplay/fx.gd")

var kind := "sink"
var radius := 1.15
## Height of the stone's top when it is up (world y).
var top_y := 0.8
## "bob": how far it rises/falls around top_y, the cycle length and phase.
var amplitude := 1.2
var period := 4.6
var phase := 0.0
## "sink": seconds of shudder before it goes, sinking speed, how deep it goes.
var grace := 0.45
var sink_speed := 0.9
var sink_depth := 1.9
## "drift": the offset it slides out to and back (world units); uses `period`.
var drift := Vector3(4.0, 0, 0)
## "song": the note that raises it, how long it stays up, how far it hears.
var song_note := 0
var song_time := 6.0
var song_range := 18.0
const SONG_DEPTH := 2.4

var _song_up := 0.0          # seconds left standing up
var _song_label: Label3D
var _song_ring: MeshInstance3D
var _song_ring_mat: StandardMaterial3D
var _hint_cd := 0.0
var _song_area: Area3D

var _t := 0.0
var _rest := Vector3.ZERO
var _offset := 0.0      # current height below/above top_y
var _shudder := 0.0
var _stood := 0.0
var _off_t := 0.0
var _player: Node3D
var _vis: Node3D
var _splash_cd := 0.0
var _was_under := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	add_to_group("puzzle_ground")
	sync_to_physics = true
	collision_layer = 1
	collision_mask = 0
	var h := maxf(3.2, top_y + 4.0)
	# the stone hangs down from its top, so it reads as a pillar in the water
	_vis = Node3D.new()
	add_child(_vis)
	var mat := ML.rock_mat(0.7, Color(0.45, 0.47, 0.43))
	var rock := ML.mesh_instance(ML.trunk(h, radius * 1.08, radius * 0.92, Vector2.ZERO, int(top_y * 97.0 + radius * 31.0 + phase * 13.0) % 977, 12, 6), mat)
	rock.position = Vector3(0, -h, 0)
	_vis.add_child(rock)
	var cap := ML.mesh_instance(ML.cylinder(radius * 0.95, radius * 1.0, 0.24, 16), ML.std(Color(0.3, 0.48, 0.2), 0.95))
	cap.position = Vector3(0, -0.1, 0)
	_vis.add_child(cap)
	if kind == "drift":
		# a drifting stone wears a collar of pale foam at the waterline
		var foam := ML.mesh_instance(ML.torus(radius + 0.1, radius + 0.35), ML.std(Color(0.85, 0.95, 0.95), 0.6), false)
		foam.position = Vector3(0, -top_y + 0.02, 0)
		foam.scale = Vector3(1, 0.06, 1)
		_vis.add_child(foam)
	elif kind == "song":
		_build_song_marker()
	if kind == "bob":
		# lily pads ringing a bobbing stone, so the two kinds read apart
		var pad_mat := ML.std(Color(0.28, 0.5, 0.22), 0.7)
		for k in 3:
			var a := float(k) / 3.0 * TAU + phase
			var pad := ML.mesh_instance(ML.cylinder(0.34, 0.34, 0.03, 10), pad_mat)
			pad.position = Vector3(cos(a) * (radius + 0.2), -0.05, sin(a) * (radius + 0.2))
			_vis.add_child(pad)
	else:
		# a crack across the top of a sinking stone
		var crack := ML.mesh_instance(ML.box(Vector3(radius * 1.5, 0.03, 0.06)), ML.std(Color(0.12, 0.12, 0.1), 0.9))
		crack.position = Vector3(0, 0.03, 0)
		crack.rotation.y = phase + 0.6
		_vis.add_child(crack)
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = radius
	cyl.height = h
	cs.shape = cyl
	cs.position = Vector3(0, -h * 0.5 + 0.02, 0)
	add_child(cs)
	_rest = Vector3(position.x, top_y, position.z)
	if kind == "song":
		_offset = -SONG_DEPTH
		add_to_group("note_target")
	position = _rest + Vector3(0, _offset, 0)


## The glowing ring on the water above a sunken song stone, with its note.
func _build_song_marker() -> void:
	var col: Color = GameState.NOTE_COLORS[song_note]
	_song_ring_mat = StandardMaterial3D.new()
	_song_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_song_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_song_ring_mat.albedo_color = Color(col.r, col.g, col.b, 0.8)
	_song_ring_mat.emission_enabled = true
	_song_ring_mat.emission = col
	_song_ring_mat.emission_energy_multiplier = 2.0
	_song_ring = MeshInstance3D.new()
	_song_ring.mesh = ML.torus(radius + 0.15, radius + 0.32)
	_song_ring.material_override = _song_ring_mat
	_song_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_song_ring.scale = Vector3(1, 0.05, 1)
	_song_ring.position = Vector3(position.x, 0.04, position.z)
	get_parent().add_child.call_deferred(_song_ring)
	_song_label = Label3D.new()
	_song_label.text = GameState.NOTE_NAMES[song_note]
	_song_label.font_size = 64
	_song_label.pixel_size = 0.008
	_song_label.modulate = col
	_song_label.outline_size = 10
	_song_label.outline_modulate = Color(0.05, 0.08, 0.1, 0.8)
	_song_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_song_label.position = Vector3(position.x, 0.9, position.z)
	get_parent().add_child.call_deferred(_song_label)
	# a target the flute's notes can strike even while the stone is sunk
	var area := Area3D.new()
	area.collision_layer = 8
	area.collision_mask = 0
	area.monitoring = false
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = radius + 0.7
	cs.shape = sh
	area.add_child(cs)
	add_child(area)
	_song_area = area


func on_note_hit(n: int, _pos: Vector3) -> void:
	if kind != "song":
		return
	var pl := get_tree().get_first_node_in_group("player") as Node3D
	if pl != null:
		var off := pl.global_position - _rest
		if Vector2(off.x, off.z).length() > song_range:
			_hint("The ring ripples faintly. Play the note from closer.")
			return
	if n != song_note:
		_hint("The sunken stone answers only to %s." % GameState.NOTE_NAMES[song_note])
		Audio.play_at("echo_fail", _rest, -8.0, 1.3)
		return
	if _song_up <= 0.0:
		Audio.play_at("bloom", _rest, -4.0, 0.8)
		FX.burst(get_parent(), Vector3(_rest.x, 0.3, _rest.z), GameState.NOTE_COLORS[song_note], 22, 3.0, 0.22)
	_song_up = song_time


## Where the flute's aim settles: the glowing ring on the water.
func get_target_point() -> Vector3:
	return Vector3(_rest.x, 0.6, _rest.z)


func _hint(text: String) -> void:
	if _hint_cd <= 0.0:
		_hint_cd = 3.0
		GameState.show_message(text, 2.5)


func _player_on() -> bool:
	if _player == null:
		_player = get_tree().get_first_node_in_group("player") as Node3D
	if _player == null:
		return false
	var d := _player.global_position - global_position
	return Vector2(d.x, d.z).length() < radius + 0.15 and d.y > -0.25 and d.y < 0.6


func _physics_process(delta: float) -> void:
	_t += delta
	_splash_cd = maxf(_splash_cd - delta, 0.0)
	var on := _player_on()
	_hint_cd = maxf(_hint_cd - delta, 0.0)
	var slide := Vector3.ZERO
	if kind == "bob":
		_offset = sin(_t * TAU / period + phase) * amplitude
	elif kind == "drift":
		# out to the far end and back, lingering a breath at each end
		var u := 0.5 - 0.5 * cos(_t * TAU / period + phase)
		slide = drift * smoothstep(0.06, 0.94, u)
	elif kind == "song":
		if _song_up > 0.0:
			_song_up -= delta
			_offset = move_toward(_offset, 0.0, 4.0 * delta)
			if _song_up < 1.2:
				_shudder = 1.0
		else:
			_offset = move_toward(_offset, -SONG_DEPTH, 1.6 * delta)
		if _song_ring_mat != null:
			var lit := clampf(_song_up, 0.0, 1.0)
			var pulse := 0.55 + 0.45 * sin(_t * 3.0)
			_song_ring_mat.emission_energy_multiplier = lerpf(1.2 + pulse * 1.6, 3.5, lit)
			_song_label.visible = _offset < -0.6
	else:
		if on:
			_stood += delta
			_off_t = 0.0
		else:
			_off_t += delta
			if _off_t > 0.35:
				_stood = 0.0
		if _stood > grace:
			_offset = maxf(_offset - sink_speed * delta, -sink_depth)
		elif _stood > 0.0:
			_shudder = 1.0
			_offset = move_toward(_offset, 0.0, sink_speed * delta)
		elif _off_t > 2.2:
			_offset = move_toward(_offset, 0.0, sink_speed * 0.7 * delta)
		if _stood > 0.0 and _stood - delta <= 0.0:
			Audio.play_at("thud", global_position, -10.0, 0.6)
	_shudder = maxf(_shudder - delta * 3.0, 0.0)
	var jiggle := Vector3.ZERO
	if _shudder > 0.0 or (kind == "sink" and _stood > grace and _offset > -sink_depth):
		jiggle = Vector3(sin(_t * 47.0), 0, cos(_t * 53.0)) * 0.035
	position = _rest + slide + Vector3(0, _offset, 0)
	_vis.position = jiggle
	if _song_area != null:
		# the target stays at the water's surface over the ring, wherever the stone is
		_song_area.position = Vector3(0, maxf(0.8 - position.y, 0.3), 0)
	# a splash whenever its top goes under or comes back up
	var under := position.y < 0.05
	if under != _was_under and _splash_cd <= 0.0:
		_splash_cd = 0.6
		FX.burst(get_parent(), Vector3(position.x, 0.1, position.z), Color(0.75, 0.9, 0.95), 14, 2.4, 0.18)
		Audio.play_at("puff", Vector3(position.x, 0.1, position.z), -10.0, 1.3)
	_was_under = under
