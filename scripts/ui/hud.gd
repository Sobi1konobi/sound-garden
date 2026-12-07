extends Control
## In-game HUD: Harmony, the flute's note bar, messages, prompts,
## region title cards and screen fades.

const UI := preload("res://scripts/ui/ui_theme.gd")
const InstrumentBar := preload("res://scripts/ui/instrument_bar.gd")
const PlayMeter := preload("res://scripts/ui/play_meter.gd")

var _game_ui: Control
var _pips: Control
var _bar: Control
var _counter: Label
var _message_panel: PanelContainer
var _message_label: Label
var _message_t := 0.0
var _prompt: Label
var _wind: Label
var _title: Label
var _subtitle: Label
var _title_box: VBoxContainer
var _help: PanelContainer
var _fade: ColorRect
var _flash: ColorRect
var _crosshair: Control
var _map_holder: Control
var _map: Control
var _explore = null
var _full_map = null
const WorldMap := preload("res://scripts/ui/world_map.gd")
var _world: Node
var _inst_label: Label
var _inst_hint: Label
var _wind_ready := true


class HarmonyPips extends Control:
	var value := 5
	var max_value := 5
	var pulse := 0.0

	func _ready() -> void:
		custom_minimum_size = Vector2(220, 44)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		if pulse > 0.0:
			pulse = maxf(pulse - delta * 2.0, 0.0)
			queue_redraw()

	func _draw() -> void:
		for i in max_value:
			var x := 18.0 + i * 40.0
			var filled := i < value
			var c := Color(1.0, 0.83, 0.48) if filled else Color(1, 1, 1, 0.18)
			var shake := sin(pulse * 40.0) * 3.0 * pulse if i == value else 0.0
			var p := Vector2(x + shake, 28.0)
			draw_set_transform(p, -0.4, Vector2(1.35, 0.95))
			draw_circle(Vector2.ZERO, 9.0, c)
			if not filled:
				draw_circle(Vector2.ZERO, 6.0, Color(0.03, 0.07, 0.05, 0.9))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			draw_line(p + Vector2(10.5, -2), p + Vector2(10.5, -26), c, 2.5, true)
			draw_line(p + Vector2(10.5, -26), p + Vector2(18, -18), c, 2.5, true)


class NoteBar extends Control:
	var selected := 0
	var font: Font
	var _t := 0.0

	func _ready() -> void:
		custom_minimum_size = Vector2(7 * 66 + 6 * 10, 104)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		font = load("res://fonts/Cardo-Bold.ttf")

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		var sc: Array = GameState.scale()
		for slot in 7:
			var i: int = sc[slot]
			var found := GameState.has_note(i)
			var sel := i == selected and found
			var x := slot * 76.0
			var lift := -10.0 if sel else 0.0
			var r := Rect2(x, 14.0 + lift, 66.0, 74.0)
			var col: Color = GameState.NOTE_COLORS[i]
			var sb := StyleBoxFlat.new()
			sb.set_corner_radius_all(12)
			sb.anti_aliasing = true
			if found:
				sb.bg_color = Color(col.r * 0.35, col.g * 0.35, col.b * 0.35, 0.92)
				sb.border_color = Color(0.96, 0.79, 0.44) if sel else Color(col.r, col.g, col.b, 0.7)
				sb.set_border_width_all(3 if sel else 2)
				if sel:
					sb.shadow_color = Color(col.r, col.g, col.b, 0.5 + 0.2 * sin(_t * 4.0))
					sb.shadow_size = 12
			else:
				sb.bg_color = Color(0.03, 0.07, 0.05, 0.7)
				sb.border_color = Color(1, 1, 1, 0.12)
				sb.set_border_width_all(1)
			draw_style_box(sb, r)
			var letter := GameState.NOTE_NAMES[i] if found else "?"
			var lc := Color(1, 1, 1) if found else Color(1, 1, 1, 0.25)
			if found:
				lc = col.lightened(0.55)
			draw_string(font, Vector2(x, 14.0 + lift + 50.0), letter, HORIZONTAL_ALIGNMENT_CENTER, 66.0, 38, lc)
			draw_string(font, Vector2(x, 14.0 + lift + 70.0), str(slot + 1), HORIZONTAL_ALIGNMENT_CENTER, 66.0, 15, Color(1, 1, 1, 0.45 if found else 0.2))


## The Empowered Chord's charge, just above the note bar: five segments, one
## for each creature calmed. Full, it glows and shows the key; while a chord
## is being gathered it shows the notes played so far.
class EmpowerMeter extends Control:
	const GOLD := Color(1.0, 0.86, 0.55)
	var player: Node
	var font: Font
	var _t := 0.0
	var _shown := 0.0        # the fill eases toward the charge

	func _ready() -> void:
		custom_minimum_size = Vector2(7 * 76 - 10, 34)
		size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		font = load("res://fonts/Cardo-Bold.ttf")

	func _process(delta: float) -> void:
		_t += delta
		_shown = move_toward(_shown, float(GameState.empower), delta * 3.0)
		queue_redraw()

	func _draw() -> void:
		var w := size.x
		var full := GameState.empower_full()
		var gathering := player != null and is_instance_valid(player) and bool(player.get("chord_on"))
		var bar := Rect2(150.0, 20.0, w - 300.0, 10.0)
		# the label on the left, the state on the right
		var lc := Color(GOLD.r, GOLD.g, GOLD.b, 0.95 if full else 0.6)
		draw_string(font, Vector2(-40, 30), "EMPOWERED CHORD", HORIZONTAL_ALIGNMENT_RIGHT, 180.0, 13, lc)
		var right := "%d / %d" % [GameState.empower, GameState.EMPOWER_MAX]
		if gathering:
			right = "play 3-5 notes"
		elif full:
			right = "press " + GameState.binding_text("empowered_chord")
		draw_string(font, Vector2(w - 140.0, 30), right, HORIZONTAL_ALIGNMENT_LEFT, 140.0, 14, lc)
		# five segments
		var n := GameState.EMPOWER_MAX
		var gap := 6.0
		var seg_w := (bar.size.x - gap * (n - 1)) / n
		var pulse := 0.5 + 0.5 * sin(_t * 5.0)
		if full or gathering:
			var glow := StyleBoxFlat.new()
			glow.set_corner_radius_all(6)
			glow.bg_color = Color(0, 0, 0, 0)
			glow.shadow_color = Color(GOLD.r, GOLD.g, GOLD.b, 0.35 + 0.3 * pulse)
			glow.shadow_size = 10
			draw_style_box(glow, bar.grow(1.0))
		for k in n:
			var r := Rect2(bar.position.x + k * (seg_w + gap), bar.position.y, seg_w, bar.size.y)
			var bg := StyleBoxFlat.new()
			bg.set_corner_radius_all(4)
			bg.bg_color = Color(0.03, 0.05, 0.04, 0.75)
			bg.border_color = Color(GOLD.r, GOLD.g, GOLD.b, 0.35)
			bg.set_border_width_all(1)
			draw_style_box(bg, r)
			var f := clampf(_shown - k, 0.0, 1.0)
			if f > 0.0:
				var fill := StyleBoxFlat.new()
				fill.set_corner_radius_all(4)
				fill.bg_color = GOLD.lerp(Color(1, 0.98, 0.9), pulse * 0.5 if full else 0.0)
				draw_style_box(fill, Rect2(r.position + Vector2(1, 1), Vector2((r.size.x - 2) * f, r.size.y - 2)))
		# the notes of the chord being gathered, as golden note heads above the bar
		if gathering:
			var notes: Array = player.get("chord_notes")
			for j in 5:
				var cx := w * 0.5 + (j - 2) * 34.0
				var cy := 8.0
				if j < notes.size():
					var i: int = notes[j]
					draw_circle(Vector2(cx, cy), 12.0, Color(GOLD.r, GOLD.g, GOLD.b, 0.25))
					draw_circle(Vector2(cx, cy), 9.0, GOLD)
					draw_string(font, Vector2(cx - 12.0, cy + 5.0), GameState.NOTE_NAMES[i], HORIZONTAL_ALIGNMENT_CENTER, 24.0, 13, Color(0.15, 0.1, 0.03))
				else:
					draw_arc(Vector2(cx, cy), 8.0, 0.0, TAU, 20, Color(GOLD.r, GOLD.g, GOLD.b, 0.35 if j < 3 else 0.18), 1.5, true)


