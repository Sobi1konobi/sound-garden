extends Control
## The note bar along the bottom of the screen, dressed for the instrument in
## hand: a painted emblem with the instrument's name on the left, the
## Empowered Chord's charge above seven octagonal note slots, and the wind
## (or the instrument's own power) on the right. Each instrument has its own
## colours and flourishes - golden vines for the flute, blue crystal for the
## harp, violet petals for the violin, red banners for the trumpet and a
## blue-violet ribbon for the drums - with ribbons of light flowing through
## the bar and little music notes drifting off it. Switching instruments
## sweeps a band of light across it, swaps the emblem and pops the slots.

const S := 0.78                    # the bar is laid out at 1310 x 172, then scaled
const W := 1310.0
const H := 172.0
const SLOT_Y := 104.0
const SLOT_X0 := 434.0
const SLOT_DX := 80.0
const SLOT_R := 37.0
const PILL_C := Vector2(674.0, 34.0)
const EMBLEM_X := 0.0
const WIND_X := 966.0

## Colours and flourishes per instrument. hue0..hue1 spread the seven notes'
## slot colours across the instrument's own range of hues.
const THEMES := {
	"flute": {"rim": Color(1.0, 0.8, 0.36), "glow": Color(1.0, 0.86, 0.3), "accent": Color(0.55, 0.88, 0.3),
		"band": Color(0.04, 0.08, 0.03), "hue0": 0.115, "hue1": 0.29, "sat": 0.78, "deco": "leaf",
		"wind_text": Vector2(132, 124)},
	"harp": {"rim": Color(0.45, 0.8, 1.0), "glow": Color(0.4, 0.85, 1.0), "accent": Color(0.5, 0.45, 1.0),
		"band": Color(0.02, 0.05, 0.11), "hue0": 0.5, "hue1": 0.66, "sat": 0.72, "deco": "crystal",
		"wind_text": Vector2(132, 107)},
	"violin": {"rim": Color(0.78, 0.55, 1.0), "glow": Color(0.78, 0.5, 1.0), "accent": Color(0.98, 0.62, 0.95),
		"band": Color(0.06, 0.03, 0.11), "hue0": 0.71, "hue1": 0.88, "sat": 0.62, "deco": "petal",
		"wind_text": Vector2(132, 110)},
	"trumpet": {"rim": Color(1.0, 0.72, 0.28), "glow": Color(1.0, 0.68, 0.2), "accent": Color(0.92, 0.2, 0.14),
		"band": Color(0.1, 0.05, 0.02), "hue0": 0.0, "hue1": 0.13, "sat": 0.8, "deco": "ribbon",
		"wind_text": Vector2(132, 110)},
	"drums": {"rim": Color(0.6, 0.5, 1.0), "glow": Color(0.55, 0.6, 1.0), "accent": Color(0.3, 0.75, 1.0),
		"band": Color(0.04, 0.03, 0.11), "hue0": 0.56, "hue1": 0.79, "sat": 0.7, "deco": "gem",
		"wind_text": Vector2(132, 103)},
}

var selected := 0
var player: Node
## The HUD's wind label: its text says what the right-hand emblem shows.
var wind_label: Label
var font: Font

var _inst := "flute"
var _prev_inst := "flute"
var _sw := 1.0                 # 0 -> 1 through a switch
var _t := 0.0
var _emblems := {}
var _winds := {}
var _notes: Array = []         # drifting music notes: {p, v, life, max, size, kind, rot, col}
var _sparks: Array = []        # twinkles: {p, life, max, size}
var _spawn_t := 0.0
var _shown_charge := 0.0
var _pitch_shown := 0.0     # eases toward the trumpet's pitch (or the held note's tuning)
## A held note being tuned with the mouse: the pitch gauge shows how far
## off it is (top: sharp, middle dot: in tune, bottom: flat).
var _tune_on := false
var _tune_level := 0.0
var _tune_in := false
var _tune_off := 0.0
var _pitch_flash := 0.0


func _ready() -> void:
	custom_minimum_size = Vector2(W, H) * S
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	font = load("res://fonts/Cardo-Bold.ttf")
	for k in THEMES.keys():
		var e = load("res://textures/hud/%s_emblem.png" % k)
		var w = load("res://textures/hud/%s_wind.png" % k)
		if e != null:
			_emblems[k] = e
		if w != null:
			_winds[k] = w
	_inst = GameState.instrument if THEMES.has(GameState.instrument) else "flute"
	_prev_inst = _inst
	GameState.instrument_changed.connect(_on_instrument)
	GameState.pitch_changed.connect(func(_p: int) -> void: _pitch_flash = 1.0)


