extends Node3D
## The Echo Tree: an ancient tree that sings phrases of C and D.
## Listen (interact), then play the phrase back on the flute.
## Three rounds, each longer and quicker than the last - and in the final
## one its hollow stays dark, so you have to hear the difference between
## C and D. A wrong note sends you back to the start of the round.
## Echo all three to reveal the lost note E.

const ML := preload("res://scripts/world/mesh_lib.gd")
const FL := preload("res://scripts/world/flora.gd")
const FX := preload("res://scripts/gameplay/fx.gd")
const CK := preload("res://scripts/gameplay/creature_kit.gd")

enum State { IDLE, SINGING, LISTENING, DONE }

## Per round: phrase length, seconds between its notes, whether the hollow
## shows each note's colour as it sings.
const ROUNDS := [[4, 0.62, true], [6, 0.5, true], [7, 0.5, false]]
const LISTEN_RANGE := 16.0

var reward_note = null
## Height of the ground under a world-space x, z (set by the forest), so the
## roots can bury their tips in it.
var ground_fn: Callable

var _state := State.IDLE
var _round := 0
var _input: Array[int] = []
var _phrase: Array[int] = []
var _fails := 0
var _hollow_mat: StandardMaterial3D
var _glow: OmniLight3D
var _listen_timeout := 0.0


func _ready() -> void:
	add_to_group("interactable")
	var bark := ML.std(Color(0.33, 0.25, 0.19), 0.95)
	var trunk := ML.mesh_instance(ML.trunk(9.0, 1.4, 0.7, Vector2(1.8, 0.9), 1301, 12, 10), bark)
	add_child(trunk)
	ML.make_solid(trunk)
	# a buried collar so the flared base meets the ground all the way round,
	# even where the slope falls away
	var collar := ML.mesh_instance(ML.cylinder(1.5, 2.0, 2.4, 14), bark)
	collar.position = Vector3(0.05, -0.75, 0.0)
	add_child(collar)
	# great roots that grow out of the base, arch a little and dive into
	# the ground: solid, so you climb over them rather than through them
	var roots_mi := ML.mesh_instance(_build_roots(), bark)
	add_child(roots_mi)
	ML.make_solid(roots_mi)
	var tops: Array[Vector3] = [Vector3(1.8, 9.5, 0.9)]
	for i in 4:
		var ang := float(i) / 4.0 * TAU
		var dir := Vector3(cos(ang), 0, sin(ang))
		var a := Vector3(0.9, 6.5 + i * 0.4, 0.4)
		var b := a + dir * 4.5 + Vector3(0, 2.5, 0)
		var limb := ML.mesh_instance(ML.limb(a, b, 0.45, 0.15, 0.6), bark)
		add_child(limb)
		ML.make_solid(limb)
		tops.append(b)
	var leaf := FL.leaf_material("cluster", 1.0, {"leaf_color": Color(0.3, 0.46, 0.26), "translucency": 0.6})
	for i in tops.size():
		var c := ML.mesh_instance(FL.cluster(1310 + i, 54, FL.CELL_BROAD, 0.8, 0.6), leaf)
		c.position = tops[i] + Vector3(0, 0.8, 0)
		c.scale = Vector3.ONE * (3.0 if i == 0 else 2.4)
		add_child(c)
	# hanging moss strands
	var moss := ML.std(Color(0.4, 0.55, 0.3), 0.9)
	for i in 10:
		var strand := ML.mesh_instance(ML.cylinder(0.03, 0.06, randf_range(1.0, 2.2), 5), moss)
		var t: Vector3 = tops[i % tops.size()]
		strand.position = t + Vector3(randf_range(-1.6, 1.6), -1.6, randf_range(-1.6, 1.6))
		add_child(strand)

	# the glowing hollow that "sings" (faces +Z)
	_hollow_mat = ML.emissive(Color(1.0, 0.8, 0.45), 1.2)
	var hollow := ML.mesh_instance(ML.sphere(0.5, 16, 8), _hollow_mat, false)
	hollow.scale = Vector3(0.75, 1.1, 0.35)
	hollow.position = Vector3(0.15, 2.4, 1.32)
	add_child(hollow)
	var rim := ML.mesh_instance(ML.torus(0.42, 0.62), bark)
	rim.rotation.x = PI * 0.5
	rim.scale = Vector3(0.85, 1.0, 1.2)
	rim.position = Vector3(0.15, 2.4, 1.3)
	add_child(rim)
	_glow = OmniLight3D.new()
	_glow.light_color = Color(1.0, 0.8, 0.45)
	_glow.light_energy = 0.8
	_glow.omni_range = 7.0
	_glow.position = Vector3(0.15, 2.4, 2.2)
	add_child(_glow)


	GameState.note_played.connect(_on_note_played)


