extends RefCounted
## The look of Sound Garden's interface: parchment text, gold accents and
## deep forest-green glass panels.

const CREAM := Color(0.98, 0.94, 0.84)
const GOLD := Color(0.96, 0.79, 0.44)
const GOLD_DIM := Color(0.96, 0.79, 0.44, 0.35)
const PANEL := Color(0.04, 0.1, 0.07, 0.84)
const INK := Color(0.03, 0.06, 0.04)

static var _theme: Theme
static var _bold: Font
static var _regular: Font
static var _italic: Font


static func bold() -> Font:
	if _bold == null:
		_bold = load("res://fonts/Cardo-Bold.ttf")
	return _bold


static func regular() -> Font:
	if _regular == null:
		_regular = load("res://fonts/Cardo-Regular.ttf")
	return _regular


static func italic() -> Font:
	if _italic == null:
		_italic = load("res://fonts/Cardo-Italic.ttf")
	return _italic


static func flat(bg: Color, border: Color = Color(0, 0, 0, 0), border_w: int = 0, radius: int = 10, margin_h: float = 18.0, margin_v: float = 10.0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = margin_h
	sb.content_margin_right = margin_h
	sb.content_margin_top = margin_v
	sb.content_margin_bottom = margin_v
	sb.anti_aliasing = true
	return sb


static func panel_box() -> StyleBoxFlat:
	var sb := flat(PANEL, GOLD_DIM, 2, 18, 28.0, 24.0)
	sb.shadow_color = Color(0, 0, 0, 0.45)
	sb.shadow_size = 18
	return sb


static func theme() -> Theme:
	if _theme != null:
		return _theme
	var t := Theme.new()
	t.default_font = regular()
	t.default_font_size = 22

	# buttons
	var normal := flat(Color(0.05, 0.12, 0.08, 0.5), GOLD_DIM, 1, 12, 24.0, 10.0)
	var hover := flat(Color(0.2, 0.28, 0.14, 0.82), GOLD, 2, 12, 24.0, 10.0)
	var pressed := flat(Color(0.1, 0.17, 0.1, 0.92), GOLD, 2, 12, 24.0, 10.0)
	var focus := flat(Color(0, 0, 0, 0), GOLD, 2, 12, 24.0, 10.0)
	focus.draw_center = false
	var disabled := flat(Color(0.05, 0.08, 0.06, 0.4), Color(1, 1, 1, 0.08), 1, 12, 24.0, 10.0)
	for type_name in ["Button", "OptionButton"]:
		t.set_stylebox("normal", type_name, normal)
		t.set_stylebox("hover", type_name, hover)
		t.set_stylebox("pressed", type_name, pressed)
		t.set_stylebox("focus", type_name, focus)
		t.set_stylebox("disabled", type_name, disabled)
		t.set_color("font_color", type_name, CREAM)
		t.set_color("font_hover_color", type_name, GOLD)
		t.set_color("font_pressed_color", type_name, GOLD)
		t.set_color("font_focus_color", type_name, CREAM)
		t.set_color("font_hover_pressed_color", type_name, GOLD)
		t.set_color("font_disabled_color", type_name, Color(1, 1, 1, 0.3))
	t.set_font("font", "Button", bold())

	t.set_color("font_color", "Label", CREAM)
	t.set_stylebox("panel", "PanelContainer", panel_box())
	t.set_stylebox("panel", "Panel", panel_box())

	# sliders
	var track := flat(Color(0.02, 0.05, 0.03, 0.85), GOLD_DIM, 1, 6, 0.0, 3.0)
	var fill := flat(GOLD.darkened(0.15), Color(0, 0, 0, 0), 0, 6, 0.0, 3.0)
	t.set_stylebox("slider", "HSlider", track)
	t.set_stylebox("grabber_area", "HSlider", fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", flat(GOLD, Color(0, 0, 0, 0), 0, 6, 0.0, 3.0))
	t.set_icon("grabber", "HSlider", _circle_icon(GOLD, 22))
	t.set_icon("grabber_highlight", "HSlider", _circle_icon(CREAM, 24))

	# check buttons
	t.set_color("font_color", "CheckButton", CREAM)
	t.set_color("font_hover_color", "CheckButton", GOLD)
	t.set_color("font_pressed_color", "CheckButton", CREAM)
	t.set_color("font_hover_pressed_color", "CheckButton", GOLD)
	t.set_stylebox("normal", "CheckButton", flat(Color(0, 0, 0, 0)))
	t.set_stylebox("hover", "CheckButton", flat(Color(1, 1, 1, 0.04)))
	t.set_stylebox("pressed", "CheckButton", flat(Color(0, 0, 0, 0)))
	t.set_stylebox("hover_pressed", "CheckButton", flat(Color(1, 1, 1, 0.04)))
	t.set_stylebox("focus", "CheckButton", focus)

	# text entry
	t.set_stylebox("normal", "LineEdit", flat(Color(0.02, 0.05, 0.03, 0.85), GOLD_DIM, 1, 10, 14.0, 8.0))
	t.set_stylebox("focus", "LineEdit", flat(Color(0.02, 0.05, 0.03, 0.9), GOLD, 2, 10, 14.0, 8.0))
	t.set_color("font_color", "LineEdit", CREAM)
	t.set_color("caret_color", "LineEdit", GOLD)
	t.set_color("selection_color", "LineEdit", Color(GOLD.r, GOLD.g, GOLD.b, 0.35))

	# popup lists (option buttons)
	t.set_stylebox("panel", "PopupMenu", flat(Color(0.04, 0.1, 0.07, 0.97), GOLD_DIM, 1, 10, 8.0, 8.0))
	t.set_stylebox("hover", "PopupMenu", flat(Color(0.2, 0.28, 0.14, 0.9), Color(0, 0, 0, 0), 0, 8, 8.0, 4.0))
	t.set_color("font_color", "PopupMenu", CREAM)
	t.set_color("font_hover_color", "PopupMenu", GOLD)

	# progress bar (loading screen)
	t.set_stylebox("background", "ProgressBar", flat(Color(0.02, 0.05, 0.03, 0.9), GOLD_DIM, 1, 8, 0.0, 0.0))
	t.set_stylebox("fill", "ProgressBar", flat(GOLD, Color(0, 0, 0, 0), 0, 8, 0.0, 0.0))
	t.set_color("font_color", "ProgressBar", Color(0, 0, 0, 0))

	# scrollbars
	t.set_stylebox("scroll", "VScrollBar", flat(Color(0, 0, 0, 0.2), Color(0, 0, 0, 0), 0, 4, 4.0, 4.0))
	t.set_stylebox("grabber", "VScrollBar", flat(GOLD_DIM, Color(0, 0, 0, 0), 0, 4, 4.0, 4.0))
	t.set_stylebox("grabber_highlight", "VScrollBar", flat(GOLD, Color(0, 0, 0, 0), 0, 4, 4.0, 4.0))
	t.set_stylebox("grabber_pressed", "VScrollBar", flat(GOLD, Color(0, 0, 0, 0), 0, 4, 4.0, 4.0))
	_theme = t
	return t


static func _circle_icon(c: Color, size: int) -> ImageTexture:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var r := size * 0.5
	for y in size:
		for x in size:
			var d := Vector2(x + 0.5 - r, y + 0.5 - r).length()
			var a := clampf(r - d, 0.0, 1.0)
			var edge := clampf(r - 2.0 - d, 0.0, 1.0)
			var col := c.lerp(INK, 1.0 - edge) if a > 0.0 else Color(0, 0, 0, 0)
			col.a = a
			img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)


static func label(text: String, size: int = 22, font: Font = null, color: Color = CREAM) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	if font != null:
		l.add_theme_font_override("font", font)
	l.add_theme_color_override("font_color", color)
	return l


static func button(text: String, size: int = 26) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", size)
	b.mouse_entered.connect(func() -> void: Audio.play("hover", -8.0))
	b.pressed.connect(func() -> void: Audio.play("click", -2.0))
	return b
