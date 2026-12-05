extends Control
## The pause menu.

signal resume_pressed
signal settings_pressed
signal menu_pressed
signal quit_pressed

const UI := preload("res://scripts/ui/ui_theme.gd")

var _status: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UI.theme()
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.05, 0.035, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(460, 0)
	center.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	panel.add_child(v)
	var title := UI.label("Paused", 52, UI.bold())
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	_status = UI.label("", 20, UI.italic(), UI.GOLD)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_status)
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 8)
	v.add_child(spacer)
	var specs := [["Resume", resume_pressed], ["Settings", settings_pressed], ["Return to Main Menu", menu_pressed], ["Quit Game", quit_pressed]]
	for spec in specs:
		var b := UI.button(spec[0], 26)
		b.custom_minimum_size = Vector2(0, 56)
		var sig: Signal = spec[1]
		b.pressed.connect(func() -> void: sig.emit())
		v.add_child(b)
	visibility_changed.connect(_refresh)


func _refresh() -> void:
	if visible:
		var restored := "  ·  Restored" if GameState.restored else ""
		var r := GameState.region
		var have := 0
		for i in GameState.scale():
			if GameState.has_note(i):
				have += 1
		_status.text = "%s  ·  Notes of %s: %d / 7%s" % [GameState.REGION_NAMES[r], GameState.REGION_KEYS[r], have, restored]
