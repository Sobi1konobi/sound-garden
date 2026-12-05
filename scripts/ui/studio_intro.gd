extends Control
## The Castle Keep Studios ident, played once when the game launches.
##
##   Night falls in: a deep blue sky, faint stars.
##   A golden pen draws a castle keep, tower by tower, as a harp climbs.
##   The silhouette fills in, the keep's window lights with a bell, and a
##   banner unfurls from the high turret.
##   "CASTLE KEEP" rises in letter by letter, "STUDIOS" opens out beneath
##   it between two lines, and a band of light sweeps across the name while
##   little golden notes drift up out of the window.
##   Everything fades to black. Any key or click skips it.

signal finished

const UI := preload("res://scripts/ui/ui_theme.gd")
const GOLD := Color(1.0, 0.82, 0.48)
const GOLD_HOT := Color(1.0, 0.93, 0.72)
const NIGHT_TOP := Color(0.02, 0.03, 0.07)
const NIGHT_LOW := Color(0.07, 0.07, 0.13)
const LENGTH := 7.2

var _t := -0.4
var _ending := false
var _done := false
var _shapes: Array = []          # [PackedVector2Array outline (closed), start time, draw time]
var _stars: Array = []
var _motes: Array = []
var _notes: Array = []
var _letters: Array[Label] = []
var _studios: Label
var _line_l: ColorRect
var _line_r: ColorRect
var _word_box: Control
var _sting: AudioStreamPlayer
var _sting_task := -1
var _sting_stream: AudioStreamWAV
var _rng := RandomNumberGenerator.new()
var _fade := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.seed = 1717
	_build_castle()
	for i in 140:
		_stars.append([Vector2(_rng.randf(), _rng.randf() * 0.75), _rng.randf_range(0.6, 1.8), _rng.randf() * TAU, _rng.randf_range(0.15, 0.7)])
	# the name, letter by letter, so each can rise in and catch the light
	_word_box = Control.new()
	_word_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_word_box)
	var word := "CASTLE KEEP"
	for ch in word:
		var l := UI.label(ch, 78, UI.bold(), GOLD_HOT)
		l.add_theme_constant_override("outline_size", 0)
		l.modulate.a = 0.0
		_word_box.add_child(l)
		_letters.append(l)
	_studios = UI.label("S T U D I O S", 26, UI.regular(), GOLD)
	_studios.modulate.a = 0.0
	_word_box.add_child(_studios)
	_line_l = ColorRect.new()
	_line_l.color = GOLD
	_line_r = ColorRect.new()
	_line_r.color = GOLD
	_word_box.add_child(_line_l)
	_word_box.add_child(_line_r)
	_sting = AudioStreamPlayer.new()
	_sting.bus = "SFX"
	_sting.volume_db = -2.0
	add_child(_sting)
	_sting_task = WorkerThreadPool.add_task(func() -> void: _sting_stream = Audio.studio_sting())
	resized.connect(_layout)
	_layout.call_deferred()


func _layout() -> void:
	var sc := size.y / 900.0
	var x := 0.0
	var widths: Array[float] = []
	for l in _letters:
		l.add_theme_font_size_override("font_size", int(78 * sc))
		var w := l.get_minimum_size().x + (14.0 if l.text != " " else 22.0) * sc
		widths.append(w)
		x += w
	var start := size.x * 0.5 - x * 0.5
	var y := size.y * 0.66
	for i in _letters.size():
		_letters[i].position = Vector2(start, y)
		_letters[i].set_meta("home_y", y)
		start += widths[i]
	_studios.add_theme_font_size_override("font_size", int(26 * sc))
	var sw := _studios.get_minimum_size().x
	_studios.position = Vector2(size.x * 0.5 - sw * 0.5, y + 104.0 * sc)
	_studios.set_meta("w", sw)
	for r in [_line_l, _line_r]:
		r.size = Vector2(0, 2.0 * sc)
		r.position.y = _studios.position.y + _studios.get_minimum_size().y * 0.5


# ================================================================ the castle

