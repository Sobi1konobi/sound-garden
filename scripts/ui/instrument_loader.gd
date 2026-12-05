extends Control
## The loading animation: one of five instruments drawn in gold line art on
## the black loading screen, playing itself. It starts on a random one and
## every few seconds hands over to another at random. Loading fills it with
## light from the bottom up, and notes float off it as it plays.
##   flute    the holes puff notes in turn
##   harp     its strings are plucked one after another and shimmer
##   violin   the bow saws back and forth across the strings
##   lyre     the Sky Lyre's strings ring in a little arpeggio
##   shell    a sea-shell horn sends out rings of sound

const GOLD := Color(1.0, 0.86, 0.55)
const NAMES := ["flute", "harp", "violin", "lyre", "shell"]
const HOLD := 2.8          # seconds on each instrument
const FADE := 0.6

var progress := 0.0
var _shown := 0.0
var _t := 0.0
var _cur := 0
var _prev := -1
var _swap_t := 0.0
var _notes: Array = []     # [pos, vel, age, life, size]
var _emit := 0.0


func _ready() -> void:
	custom_minimum_size = Vector2(380, 300)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cur = randi() % NAMES.size()


func _process(delta: float) -> void:
	_t += delta
	_shown = move_toward(_shown, progress, delta * 1.5)
	_swap_t += delta
	if _swap_t > HOLD:
		_swap_t = 0.0
		_prev = _cur
		var next := randi() % (NAMES.size() - 1)
		_cur = next if next < _cur else next + 1
	# notes drifting up off the instrument
	_emit -= delta
	if _emit <= 0.0:
		_emit = 0.32
		var from := _note_origin(_cur)
		_notes.append([from, Vector2(randf_range(-14.0, 14.0), randf_range(-46.0, -30.0)), 0.0, randf_range(1.6, 2.4), randf_range(0.8, 1.15)])
	for n in _notes:
		n[2] += delta
		n[0] += (n[1] as Vector2) * delta + Vector2(sin(_t * 3.0 + float(n[3]) * 5.0) * 8.0 * delta, 0)
	_notes = _notes.filter(func(n): return float(n[2]) < float(n[3]))
	queue_redraw()


func _draw() -> void:
	var c := size * 0.5
	var s := minf(size.x / 380.0, size.y / 300.0)
	var fade := clampf(_swap_t / FADE, 0.0, 1.0)
	if _prev >= 0 and fade < 1.0:
		_draw_instrument(_prev, c, s, 1.0 - fade)
	_draw_instrument(_cur, c, s, fade if _prev >= 0 else 1.0)
	for n in _notes:
		var a := 1.0 - float(n[2]) / float(n[3])
		_draw_note(c + (n[0] as Vector2) * s, 9.0 * s * float(n[4]), Color(GOLD.r, GOLD.g, GOLD.b, a * 0.9))


# ---------------------------------------------------------------- drawing

## Draws a stroke lit up to the fill line (screen y), dim above it.
func _stroke(pts: PackedVector2Array, c: Vector2, s: float, alpha: float, width: float = 2.4, closed: bool = false) -> void:
	if pts.size() < 2:
		return
	var fill_y := c.y + (120.0 - 250.0 * _shown) * s
	var out := PackedVector2Array()
	var cols := PackedColorArray()
	var list := pts
	if closed:
		list = pts.duplicate()
		list.append(pts[0])
	for p in list:
		var q := c + p * s
		out.append(q)
		var lit := clampf((q.y - fill_y) / (10.0 * s) + 0.5, 0.0, 1.0)
		var col := GOLD.lerp(Color(1.0, 0.97, 0.85), lit * 0.35)
		col.a = alpha * lerpf(0.28, 1.0, lit)
		cols.append(col)
	draw_polyline_colors(out, cols, width * s, true)