func _on_instrument(which: String) -> void:
	if not THEMES.has(which) or which == _inst:
		return
	_prev_inst = _inst
	_inst = which
	_sw = 0.0
	# a burst of notes and twinkles from the new emblem
	var th: Dictionary = THEMES[_inst]
	for k in 12:
		_notes.append({"p": Vector2(randf_range(80, 330), randf_range(60, 130)), "v": Vector2(randf_range(-30, 90), randf_range(-110, -50)),
			"life": 0.0, "max": randf_range(0.9, 1.6), "size": randf_range(0.8, 1.3), "kind": randi() % 2, "rot": randf_range(-0.3, 0.3), "col": th["glow"]})
	for k in 24:
		_sparks.append({"p": Vector2(randf_range(40, 1280), randf_range(30, 160)), "life": 0.0, "max": randf_range(0.3, 0.8), "size": randf_range(3.0, 7.0)})


func _process(delta: float) -> void:
	_t += delta
	_sw = minf(_sw + delta / 0.75, 1.0)
	_shown_charge = move_toward(_shown_charge, float(GameState.empower), delta * 3.0)
	_update_tuning()
	var want := _tune_level if _tune_on else float(GameState.trumpet_pitch)
	_pitch_shown = lerpf(_pitch_shown, want, clampf(delta * (18.0 if _tune_on else 12.0), 0.0, 1.0))
	_pitch_flash = maxf(_pitch_flash - delta * 2.5, 0.0)
	# drifting notes rise off the right-hand emblem; twinkles come and go
	_spawn_t -= delta
	if _spawn_t <= 0.0:
		_spawn_t = randf_range(0.35, 0.7)
		var th := _theme()
		var from_left := randf() < 0.3
		var p := Vector2(randf_range(990, 1270), randf_range(70, 130)) if not from_left else Vector2(randf_range(60, 320), randf_range(40, 120))
		_notes.append({"p": p, "v": Vector2(randf_range(5, 35), randf_range(-38, -18)), "life": 0.0, "max": randf_range(2.2, 3.4),
			"size": randf_range(0.7, 1.15), "kind": randi() % 2, "rot": randf_range(-0.35, 0.2), "col": th["glow"]})
		if randf() < 0.8:
			_sparks.append({"p": Vector2(randf_range(320, 1280), randf_range(50, 160)), "life": 0.0, "max": randf_range(0.6, 1.3), "size": randf_range(2.5, 5.5)})
	for n in _notes:
		n["life"] += delta
		n["p"] += n["v"] * delta
		n["v"] *= 1.0 - delta * 0.4
	_notes = _notes.filter(func(n: Dictionary) -> bool: return n["life"] < n["max"])
	for s in _sparks:
		s["life"] += delta
	_sparks = _sparks.filter(func(s: Dictionary) -> bool: return s["life"] < s["max"])
	queue_redraw()


## The current colours, blended from the last instrument's during a switch.
func _theme() -> Dictionary:
	var a: Dictionary = THEMES[_prev_inst]
	var b: Dictionary = THEMES[_inst]
	var k := smoothstep(0.0, 0.55, _sw)
	var out := b.duplicate()
	for key in ["rim", "glow", "accent", "band"]:
		out[key] = (a[key] as Color).lerp(b[key], k)
	out["hue0"] = lerpf(a["hue0"], b["hue0"], k)
	out["hue1"] = lerpf(a["hue1"], b["hue1"], k)
	out["sat"] = lerpf(a["sat"], b["sat"], k)
	return out


func _slot_color(th: Dictionary, slot: int) -> Color:
	var h := lerpf(float(th["hue0"]), float(th["hue1"]), slot / 6.0)
	return Color.from_hsv(fposmod(h, 1.0), float(th["sat"]), 1.0)


# ================================================================ drawing