## The violin's bow: how much stroke is left before the arm tires.
class BowMeter extends Control:
	var value := 1.0
	var shielded := false
	var resting := false
	var _t := 0.0

	func _ready() -> void:
		custom_minimum_size = Vector2(150, 12)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		var r := Rect2(Vector2(0, 2), Vector2(size.x, 8))
		var bg := StyleBoxFlat.new()
		bg.set_corner_radius_all(4)
		bg.bg_color = Color(0.03, 0.07, 0.05, 0.75)
		bg.border_color = Color(1, 1, 1, 0.2)
		bg.set_border_width_all(1)
		draw_style_box(bg, r)
		var col := Color(0.62, 1.0, 0.86) if not resting else Color(1.0, 0.5, 0.45, 0.6 + 0.4 * sin(_t * 12.0))
		if shielded:
			col = Color(0.55, 0.9, 1.0)
		var fill := StyleBoxFlat.new()
		fill.set_corner_radius_all(4)
		fill.bg_color = col
		draw_style_box(fill, Rect2(r.position + Vector2(1, 1), Vector2(maxf((r.size.x - 2) * value, 0.0), r.size.y - 2)))


## The boss's health across the top of the screen, with a pale trail that
## catches up after each blow.
class BossBar extends Control:
	var value := 1.0
	var trail := 1.0
	var title := ""
	var font: Font
	var _t := 0.0
	var phase_marks: Array[float] = [0.6, 0.25]

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		font = load("res://fonts/Cardo-Bold.ttf")
		custom_minimum_size = Vector2(640, 54)

	func _process(delta: float) -> void:
		_t += delta
		trail = move_toward(trail, value, delta * (0.15 if trail - value < 0.1 else 0.4))
		queue_redraw()

	func _draw() -> void:
		var w := size.x
		draw_string(font, Vector2(0, 18), title, HORIZONTAL_ALIGNMENT_CENTER, w, 22, Color(0.96, 0.86, 0.6))
		var r := Rect2(Vector2(0, 28), Vector2(w, 16))
		var bg := StyleBoxFlat.new()
		bg.set_corner_radius_all(6)
		bg.bg_color = Color(0.04, 0.05, 0.03, 0.8)
		bg.border_color = Color(0.96, 0.79, 0.44, 0.7)
		bg.set_border_width_all(2)
		draw_style_box(bg, r)
		var inner := Rect2(r.position + Vector2(3, 3), r.size - Vector2(6, 6))
		draw_rect(Rect2(inner.position, Vector2(inner.size.x * trail, inner.size.y)), Color(0.95, 0.85, 0.7, 0.6))
		var low := value <= 0.25
		var col := Color(0.45, 0.33, 0.18).lerp(Color(0.62, 0.5, 0.22), 0.5 + 0.5 * sin(_t * 2.0))
		if low:
			col = Color(0.75, 0.32, 0.2).lerp(Color(0.95, 0.45, 0.25), 0.5 + 0.5 * sin(_t * 8.0))
		draw_rect(Rect2(inner.position, Vector2(inner.size.x * value, inner.size.y)), col)
		for m in phase_marks:
			var x := inner.position.x + inner.size.x * m
			draw_line(Vector2(x, inner.position.y - 2), Vector2(x, inner.end.y + 2), Color(1, 1, 1, 0.55), 2.0)


## A round, north-up minimap that follows the traveler.
class MiniMap extends Control:
	const WINDOW := 120.0   # meters shown across the map
	var tex: Texture2D
	var forest: Node
	var rect := Rect2(-150.0, -150.0, 300.0, 300.0)   # world area the texture covers
	var player: Node3D
	var markers: Array = []
	var font: Font
	var explore = null       # world_map.gd Exploration
	var _t := 0.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		font = load("res://fonts/Cardo-Bold.ttf")

	func _process(delta: float) -> void:
		_t += delta
		if is_visible_in_tree():
			queue_redraw()

	func _draw() -> void:
		var center := size * 0.5
		var radius := minf(size.x, size.y) * 0.5
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.1, 0.07))
		if tex == null or player == null or not is_instance_valid(player):
			return
		var k := size.x / WINDOW
		var p := Vector2(player.global_position.x, player.global_position.z)
		var origin := center + (rect.position - p) * k
		draw_texture_rect(tex, Rect2(origin, rect.size * k), false)
		if explore != null:
			draw_texture_rect(explore.fog_tex, Rect2(origin, rect.size * k), false)
		# a soft inner shadow round the edge
		for i in 6:
			draw_arc(center, radius - i * 3.0, 0.0, TAU, 64, Color(0, 0, 0, 0.1 - i * 0.015), 4.0, true)
		# range rings
		draw_arc(center, radius * 0.5, 0.0, TAU, 48, Color(1, 1, 1, 0.07), 1.0, true)
		# landmarks (clamped to the rim when out of range)
		for mk in markers:
			var wp: Vector2 = mk[1]
			var sp := center + (wp - p) * k
			var off := sp - center
			var on_map := off.length() < radius - 10.0
			if not on_map:
				sp = center + off.normalized() * (radius - 10.0)
			var col: Color = mk[2]
			if on_map:
				draw_circle(sp, 8.0 + sin(_t * 2.0 + wp.x) * 1.0, Color(col.r, col.g, col.b, 0.18))
			draw_circle(sp, 5.5 if on_map else 3.5, Color(0.05, 0.08, 0.06, 0.9))
			draw_circle(sp, 4.0 if on_map else 2.5, Color(col.r, col.g, col.b, 1.0 if on_map else 0.6))
		# revealed lost notes
		for n in get_tree().get_nodes_in_group("lost_note"):
			var nn := n as Node3D
			if nn == null or not nn.visible or not nn.is_inside_tree():
				continue
			var idx: int = nn.get("note")
			var sp := center + (Vector2(nn.global_position.x, nn.global_position.z) - p) * k
			if (sp - center).length() > radius - 8.0:
				sp = center + (sp - center).normalized() * (radius - 8.0)
			var nc: Color = GameState.NOTE_COLORS[idx]
			draw_circle(sp, 8.0, Color(0.05, 0.08, 0.06, 0.9))
			draw_circle(sp, 6.5, nc)
			draw_string(font, sp + Vector2(-8, 4.5), GameState.NOTE_NAMES[idx], HORIZONTAL_ALIGNMENT_CENTER, 16, 11, Color(0.05, 0.05, 0.05))
		# lost strings of the Sky Lyre
		for n in get_tree().get_nodes_in_group("lost_string"):
			var sn := n as Node3D
			if sn == null or not sn.visible or not sn.is_inside_tree():
				continue
			var sp := center + (Vector2(sn.global_position.x, sn.global_position.z) - p) * k
			if (sp - center).length() > radius - 8.0:
				sp = center + (sp - center).normalized() * (radius - 8.0)
			draw_circle(sp, 7.5, Color(0.05, 0.08, 0.06, 0.9))
			draw_arc(sp, 5.0, 0.0, TAU, 16, Color(1.0, 0.85, 0.45), 2.5, true)
		# the traveler: an arrow pointing where the camera looks, with a view cone
		var yaw: float = player.call("get_yaw")
		var fwd := Vector2(-sin(yaw), -cos(yaw))
		var side := Vector2(-fwd.y, fwd.x)
		var cone := PackedVector2Array([center, center + (fwd * 70.0 + side * 40.0), center + (fwd * 70.0 - side * 40.0)])
		draw_polygon(cone, PackedColorArray([Color(1.0, 0.95, 0.7, 0.22), Color(1.0, 0.95, 0.7, 0.0), Color(1.0, 0.95, 0.7, 0.0)]))
		draw_circle(center, 12.0, Color(1.0, 0.86, 0.5, 0.14))
		var arrow := PackedVector2Array([center + fwd * 10.0, center - fwd * 6.0 + side * 7.0, center - fwd * 2.5, center - fwd * 6.0 - side * 7.0])
		draw_colored_polygon(arrow, Color(1.0, 0.86, 0.5))
		draw_polyline(PackedVector2Array([arrow[0], arrow[1], arrow[2], arrow[3], arrow[0]]), Color(0.1, 0.07, 0.02), 1.5, true)


