extends Control
## The title screen. Behind it, a slow slideshow of the regions you have
## discovered: the live view over the Verdant Forest, then views captured
## the first time you reached each region, drifting (a slow pan and zoom)
## and dissolving one into the next. Golden notes float up over it all.

signal play_pressed
signal character_pressed
signal settings_pressed
signal quit_pressed
signal highlands_pressed
signal swamp_pressed
signal ocean_pressed

const UI := preload("res://scripts/ui/ui_theme.gd")
const SLIDE_DIR := "user://slides2"
const OLD_SLIDE_DIR := "user://slides"   # the first, ghosted set; cleared away
const HOLD := 7.5
const BLEND := 2.6

var _content: Control
var _buttons: Array[Button] = []
var _title: Label
var _eyebrow: Label
var _marker: NoteMarker
var _underline: ColorRect
var _caption: Label
var _caption_key: Label
var _dots: SlideDots

# slideshow
var _slides: Array = []          # [region, path or "" for the live view]
var _layers: Array[TextureRect] = []
var _front := 0
var _slide_i := 0
var _slide_t := 0.0
var _kb: Array = [{}, {}]        # Ken Burns state per layer
var _live := true
var _cache := {}


## Little golden notes drifting up the screen, at three depths: small and
## faint far away, larger, brighter and glowing up close. Now and then one
## catches the light and sparkles.
class NoteDrift extends Control:
	var notes: Array = []
	var _rng := RandomNumberGenerator.new()
	var _t := 0.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		for i in 38:
			notes.append(_new_note(true))

	func _new_note(anywhere: bool) -> Dictionary:
		var vp := get_viewport_rect().size
		var depth := _rng.randf()
		return {
			"pos": Vector2(_rng.randf() * vp.x, (_rng.randf() if anywhere else 1.05) * vp.y),
			"speed": lerpf(10.0, 42.0, depth),
			"size": lerpf(5.0, 17.0, depth * depth),
			"phase": _rng.randf() * TAU,
			"alpha": lerpf(0.14, 0.62, depth),
			"depth": depth,
			"kind": _rng.randi() % 3,       # 0 quarter, 1 eighth, 2 beamed pair
			"tilt": _rng.randf_range(-0.25, 0.25),
			"spark": _rng.randf_range(4.0, 14.0),
		}

	func _process(delta: float) -> void:
		_t += delta
		var vp := get_viewport_rect().size
		for i in notes.size():
			var n: Dictionary = notes[i]
			n["pos"] += Vector2(sin(n["phase"] + _t * 0.5 + n["pos"].y * 0.006) * 16.0 * delta * (0.5 + n["depth"]), -n["speed"] * delta)
			n["spark"] -= delta
			if n["spark"] < -0.6:
				n["spark"] = _rng.randf_range(5.0, 16.0)
			var pos: Vector2 = n["pos"]
			if pos.y < -60.0:
				var fresh := _new_note(false)
				fresh["pos"] = Vector2(_rng.randf() * vp.x, vp.y + 40.0)
				notes[i] = fresh
		queue_redraw()

	func _draw() -> void:
		var gold := Color(1.0, 0.85, 0.52)
		for n in notes:
			var p: Vector2 = n["pos"]
			var s: float = n["size"]
			var a: float = n["alpha"] * (0.85 + 0.15 * sin(_t * 1.3 + n["phase"]))
			var c := Color(gold.r, gold.g, gold.b, a)
			var sway: float = n["tilt"] + sin(_t * 0.8 + n["phase"]) * 0.12
			draw_set_transform(p, sway, Vector2.ONE)
			if n["depth"] > 0.55:
				# a soft glow behind the nearer notes
				for r in 3:
					draw_circle(Vector2(s * 0.5, -s * 1.2), s * (2.6 - r * 0.6), Color(1.0, 0.8, 0.45, a * 0.05))
			_draw_note(s, c, n["kind"])
			var sp: float = n["spark"]
			if sp < 0.0:
				var k := 1.0 - absf(sp + 0.3) / 0.3
				var ln := s * 1.6 * k
				var sc := Color(1.0, 0.97, 0.85, a * 1.4 * k)
				draw_line(Vector2(-ln, 0), Vector2(ln, 0), sc, 1.4, true)
				draw_line(Vector2(0, -ln), Vector2(0, ln), sc, 1.4, true)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	func _draw_note(s: float, c: Color, kind: int) -> void:
		_head(Vector2.ZERO, s, c)
		draw_line(Vector2(s * 0.68, -s * 0.1), Vector2(s * 0.68, -s * 3.2), c, maxf(s * 0.16, 1.2), true)
		if kind == 1:
			var flag := PackedVector2Array([Vector2(s * 0.68, -s * 3.2), Vector2(s * 1.5, -s * 2.4), Vector2(s * 1.35, -s * 1.7), Vector2(s * 0.68, -s * 2.5)])
			draw_colored_polygon(flag, c)
		elif kind == 2:
			_head(Vector2(s * 1.9, -s * 0.45), s, c)
			draw_line(Vector2(s * 2.58, -s * 0.55), Vector2(s * 2.58, -s * 3.65), c, maxf(s * 0.16, 1.2), true)
			draw_colored_polygon(PackedVector2Array([Vector2(s * 0.68, -s * 3.2), Vector2(s * 2.58, -s * 3.65), Vector2(s * 2.58, -s * 3.2), Vector2(s * 0.68, -s * 2.75)]), c)

	func _head(o: Vector2, s: float, c: Color) -> void:
		var pts := PackedVector2Array()
		for k in 16:
			var a := float(k) / 16.0 * TAU
			var v := Vector2(cos(a) * s * 0.72, sin(a) * s * 0.5).rotated(-0.38)
			pts.append(o + v)
		draw_colored_polygon(pts, c)


