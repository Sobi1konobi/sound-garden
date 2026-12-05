extends Node3D
## A phrase of notes that opens something: a bridge tablet, a current chime,
## a ship's bell, the cavern's echo door, the Tide Organ. The phrase floats
## over it as glowing note letters; play them in order nearby (any
## instrument) and each one lights up. A wrong note dims them again (unless
## it is the first note, which starts the phrase afresh).

signal solved
signal stepped(step: int)

const ML := preload("res://scripts/world/mesh_lib.gd")
const FX := preload("res://scripts/gameplay/fx.gd")
const PitchMark := preload("res://scripts/gameplay/pitch_mark.gd")

## The notes to play, in order (note indices).
var phrase: Array = []
## How close (metres) the traveler must be for it to hear them.
var radius := 10.0
## Height of the floating letters.
var show_height := 3.0
## Letter size.
var letter_size := 90
## If set, letters show "?" until reveal_letters() is called.
var hidden := false
## Every note of the region must be found first (the Tide Organ).
var needs_all_notes := false
var needs_text := ""
## Optional, one per note of the phrase: 0 (any voice), or -1 / 1 for a note
## that must be played LOW / HIGH on the Tide Trumpet.
var pitches: Array = []
var _pitch_hint_cd := 0.0

var _step := 0
var _done := false
var _letters: Array[Label3D] = []
var _glows: Array[MeshInstance3D] = []
var _t := 0.0
var _hint_cd := 0.0
var _lit_t: Array[float] = []


func _ready() -> void:
	add_to_group("song_lock")
	var n := phrase.size()
	for k in n:
		var col: Color = GameState.NOTE_COLORS[int(phrase[k])]
		var x := (float(k) - float(n - 1) * 0.5) * 0.95
		var g := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(1.3, 1.3)
		var gm := FX.glow_quad_material(col, 0.9)
		gm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		gm.vertex_color_use_as_albedo = false
		q.material = gm
		g.mesh = q
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g.position = Vector3(x, show_height, 0)
		add_child(g)
		_glows.append(g)
		var l := FX.label("?" if hidden else GameState.NOTE_NAMES[int(phrase[k])], Color(0.9, 0.95, 1.0) if hidden else col.lightened(0.2), letter_size, 0.006)
		l.position = Vector3(x, show_height, 0.02)
		l.outline_size = 14
		l.outline_modulate = Color(0.02, 0.05, 0.1, 0.85)
		add_child(l)
		_letters.append(l)
		var pk := int(pitches[k]) if k < pitches.size() else 0
		if pk != 0:
			var pm: Node3D = PitchMark.make(pk, 0.55)
			pm.position = Vector3(x, show_height + (0.9 if pk > 0 else -0.95), 0)
			add_child(pm)
		_lit_t.append(-1.0)
	_refresh()
	GameState.note_played.connect(_on_note)


func is_solved() -> bool:
	return _done


func reveal_letters() -> void:
	hidden = false
	for k in _letters.size():
		_letters[k].text = GameState.NOTE_NAMES[int(phrase[k])]
	_refresh()


func solve_now() -> void:
	if _done:
		return
	_step = phrase.size()
	_finish(false)


func _on_note(n: int, pos: Vector3) -> void:
	if _done or not is_inside_tree():
		return
	if pos.distance_to(global_position) > radius:
		return
	if needs_all_notes and GameState.found_count() < 7:
		if _hint_cd <= 0.0:
			_hint_cd = 4.0
			GameState.show_message(needs_text if needs_text != "" else "It stays silent: not every note of the scale is yours yet.", 3.5)
		return
	var need := int(pitches[_step]) if _step < pitches.size() else 0
	if n == int(phrase[_step]) and need != 0 and not GameState.heard_pitch(need):
		# the right note in the wrong voice
		if _hint_cd <= 0.0:
			_hint_cd = 4.0
			GameState.show_message("Right note, wrong pitch: this %s must ring %s on the Tide Trumpet." % [GameState.NOTE_NAMES[n], GameState.PITCH_NAMES[need]], 3.5)
		n = -1
	if n == int(phrase[_step]):
		_lit_t[_step] = 0.0
		_step += 1
		stepped.emit(_step)
		FX.sparkle_burst(get_parent(), _glows[_step - 1].global_position, GameState.NOTE_COLORS[n], 10, 1.6, 0.12)
		if _step >= phrase.size():
			_finish(true)
	else:
		if _step > 0:
			Audio.play_at("echo_fail", global_position, -8.0, 1.1)
			for g in _glows:
				FX.burst(get_parent(), g.global_position, Color(1.0, 0.3, 0.25), 4, 1.2, 0.1)
		_step = 1 if n == int(phrase[0]) else 0
		for k in _lit_t.size():
			_lit_t[k] = 0.0 if k < _step else -1.0
		if _step == 1:
			stepped.emit(1)
	_refresh()


func _finish(fanfare: bool) -> void:
	_done = true
	_refresh()
	if fanfare:
		Audio.play_at("chord_ok", global_position, 0.0, 1.122)
		Audio.play_at("shimmer", global_position, -4.0)
		FX.sparkle_burst(get_parent(), global_position + Vector3(0, show_height, 0), Color(1.0, 0.93, 0.75), 36, 3.5, 0.18)
	var tw := create_tween().set_parallel(true)
	for k in _letters.size():
		tw.tween_property(_letters[k], "modulate:a", 0.0, 1.6).set_delay(1.2 + k * 0.08)
		tw.tween_property(_glows[k], "scale", Vector3.ONE * 0.01, 1.6).set_delay(1.2 + k * 0.08)
	tw.chain().tween_callback(func() -> void:
		for g in _glows:
			g.visible = false
		for l in _letters:
			l.visible = false)
	solved.emit()


func _refresh() -> void:
	for k in _letters.size():
		var lit := k < _step
		var col: Color = GameState.NOTE_COLORS[int(phrase[k])]
		if hidden and not lit:
			col = Color(0.75, 0.85, 0.95)
		var lc := col.lightened(0.25)
		lc.a = 1.0 if lit else 0.6
		_letters[k].modulate = lc
		var gm := (_glows[k].mesh as QuadMesh).material as StandardMaterial3D
		var e := 1.1 if lit else 0.45
		gm.albedo_color = Color(col.r * e, col.g * e, col.b * e, 1.0)


func _process(delta: float) -> void:
	_t += delta
	_hint_cd = maxf(_hint_cd - delta, 0.0)
	if _done:
		return
	for k in _letters.size():
		var bob := sin(_t * 1.6 + k * 0.7) * 0.08
		var pulse := 1.0
		if _lit_t[k] >= 0.0:
			_lit_t[k] += delta
			pulse = 1.0 + 0.35 * exp(-_lit_t[k] * 5.0)
		elif k == _step:
			pulse = 1.0 + 0.08 * sin(_t * 5.0)
		_letters[k].position.y = show_height + bob
		_glows[k].position.y = show_height + bob
		_letters[k].scale = Vector3.ONE * pulse
		_glows[k].scale = Vector3.ONE * pulse