## The gold rim and compass letter drawn over the minimap.
class MapRim extends Control:
	var font: Font

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		font = load("res://fonts/Cardo-Bold.ttf")

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.5
		draw_arc(c, r - 1.5, 0.0, TAU, 96, Color(0.96, 0.79, 0.44, 0.95), 3.0, true)
		draw_arc(c, r + 3.0, 0.0, TAU, 96, Color(0.96, 0.79, 0.44, 0.35), 1.0, true)
		draw_arc(c, r - 5.0, 0.0, TAU, 96, Color(0.0, 0.0, 0.0, 0.35), 2.0, true)
		for k in 36:
			var a := float(k) / 36.0 * TAU
			var long := k % 9 == 0
			var d := Vector2(sin(a), -cos(a))
			draw_line(c + d * (r - 2.0), c + d * (r - (9.0 if long else 5.0)), Color(0.96, 0.79, 0.44, 0.8 if long else 0.4), 1.5, true)
		var dirs := [["N", Vector2(0, -1)], ["E", Vector2(1, 0)], ["S", Vector2(0, 1)], ["W", Vector2(-1, 0)]]
		for dd in dirs:
			var v: Vector2 = dd[1]
			var p := c + v * (r + 1.0)
			var big: bool = dd[0] == "N"
			draw_circle(p, 10.0 if big else 8.0, Color(0.05, 0.1, 0.07, 0.95))
			draw_arc(p, 10.0 if big else 8.0, 0, TAU, 20, Color(0.96, 0.79, 0.44, 0.6), 1.0, true)
			draw_string(font, p + Vector2(-10.0, 5.5 if big else 4.5), dd[0], HORIZONTAL_ALIGNMENT_CENTER, 20, 15 if big else 11, Color(0.96, 0.79, 0.44) if big else Color(0.85, 0.8, 0.7))


## A small circle in the middle of the screen. While you aim it tightens and
## brightens and grows four ticks; over something a note can strike it turns
## the colour of your note and closes brackets around it; a landed note
## flashes a hit marker.
class Crosshair extends Control:
	var aim := 0.0
	var locked := 0.0
	var lock_color := Color(1.0, 0.85, 0.5)
	var hit_t := 0.0
	var hit_creature := false
	var _t := 0.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(80, 80)

	func _process(delta: float) -> void:
		_t += delta
		hit_t = maxf(hit_t - delta * 3.5, 0.0)
		queue_redraw()

	func _draw() -> void:
		var c := size * 0.5
		var base := Color(1, 1, 1, lerpf(0.5, 0.85, aim))
		var col := base.lerp(Color(lock_color.r, lock_color.g, lock_color.b, 0.95), locked)
		var r := lerpf(8.0, 11.0, aim) - locked * 2.0
		var shadow := Color(0, 0, 0, 0.35 * maxf(aim, 0.4))
		draw_arc(c, r, 0.0, TAU, 40, shadow, 3.5, true)
		draw_arc(c, r, 0.0, TAU, 40, col, 1.6, true)
		draw_circle(c, 1.8 + aim * 0.6, Color(col.r, col.g, col.b, 0.95))
		# ticks while aiming
		if aim > 0.02:
			var a := aim
			for k in 4:
				var d := Vector2.from_angle(PI * 0.5 * k)
				var p0 := c + d * (r + 4.0)
				var p1 := c + d * (r + 4.0 + 7.0 * a)
				draw_line(p0, p1, shadow, 3.5, true)
				draw_line(p0, p1, Color(col.r, col.g, col.b, col.a * a), 1.6, true)
		# brackets closing in on a locked target
		if locked > 0.02:
			var g := r + 10.0 - 4.0 * locked + sin(_t * 6.0) * 1.0
			for k in 4:
				var dir := Vector2.from_angle(PI * 0.25 + PI * 0.5 * k)
				var mid := c + dir * g
				var dx := Vector2(-signf(dir.x) * 6.0, 0.0)
				var dy := Vector2(0.0, -signf(dir.y) * 6.0)
				var bc := Color(lock_color.r, lock_color.g, lock_color.b, locked)
				draw_polyline(PackedVector2Array([mid + dx, mid, mid + dy]), shadow, 4.0, true)
				draw_polyline(PackedVector2Array([mid + dx, mid, mid + dy]), bc, 2.0, true)
		# hit marker
		if hit_t > 0.0:
			var hc := (Color(1.0, 0.45, 0.4) if hit_creature else Color(1, 1, 1)) * Color(1, 1, 1, hit_t)
			var s := 6.0 + (1.0 - hit_t) * 5.0
			for k in 4:
				var d := Vector2.from_angle(PI * 0.25 + PI * 0.5 * k)
				draw_line(c + d * s, c + d * (s + 7.0), hc, 2.2, true)


