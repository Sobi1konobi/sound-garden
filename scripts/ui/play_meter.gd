extends Control
## The playing-technique overlay beside the crosshair:
##  - the breath left while a wind note is held and tuned (the tuning itself
##    shows on the note bar's pitch gauge),
##  - the violin bow's stroke (where the bow is along its length, and how
##    hard it's moving),
##  - the harp's "flick" prompt while a note waits to be plucked.

var player: Node
var font: Font
var _t := 0.0
var _tune_a := 0.0
var _bow_a := 0.0
var _pluck_a := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	font = load("res://fonts/Cardo-Bold.ttf")


func _process(delta: float) -> void:
	_t += delta
	var ok := player != null and is_instance_valid(player) and GameState.in_game
	var tuning := ok and bool(player.get("tuning")) and GameState.instrument in ["flute", "trumpet"]
	var bowing := ok and GameState.instrument == "violin" and bool(GameState.settings.get("string_strokes", true)) \
		and int(player.get("_bow_note")) >= 0
	var plucking := ok and int(player.get("pluck_note")) >= 0
	_tune_a = move_toward(_tune_a, 1.0 if tuning else 0.0, delta * (12.0 if tuning else 5.0))
	_bow_a = move_toward(_bow_a, 1.0 if bowing else 0.0, delta * 6.0)
	_pluck_a = move_toward(_pluck_a, 1.0 if plucking else 0.0, delta * (14.0 if plucking else 6.0))
	queue_redraw()


func _draw() -> void:
	var c := get_viewport_rect().size * 0.5
	if _tune_a > 0.01 and player != null and is_instance_valid(player):
		_draw_breath(c + Vector2(0.0, 70.0), _tune_a)
	if _bow_a > 0.01 and player != null and is_instance_valid(player):
		_draw_bow(c + Vector2(0.0, 92.0), _bow_a)
	if _pluck_a > 0.01:
		_draw_pluck(c, _pluck_a)


func _text(pos: Vector2, txt: String, fs: int, col: Color, w: float = 160.0) -> void:
	draw_string_outline(font, pos - Vector2(w * 0.5, 0), txt, HORIZONTAL_ALIGNMENT_CENTER, w, fs, 5, Color(0, 0, 0, 0.6 * col.a))
	draw_string(font, pos - Vector2(w * 0.5, 0), txt, HORIZONTAL_ALIGNMENT_CENTER, w, fs, col)


## A small breath bar under the crosshair while a wind note is held.
func _draw_breath(c: Vector2, a: float) -> void:
	var left := float(player.call("breath_left"))
	draw_rect(Rect2(c.x - 40.0, c.y, 80.0, 5.0), Color(0, 0, 0, 0.55 * a))
	var bc := Color(0.6, 0.9, 1.0, a) if left > 0.3 else Color(1.0, 0.45, 0.35, a)
	draw_rect(Rect2(c.x - 40.0, c.y, 80.0 * left, 5.0), bc)
	_text(Vector2(c.x, c.y + 20.0), "breath", 12, Color(1, 1, 1, 0.5 * a), 80.0)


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