## The golden staff under the title: five lines that ripple slowly, with
## notes that glow as a light runs along them.
class StaffFlourish extends Control:
	var t := 0.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(600, 50)

	func _process(delta: float) -> void:
		t += delta
		queue_redraw()

	func _draw() -> void:
		var w := size.x
		for i in 5:
			var y := 6.0 + i * 8.0
			var pts := PackedVector2Array()
			var cols := PackedColorArray()
			for k in 61:
				var x := w * k / 60.0
				pts.append(Vector2(x, y + sin(x * 0.012 + t * 0.8 + i * 0.3) * 3.0))
				var fade := smoothstep(0.0, 0.12, float(k) / 60.0) * smoothstep(1.0, 0.7, float(k) / 60.0)
				cols.append(Color(0.96, 0.8, 0.45, 0.6 * fade))
			draw_polyline_colors(pts, cols, 1.4, true)
		var heads := [[0.12, 3], [0.22, 2], [0.32, 4], [0.42, 1], [0.52, 3], [0.6, 2]]
		var run := fmod(t * 0.22, 1.4)
		for h in heads:
			var x: float = w * h[0]
			var y: float = 6.0 + h[1] * 8.0 + sin(x * 0.012 + t * 0.8) * 3.0
			var glow := exp(-pow((run - h[0]) * 9.0, 2.0))
			var c := Color(1.0, 0.86, 0.55, 0.85).lerp(Color(1.0, 0.97, 0.85, 1.0), glow)
			if glow > 0.05:
				draw_circle(Vector2(x, y), 14.0, Color(1.0, 0.85, 0.5, 0.18 * glow))
			draw_set_transform(Vector2(x, y), -0.38, Vector2(1.35, 0.9))
			draw_circle(Vector2.ZERO, 4.6, c)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			draw_line(Vector2(x + 5.5, y), Vector2(x + 5.5, y - 24.0), c, 1.6, true)
		# a treble clef-ish flourish at the start
		var clef := PackedVector2Array()
		for k in 40:
			var a := float(k) / 39.0 * TAU * 1.6
			var r := 10.0 - k * 0.18
			clef.append(Vector2(-14.0 + cos(a) * r * 0.7, 22.0 + sin(a) * r))
		draw_polyline(clef, Color(1.0, 0.86, 0.55, 0.75), 2.0, true)