func _draw() -> void:
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(S, S))
	var th := _theme()
	var e := smoothstep(0.0, 0.45, _sw)
	_draw_band(th)
	_draw_ribbons(th)
	# the emblems: the new one slides in from the left as the old one fades away
	if _sw < 1.0 and _emblems.has(_prev_inst):
		var oa := 1.0 - smoothstep(0.0, 0.3, _sw)
		draw_texture(_emblems[_prev_inst], Vector2(EMBLEM_X + 40.0 * e, _emblem_y(_emblems[_prev_inst])), Color(1, 1, 1, oa))
		if _winds.has(_prev_inst):
			draw_texture(_winds[_prev_inst], Vector2(WIND_X - 30.0 * e, _emblem_y(_winds[_prev_inst])), Color(1, 1, 1, oa))
	if _emblems.has(_inst):
		var pop := 1.0 + 0.06 * sin(clampf(_sw / 0.5, 0.0, 1.0) * PI)
		var tex: Texture2D = _emblems[_inst]
		var sz := tex.get_size() * pop
		var pos := Vector2(EMBLEM_X - 60.0 * (1.0 - e), _emblem_y(tex)) - (sz - tex.get_size()) * 0.5
		draw_texture_rect(tex, Rect2(pos, sz), false, Color(1, 1, 1, e))
	if _winds.has(_inst):
		var wt: Texture2D = _winds[_inst]
		var wa := e
		if wind_label != null and wind_label.text == "WIND SPENT":
			wa *= 0.45
		draw_texture(wt, Vector2(WIND_X + 40.0 * (1.0 - e), _emblem_y(wt)), Color(1, 1, 1, wa))
	_draw_wind_text(th, e)
	_draw_slots(th)
	if (_inst == "trumpet" and GameState.has_trumpet) or _tune_on or not GameState.tuning_params().is_empty():
		_draw_pitch_gauge(th, e)
	_draw_pill(th)
	_draw_switch_hint(th)
	_draw_notes()
	_draw_sparks(th)
	if _sw < 1.0:
		_draw_sweep(th)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _emblem_y(tex: Texture2D) -> float:
	return SLOT_Y - 14.0 - tex.get_size().y * 0.5


