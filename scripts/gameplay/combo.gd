extends Node
## A musical combo: the notes a creature must hear, in order, before its
## dissonance breaks. Every enemy carries one (Combo.attach). The traveler's
## notes are routed to the combo of the enemy they're engaged with; the HUD
## draws the notes as glowing circles that float in one after another.
##
## A right note lights its circle and moves on to the next. A wrong note
## breaks the combo: the circles flash red and shatter, then float back in
## and the same notes have to be played again from the first.
## Bosses have several rounds: each finished round deals a heavy blow and a
## fresh combo floats in.
##
## The host may provide:
##   get_target_point() -> Vector3            where the combo hangs over
##   is_hostile() -> bool                     only hostile creatures engage
##   combo_ready() -> bool                    e.g. false while submerged
##   on_combo_note(correct: bool)             feedback for each note
##   on_combo_complete(round: int, of: int)   a round finished (round == of: defeated)

const FX := preload("res://scripts/gameplay/fx.gd")

const STAGGER := 0.12       # seconds between circles floating in
const FAIL_TIME := 0.8      # the red shatter before the combo floats back in
const ROUND_TIME := 1.0     # a boss round clearing before the next floats in
const DONE_TIME := 0.7      # the finale
const DEFEAT_DELAY := 0.3   # the circles fly in, then the creature breaks
# rhythm: the combo pulses on a beat; notes played on it hit harder
const BEAT_FIRST := 0.9     # the first beat, after the circles float in
const PERFECT_WIN := 0.075  # seconds either side of the beat
const GOOD_WIN := 0.15

enum { IGNORED, HIT, MISS, ROUND, DONE }

var host: Node3D
var length := 4
var rounds := 1
## Optional: a different number of notes for each round (a boss's combos
## can grow from four notes to five, say). Empty: every round uses `length`.
var lengths: Array[int] = []
## How far above the target point the circles hang (metres).
var height := 0.9

var seq: Array[int] = []
## How many of the combo's notes must be played on the trumpet at a set pitch
## (only once the traveler carries the trumpet). `pitches` holds, per note,
## 0 (any) or -1 / 1 (low / high).
var pitched := 0
var pitches: Array[int] = []
var progress := 0
var round_i := 0
var shown_t := 0.0          # time since the circles began floating in
var fail_t := -1.0          # >= 0 while the red shatter plays
var fail_at := 0            # the circle that was played wrong
var round_t := -1.0         # >= 0 while a boss round clears
var done_t := -1.0          # >= 0 while the finale plays
var hit_t: Array[float] = []   # time since each circle was played (-1: not yet)
var finished := false
var _seed := 0
var _by_chord := false      # this blow came from an Empowered Chord
## Beats per minute of this creature's pulse (bosses run a little faster).
var bpm := 92.0
## Every note of this combo so far landed on the beat.
var all_on_beat := true
## The last timing judgement (2 perfect, 1 good, 0 off) and the time since.
var judge_grade := -1
var judge_t := 99.0
var _judging := true        # off for debug skips and the chord


## Gives `enemy` a combo of `notes` notes (and `rounds` rounds for a boss).
static func attach(enemy: Node3D, notes: int, rounds_: int = 1, height_: float = 0.9) -> Node:
	var c: Node = load("res://scripts/gameplay/combo.gd").new()
	c.set("host", enemy)
	c.set("length", notes)
	c.set("rounds", rounds_)
	c.set("height", height_)
	c.name = "Combo"
	enemy.add_child(c)
	enemy.set_meta("combo", c)
	enemy.add_to_group("combo_enemy")
	return c


## The combo carried by `enemy`, or null.
static func of(enemy: Node) -> Node:
	if enemy == null or not is_instance_valid(enemy) or not enemy.has_meta("combo"):
		return null
	var c = enemy.get_meta("combo")
	if c == null or not is_instance_valid(c):
		return null
	return c


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_seed = randi()


## Makes sure there is a combo to show (it is chosen from the notes the
## traveler owns the first time it is needed, so it never asks for a note
## that hasn't been found yet).
func ensure() -> void:
	if seq.is_empty():
		_make_seq()


func _owned() -> Array[int]:
	var owned: Array[int] = []
	for i in GameState.scale():
		if GameState.has_note(int(i)):
			owned.append(int(i))
	if owned.is_empty():
		owned.append(int(GameState.scale()[0]))
	return owned