## Builds the keep as closed outlines, in units where the castle is about
## 520 wide; y goes up (negative). Each piece starts drawing in turn.
func _build_castle() -> void:
	var timing := 0.5
	# ground line first, sweeping out from the centre
	_add([Vector2(-300, 0), Vector2(300, 0)], timing, 0.6, false)
	# the two outer towers with pointed roofs
	for side: float in [-1.0, 1.0]:
		var x0 := side * 205.0
		var x1 := side * 140.0
		var tower := [Vector2(x0, 0), Vector2(x0, -175), Vector2(x0 - side * 10, -175),
			Vector2((x0 + x1) * 0.5, -262), Vector2(x1 + side * 10, -175), Vector2(x1, -175), Vector2(x1, 0)]
		_add(tower, timing + 0.15, 0.75, true)
		_add([Vector2((x0 + x1) * 0.5, -262), Vector2((x0 + x1) * 0.5, -292)], timing + 0.8, 0.2, false)
		# arrow-slit windows
		var cx := (x0 + x1) * 0.5
		_add([Vector2(cx - 4, -90), Vector2(cx - 4, -118), Vector2(cx + 4, -118), Vector2(cx + 4, -90)], timing + 0.85, 0.25, true)
	# curtain walls with battlements
	for side: float in [-1.0, 1.0]:
		_add(_crenel(Vector2(side * 140.0, 0), Vector2(side * 72.0, 0), -112.0, side), timing + 0.55, 0.6, true)
	# the great keep, battlemented
	_add(_crenel(Vector2(-72, 0), Vector2(72, 0), -222.0, 1.0), timing + 0.9, 0.8, true)
	# the high turret on the keep, its roof, and the banner pole
	_add([Vector2(-24, -222), Vector2(-24, -276), Vector2(-32, -276), Vector2(0, -336), Vector2(32, -276), Vector2(24, -276), Vector2(24, -222)], timing + 1.35, 0.55, true)
	_add([Vector2(0, -336), Vector2(0, -382)], timing + 1.75, 0.25, false)
	# the gate: an arch
	var gate: Array = [Vector2(-28, 0), Vector2(-28, -52)]
	for k in 13:
		var a := PI - float(k) / 12.0 * PI
		gate.append(Vector2(cos(a) * 28.0, -52.0 - sin(a) * 28.0))
	gate.append(Vector2(28, 0))
	_add(gate, timing + 1.3, 0.5, false)
	# the keep's window (it will light up)
	var win: Array = [Vector2(-11, -132), Vector2(-11, -158)]
	for k in 9:
		var a2 := PI - float(k) / 8.0 * PI
		win.append(Vector2(cos(a2) * 11.0, -158.0 - sin(a2) * 11.0))
	win.append(Vector2(11, -132))
	_add(win, timing + 1.6, 0.35, true)


func _crenel(a: Vector2, b: Vector2, top: float, side: float) -> Array:
	var pts: Array = [a, Vector2(a.x, top)]
	var dirx := signf(b.x - a.x)
	var w := absf(b.x - a.x)
	var n := int(w / 18.0)
	var step := w / n
	for k in n:
		var x := a.x + dirx * k * step
		var up := k % 2 == 0
		var y := top - (16.0 if up else 0.0)
		pts.append(Vector2(x, y))
		pts.append(Vector2(x + dirx * step, y))
	pts.append(Vector2(b.x, top))
	pts.append(b)
	return pts


func _add(pts: Array, start: float, time: float, closed: bool) -> void:
	var p := PackedVector2Array()
	for v in pts:
		p.append(v)
	_shapes.append([p, start, time, closed])


func _castle_xf() -> Transform2D:
	var sc := size.y / 900.0 * 0.95
	return Transform2D(0.0, Vector2(sc, sc), 0.0, Vector2(size.x * 0.5, size.y * 0.58))


# ================================================================ the show

func _gui_input(event: InputEvent) -> void:
	if (event is InputEventMouseButton and event.pressed):
		skip()


func _unhandled_input(event: InputEvent) -> void:
	if (event is InputEventKey and event.pressed) or (event is InputEventJoypadButton and event.pressed):
		skip()


func skip() -> void:
	if _ending:
		return
	_ending = true
	var tw := create_tween()
	tw.tween_property(self, "_fade", 1.0, 0.45)
	tw.tween_callback(_finish)


func _finish() -> void:
	if _done:
		return
	_done = true
	var tw := create_tween()
	tw.tween_property(_sting, "volume_db", -40.0, 0.6)
	finished.emit()