## The dark band the slots sit on, with glowing edges.
func _draw_band(th: Dictionary) -> void:
	var rim: Color = th["rim"]
	var band: Color = th["band"]
	var r := Rect2(318.0, SLOT_Y - 48.0, 690.0, 96.0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(band.r, band.g, band.b, 0.82)
	sb.set_corner_radius_all(46)
	sb.border_color = Color(rim.r, rim.g, rim.b, 0.55)
	sb.set_border_width_all(2)
	sb.shadow_color = Color(rim.r, rim.g, rim.b, 0.18)
	sb.shadow_size = 14
	sb.anti_aliasing = true
	draw_style_box(sb, r)
	# a soft lighter wash along the top half
	var top := StyleBoxFlat.new()
	top.bg_color = Color(rim.r, rim.g, rim.b, 0.06)
	top.set_corner_radius_all(40)
	draw_style_box(top, Rect2(r.position + Vector2(10, 6), Vector2(r.size.x - 20, r.size.y * 0.45)))


## Ribbons of light flowing along the bar behind the slots.
func _draw_ribbons(th: Dictionary) -> void:
	var acc: Color = th["accent"]
	var glow: Color = th["glow"]
	for k in 3:
		var col := acc if k != 1 else glow
		var pts := PackedVector2Array()
		var amp := 16.0 + k * 7.0
		var ph := _t * (0.9 + k * 0.35) + k * 2.1
		for i in 70:
			var x := lerpf(300.0, 1030.0, i / 69.0)
			var y := SLOT_Y + 8.0 * (k - 1) + sin(x * 0.012 + ph) * amp * (0.55 + 0.45 * sin(x * 0.004 - ph * 0.4))
			pts.append(Vector2(x, y))
		var a := 0.22 if k != 1 else 0.3
		draw_polyline(pts, Color(col.r, col.g, col.b, a * 0.35), 9.0, true)
		draw_polyline(pts, Color(col.r, col.g, col.b, a), 2.2, true)


## Seven octagonal note slots. Found notes glow in their hue; the one in hand
## blazes brighter and stands a little larger; the rest are dark with a "?".
func _draw_slots(th: Dictionary) -> void:
	var sc: Array = GameState.scale()
	var rim: Color = th["rim"]
	var pulse := 0.5 + 0.5 * sin(_t * 4.0)
	for slot in 7:
		var i: int = sc[slot]
		var found := GameState.has_note(i)
		var sel := found and i == selected
		var c := Vector2(SLOT_X0 + slot * SLOT_DX, SLOT_Y)
		# a pop as the bar changes instrument, one slot after another
		var u := clampf((_sw - 0.12 - slot * 0.05) / 0.3, 0.0, 1.0)
		var pop := 1.0 + 0.22 * sin(u * PI) if _sw < 1.0 else 1.0
		var r := SLOT_R * pop * (1.1 if sel else 1.0)
		var hc := _slot_color(th, slot)
		# connecting flourish to the next slot
		if slot < 6:
			_draw_deco(th, c + Vector2(SLOT_DX * 0.5, 0.0), slot)
		if sel:
			# a radiant halo: soft rings of the note's light, and rays
			for k in 9:
				var gr := r + 4.0 + k * 3.2
				draw_colored_polygon(_oct(c, gr), Color(hc.r, hc.g, hc.b, (0.2 - k * 0.021) * (0.7 + 0.3 * pulse)))
			for k in 16:
				var a := k * TAU / 16.0 + _t * 0.25
				var l := r + 10.0 + (6.0 + 4.0 * sin(_t * 3.0 + k * 1.7)) * (1.0 if k % 2 == 0 else 0.55)
				draw_line(c + Vector2(cos(a), sin(a)) * (r + 2.0), c + Vector2(cos(a), sin(a)) * l, Color(hc.r, hc.g, hc.b, 0.35 + 0.2 * pulse).lightened(0.3), 2.0, true)
		elif found:
			for k in 3:
				draw_colored_polygon(_oct(c, r + 4.0 + k * 3.0), Color(hc.r, hc.g, hc.b, 0.06 - k * 0.018))
		# the frame: a dark backing, a bright metal rim and a fine inner line
		draw_colored_polygon(_oct(c, r + 4.0), Color(0, 0, 0, 0.6))
		var rim_col := rim.lerp(hc, 0.35) if found else Color(rim.r, rim.g, rim.b, 0.8)
		if sel:
			rim_col = hc.lerp(Color(1, 0.97, 0.85), 0.35 + 0.2 * pulse)
		# the face: dark, warmed by its hue when found
		var face := PackedVector2Array()
		var fcols := PackedColorArray()
		var o := _oct(c, r - 2.0)
		var base: Color = (th["band"] as Color).lerp(Color(0, 0, 0), 0.3)
		for v in o:
			face.append(v)
			var up := clampf((c.y - v.y) / r * 0.5 + 0.5, 0.0, 1.0)
			if sel:
				# the note in hand burns bright: deep at the rim, molten at the heart
				fcols.append(hc.darkened(0.2).lerp(hc.lightened(0.15), up * 0.6))
			elif found:
				fcols.append(hc.darkened(0.7).lerp(hc.darkened(0.5), up * 0.7))
			else:
				fcols.append(base.lerp(base.lightened(0.12), up))
		draw_polygon(face, fcols)
		if sel:
			# a bright heart to the face
			draw_colored_polygon(_oct(c, r * 0.7), Color(1.0, 0.95, 0.8, 0.12 + 0.08 * pulse))
			draw_colored_polygon(_oct(c, r * 0.45), Color(1.0, 0.97, 0.88, 0.14 + 0.08 * pulse))
		var ring := _oct(c, r)
		ring.append(ring[0])
		draw_polyline(ring, Color(0, 0, 0, 0.7), 7.0, true)
		if sel:
			draw_polyline(ring, Color(hc.r, hc.g, hc.b, 0.45), 9.0, true)
		draw_polyline(ring, rim_col, 4.2 if sel else 3.6, true)
		var inner := _oct(c, r - 6.0)
		inner.append(inner[0])
		draw_polyline(inner, Color(rim_col.r, rim_col.g, rim_col.b, 0.45), 1.3, true)
		# little diamond studs at the four points of the compass
		for k in 4:
			var a := k * PI * 0.5
			var sp := c + Vector2(cos(a), sin(a)) * (r + 1.0)
			_diamond(sp, 4.0, rim_col.lightened(0.25))
		if sel:
			# a slowly turning ring of sparks around the note in hand
			for k in 8:
				var a := _t * 0.8 + k * TAU / 8.0
				var sp := c + Vector2(cos(a), sin(a)) * (r + 10.0)
				_star(sp, 3.0 + 1.5 * sin(_t * 6.0 + k), Color(1, 0.96, 0.85, 0.75))
		# the letter
		var txt := GameState.NOTE_NAMES[i] if found else "?"
		var fs := 42 if found else 36
		var tw := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var tp := c + Vector2(-tw * 0.5, fs * 0.36)
		if found:
			draw_string_outline(font, tp, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 10, Color(hc.r, hc.g, hc.b, 0.35 + (0.3 * pulse if sel else 0.0)))
			draw_string_outline(font, tp, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0.1, 0.05, 0.02, 0.85))
			draw_string(font, tp, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1.0, 0.97, 0.9))
		else:
			draw_string_outline(font, tp, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0, 0, 0, 0.8))
			draw_string(font, tp, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.9, 0.88, 0.82, 0.92))
		# with fingerings, each slot shows its shape on the four finger holes
		# (filled: covered); the holes you're holding light up
		if GameState.fingering_mode():
			var mask: int = GameState.FINGERINGS[slot]
			var held := GameState.held_holes()
			var match_all := held == mask
			for h in GameState.HOLES:
				var hp := c + Vector2((float(h) - 1.5) * 11.0, r + 12.0)
				var on := ((mask >> h) & 1) == 1
				draw_circle(hp, 5.0, Color(0, 0, 0, 0.7))
				if on:
					var fc := Color(1.0, 0.95, 0.8) if match_all else Color(0.85, 0.8, 0.7, 0.85 if found else 0.4)
					draw_circle(hp, 3.8, fc)
				else:
					draw_arc(hp, 3.2, 0.0, TAU, 12, Color(1, 1, 1, 0.5 if found else 0.25), 1.2, true)