## Height of the ground under a point in the tree's own space.
func _ground_local(lp: Vector3) -> float:
	if not ground_fn.is_valid() or not is_inside_tree():
		return -0.15
	var g := to_global(Vector3(lp.x, 0.0, lp.z))
	var gy: float = ground_fn.call(g.x, g.z)
	return to_local(Vector3(g.x, gy, g.z)).y


## The trunk's centre at height h (the same lean as ML.trunk).
static func _trunk_centre(h: float) -> Vector3:
	var v := clampf(h / 9.0, 0.0, 1.0)
	return Vector3(1.8 * v * v + sin(v * PI) * 0.9 * 0.3, h, 0.9 * v * v)


func _build_roots() -> ArrayMesh:
	var b := FL.Buf.new()
	var n := 7
	for i in n:
		var ang := float(i) / n * TAU + 0.35 + sin(i * 2.3) * 0.25
		var dir := Vector3(cos(ang), 0, sin(ang))
		var reach := 4.0 + fposmod(i * 1.7, 1.6)
		var start_h := 1.7 + fposmod(i * 0.9, 0.6)
		var pts: Array[Vector3] = []
		var steps := 9
		for k in steps + 1:
			var t := float(k) / steps
			var c := _trunk_centre(start_h * (1.0 - t))
			# from inside the trunk, out along the ground, sinking at the tip
			var out := lerpf(0.2, reach, pow(t, 0.85))
			var p := Vector3(c.x * (1.0 - t), 0.0, c.z * (1.0 - t)) + dir * out
			var g := _ground_local(p)
			var lift := start_h * pow(1.0 - t, 1.8) + 0.18 * sin(t * PI) * (1.0 - t)
			p.y = g + lift - 0.25 * smoothstep(0.75, 1.0, t)
			if k == 0:
				p.y = maxf(p.y, start_h)
			pts.append(p)
		var radii := CK.taper(pts.size(), 0.62, 0.07, 0.9)
		CK.tube_into(b, pts, radii, 9)
	return b.to_mesh()


# ---------------------------------------------------------------- interaction API (used by the player)

func get_prompt() -> String:
	match _state:
		State.DONE:
			return "The Echo Tree hums contentedly"
		State.SINGING:
			return ""
		State.LISTENING:
			return "Hear the phrase again"
	return "Listen to the Echo Tree"


func get_interact_point() -> Vector3:
	return to_global(Vector3(0.15, 1.0, 2.2))


func interact() -> void:
	if _state == State.DONE:
		GameState.show_message("The Echo Tree has given you its gift.", 2.5)
		return
	if _state == State.SINGING:
		return
	if not GameState.has_note(1):
		Audio.play_at("echo_fail", global_position, -4.0, 0.8)
		GameState.show_message("The tree hums a song built from C and D.\nYou don't know D yet. Find it, then come back.", 4.5)
		return
	if _state == State.IDLE:
		GameState.show_message("The Echo Tree sings a phrase. Listen, then play it back on your flute.\nThree rounds, each harder than the last.", 4.5)
	_sing()