func _process(delta: float) -> void:
	# wait (briefly) for the sting to be ready so sound and picture start together
	if _t < 0.0:
		if _sting_task >= 0 and WorkerThreadPool.is_task_completed(_sting_task):
			WorkerThreadPool.wait_for_task_completion(_sting_task)
			_sting_task = -1
			if _sting_stream != null:
				_sting.stream = _sting_stream
				_sting.play()
			_t = 0.0
		elif _t > -0.05 and _sting_task >= 0:
			_t = -0.05      # hold until it's ready
			_hold += delta
			if _hold > 2.5:
				_t = 0.0
			queue_redraw()
			return
	_t += delta
	if not _ending and _t > LENGTH - 1.0:
		_ending = true
		var tw := create_tween()
		tw.tween_property(self, "_fade", 1.0, 1.0)
		tw.tween_callback(_finish)
	_animate_words()
	# motes and notes drift up from the window once it is lit
	if _t > 2.7 and _t < 5.8:
		if _rng.randf() < delta * 22.0:
			_motes.append([Vector2(_rng.randf_range(-260, 260), _rng.randf_range(-30, 0)), Vector2(_rng.randf_range(-6, 6), _rng.randf_range(-40, -18)), 0.0, _rng.randf_range(1.6, 3.2)])
		if _rng.randf() < delta * 2.6:
			_notes.append([Vector2(_rng.randf_range(-8, 8), -150), Vector2(_rng.randf_range(-30, 30), _rng.randf_range(-55, -35)), 0.0, _rng.randf_range(2.0, 3.0), _rng.randf() < 0.4])
	for m in _motes:
		m[0] += m[1] * delta
		m[2] += delta
	for n in _notes:
		n[0] += n[1] * delta + Vector2(sin(n[2] * 2.0) * 10.0 * delta, 0)
		n[2] += delta
	_motes = _motes.filter(func(m): return m[2] < m[3])
	_notes = _notes.filter(func(n): return n[2] < n[3])
	queue_redraw()


var _hold := 0.0


func _animate_words() -> void:
	var sc := size.y / 900.0
	for i in _letters.size():
		var l := _letters[i]
		var k := clampf((_t - 2.9 - i * 0.07) / 0.55, 0.0, 1.0)
		var e := 1.0 - pow(1.0 - k, 3.0)
		l.modulate.a = e
		l.position.y = float(l.get_meta("home_y", 0.0)) + (1.0 - e) * 26.0 * sc
		# the sweep of light across the name
		var band := (_t - 4.1) * 1.1 - float(i) / _letters.size()
		var shine := exp(-band * band * 40.0)
		l.modulate = Color(1.0 + shine * 0.6, 1.0 + shine * 0.5, 1.0 + shine * 0.3, e)
	var ks := clampf((_t - 3.7) / 0.8, 0.0, 1.0)
	_studios.modulate.a = ks
	var half: float = _studios.get_meta("w", 200.0) * 0.5
	var reach := (1.0 - pow(1.0 - clampf((_t - 3.6) / 1.0, 0.0, 1.0), 3.0)) * 150.0 * sc
	var gap := 22.0 * sc
	_line_l.size.x = reach
	_line_l.position.x = size.x * 0.5 - half - gap - reach
	_line_r.size.x = reach
	_line_r.position.x = size.x * 0.5 + half + gap
	_line_l.modulate.a = ks * 0.8
	_line_r.modulate.a = ks * 0.8
	_word_box.modulate.a = 1.0 - _fade