## The flourish between two slots, in the instrument's style.
func _draw_deco(th: Dictionary, p: Vector2, i: int) -> void:
	var acc: Color = th["accent"]
	var rim: Color = th["rim"]
	var sway := sin(_t * 1.6 + i) * 0.15
	match String(th["deco"]):
		"leaf":
			_leaf(p + Vector2(-3, -36), -0.6 + sway, 10.0, acc)
			_leaf(p + Vector2(3, 38), 2.6 + sway, 9.0, acc.darkened(0.15))
		"crystal":
			_crystal(p + Vector2(0, -38), 7.0, Color(acc.r, acc.g, acc.b, 0.9).lerp(rim, 0.4))
		"petal":
			for k in 3:
				_leaf(p + Vector2(0, -37), -PI * 0.5 + (k - 1) * 0.7 + sway, 7.0, acc)
		"ribbon":
			var pts := PackedVector2Array()
			for k in 9:
				var x := -14.0 + k * 3.5
				pts.append(p + Vector2(x, 36.0 + sin(k * 0.8 + _t * 3.0) * 3.0))
			draw_polyline(pts, acc, 4.0, true)
		"gem":
			_diamond(p + Vector2(0, -38), 6.0, acc.lerp(Color(1, 1, 1), 0.2))
			_diamond(p + Vector2(0, -38), 3.0, Color(1, 1, 1, 0.8))


