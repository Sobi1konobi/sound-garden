extends Node3D
## The fen wisp: a pale light that waits at each station of the Whispering
## Fen and sings you a short melody. Play the melody back, note for note,
## and it lights the hidden stones to the next station and drifts ahead
## along them. A wrong note and it dims, and sings the melody again.
##
## The melodies are made from notes you already have (never the Fen's own
## lost note), and grow longer from station to station.

signal solved
signal answered(index: int, correct: bool)

const ML := preload("res://scripts/world/mesh_lib.gd")
const FX := preload("res://scripts/gameplay/fx.gd")

enum W { WAIT, SING, LISTEN, LEAD, RETURN, DONE }

const LIT_TIME := 22.0
const LISTEN_RANGE := 16.0
const HEAR_RANGE := 11.0       # come this close and the wisp sings
const NOTE_GAP := 0.75         # between the notes of its melody
const SPEED := 3.4
const REPLAY_AFTER := 9.0      # sings again if you play nothing for this long

var stations: Array = []        # Vector3 hover points, one per station, then the goal
var lengths: Array = [3, 4, 4, 5]   # notes in each station's melody
var true_paths: Array = []      # Array of stones from station k to k+1
var false_paths: Array = []     # (unused now; kept for the swamp's builder)
var reward_note := 4            # the Fen's lost note, never in a melody

var idx := 0
var _s := W.WAIT
var _t := 0.0
var _melodies := {}             # station -> Array[int] of notes
var _pos := 0                   # how far through the melody you've played
var _sing_i := 0
var _sing_t := 0.0
var _quiet := 0.0               # time since you last played, while listening
var _route: Array[Vector3] = []
var _route_i := 0
var _flash := 0.0
var _flash_col := Color(0.7, 0.92, 1.0)
var _player: Node3D
var _core: MeshInstance3D
var _core_mat: StandardMaterial3D
var _halo: MeshInstance3D
var _halo_mat: StandardMaterial3D
var _light: OmniLight3D
var _trail: GPUParticles3D
var _greeted := {}
var _settled := {}
var _label: Label3D

const BASE := Color(0.7, 0.92, 1.0)
const WRONG := Color(1.0, 0.35, 0.3)
const RIGHT := Color(1.0, 0.85, 0.45)


func _ready() -> void:
	add_to_group("fen_wisp")
	_player = get_tree().get_first_node_in_group("player") as Node3D
	_core_mat = ML.emissive(BASE, 5.0, true)
	_core = ML.mesh_instance(ML.sphere(0.24, 12, 8), _core_mat, false)
	add_child(_core)
	_halo_mat = FX.glow_quad_material(BASE, 2.0)
	_halo = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(1.8, 1.8)
	_halo.mesh = q
	_halo.material_override = _halo_mat
	_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_halo)
	_light = OmniLight3D.new()
	_light.light_color = BASE
	_light.light_energy = 2.2
	_light.omni_range = 9.0
	add_child(_light)
	_trail = FX.sparkles(BASE, 0.35, 26)
	_trail.local_coords = false
	add_child(_trail)
	_label = FX.label("", Color(0.9, 0.97, 1.0), 72, 0.006)
	_label.position = Vector3(0, 1.1, 0)
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.outline_size = 14
	_label.outline_modulate = Color(0.02, 0.05, 0.08, 0.9)
	add_child(_label)
	GameState.note_played.connect(_on_note)
	if not stations.is_empty():
		global_position = stations[0]


## The melody for station k: a little tune that steps through the scale,
## made from the notes you hold (fixed once first sung).
func melody(k: int) -> Array:
	if _melodies.has(k):
		return _melodies[k]
	var have: Array[int] = []
	for n in GameState.scale():
		if n != reward_note and GameState.has_note(n):
			have.append(n)
	if have.is_empty():
		have.append(GameState.scale()[0])
	var rng := RandomNumberGenerator.new()
	rng.seed = 7100 + k * 31
	var length: int = lengths[mini(k, lengths.size() - 1)]
	var out: Array = []
	var at := rng.randi() % have.size()
	for i in length:
		out.append(have[at])
		if have.size() > 1:
			# mostly small steps, now and then a leap; never the same note twice running
			var step := rng.randi_range(1, 2) * (1 if rng.randf() < 0.5 else -1)
			if rng.randf() < 0.25:
				step *= 2
			var nxt := clampi(at + step, 0, have.size() - 1)
			if nxt == at:
				nxt = (at + 1) % have.size()
			at = nxt
	_melodies[k] = out
	return out


func _on_note(n: int, _pos3: Vector3) -> void:
	if _player == null or idx >= stations.size() - 1:
		return
	if _player.global_position.distance_to(global_position) > LISTEN_RANGE:
		return
	if _s == W.WAIT:
		# playing before it has sung: it sings for you first
		_start_singing(0.4)
		return
	if _s != W.LISTEN:
		return
	_quiet = 0.0
	var mel := melody(idx)
	if n == int(mel[_pos]):
		_pos += 1
		_flash = 1.0
		_flash_col = GameState.NOTE_COLORS[n]
		FX.sparkle_burst(get_parent(), global_position, GameState.NOTE_COLORS[n], 10, 1.4, 0.1)
		if _pos >= mel.size():
			_passed()
	else:
		_pos = 0
		_flash = 1.0
		_flash_col = WRONG
		Audio.play_at("echo_fail", global_position, -2.0, 0.85)
		answered.emit(idx, false)
		GameState.show_message("The wisp dims... that wasn't its melody. Listen again.", 2.5)
		_start_singing(1.4)


