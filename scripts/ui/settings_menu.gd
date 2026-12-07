extends Control
## Settings: audio, controls and graphics. Changes apply immediately and are
## saved when the panel closes.

signal closed

const UI := preload("res://scripts/ui/ui_theme.gd")

var _controls: Dictionary = {}
var _value_labels: Dictionary = {}
var _bind_buttons: Dictionary = {}
var _listening := ""
var _settings_page: Control
var _binds_page: Control
var _listen_t := 0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UI.theme()
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.05, 0.035, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(1060, 0)
	center.add_child(panel)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 14)
	panel.add_child(root)
	root.add_child(UI.label("Settings", 46, UI.bold()))

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 48)
	root.add_child(columns)

	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 14)
	grid.custom_minimum_size = Vector2(600, 0)
	columns.add_child(grid)

	_section(grid, "Audio")
	_slider_row(grid, "Master volume", "master_volume", 0.0, 1.0, 0.01, true)
	_slider_row(grid, "Music", "music_volume", 0.0, 1.0, 0.01, true)
	_slider_row(grid, "Sound effects", "sfx_volume", 0.0, 1.0, 0.01, true)
	_section(grid, "Controls")
	_slider_row(grid, "Mouse sensitivity", "mouse_sensitivity", 0.05, 0.8, 0.01, false)
	_check_row(grid, "Invert vertical look", "invert_y")
	_check_row(grid, "Show minimap", "minimap")
	_section(grid, "Graphics")
	_slider_row(grid, "Field of view", "fov", 55.0, 100.0, 1.0, false)
	_quality_row(grid)
	_window_rows(grid)
	_check_row(grid, "V-Sync", "vsync")

	# key bindings live on their own page (opened from here)
	var keys := VBoxContainer.new()
	keys.add_theme_constant_override("separation", 12)
	columns.add_child(keys)
	keys.add_child(UI.label("KEY BINDINGS", 16, UI.bold(), UI.GOLD))
	var blurb := UI.label("Choose your own keys and mouse buttons for moving, jumping, dashing, playing notes and the rest.", 17, null, Color(1, 1, 1, 0.7))
	blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	blurb.custom_minimum_size = Vector2(360, 0)
	keys.add_child(blurb)
	var open_binds := UI.button("Key Bindings", 22)
	open_binds.custom_minimum_size = Vector2(240, 50)
	open_binds.pressed.connect(_show_binds.bind(true))
	keys.add_child(open_binds)
	# how the instruments are played
	var play_grid := GridContainer.new()
	play_grid.columns = 2
	play_grid.add_theme_constant_override("h_separation", 14)
	play_grid.add_theme_constant_override("v_separation", 10)
	keys.add_child(play_grid)
	play_grid.add_child(UI.label("PLAYING", 16, UI.bold(), UI.GOLD))
	play_grid.add_child(Control.new())
	_option_row(play_grid, "Notes", "play_style", ["Classic (1-7)", "Fingerings (1-4 + click)"])
	_option_row(play_grid, "Tuning", "tuning", ["Off", "Easy", "Normal", "Hard"])
	_option_row(play_grid, "Rhythm", "rhythm", ["Off", "On-beat bonus", "Strict"])
	_check_row(play_grid, "Bow & pluck with mouse", "string_strokes", false)
	var pblurb := UI.label("Fingerings: hold a shape on keys 1-4, then click to play.\nTuning (every instrument): move the mouse up or down until the pitch gauge by the note bar reads IN TUNE.\nRhythm: play combo notes as the ring closes on the beat.\nBow: sweep the mouse to bow the violin; flick it to pluck the harp.", 15, null, Color(1, 1, 1, 0.6))
	pblurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pblurb.custom_minimum_size = Vector2(380, 0)
	keys.add_child(pblurb)
	_settings_page = columns

	_binds_page = VBoxContainer.new()
	_binds_page.add_theme_constant_override("separation", 12)
	_binds_page.visible = false
	root.add_child(_binds_page)
	var hint := UI.label("Click a binding, then press the key or mouse button you want.  Esc cancels.", 17, null, Color(1, 1, 1, 0.65))
	_binds_page.add_child(hint)
	var bind_grid := GridContainer.new()
	bind_grid.columns = 4
	bind_grid.add_theme_constant_override("h_separation", 16)
	bind_grid.add_theme_constant_override("v_separation", 7)
	_binds_page.add_child(bind_grid)
	var half := int(ceil(GameState.REBINDABLE.size() / 2.0))
	for r in half:
		for c in 2:
			var idx := r + c * half
			if idx >= GameState.REBINDABLE.size():
				bind_grid.add_child(Control.new())
				bind_grid.add_child(Control.new())
				continue
			var entry: Array = GameState.REBINDABLE[idx]
			var action: String = entry[0]
			var l := UI.label(entry[1], 18, null, Color(1, 1, 1, 0.82))
			l.custom_minimum_size = Vector2(250, 0)
			bind_grid.add_child(l)
			var b := Button.new()
			b.custom_minimum_size = Vector2(190, 36)
			b.add_theme_font_size_override("font_size", 17)
			b.focus_mode = Control.FOCUS_NONE
			b.pressed.connect(_start_listen.bind(action))
			bind_grid.add_child(b)
			_bind_buttons[action] = b
	var brow := HBoxContainer.new()
	brow.add_theme_constant_override("separation", 16)
	_binds_page.add_child(brow)
	var reset := UI.button("Reset to defaults", 20)
	reset.custom_minimum_size = Vector2(240, 46)
	reset.pressed.connect(_reset_binds)
	brow.add_child(reset)
	_refresh_binds()

	_embed_note = UI.label("", 16, null, Color(1.0, 0.85, 0.55, 0.85))
	_embed_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_embed_note.custom_minimum_size = Vector2(900, 0)
	root.add_child(_embed_note)
	var back := UI.button("Back", 26)
	back.custom_minimum_size = Vector2(220, 56)
	back.size_flags_horizontal = Control.SIZE_SHRINK_END
	back.pressed.connect(_on_back)
	root.add_child(back)
	visibility_changed.connect(_refresh)
	visibility_changed.connect(func() -> void:
		_listening = ""
		_show_binds(false))


