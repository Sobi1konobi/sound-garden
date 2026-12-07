extends Node
## Procedural audio: every sound in Sound Garden is synthesized at startup,
## and the ambient music is generated live so it never loops the same way twice.

const RATE := 32000
const MUSIC_RATE := 22050.0

signal streams_loaded

var streams_ready := false
var _streams: Dictionary = {}          # name -> AudioStreamWAV
var _note_streams: Array[AudioStreamWAV] = []
var _flute_by_freq: Dictionary = {}    # rounded Hz -> AudioStreamWAV
var _harp_by_freq: Dictionary = {}     # rounded Hz -> AudioStreamWAV
var _trumpet_by_freq: Dictionary = {}     # Hz -> AudioStreamWAV (the Tide Trumpet)
var _violin_by_freq: Dictionary = {}   # rounded Hz -> looping AudioStreamWAV (bowed)

## Pitch of each note index (C D E F G A B F# C#) in each region.
## The forest flute sings C5-B5. In the Highlands, G major is laid out
## low-to-high from G4, so the scale G A B C D E F# always rises. In the
## swamp, B minor rises from B4: B C# D E F# G A.
## In the ocean, A major rises from A4: A B C# D E F# G#.
const PITCH := [
	[523.25, 587.33, 659.25, 698.46, 783.99, 880.0, 987.77, 739.99, 554.37, 830.61],
	[523.25, 587.33, 659.25, 698.46, 392.0, 440.0, 493.88, 739.99, 554.37, 830.61],
	[523.25, 587.33, 659.25, 698.46, 783.99, 880.0, 493.88, 739.99, 554.37, 830.61],
	[523.25, 587.33, 659.25, 698.46, 783.99, 440.0, 493.88, 739.99, 554.37, 830.61],
]
var _pool: Array[AudioStreamPlayer] = []
var _pool_index := 0

# ---- live ambient music
var _music_player: AudioStreamPlayer
var _playback: AudioStreamGeneratorPlayback
var _music_mode := "menu"   # menu | forest | restored
var _music_time := 0.0
var _chord_index := 0
var _chord_t := 0.0
var _pad_phase: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
var _plucks: Array = []      # each: [phase, freq, age, amp, detune]
var _next_pluck := 1.5
var _lp := 0.0
var _music_gain := 0.0
var _music_target_gain := 1.0
var _music_held := false
# highlands score
var _arp_t := 0.0
var _arp_step := 0
var _arp_left := 0
var _mel_next := 6.0

# C - Am - F - G  (root position, third octave)
const CHORDS := [
	[130.81, 164.81, 196.00],
	[110.00, 130.81, 164.81],
	[87.31, 130.81, 174.61],
	[98.00, 123.47, 146.83],
]
const CHORD_SECONDS := 8.0
const PENTATONIC := [523.25, 587.33, 659.25, 783.99, 880.0, 1046.5, 1174.66, 392.0, 440.0]


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_buses()
	for i in 24:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_pool.append(p)
	_build_streams()
	_start_music()


# ================================================================ buses

func _setup_buses() -> void:
	var master := AudioServer.get_bus_index("Master")
	var has_limiter := false
	for e in AudioServer.get_bus_effect_count(master):
		if AudioServer.get_bus_effect(master, e) is AudioEffectHardLimiter:
			has_limiter = true
	if not has_limiter:
		var lim := AudioEffectHardLimiter.new()
		lim.ceiling_db = -0.8
		lim.pre_gain_db = 0.0
		AudioServer.add_bus_effect(master, lim)
	for bus_name in ["Music", "SFX"]:
		if AudioServer.get_bus_index(bus_name) == -1:
			AudioServer.add_bus()
			var idx := AudioServer.bus_count - 1
			AudioServer.set_bus_name(idx, bus_name)
			AudioServer.set_bus_send(idx, "Master")
			var reverb := AudioEffectReverb.new()
			reverb.room_size = 0.75 if bus_name == "SFX" else 0.9
			reverb.damping = 0.45
			reverb.wet = 0.28 if bus_name == "SFX" else 0.35
			reverb.dry = 0.9
			AudioServer.add_bus_effect(idx, reverb)


func apply_volumes() -> void:
	var s: Dictionary = GameState.settings
	_set_bus("Master", s["master_volume"])
	_set_bus("Music", s["music_volume"])
	_set_bus("SFX", s["sfx_volume"])


func _set_bus(bus_name: String, linear: float) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx == -1:
		return
	AudioServer.set_bus_mute(idx, linear <= 0.001)
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(linear, 0.001)))


# ================================================================ playback API

## Frequency of note index i in the current region.
func note_freq(i: int) -> float:
	var table: Array = PITCH[clampi(GameState.region, 0, PITCH.size() - 1)]
	return table[clampi(i, 0, table.size() - 1)]


func _stream_for(cache: Dictionary, freq: float) -> AudioStreamWAV:
	var key := int(round(freq))
	if cache.has(key):
		return cache[key]
	# not built yet: borrow the nearest pitch and retune it
	var best = null
	var best_d := INF
	for k in cache.keys():
		var d := absf(log(float(k) / freq))
		if d < best_d:
			best_d = d
			best = cache[k]
	return best


## Plays note i on the flute, at the pitch it has in the current region.
func play_note(i: int, volume_db: float = 0.0) -> void:
	if i < 0 or i >= GameState.NOTE_COUNT:
		return
	var f := note_freq(i)
	var st := _stream_for(_flute_by_freq, f)
	if st == null:
		return
	_play_stream(st, volume_db, f / float(_nearest_key(_flute_by_freq, f)))


## A steady, seamlessly looping flute-like tone at TUNE_HZ, for holding a
## note while it's tuned (retune it with pitch_scale). Built on first use.
const TUNE_PERIOD := 61                      # samples per cycle
const TUNE_HZ := float(RATE) / TUNE_PERIOD   # about 524.6 Hz
var _tune_tone: AudioStreamWAV = null

func tuning_tone() -> AudioStreamWAV:
	if _tune_tone != null:
		return _tune_tone
	var n := TUNE_PERIOD * 256
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var ph := TAU * float(i % TUNE_PERIOD) / TUNE_PERIOD
		out[i] = (sin(ph) + 0.24 * sin(2.0 * ph) + 0.06 * sin(3.0 * ph)) * 0.3
	_tune_tone = _wav(out)
	_tune_tone.loop_mode = AudioStreamWAV.LOOP_FORWARD
	_tune_tone.loop_begin = 0
	_tune_tone.loop_end = n
	return _tune_tone


## Plays note i on the harp.
func play_harp(i: int, volume_db: float = 0.0) -> void:
	var f := note_freq(i)
	var st := _stream_for(_harp_by_freq, f)
	if st == null:
		play_note(i, volume_db - 4.0)
		return
	_play_stream(st, volume_db, f / float(_nearest_key(_harp_by_freq, f)))


## Plays note i on the Tide Trumpet: low (-1), middle (0) or high (1), an
## octave apart.
func play_trumpet(i: int, pitch: int = 0, volume_db: float = 0.0) -> void:
	var f := note_freq(i) * pow(2.0, float(pitch))
	if _trumpet_by_freq.is_empty():
		play_note(i, volume_db)
		return
	var st := _stream_for(_trumpet_by_freq, f)
	_play_stream(st, volume_db, f / float(_nearest_key(_trumpet_by_freq, f)))


## A harp (or other instrument) note heard from a place in the world.
## `octave` shifts the pitch by whole octaves.
func play_harp_at(i: int, pos: Vector3, volume_db: float = 0.0, octave: int = 0) -> void:
	var f := note_freq(i)
	var st := _stream_for(_harp_by_freq, f)
	if st == null:
		return
	_play_3d(st, pos, volume_db, f / float(_nearest_key(_harp_by_freq, f)) * pow(2.0, octave))


# ================================================================ the Empowered Chord

## The frequency of scale step `deg` of the region (steps past 6 climb an
## octave, negative ones fall).
func _degree_freq(deg: int) -> float:
	var sc: Array = GameState.scale()
	var oct := floori(float(deg) / 7.0)
	var k := deg - oct * 7
	return note_freq(int(sc[k])) * pow(2.0, oct)


## Turns whatever notes were played into a chord that sounds good: the
## diatonic chord (stacked thirds in the region's key) that holds most of
## them, a triad for three notes, a seventh for four, a ninth for five. A
## diminished chord becomes the dominant seventh it belongs to. Returns the
## voices low to high, already in a warm register.
func empowered_chord(played: Array) -> Array[float]:
	var sc: Array = GameState.scale()
	var degs: Array[int] = []
	for n in played:
		var d := sc.find(int(n))
		if d >= 0 and not degs.has(d):
			degs.append(d)
	var voices := clampi(degs.size(), 3, 5)
	# I and V, IV and vi are the warmest homes; ii and iii next
	var pref := [3.0, 1.0, 0.8, 2.0, 2.2, 1.6, 0.0]
	var best := 0
	var best_score := -1.0
	for d in 7:
		var score: float = float(pref[d]) * 0.4
		for k in voices:
			if degs.has((d + k * 2) % 7):
				score += 10.0 if k < 3 else 6.0
		if not degs.is_empty() and degs[0] == d:
			score += 0.5
		if score > best_score:
			best_score = score
			best = d
	var root := best
	if _degree_freq(root + 4) / _degree_freq(root) < 1.45:
		root -= 2           # vii dim -> V7 (or ii dim -> VII7 in a minor key)
		voices = maxi(voices, 4)
	var out: Array[float] = []
	for k in voices:
		out.append(_degree_freq(root + k * 2))
	# into a warm register: root between about 196 and 392 Hz
	while out[0] > 392.0:
		for i in out.size():
			out[i] *= 0.5
	while out[0] < 196.0:
		for i in out.size():
			out[i] *= 2.0
	return out


func _harp_freq(f: float, volume_db: float, pos = null) -> void:
	var st := _stream_for(_harp_by_freq, f)
	if st == null:
		st = _stream_for(_flute_by_freq, f)
		if st == null:
			return
		_play_stream(st, volume_db - 4.0, f / float(_nearest_key(_flute_by_freq, f)))
		return
	var pitch := f / float(_nearest_key(_harp_by_freq, f))
	if pos is Vector3:
		_play_3d(st, pos, volume_db, pitch)
	else:
		_play_stream(st, volume_db, pitch)


## A held pad voice that swells in, rings and fades away by itself.
func _pad_swell(f: float, volume_db: float, attack: float, hold: float, release: float) -> void:
	if _pad_tones.is_empty():
		return
	var key := _nearest_key(_pad_tones, f)
	var st: AudioStream = _pad_tones.get(key, null)
	if st == null:
		return
	var p := AudioStreamPlayer.new()
	p.stream = st
	p.bus = "SFX"
	p.pitch_scale = f / float(key)
	p.volume_db = -50.0
	add_child(p)
	p.play(randf() * 1.5)
	var tw := p.create_tween()
	tw.tween_property(p, "volume_db", volume_db, attack).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_interval(hold)
	tw.tween_property(p, "volume_db", -55.0, release).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tw.tween_callback(p.queue_free)


## Plays the Empowered Chord for the notes played: a deep root, a rolled
## harp chord rising through the voices, a warm pad swelling under it and a
## bright shimmer falling back down on top. Returns the voices it used.
func play_empowered_chord(played: Array) -> Array[float]:
	var freqs := empowered_chord(played)
	var root: float = freqs[0]
	var was := _music_target_gain
	if was > 0.55:
		duck_music(0.55)
		get_tree().create_timer(3.4, false).timeout.connect(func() -> void:
			if is_equal_approx(_music_target_gain, 0.55):
				duck_music(was))
	# the roll: bass, the voices low to high, the root an octave up
	var roll: Array[float] = [root * 0.5]
	roll.append_array(freqs)
	roll.append(root * 2.0)
	for j in roll.size():
		var f: float = roll[j]
		var vol := -1.0 if j == 0 else -3.0 - j * 0.4
		if j == 0:
			_harp_freq(f, vol)
		else:
			get_tree().create_timer(j * 0.055, false).timeout.connect(_harp_freq.bind(f, vol))
	# the pad: root and fifth deep down, the rest of the chord above
	_pad_swell(root * 0.5, -9.0, 0.18, 1.6, 2.6)
	_pad_swell(freqs[2] * 0.5, -12.0, 0.25, 1.5, 2.6)
	for k in freqs.size():
		if k == 0 or k == 2:
			continue
		_pad_swell(freqs[k] * 0.5, -15.0, 0.35, 1.3, 2.4)
	_pad_swell(root, -16.0, 0.4, 1.2, 2.4)
	# the shimmer: the chord an octave up, falling softly from the top
	for j in freqs.size():
		var f2: float = freqs[freqs.size() - 1 - j] * 2.0
		get_tree().create_timer(0.75 + j * 0.085, false).timeout.connect(_harp_freq.bind(f2, -11.0 - j * 0.8))
	get_tree().create_timer(1.6, false).timeout.connect(_harp_freq.bind(root * 4.0, -16.0))
	play("echo_ok", -9.0, 0.75)
	return freqs


