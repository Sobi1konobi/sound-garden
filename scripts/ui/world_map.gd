extends RefCounted
## Maps of the regions: which parts you have explored (kept between
## sessions), the fog that hides the rest, and the full-screen map that M
## opens.

const UI := preload("res://scripts/ui/ui_theme.gd")
const RES := 160            # explored-grid resolution across the region's map
const REVEAL := 34.0        # metres of the world revealed around the traveler


## The explored areas of one region, as a grid of 0..1 values, with a fog
## texture (dark, soft-edged, cloudy) for drawing over the map.
class Exploration extends RefCounted:
	var region := 0
	var rect := Rect2(-150, -150, 300, 300)
	var grid := PackedByteArray()
	var fog_img: Image
	var fog_tex: ImageTexture
	var _noise := PackedFloat32Array()
	var _dirty := false
	var _last := Vector2(INF, INF)
	var _save_t := 0.0

	func setup(r: int, world_rect: Rect2) -> void:
		region = r
		rect = world_rect
		grid.resize(RES * RES)
		grid.fill(0)
		var cfg := FileAccess.open(_path(), FileAccess.READ)
		if cfg != null:
			var data := cfg.get_buffer(RES * RES)
			if data.size() == RES * RES:
				grid = data
		var n := FastNoiseLite.new()
		n.seed = 77 + r
		n.frequency = 0.06
		_noise.resize(RES * RES)
		for y in RES:
			for x in RES:
				_noise[y * RES + x] = n.get_noise_2d(x, y) * 0.5 + 0.5
		fog_img = Image.create(RES, RES, false, Image.FORMAT_RGBA8)
		_rebuild_fog()
		fog_tex = ImageTexture.create_from_image(fog_img)

	func _path() -> String:
		return "user://explored_r%d.bin" % region

	func save() -> void:
		var f := FileAccess.open(_path(), FileAccess.WRITE)
		if f != null:
			f.store_buffer(grid)

	## Is this world point explored? (0..1)
	func seen(p: Vector2) -> float:
		var u := (p - rect.position) / rect.size
		var x := clampi(int(u.x * RES), 0, RES - 1)
		var y := clampi(int(u.y * RES), 0, RES - 1)
		return grid[y * RES + x] / 255.0

	## Uncovers the map around the traveler. Cheap to call every frame.
	func reveal(p: Vector2, delta: float) -> void:
		_save_t += delta
		if _save_t > 20.0:
			_save_t = 0.0
			save()
		if p.distance_to(_last) < 2.0:
			return
		_last = p
		var px := (p - rect.position) / rect.size * RES
		var rad := REVEAL / rect.size.x * RES
		var x0 := maxi(int(px.x - rad - 1), 0)
		var x1 := mini(int(px.x + rad + 1), RES - 1)
		var y0 := maxi(int(px.y - rad - 1), 0)
		var y1 := mini(int(px.y + rad + 1), RES - 1)
		for y in range(y0, y1 + 1):
			for x in range(x0, x1 + 1):
				var d := Vector2(x + 0.5, y + 0.5).distance_to(px) / rad
				if d >= 1.0:
					continue
				var v := int(clampf((1.0 - d) * 2.2, 0.0, 1.0) * 255.0)
				var i := y * RES + x
				if v > grid[i]:
					grid[i] = v
					_set_fog(x, y)
					_dirty = true
		if _dirty:
			_dirty = false
			fog_tex.update(fog_img)

	func _rebuild_fog() -> void:
		for y in RES:
			for x in RES:
				_set_fog(x, y)

	func _set_fog(x: int, y: int) -> void:
		var i := y * RES + x
		var seen_k := grid[i] / 255.0
		var cloud := _noise[i]
		var a := clampf((1.0 - seen_k) * 1.15 - cloud * 0.15, 0.0, 1.0)
		var col := Color(0.11, 0.1, 0.08).lerp(Color(0.2, 0.18, 0.14), cloud)
		fog_img.set_pixel(x, y, Color(col.r, col.g, col.b, a * 0.94))

	func explored_fraction() -> float:
		var n := 0
		for v in grid:
			if v > 100:
				n += 1
		return float(n) / grid.size()