func _section(grid: GridContainer, text: String) -> void:
	grid.add_child(UI.label(text.to_upper(), 16, UI.bold(), UI.GOLD))
	grid.add_child(Control.new())
	grid.add_child(Control.new())


func _slider_row(grid: GridContainer, text: String, key: String, lo: float, hi: float, step: float, percent: bool) -> void:
	var l := UI.label(text, 22)
	l.custom_minimum_size = Vector2(230, 0)
	grid.add_child(l)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.custom_minimum_size = Vector2(260, 30)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	grid.add_child(s)
	var v := UI.label("", 20, null, Color(1, 1, 1, 0.7))
	v.custom_minimum_size = Vector2(64, 0)
	grid.add_child(v)
	_controls[key] = s
	_value_labels[key] = [v, percent]
	s.value_changed.connect(_on_slider.bind(key))


func _check_row(grid: GridContainer, text: String, key: String, pad: bool = true) -> void:
	grid.add_child(UI.label(text, 22 if pad else 19))
	var c := CheckButton.new()
	c.toggled.connect(_on_toggle.bind(key))
	grid.add_child(c)
	if pad:
		grid.add_child(Control.new())
	_controls[key] = c


## A drop-down for a setting stored as the chosen item's index.
func _option_row(grid: GridContainer, text: String, key: String, items: Array) -> void:
	grid.add_child(UI.label(text, 19))
	var o := OptionButton.new()
	for it in items:
		o.add_item(it)
	o.custom_minimum_size = Vector2(220, 0)
	o.item_selected.connect(func(i: int) -> void:
		GameState.settings[key] = i
		GameState.save_settings()
		GameState.settings_changed.emit())
	grid.add_child(o)
	_controls[key] = o


func _quality_row(grid: GridContainer) -> void:
	grid.add_child(UI.label("Quality", 22))
	var o := OptionButton.new()
	o.add_item("Low")
	o.add_item("Medium")
	o.add_item("High")
	o.add_theme_font_size_override("font_size", 20)
	o.item_selected.connect(_on_quality)
	grid.add_child(o)
	grid.add_child(Control.new())
	_controls["quality"] = o


func _window_rows(grid: GridContainer) -> void:
	grid.add_child(UI.label("Display", 22))
	var o := OptionButton.new()
	o.add_item("Windowed")
	o.add_item("Fullscreen")
	o.add_item("Exclusive fullscreen")
	o.add_theme_font_size_override("font_size", 20)
	o.item_selected.connect(_on_window_mode)
	grid.add_child(o)
	grid.add_child(Control.new())
	_controls["window_mode"] = o
	grid.add_child(UI.label("Resolution", 22))
	var r := OptionButton.new()
	r.add_theme_font_size_override("font_size", 20)
	for res in GameState.resolutions():
		r.add_item("%d x %d" % [res.x, res.y])
		r.set_item_metadata(r.item_count - 1, "%dx%d" % [res.x, res.y])
	r.item_selected.connect(_on_resolution)
	grid.add_child(r)
	grid.add_child(Control.new())
	_controls["resolution"] = r