## The Empowered Chord: a dark pill above the slots with its five beads.
func _draw_pill(th: Dictionary) -> void:
	var rim: Color = th["rim"]
	var glow: Color = th["glow"]
	var full := GameState.empower_full()
	var gathering := player != null and is_instance_valid(player) and bool(player.get("chord_on"))
	var r := Rect2(PILL_C - Vector2(250, 17), Vector2(500, 34))
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.015, 0.02, 0.02, 0.86)
	sb.set_corner_radius_all(17)
	sb.border_color = Color(rim.r, rim.g, rim.b, 0.65 if not full else 0.9)
	sb.set_border_width_all(2)
	sb.anti_aliasing = true
	if full or gathering:
		sb.shadow_color = Color(glow.r, glow.g, glow.b, 0.3 + 0.2 * sin(_t * 5.0))
		sb.shadow_size = 10
	draw_style_box(sb, r)
	var ty := PILL_C.y + 6.0
	draw_string(font, Vector2(r.position.x + 18.0, ty), "EMPOWERED CHORD", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1.0, 0.95, 0.85, 0.95))
	var x0 := r.position.x + 240.0
	var dx := 30.0
	var line_end := r.position.x + 398.0
	draw_line(Vector2(x0, PILL_C.y), Vector2(line_end, PILL_C.y), Color(rim.r, rim.g, rim.b, 0.55), 1.5, true)
	var n := GameState.EMPOWER_MAX
	if gathering:
		var notes: Array = player.get("chord_notes")
		for j in n:
			var bc := Vector2(x0 + j * dx, PILL_C.y)
			if j < notes.size():
				var ni: int = notes[j]
				draw_circle(bc, 12.0, Color(glow.r, glow.g, glow.b, 0.3))
				draw_circle(bc, 9.5, glow)
				var nm := GameState.NOTE_NAMES[ni]
				var w := font.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
				draw_string(font, bc + Vector2(-w * 0.5, 5.0), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.12, 0.07, 0.02))
			else:
				draw_arc(bc, 9.0, 0.0, TAU, 24, Color(rim.r, rim.g, rim.b, 0.5 if j < 3 else 0.25), 1.6, true)
	else:
		var pulse := 0.5 + 0.5 * sin(_t * 5.0)
		for j in n:
			var bc := Vector2(x0 + j * dx, PILL_C.y)
			var f := clampf(_shown_charge - j, 0.0, 1.0)
			draw_circle(bc, 10.0, Color(0, 0, 0, 0.9))
			draw_arc(bc, 9.0, 0.0, TAU, 24, Color(rim.r, rim.g, rim.b, 0.85), 1.8, true)
			if f > 0.0:
				draw_circle(bc, 12.5 + (2.0 * pulse if full else 0.0), Color(glow.r, glow.g, glow.b, 0.25 * f))
				draw_circle(bc, 8.0 * f, glow.lerp(Color(1, 1, 0.9), 0.25 + (0.3 * pulse if full else 0.0)))
				draw_circle(bc, 3.5 * f, Color(1, 1, 0.95, 0.9))
	var right := "%d / %d" % [GameState.empower, n]
	if gathering:
		right = "3 - 5 notes"
	elif full:
		right = "press " + GameState.binding_text("empowered_chord")
	draw_string(font, Vector2(line_end + 14.0, ty), right, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1.0, 0.95, 0.85, 0.95))


## The baked emblem reads "Wind ready"; any other state is written over it.
func _draw_wind_text(th: Dictionary, e: float) -> void:
	if wind_label == null or not _winds.has(_inst):
		return
	var txt := wind_label.text
	if txt == "" or txt == "WIND READY":
		return
	var tex: Texture2D = _winds[_inst]
	var off: Vector2 = THEMES[_inst]["wind_text"]
	var c := Vector2(WIND_X + 40.0 * (1.0 - e), _emblem_y(tex)) + off
	var sb := StyleBoxFlat.new()
	var band: Color = th["band"]
	sb.bg_color = Color(band.r * 0.6, band.g * 0.6, band.b * 0.6, 0.96)
	sb.set_corner_radius_all(14)
	sb.anti_aliasing = true
	sb.shadow_color = Color(band.r, band.g, band.b, 0.9)
	sb.shadow_size = 6
	draw_style_box(sb, Rect2(c - Vector2(92, 15), Vector2(184, 30)))
	var col: Color = th["glow"]
	col.a = wind_label.modulate.a * e
	var w := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
	draw_string_outline(font, c + Vector2(-w * 0.5, 6.5), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, 6, Color(col.r, col.g, col.b, 0.25 * col.a))
	draw_string(font, c + Vector2(-w * 0.5, 6.5), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, col.lightened(0.4))


## Reads the held note's tuning from the traveler.
func _update_tuning() -> void:
	var pl := get_tree().get_first_node_in_group("player") if is_inside_tree() else null
	_tune_on = pl != null and bool(pl.get("tuning"))
	if not _tune_on:
		return
	_tune_off = float(pl.get("tune_off"))
	var zone := maxf(float(pl.get("tune_zone")), 0.01)
	var a := absf(_tune_off)
	_tune_in = a <= zone
	# inside the zone the middle dot leads; past it the chevrons take over
	var lvl := a / zone * 0.45 if _tune_in else 0.5 + clampf((a - zone) / 0.7, 0.0, 1.0) * 0.5
	_tune_level = lvl * signf(_tune_off)