## A golden quarter note that glides to whichever menu item is hovered.
class NoteMarker extends Control:
	var t := 0.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size = Vector2(30, 40)

	func _process(delta: float) -> void:
		t += delta
		queue_redraw()

	func _draw() -> void:
		var c := Color(1.0, 0.86, 0.52, 0.95)
		var bob := sin(t * 3.0) * 2.0
		for r in 3:
			draw_circle(Vector2(10, 28 + bob), 14.0 - r * 3.5, Color(1.0, 0.8, 0.45, 0.06))
		draw_set_transform(Vector2(10, 28 + bob), -0.38, Vector2(1.35, 0.92))
		draw_circle(Vector2.ZERO, 6.5, c)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		draw_line(Vector2(17.5, 27 + bob), Vector2(17.5, 2 + bob), c, 2.2, true)
		draw_colored_polygon(PackedVector2Array([Vector2(17.5, 2 + bob), Vector2(26, 10 + bob), Vector2(24.5, 16 + bob), Vector2(17.5, 9 + bob)]), c)


## Little dots under the caption, one per slide; the current one is gold.
class SlideDots extends Control:
	var count := 1
	var current := 0
	var progress := 0.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var start := size.x - count * 22.0
		for i in count:
			var x := start + i * 22.0
			var on := i == current
			draw_circle(Vector2(x + 5, 6), 4.0 if on else 3.0, Color(1.0, 0.86, 0.55, 0.95 if on else 0.35))
			if on:
				draw_arc(Vector2(x + 5, 6), 8.0, -PI * 0.5, -PI * 0.5 + TAU * progress, 24, Color(1.0, 0.86, 0.55, 0.7), 1.4, true)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UI.theme()
	_build_slides()

	# legibility: a dark wash from the left, a cinematic fade top and bottom,
	# and a soft vignette
	_add_gradient(Vector2(0, 0), Vector2(0.7, 0), Color(0.015, 0.035, 0.03, 0.86), Color(0.015, 0.035, 0.03, 0.0))
	_add_gradient(Vector2(0, 1), Vector2(0, 0.72), Color(0.01, 0.02, 0.02, 0.85), Color(0.01, 0.02, 0.02, 0.0))
	_add_gradient(Vector2(0, 0), Vector2(0, 0.16), Color(0.01, 0.02, 0.02, 0.6), Color(0.01, 0.02, 0.02, 0.0))
	var vg := GradientTexture2D.new()
	var g := Gradient.new()
	g.set_color(0, Color(0, 0, 0, 0))
	g.set_color(1, Color(0, 0, 0, 0.55))
	vg.gradient = g
	vg.fill = GradientTexture2D.FILL_RADIAL
	vg.fill_from = Vector2(0.5, 0.5)
	vg.fill_to = Vector2(1.15, 1.15)
	_add_texture(vg)

	var drift := NoteDrift.new()
	add_child(drift)
	drift.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_content = Control.new()
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_content)
	_content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var col := VBoxContainer.new()
	col.position = Vector2(128, 84)
	col.add_theme_constant_override("separation", 4)
	_content.add_child(col)
	_eyebrow = UI.label("REGION  I   ·   THE VERDANT FOREST", 17, UI.bold(), Color(UI.GOLD.r, UI.GOLD.g, UI.GOLD.b, 0.8))
	_eyebrow.add_theme_constant_override("line_spacing", 0)
	col.add_child(_eyebrow)
	_title = UI.label("Sound Garden", 124, UI.bold())
	_title.add_theme_color_override("font_outline_color", Color(0.1, 0.06, 0.01, 0.6))
	_title.add_theme_constant_override("outline_size", 10)
	_title.add_theme_color_override("font_shadow_color", Color(1.0, 0.75, 0.35, 0.22))
	_title.add_theme_constant_override("shadow_offset_y", 0)
	_title.add_theme_constant_override("shadow_offset_x", 0)
	_title.add_theme_constant_override("shadow_outline_size", 28)
	col.add_child(_title)
	col.add_child(StaffFlourish.new())
	var sub := UI.label("Restore the Harmonic", 32, UI.italic(), UI.GOLD)
	col.add_child(sub)
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 26)
	col.add_child(spacer)

	var menu := VBoxContainer.new()
	menu.add_theme_constant_override("separation", 2)
	col.add_child(menu)
	_add_item(menu, "Begin the Journey", play_pressed, "")
	var any_region := false
	for spec in [[1, "Floating Highlands", highlands_pressed, "highlands_unlocked"], [2, "Forgotten Swamp", swamp_pressed, "swamp_unlocked"], [3, "Ocean of Echoes", ocean_pressed, "ocean_unlocked"]]:
		if GameState.progress.get(spec[3], false) or GameState.dev_mode():
			if not any_region:
				any_region = true
				var head := UI.label("TRAVEL", 14, UI.bold(), Color(1, 1, 1, 0.42))
				var hm := MarginContainer.new()
				hm.add_theme_constant_override("margin_left", 44)
				hm.add_theme_constant_override("margin_top", 10)
				hm.add_child(head)
				menu.add_child(hm)
			_add_item(menu, spec[1], spec[2], GameState.REGION_KEYS[spec[0]])
	var sep := Control.new()
	sep.custom_minimum_size = Vector2(0, 12)
	menu.add_child(sep)
	_add_item(menu, "Character", character_pressed, "")
	_add_item(menu, "Settings", settings_pressed, "")
	_add_item(menu, "Quit", quit_pressed, "")

	_marker = NoteMarker.new()
	_content.add_child(_marker)
	_underline = ColorRect.new()
	_underline.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_underline.color = Color(1.0, 0.84, 0.5, 0.7)
	_underline.size = Vector2(0, 2)
	_content.add_child(_underline)

	# the slide caption, bottom left; the studio, top right
	var cap_box := VBoxContainer.new()
	cap_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cap_box.add_theme_constant_override("separation", 2)
	_content.add_child(cap_box)
	cap_box.anchor_left = 1.0
	cap_box.anchor_right = 1.0
	cap_box.anchor_top = 1.0
	cap_box.anchor_bottom = 1.0
	cap_box.offset_left = -520
	cap_box.offset_right = -56
	cap_box.offset_top = -122
	cap_box.alignment = BoxContainer.ALIGNMENT_END
	_caption = UI.label("", 26, UI.italic(), UI.CREAM)
	_caption_key = UI.label("", 15, UI.bold(), Color(UI.GOLD.r, UI.GOLD.g, UI.GOLD.b, 0.75))
	_caption_key.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	cap_box.add_child(_caption_key)
	cap_box.add_child(_caption)
	_dots = SlideDots.new()
	_dots.custom_minimum_size = Vector2(200, 16)
	_dots.size_flags_horizontal = Control.SIZE_SHRINK_END
	cap_box.add_child(_dots)
	var studio := UI.label("CASTLE KEEP STUDIOS", 14, UI.bold(), Color(1, 1, 1, 0.45))
	_content.add_child(studio)
	studio.anchor_left = 1.0
	studio.anchor_right = 1.0
	studio.offset_left = -300
	studio.offset_top = 40
	studio.offset_right = -56
	studio.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var restored := _restored_row()
	_content.add_child(restored)
	restored.anchor_left = 1.0
	restored.anchor_right = 1.0
	restored.offset_left = -300
	restored.offset_right = -56
	restored.offset_top = 64
	_show_slide_caption()