var _embed_note: Label


func _on_window_mode(i: int) -> void:
	GameState.settings["window_mode"] = i
	GameState.apply_settings()


func _on_resolution(i: int) -> void:
	var o := _controls["resolution"] as OptionButton
	GameState.settings["resolution"] = String(o.get_item_metadata(i))
	GameState.apply_settings()


func _refresh() -> void:
	if _embed_note != null:
		_embed_note.text = "Running inside the Godot editor's Game tab, which can't go fullscreen. Turn off 'Embed Game on Next Play' in the editor's Game tab (or play an exported build) for fullscreen." if GameState.is_embedded() else ""
		_embed_note.visible = GameState.is_embedded()
	if not visible:
		return
	var s := GameState.settings
	for key in _controls.keys():
		var c = _controls[key]
		if c is HSlider:
			(c as HSlider).set_value_no_signal(s[key])
			_update_value_label(key)
		elif c is CheckButton:
			(c as CheckButton).set_pressed_no_signal(s[key])
		elif c is OptionButton and key == "resolution":
			var cur := GameState.chosen_resolution()
			var want := "%dx%d" % [cur.x, cur.y]
			var o := c as OptionButton
			for i in o.item_count:
				if String(o.get_item_metadata(i)) == want:
					o.select(i)
		elif c is OptionButton:
			(c as OptionButton).select(int(s[key]))


func _update_value_label(key: String) -> void:
	if not _value_labels.has(key):
		return
	var entry: Array = _value_labels[key]
	var v: float = GameState.settings[key]
	(entry[0] as Label).text = ("%d%%" % roundi(v * 100.0)) if entry[1] else ("%d" % roundi(v) if key == "fov" else "%.2f" % v)


func _on_slider(v: float, key: String) -> void:
	GameState.settings[key] = v
	_update_value_label(key)
	if key.ends_with("volume"):
		Audio.apply_volumes()
	else:
		GameState.settings_changed.emit()


func _on_toggle(on: bool, key: String) -> void:
	GameState.settings[key] = on
	GameState.apply_settings()


func _on_quality(i: int) -> void:
	GameState.settings["quality"] = i
	GameState.settings_changed.emit()


func _close() -> void:
	_listening = ""
	_refresh_binds()
	GameState.save_settings()
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if visible and _listening == "" and event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		_on_back()


# ---------------------------------------------------------------- key bindings

func _refresh_binds() -> void:
	for action in _bind_buttons.keys():
		var b := _bind_buttons[action] as Button
		if action == _listening:
			b.text = "Press a key..."
			b.modulate = Color(1.0, 0.86, 0.55)
		else:
			b.text = GameState.binding_text(action)
			b.modulate = Color(1, 1, 1)


func _show_binds(on: bool) -> void:
	if _binds_page == null:
		return
	_listening = ""
	_binds_page.visible = on
	_settings_page.visible = not on
	_refresh_binds()


## Back: from the key bindings page to the settings; from the settings, close.
func _on_back() -> void:
	if _binds_page != null and _binds_page.visible:
		_show_binds(false)
	else:
		_close()


func _start_listen(action: String) -> void:
	_listening = action
	_listen_t = Time.get_ticks_msec()
	_refresh_binds()


func _reset_binds() -> void:
	_listening = ""
	GameState.reset_keybinds()
	_refresh_binds()


## While waiting for a binding, the next key or mouse button press is taken
## (before anything else sees it).
func _input(event: InputEvent) -> void:
	if not visible or _listening == "":
		return
	var chosen: InputEvent = null
	var k := event as InputEventKey
	if k != null and k.pressed and not k.echo:
		if k.physical_keycode == KEY_ESCAPE:
			_listening = ""
			_refresh_binds()
			get_viewport().set_input_as_handled()
			return
		var nk := InputEventKey.new()
		nk.physical_keycode = k.physical_keycode
		chosen = nk
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed and Time.get_ticks_msec() - _listen_t > 150:
		var nm := InputEventMouseButton.new()
		nm.button_index = mb.button_index
		chosen = nm
	if chosen == null:
		return
	get_viewport().set_input_as_handled()
	var action := _listening
	_listening = ""
	GameState.rebind(action, chosen)
	_refresh_binds()