func _make_seq() -> void:
	if not lengths.is_empty():
		length = lengths[mini(round_i, lengths.size() - 1)]
	var owned := _owned()
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed + round_i * 7919
	seq.clear()
	for k in length:
		var pool: Array[int] = owned.duplicate()
		if pool.size() > 1 and k > 0 and rng.randf() < 0.8:
			pool.erase(seq[k - 1])
		if pool.size() > 1 and k > 1 and seq[k - 1] == seq[k - 2]:
			pool.erase(seq[k - 1])
		seq.append(pool[rng.randi() % pool.size()])
	# a combo should use as many different notes as the traveler can play (up to 4)
	var want := mini(owned.size(), mini(4, length - 1))
	var guard := 0
	while _distinct() < want and guard < 40:
		guard += 1
		var unused: Array[int] = []
		for n in owned:
			if not seq.has(n):
				unused.append(n)
		if unused.is_empty():
			break
		var k := rng.randi() % length
		var cand := unused[rng.randi() % unused.size()]
		if (k > 0 and seq[k - 1] == cand) or (k < length - 1 and seq[k + 1] == cand):
			continue
		var counts := seq.count(seq[k])
		if counts > 1:
			seq[k] = cand
	hit_t.clear()
	for k in length:
		hit_t.append(-1.0)
	# pitched notes: a few of them must ring low or high on the trumpet
	pitches.clear()
	for k in length:
		pitches.append(0)
	if pitched > 0 and GameState.has_trumpet:
		var slots: Array[int] = []
		for k in length:
			slots.append(k)
		for j in mini(pitched, length):
			var pick := slots[rng.randi() % slots.size()]
			slots.erase(pick)
			pitches[pick] = -1 if rng.randf() < 0.5 else 1
	progress = 0
	shown_t = 0.0
	all_on_beat = true


func _distinct() -> int:
	var seen: Array[int] = []
	for n in seq:
		if not seen.has(n):
			seen.append(n)
	return seen.size()


## Seconds between beats.
func beat_period() -> float:
	return 60.0 / (bpm * (1.12 if rounds > 1 else 1.0))


## Signed seconds from the nearest beat (negative: early).
func beat_offset() -> float:
	var p := beat_period()
	var t := shown_t - BEAT_FIRST
	var k := maxf(roundf(t / p), 0.0)
	return t - k * p


## 0..1 through the current beat (0 = on the beat), for the HUD's pulse.
func beat_phase() -> float:
	var t := shown_t - BEAT_FIRST
	if t < 0.0:
		return 1.0 + t / beat_period()
	return fposmod(t / beat_period(), 1.0)


## 2 perfect, 1 good, 0 off beat.
func _grade() -> int:
	var d := absf(beat_offset())
	if d <= PERFECT_WIN:
		return 2
	if d <= GOOD_WIN:
		return 1
	return 0


## True while the circles are mid-animation and can't take a note.
func is_busy() -> bool:
	return fail_t >= 0.0 or round_t >= 0.0 or done_t >= 0.0 or finished


## The traveler played note `n` at this creature.
func input(n: int) -> int:
	if is_busy():
		return IGNORED
	ensure()
	var need := pitches[progress] if progress < pitches.size() else 0
	var pitch_ok := need == 0 or GameState.heard_pitch(need)
	if n == seq[progress] and not pitch_ok:
		var t := Time.get_ticks_msec()
		if t - int(GameState.get_meta("pitch_hint_ms", 0)) > 6000:
			GameState.set_meta("pitch_hint_ms", t)
			GameState.show_message("Right note, wrong pitch! That one must ring %s on the Tide Trumpet.\n(Switch to the trumpet with V, and scroll the mouse wheel to change its pitch.)" % GameState.PITCH_NAMES[need], 4.0)
	var rhythm := GameState.rhythm_mode() if _judging and not _by_chord else 0
	if n == seq[progress] and pitch_ok and rhythm > 0:
		var g := _grade()
		judge_grade = g
		judge_t = 0.0
		GameState.rhythm_judged.emit(g, _point())
		if g > 0:
			GameState.rhythm_streak += 1
			if g == 2:
				_perfect_fx(n)
			if GameState.rhythm_streak % GameState.RHYTHM_STREAK_STEP == 0 and not GameState.empower_full():
				GameState.add_empower(1)
				Audio.play("chord_ok", -12.0, 1.3)
		else:
			GameState.rhythm_streak = 0
			all_on_beat = false
			if rhythm == 2:
				pitch_ok = false   # strict: an off-beat note breaks the combo like a wrong one
	if n == seq[progress] and pitch_ok:
		hit_t[progress] = 0.0
		progress += 1
		_hit_fx(n)
		if progress >= length:
			round_i += 1
			if round_i >= rounds:
				finished = true
				done_t = 0.0
				if not _by_chord:
					GameState.add_empower(1)
					# a whole combo on the beat charges the chord twice as fast
					if rhythm > 0 and all_on_beat and length >= 3:
						GameState.add_empower(1)
				host.remove_from_group("combo_enemy")
				_finale_fx()
				var h := host
				var r := round_i
				var total := rounds
				get_tree().create_timer(DEFEAT_DELAY, false).timeout.connect(func() -> void:
					if is_instance_valid(h) and h.has_method("on_combo_complete"):
						h.call("on_combo_complete", r, total))
				return DONE
			round_t = 0.0
			_round_fx()
			if host.has_method("on_combo_complete"):
				host.call("on_combo_complete", round_i, rounds)
			return ROUND
		if host.has_method("on_combo_note"):
			host.call("on_combo_note", true)
		return HIT
	fail_t = 0.0
	fail_at = progress
	GameState.rhythm_streak = 0
	_miss_fx()
	if host.has_method("on_combo_note"):
		host.call("on_combo_note", false)
	return MISS