func _add_gradient(from: Vector2, to: Vector2, a: Color, b: Color) -> void:
	var gt := GradientTexture2D.new()
	var g := Gradient.new()
	g.set_color(0, a)
	g.set_color(1, b)
	gt.gradient = g
	gt.fill_from = from
	gt.fill_to = to
	_add_texture(gt)


func _add_texture(tex: Texture2D) -> void:
	var r := TextureRect.new()
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.texture = tex
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	add_child(r)
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _restored_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", 8)
	var keys := ["forest_restored", "highlands_restored", "swamp_restored", "ocean_restored"]
	var tips := ["I", "II", "III", "IV"]
	for i in 4:
		var on: bool = GameState.progress.get(keys[i], false) == true
		var l := UI.label(tips[i], 14, UI.bold(), Color(1.0, 0.86, 0.55, 0.95) if on else Color(1, 1, 1, 0.22))
		l.tooltip_text = GameState.REGION_NAMES[i] + (" - restored" if on else "")
		row.add_child(l)
		if i < 3:
			row.add_child(UI.label("·", 14, null, Color(1, 1, 1, 0.25)))
	return row


func _add_item(parent: VBoxContainer, text: String, sig: Signal, key: String) -> void:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_font_size_override("font_size", 31)
	b.add_theme_font_override("font", UI.bold())
	var clear := StyleBoxEmpty.new()
	clear.content_margin_left = 44
	clear.content_margin_top = 7
	clear.content_margin_bottom = 7
	for st in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
		b.add_theme_stylebox_override(st, clear)
	b.add_theme_color_override("font_color", Color(UI.CREAM.r, UI.CREAM.g, UI.CREAM.b, 0.82))
	b.add_theme_color_override("font_hover_color", UI.GOLD)
	b.add_theme_color_override("font_focus_color", UI.GOLD)
	b.add_theme_color_override("font_pressed_color", Color(1, 0.95, 0.8))
	b.custom_minimum_size = Vector2(460, 0)
	b.mouse_entered.connect(func() -> void:
		Audio.play("hover", -10.0)
		b.grab_focus()
	)
	b.focus_entered.connect(_select.bind(b))
	b.pressed.connect(func() -> void:
		Audio.play("click", -2.0)
		sig.emit()
	)
	if key != "":
		var k := UI.label(key, 16, UI.italic(), Color(1, 1, 1, 0.45))
		k.position = Vector2(372, 16)
		b.add_child(k)
	parent.add_child(b)
	_buttons.append(b)