## A fresh phrase of C and D for a round: never three of a kind in a row,
## and both notes in it at least twice.
static func _make_phrase(length: int) -> Array[int]:
	var out: Array[int] = []
	for _attempt in 64:
		out = []
		for i in length:
			var n := randi() % 2
			if i >= 2 and out[i - 1] == n and out[i - 2] == n:
				n = 1 - n
			out.append(n)
		if out.count(0) >= 2 and out.count(1) >= 2:
			break
	return out


func _sing() -> void:
	_state = State.SINGING
	_input.clear()
	if _phrase.is_empty():
		_phrase = _make_phrase(int(ROUNDS[_round][0]))
	await get_tree().create_timer(1.2).timeout
	var gap: float = ROUNDS[_round][1]
	var lit: bool = ROUNDS[_round][2]
	for n in _phrase:
		if not is_inside_tree():
			return
		_flash(n, not lit)
		Audio.play_note(n)
		await get_tree().create_timer(gap).timeout
	_state = State.LISTENING
	_listen_timeout = 12.0
	_hollow_mat.emission = Color(1.0, 0.8, 0.45)


func _flash(n: int, dark: bool = false) -> void:
	var c: Color = GameState.NOTE_COLORS[n]
	if dark:
		# the final round: only a dim, colourless pulse - listen instead
		_hollow_mat.emission_energy_multiplier = 2.0
		_glow.light_energy = 1.2
		var dt := create_tween().set_parallel(true)
		dt.tween_property(_hollow_mat, "emission_energy_multiplier", 1.2, 0.4)
		dt.tween_property(_glow, "light_energy", 0.8, 0.4)
		return
	_hollow_mat.emission = c
	_hollow_mat.emission_energy_multiplier = 5.0
	_glow.light_color = c
	_glow.light_energy = 3.0
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_hollow_mat, "emission_energy_multiplier", 1.2, 0.5)
	tw.tween_property(_glow, "light_energy", 0.8, 0.5)
	FX.burst(get_parent(), to_global(Vector3(0.15, 2.6, 1.8)), c, 10, 2.5)


func _process(delta: float) -> void:
	if _state == State.LISTENING:
		_listen_timeout -= delta
		if _listen_timeout <= 0.0:
			_state = State.IDLE
			_input.clear()


func _on_note_played(n: int, pos: Vector3) -> void:
	if _state != State.LISTENING:
		return
	if pos.distance_to(global_position) > LISTEN_RANGE:
		return
	_listen_timeout = 12.0
	_input.append(n)
	_flash(n)
	var i := _input.size() - 1
	if _phrase[i] != n:
		_state = State.SINGING
		_fails += 1
		Audio.play_at("echo_fail", global_position, 0.0)
		if _fails >= 4:
			# stuck on this one: the tree offers a new phrase
			_fails = 0
			_phrase.clear()
			GameState.show_message("The leaves shiver... The tree tries a different phrase. Listen again.", 3.0)
		else:
			GameState.show_message("The leaves shiver... that wasn't the tree's song. Listen again from the start.", 3.0)
		await get_tree().create_timer(1.4).timeout
		_sing()
		return
	if _input.size() == _phrase.size():
		_round += 1
		_fails = 0
		_phrase.clear()
		_state = State.SINGING
		await get_tree().create_timer(0.5).timeout
		Audio.play_at("echo_ok", global_position, 2.0)
		FX.burst(get_parent(), global_position + Vector3(0, 6, 0), Color(1.0, 0.9, 0.5), 40, 6.0)
		if _round >= ROUNDS.size():
			_state = State.DONE
			GameState.show_message("The Echo Tree sings back in harmony with you!", 4.0)
			if reward_note != null and is_instance_valid(reward_note):
				reward_note.reveal()
		elif _round == ROUNDS.size() - 1:
			GameState.show_message("The tree echoes you joyfully. Now it sings in the dark...\nThe hollow won't show you the notes this time. Listen closely.", 5.0)
			await get_tree().create_timer(3.0).timeout
			_sing()
		else:
			GameState.show_message("The tree echoes you joyfully. Now a longer, quicker phrase... (round %d of %d)" % [_round + 1, ROUNDS.size()], 3.5)
			await get_tree().create_timer(1.6).timeout
			_sing()