## The combo of the enemy you're fighting. Its notes float in over it one
## after another, each in a glowing circle of its note's colour; the next
## note to play spins a ring of light. A right note bursts its circle into a
## bright bead; a wrong one flashes every circle red, shakes them apart and
## floats the combo back in from the first note. A finished combo flies into
## the creature and bursts.
class ComboView extends Control:
	const ComboS := preload("res://scripts/gameplay/combo.gd")

	## A brass chevron over (high) or under (low) a note that needs the
	## trumpet at that pitch.
	func _draw_pitch_mark(pos: Vector2, r: float, dir: int, a: float, s: float) -> void:
		var up := dir > 0
		var cy := pos.y + (-(r + 13.0 * s) if up else (r + 13.0 * s))
		var w := 10.0 * s
		var h := 8.0 * s * (-1.0 if up else 1.0)
		for k in 2:
			var oy := cy + (k * 7.0 * s) * (-1.0 if up else 1.0) * 0.9
			var pts := PackedVector2Array([Vector2(pos.x - w, oy - h * 0.5), Vector2(pos.x, oy + h * 0.5), Vector2(pos.x + w, oy - h * 0.5)])
			draw_polyline(pts, Color(0.15, 0.06, 0.0, 0.8 * a), 6.0 * s, true)
			draw_polyline(pts, Color(1.0, 0.78, 0.3, a), 3.0 * s, true)
	const APPEAR := 0.42
	var player: Node
	var font: Font
	var _t := 0.0
	var _target: Node3D = null
	var _combo: Node = null
	var _appear := 0.0
	var _alpha := 0.0
	var _center := Vector2.ZERO
	var _anchor := Vector2.ZERO   # the enemy itself on screen
	var _scale := 1.0
	var _fin_t := -1.0
	var _fin_seq: Array = []
	var _fin_center := Vector2.ZERO
	var _fin_anchor := Vector2.ZERO
	var _fin_scale := 1.0
	var _broke_t := -1.0
	var _broke_center := Vector2.ZERO
	var _last_phase := 1.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		font = load("res://fonts/Cardo-Bold.ttf")

	func _process(delta: float) -> void:
		_t += delta
		_appear += delta
		if _fin_t >= 0.0:
			_fin_t += delta
			if _fin_t > ComboS.DONE_TIME:
				_fin_t = -1.0
		if _broke_t >= 0.0:
			_broke_t += delta
			if _broke_t > 1.1:
				_broke_t = -1.0
		var valid := _combo != null and is_instance_valid(_combo) and _target != null and is_instance_valid(_target)
		# a combo that just finished keeps its finale on screen
		if valid and float(_combo.get("done_t")) >= 0.0 and _fin_t < 0.0 and _alpha > 0.1:
			_fin_t = float(_combo.get("done_t"))
			_fin_seq = (_combo.get("seq") as Array).duplicate()
			_fin_center = _center
			_fin_anchor = _anchor
			_fin_scale = _scale
		if valid and float(_combo.get("fail_t")) >= 0.0 and float(_combo.get("fail_t")) < delta * 1.5:
			_broke_t = 0.0
			_broke_center = _center
		var tgt: Node3D = null
		if player != null and is_instance_valid(player) and GameState.in_game:
			var tv = player.get("combo_target")
			if tv != null and is_instance_valid(tv):
				tgt = tv as Node3D
		if tgt != _target:
			_target = tgt
			_combo = ComboS.of(tgt) if tgt != null else null
			_appear = 0.0
			if _combo != null:
				_combo.call("ensure")
				if not GameState.get_meta("hint_combo", false):
					GameState.set_meta("hint_combo", true)
					var how := "finger them on 1-4 and click" if GameState.fingering_mode() else "1-7 or click"
					var beat := "\nPlay each one as the ring closes on the beat for a stronger note." if GameState.rhythm_mode() > 0 else ""
					GameState.show_message("Play the notes floating over it, in order (%s).\nA wrong note breaks the combo - start again from the first!%s" % [how, beat], 7.0)
		valid = _combo != null and is_instance_valid(_combo) and _target != null and is_instance_valid(_target)
		# a soft tick on each beat of the creature's pulse
		if valid and GameState.rhythm_mode() > 0 and not _combo.call("is_busy"):
			var ph := float(_combo.call("beat_phase"))
			if ph < _last_phase and float(_combo.get("shown_t")) > ComboS.BEAT_FIRST - 0.05:
				Audio.play("pitch_tick", -17.0, 1.6)
			_last_phase = ph
		_alpha = move_toward(_alpha, 1.0 if valid else 0.0, delta * 6.0)
		if valid:
			_place(delta)
		queue_redraw()

	## Where the circles hang: over the creature, or pinned to the screen's
	## edge (top centre if it's behind you) so you can always read them.
	func _place(delta: float) -> void:
		var cam := get_viewport().get_camera_3d()
		if cam == null:
			return
		var vs := get_viewport_rect().size
		var tp: Vector3 = _target.call("get_target_point") if _target.has_method("get_target_point") else _target.global_position
		var p := tp + Vector3(0, float(_combo.get("height")), 0)
		var d := cam.global_position.distance_to(p)
		var s := clampf(remap(d, 4.0, 30.0, 1.12, 0.78), 0.78, 1.12)
		var want: Vector2
		var anchor: Vector2
		if cam.is_position_behind(p):
			want = Vector2(vs.x * 0.5, 150.0)
			anchor = want
		else:
			want = cam.unproject_position(p)
			anchor = cam.unproject_position(tp)
		var n := maxi((_combo.get("seq") as Array).size(), 1)
		var half_w := (float(n) * 0.5 + 0.4) * 68.0 * s
		want.x = clampf(want.x, half_w + 20.0, vs.x - half_w - 20.0)
		want.y = clampf(want.y, 120.0, vs.y - 230.0)
		if _appear < 0.05:
			_center = want
			_scale = s
		else:
			_center = _center.lerp(want, clampf(delta * 14.0, 0.0, 1.0))
			_scale = lerpf(_scale, s, clampf(delta * 6.0, 0.0, 1.0))
		_anchor = anchor

	func _slot(k: int, n: int, s: float, center: Vector2) -> Vector2:
		var off := float(k) - float(n - 1) * 0.5
		return center + Vector2(off * 68.0 * s, off * off * 3.2 * s)

	static func _back_out(x: float) -> float:
		var c1 := 1.9
		var c3 := c1 + 1.0
		return 1.0 + c3 * pow(x - 1.0, 3.0) + c1 * pow(x - 1.0, 2.0)

	func _draw() -> void:
		if _fin_t >= 0.0:
			_draw_finale()
		if _broke_t >= 0.0:
			var bk := _broke_t / 1.1
			var a := (1.0 - bk) * minf(_broke_t * 8.0, 1.0)
			var txt := "COMBO BROKEN"
			var fs := int(20.0 * _scale)
			var y := _broke_center.y + 66.0 * _scale - bk * 10.0
			draw_string_outline(font, Vector2(_broke_center.x - 200.0, y), txt, HORIZONTAL_ALIGNMENT_CENTER, 400.0, fs, 6, Color(0.15, 0.0, 0.0, 0.75 * a))
			draw_string(font, Vector2(_broke_center.x - 200.0, y), txt, HORIZONTAL_ALIGNMENT_CENTER, 400.0, fs, Color(1.0, 0.35, 0.3, a))
		if _alpha <= 0.01 or _combo == null or not is_instance_valid(_combo):
			return
		if bool(_combo.get("finished")):
			return
		var seq: Array = _combo.get("seq")
		if seq.is_empty():
			return
		var n := seq.size()
		var s := _scale
		var R := 25.0 * s
		var prog := int(_combo.get("progress"))
		var fail_t := float(_combo.get("fail_t"))
		var fail_at := int(_combo.get("fail_at"))
		var round_t := float(_combo.get("round_t"))
		var hit_t: Array = _combo.get("hit_t")
		var appear_t := minf(float(_combo.get("shown_t")), _appear)
		var rounds := int(_combo.get("rounds"))
		var round_i := int(_combo.get("round_i"))
		var sc: Array = GameState.scale()

		# a faint thread of light linking the circles, like a stave
		if round_t < 0.0:
			var la := _alpha * clampf(appear_t / (APPEAR + ComboS.STAGGER * n), 0.0, 1.0) * (0.0 if fail_t >= 0.35 else 1.0)
			if la > 0.01:
				var pts := PackedVector2Array()
				for k in n:
					var pk := _slot(k, n, s, _center)
					pk.y += sin(_t * 2.4 + float(k) * 0.9) * 3.0 * s
					pts.append(pk)
				draw_polyline(pts, Color(1.0, 0.9, 0.65, 0.22 * la), 2.0 * s, true)

		for k in n:
			var note: int = int(seq[k])
			var col: Color = GameState.NOTE_COLORS[note]
			var pos := _slot(k, n, s, _center)
			pos.y += sin(_t * 2.4 + float(k) * 0.9) * 3.0 * s
			var e := clampf((appear_t - float(k) * ComboS.STAGGER) / APPEAR, 0.0, 1.0)
			if e <= 0.0:
				continue
			var a := _alpha * clampf(e * 1.6, 0.0, 1.0)
			var size_k := lerpf(0.35, 1.0, _back_out(e))
			pos.y += (1.0 - (1.0 - pow(1.0 - e, 3.0))) * 40.0 * s
			var ht := float(hit_t[k]) if k < hit_t.size() else -1.0
			var red := 0.0
			# a boss round clearing: every bead gathers in and bursts
			if round_t >= 0.0:
				var g := clampf(round_t / 0.4, 0.0, 1.0)
				pos = pos.lerp(_center, g * g)
				a *= 1.0 - clampf((round_t - 0.3) / 0.2, 0.0, 1.0)
				_draw_bead(pos, R * 0.42 * (1.0 + g * 0.5), col, a)
				continue
			if fail_t >= 0.0:
				red = clampf(fail_t / 0.08, 0.0, 1.0)
				var settle := 1.0 - clampf(fail_t / 0.45, 0.0, 1.0)
				pos.x += sin(fail_t * 85.0 + float(k) * 1.7) * 8.0 * s * settle
				var drop := clampf((fail_t - 0.35) / 0.45, 0.0, 1.0)
				pos.y += drop * drop * 70.0 * s
				pos.x += (float(k) - float(n - 1) * 0.5) * drop * 26.0 * s
				a *= 1.0 - drop
				size_k *= 1.0 - drop * 0.45
			if ht >= 0.0 and fail_t < 0.0:
				_draw_hit(pos, R, col, ht, a, s, note)
				continue
			var current := k == prog and fail_t < 0.0
			var dim := 0.8 if (k > prog and fail_t < 0.0) else 1.0
			var r := R * size_k * (1.12 + 0.05 * sin(_t * 7.0) if current else 1.0)
			var c := col.lerp(Color(1.0, 0.16, 0.12), red)
			if ht >= 0.0:
				# already-played beads go red with the rest
				_draw_bead(pos, R * 0.42, c, a)
			else:
				_draw_circle_note(pos, r, c, note, sc.find(note) + 1, a * dim, s, current, red)
				if current and red <= 0.0 and GameState.rhythm_mode() > 0:
					_draw_beat_ring(pos, r, a * dim, s)
				var pv: Array = _combo.get("pitches")
				if k < pv.size() and int(pv[k]) != 0:
					_draw_pitch_mark(pos, r, int(pv[k]), a * dim, s)
			if fail_t >= 0.0 and k == fail_at:
				var fr := r * (1.0 + fail_t * 2.4)
				draw_arc(pos, fr, 0.0, TAU, 40, Color(1.0, 0.2, 0.15, (1.0 - clampf(fail_t / 0.5, 0.0, 1.0)) * _alpha), 3.0 * s, true)
				var xa := _alpha * (1.0 - clampf((fail_t - 0.3) / 0.4, 0.0, 1.0))
				var xr := r * 0.55
				for dsg in [Vector2(1, 1), Vector2(1, -1)]:
					draw_line(pos - dsg * xr, pos + dsg * xr, Color(0.2, 0.0, 0.0, 0.7 * xa), 7.0 * s, true)
					draw_line(pos - dsg * xr, pos + dsg * xr, Color(1.0, 0.85, 0.8, xa), 3.5 * s, true)

		# boss rounds: a row of diamonds over the combo
		if rounds > 1:
			var y := _center.y - R - 24.0 * s
			for i in rounds:
				var px := _center.x + (float(i) - float(rounds - 1) * 0.5) * 22.0 * s
				var dm := 6.5 * s
				var pts := PackedVector2Array([Vector2(px, y - dm), Vector2(px + dm, y), Vector2(px, y + dm), Vector2(px - dm, y)])
				var done := i < round_i
				var now := i == round_i
				var dc := Color(1.0, 0.86, 0.5, _alpha) if done else Color(1.0, 1.0, 1.0, 0.25 * _alpha)
				if now:
					dc = Color(1.0, 0.95, 0.8, (0.55 + 0.35 * sin(_t * 5.0)) * _alpha)
				draw_colored_polygon(pts, Color(0, 0, 0, 0.4 * _alpha))
				var inner := PackedVector2Array()
				for q in pts:
					inner.append(Vector2(px, y).lerp(q, 0.7))
				if done:
					draw_colored_polygon(inner, dc)
				pts.append(pts[0])
				draw_polyline(pts, dc, 1.6 * s, true)

	## A note still to play: a glassy dark disc with a rim of the note's
	## colour, the letter, and its number key under it. The next one spins a
	## ring of light.
	func _draw_circle_note(pos: Vector2, r: float, col: Color, note: int, key: int, a: float, s: float, current: bool, red: float) -> void:
		var glow := 1.0 if current else 0.55
		for i in 4:
			draw_circle(pos, r * (1.75 - float(i) * 0.17), Color(col.r, col.g, col.b, 0.05 * glow * a))
		draw_circle(pos + Vector2(0, 3.0 * s), r, Color(0, 0, 0, 0.35 * a))
		draw_circle(pos, r, Color(0.06, 0.05, 0.08, 0.86 * a))
		draw_circle(pos, r * 0.86, Color(col.darkened(0.5).r, col.darkened(0.5).g, col.darkened(0.5).b, (0.7 if current else 0.5) * a))
		draw_circle(pos - Vector2(0, r * 0.32), r * 0.52, Color(1, 1, 1, 0.07 * a))
		draw_arc(pos, r, 0.0, TAU, 48, Color(col.lightened(0.25).r, col.lightened(0.25).g, col.lightened(0.25).b, a), 2.8 * s, true)
		if current:
			var rr := r + 7.0 * s + sin(_t * 6.0) * 1.5 * s
			draw_arc(pos, rr, 0.0, TAU, 48, Color(1.0, 0.95, 0.75, 0.25 * a), 5.0 * s, true)
			for q in 6:
				var a0 := _t * 2.6 + float(q) * TAU / 6.0
				draw_arc(pos, rr, a0, a0 + 0.55, 10, Color(1.0, 0.96, 0.8, 0.95 * a), 2.4 * s, true)
		var letter: String = GameState.NOTE_NAMES[note]
		var fs := int(26.0 * s * (1.08 if current else 1.0))
		var base := Vector2(pos.x - 40.0, pos.y + float(fs) * 0.34)
		var lc := Color(1, 1, 1).lerp(col.lightened(0.6), 0.35).lerp(Color(1.0, 0.75, 0.7), red)
		draw_string_outline(font, base, letter, HORIZONTAL_ALIGNMENT_CENTER, 80.0, fs, int(5.0 * s), Color(0, 0, 0, 0.55 * a))
		draw_string(font, base, letter, HORIZONTAL_ALIGNMENT_CENTER, 80.0, fs, Color(lc.r, lc.g, lc.b, a))
		if key > 0 and GameState.fingering_mode():
			_draw_fingering(Vector2(pos.x, pos.y + r + 10.0 * s), key - 1, a, s)
		elif key > 0:
			var kfs := int(13.0 * s)
			var kb := Vector2(pos.x - 20.0, pos.y + r + 15.0 * s)
			draw_string_outline(font, kb, str(key), HORIZONTAL_ALIGNMENT_CENTER, 40.0, kfs, int(4.0 * s), Color(0, 0, 0, 0.5 * a))
			draw_string(font, kb, str(key), HORIZONTAL_ALIGNMENT_CENTER, 40.0, kfs, Color(1, 1, 1, 0.7 * a))

	## The beat: a ring that closes on the circle, landing as the beat falls.
	## Play the note as it lands.
	func _draw_beat_ring(pos: Vector2, r: float, a: float, s: float) -> void:
		var ph := float(_combo.call("beat_phase"))   # 0 on the beat
		var k := 1.0 - ph                              # 0 .. 1 as the beat nears
		var rr := r * lerpf(2.3, 1.0, k * k)
		var near := clampf(1.0 - absf(float(_combo.call("beat_offset"))) / ComboS.GOOD_WIN, 0.0, 1.0)
		var col := Color(1.0, 0.95, 0.75).lerp(Color(1.0, 0.85, 0.35), near)
		draw_arc(pos, rr, 0.0, TAU, 48, Color(col.r, col.g, col.b, a * (0.25 + 0.6 * k)), (2.0 + 2.5 * near) * s, true)
		if near > 0.0:
			draw_arc(pos, r + 3.0 * s, 0.0, TAU, 48, Color(1.0, 0.9, 0.5, a * near * 0.8), 4.0 * s, true)
		# the last judgement pops up over the circle
		var jt := float(_combo.get("judge_t"))
		var g := int(_combo.get("judge_grade"))
		if g >= 0 and jt < 0.7:
			var txt: String = ["OFF BEAT", "GOOD", "PERFECT"][g]
			var jc: Color = [Color(0.8, 0.8, 0.85), Color(0.6, 1.0, 0.7), Color(1.0, 0.88, 0.4)][g]
			var ja := a * (1.0 - jt / 0.7)
			var fs := int(17.0 * s)
			var y := pos.y - r - 34.0 * s - jt * 18.0 * s
			draw_string_outline(font, Vector2(pos.x - 80.0, y), txt, HORIZONTAL_ALIGNMENT_CENTER, 160.0, fs, int(5.0 * s), Color(0, 0, 0, 0.6 * ja))
			draw_string(font, Vector2(pos.x - 80.0, y), txt, HORIZONTAL_ALIGNMENT_CENTER, 160.0, fs, Color(jc.r, jc.g, jc.b, ja))
		var streak := GameState.rhythm_streak
		if streak >= 2:
			var st := "%d on the beat" % streak
			var sfs := int(12.0 * s)
			draw_string(font, Vector2(pos.x - 80.0, pos.y + r + 36.0 * s), st, HORIZONTAL_ALIGNMENT_CENTER, 160.0, sfs, Color(1.0, 0.9, 0.6, 0.75 * a))

	## The fingering for scale degree `deg`: four little holes, filled where
	## a finger covers them.
	func _draw_fingering(top: Vector2, deg: int, a: float, s: float) -> void:
		if deg < 0 or deg >= GameState.FINGERINGS.size():
			return
		var mask: int = GameState.FINGERINGS[deg]
		var held := GameState.held_holes()
		var dr := 3.6 * s
		for h in GameState.HOLES:
			var c := top + Vector2((float(h) - 1.5) * 10.0 * s, 0.0)
			var on := (mask >> h) & 1 == 1
			var ok := ((held >> h) & 1 == 1) == on
			draw_circle(c, dr + 1.2 * s, Color(0, 0, 0, 0.55 * a))
			if on:
				draw_circle(c, dr, Color(1.0, 0.95, 0.85, (1.0 if ok else 0.7) * a))
			else:
				draw_arc(c, dr * 0.8, 0.0, TAU, 14, Color(1, 1, 1, 0.55 * a), 1.3 * s, true)

	## A played note: the circle bursts into a ring and rays, and settles into
	## a small glowing bead.
	func _draw_hit(pos: Vector2, R: float, col: Color, ht: float, a: float, s: float, note: int) -> void:
		var k := clampf(ht / 0.18, 0.0, 1.0)
		var ek := 1.0 - pow(1.0 - k, 3.0)
		if ht < 0.45:
			var b := ht / 0.45
			draw_arc(pos, R * (1.0 + b * 1.6), 0.0, TAU, 48, Color(col.lightened(0.4).r, col.lightened(0.4).g, col.lightened(0.4).b, (1.0 - b) * a), (4.0 - b * 3.0) * s, true)
			for q in 8:
				var dir := Vector2.from_angle(float(q) * TAU / 8.0 + 0.2)
				var r0 := R * (0.9 + b * 1.1)
				var r1 := r0 + R * 0.5 * (1.0 - b)
				draw_line(pos + dir * r0, pos + dir * r1, Color(1.0, 0.97, 0.85, (1.0 - b) * a), 2.0 * s, true)
		if ht < 0.15:
			# the circle flares white as it collapses
			draw_circle(pos, R * lerpf(1.1, 0.42, ek), Color(1.0, 1.0, 1.0, (1.0 - k) * 0.9 * a))
			var fs := int(26.0 * s * (1.0 + k * 0.5))
			draw_string(font, Vector2(pos.x - 40.0, pos.y + float(fs) * 0.34), GameState.NOTE_NAMES[note], HORIZONTAL_ALIGNMENT_CENTER, 80.0, fs, Color(1, 1, 1, (1.0 - k) * a))
		_draw_bead(pos, R * lerpf(0.9, 0.42, ek), col, a)

	func _draw_bead(pos: Vector2, r: float, col: Color, a: float) -> void:
		for i in 3:
			draw_circle(pos, r * (2.3 - float(i) * 0.4), Color(col.r, col.g, col.b, 0.09 * a))
		draw_circle(pos, r, Color(col.lightened(0.25).r, col.lightened(0.25).g, col.lightened(0.25).b, 0.95 * a))
		draw_circle(pos - Vector2(r * 0.25, r * 0.3), r * 0.38, Color(1, 1, 1, 0.55 * a))

	## A finished combo: the beads stream into the creature, then burst into
	## a ring of light.
	func _draw_finale() -> void:
		var t := _fin_t
		var n := _fin_seq.size()
		var s := _fin_scale
		var R := 25.0 * s
		var gather := clampf(t / 0.28, 0.0, 1.0)
		var ge := gather * gather
		if gather < 1.0:
			for k in n:
				var col: Color = GameState.NOTE_COLORS[int(_fin_seq[k])]
				var from := _slot(k, n, s, _fin_center)
				var pos := from.lerp(_fin_anchor, ge)
				_draw_bead(pos, R * 0.42 * (1.0 - ge * 0.3), col.lerp(Color(1.0, 0.95, 0.8), ge), 1.0)
				# a short streak behind each bead
				draw_line(pos, from.lerp(_fin_anchor, maxf(ge - 0.25, 0.0)), Color(col.r, col.g, col.b, 0.5 * (1.0 - ge)), 3.0 * s, true)
		else:
			var b := clampf((t - 0.28) / (ComboS.DONE_TIME - 0.28), 0.0, 1.0)
			var eb := 1.0 - pow(1.0 - b, 2.0)
			var fa := 1.0 - b
			draw_circle(_fin_anchor, (20.0 + eb * 30.0) * s, Color(1.0, 0.95, 0.8, 0.35 * fa))
			draw_arc(_fin_anchor, (24.0 + eb * 140.0) * s, 0.0, TAU, 64, Color(1.0, 0.88, 0.55, fa), (6.0 - b * 5.0) * s, true)
			draw_arc(_fin_anchor, (14.0 + eb * 90.0) * s, 0.0, TAU, 64, Color(1.0, 1.0, 1.0, 0.8 * fa), 2.5 * s, true)
			for q in 12:
				var dir := Vector2.from_angle(float(q) * TAU / 12.0)
				var r0 := (30.0 + eb * 110.0) * s
				draw_line(_fin_anchor + dir * r0, _fin_anchor + dir * (r0 + 26.0 * s * fa), Color(1.0, 0.95, 0.8, fa), 2.4 * s, true)