func _select(b: Button) -> void:
	var target := b.global_position - _content.global_position
	var h := b.size.y
	var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(_marker, "position", target + Vector2(6, h * 0.5 - 30), 0.28)
	var text_w := b.get_theme_font("font").get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 31).x
	_underline.position = target + Vector2(44, h - 6)
	_underline.size.x = 0.0
	tw.tween_property(_underline, "size:x", text_w, 0.35)
	for other in _buttons:
		var lift := 10.0 if other == b else 0.0
		tw.tween_property(other, "position:x", lift, 0.22)


# ================================================================ slideshow

func _build_slides() -> void:
	var old := DirAccess.open(OLD_SLIDE_DIR)
	if old != null:
		for f in old.get_files():
			old.remove(f)
		DirAccess.remove_absolute(OLD_SLIDE_DIR)
	# region order: forest, then each discovered region's captured views
	var per_region: Array = [[], [], [], []]
	var d := DirAccess.open(SLIDE_DIR)
	if d != null:
		var files := d.get_files()
		files.sort()
		for f in files:
			if not f.ends_with(".jpg"):
				continue
			var r := int(f.substr(1, 1))
			# a region's views exist once you've been there: that's discovered
			if r >= 0 and r < 4:
				per_region[r].append(SLIDE_DIR + "/" + f)
	# interleave: live forest view, then a view from each region in turn
	_slides.append([0, ""])
	var most := 0
	for r in 4:
		most = maxi(most, per_region[r].size())
	for i in most:
		for r in [3, 1, 2, 0]:
			var list: Array = per_region[r]
			if i < list.size():
				_slides.append([r, list[i]])
	for k in 2:
		var tr := TextureRect.new()
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		# the slow pan and zoom happen in the shader, in exact sub-pixel
		# steps; moving the control itself snapped it to whole pixels and
		# made the picture shake
		var sm := ShaderMaterial.new()
		sm.shader = _kb_shader()
		tr.material = sm
		tr.modulate.a = 0.0
		add_child(tr)
		tr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_layers.append(tr)


static var _kb_sh: Shader


static func _kb_shader() -> Shader:
	if _kb_sh == null:
		_kb_sh = Shader.new()
		_kb_sh.code = """
shader_type canvas_item;
uniform float zoom = 1.08;
uniform vec2 pan = vec2(0.0);
// the tint and fade only (in fragment(), COLOR already holds the picture
// sampled at the unzoomed UV; multiplying by it drew the slide twice)
varying vec4 tint;
void vertex() {
	tint = COLOR;
}
void fragment() {
	// zoom about the centre, then pan, never past the picture's edge
	float room = (1.0 - 1.0 / zoom) * 0.5;
	vec2 p = clamp(pan, vec2(-room), vec2(room));
	vec2 uv = (UV - 0.5) / zoom + 0.5 + p;
	COLOR = texture(TEXTURE, uv) * tint;
}
"""
	return _kb_sh


func _texture(path: String) -> Texture2D:
	if _cache.has(path):
		return _cache[path]
	var img := Image.load_from_file(ProjectSettings.globalize_path(path))
	if img == null or img.is_empty():
		return null
	var tex := ImageTexture.create_from_image(img)
	_cache[path] = tex
	return tex