func _draw() -> void:
	var w := size.x
	var h := size.y
	var dawn := clampf(_t / 1.2, 0.0, 1.0) * (1.0 - _fade)
	# the sky: black to a deep night gradient, a soft glow behind the keep
	draw_rect(Rect2(Vector2.ZERO, size), Color.BLACK)
	var top := NIGHT_TOP * dawn
	var low := NIGHT_LOW * dawn
	var cols := PackedColorArray([Color(top, 1), Color(top, 1), Color(low, 1), Color(low, 1)])
	draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, h), Vector2(0, h)]), cols)
	var xf := _castle_xf()
	var glow_k := clampf((_t - 2.4) / 1.4, 0.0, 1.0) * (1.0 - _fade)
	for r in 8:
		var rad := (420.0 - r * 45.0) * xf.get_scale().x
		draw_circle(xf * Vector2(0, -170), rad, Color(0.35, 0.26, 0.14, 0.035 * glow_k))
	# stars twinkling in
	for s in _stars:
		var p: Vector2 = s[0]
		var tw := 0.6 + 0.4 * sin(_t * 2.0 + s[2])
		var a: float = float(s[3]) * tw * dawn
		draw_circle(Vector2(p.x * w, p.y * h), s[1] * (h / 900.0), Color(1.0, 0.95, 0.85, a))
	draw_set_transform_matrix(xf)
	# the silhouette fills in once the strokes are done
	var fill := clampf((_t - 2.3) / 0.9, 0.0, 1.0) * (1.0 - _fade)
	if fill > 0.0:
		for sh in _shapes:
			if sh[3] and (sh[0] as PackedVector2Array).size() > 3:
				draw_colored_polygon(sh[0], Color(0.05, 0.045, 0.06, fill * 0.95))
	# the golden strokes, drawn in with a glowing pen-tip
	for sh in _shapes:
		var pts: PackedVector2Array = sh[0]
		var k := clampf((_t - float(sh[1])) / float(sh[2]), 0.0, 1.0)
		if k <= 0.0:
			continue
		var e := 1.0 - pow(1.0 - k, 2.0)
		var path := _partial(pts, e, sh[3])
		if path.size() < 2:
			continue
		var a := 1.0 - _fade
		draw_polyline(path, Color(GOLD.r, GOLD.g, GOLD.b, 0.18 * a), 9.0, true)
		draw_polyline(path, Color(GOLD.r, GOLD.g, GOLD.b, 0.9 * a), 2.4, true)
		if k < 1.0:
			var tip := path[path.size() - 1]
			draw_circle(tip, 9.0, Color(1, 0.9, 0.6, 0.25 * a))
			draw_circle(tip, 3.5, Color(1, 0.97, 0.85, 0.95 * a))
	# the window lights
	var lit := clampf((_t - 2.55) / 0.5, 0.0, 1.0) * (1.0 - _fade)
	if lit > 0.0:
		for r in 6:
			draw_circle(Vector2(0, -150), 40.0 - r * 6.0, Color(1.0, 0.75, 0.35, 0.06 * lit))
		draw_colored_polygon(_shapes[_shapes.size() - 1][0], Color(1.0, 0.8, 0.45, 0.95 * lit))
		# a pool of light on the ground through the gate
		draw_colored_polygon(PackedVector2Array([Vector2(-22, 0), Vector2(22, 0), Vector2(60, 26), Vector2(-60, 26)]), Color(1.0, 0.75, 0.4, 0.12 * lit))
	# the banner unfurls and ripples
	var unfurl := clampf((_t - 2.5) / 0.9, 0.0, 1.0) * (1.0 - _fade)
	if unfurl > 0.0:
		var flag := PackedVector2Array()
		var segs := 12
		var length := 70.0 * unfurl
		for k in segs + 1:
			var u := float(k) / segs
			flag.append(Vector2(u * length, -380.0 + sin(u * 5.0 - _t * 5.0) * 5.0 * u))
		for k in range(segs, -1, -1):
			var u2 := float(k) / segs
			var tail := 1.0 - u2 * 0.35
			flag.append(Vector2(u2 * length, -380.0 + 30.0 * tail + sin(u2 * 5.0 - _t * 5.0) * 5.0 * u2))
		draw_colored_polygon(flag, Color(0.62, 0.12, 0.16, unfurl))
		draw_polyline(flag, Color(GOLD.r, GOLD.g, GOLD.b, unfurl * 0.9), 1.6, true)
	# motes of light and little notes drifting up
	for m in _motes:
		var life: float = float(m[2]) / float(m[3])
		var a2 := sin(life * PI) * (1.0 - _fade)
		draw_circle(m[0], 2.2, Color(1.0, 0.85, 0.5, 0.7 * a2))
	for n in _notes:
		var life2: float = float(n[2]) / float(n[3])
		var a3 := sin(life2 * PI) * (1.0 - _fade)
		_draw_note(n[0], 7.0, Color(1.0, 0.86, 0.55, a3), n[4])
	draw_set_transform_matrix(Transform2D.IDENTITY)
	# final fade
	if _fade > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, _fade * 0.0))


func _draw_note(p: Vector2, s: float, c: Color, double: bool) -> void:
	draw_circle(p, s * 0.6, c)
	draw_line(p + Vector2(s * 0.55, 0), p + Vector2(s * 0.55, -s * 3.0), c, 1.6, true)
	if double:
		draw_circle(p + Vector2(s * 1.8, -s * 0.4), s * 0.6, c)
		draw_line(p + Vector2(s * 2.35, -s * 0.4), p + Vector2(s * 2.35, -s * 3.4), c, 1.6, true)
		draw_line(p + Vector2(s * 0.55, -s * 3.0), p + Vector2(s * 2.35, -s * 3.4), c, 2.2, true)
	else:
		draw_line(p + Vector2(s * 0.55, -s * 3.0), p + Vector2(s * 1.3, -s * 2.1), c, 1.6, true)


## The first `k` (0..1) of a polyline's length.
func _partial(pts: PackedVector2Array, k: float, closed: bool) -> PackedVector2Array:
	var all := pts.duplicate()
	if closed and all.size() > 2:
		pass
	var total := 0.0
	for i in all.size() - 1:
		total += all[i].distance_to(all[i + 1])
	var want := total * k
	var out := PackedVector2Array([all[0]])
	var acc := 0.0
	for i in all.size() - 1:
		var seg := all[i].distance_to(all[i + 1])
		if acc + seg >= want:
			out.append(all[i].lerp(all[i + 1], (want - acc) / maxf(seg, 0.001)))
			return out
		acc += seg
		out.append(all[i + 1])
	return out