## The trumpet's pitch: a little brass gauge of three steps - HIGH, MIDDLE,
## LOW - with the current one blazing. The mouse wheel moves it.
func _draw_pitch_gauge(th: Dictionary, e: float) -> void:
	var glow: Color = th["glow"]
	var rim: Color = th["rim"]
	var cx := 992.0
	var r := Rect2(cx - 22.0, SLOT_Y - 52.0, 44.0, 104.0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.03, 0.015, 0.01, 0.9 * e)
	sb.set_corner_radius_all(20)
	sb.border_color = Color(rim.r, rim.g, rim.b, 0.75 * e)
	sb.set_border_width_all(2)
	sb.anti_aliasing = true
	if _pitch_flash > 0.0:
		sb.shadow_color = Color(glow.r, glow.g, glow.b, 0.5 * _pitch_flash)
		sb.shadow_size = 12
	draw_style_box(sb, r)
	for k in 3:
		var level := 1 - k             # top HIGH, middle MIDDLE, bottom LOW
		var y := SLOT_Y - 30.0 + k * 30.0
		var on := clampf(1.0 - absf(_pitch_shown - level), 0.0, 1.0)
		var col := Color(rim.r, rim.g, rim.b, 0.35 * e).lerp(glow.lerp(Color(1, 0.97, 0.85), 0.3), on)
		col.a = (0.35 + 0.65 * on) * e
		if on > 0.5:
			draw_circle(Vector2(cx, y), 15.0, Color(glow.r, glow.g, glow.b, 0.18 * on * e))
		if level == 0:
			draw_circle(Vector2(cx, y), 5.5 + on * 2.0, col)
		else:
			var up := level > 0
			var hy := 7.0 if up else -7.0
			for j in 2:
				var oy := y + (j * 6.0 - 3.0) * (1.0 if up else -1.0)
				var pts := PackedVector2Array([Vector2(cx - 9.0, oy + hy * 0.5), Vector2(cx, oy - hy * 0.5), Vector2(cx + 9.0, oy + hy * 0.5)])
				draw_polyline(pts, col, 3.0 + on, true)
	var pname: String = GameState.PITCH_NAMES[GameState.trumpet_pitch] if _inst == "trumpet" else "PITCH"
	if _tune_on:
		pname = "IN TUNE" if _tune_in else ("SHARP" if _tune_off > 0.0 else "FLAT")
		if _tune_in:
			draw_circle(Vector2(cx, SLOT_Y), 19.0, Color(1.0, 0.9, 0.5, (0.25 + 0.15 * sin(_t * 12.0)) * e))
	var w := font.get_string_size(pname, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	var lp := Vector2(cx - w * 0.5, r.end.y + 16.0)
	draw_string_outline(font, lp, pname, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 5, Color(0, 0, 0, 0.85 * e))
	draw_string(font, lp, pname, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(glow.lightened(0.35), e))
	var hint := "MOUSE" if _tune_on or _inst != "trumpet" else "WHEEL"
	var hw := font.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
	draw_string(font, Vector2(cx - hw * 0.5, r.position.y - 6.0), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1, 0.95, 0.85, 0.6 * e))


## Which key switches, and to what, under the emblem.
func _draw_switch_hint(th: Dictionary) -> void:
	var owned := GameState.instruments()
	if owned.size() < 2:
		return
	var k := owned.find(GameState.instrument)
	var txt := "[%s]  %s" % [GameState.binding_text("switch_instrument"), owned[(k + 1) % owned.size()].to_upper()]
	var w := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
	var p := Vector2(262.0 - w * 0.5, H - 4.0)
	draw_string_outline(font, p, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 5, Color(0, 0, 0, 0.85))
	draw_string(font, p, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color((th["rim"] as Color).lightened(0.3), 0.85))


## Music notes drifting up and away, fading in and out.
func _draw_notes() -> void:
	for n in _notes:
		var life: float = n["life"]
		var mx: float = n["max"]
		var a := smoothstep(0.0, 0.25, life) * (1.0 - smoothstep(mx * 0.6, mx, life))
		var col: Color = n["col"]
		_note_glyph(n["p"], float(n["size"]) * 13.0, float(n["rot"]) + sin(life * 2.0) * 0.12, int(n["kind"]), Color(col.r, col.g, col.b, a))


func _draw_sparks(th: Dictionary) -> void:
	var col: Color = (th["glow"] as Color).lerp(Color(1, 1, 1), 0.5)
	for s in _sparks:
		var k: float = float(s["life"]) / float(s["max"])
		var a := sin(k * PI)
		_star(s["p"], float(s["size"]) * a, Color(col.r, col.g, col.b, a * 0.9))


