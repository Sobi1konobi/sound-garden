extends Control
## The playing-technique overlay beside the crosshair:
##  - the tuning gauge while a flute or trumpet note is held (a marker that
##    has to be brought into the gold band before letting go, and the breath
##    left under it),
##  - the violin bow's stroke (where the bow is along its length, and how
##    hard it's moving),
##  - the harp's "flick" prompt while a note waits to be plucked.

const RANGE_ST := 1.3      # semitones from the centre to the gauge's ends
const GAUGE_H := 190.0
const GAUGE_W := 16.0

var player: Node
var font: Font
var _t := 0.0
var _tune_a := 0.0
var _bow_a := 0.0
var _pluck_a := 0.0
var _last_off := 0.0
var _last_zone := 0.15
var _last_note := 0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	font = load("res://fonts/Cardo-Bold.ttf")


func _process(delta: float) -> void:
	_t += delta
	var ok := player != null and is_instance_valid(player) and GameState.in_game
	var tuning := ok and bool(player.get("tuning"))
	var bowing := ok and GameState.instrument == "violin" and bool(GameState.settings.get("string_strokes", true)) \
		and int(player.get("_bow_note")) >= 0
	var plucking := ok and int(player.get("pluck_note")) >= 0
	if tuning:
		_last_off = float(player.get("tune_off"))
		_last_zone = float(player.get("tune_zone"))
		_last_note = int(player.get("tune_note"))
	_tune_a = move_toward(_tune_a, 1.0 if tuning else 0.0, delta * (12.0 if tuning else 5.0))
	_bow_a = move_toward(_bow_a, 1.0 if bowing else 0.0, delta * 6.0)
	_pluck_a = move_toward(_pluck_a, 1.0 if plucking else 0.0, delta * (14.0 if plucking else 6.0))
	queue_redraw()


func _draw() -> void:
	var c := get_viewport_rect().size * 0.5
	if _tune_a > 0.01:
		_draw_tuning(c + Vector2(170.0, 40.0), _tune_a)
	if _bow_a > 0.01 and player != null and is_instance_valid(player):
		_draw_bow(c + Vector2(0.0, 92.0), _bow_a)
	if _pluck_a > 0.01:
		_draw_pluck(c, _pluck_a)


func _text(pos: Vector2, txt: String, fs: int, col: Color, w: float = 160.0) -> void:
	draw_string_outline(font, pos - Vector2(w * 0.5, 0), txt, HORIZONTAL_ALIGNMENT_CENTER, w, fs, 5, Color(0, 0, 0, 0.6 * col.a))
	draw_string(font, pos - Vector2(w * 0.5, 0), txt, HORIZONTAL_ALIGNMENT_CENTER, w, fs, col)