var _fps_label: Label


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k != null and k.pressed and not k.echo and k.physical_keycode == KEY_F3:
		_fps_label.visible = not _fps_label.visible


func _ready() -> void:
	add_to_group("hud")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UI.theme()
	_fps_label = Label.new()
	_fps_label.position = Vector2(16, 4)
	_fps_label.add_theme_font_size_override("font_size", 16)
	_fps_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.85))
	_fps_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_fps_label.add_theme_constant_override("outline_size", 4)
	_fps_label.visible = false
	_fps_label.z_index = 100
	add_child(_fps_label)

	_game_ui = Control.new()
	_game_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_game_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_game_ui)

	# top-left: Harmony
	var tl := VBoxContainer.new()
	tl.position = Vector2(36, 26)
	tl.add_child(UI.label("HARMONY", 15, UI.bold(), Color(UI.GOLD.r, UI.GOLD.g, UI.GOLD.b, 0.85)))
	_pips = HarmonyPips.new()
	tl.add_child(_pips)
	(_pips as HarmonyPips).value = GameState.harmony
	(_pips as HarmonyPips).max_value = GameState.max_harmony()
	_game_ui.add_child(tl)

	# top-right: note counter
	_counter = UI.label("", 22, UI.bold())
	_counter.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_counter.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_counter.offset_left = -420
	_counter.offset_right = -36
	_counter.offset_top = 28
	_counter.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	_game_ui.add_child(_counter)

	# top-right, under the counter: the minimap
	_map_holder = Control.new()
	_map_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_game_ui.add_child(_map_holder)
	_map_holder.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_map_holder.offset_left = -266
	_map_holder.offset_right = -36
	_map_holder.offset_top = 68
	_map_holder.offset_bottom = 298
	var mask := Panel.new()
	mask.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var round_box := StyleBoxFlat.new()
	round_box.bg_color = Color(0.05, 0.1, 0.07, 0.9)
	round_box.set_corner_radius_all(115)
	round_box.anti_aliasing = true
	mask.add_theme_stylebox_override("panel", round_box)
	mask.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	_map_holder.add_child(mask)
	mask.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_map = MiniMap.new()
	mask.add_child(_map)
	_map.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var rim := MapRim.new()
	_map_holder.add_child(rim)
	rim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var map_hint := UI.label("[M]  Map", 15, UI.bold(), Color(1, 1, 1, 0.55))
	map_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_map_holder.add_child(map_hint)
	map_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	map_hint.offset_top = 4
	map_hint.offset_bottom = 26

	# bottom: the flute's note bar
	var bottom := VBoxContainer.new()
	bottom.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	bottom.grow_horizontal = Control.GROW_DIRECTION_BOTH
	bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bottom.offset_bottom = -18
	bottom.alignment = BoxContainer.ALIGNMENT_END
	bottom.add_theme_constant_override("separation", 4)
	_game_ui.add_child(bottom)
	_prompt = UI.label("", 24, UI.bold())
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	_prompt.add_theme_constant_override("shadow_offset_y", 2)
	bottom.add_child(_prompt)
	# the instrument's note bar: emblem, Empowered Chord, the seven notes, the wind
	var ibar := InstrumentBar.new()
	_bar = ibar
	_empower = ibar
	bottom.add_child(ibar)
	# (these labels only hold text the bar reads; the bar draws everything)
	_inst_label = UI.label("FLUTE", 20, UI.bold())
	_inst_label.visible = false
	ibar.add_child(_inst_label)
	_inst_hint = UI.label("", 14, UI.bold())
	_inst_hint.visible = false
	ibar.add_child(_inst_hint)
	_wind = UI.label("", 16, UI.bold())
	_wind.visible = false
	ibar.add_child(_wind)
	ibar.wind_label = _wind
	_bow_meter = BowMeter.new()
	_bow_meter.visible = false
	ibar.add_child(_bow_meter)
	_bow_meter.position = Vector2(InstrumentBar.WIND_X + 92.0, InstrumentBar.H - 6.0) * InstrumentBar.S

	# the boss's health (top centre, hidden until a fight)
	_boss_bar = BossBar.new()
	_boss_bar.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_boss_bar.offset_left = -320
	_boss_bar.offset_right = 320
	_boss_bar.offset_top = 20
	_boss_bar.offset_bottom = 74
	_boss_bar.visible = false
	_game_ui.add_child(_boss_bar)

	# crosshair
	_crosshair = Crosshair.new()
	_crosshair.set_anchors_preset(Control.PRESET_CENTER)
	_crosshair.offset_left = -40
	_crosshair.offset_top = -40
	_crosshair.offset_right = 40
	_crosshair.offset_bottom = 40
	GameState.note_landed.connect(_on_note_landed)
	_game_ui.add_child(_crosshair)

	# the combo of the enemy you're fighting
	_combo_view = ComboView.new()
	_combo_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_game_ui.add_child(_combo_view)
	# the tuning gauge, the bow's stroke and the harp's flick
	_play_meter = PlayMeter.new()
	_play_meter.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_game_ui.add_child(_play_meter)

	# help panel (right side)
	_help = PanelContainer.new()
	_help.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	_help.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_help.grow_vertical = Control.GROW_DIRECTION_BOTH
	_help.offset_right = -30
	_help.add_theme_stylebox_override("panel", UI.flat(Color(0.03, 0.08, 0.05, 0.6), UI.GOLD_DIM, 1, 14, 20.0, 16.0))
	var hv := VBoxContainer.new()
	hv.add_theme_constant_override("separation", 4)
	_help.add_child(hv)
	hv.add_child(UI.label("CONTROLS", 15, UI.bold(), UI.GOLD))
	for line in ["WASD  move   ·   Shift  sprint", "Space  jump (again in mid-air: double jump)", "C / Ctrl  dash   ·   M  map", "Click / F  play note", "1-7  play the notes (Classic)  ·  1-4  finger holes (Fingerings)", "Wheel  choose a note (Classic / gamepad)", "Tuning: mouse up / down until the pitch gauge reads IN TUNE", "Q  wind platform (mid-air)", "V  switch instrument   ·   Tab  target enemy", "Hold right-click  zoom in", "Violin: hold click and sweep the mouse to bow", "R  flute: wind  ·  harp: sweep  ·  violin: fog shield", "Enemies: play their combo of notes, in order", "E  interact   ·   Esc  pause", "H  hide this panel"]:
		hv.add_child(UI.label(line, 17, null, Color(1, 1, 1, 0.8)))
	_game_ui.add_child(_help)

	# messages (top centre)
	_message_panel = PanelContainer.new()
	_message_panel.add_theme_stylebox_override("panel", UI.flat(Color(0.03, 0.08, 0.05, 0.78), UI.GOLD_DIM, 1, 14, 26.0, 14.0))
	_message_panel.modulate.a = 0.0
	_message_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_message_label = UI.label("", 23)
	_message_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message_label.custom_minimum_size = Vector2(0, 0)
	_message_panel.add_child(_message_label)
	var msg_row := HBoxContainer.new()
	msg_row.alignment = BoxContainer.ALIGNMENT_CENTER
	msg_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(msg_row)
	msg_row.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	msg_row.offset_top = 92
	msg_row.add_child(_message_panel)

	# region title card
	_title_box = VBoxContainer.new()
	_title_box.modulate.a = 0.0
	_title_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_subtitle = UI.label("", 26, UI.italic(), UI.GOLD)
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title = UI.label("", 84, UI.bold())
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	_title.add_theme_constant_override("shadow_offset_y", 4)
	_title.add_theme_color_override("font_outline_color", Color(0.1, 0.06, 0.02, 0.5))
	_title.add_theme_constant_override("outline_size", 6)
	_title_box.add_child(_subtitle)
	_title_box.add_child(_title)
	add_child(_title_box)
	_title_box.set_anchors_and_offsets_preset(Control.PRESET_HCENTER_WIDE)
	_title_box.offset_top = -190
	_title_box.offset_bottom = -40

	_flash = ColorRect.new()
	_flash.color = Color(1, 1, 1, 0)
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_flash)
	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 0)
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fade)

	GameState.message.connect(show_message)
	GameState.notes_changed.connect(_refresh)
	GameState.harmony_changed.connect(_on_harmony)
	GameState.region_restored.connect(_refresh)
	GameState.settings_changed.connect(_apply_map_setting)
	GameState.objectives_changed.connect(_refresh)
	GameState.instrument_changed.connect(func(_w: String) -> void: _refresh_instrument())
	set_game_ui_visible(false)
	_refresh()