func _next_slide() -> void:
	if _slides.size() <= 1:
		return
	_slide_i = (_slide_i + 1) % _slides.size()
	var s: Array = _slides[_slide_i]
	var path: String = s[1]
	var back := 1 - _front
	var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if path == "":
		# back to the live view: dissolve the picture away
		tw.tween_property(_layers[_front], "modulate:a", 0.0, BLEND)
		_live = true
	else:
		var tex := _texture(path)
		if tex == null:
			_slides.remove_at(_slide_i)
			_slide_i -= 1
			return
		var layer := _layers[back]
		layer.texture = tex
		layer.move_to_front()
		_start_kb(back)
		layer.modulate.a = 0.0
		tw.tween_property(layer, "modulate:a", 1.0, BLEND)
		if not _live:
			tw.tween_property(_layers[_front], "modulate:a", 0.0, BLEND).set_delay(BLEND * 0.6)
		_front = back
		_live = false
		# keep the overlays above the pictures
		for c in get_children():
			if c != _layers[0] and c != _layers[1]:
				move_child(c, -1)
	_show_slide_caption()


func _start_kb(i: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var zoom_in := rng.randf() < 0.5
	_kb[i] = {
		"t": 0.0,
		"s0": 1.04 if zoom_in else 1.16,
		"s1": 1.16 if zoom_in else 1.04,
		"p0": Vector2(rng.randf_range(-0.018, 0.018), rng.randf_range(-0.012, 0.012)),
		"p1": Vector2(rng.randf_range(-0.018, 0.018), rng.randf_range(-0.012, 0.012)),
	}


func _show_slide_caption() -> void:
	var r: int = _slides[_slide_i][0] if not _slides.is_empty() else 0
	var roman: String = ["I", "II", "III", "IV"][r]
	var text := "REGION  %s   ·   %s" % [roman, GameState.REGION_NAMES[r].to_upper()]
	_dots.count = _slides.size()
	_dots.current = _slide_i
	if _caption.text == GameState.REGION_NAMES[r]:
		return
	var tw := create_tween()
	tw.tween_property(_caption, "modulate:a", 0.0, 0.5)
	tw.parallel().tween_property(_caption_key, "modulate:a", 0.0, 0.5)
	tw.parallel().tween_property(_eyebrow, "modulate:a", 0.0, 0.5)
	tw.tween_callback(func() -> void:
		_caption.text = GameState.REGION_NAMES[r]
		_caption_key.text = "REGION  %s   ·   %s" % [roman, GameState.REGION_KEYS[r].to_upper()]
		_eyebrow.text = text
	)
	tw.tween_property(_caption, "modulate:a", 1.0, 0.9)
	tw.parallel().tween_property(_caption_key, "modulate:a", 1.0, 0.9)
	tw.parallel().tween_property(_eyebrow, "modulate:a", 1.0, 0.9)


func _process(delta: float) -> void:
	if not visible:
		return
	_slide_t += delta
	_dots.progress = clampf(_slide_t / HOLD, 0.0, 1.0)
	_dots.queue_redraw()
	if _slide_t >= HOLD:
		_slide_t = 0.0
		_next_slide()
	# the slow pan and zoom on each picture
	for i in 2:
		var kb: Dictionary = _kb[i]
		if kb.is_empty():
			continue
		kb["t"] = float(kb["t"]) + delta
		var k := clampf(float(kb["t"]) / (HOLD + BLEND * 2.0), 0.0, 1.0)
		var e := k * k * (3.0 - 2.0 * k)
		var layer := _layers[i]
		var s := lerpf(kb["s0"], kb["s1"], e)
		var pan: Vector2 = (kb["p0"] as Vector2).lerp(kb["p1"], e)
		var sm := layer.material as ShaderMaterial
		sm.set_shader_parameter("zoom", s)
		sm.set_shader_parameter("pan", pan)


func show_animated() -> void:
	visible = true
	modulate.a = 0.0
	mouse_filter = Control.MOUSE_FILTER_STOP
	var tw := create_tween().set_parallel(true)
	tw.tween_property(self, "modulate:a", 1.0, 1.4)
	_title.modulate.a = 0.0
	tw.tween_property(_title, "modulate:a", 1.0, 2.0).set_delay(0.3)
	for i in _buttons.size():
		var b := _buttons[i]
		b.modulate.a = 0.0
		tw.tween_property(b, "modulate:a", 1.0, 0.6).set_delay(0.9 + i * 0.1)
	_buttons[0].grab_focus.call_deferred()


func hide_animated() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 0.0, 0.7)
	tw.tween_callback(hide)