func _nearest_key(cache: Dictionary, freq: float) -> int:
	var key := int(round(freq))
	if cache.has(key):
		return key
	var best := key
	var best_d := INF
	for k in cache.keys():
		var d := absf(log(float(k) / freq))
		if d < best_d:
			best_d = d
			best = k
	return best


func _play_3d(stream: AudioStream, pos: Vector3, volume_db: float, pitch: float) -> void:
	var scene := get_tree().current_scene
	if scene == null or stream == null:
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = stream
	p.bus = "SFX"
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.unit_size = 14.0
	p.max_distance = 110.0
	scene.add_child(p)
	p.global_position = pos
	p.finished.connect(p.queue_free)
	p.play()


func play(sfx_name: String, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	if _streams.has(sfx_name):
		_play_stream(_streams[sfx_name], volume_db, pitch)


func play_at(sfx_name: String, pos: Vector3, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	if not _streams.has(sfx_name):
		return
	var scene := get_tree().current_scene
	if scene == null:
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = _streams[sfx_name]
	p.bus = "SFX"
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.unit_size = 12.0
	p.max_distance = 90.0
	scene.add_child(p)
	p.global_position = pos
	p.finished.connect(p.queue_free)
	p.play()


func make_loop_player(sfx_name: String, volume_db: float = 0.0) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.bus = "SFX"
	p.volume_db = volume_db
	p.unit_size = 10.0
	p.max_distance = 70.0
	_attach_when_ready(p, sfx_name)
	return p


## A non-positional looping ambience (e.g. the wind over the Highlands).
func make_ambient_player(sfx_name: String, volume_db: float = 0.0) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = "SFX"
	p.volume_db = volume_db
	_attach_when_ready(p, sfx_name)
	return p


func _attach_when_ready(p: Node, sfx_name: String) -> void:
	if _streams.has(sfx_name):
		p.set("stream", _streams[sfx_name])
		p.set("autoplay", true)
		return
	var on_loaded := func() -> void:
		if not is_instance_valid(p):
			return
		if not _streams.has(sfx_name):
			_attach_when_ready(p, sfx_name)
			return
		p.set("stream", _streams[sfx_name])
		if p.is_inside_tree():
			p.call("play")
		else:
			p.set("autoplay", true)
	streams_loaded.connect(on_loaded, CONNECT_ONE_SHOT)


func _play_stream(stream: AudioStream, volume_db: float, pitch: float) -> void:
	var p := _pool[_pool_index]
	for k in _pool.size():
		var c := _pool[(_pool_index + k) % _pool.size()]
		if not c.playing:
			p = c
			_pool_index = (_pool_index + k) % _pool.size()
			break
	_pool_index = (_pool_index + 1) % _pool.size()
	p.stream = stream
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.play()


static func _family(mode: String) -> String:
	if mode.begins_with("highlands"):
		return "highlands"
	if mode.begins_with("swamp"):
		return "swamp"
	if mode.begins_with("ocean"):
		return "ocean"
	return "gen"


func set_music_mode(mode: String) -> void:
	if _family(mode) != _family(_music_mode):
		_plucks.clear()
		_chord_t = 0.0
		_chord_index = 0
		_stop_highland_music()
	elif mode != _music_mode and (_family(mode) == "swamp" or _family(mode) == "ocean"):
		# a new swamp mood (the boss, the restoration) starts a fresh progression
		_chord_t = 0.0
		_chord_index = 0
		_hl_started = false
		for v in _pad_voices:
			v[2] = true
	_music_mode = mode


func duck_music(amount: float) -> void:
	_music_target_gain = amount


## Holds the music silent (while the studio ident plays). Released, it
## starts again from the top and fades in.
func hold_music(on: bool) -> void:
	_music_held = on
	_music_gain = 0.0
	if not on:
		_music_time = 0.0
		_chord_t = 0.0
		_chord_index = 0
		_plucks.clear()
		_next_pluck = 1.5


# ================================================================ synthesis

func _build_streams() -> void:
	# Quick sounds needed right away (menu clicks, flute notes).
	for f in [523.25, 587.33, 659.25, 698.46, 783.99, 880.0, 987.77]:
		var w := _wav(_flute(f, 0.95))
		_note_streams.append(w)
		_flute_by_freq[int(round(f))] = w
	_streams["click"] = _wav(_click(1400.0))
	_streams["hover"] = _wav(_click(2200.0, 0.12))
	# Heavier sounds are synthesized on worker threads so the menu appears instantly.
	WorkerThreadPool.add_task(_build_heavy_streams)
	WorkerThreadPool.add_task(_build_highland_streams)
	WorkerThreadPool.add_task(_build_swamp_streams)
	WorkerThreadPool.add_task(_build_night_streams)
	WorkerThreadPool.add_task(_build_move_streams)


func _build_heavy_streams() -> void:
	var built := {}
	built["whoosh_fall"] = _wav(_fall_whoosh())
	built["pickup"] = _wav(_arpeggio([1046.5, 1318.5, 1568.0, 2093.0], 0.07, 1.6))
	built["bloom"] = _wav(_arpeggio([659.25, 987.77, 1318.5], 0.05, 1.2))
	built["echo_ok"] = _wav(_arpeggio([523.25, 659.25, 783.99, 1046.5], 0.11, 1.8))
	built["echo_fail"] = _wav(_fail())
	built["hiss"] = _wav(_hiss())
	built["calm"] = _wav(_calm_chirp())
	built["hurt"] = _wav(_hurt())
	built["wind"] = _wav(_whoosh())
	built["thud"] = _wav(_thud())
	built["lantern"] = _wav(_arpeggio([880.0, 1318.5], 0.06, 1.0))
	for i in 3:
		built["bird_%d" % i] = _wav(_bird(i))
	var water := _wav(_water_noise())
	water.loop_mode = AudioStreamWAV.LOOP_FORWARD
	water.loop_begin = 0
	water.loop_end = int(RATE * 2.0)
	built["water"] = water
	built["bell_small"] = _wav(_bell(784.0, 1.8))
	built["bell"] = _wav(_bell(392.0, 3.5))
	built["restore"] = _wav(_restore_chord())
	# the broken portal rebuilding itself
	var rumble := _wav(_rumble(6.0))
	rumble.loop_mode = AudioStreamWAV.LOOP_FORWARD
	rumble.loop_begin = 0
	rumble.loop_end = int(RATE * 6.0)
	built["rumble"] = rumble
	built["stone_slam"] = _wav(_stone_slam())
	built["portal_grind"] = _wav(_portal_grind())
	call_deferred("_on_heavy_built", built)


## A deep, uneven rumble of shifting stone (loops seamlessly).
func _rumble(dur: float) -> PackedFloat32Array:
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp1 := 0.0
	var lp2 := 0.0
	for i in n:
		var t := float(i) / RATE
		var x := randf_range(-1.0, 1.0)
		lp1 += (x - lp1) * 0.02
		lp2 += (lp1 - lp2) * 0.05
		# swells whose periods divide the loop, so the seam doesn't show
		var swell := 0.6 + 0.25 * sin(TAU * t / dur * 3.0) + 0.15 * sin(TAU * t / dur * 7.0 + 1.3)
		var hum := sin(TAU * 41.0 * t) * 0.12 + sin(TAU * 55.0 * t + 0.7) * 0.08
		out[i] = (lp2 * 9.0 + hum) * swell * 0.55
	# fade the very ends a touch so the loop point never clicks
	var f := int(RATE * 0.02)
	for i in f:
		var k := float(i) / f
		out[i] *= k
		out[n - 1 - i] *= k
	return out


## A heavy carved stone locking into place: a deep thump with a crunch of grit.
func _stone_slam() -> PackedFloat32Array:
	var dur := 0.8
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	var ph := 0.0
	for i in n:
		var t := float(i) / RATE
		ph += TAU * (75.0 - 40.0 * minf(t / 0.25, 1.0)) / RATE
		var thump := sin(ph) * exp(-t * 7.0) * 0.8
		var x := randf_range(-1.0, 1.0)
		lp += (x - lp) * 0.35
		var grit := lp * exp(-t * 16.0) * 0.5 * (0.6 + 0.4 * sin(TAU * 31.0 * t))
		var ring := sin(TAU * 220.0 * t) * exp(-t * 11.0) * 0.08
		out[i] = (thump + grit + ring) * minf(t / 0.003, 1.0)
	return out


## Stone dragging against stone: gritty noise in rough grains.
func _portal_grind() -> PackedFloat32Array:
	var dur := 1.0
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var bp1 := 0.0
	var bp2 := 0.0
	var grain := 0.0
	for i in n:
		var t := float(i) / RATE
		var x := randf_range(-1.0, 1.0)
		bp1 = bp1 * 0.82 + x * 0.18
		bp2 = bp2 * 0.6 + (x - bp1) * 0.4
		if randf() < 0.004:
			grain = 1.0
		grain *= 0.996
		var env := sin(PI * t / dur) * (0.55 + 0.45 * grain)
		out[i] = (bp1 * 1.4 + bp2 * 0.5) * env * 0.5
	return out


func _on_heavy_built(built: Dictionary) -> void:
	for k in built.keys():
		_streams[k] = built[k]
	streams_ready = true
	streams_loaded.emit()


## The harp, the Highlands' sounds and the rest of the flute's range.
func _build_highland_streams() -> void:
	var built := {}
	var flutes := {}
	for f in [392.0, 440.0, 493.88, 739.99, 554.37, 830.61]:
		flutes[int(round(f))] = _wav(_flute(f, 0.95))
	var harp_raw := {}
	var harps := {}
	for f in [392.0, 440.0, 493.88, 523.25, 554.37, 587.33, 659.25, 698.46, 739.99, 783.99, 830.61, 880.0, 987.77]:
		var raw := _normalize(_harp(f, 2.4), 0.55)
		harp_raw[int(round(f))] = raw
		harps[int(round(f))] = _wav(raw)
	# glissandos: the harp's sweep through G major, sour (with F) and true (with F#)
	built["gliss"] = _wav(_normalize(_mix_run(harp_raw, [392, 440, 494, 523, 587, 659, 740, 784], 0.055, 0.8), 0.7))
	built["gliss_sour"] = _wav(_normalize(_mix_run(harp_raw, [392, 440, 494, 523, 587, 659, 698, 784], 0.055, 0.8), 0.7))
	built["harp_get"] = _wav(_normalize(_mix_run(harp_raw, [392, 494, 587, 784, 988], 0.16, 1.0), 0.75))
	built["string_form"] = _wav(_arpeggio([783.99, 987.77, 1174.66, 1567.98, 1975.53], 0.09, 2.4))
	built["pin"] = _wav(_pin())
	built["gust"] = _wav(_gust())
	built["shriek"] = _wav(_shriek())
	built["puff"] = _wav(_puff())
	built["lift"] = _wav(_lift_rumble())
	built["chord_ok"] = _wav(_normalize(_mix_run(harp_raw, [392, 494, 587], 0.0, 0.9), 0.65))
	built["dead_string"] = _wav(_dead_string(370.0))
	var pads := {}
	for f in [65.41, 73.42, 82.41, 92.5, 98.0, 103.83, 110.0, 116.54, 123.47, 130.81, 138.59, 146.83, 164.81, 174.61, 185.0, 196.0, 207.65, 220.0, 246.94, 277.18, 293.66]:
		pads[int(round(f))] = _pad_tone(f)
	for i in 8:
		var f: float = PITCH[1][i] * 4.0
		built["chime_%d" % i] = _wav(_chime(f))
		built["tweet_%d" % i] = _wav(_tweet(PITCH[1][i] * 4.0))
	var wind := _wav(_wind_noise(4.0))
	wind.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wind.loop_begin = 0
	wind.loop_end = int(RATE * 4.0)
	built["wind_loop"] = wind
	call_deferred("_on_highland_built", built, flutes, harps, pads)


func _on_highland_built(built: Dictionary, flutes: Dictionary, harps: Dictionary, pads: Dictionary) -> void:
	for k in pads.keys():
		_pad_tones[k] = pads[k]
	for k in flutes.keys():
		_flute_by_freq[k] = flutes[k]
	for k in harps.keys():
		_harp_by_freq[k] = harps[k]
	for k in built.keys():
		_streams[k] = built[k]
	streams_loaded.emit()


func has_stream(sfx_name: String) -> bool:
	return _streams.has(sfx_name)


func _wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	return w


func _flute(freq: float, dur: float) -> PackedFloat32Array:
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var ph := 0.0
	var nz := 0.0
	for i in n:
		var t := float(i) / RATE
		var env := minf(t / 0.045, 1.0) * minf((dur - t) / 0.3, 1.0)
		env *= 1.0 - 0.15 * (t / dur)
		var vib := sin(TAU * 5.4 * t) * 0.0055 * clampf((t - 0.15) / 0.25, 0.0, 1.0)
		ph += TAU * freq * (1.0 + vib) / RATE
		var s := sin(ph) + 0.24 * sin(2.0 * ph) + 0.06 * sin(3.0 * ph)
		nz = nz * 0.86 + randf_range(-1.0, 1.0) * 0.14
		var chiff := exp(-t * 28.0) * 1.6 + 0.18
		s += nz * chiff
		out[i] = s * env * 0.32
	return out


func _bell(freq: float, dur: float) -> PackedFloat32Array:
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var ratios := [1.0, 2.0, 2.76, 4.07, 5.4, 8.93]
	var amps := [1.0, 0.55, 0.42, 0.25, 0.18, 0.08]
	var decays := [1.2, 1.8, 2.4, 3.4, 4.5, 6.5]
	for i in n:
		var t := float(i) / RATE
		var s := 0.0
		for k in ratios.size():
			s += sin(TAU * freq * ratios[k] * t) * amps[k] * exp(-t * decays[k])
		var strike := minf(t / 0.003, 1.0)
		out[i] = s * strike * 0.22
	return out


## The Castle Keep Studios sting: a warm D-major swell, a harp climbing
## up the arpeggio as the castle draws itself, a bell as its window lights,
## and a shimmer of high bells as the name appears. About 6.5 seconds.
func studio_sting() -> AudioStreamWAV:
	var dur := 6.8
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	# a soft pad: D and A, swelling in and slowly away, with a slow shimmer
	var pad := [73.42, 110.0, 146.83, 220.0, 293.66, 369.99]
	var pamp := [0.5, 0.42, 0.34, 0.2, 0.14, 0.08]
	for i in n:
		var t := float(i) / RATE
		var env := smoothstep(0.0, 1.6, t) * (1.0 - smoothstep(4.6, 6.6, t))
		var v := 0.0
		for k in pad.size():
			var f: float = pad[k]
			v += sin(TAU * f * t + sin(TAU * 0.3 * t + k) * 0.4) * float(pamp[k])
		out[i] = v * env * 0.16
	# the harp climbs D F# A d f# a d' as the strokes draw
	var climb := [293.66, 369.99, 440.0, 587.33, 739.99, 880.0, 1174.66]
	for k in climb.size():
		_mix_into(out, _harp(climb[k], 2.4), int((0.55 + k * 0.28) * RATE), 0.55 - k * 0.03)
	# the window lights: a deep bell and its octave
	_mix_into(out, _bell(293.66, 3.6), int(2.55 * RATE), 1.3)
	_mix_into(out, _bell(587.33, 3.0), int(2.6 * RATE), 0.6)
	# the name shimmers: high bells, falling like light
	var sparkle := [2349.32, 1760.0, 1479.98, 1174.66, 1479.98, 1760.0]
	for k in sparkle.size():
		_mix_into(out, _bell(sparkle[k], 1.6), int((3.4 + k * 0.13) * RATE), 0.18)
	return _wav(_normalize(out, 0.8))


func _mix_into(out: PackedFloat32Array, src: PackedFloat32Array, at: int, gain: float) -> void:
	var m := mini(src.size(), out.size() - at)
	for j in m:
		out[at + j] += src[j] * gain


func _arpeggio(freqs: Array, step: float, dur: float) -> PackedFloat32Array:
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / RATE
		var s := 0.0
		for k in freqs.size():
			var tk := t - k * step
			if tk < 0.0:
				continue
			var f: float = freqs[k]
			s += (sin(TAU * f * tk) + 0.3 * sin(TAU * f * 2.0 * tk)) * exp(-tk * 3.2) * minf(tk / 0.004, 1.0)
		out[i] = s * 0.16
	return out


func _fail() -> PackedFloat32Array:
	var dur := 0.7
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / RATE
		var f := 330.0 - t * 120.0
		var s := sin(TAU * f * t) + sin(TAU * f * 1.06 * t)
		out[i] = s * exp(-t * 4.0) * 0.18
	return out


func _hiss() -> PackedFloat32Array:
	var dur := 0.6
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var bp1 := 0.0
	var bp2 := 0.0
	for i in n:
		var t := float(i) / RATE
		var x := randf_range(-1.0, 1.0)
		bp1 = bp1 * 0.75 + x * 0.25
		bp2 = bp2 * 0.5 + (x - bp1) * 0.5
		var growl := sin(TAU * 95.0 * t) * 0.4 * sin(TAU * 13.0 * t)
		out[i] = (bp2 * 0.9 + growl) * minf(t / 0.05, 1.0) * exp(-t * 3.5) * 0.5
	return out


func _calm_chirp() -> PackedFloat32Array:
	var dur := 0.55
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var ph := 0.0
	for i in n:
		var t := float(i) / RATE
		var f := 900.0 + 700.0 * (t / dur) + 60.0 * sin(TAU * 22.0 * t)
		if t > 0.22:
			f += 400.0
		ph += TAU * f / RATE
		out[i] = sin(ph) * exp(-t * 4.5) * minf(t / 0.01, 1.0) * 0.3
	return out


func _hurt() -> PackedFloat32Array:
	var dur := 0.45
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var ph := 0.0
	for i in n:
		var t := float(i) / RATE
		ph += TAU * (220.0 - 150.0 * t / dur) / RATE
		out[i] = (sin(ph) * 0.8 + randf_range(-1.0, 1.0) * 0.2 * exp(-t * 20.0)) * exp(-t * 6.0) * 0.45
	return out


func _whoosh() -> PackedFloat32Array:
	var dur := 0.9
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		var cutoff := 0.05 + 0.25 * sin(PI * t / dur)
		lp += (randf_range(-1.0, 1.0) - lp) * cutoff
		out[i] = lp * sin(PI * t / dur) * 0.9
	return out


func _fall_whoosh() -> PackedFloat32Array:
	var dur := 4.5
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		var x := t / dur
		var swell := pow(sin(PI * clampf(x * 1.1, 0.0, 1.0)), 1.5)
		var cutoff := 0.02 + 0.2 * x
		lp += (randf_range(-1.0, 1.0) - lp) * cutoff
		out[i] = lp * swell * 1.1
	return out


func _thud() -> PackedFloat32Array:
	var dur := 0.3
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / RATE
		out[i] = sin(TAU * (90.0 - t * 120.0) * t) * exp(-t * 14.0) * 0.6
	return out


func _click(freq: float, amp: float = 0.2) -> PackedFloat32Array:
	var dur := 0.08
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / RATE
		out[i] = sin(TAU * freq * t) * exp(-t * 60.0) * amp
	return out


func _bird(variant: int) -> PackedFloat32Array:
	var dur := 0.5 + 0.2 * variant
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var ph := 0.0
	var base := 2600.0 + 500.0 * variant
	for i in n:
		var t := float(i) / RATE
		var syll := fmod(t, 0.14 + 0.03 * variant) / (0.14 + 0.03 * variant)
		var f := base + 900.0 * sin(PI * syll) + 200.0 * sin(TAU * 40.0 * t)
		ph += TAU * f / RATE
		var env := sin(PI * syll) * minf((dur - t) / 0.1, 1.0)
		out[i] = sin(ph) * env * 0.12
	return out


func _water_noise() -> PackedFloat32Array:
	var dur := 2.0
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	var lp2 := 0.0
	for i in n:
		var x := randf_range(-1.0, 1.0)
		lp += (x - lp) * 0.3
		lp2 += (lp - lp2) * 0.5
		out[i] = lp2 * 0.6
	# Crossfade the ends so the loop is seamless.
	var fade := int(RATE * 0.1)
	for i in fade:
		var a := float(i) / fade
		out[i] = out[i] * a + out[n - fade + i] * (1.0 - a)
	return out


func _restore_chord() -> PackedFloat32Array:
	var dur := 6.0
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var freqs := [261.63, 329.63, 392.0, 523.25, 659.25, 783.99, 1046.5]
	for i in n:
		var t := float(i) / RATE
		var s := 0.0
		for k in freqs.size():
			var tk := t - k * 0.12
			if tk < 0.0:
				continue
			var f: float = freqs[k]
			s += sin(TAU * f * tk) * exp(-tk * 0.7) * minf(tk / 0.01, 1.0)
			s += 0.3 * sin(TAU * f * 2.0 * tk) * exp(-tk * 1.5)
		var pad := (sin(TAU * 130.81 * t) + sin(TAU * 196.0 * t)) * minf(t / 1.5, 1.0) * minf((dur - t) / 2.0, 1.0)
		out[i] = (s * 0.09 + pad * 0.12)
	return out


## A plucked harp string (Karplus-Strong with a fractional delay, so every
## pitch is in tune), warmed with a soft body resonance.
func _harp(freq: float, dur: float) -> PackedFloat32Array:
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var period := float(RATE) / freq - 0.5
	var dn := int(period)
	var fr := period - dn
	var size := dn + 2
	var hist := PackedFloat32Array()
	hist.resize(size)
	# a soft fingertip pluck: smoothed noise with a pluck-position notch
	var lp := 0.0
	var init := PackedFloat32Array()
	init.resize(size)
	for k in size:
		lp = lp * 0.55 + randf_range(-1.0, 1.0) * 0.45
		init[k] = lp
	var notch := maxi(int(size * 0.27), 1)
	for k in size:
		hist[k] = init[k] - 0.5 * init[(k + notch) % size]
	# loss per pass so every string rings for about the same time
	var t60 := 2.6 * clampf(440.0 / freq, 0.6, 1.4)
	var g := pow(10.0, -3.0 / (t60 * freq))
	var g_avg := cos(PI * freq / RATE)
	var decay := minf(g / g_avg, 0.99995)
	var prev := 0.0
	var body := 0.0
	for i in n:
		var y: float
		if i < size:
			y = hist[i]
		else:
			var a := hist[(i - dn) % size]
			var b := hist[(i - dn - 1) % size]
			var d := a * (1.0 - fr) + b * fr
			y = decay * 0.5 * (d + prev)
			prev = d
			hist[i % size] = y
		if i < size:
			prev = y
		var t := float(i) / RATE
		body += (y - body) * 0.2
		var env := minf(t / 0.004, 1.0) * minf((dur - t) / 0.4, 1.0)
		out[i] = (y * 0.55 + body * 0.45 + sin(TAU * freq * t) * 0.12 * exp(-t * 1.6)) * env * 0.5
	return out


## Scales a sound so its loudest sample sits at `peak`.
func _normalize(samples: PackedFloat32Array, peak: float) -> PackedFloat32Array:
	var m := 0.0
	for v in samples:
		m = maxf(m, absf(v))
	if m < 0.0001:
		return samples
	var k := peak / m
	for i in samples.size():
		samples[i] *= k
	return samples


## A seamless 2-second loop of a soft, slowly beating pad tone. Both
## oscillators complete whole cycles, so the loop has no seam.
func _pad_tone(freq: float) -> AudioStreamWAV:
	var rate := 16000
	var dur := 2.0
	var n := int(rate * dur)
	var cyc := roundf(freq * dur)
	var f1 := cyc / dur
	var f2 := (cyc + 1.0) / dur          # half a beat per second: a gentle chorus
	var f3 := (cyc * 2.0) / dur
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var t := float(i) / rate
		var s := sin(TAU * f1 * t) + 0.8 * sin(TAU * f2 * t) + 0.22 * sin(TAU * f3 * t)
		data.encode_s16(i * 2, int(clampf(s * 0.3, -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = data
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = 0
	w.loop_end = n
	return w


## The missing F#: a harp string that thuds instead of ringing.
func _dead_string(freq: float) -> PackedFloat32Array:
	var dur := 0.45
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		lp += (randf_range(-1.0, 1.0) - lp) * 0.08
		var thud := sin(TAU * freq * 0.5 * t) * exp(-t * 22.0)
		var buzz := sin(TAU * freq * t + sin(TAU * 31.0 * t) * 2.0) * exp(-t * 16.0) * 0.4
		out[i] = (thud + buzz + lp * exp(-t * 30.0) * 0.8) * minf(t / 0.003, 1.0)
	return _normalize(out, 0.5)


## Several pre-rendered notes started one after another (`step` seconds apart).
func _mix_run(raw: Dictionary, keys: Array, step: float, gain: float) -> PackedFloat32Array:
	var longest := 0
	for k in keys.size():
		var src: PackedFloat32Array = raw.get(keys[k], raw.get(_closest_raw(raw, keys[k]), PackedFloat32Array()))
		longest = maxi(longest, int(k * step * RATE) + src.size())
	var out := PackedFloat32Array()
	out.resize(longest)
	for k in keys.size():
		var src: PackedFloat32Array = raw.get(keys[k], raw.get(_closest_raw(raw, keys[k]), PackedFloat32Array()))
		var off := int(k * step * RATE)
		var amp := gain * (0.8 if keys.size() > 4 else 0.7)
		for i in src.size():
			out[off + i] += src[i] * amp
	return out


func _closest_raw(raw: Dictionary, key: int) -> int:
	var best := key
	var best_d := 1 << 30
	for k in raw.keys():
		if absi(int(k) - key) < best_d:
			best_d = absi(int(k) - key)
			best = k
	return best


## A taut string snapping tight: pins a flying creature in place.
func _pin() -> PackedFloat32Array:
	var dur := 0.9
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var ph := 0.0
	var ph2 := 0.0
	for i in n:
		var t := float(i) / RATE
		var f := 196.0 * (1.0 + 0.35 * exp(-t * 30.0))
		ph += TAU * f / RATE
		ph2 += TAU * f * 3.01 / RATE
		var s := sin(ph) * exp(-t * 3.0) + 0.4 * sin(ph2) * exp(-t * 7.0)
		s += randf_range(-1.0, 1.0) * exp(-t * 60.0) * 0.6
		out[i] = s * 0.35
	return out


## A strong gust (Squall Wisps).
func _gust() -> PackedFloat32Array:
	var dur := 1.3
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	var lp2 := 0.0
	for i in n:
		var t := float(i) / RATE
		var x := t / dur
		var cutoff := 0.04 + 0.32 * sin(PI * minf(x * 1.4, 1.0))
		lp += (randf_range(-1.0, 1.0) - lp) * cutoff
		lp2 += (lp - lp2) * 0.6
		var env := pow(sin(PI * x), 0.7)
		out[i] = lp2 * env * 1.25
	return out


## The dissonant screech of a Discord Shrike.
func _shriek() -> PackedFloat32Array:
	var dur := 0.7
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var ph1 := 0.0
	var ph2 := 0.0
	for i in n:
		var t := float(i) / RATE
		var f := 1900.0 - 900.0 * (t / dur)
		ph1 += TAU * f / RATE
		ph2 += TAU * f * 1.059 / RATE   # a semitone apart: harsh
		var trem := 0.6 + 0.4 * sin(TAU * 31.0 * t)
		var s := (fposmod(ph1 / TAU, 1.0) - 0.5) + (fposmod(ph2 / TAU, 1.0) - 0.5)
		out[i] = s * trem * minf(t / 0.02, 1.0) * exp(-t * 3.2) * 0.32
	return out


## A Squall dispersing into harmless mist, with a little sparkle.
func _puff() -> PackedFloat32Array:
	var dur := 1.1
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		lp += (randf_range(-1.0, 1.0) - lp) * 0.12
		var s := lp * exp(-t * 5.0) * 1.2
		var freqs := [1567.98, 1975.53, 2349.32]
		for k in 3:
			var tk := t - 0.08 * (k + 1)
			if tk > 0.0:
				s += sin(TAU * freqs[k] * tk) * exp(-tk * 6.0) * 0.12
		out[i] = s * 0.6
	return out


## The creak and hum of a sky lift moving.
func _lift_rumble() -> PackedFloat32Array:
	var dur := 1.3
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		lp += (randf_range(-1.0, 1.0) - lp) * 0.03
		var hum := sin(TAU * 110.0 * t) * 0.3 + sin(TAU * 165.0 * t) * 0.15
		var env := sin(PI * t / dur)
		out[i] = (lp * 1.6 + hum) * env * 0.4
	return out


## A small wind chime, tuned to a note.
func _chime(freq: float) -> PackedFloat32Array:
	var dur := 1.6
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var ratios := [1.0, 2.76, 5.4]
	var amps := [1.0, 0.35, 0.12]
	var decays := [2.2, 4.5, 8.0]
	for i in n:
		var t := float(i) / RATE
		var s := 0.0
		for k in 3:
			s += sin(TAU * freq * ratios[k] * t) * amps[k] * exp(-t * decays[k])
		out[i] = s * minf(t / 0.002, 1.0) * 0.16
	return out


## A songbird's chirp that lands on a pitch.
func _tweet(freq: float) -> PackedFloat32Array:
	var dur := 0.34
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var ph := 0.0
	for i in n:
		var t := float(i) / RATE
		var glide := 1.0 - 0.12 * exp(-t * 40.0)
		var vib := 1.0 + 0.012 * sin(TAU * 28.0 * t)
		ph += TAU * freq * glide * vib / RATE
		var env := minf(t / 0.01, 1.0) * exp(-t * 7.0)
		out[i] = (sin(ph) + 0.2 * sin(2.0 * ph)) * env * 0.26
	return out


## A seamless loop of soft high-altitude wind.
func _wind_noise(dur: float) -> PackedFloat32Array:
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	var lp2 := 0.0
	for i in n:
		var t := float(i) / RATE
		var cutoff := 0.03 + 0.03 * sin(TAU * t / dur) + 0.015 * sin(TAU * 3.0 * t / dur)
		lp += (randf_range(-1.0, 1.0) - lp) * cutoff
		lp2 += (lp - lp2) * 0.5
		out[i] = lp2 * (0.8 + 0.2 * sin(TAU * 2.0 * t / dur)) * 1.4
	var fade := int(RATE * 0.25)
	for i in fade:
		var a := float(i) / fade
		out[i] = out[i] * a + out[n - fade + i] * (1.0 - a)
	return out


# ================================================================ live ambient music

func _start_music() -> void:
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = MUSIC_RATE
	gen.buffer_length = 0.8
	_music_player = AudioStreamPlayer.new()
	_music_player.stream = gen
	_music_player.bus = "Music"
	add_child(_music_player)
	_music_player.play()
	_playback = _music_player.get_stream_playback() as AudioStreamGeneratorPlayback


func _process(delta: float) -> void:
	if _playback == null:
		return
	if _music_held:
		var hush := _playback.get_frames_available()
		if hush > 0:
			var zs := PackedVector2Array()
			zs.resize(hush)
			_playback.push_buffer(zs)
		return
	if _music_mode.begins_with("highlands") or _music_mode.begins_with("swamp") or _music_mode.begins_with("ocean"):
		if _music_mode.begins_with("ocean"):
			_ocean_seq(delta)
		elif _music_mode.begins_with("swamp"):
			_swamp_seq(delta)
		else:
			_highland_seq(delta)
		var quiet := _playback.get_frames_available()
		if quiet > 0:
			var z := PackedVector2Array()
			z.resize(quiet)
			_playback.push_buffer(z)
		return
	var frames := _playback.get_frames_available()
	if frames <= 0:
		return
	var buf := PackedVector2Array()
	buf.resize(frames)
	var dt := 1.0 / MUSIC_RATE
	_chord_index = _chord_index % CHORDS.size()
	var chord: Array = CHORDS[_chord_index]
	var pad_amt := 0.10
	var pluck_rate := 1.6
	var detune := 0.0
	match _music_mode:
		"menu":
			pad_amt = 0.11
			pluck_rate = 2.2
		"forest":
			pad_amt = 0.075
			pluck_rate = 3.0
			detune = 0.012  # the fractured world: plucks drift out of tune
		"restored":
			pad_amt = 0.11
			pluck_rate = 1.1
	for i in frames:
		_music_time += dt
		_chord_t += dt
		if _chord_t >= CHORD_SECONDS:
			_chord_t -= CHORD_SECONDS
			_chord_index = (_chord_index + 1) % CHORDS.size()
			chord = CHORDS[_chord_index]
		var t_in := _chord_t
		var chord_env := minf(t_in / 2.0, 1.0) * minf((CHORD_SECONDS - t_in) / 1.6, 1.0)
		var s := 0.0
		for v in 3:
			var f: float = chord[v]
			_pad_phase[v] += TAU * f * dt
			_pad_phase[v + 3] += TAU * f * 1.004 * dt
			s += (sin(_pad_phase[v]) + sin(_pad_phase[v + 3]) * 0.8 + 0.25 * sin(2.0 * _pad_phase[v])) * pad_amt
		s *= chord_env * (0.85 + 0.15 * sin(_music_time * 0.7))
		# plucks
		_next_pluck -= dt
		if _next_pluck <= 0.0:
			_next_pluck = randf_range(0.4, pluck_rate)
			var pf: float = PENTATONIC[randi() % PENTATONIC.size()]
			var dtn := randf_range(-detune, detune) if randf() < 0.5 else 0.0
			_plucks.append([0.0, pf * (1.0 + dtn), 0.0, randf_range(0.05, 0.11), 0.0])
		var p := 0
		while p < _plucks.size():
			var pl: Array = _plucks[p]
			pl[0] += TAU * pl[1] * dt
			pl[2] += dt
			var age: float = pl[2]
			s += (sin(pl[0]) + 0.25 * sin(2.0 * pl[0])) * exp(-age * 2.2) * minf(age / 0.006, 1.0) * pl[3]
			if age > 2.5:
				_plucks.remove_at(p)
			else:
				p += 1
		_music_gain = lerpf(_music_gain, _music_target_gain, 0.00008)
		_lp += (s - _lp) * 0.35
		var out := _lp * _music_gain
		buf[i] = Vector2(out, out)
	for v in 6:
		_pad_phase[v] = fmod(_pad_phase[v], TAU * 64.0)
	_playback.push_buffer(buf)


# ================================================================ the Highlands score
# G - Em - C - D in G major, played by pre-rendered instruments so it costs
# almost nothing per frame: looping pad tones that swell from chord to chord,
# real plucked-harp arpeggios climbing through each chord, a soft bass pluck
# on every root, and (once restored) a slow flute melody. Until F# is found,
# the D chord is sour (D F A) and every F# the harp reaches for is a dead,
# muted string.

const HL_CHORDS := [
	[98.0, 196.0, 246.94, 293.66],   # G
	[82.41, 164.81, 196.0, 246.94],  # Em
	[65.41, 130.81, 164.81, 196.0],  # C
	[73.42, 146.83, 185.0, 220.0],   # D  (F#3 = 185)
]
const HL_CHORD_SECONDS := 9.0
const HL_SCALE := [392.0, 440.0, 493.88, 523.25, 587.33, 659.25, 739.99, 783.99]
const PAD_FADE := 2.6

var _pad_tones: Dictionary = {}       # rounded Hz -> looping AudioStreamWAV
var _pad_voices: Array = []           # [player, target_db, fading_out]
var _music_pool: Array[AudioStreamPlayer] = []
var _music_pool_i := 0
var _hl_started := false


func _ensure_music_pool() -> void:
	if not _music_pool.is_empty():
		return
	for i in 18:
		var p := AudioStreamPlayer.new()
		p.bus = "Music"
		add_child(p)
		_music_pool.append(p)


func _music_note(stream: AudioStream, volume_db: float, pitch: float) -> void:
	if stream == null:
		return
	_ensure_music_pool()
	# prefer a free player so nothing gets cut off mid-note
	var p: AudioStreamPlayer = null
	for k in _music_pool.size():
		var c := _music_pool[(_music_pool_i + k) % _music_pool.size()]
		if not c.playing:
			p = c
			_music_pool_i = (_music_pool_i + k + 1) % _music_pool.size()
			break
	if p == null:
		p = _music_pool[_music_pool_i]
		_music_pool_i = (_music_pool_i + 1) % _music_pool.size()
	p.stream = stream
	p.volume_db = volume_db + linear_to_db(maxf(_music_gain, 0.001))
	p.pitch_scale = pitch
	p.play()


func _harp_music(freq: float, volume_db: float) -> void:
	var st := _stream_for(_harp_by_freq, freq)
	if st == null:
		return
	_music_note(st, volume_db, freq / float(_nearest_key(_harp_by_freq, freq)))


## Called every frame while a Highlands mode is playing.
func _highland_seq(delta: float) -> void:
	_music_gain = lerpf(_music_gain, _music_target_gain, clampf(delta * 1.5, 0.0, 1.0))
	if _pad_tones.is_empty() or _harp_by_freq.is_empty():
		return   # the Highlands instruments are still being built
	var sharp := GameState.has_note(7)
	var bright := _music_mode == "highlands_restored"
	if not _hl_started:
		_hl_started = true
		_chord_t = 0.0
		_start_chord()
	_chord_t += delta
	if _chord_t >= HL_CHORD_SECONDS:
		_chord_t -= HL_CHORD_SECONDS
		_chord_index = (_chord_index + 1) % HL_CHORDS.size()
		_start_chord()
	_update_pads(delta)

	# harp arpeggios
	var chord: Array = HL_CHORDS[_chord_index]
	_arp_t -= delta
	if _arp_t <= 0.0:
		if _arp_left <= 0:
			_arp_left = randi_range(7, 12)
			_arp_step = 0
			_arp_t = randf_range(1.6, 3.6) * (0.65 if bright else 1.0)
		else:
			_arp_left -= 1
			_arp_t = 0.24 if bright else randf_range(0.25, 0.31)
			var tones := [chord[1] * 2.0, chord[2] * 2.0, chord[3] * 2.0, chord[1] * 4.0, chord[2] * 4.0, chord[3] * 4.0, chord[1] * 8.0]
			var k := _arp_step % 12
			var idx := k if k < 7 else 12 - k
			_arp_step += 1
			var f: float = tones[clampi(idx, 0, 6)]
			var dead := _chord_index == 3 and absf(f / 185.0 - roundf(f / 185.0)) < 0.01 and not sharp
			var vol := -13.0 - float(idx) * 0.6 + randf_range(-1.5, 0.5)
			if dead:
				_music_note(_streams.get("dead_string"), vol + 2.0, f / 370.0)
			else:
				_harp_music(f, vol)

	# a slow flute melody once the sky is restored
	if bright:
		_mel_next -= delta
		if _mel_next <= 0.0:
			_mel_next = randf_range(1.0, 1.8)
			if randf() < 0.7:
				var mf: float = HL_SCALE[randi() % HL_SCALE.size()] * 2.0
				_music_note(_stream_for(_flute_by_freq, mf / 2.0), -17.0, 2.0 * (mf / 2.0) / float(_nearest_key(_flute_by_freq, mf / 2.0)))


func _start_chord() -> void:
	var sharp := GameState.has_note(7)
	var chord: Array = HL_CHORDS[_chord_index]
	# fade out what is sounding
	for v in _pad_voices:
		v[2] = true
	# the new chord: bass, three chord tones and a soft octave shimmer
	var bright := _music_mode == "highlands_restored"
	for vi in 4:
		var f: float = chord[vi]
		if _chord_index == 3 and vi == 2 and not sharp:
			f = 174.61   # the sour F natural
		var target := -15.0 if vi == 0 else -17.0
		_add_pad_voice(f, 1.0, target)
		if vi >= 2:
			_add_pad_voice(f, 2.0, target - (6.0 if bright else 9.0))
	# a soft plucked bass note on the root
	_harp_music(chord[0] * 4.0, -16.0)
	_harp_music(chord[0] * 2.0, -20.0)


func _add_pad_voice(freq: float, octave: float, target_db: float) -> void:
	var key := int(round(freq))
	var st: AudioStream = _pad_tones.get(key, null)
	if st == null:
		return
	var p := AudioStreamPlayer.new()
	p.bus = "Music"
	p.stream = st
	p.pitch_scale = octave * freq / float(key)
	p.volume_db = -60.0
	add_child(p)
	p.play(randf() * 1.9)
	_pad_voices.append([p, target_db, false])


func _update_pads(delta: float) -> void:
	var g := linear_to_db(maxf(_music_gain, 0.001))
	var i := 0
	while i < _pad_voices.size():
		var v: Array = _pad_voices[i]
		var p: AudioStreamPlayer = v[0]
		var want: float = (-60.0 if v[2] else float(v[1]) + g)
		# move in linear amplitude so swells sound even
		var cur := db_to_linear(p.volume_db)
		var tgt := db_to_linear(want)
		cur = move_toward(cur, tgt, delta / PAD_FADE * maxf(db_to_linear(float(v[1])), 0.05))
		p.volume_db = linear_to_db(maxf(cur, 0.00001))
		if v[2] and cur <= 0.0011:
			p.queue_free()
			_pad_voices.remove_at(i)
		else:
			i += 1


func _stop_highland_music() -> void:
	for v in _pad_voices:
		(v[0] as AudioStreamPlayer).queue_free()
	_pad_voices.clear()
	_hl_started = false


# ================================================================ the violin

## The bowed violin for note i at its pitch in this region: a looping
## stream (attack, then a seamless sustain) and the pitch scale to play it at.
func violin_stream(i: int) -> Array:
	var f := note_freq(i)
	var st := _stream_for(_violin_by_freq, f)
	if st == null:
		return [null, 1.0]
	return [st, f / float(_nearest_key(_violin_by_freq, f))]


func has_violin_sounds() -> bool:
	return not _violin_by_freq.is_empty()


## A bowed string: additive harmonics shaped by the violin's body
## resonances, a slow vibrato that eases in, and rosin noise made of many
## sines tuned to the loop, so the sustain loops without a seam.
func _violin(freq: float) -> AudioStreamWAV:
	var attack := 0.16
	var cycles := roundf(freq * 1.0)
	var loop_len := cycles / freq                     # whole cycles of the note
	var vib := roundf(5.4 * loop_len) / loop_len      # whole vibrato periods
	var na := int(RATE * attack)
	var nl := int(round(RATE * loop_len))
	var n := na + nl
	var out := PackedFloat32Array()
	out.resize(n)
	var harm := 11
	var amps := PackedFloat32Array()
	amps.resize(harm)
	for h in harm:
		var hf := freq * (h + 1)
		# body resonances (wood ~280 Hz, air ~470 Hz, bridge hill ~2.6 kHz)
		var body := 0.35 + exp(-pow((hf - 280.0) / 120.0, 2.0)) * 0.6 + exp(-pow((hf - 470.0) / 160.0, 2.0)) * 0.5
		body += exp(-pow((hf - 2600.0) / 900.0, 2.0)) * 0.9 + exp(-pow((hf - 1100.0) / 300.0, 2.0)) * 0.3
		amps[h] = body / pow(h + 1.0, 0.95)
	# rosin: a cloud of sines tuned to whole cycles of the loop
	var nz_f := PackedFloat32Array()
	var nz_p := PackedFloat32Array()
	for k in 18:
		nz_f.append(roundf(randf_range(1800.0, 5200.0) * loop_len) / loop_len)
		nz_p.append(randf() * TAU)
	for i in n:
		var t := float(i) / RATE
		var tl := maxf(t - attack, 0.0)
		var vdepth := 0.0045 if i >= na else 0.0
		# phase of the fundamental with vibrato (the integral of the frequency;
		# zero at the loop's start and end, so the seam is clean)
		var ph := TAU * freq * t + vdepth * freq / vib * (1.0 - cos(TAU * vib * tl))
		var s := 0.0
		for h in harm:
			s += sin(ph * (h + 1)) * amps[h]
		var nz := 0.0
		for k in nz_f.size():
			nz += sin(TAU * nz_f[k] * t + nz_p[k])
		var env := minf(t / 0.09, 1.0)
		var bite := exp(-t * 18.0) * 0.6 if i < na else 0.0
		out[i] = (s * 0.18 + nz * (0.010 + bite * 0.03)) * env
	_normalize(out, 0.5)
	var w := _wav(out)
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = na
	w.loop_end = n
	return w


# ================================================================ swamp sounds

## The night flora's voices (scripts/world/night_flora.gd).
func _build_night_streams() -> void:
	var built := {}
	built["fern_key"] = _wav(_soft_key(523.25, 1.8))
	built["moonbell"] = _wav(_moon_chime(392.0, 4.0))
	built["drifter"] = _wav(_drift_tone(523.25, 2.6))
	built["whisper"] = _wav(_whisper(2.2))
	call_deferred("_on_night_built", built)


## Switching instruments, the double jump and the dash, and the Luminara Wisp.
func _build_move_streams() -> void:
	var built := {}
	built["switch_flute"] = _wav(_switch_flute())
	built["switch_harp"] = _wav(_switch_harp())
	built["switch_violin"] = _wav(_switch_violin())
	built["switch_trumpet"] = _wav(_switch_trumpet())
	built["switch_drums"] = _wav(_switch_drums())
	built["double_jump"] = _wav(_double_jump())
	built["dash"] = _wav(_dash_whoosh())
	built["wisp_chime"] = _wav(_wisp_chime())
	built["wisp_pulse"] = _wav(_wisp_pulse())
	built["fanfare"] = _wav(_fanfare())
	built["pitch_tick"] = _wav(_pitch_tick())
	var tr := {}
	for f in [196.0, 261.63, 349.23, 466.16, 622.25, 830.61, 1108.73, 1479.98]:
		tr[int(round(f))] = _wav(_trumpet(f, 0.85))
	call_deferred("_on_trumpet_built", tr)
	call_deferred("_on_night_built", built)


func _on_trumpet_built(tr: Dictionary) -> void:
	for k in tr.keys():
		_trumpet_by_freq[k] = tr[k]


## A brass note: bright harmonics that open up as it swells, a little
## "blat" at the start and a touch of vibrato.
func _trumpet(f: float, dur: float) -> PackedFloat32Array:
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var ph := 0.0
	for i in n:
		var t := float(i) / RATE
		var env := minf(t / 0.03, 1.0) * clampf((dur - t) / 0.22, 0.0, 1.0)
		var swell := 0.75 + 0.25 * smoothstep(0.0, 0.18, t)
		var vib := 1.0 + sin(TAU * 5.5 * t) * 0.004 * smoothstep(0.25, 0.45, t)
		ph += TAU * f * vib / RATE
		# brightness: more upper harmonics as the note blooms
		var bright := 0.45 + 0.55 * smoothstep(0.0, 0.12, t)
		var s := 0.0
		for h in range(1, 11):
			var amp := pow(bright, float(h - 1) * 0.55) / sqrt(float(h))
			s += sin(ph * h) * amp
		var blat := sin(ph * 0.5) * exp(-t * 40.0) * 0.4
		out[i] = (s * 0.22 + blat) * env * swell
	return out


## The trumpet's fanfare: a blazing chord with a shock of air.
func _fanfare() -> PackedFloat32Array:
	var dur := 1.1
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var fs := [440.0, 554.37, 659.25, 880.0]
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		var env := minf(t / 0.02, 1.0) * clampf((dur - t) / 0.5, 0.0, 1.0)
		var s := 0.0
		for f in fs:
			for h in range(1, 7):
				s += sin(TAU * float(f) * h * t) / (h * 1.3)
		lp += (randf_range(-1.0, 1.0) - lp) * 0.2
		out[i] = (s * 0.07 + lp * exp(-t * 9.0) * 0.6) * env
	return out


## A small click-and-ring as the trumpet's pitch shifts.
func _pitch_tick() -> PackedFloat32Array:
	var dur := 0.18
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / RATE
		out[i] = (sin(TAU * 1760.0 * t) * 0.4 + sin(TAU * 2640.0 * t) * 0.2) * exp(-t * 28.0) * 0.5
	return out


## A quick airy flutter up a third and back, with a breath of chiff.
func _switch_flute() -> PackedFloat32Array:
	var dur := 0.55
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var ph := 0.0
	var nz := 0.0
	for i in n:
		var t := float(i) / RATE
		# a trill: E6 - G6 - E6 - G6, then held on G6
		var f := 1318.5 if (int(t / 0.055) % 2 == 0 and t < 0.22) else 1568.0
		ph += TAU * f / RATE
		nz = nz * 0.8 + randf_range(-1.0, 1.0) * 0.2
		var env := minf(t / 0.02, 1.0) * clampf((dur - t) / 0.25, 0.0, 1.0)
		out[i] = (sin(ph) * 0.8 + sin(ph * 2.0) * 0.12 + nz * (0.25 + exp(-t * 20.0))) * env * 0.28
	return out


## A sparkling upward harp glissando (C major), each string ringing on.
func _switch_harp() -> PackedFloat32Array:
	var dur := 0.9
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var fs := [523.25, 659.25, 783.99, 1046.5, 1318.5, 1568.0]
	for k in fs.size():
		var start := int(RATE * 0.045 * k)
		var f: float = fs[k]
		for i in range(start, n):
			var t := float(i - start) / RATE
			var s := sin(TAU * f * t) + 0.35 * sin(TAU * f * 2.0 * t) * exp(-t * 6.0) + 0.12 * sin(TAU * f * 3.0 * t) * exp(-t * 9.0)
			out[i] += s * exp(-t * 4.2) * minf(t / 0.002, 1.0) * 0.16
	return out


## A short bowed swell: a rising sawtooth-ish tone with vibrato, under a soft rosin hiss.
func _switch_violin() -> PackedFloat32Array:
	var dur := 0.75
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var ph := 0.0
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		var f := lerpf(587.33, 880.0, smoothstep(0.0, 0.35, t)) * (1.0 + sin(TAU * 6.0 * t) * 0.006 * smoothstep(0.2, 0.4, t))
		ph += TAU * f / RATE
		var saw := 0.0
		for h in range(1, 7):
			saw += sin(ph * h) / h
		lp += (saw - lp) * 0.35
		var env := smoothstep(0.0, 0.18, t) * clampf((dur - t) / 0.22, 0.0, 1.0)
		out[i] = (lp * 0.5 + randf_range(-1.0, 1.0) * 0.04) * env * 0.4
	return out


## A bright two-note fanfare call.
func _switch_trumpet() -> PackedFloat32Array:
	var dur := 0.6
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var ph := 0.0
	for i in n:
		var t := float(i) / RATE
		var f := 523.25 if t < 0.16 else 783.99
		ph += TAU * f / RATE
		var s := 0.0
		for h in range(1, 9):
			s += sin(ph * h) * (1.0 / h) * (1.0 if h < 4 else 0.7)
		var seg_t := t if t < 0.16 else t - 0.16
		var env := minf(seg_t / 0.02, 1.0) * (1.0 if t < 0.16 else clampf((dur - t) / 0.2, 0.0, 1.0))
		if t > 0.14 and t < 0.16:
			env *= 0.3
		out[i] = s * env * 0.22
	return out


## A quick drum roll that lands on a deep hit.
func _switch_drums() -> PackedFloat32Array:
	var dur := 0.7
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var hits := [0.0, 0.06, 0.11, 0.15, 0.19, 0.3]
	for k in hits.size():
		var start := int(RATE * float(hits[k]))
		var big := k == hits.size() - 1
		var ph := 0.0
		for i in range(start, n):
			var t := float(i - start) / RATE
			var f := (70.0 if big else 180.0) * (1.0 + exp(-t * 30.0) * 0.8)
			ph += TAU * f / RATE
			var body := sin(ph) * exp(-t * (6.0 if big else 22.0))
			var snap := randf_range(-1.0, 1.0) * exp(-t * (40.0 if big else 60.0)) * 0.5
			out[i] += (body + snap) * (0.55 if big else 0.3)
	return out


## The double jump: a light upward "fwip" of air with a little chime on top.
func _double_jump() -> PackedFloat32Array:
	var dur := 0.42
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var bp1 := 0.0
	var bp2 := 0.0
	var ph := 0.0
	for i in n:
		var t := float(i) / RATE
		var k := t / dur
		# the filter opens as it rises: brighter and brighter air
		var a := lerpf(0.12, 0.6, k)
		var x := randf_range(-1.0, 1.0)
		bp1 += (x - bp1) * a
		bp2 += (bp1 - bp2) * a
		var air := (bp1 - bp2) * sin(PI * minf(k * 1.4, 1.0))
		ph += TAU * lerpf(700.0, 1500.0, k * k) / RATE
		var chime := sin(ph) * exp(-t * 7.0) * 0.25
		out[i] = (air * 0.9 + chime) * minf(t / 0.01, 1.0) * clampf((dur - t) / 0.12, 0.0, 1.0) * 0.6
	return out


## The dash: a sharp, low swoosh that whips past (falling pitch) with a soft thump.
func _dash_whoosh() -> PackedFloat32Array:
	var dur := 0.38
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	var lp2 := 0.0
	var ph := 0.0
	for i in n:
		var t := float(i) / RATE
		var k := t / dur
		var a := lerpf(0.5, 0.06, k)
		var x := randf_range(-1.0, 1.0)
		lp += (x - lp) * a
		lp2 += (lp - lp2) * a
		var env := minf(t / 0.008, 1.0) * pow(1.0 - k, 1.6)
		ph += TAU * lerpf(140.0, 55.0, k) / RATE
		var thump := sin(ph) * exp(-t * 18.0) * 0.5
		out[i] = (lp2 * 2.2 + thump) * env * 0.5
	return out


## The Luminara Wisp's voice: a soft glassy chime with shimmer.
func _wisp_chime() -> PackedFloat32Array:
	var dur := 1.6
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var fs := [1046.5, 1567.98, 2093.0]
	for i in n:
		var t := float(i) / RATE
		var s := 0.0
		for k in fs.size():
			var f: float = fs[k]
			s += sin(TAU * f * t + sin(TAU * 5.0 * t) * 0.6) * exp(-t * (2.2 + k * 1.3)) / (k + 1)
		out[i] = s * minf(t / 0.01, 1.0) * 0.25
	return out


## Its light pulse: a swelling hum that blooms out.
func _wisp_pulse() -> PackedFloat32Array:
	var dur := 1.0
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / RATE
		var env := smoothstep(0.0, 0.25, t) * exp(-maxf(t - 0.25, 0.0) * 5.0)
		var f := 220.0 + 330.0 * smoothstep(0.0, 0.3, t)
		var s := sin(TAU * f * t) + 0.5 * sin(TAU * f * 1.5 * t) + 0.25 * sin(TAU * f * 2.0 * t)
		out[i] = (s + randf_range(-1.0, 1.0) * 0.2 * env) * env * 0.3
	return out


func _on_night_built(built: Dictionary) -> void:
	for k in built.keys():
		_streams[k] = built[k]


## A soft felt-hammer piano key: a warm fundamental with quickly fading
## upper partials and a breath of hammer noise.
func _soft_key(freq: float, dur: float) -> PackedFloat32Array:
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var nz := 0.0
	for i in n:
		var t := float(i) / RATE
		var ph := TAU * freq * t
		var s := sin(ph) * exp(-t * 1.6) + 0.35 * sin(ph * 2.0 + 0.3) * exp(-t * 3.2)
		s += 0.12 * sin(ph * 3.0) * exp(-t * 5.5) + 0.05 * sin(ph * 4.01) * exp(-t * 8.0)
		nz = nz * 0.7 + randf_range(-1.0, 1.0) * 0.3
		s += nz * exp(-t * 60.0) * 0.4
		var att := minf(t / 0.006, 1.0)
		out[i] = s * att * minf((dur - t) / 0.2, 1.0) * 0.3
	return out


## A deep, glassy chime: a bell with a shimmering octave and a slow swell
## of overtones, as if the cap were a struck bowl.
func _moon_chime(freq: float, dur: float) -> PackedFloat32Array:
	var base := _bell(freq, dur)
	var n := base.size()
	for i in n:
		var t := float(i) / RATE
		var shimmer := sin(TAU * freq * 2.005 * t) * 0.25 * exp(-t * 0.9) * (0.5 + 0.5 * sin(TAU * 3.2 * t))
		var bowl := sin(TAU * freq * 0.5 * t) * 0.35 * exp(-t * 0.7) * minf(t / 0.04, 1.0)
		base[i] = (base[i] + (shimmer + bowl) * 0.22) * minf((dur - t) / 0.5, 1.0)
	return base


## A gentle, airy tone that swells in and fades: the drifters' tendrils.
func _drift_tone(freq: float, dur: float) -> PackedFloat32Array:
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var ph := 0.0
	for i in n:
		var t := float(i) / RATE
		var vib := sin(TAU * 4.6 * t) * 0.004
		ph += TAU * freq * (1.0 + vib) / RATE
		var s := sin(ph) + 0.18 * sin(2.0 * ph) + 0.08 * sin(3.0 * ph + 1.0)
		s += 0.25 * sin(ph * 1.5 + sin(t * 2.0))   # a soft fifth above
		var env := minf(t / 0.35, 1.0) * exp(-maxf(t - 0.35, 0.0) * 1.3)
		out[i] = s * env * 0.18
	return out


## Breathy whispering: noise through two drifting voice-like resonances,
## rising and falling like wind in grass.
func _whisper(dur: float) -> PackedFloat32Array:
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	# two resonant band-pass filters (state-variable)
	var lo1 := 0.0
	var bp1 := 0.0
	var lo2 := 0.0
	var bp2 := 0.0
	var hp_prev := 0.0
	for i in n:
		var t := float(i) / RATE
		var x := randf_range(-1.0, 1.0)
		var f1 := 700.0 + 350.0 * sin(t * 2.3) + 200.0 * sin(t * 5.1)
		var f2 := 2300.0 + 600.0 * sin(t * 1.7 + 1.0)
		var k1 := 2.0 * sin(PI * f1 / RATE)
		var k2 := 2.0 * sin(PI * f2 / RATE)
		lo1 += k1 * bp1
		var hi1 := x - lo1 - 0.25 * bp1
		bp1 += k1 * hi1
		lo2 += k2 * bp2
		var hi2 := x - lo2 - 0.2 * bp2
		bp2 += k2 * hi2
		# a little "sss" on top
		var hp := x - hp_prev
		hp_prev = x
		var swell := sin(PI * t / dur)
		swell = swell * swell * (0.7 + 0.3 * sin(t * 9.0) * sin(t * 3.3))
		out[i] = (bp1 * 0.5 + bp2 * 0.35 + hp * 0.06) * swell * 0.3
	return out


func _build_swamp_streams() -> void:
	var built := {}
	var violins := {}
	for f in [493.88, 554.37, 587.33, 659.25, 739.99, 783.99, 880.0, 523.25, 698.46]:
		violins[int(round(f))] = _violin(f)
	for i in 3:
		built["croak_%d" % i] = _wav(_croak(110.0 + i * 38.0, 0.32 + i * 0.06))
	# frogs that sing the swamp's notes (and a sour C natural in place of C#)
	for idx in [6, 8, 1, 2, 7, 4, 5, 0]:
		built["frog_%d" % idx] = _wav(_frog_note(PITCH[2][idx] * 0.5))
	built["bubble"] = _wav(_bubble(900.0, 0.12))
	built["gloop"] = _wav(_bubble(240.0, 0.35))
	built["splat"] = _wav(_splat())
	built["roar"] = _wav(_roar(2.2))
	built["roar_short"] = _wav(_roar(1.0))
	built["slam"] = _wav(_slam())
	built["snap"] = _wav(_snap())
	built["drip"] = _wav(_bubble(1500.0, 0.07))
	built["wisp"] = _wav(_arpeggio([1318.5, 1760.0, 2217.5], 0.07, 1.4))
	built["wisp_sad"] = _wav(_arpeggio([987.77, 1174.66, 1479.98], 0.12, 1.6))
	built["geyser"] = _wav(_geyser())
	built["freeze"] = _wav(_arpeggio([1975.5, 1479.98, 1174.66], 0.04, 0.9))
	built["shield"] = _wav(_arpeggio([739.99, 987.77, 1479.98], 0.05, 1.2))
	built["drum_lo"] = _wav(_drum(62.0, 0.5))
	built["drum_hi"] = _wav(_drum(130.0, 0.25))
	var buzz := _wav(_buzz(1.0))
	buzz.loop_mode = AudioStreamWAV.LOOP_FORWARD
	buzz.loop_begin = 0
	buzz.loop_end = RATE
	built["buzz"] = buzz
	var amb := _wav(_swamp_night(6.0))
	amb.loop_mode = AudioStreamWAV.LOOP_FORWARD
	amb.loop_begin = 0
	amb.loop_end = int(RATE * 6.0)
	built["swamp_loop"] = amb
	var sea := _wav(_ocean_deep(8.0))
	sea.loop_mode = AudioStreamWAV.LOOP_FORWARD
	sea.loop_begin = 0
	sea.loop_end = int(RATE * 8.0)
	built["ocean_loop"] = sea
	built["bubbles"] = _wav(_bubbles(0.9))
	built["whale"] = _wav(_whale(3.2))
	built["shimmer"] = _wav(_arpeggio([1760.0, 2217.46, 2637.02, 3322.44], 0.06, 1.6))
	built["stone_grind"] = _wav(_stone_grind(1.4))
	# the Hollowcap Grove's mushroom drums
	built["thrum"] = _wav(_thrum())
	built["tinkle"] = _wav(_bell(1975.5, 1.4))
	built["ember"] = _wav(_wood_knock())
	built["deepbell"] = _wav(_hollow_bell(196.0))
	built["crown"] = _wav(_crown_chord())
	built["grove_sour"] = _wav(_sour_thud())
	call_deferred("_on_swamp_built", built, violins)


func _on_swamp_built(built: Dictionary, violins: Dictionary) -> void:
	for k in violins.keys():
		_violin_by_freq[k] = violins[k]
	for k in built.keys():
		_streams[k] = built[k]
	streams_loaded.emit()


## A frog's croak: a buzzy low pulse train sweeping down through a throat formant.
func _croak(freq: float, dur: float) -> PackedFloat32Array:
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var ph := 0.0
	var bp := 0.0
	for i in n:
		var t := float(i) / RATE
		var f := freq * (1.15 - 0.3 * t / dur)
		ph += TAU * f / RATE
		var pulse := pow(maxf(sin(ph), 0.0), 6.0)
		var am := 0.5 + 0.5 * sin(TAU * 28.0 * t)
		bp += (pulse * am - bp) * 0.3
		out[i] = (bp * 1.6 + pulse * 0.4) * minf(t / 0.01, 1.0) * minf((dur - t) / 0.06, 1.0)
	return _normalize(out, 0.55)


## A frog that sings a pitch: a round "bloop" with a croaky edge.
func _frog_note(freq: float) -> PackedFloat32Array:
	var dur := 0.55
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var ph := 0.0
	for i in n:
		var t := float(i) / RATE
		var f := freq * (1.0 + 0.06 * exp(-t * 18.0))
		ph += TAU * f / RATE
		var s := sin(ph) + 0.35 * sin(2.0 * ph) + 0.18 * sin(3.0 * ph)
		s *= 0.85 + 0.15 * sin(TAU * 32.0 * t)
		out[i] = s * minf(t / 0.015, 1.0) * exp(-t * 4.2)
	return _normalize(out, 0.5)


func _bubble(freq: float, dur: float) -> PackedFloat32Array:
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var ph := 0.0
	for i in n:
		var t := float(i) / RATE
		ph += TAU * freq * (1.0 + 2.2 * t / dur) / RATE
		out[i] = sin(ph) * minf(t / 0.003, 1.0) * exp(-t / dur * 5.0)
	return _normalize(out, 0.4)


func _splat() -> PackedFloat32Array:
	var dur := 0.5
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		lp += (randf_range(-1.0, 1.0) - lp) * (0.25 * exp(-t * 6.0) + 0.03)
		var thump := sin(TAU * (70.0 - 40.0 * t) * t) * exp(-t * 12.0)
		out[i] = (lp * 1.4 * exp(-t * 7.0) + thump) * minf(t / 0.004, 1.0)
	return _normalize(out, 0.6)


## The Mirelord's roar: a ragged low growl rising and falling through a
## throaty formant, with wet gurgling noise.
func _roar(dur: float) -> PackedFloat32Array:
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var ph := 0.0
	var lp := 0.0
	var bp := 0.0
	for i in n:
		var t := float(i) / RATE
		var x := t / dur
		var f := 62.0 + 38.0 * sin(PI * x) + sin(TAU * 7.0 * t) * 6.0
		ph += TAU * f / RATE
		var saw := fmod(ph / TAU, 1.0) * 2.0 - 1.0
		lp += (saw - lp) * (0.08 + 0.12 * sin(PI * x))
		bp = bp * 0.9 + randf_range(-1.0, 1.0) * 0.1
		var gurgle := bp * (0.5 + 0.5 * sin(TAU * 17.0 * t))
		var env := minf(t / 0.15, 1.0) * minf((dur - t) / 0.4, 1.0)
		out[i] = (lp * 1.2 + gurgle * 0.9) * env
	return _normalize(out, 0.75)


func _slam() -> PackedFloat32Array:
	var dur := 1.6
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		var boom := sin(TAU * (48.0 - 20.0 * t) * t) * exp(-t * 3.2)
		lp += (randf_range(-1.0, 1.0) - lp) * (0.2 * exp(-t * 4.0) + 0.02)
		out[i] = (boom * 1.2 + lp * 1.1 * exp(-t * 2.5)) * minf(t / 0.003, 1.0)
	return _normalize(out, 0.8)


func _snap() -> PackedFloat32Array:
	var dur := 0.3
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / RATE
		var click := randf_range(-1.0, 1.0) * exp(-t * 90.0)
		var thump := sin(TAU * (150.0 - 200.0 * t) * t) * exp(-t * 18.0)
		out[i] = click * 0.9 + thump
	return _normalize(out, 0.6)


func _geyser() -> PackedFloat32Array:
	var dur := 1.4
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	var hp := 0.0
	for i in n:
		var t := float(i) / RATE
		var x := randf_range(-1.0, 1.0)
		lp += (x - lp) * 0.35
		hp = x - lp
		var gurg := sin(TAU * (90.0 + 30.0 * sin(TAU * 9.0 * t)) * t) * 0.4
		var env := minf(t / 0.05, 1.0) * exp(-t * 1.6)
		out[i] = (hp * 0.8 + gurg) * env
	return _normalize(out, 0.55)


func _drum(freq: float, dur: float) -> PackedFloat32Array:
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var ph := 0.0
	for i in n:
		var t := float(i) / RATE
		ph += TAU * freq * (1.0 + 1.5 * exp(-t * 30.0)) / RATE
		var skin := randf_range(-1.0, 1.0) * exp(-t * 60.0) * 0.4
		out[i] = (sin(ph) + skin) * exp(-t * 7.0 / dur)
	return _normalize(out, 0.7)


## A bloatfly's wings: a buzzy hum that loops (whole cycles in one second).
func _buzz(dur: float) -> PackedFloat32Array:
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / RATE
		var ph := TAU * 142.0 * t
		var saw := fmod(142.0 * t, 1.0) * 2.0 - 1.0
		out[i] = (saw * 0.6 + sin(ph * 2.0) * 0.3) * (0.7 + 0.3 * sin(TAU * 6.0 * t))
	return _normalize(out, 0.35)


## The swamp at dusk: crickets in pulses, a far-off frog chorus and the
## odd plop of water, all built to loop.
func _swamp_night(dur: float) -> PackedFloat32Array:
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		# two cricket choirs at whole-number pulse rates (so the loop is clean)
		var c1 := sin(TAU * 4300.0 * t) * pow(maxf(sin(TAU * 21.0 * t), 0.0), 3.0) * pow(maxf(sin(TAU * 1.0 * t), 0.0), 2.0)
		var c2 := sin(TAU * 5100.0 * t) * pow(maxf(sin(TAU * 17.0 * t + 1.0), 0.0), 3.0) * pow(maxf(sin(TAU * (1.0 / 3.0) * t + 2.0), 0.0), 2.0)
		# distant frogs: a soft throbbing hum
		var fr := sin(TAU * 180.0 * t) * pow(maxf(sin(TAU * 3.0 * t), 0.0), 8.0) * (0.5 + 0.5 * sin(TAU * (1.0 / 6.0) * t))
		lp += (randf_range(-1.0, 1.0) - lp) * 0.02
		out[i] = c1 * 0.08 + c2 * 0.06 + fr * 0.12 + lp * 0.25
	# drips here and there
	for k in 7:
		var at := int(randf_range(0.2, dur - 0.3) * RATE)
		var f := randf_range(1100.0, 1900.0)
		for j in int(RATE * 0.08):
			var tt := float(j) / RATE
			out[at + j] += sin(TAU * f * (1.0 + 2.0 * tt / 0.08) * tt) * exp(-tt * 60.0) * 0.04
	return _normalize(out, 0.45)


## The deep sea: a slow swell of filtered noise, a low hum, bubbles rising
## here and there and, far off, something enormous singing.
func _ocean_deep(dur: float) -> PackedFloat32Array:
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	var lp2 := 0.0
	for i in n:
		var t := float(i) / RATE
		lp += (randf_range(-1.0, 1.0) - lp) * 0.008
		lp2 += (lp - lp2) * 0.05
		var swell := 0.55 + 0.45 * sin(TAU * (1.0 / 8.0) * t)
		var hum := sin(TAU * 55.0 * t) * 0.05 + sin(TAU * 82.5 * t + 1.0) * 0.025
		out[i] = lp2 * 1.6 * swell + hum * (0.6 + 0.4 * swell)
	for k in 9:
		var at := int(randf_range(0.2, dur - 0.4) * RATE)
		var f := randf_range(500.0, 1100.0)
		for j in int(RATE * 0.05):
			var tt := float(j) / RATE
			out[at + j] += sin(TAU * f * (1.0 + 4.0 * tt / 0.05) * tt) * exp(-tt * 70.0) * 0.05
	return _normalize(out, 0.45)


func _bubbles(dur: float) -> PackedFloat32Array:
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	for k in 14:
		var at := int(randf_range(0.0, dur - 0.08) * RATE)
		var f := randf_range(600.0, 1500.0)
		for j in int(RATE * 0.06):
			var tt := float(j) / RATE
			if at + j < n:
				out[at + j] += sin(TAU * f * (1.0 + 3.0 * tt / 0.06) * tt) * exp(-tt * 55.0) * 0.3
	return _normalize(out, 0.6)


## A whale's long, falling moan (for the open water and the restoration).
func _whale(dur: float) -> PackedFloat32Array:
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var ph := 0.0
	for i in n:
		var t := float(i) / RATE
		var k := t / dur
		var f := lerpf(330.0, 180.0, k * k) * (1.0 + 0.03 * sin(TAU * 5.0 * t))
		ph += TAU * f / RATE
		var env := sin(PI * k) * (0.7 + 0.3 * sin(TAU * 0.7 * t))
		out[i] = (sin(ph) * 0.6 + sin(ph * 2.0) * 0.25 + sin(ph * 3.01) * 0.1) * env
	return _normalize(out, 0.5)


## Thrumcap: a deep membrane drum with a long resonant body.
func _thrum() -> PackedFloat32Array:
	var dur := 2.4
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var ph := 0.0
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		ph += TAU * 55.0 * (1.0 + 0.6 * exp(-t * 18.0)) / RATE
		lp += (randf_range(-1.0, 1.0) - lp) * 0.08
		var body := sin(ph) + sin(ph * 1.59) * 0.35 * exp(-t * 3.0) + sin(ph * 2.14) * 0.15 * exp(-t * 5.0)
		out[i] = (body * exp(-t * 1.9) + lp * exp(-t * 25.0) * 0.6) * minf(t / 0.004, 1.0)
	return _normalize(out, 0.85)


## Embercap: a sharp, dry wooden knock.
func _wood_knock() -> PackedFloat32Array:
	var dur := 0.35
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / RATE
		var click := randf_range(-1.0, 1.0) * exp(-t * 260.0)
		var wood := sin(TAU * 760.0 * t) * exp(-t * 32.0) + sin(TAU * 1830.0 * t) * 0.45 * exp(-t * 55.0) + sin(TAU * 410.0 * t) * 0.3 * exp(-t * 40.0)
		out[i] = (click * 0.7 + wood) * minf(t / 0.0008, 1.0)
	return _normalize(out, 0.75)


## Deepbell: a hollow, resonating tone, like a slit drum in a cave.
func _hollow_bell(freq: float) -> PackedFloat32Array:
	var dur := 2.6
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / RATE
		var s := sin(TAU * freq * t) + sin(TAU * freq * 1.004 * t) * 0.8
		s += sin(TAU * freq * 2.0 * t) * 0.35 * exp(-t * 2.5) + sin(TAU * freq * 2.98 * t) * 0.18 * exp(-t * 4.0)
		out[i] = s * exp(-t * 1.4) * minf(t / 0.008, 1.0)
	return _normalize(out, 0.7)


## Crowncap: a powerful harmonic swell (B minor with C# shining on top).
func _crown_chord() -> PackedFloat32Array:
	var dur := 5.0
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var freqs := [61.74, 123.47, 185.0, 246.94, 293.66, 369.99, 554.37, 1108.73]
	var amps := [0.8, 0.7, 0.5, 0.45, 0.35, 0.3, 0.32, 0.14]
	for i in n:
		var t := float(i) / RATE
		var s := 0.0
		for k in freqs.size():
			s += sin(TAU * float(freqs[k]) * t + k) * float(amps[k]) * (1.0 + 0.15 * sin(TAU * 0.7 * t + k))
		var env := smoothstep(0.0, 0.5, t) * exp(-maxf(t - 1.2, 0.0) * 0.9)
		out[i] = s * env
	return _normalize(out, 0.8)


## A wrong strike in the grove: a dull, sour thud.
func _sour_thud() -> PackedFloat32Array:
	var dur := 0.6
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / RATE
		var s := sin(TAU * 98.0 * t) + sin(TAU * 103.8 * t) + sin(TAU * 146.8 * t) * 0.6
		out[i] = s * exp(-t * 6.0) * minf(t / 0.003, 1.0)
	return _normalize(out, 0.6)


func _stone_grind(dur: float) -> PackedFloat32Array:
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		lp += (randf_range(-1.0, 1.0) - lp) * 0.06
		var env := smoothstep(0.0, 0.1, t) * smoothstep(dur, dur - 0.4, t)
		out[i] = (lp * (0.6 + 0.4 * sin(TAU * 13.0 * t)) + sin(TAU * 48.0 * t) * 0.2) * env
	return _normalize(out, 0.55)


# ================================================================ the ocean score
# A major. Slow pads drift from chord to chord (A - F#m - D - E), the harp lets
# fall glassy arpeggios like light through water, high bells shimmer, and
# now and then a whale sings far away. Until G# is found the E chord's G# is a
# hollow G natural; once restored the sea's song brightens and quickens.

const OC_CHORDS := [
	[110.0, 138.59, 164.81, 220.0],    # A
	[92.5, 138.59, 185.0, 220.0],      # F#m
	[73.42, 146.83, 185.0, 220.0],     # D
	[82.41, 123.47, 164.81, 207.65],   # E  (G#3 = 207.65)
]
const OC_BRIGHT := [
	[110.0, 138.59, 164.81, 220.0],    # A
	[82.41, 123.47, 164.81, 207.65],   # E
	[92.5, 138.59, 185.0, 220.0],      # F#m
	[73.42, 146.83, 185.0, 220.0],     # D
]
var _whale_t := 25.0
var _bell_t := 6.0


func _ocean_seq(delta: float) -> void:
	_music_gain = lerpf(_music_gain, _music_target_gain, clampf(delta * 1.5, 0.0, 1.0))
	if _pad_tones.is_empty() or _harp_by_freq.is_empty():
		return
	var bright := _music_mode == "ocean_restored"
	var chords: Array = OC_BRIGHT if bright else OC_CHORDS
	var secs := 8.0 if bright else 11.0
	if not _hl_started:
		_hl_started = true
		_chord_t = 0.0
		_chord_index = 0
		_ocean_chord()
	_chord_t += delta
	if _chord_t >= secs:
		_chord_t -= secs
		_chord_index = (_chord_index + 1) % chords.size()
		_ocean_chord()
	_update_pads(delta)
	var chord: Array = chords[_chord_index]
	var sharp := GameState.has_note(9)
	# glassy harp arpeggios rising and falling, like light through water
	_arp_t -= delta
	if _arp_t <= 0.0:
		if _arp_left <= 0:
			_arp_left = randi_range(5, 8)
			_arp_step = 0
			_arp_t = randf_range(2.0, 4.5) * (0.6 if bright else 1.0)
		else:
			_arp_left -= 1
			_arp_t = randf_range(0.28, 0.38)
			var tones := [chord[1] * 2.0, chord[2] * 2.0, chord[3] * 2.0, chord[1] * 4.0, chord[2] * 4.0, chord[3] * 2.0]
			var f2: float = tones[_arp_step % tones.size()]
			_arp_step += 1
			if not sharp and absf(f2 / 415.3 - 1.0) < 0.01:
				f2 = 392.0
			_harp_music(f2, -18.0 - float(_arp_step) * 0.4)
	# high bells shimmering now and then
	_bell_t -= delta
	if _bell_t <= 0.0:
		_bell_t = randf_range(7.0, 13.0) * (0.6 if bright else 1.0)
		if _streams.has("chime_%d" % (randi() % 7)):
			_music_note(_streams["chime_%d" % (randi() % 7)], -24.0, randf_range(0.98, 1.02) * 1.122)
	# far off, a whale sings
	_whale_t -= delta
	if _whale_t <= 0.0:
		_whale_t = randf_range(28.0, 45.0)
		if _streams.has("whale"):
			_music_note(_streams["whale"], -16.0, randf_range(0.8, 1.05))


func _ocean_chord() -> void:
	var sharp := GameState.has_note(9)
	var bright := _music_mode == "ocean_restored"
	var chord: Array = (OC_BRIGHT if bright else OC_CHORDS)[_chord_index]
	for v in _pad_voices:
		v[2] = true
	for vi in 4:
		var f: float = chord[vi]
		if not sharp and absf(f - 207.65) < 0.5:
			f = 196.0   # the hollow G natural where G# belongs
		var target := -15.0 if vi == 0 else -18.0
		_add_pad_voice(f, 0.5 if vi == 0 else 1.0, target)
		if vi >= 2:
			_add_pad_voice(f, 2.0, target - (5.0 if bright else 9.0))
	_harp_music(chord[0] * 2.0, -16.0)


# ================================================================ the swamp score
# B minor. Pads swell from chord to chord (Bm - G - Em - F#), low harp plucks
# fall through each chord, and now and then a lonely violin phrase sings
# over it. Until C# is found, the F# chord's C# is a sour C natural. The
# boss mode drives it with drums and a running ostinato; once restored the
# swamp's song warms to D major.

const SW_CHORDS := [
	[123.47, 146.83, 185.0, 246.94],   # Bm
	[98.0, 146.83, 196.0, 246.94],     # G
	[82.41, 164.81, 196.0, 246.94],    # Em
	[92.5, 116.54, 138.59, 185.0],     # F#  (C#3 = 138.59)
]
const SW_BRIGHT := [
	[146.83, 146.83, 185.0, 220.0],    # D
	[110.0, 138.59, 164.81, 220.0],    # A
	[123.47, 146.83, 185.0, 246.94],   # Bm
	[98.0, 146.83, 196.0, 246.94],     # G
]
const SW_MELODY := [493.88, 554.37, 587.33, 659.25, 739.99, 783.99, 880.0]
var _drum_t := 0.0
var _drum_step := 0
var _vphrase: Array = []
var _vphrase_t := 0.0
var _vnext := 14.0


func _sw_chords() -> Array:
	return SW_BRIGHT if _music_mode == "swamp_restored" else SW_CHORDS


func _swamp_seq(delta: float) -> void:
	_music_gain = lerpf(_music_gain, _music_target_gain, clampf(delta * 1.5, 0.0, 1.0))
	if _pad_tones.is_empty() or _harp_by_freq.is_empty():
		return
	var boss := _music_mode == "swamp_boss"
	var secs := 6.0 if boss else 10.0
	var chords := _sw_chords()
	if not _hl_started:
		_hl_started = true
		_chord_t = 0.0
		_chord_index = 0
		_swamp_chord()
	_chord_t += delta
	if _chord_t >= secs:
		_chord_t -= secs
		_chord_index = (_chord_index + 1) % chords.size()
		_swamp_chord()
	_update_pads(delta)
	var chord: Array = chords[_chord_index]
	var sharp := GameState.has_note(8)
	# low plucks falling through the chord (a running ostinato in the fight)
	_arp_t -= delta
	if _arp_t <= 0.0:
		if boss:
			_arp_t = 0.125
			var pat := [0, 2, 1, 3, 2, 1, 3, 2]
			var k: int = pat[_arp_step % pat.size()]
			_arp_step += 1
			var f: float = chord[k] * 2.0
			if not sharp and absf(f / 277.18 - 1.0) < 0.01:
				f = 261.63
			_harp_music(f, -15.0 if _arp_step % 4 == 1 else -19.0)
		elif _arp_left <= 0:
			_arp_left = randi_range(4, 7)
			_arp_step = 0
			_arp_t = randf_range(2.5, 5.0)
		else:
			_arp_left -= 1
			_arp_t = randf_range(0.42, 0.6)
			var tones := [chord[3] * 2.0, chord[2] * 2.0, chord[1] * 2.0, chord[3], chord[2]]
			var f2: float = tones[_arp_step % tones.size()]
			_arp_step += 1
			if not sharp and absf(f2 / 277.18 - 1.0) < 0.01:
				f2 = 261.63
			_harp_music(f2, -16.0 - float(_arp_step) * 0.5)
	# the fight's drums: a heavy heartbeat with a rattle
	if boss and _streams.has("drum_lo"):
		_drum_t -= delta
		if _drum_t <= 0.0:
			_drum_t = 0.25
			var pattern := [1, 0, 0, 2, 1, 0, 2, 2, 1, 0, 0, 2, 1, 2, 1, 2]
			var hit: int = pattern[_drum_step % pattern.size()]
			_drum_step += 1
			if hit == 1:
				_music_note(_streams["drum_lo"], -8.0, 1.0)
			elif hit == 2:
				_music_note(_streams["drum_hi"], -15.0, randf_range(0.95, 1.05))
	# a lonely violin phrase now and then (often, once the swamp is healed)
	if _violin_by_freq.is_empty() or boss:
		return
	if _vphrase.is_empty():
		_vnext -= delta
		if _vnext <= 0.0:
			_vnext = randf_range(14.0, 22.0) * (0.45 if _music_mode == "swamp_restored" else 1.0)
			var start := randi_range(0, 3)
			var dir := -1 if randf() < 0.6 else 1
			for k in randi_range(3, 5):
				_vphrase.append(SW_MELODY[clampi(start + 2 + dir * k + (randi() % 2), 0, SW_MELODY.size() - 1)])
			_vphrase_t = 0.0
	else:
		_vphrase_t -= delta
		if _vphrase_t <= 0.0:
			var f3: float = _vphrase.pop_front()
			if not sharp and absf(f3 - 554.37) < 1.0:
				f3 = 523.25
			_vphrase_t = randf_range(0.9, 1.4)
			var st := _stream_for(_violin_by_freq, f3)
			if st != null:
				_violin_music(st, f3 / float(_nearest_key(_violin_by_freq, f3)), _vphrase_t * 0.95)


## A violin note in the score: the looping stream, faded out after `hold`.
func _violin_music(st: AudioStream, pitch: float, hold: float) -> void:
	var p := AudioStreamPlayer.new()
	p.bus = "Music"
	p.stream = st
	p.pitch_scale = pitch
	p.volume_db = -60.0
	add_child(p)
	p.play()
	var vol := -20.0 + linear_to_db(maxf(_music_gain, 0.001))
	var tw := p.create_tween()
	tw.tween_property(p, "volume_db", vol, 0.25)
	tw.tween_interval(maxf(hold - 0.25, 0.1))
	tw.tween_property(p, "volume_db", -60.0, 0.6)
	tw.tween_callback(p.queue_free)


func _swamp_chord() -> void:
	var sharp := GameState.has_note(8)
	var chord: Array = _sw_chords()[_chord_index]
	for v in _pad_voices:
		v[2] = true
	var bright := _music_mode == "swamp_restored"
	for vi in 4:
		var f: float = chord[vi]
		if not sharp and absf(f - 138.59) < 0.5:
			f = 130.81   # the sour C natural where C# belongs
		var target := -14.0 if vi == 0 else -17.5
		_add_pad_voice(f, 0.5 if vi == 0 else 1.0, target)
		if vi >= 2:
			_add_pad_voice(f, 2.0, target - (6.0 if bright else 10.0))
	_harp_music(chord[0], -15.0)