var _player: Node
var _bow_meter: Control
var _boss_bar: Control
var _combo_view: Control
var _play_meter: Control
var _empower: Control


func show_boss(boss_name: String) -> void:
	var b := _boss_bar as BossBar
	b.title = boss_name
	b.value = 1.0
	b.trail = 1.0
	b.visible = true
	b.modulate.a = 0.0
	create_tween().tween_property(b, "modulate:a", 1.0, 0.8)


func set_boss_hp(frac: float) -> void:
	(_boss_bar as BossBar).value = clampf(frac, 0.0, 1.0)


func hide_boss() -> void:
	var tw := create_tween()
	tw.tween_property(_boss_bar, "modulate:a", 0.0, 1.2)
	tw.tween_callback(func() -> void: _boss_bar.visible = false)


func _on_note_landed(_pos: Vector3, creature: bool) -> void:
	(_crosshair as Crosshair).hit_t = 1.0
	(_crosshair as Crosshair).hit_creature = creature


func set_player(player: Node) -> void:
	_player = player
	player.connect("prompt_changed", _on_prompt)
	player.connect("selected_note_changed", _on_selected)
	player.connect("wind_ready_changed", _on_wind)
	(_map as MiniMap).player = player as Node3D
	(_combo_view as ComboView).player = player
	_play_meter.set("player", player)
	_bar.set("player", player)
	_bar.set("selected", int(player.get("selected_note")))
	_on_wind(true)