## An Empowered Chord washes over the creature: its current combo breaks
## at once (a boss loses one round). Returns true if it landed.
func chord_strike() -> bool:
	if finished or done_t >= 0.0 or round_t >= 0.0:
		return false
	ensure()
	fail_t = -1.0
	_by_chord = true
	progress = length - 1
	var r := input(seq[progress])
	_by_chord = false
	return r == ROUND or r == DONE


## Debug: plays the rest of the current round's notes correctly.
func debug_finish_round() -> void:
	if is_busy():
		return
	ensure()
	progress = length - 1
	_judging = false
	input(seq[progress])
	_judging = true


## Starts over from the first round with fresh notes (a boss fight reset).
func reset_all() -> void:
	finished = false
	round_i = 0
	fail_t = -1.0
	round_t = -1.0
	done_t = -1.0
	seq.clear()
	_seed = randi()
	host.add_to_group("combo_enemy")


## Takes the creature out of the fight without a finale (restored region).
func retire() -> void:
	finished = true
	if is_instance_valid(host):
		host.remove_from_group("combo_enemy")


func _process(delta: float) -> void:
	shown_t += delta
	judge_t += delta
	for k in hit_t.size():
		if hit_t[k] >= 0.0:
			hit_t[k] += delta
	if fail_t >= 0.0:
		fail_t += delta
		if fail_t >= FAIL_TIME:
			fail_t = -1.0
			progress = 0
			for k in hit_t.size():
				hit_t[k] = -1.0
			shown_t = 0.0
			all_on_beat = true
	if round_t >= 0.0:
		round_t += delta
		if round_t >= ROUND_TIME:
			round_t = -1.0
			_make_seq()
	if done_t >= 0.0:
		done_t += delta


func _point() -> Vector3:
	if host.has_method("get_target_point"):
		return host.call("get_target_point")
	return host.global_position


func _hit_fx(n: int) -> void:
	var col: Color = GameState.NOTE_COLORS[n]
	var p := _point()
	var world := host.get_parent()
	FX.sparkle_burst(world, p, col.lightened(0.3), 10, 2.2, 0.14)
	FX.flash(world, p, col, 0.9, 0.18, 0.8)


## A note right on the beat rings out brighter.
func _perfect_fx(n: int) -> void:
	var col: Color = GameState.NOTE_COLORS[n]
	var p := _point()
	var world := host.get_parent()
	FX.sparkle_burst(world, p, Color(1.0, 0.95, 0.75), 16, 3.2, 0.16)
	FX.flash(world, p, col.lightened(0.4), 1.4, 0.22, 1.2)


func _miss_fx() -> void:
	var p := _point()
	var world := host.get_parent()
	FX.burst(world, p, Color(1.0, 0.2, 0.15), 14, 3.0, 0.16)
	FX.flash(world, p, Color(1.0, 0.15, 0.1), 1.1, 0.25, 1.0)
	Audio.play("echo_fail", -7.0, 0.9)
	Audio.play_at("hiss", host.global_position, -4.0, randf_range(0.8, 0.95))


func _round_fx() -> void:
	var p := _point()
	var world := host.get_parent()
	FX.sparkle_burst(world, p, Color(1.0, 0.9, 0.55), 30, 4.0, 0.2)
	FX.flash(world, p, Color(1.0, 0.85, 0.55), 2.2, 0.35, 2.0)
	Audio.play("echo_ok", -6.0, 0.85)


func _finale_fx() -> void:
	Audio.play("echo_ok", -5.0, 1.0)