## The band of light that sweeps across as the instrument changes.
func _draw_sweep(th: Dictionary) -> void:
	var x := lerpf(-120.0, W + 120.0, smoothstep(0.0, 0.7, _sw))
	var g: Color = (th["glow"] as Color).lerp(Color(1, 1, 1), 0.5)
	var a := 1.0 - smoothstep(0.55, 1.0, _sw)
	for k in 6:
		var w := 14.0 + k * 16.0
		var pts := PackedVector2Array([Vector2(x - w + 30, 10), Vector2(x + w + 30, 10), Vector2(x + w - 30, H), Vector2(x - w - 30, H)])
		draw_colored_polygon(pts, Color(g.r, g.g, g.b, a * (0.16 - k * 0.024)))


# ================================================================ shapes

func _oct(c: Vector2, r: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for k in 8:
		var a := PI / 8.0 + k * PI / 4.0
		pts.append(c + Vector2(cos(a), sin(a)) * r)
	return pts


func _diamond(c: Vector2, r: float, col: Color) -> void:
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r), c + Vector2(r * 0.7, 0), c + Vector2(0, r), c + Vector2(-r * 0.7, 0)]), col)


func _star(c: Vector2, r: float, col: Color) -> void:
	if r <= 0.2:
		return
	var q := r * 0.28
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r), c + Vector2(q, -q), c + Vector2(r, 0), c + Vector2(q, q),
		c + Vector2(0, r), c + Vector2(-q, q), c + Vector2(-r, 0), c + Vector2(-q, -q)]), col)


func _leaf(base: Vector2, ang: float, length: float, col: Color) -> void:
	var d := Vector2(cos(ang), sin(ang))
	var s := Vector2(-d.y, d.x)
	var pts := PackedVector2Array()
	for k in 9:
		var u := k / 8.0
		pts.append(base + d * length * u + s * sin(u * PI) * length * 0.36)
	for k in range(7, 0, -1):
		var u := k / 8.0
		pts.append(base + d * length * u - s * sin(u * PI) * length * 0.36)
	draw_colored_polygon(pts, col)
	draw_line(base, base + d * length * 0.9, col.darkened(0.35), 1.0, true)


func _crystal(c: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array([c + Vector2(0, -r * 1.5), c + Vector2(r * 0.6, -r * 0.2), c + Vector2(0, r), c + Vector2(-r * 0.6, -r * 0.2)])
	draw_colored_polygon(pts, Color(col.r, col.g, col.b, 0.85))
	draw_line(c + Vector2(0, -r * 1.5), c + Vector2(0, r), Color(1, 1, 1, 0.6), 1.0, true)
	draw_circle(c, r * 1.8, Color(col.r, col.g, col.b, 0.12))


## A note: one quaver, or two beamed together.
func _note_glyph(p: Vector2, size: float, rot: float, kind: int, col: Color) -> void:
	if col.a <= 0.01:
		return
	var rx := Vector2(cos(rot), sin(rot))
	var ry := Vector2(-rx.y, rx.x)
	var heads: Array[Vector2] = [Vector2.ZERO]
	if kind == 1:
		heads.append(Vector2(size * 0.9, -size * 0.18))
	var glow := Color(col.r, col.g, col.b, col.a * 0.25)
	for h in heads:
		var hc := p + rx * h.x + ry * h.y
		var pts := PackedVector2Array()
		for k in 14:
			var a := k / 14.0 * TAU
			var v := Vector2(cos(a) * size * 0.34, sin(a) * size * 0.24).rotated(-0.35)
			pts.append(hc + rx * v.x + ry * v.y)
		draw_colored_polygon(pts, col)
		draw_circle(hc, size * 0.55, glow)
		var top := hc + rx * (size * 0.3) - ry * size * 1.15
		draw_line(hc + rx * (size * 0.3), top, col, maxf(size * 0.09, 1.2), true)
	var stem_top := p + rx * (size * 0.3) - ry * size * 1.15
	if kind == 1:
		var t2 := p + rx * (size * 1.2) - ry * (size * 1.33)
		draw_line(stem_top, t2, col, maxf(size * 0.2, 2.0), true)
	else:
		var flag := PackedVector2Array()
		for k in 6:
			var u := k / 5.0
			flag.append(stem_top + rx * (size * 0.42 * sin(u * 2.2)) + ry * (size * 0.55 * u))
		draw_polyline(flag, col, maxf(size * 0.12, 1.5), true)