func set_world(forest: Node) -> void:
	_world = forest
	var mm := _map as MiniMap
	mm.forest = forest
	mm.tex = forest.get("map_texture")
	mm.markers = forest.call("map_markers")
	var r = forest.get("map_rect")
	if r is Rect2:
		mm.rect = r
	_explore = WorldMap.Exploration.new()
	_explore.setup(GameState.region, mm.rect)
	mm.explore = _explore
	_full_map = WorldMap.FullMap.new()
	_full_map.visible = false
	add_child(_full_map)
	_full_map.tex = mm.tex
	_full_map.explore = _explore
	_full_map.markers = mm.markers
	_full_map.player = _player as Node3D
	_full_map.world = forest
	_apply_map_setting()
	_refresh()


## M: the full map of what you've explored.
func open_map() -> void:
	if _full_map == null:
		return
	_full_map.player = _player as Node3D
	_full_map.objective = _counter.text
	_full_map.open()
	_game_ui.visible = false
	Audio.play("click", -6.0)


func close_map() -> void:
	if _full_map == null:
		return
	_full_map.visible = false
	_game_ui.visible = true
	if _explore != null:
		_explore.save()
	Audio.play("click", -8.0)


func is_map_open() -> bool:
	return _full_map != null and _full_map.visible


func _exit_tree() -> void:
	if _explore != null:
		_explore.save()