func _draw_tuning(c: Vector2, a: float) -> void:
	var px := GAUGE_H * 0.5 / RANGE_ST
	var rect := Rect2(c.x - GAUGE_W * 0.5, c.y - GAUGE_H * 0.5, GAUGE_W, GAUGE_H)
	draw_rect(rect.grow(3.0), Color(0, 0, 0, 0.55 * a))
	draw_rect(rect, Color(0.08, 0.07, 0.1, 0.85 * a))
	# the in-tune band, brighter at its heart
	var zh := _last_zone * px
	var in_tune := absf(_last_off) <= _last_zone
	var band := Color(1.0, 0.82, 0.3, (0.55 + (0.3 * (0.5 + 0.5 * sin(_t * 10.0)) if in_tune else 0.0)) * a)
	draw_rect(Rect2(rect.position.x, c.y - zh, GAUGE_W, zh * 2.0), band)
	draw_rect(Rect2(rect.position.x, c.y - zh * 0.4, GAUGE_W, zh * 0.8), Color(1.0, 0.95, 0.7, 0.5 * a))
	# semitone ticks
	for k in [-1, 1]:
		var y: float = c.y - float(k) * px
		draw_line(Vector2(rect.position.x - 4.0, y), Vector2(rect.end.x + 4.0, y), Color(1, 1, 1, 0.3 * a), 1.0)
	# the marker: where the note sits now (sharp is up)
	var my := clampf(c.y - _last_off * px, rect.position.y, rect.end.y)
	var ncol: Color = GameState.NOTE_COLORS[clampi(_last_note, 0, GameState.NOTE_COUNT - 1)]
	var mc := ncol.lightened(0.3) if not in_tune else Color(1.0, 0.97, 0.8)
	draw_line(Vector2(rect.position.x - 9.0, my), Vector2(rect.end.x + 9.0, my), Color(0, 0, 0, 0.6 * a), 7.0, true)
	draw_line(Vector2(rect.position.x - 8.0, my), Vector2(rect.end.x + 8.0, my), Color(mc.r, mc.g, mc.b, a), 4.0, true)
	var tri := PackedVector2Array([Vector2(rect.position.x - 9.0, my - 6.0), Vector2(rect.position.x - 1.0, my), Vector2(rect.position.x - 9.0, my + 6.0)])
	draw_colored_polygon(tri, Color(mc.r, mc.g, mc.b, a))
	# the note's name, and which way to push
	if _last_note >= 0 and _last_note < GameState.NOTE_COUNT:
		_text(Vector2(c.x, rect.position.y - 14.0), GameState.NOTE_NAMES[_last_note], 22, Color(ncol.lightened(0.5).r, ncol.lightened(0.5).g, ncol.lightened(0.5).b, a), 80.0)
	var label := "IN TUNE" if in_tune else ("SHARP: down" if _last_off > 0.0 else "FLAT: up")
	var lc := Color(1.0, 0.9, 0.5, a) if in_tune else Color(1, 1, 1, 0.8 * a)
	_text(Vector2(c.x + 70.0, my + 6.0), label, 16, lc, 120.0)
	# breath left
	if player != null and is_instance_valid(player):
		var left := float(player.call("breath_left"))
		var by := rect.end.y + 12.0
		draw_rect(Rect2(c.x - 26.0, by, 52.0, 5.0), Color(0, 0, 0, 0.55 * a))
		var bc := Color(0.6, 0.9, 1.0, a) if left > 0.3 else Color(1.0, 0.45, 0.35, a)
		draw_rect(Rect2(c.x - 26.0, by, 52.0 * left, 5.0), bc)
		_text(Vector2(c.x, by + 20.0), "breath", 12, Color(1, 1, 1, 0.5 * a), 80.0)


func _draw_bow(c: Vector2, a: float) -> void:
	var w := 240.0
	var stroke := float(player.get("bow_stroke"))
	var energy := float(player.get("bow_energy"))
	var y := c.y
	draw_line(Vector2(c.x - w * 0.5 - 2.0, y), Vector2(c.x + w * 0.5 + 2.0, y), Color(0, 0, 0, 0.55 * a), 8.0, true)
	draw_line(Vector2(c.x - w * 0.5, y), Vector2(c.x + w * 0.5, y), Color(0.78, 0.6, 1.0, (0.35 + 0.5 * energy) * a), 4.0, true)
	# the ends glow red when the bow is nearly out of stroke
	for side in [-1.0, 1.0]:
		var near := clampf((stroke * side - 0.75) / 0.25, 0.0, 1.0)
		draw_circle(Vector2(c.x + side * w * 0.5, y), 5.0, Color(1.0, 0.4, 0.35, (0.3 + 0.7 * near) * a))
	var x := c.x + stroke * w * 0.5
	draw_line(Vector2(x, y - 13.0), Vector2(x, y + 13.0), Color(0, 0, 0, 0.6 * a), 6.0, true)
	draw_line(Vector2(x, y - 12.0), Vector2(x, y + 12.0), Color(1.0, 0.95, 1.0, a), 3.0, true)
	if energy < 0.2:
		_text(Vector2(c.x, y + 26.0), "<   sweep to bow   >", 14, Color(1, 1, 1, 0.65 * a), 220.0)


func _draw_pluck(c: Vector2, a: float) -> void:
	var wob := sin(_t * 18.0) * 4.0
	var col := Color(0.6, 0.9, 1.0, a)
	for side in [-1.0, 1.0]:
		var x: float = c.x + side * (70.0 + wob)
		var tri := PackedVector2Array([Vector2(x + side * 12.0, c.y), Vector2(x - side * 6.0, c.y - 11.0), Vector2(x - side * 6.0, c.y + 11.0)])
		draw_colored_polygon(tri, col)
	_text(Vector2(c.x, c.y + 64.0), "FLICK TO PLUCK", 16, Color(0.75, 0.95, 1.0, a), 200.0)