func _passed() -> void:
	answered.emit(idx, true)
	_flash = 1.0
	_flash_col = RIGHT
	Audio.play_at("chord_ok", global_position, 0.0, 0.9)
	FX.sparkle_burst(get_parent(), global_position, RIGHT, 30, 2.4, 0.16)
	for st in true_paths[idx]:
		st.call("light", LIT_TIME)
	_route = _path_points(true_paths[idx])
	_route.append(stations[idx + 1])
	_route_i = 0
	_s = W.LEAD
	var left := stations.size() - 2 - idx
	if left > 0:
		GameState.show_message("That's its melody! The wisp glows, and the hidden stones rise. Follow it.", 3.0)


func _start_singing(delay: float) -> void:
	_s = W.SING
	_sing_i = 0
	_sing_t = -delay
	_pos = 0


func _sing_note(n: int) -> void:
	# loud and clear, heard over the fog wherever you're standing
	Audio.play_harp(n, 4.0)
	Audio.play_harp_at(n, global_position, 0.0, 1)
	_flash = 1.0
	_flash_col = GameState.NOTE_COLORS[n]
	FX.sparkle_burst(get_parent(), global_position, GameState.NOTE_COLORS[n], 14, 1.6, 0.12)


func _path_points(stones: Array) -> Array[Vector3]:
	var pts: Array[Vector3] = []
	for st in stones:
		pts.append((st as Node3D).global_position + Vector3(0, 1.7, 0))
	return pts


func _process(delta: float) -> void:
	if _player == null:
		_player = get_tree().get_first_node_in_group("player") as Node3D
	_t += delta
	_flash = maxf(_flash - delta * 1.6, 0.0)
	var col := BASE.lerp(_flash_col, clampf(_flash, 0.0, 1.0))
	_core_mat.albedo_color = col
	_core_mat.emission = col
	_halo_mat.albedo_color = Color(col.r, col.g, col.b, 0.5 + 0.2 * sin(_t * 3.0))
	_light.light_color = col
	_light.light_energy = 2.0 + sin(_t * 2.3) * 0.4 + _flash * 2.0
	_core.position.y = sin(_t * 1.7) * 0.15 + _flash * 0.15
	_core.scale = Vector3.ONE * (1.0 + _flash * 0.35)
	_halo.position = _core.position
	var near := _player != null and _player.global_position.distance_to(global_position) < LISTEN_RANGE
	match _s:
		W.WAIT:
			_greet()
			if near and _player.global_position.distance_to(global_position) < HEAR_RANGE and idx < stations.size() - 1:
				_start_singing(1.0)
		W.SING:
			_sing_t += delta
			var mel := melody(idx)
			while _sing_i < mel.size() and _sing_t >= _sing_i * NOTE_GAP:
				_sing_note(int(mel[_sing_i]))
				_sing_i += 1
			if _sing_i >= mel.size() and _sing_t >= mel.size() * NOTE_GAP + 0.2:
				_s = W.LISTEN
				_pos = 0
				_quiet = 0.0
		W.LISTEN:
			_quiet += delta
			if not near:
				# wander off and it waits to sing for you again
				_s = W.WAIT
			elif _quiet > REPLAY_AFTER and _pos == 0:
				_start_singing(0.0)
		W.LEAD:
			if _follow(delta):
				idx += 1
				_s = W.WAIT
				if idx >= stations.size() - 1:
					_s = W.DONE
					solved.emit()
		W.RETURN:
			_s = W.WAIT
		W.DONE:
			pass
	_update_label(near)
	# once you reach a station, the stones you crossed to get there stay up
	if _player != null:
		for k in idx:
			if _settled.has(k):
				continue
			var st_pos: Vector3 = stations[k + 1]
			if Vector2(_player.global_position.x - st_pos.x, _player.global_position.z - st_pos.z).length() < 3.6:
				_settled[k] = true
				for s in true_paths[k]:
					s.call("make_permanent")


func _update_label(near: bool) -> void:
	_label.visible = near and _s != W.DONE and _s != W.LEAD
	var total := stations.size() - 1
	var head := "%d / %d" % [mini(idx + 1, total), total]
	match _s:
		W.SING:
			_label.text = head + "\nListen..."
		W.LISTEN:
			var mel := melody(idx)
			var dots := ""
			for i in mel.size():
				dots += ("●" if i < _pos else "○") + (" " if i < mel.size() - 1 else "")
			_label.text = head + "\nPlay it back\n" + dots
		_:
			_label.text = head + "\nListen to the melody"


func _follow(delta: float) -> bool:
	if _route_i >= _route.size():
		return true
	var to := _route[_route_i]
	global_position = global_position.move_toward(to, SPEED * delta)
	if global_position.distance_to(to) < 0.1:
		_route_i += 1
	return _route_i >= _route.size()


func _greet() -> void:
	if _player == null or _greeted.has(idx):
		return
	if _player.global_position.distance_to(global_position) < HEAR_RANGE + 2.0:
		_greeted[idx] = true
		var total := stations.size() - 1
		var lines := [
			"A pale wisp hangs over the stone. Listen to its melody,\nthen play it back, note for note, and the hidden stones will rise.",
			"The wisp waits again, ready to sing. (2 of %d)" % total,
			"The wisp turns, a longer song this time. (3 of %d)" % total,
			"The last stone. The wisp's final melody. (4 of %d)" % total,
		]
		if idx < lines.size():
			GameState.show_message(lines[idx], 6.0 if idx == 0 else 3.0)


## (Self-test) passes the current station as if you'd played its melody.
func debug_pass() -> void:
	_s = W.LISTEN
	for n in melody(idx):
		_on_note_debug(int(n))


func _on_note_debug(n: int) -> void:
	var mel := melody(idx)
	if n == int(mel[_pos]):
		_pos += 1
		if _pos >= mel.size():
			_passed()