func _apply_map_setting() -> void:
	if _map_holder != null:
		_map_holder.visible = bool(GameState.settings.get("minimap", true))


func set_game_ui_visible(on: bool) -> void:
	_game_ui.visible = on


func _process(delta: float) -> void:
	if _explore != null and _player != null and is_instance_valid(_player) and GameState.in_game and not get_tree().paused:
		var pp := (_player as Node3D).global_position
		_explore.reveal(Vector2(pp.x, pp.z), delta)
	if _player != null and is_instance_valid(_player) and _crosshair != null:
		var ch := _crosshair as Crosshair
		ch.aim = float(_player.call("get_aim"))
		var tgt = _player.get("aim_target")
		var want := 1.0 if (tgt != null and is_instance_valid(tgt)) else 0.0
		ch.locked = move_toward(ch.locked, want, delta * 8.0)
		if want > 0.0:
			var hostile: bool = (tgt as Node).has_method("is_hostile") and (tgt as Node).call("is_hostile")
			var sel: int = int(_player.get("selected_note"))
			ch.lock_color = Color(1.0, 0.42, 0.38) if hostile else (GameState.NOTE_COLORS[sel] as Color).lightened(0.35)
	if _player != null and is_instance_valid(_player) and _bow_meter != null:
		var violin := GameState.instrument == "violin"
		_bow_meter.visible = violin
		if violin:
			var bm := _bow_meter as BowMeter
			bm.value = float(_player.get("bow"))
			bm.shielded = bool(_player.get("shielded"))
			bm.resting = float(_player.get("_bow_rest")) > 0.0
			_wind.text = "SHIELD UP" if bm.shielded else "R  SHIELD"
			_wind.modulate.a = 1.0 if bm.value > 0.15 else 0.45
	if _player != null and is_instance_valid(_player) and GameState.instrument == "trumpet":
		var fcd := float(_player.get("fanfare_cd"))
		_wind.text = "R  FANFARE" if fcd <= 0.0 else "FANFARE  %d" % ceili(fcd)
		_wind.modulate.a = 1.0 if fcd <= 0.0 else 0.5
	if _fps_label != null and _fps_label.visible:
		_fps_label.text = "%d FPS  ·  %.1f ms" % [Engine.get_frames_per_second(), 1000.0 / maxf(Engine.get_frames_per_second(), 1.0)]
	if _message_t > 0.0:
		_message_t -= delta
		if _message_t <= 0.0:
			var tw := create_tween()
			tw.tween_property(_message_panel, "modulate:a", 0.0, 0.6)


func _unhandled_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k != null and k.pressed and not k.echo and k.physical_keycode == KEY_H and _game_ui.visible:
		_help.visible = not _help.visible


func _refresh() -> void:
	var n := GameState.found_count()
	_counter.text = "Notes of C major   %d / 7" % n
	if GameState.restored:
		_counter.text = "The Verdant Forest is restored"
	if _world != null and is_instance_valid(_world) and _world.has_method("objective_text"):
		_counter.text = _world.call("objective_text")
	_bar.queue_redraw()
	_refresh_instrument()


func _refresh_instrument() -> void:
	if _inst_label == null:
		return
	_inst_label.text = GameState.instrument.to_upper()
	var owned := GameState.instruments()
	if owned.size() > 1:
		var k := owned.find(GameState.instrument)
		_inst_hint.text = "[%s]  %s" % [GameState.binding_text("switch_instrument"), owned[(k + 1) % owned.size()]]
	else:
		_inst_hint.text = ""
	_on_wind(_wind_ready)


func _on_harmony(value: int, max_value: int) -> void:
	var pips := _pips as HarmonyPips
	if value < pips.value:
		pips.pulse = 1.0
	pips.value = value
	pips.max_value = max_value
	pips.custom_minimum_size.x = maxf(220.0, 24.0 + max_value * 40.0)
	pips.queue_redraw()


func _on_prompt(text: String) -> void:
	_prompt.text = "" if text == "" else "[E]  " + text


func _on_selected(i: int) -> void:
	_bar.set("selected", i)


func _on_wind(available: bool) -> void:
	_wind_ready = available
	if GameState.instrument == "harp":
		_wind.text = "R  SWEEP"
		_wind.modulate.a = 0.85
		return
	if GameState.instrument == "violin":
		return
	_wind.text = "WIND READY" if available else "WIND SPENT"
	_wind.modulate.a = 1.0 if available else 0.4


func show_message(text: String, duration: float = 3.5) -> void:
	_message_label.text = text
	# every message box stays up one second longer than asked, so there is
	# time to read it
	_message_t = duration + 1.0
	var tw := create_tween()
	tw.tween_property(_message_panel, "modulate:a", 1.0, 0.25)


func show_title(title: String, subtitle: String, hold: float = 3.5) -> void:
	_title.text = title
	_subtitle.text = subtitle
	var tw := create_tween()
	tw.tween_property(_title_box, "modulate:a", 1.0, 1.2)
	tw.tween_interval(hold)
	tw.tween_property(_title_box, "modulate:a", 0.0, 1.5)


func fade_to(alpha: float, time: float) -> Tween:
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", alpha, time)
	return tw


func flash_white(strength: float = 0.7) -> void:
	var tw := create_tween()
	tw.tween_property(_flash, "color:a", strength, 0.12)
	tw.tween_property(_flash, "color:a", 0.0, 0.5)