## The full-screen map: the region laid out on a parchment-edged board, the
## unexplored parts under drifting fog, landmarks you've found named, lost
## notes you've uncovered, and you. Scroll to zoom, drag to pan.
class FullMap extends Control:
	signal closed

	var tex: Texture2D
	var explore: Exploration
	var markers: Array = []
	var player: Node3D
	var world: Node
	var objective := ""
	var font: Font
	var font_i: Font
	var _zoom := 1.0
	var _pan := Vector2.ZERO
	var _drag := false
	var _t := 0.0
	var _legend: VBoxContainer
	var _title: Label
	var _sub: Label
	var _notes_row: HBoxContainer
	var _objective: Label
	var _explored: Label

	func _ready() -> void:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_STOP
		font = load("res://fonts/Cardo-Bold.ttf")
		font_i = UI.italic()
		var panel := PanelContainer.new()
		var box := UI.flat(Color(0.03, 0.06, 0.045, 0.88), Color(0.96, 0.79, 0.44, 0.5), 1, 14, 26.0, 22.0)
		panel.add_theme_stylebox_override("panel", box)
		add_child(panel)
		panel.anchor_left = 1.0
		panel.anchor_right = 1.0
		panel.offset_left = -400
		panel.offset_right = -48
		panel.offset_top = 96
		_legend = VBoxContainer.new()
		_legend.add_theme_constant_override("separation", 10)
		panel.add_child(_legend)
		_title = UI.label("", 34, UI.bold())
		_legend.add_child(_title)
		_sub = UI.label("", 18, UI.italic(), UI.GOLD)
		_legend.add_child(_sub)
		_legend.add_child(UI.label("NOTES", 14, UI.bold(), Color(1, 1, 1, 0.5)))
		_notes_row = HBoxContainer.new()
		_notes_row.add_theme_constant_override("separation", 6)
		_legend.add_child(_notes_row)
		_legend.add_child(UI.label("NOW", 14, UI.bold(), Color(1, 1, 1, 0.5)))
		_objective = UI.label("", 19, null, UI.CREAM)
		_objective.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_objective.custom_minimum_size = Vector2(300, 0)
		_legend.add_child(_objective)
		_explored = UI.label("", 16, UI.italic(), Color(1, 1, 1, 0.55))
		_legend.add_child(_explored)
		var keys := UI.label("Scroll  zoom   ·   Drag  move\nM / Esc  close", 15, null, Color(1, 1, 1, 0.45))
		_legend.add_child(keys)

	func open() -> void:
		visible = true
		_zoom = 1.0
		_pan = Vector2.ZERO
		_t = 0.0
		var r := GameState.region
		_title.text = GameState.REGION_NAMES[r]
		_sub.text = "Region %s   ·   %s" % [["I", "II", "III", "IV", "V"][r], GameState.REGION_KEYS[r]]
		for c in _notes_row.get_children():
			c.queue_free()
		for i in GameState.scale():
			var have := GameState.has_note(i)
			var chip := UI.label(GameState.NOTE_NAMES[i], 20, UI.bold(), (GameState.NOTE_COLORS[i] as Color) if have else Color(1, 1, 1, 0.22))
			chip.custom_minimum_size = Vector2(34, 0)
			chip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			_notes_row.add_child(chip)
		_objective.text = objective
		_explored.text = "%d%% explored" % roundi(explore.explored_fraction() * 100.0) if explore != null else ""
		modulate.a = 0.0
		create_tween().tween_property(self, "modulate:a", 1.0, 0.25)

	func _map_size() -> float:
		return minf(size.y - 140.0, size.x - 520.0) * _zoom

	func _map_origin() -> Vector2:
		var s := _map_size()
		var area := Rect2(Vector2(60, 70), Vector2(size.x - 520.0, size.y - 140.0))
		return area.get_center() - Vector2(s, s) * 0.5 + _pan

	func _w2s(p: Vector2) -> Vector2:
		var rect := explore.rect if explore != null else Rect2(-150, -150, 300, 300)
		return _map_origin() + (p - rect.position) / rect.size * _map_size()

	func _gui_input(event: InputEvent) -> void:
		var mb := event as InputEventMouseButton
		if mb != null:
			if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
				_zoom_at(1.15, mb.position)
			elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
				_zoom_at(1.0 / 1.15, mb.position)
			elif mb.button_index == MOUSE_BUTTON_LEFT:
				_drag = mb.pressed
		var mm := event as InputEventMouseMotion
		if mm != null and _drag:
			_pan += mm.relative

	func _zoom_at(f: float, at: Vector2) -> void:
		var before := _zoom
		_zoom = clampf(_zoom * f, 0.8, 4.0)
		var k := _zoom / before
		var o := _map_origin()
		_pan += (o - at) * (k - 1.0)

	func _process(delta: float) -> void:
		if visible:
			_t += delta
			queue_redraw()

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.015, 0.03, 0.025, 0.82))
		if tex == null or explore == null:
			return
		var o := _map_origin()
		var s := _map_size()
		var r := Rect2(o, Vector2(s, s))
		# a soft shadow and a gilt frame
		for k in 6:
			draw_rect(r.grow(10.0 + k * 4.0), Color(0, 0, 0, 0.06))
		draw_texture_rect(tex, r, false)
		draw_texture_rect(explore.fog_tex, r, false)
		# drifting cloud wisps over the unexplored parts
		for k in 10:
			var cp := o + Vector2(fmod(k * 0.37 + _t * 0.004 * (1 + k % 3), 1.0), fmod(k * 0.61, 1.0)) * s
			var wp := explore.rect.position + (cp - o) / s * explore.rect.size
			if explore.seen(wp) < 0.3:
				for j in 4:
					draw_circle(cp + Vector2(j * 18.0 - 27.0, sin(j + k) * 6.0), 26.0 - absf(j - 1.5) * 5.0, Color(0.25, 0.22, 0.17, 0.08))
		draw_rect(r, Color(0.96, 0.79, 0.44, 0.85), false, 2.0)
		draw_rect(r.grow(5.0), Color(0.96, 0.79, 0.44, 0.35), false, 1.0)
		# a compass rose in the corner
		var cr := o + Vector2(s - 54.0, 54.0)
		draw_circle(cr, 30.0, Color(0.03, 0.06, 0.045, 0.7))
		draw_arc(cr, 30.0, 0, TAU, 40, Color(0.96, 0.79, 0.44, 0.7), 1.5, true)
		draw_colored_polygon(PackedVector2Array([cr + Vector2(0, -26), cr + Vector2(6, 0), cr + Vector2(0, 6), cr + Vector2(-6, 0)]), Color(0.96, 0.79, 0.44))
		draw_colored_polygon(PackedVector2Array([cr + Vector2(0, 26), cr + Vector2(6, 0), cr + Vector2(0, -6), cr + Vector2(-6, 0)]), Color(0.5, 0.42, 0.3))
		draw_string(font, cr + Vector2(-6, -34), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.96, 0.79, 0.44))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		# landmarks: named once you've been near them
		for mk in markers:
			var wp2: Vector2 = mk[1]
			var sp := _w2s(wp2)
			if not r.has_point(sp):
				continue
			var known := explore.seen(wp2) > 0.25
			var col: Color = mk[2]
			if known:
				draw_circle(sp, 8.0, Color(0.03, 0.05, 0.04, 0.9))
				draw_circle(sp, 5.5, col)
				var name_w := font.get_string_size(String(mk[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
				var lp := sp + Vector2(-name_w * 0.5, -14)
				draw_string_outline(font, lp, String(mk[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, 17, 5, Color(0.02, 0.03, 0.02, 0.9))
				draw_string(font, lp, String(mk[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color(1.0, 0.95, 0.85))
			else:
				draw_string(font, sp + Vector2(-5, 6), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(1, 1, 1, 0.3))
		# lost notes that have shown themselves
		for n in get_tree().get_nodes_in_group("lost_note"):
			var nn := n as Node3D
			if nn == null or not nn.visible or not nn.is_inside_tree():
				continue
			var p2 := Vector2(nn.global_position.x, nn.global_position.z)
			if explore.seen(p2) < 0.25:
				continue
			var sp2 := _w2s(p2)
			var idx: int = nn.get("note")
			var pulse := 1.0 + 0.25 * sin(_t * 4.0)
			draw_circle(sp2, 13.0 * pulse, Color((GameState.NOTE_COLORS[idx] as Color), 0.2))
			draw_circle(sp2, 9.0, Color(0.03, 0.05, 0.04, 0.95))
			draw_circle(sp2, 7.0, GameState.NOTE_COLORS[idx])
			draw_string(font, sp2 + Vector2(-7, 5), GameState.NOTE_NAMES[idx], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.05, 0.05, 0.05))
		# the traveler
		if player != null and is_instance_valid(player):
			var pp := _w2s(Vector2(player.global_position.x, player.global_position.z))
			var yaw: float = player.call("get_yaw")
			var fwd := Vector2(-sin(yaw), -cos(yaw))
			var side := Vector2(-fwd.y, fwd.x)
			var ring := 14.0 + fmod(_t * 18.0, 22.0)
			draw_arc(pp, ring, 0, TAU, 32, Color(1.0, 0.9, 0.6, 0.6 * (1.0 - (ring - 14.0) / 22.0)), 2.0, true)
			var arrow := PackedVector2Array([pp + fwd * 14.0, pp - fwd * 8.0 + side * 9.0, pp - fwd * 3.0, pp - fwd * 8.0 - side * 9.0])
			draw_colored_polygon(arrow, Color(1.0, 0.86, 0.5))
			draw_polyline(PackedVector2Array([arrow[0], arrow[1], arrow[2], arrow[3], arrow[0]]), Color(0.1, 0.07, 0.02), 2.0, true)