func _arc(cx: float, cy: float, rx: float, ry: float, a0: float, a1: float, n: int = 24) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n + 1:
		var a := lerpf(a0, a1, float(i) / n)
		pts.append(Vector2(cx + cos(a) * rx, cy + sin(a) * ry))
	return pts


## A string between two points, vibrating with `amp` (in pixels).
func _string(a: Vector2, b: Vector2, amp: float, freq: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var d := b - a
	var nrm := Vector2(-d.y, d.x).normalized()
	for i in 17:
		var t := float(i) / 16.0
		pts.append(a + d * t + nrm * sin(t * PI) * amp * sin(_t * freq))
	return pts


func _draw_note(p: Vector2, r: float, col: Color) -> void:
	var head := PackedVector2Array()
	for i in 14:
		var a := float(i) / 14.0 * TAU
		var v := Vector2(cos(a) * r, sin(a) * r * 0.72).rotated(-0.45)
		head.append(p + v)
	draw_colored_polygon(head, col)
	var top := p + Vector2(r * 0.9, -r * 3.4)
	draw_line(p + Vector2(r * 0.9, -r * 0.2), top, col, maxf(r * 0.22, 1.2), true)
	draw_line(top, top + Vector2(r * 1.2, r * 1.1), col, maxf(r * 0.22, 1.2), true)


func _note_origin(i: int) -> Vector2:
	match NAMES[i]:
		"flute":
			var k := int(_t * 4.0) % 6
			return Vector2(-70.0 + k * 30.0, -10.0 + k * -9.0)
		"harp":
			return Vector2(randf_range(-40.0, 50.0), -40.0)
		"violin":
			return Vector2(randf_range(-20.0, 20.0), -30.0)
		"lyre":
			return Vector2(randf_range(-25.0, 25.0), -50.0)
		_:
			return Vector2(80.0, -20.0)


func _draw_instrument(i: int, c: Vector2, s: float, a: float) -> void:
	match NAMES[i]:
		"flute":
			_flute(c, s, a)
		"harp":
			_harp(c, s, a)
		"violin":
			_violin(c, s, a)
		"lyre":
			_lyre(c, s, a)
		_:
			_shell(c, s, a)


func _flute(c: Vector2, s: float, a: float) -> void:
	# a long tube lying on a slant, its holes breathing light in turn
	var ang := -0.3
	var dir := Vector2(cos(ang), sin(ang))
	var nrm := Vector2(-dir.y, dir.x)
	var p0 := Vector2(-150, 46)
	var p1 := p0 + dir * 320.0
	_stroke(PackedVector2Array([p0 + nrm * 11.0, p1 + nrm * 11.0]), c, s, a)
	_stroke(PackedVector2Array([p0 - nrm * 11.0, p1 - nrm * 11.0]), c, s, a)
	_stroke(_arc(p0.x, p0.y, 6.0, 11.0, PI * 0.5 + ang, PI * 1.5 + ang, 10), c, s, a)
	_stroke(PackedVector2Array([p1 + nrm * 11.0, p1 - nrm * 11.0]), c, s, a)
	# the joints and the mouth hole
	for f in [0.22, 0.62]:
		var jp := p0 + dir * 320.0 * float(f)
		_stroke(PackedVector2Array([jp + nrm * 13.0, jp - nrm * 13.0]), c, s, a, 3.2)
	var mouth := p0 + dir * 36.0
	_stroke(_arc(mouth.x, mouth.y, 6.0, 4.0, 0.0, TAU, 14), c, s, a)
	var lit := int(_t * 4.0) % 6
	for k in 6:
		var hp := p0 + dir * (110.0 + k * 30.0)
		var on := 1.0 if k == lit else 0.0
		_stroke(_arc(hp.x, hp.y, 5.0 + on * 1.5, 5.0 + on * 1.5, 0.0, TAU, 12), c, s, a)
		if on > 0.0:
			draw_circle(c + hp * s, 9.0 * s, Color(GOLD.r, GOLD.g, GOLD.b, 0.25 * a))
			# a puff of breath rising from the open hole
			var ph := fmod(_t * 4.0, 1.0)
			_stroke(_arc(hp.x, hp.y - 14.0 - ph * 18.0, 7.0 + ph * 8.0, 3.0 + ph * 3.0, PI * 1.1, PI * 1.9, 8), c, s, a * (1.0 - ph))


func _harp(c: Vector2, s: float, a: float) -> void:
	# pillar, the curving neck and the slanting soundboard
	var pillar_top := Vector2(-80, -112)
	var pillar_bot := Vector2(-80, 118)
	_stroke(PackedVector2Array([pillar_bot, pillar_top]), c, s, a, 4.0)
	var neck := PackedVector2Array()
	for k in 21:
		var t := float(k) / 20.0
		neck.append(Vector2(lerpf(-80.0, 90.0, t), -112.0 + sin(t * PI * 1.6) * 34.0 + t * 30.0))
	_stroke(neck, c, s, a, 4.0)
	var board_top := neck[neck.size() - 1]
	_stroke(PackedVector2Array([board_top, Vector2(-70, 118)]), c, s, a, 5.0)
	_stroke(PackedVector2Array([Vector2(-90, 118), Vector2(-50, 118)]), c, s, a, 4.0)
	# the strings, from neck to soundboard, plucked in turn
	var n := 9
	var plucked := int(_t * 6.0) % n
	for k in n:
		var t := float(k + 1) / (n + 1)
		var top := neck[int(t * 20.0)]
		var bot := Vector2(-70, 118).lerp(board_top, t)
		var since := fmod(_t * 6.0, float(n)) - k
		if since < 0.0:
			since += float(n)
		var amp := 6.0 * exp(-since * 0.9)
		_stroke(_string(top, bot, amp, 70.0), c, s, a, 1.6)
		if k == plucked:
			draw_circle(c + top.lerp(bot, 0.5) * s, 5.0 * s, Color(GOLD.r, GOLD.g, GOLD.b, 0.35 * a))
	_stroke(_arc(-80, -122, 10, 10, 0.0, TAU, 14), c, s, a, 3.0)


func _violin(c: Vector2, s: float, a: float) -> void:
	# the waisted body, f-holes, neck and scroll, tilted a little
	var tilt := 0.35
	var xf := Transform2D(tilt, Vector2(-30, 10))
	var body := PackedVector2Array()
	for k in 48:
		var u := float(k) / 48.0 * TAU
		var y := sin(u) * 82.0
		var w := 46.0
		var bulge := 1.0 - 0.32 * exp(-pow(y / 18.0, 2.0)) + 0.08 * (y / 82.0)
		body.append(xf * Vector2(cos(u) * w * bulge, y + 18.0))
	_stroke(body, c, s, a, 2.8, true)
	for sx in [-1.0, 1.0]:
		var fh := PackedVector2Array()
		for k in 9:
			var t := float(k) / 8.0
			fh.append(xf * Vector2(float(sx) * (14.0 + sin(t * PI * 2.0) * 4.0), lerpf(-4.0, 44.0, t)))
		_stroke(fh, c, s, a, 1.8)
	_stroke(PackedVector2Array([xf * Vector2(-7, -64), xf * Vector2(-6, -150), xf * Vector2(6, -150), xf * Vector2(7, -64)]), c, s, a, 2.4)
	_stroke(_xform_pts(xf, _arc(0, -160, 9, 10, 0.0, TAU * 1.25, 22)), c, s, a, 2.4)
	_stroke(PackedVector2Array([xf * Vector2(-12, 82), xf * Vector2(12, 82)]), c, s, a, 2.4)
	# four strings, humming where the bow crosses them
	for k in 4:
		var x := -4.5 + k * 3.0
		_stroke(_string(xf * Vector2(x, -150), xf * Vector2(x * 1.6, 82), 1.6, 90.0 + k * 13.0), c, s, a, 1.2)
	# the bow sawing back and forth across the strings
	var saw := sin(_t * 3.2) * 70.0
	var bow_mid := xf * Vector2(0, 50)
	var bow_dir := Vector2(cos(-0.25), sin(-0.25))
	var b0 := bow_mid + bow_dir * (-110.0 + saw)
	var b1 := bow_mid + bow_dir * (110.0 + saw)
	var off := Vector2(-bow_dir.y, bow_dir.x) * 7.0
	_stroke(PackedVector2Array([b0, b1]), c, s, a, 1.6)
	var stick := PackedVector2Array()
	for k in 13:
		var t := float(k) / 12.0
		stick.append(b0.lerp(b1, t) - off - Vector2(-bow_dir.y, bow_dir.x) * sin(t * PI) * 5.0)
	_stroke(stick, c, s, a, 3.0)
	_stroke(PackedVector2Array([b0, b0 - off * 1.6]), c, s, a, 3.0)


func _xform_pts(xf: Transform2D, pts: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in pts:
		out.append(xf * p)
	return out


func _lyre(c: Vector2, s: float, a: float) -> void:
	# the Sky Lyre: two curling arms on a round sound box, a yoke across the top
	_stroke(_arc(0, 78, 70, 40, 0.0, TAU, 32), c, s, a, 3.0)
	for sx in [-1.0, 1.0]:
		var arm := PackedVector2Array()
		for k in 17:
			var t := float(k) / 16.0
			arm.append(Vector2(float(sx) * (52.0 + sin(t * PI * 1.2) * 34.0 - t * 10.0), lerpf(60.0, -120.0, t)))
		_stroke(arm, c, s, a, 4.0)
		_stroke(_arc(float(sx) * 46.0, -128.0, 10.0, 10.0, 0.0, TAU, 14), c, s, a, 3.0)
	_stroke(PackedVector2Array([Vector2(-62, -104), Vector2(62, -104)]), c, s, a, 4.0)
	_stroke(PackedVector2Array([Vector2(-36, 96), Vector2(36, 96)]), c, s, a, 3.0)
	var n := 7
	for k in n:
		var x := lerpf(-30.0, 30.0, float(k) / (n - 1))
		var since := fmod(_t * 5.0, float(n)) - k
		if since < 0.0:
			since += float(n)
		_stroke(_string(Vector2(x * 1.4, -104), Vector2(x, 96), 5.0 * exp(-since * 0.8), 80.0), c, s, a, 1.5)


func _shell(c: Vector2, s: float, a: float) -> void:
	# a spiral sea-shell horn, its mouth open to the right
	var sp := PackedVector2Array()
	for k in 90:
		var t := float(k) / 89.0
		var ang := t * TAU * 2.6 + PI
		var r := 6.0 + t * t * 84.0
		sp.append(Vector2(-50.0 + cos(ang) * r, 10.0 + sin(ang) * r * 0.82))
	_stroke(sp, c, s, a, 3.0)
	# the flare of the mouth, and ridges along the whorl
	_stroke(_arc(44.0, 10.0, 14.0, 52.0, -PI * 0.5, PI * 0.5, 16), c, s, a, 3.0)
	for k in 6:
		var t2 := 0.45 + k * 0.09
		var ang2 := t2 * TAU * 2.6 + PI
		var r2 := 6.0 + t2 * t2 * 84.0
		var p := Vector2(-50.0 + cos(ang2) * r2, 10.0 + sin(ang2) * r2 * 0.82)
		_stroke(PackedVector2Array([p, p.lerp(Vector2(-50, 10), 0.22)]), c, s, a, 1.6)
	# rings of sound rolling out of the mouth
	for k in 3:
		var ph := fmod(_t * 0.9 + k / 3.0, 1.0)
		var rr := 20.0 + ph * 90.0
		_stroke(_arc(60.0, 10.0, rr * 0.55, rr, -0.9, 0.9, 14), c, s, a * (1.0 - ph), 2.0)
