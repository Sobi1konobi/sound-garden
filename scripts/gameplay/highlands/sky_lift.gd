extends Node3D
## A sky lift: a platform hanging from strings that vanish into the sky.
## Pluck a higher note than the last one and it rises a level; a lower note
## lowers it. A column beside it shows every level as a gem.
## Set `levels` (absolute heights, low to high) and `level` before adding it.

signal moved(level: int)

const ML := preload("res://scripts/world/mesh_lib.gd")
const FX := preload("res://scripts/gameplay/fx.gd")
const SP := preload("res://scripts/gameplay/highlands/sky_props.gd")

const MEMORY := 5.0   # seconds a plucked note is remembered

var levels: Array[float] = [0.0, 4.0]
var level := 0
var deck_size := Vector2(4.4, 4.4)
## A lift can be dormant until something wakes it (the Lyre Lift).
var dormant := false
var dormant_text := "The lift's strings hang slack. It will not answer."
var reach := 13.0
var post_offset := Vector3(3.4, 0, 0)
## Scale mode (the Lyre Lift): each level is a note of the scale. Play the
## next note up to rise a level, the next note down to sink one.
var scale_mode := false

var _deck: AnimatableBody3D
var _gems: Array[StandardMaterial3D] = []
var _label: Label3D
var _last_rank := -100.0
var _last_t := -100.0
var _moving := false
var _time := 0.0
var _player: Node3D
var _strings: Array[MeshInstance3D] = []


func _ready() -> void:
	add_to_group("harp_target")
	add_to_group("interactable")
	set_meta("harp_range", reach)
	var wood := ML.std(Color(0.56, 0.4, 0.25), 0.85)
	var marble := SP.marble()

	_deck = AnimatableBody3D.new()
	_deck.sync_to_physics = true
	_deck.add_to_group("unsafe_ground")
	add_child(_deck)
	_deck.position = Vector3(0, levels[level], 0)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(deck_size.x, 0.4, deck_size.y)
	cs.shape = bs
	cs.position = Vector3(0, -0.2, 0)
	_deck.add_child(cs)
	var deck := ML.mesh_instance(ML.box(Vector3(deck_size.x - 0.3, 0.25, deck_size.y - 0.3)), wood)
	deck.position = Vector3(0, -0.13, 0)
	_deck.add_child(deck)
	for i in 4:
		var plank := ML.mesh_instance(ML.box(Vector3(deck_size.x - 0.4, 0.04, 0.06)), ML.std(Color(0.38, 0.26, 0.16), 0.9))
		plank.position = Vector3(0, 0.0, -deck_size.y * 0.5 + (i + 1) * deck_size.y / 5.0)
		_deck.add_child(plank)
	# marble rim and corner posts with gold rings
	for sx: float in [-1.0, 1.0]:
		var rim := ML.mesh_instance(ML.box(Vector3(0.25, 0.32, deck_size.y)), marble)
		rim.position = Vector3(sx * (deck_size.x * 0.5 - 0.12), -0.12, 0)
		_deck.add_child(rim)
		var rim2 := ML.mesh_instance(ML.box(Vector3(deck_size.x, 0.32, 0.25)), marble)
		rim2.position = Vector3(0, -0.12, sx * (deck_size.y * 0.5 - 0.12))
		_deck.add_child(rim2)
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		var p := Vector3(corner.x * (deck_size.x * 0.5 - 0.2), 0, corner.y * (deck_size.y * 0.5 - 0.2))
		var post := ML.mesh_instance(ML.cylinder(0.1, 0.13, 1.1, 8), marble)
		post.position = p + Vector3(0, 0.5, 0)
		_deck.add_child(post)
		var ring := ML.mesh_instance(ML.torus(0.1, 0.17), SP.gold())
		ring.position = p + Vector3(0, 1.1, 0)
		_deck.add_child(ring)
		var st := SP.sky_string(120.0, Color(1.0, 0.9, 0.62), 0.045)
		st.position = p + Vector3(0, 1.1 + 60.0, 0)
		_deck.add_child(st)
		_strings.append(st)
	# the underside: a hanging keel stone
	var keel := ML.mesh_instance(ML.cylinder(0.9, 0.1, 1.2, 10), marble)
	keel.position = Vector3(0, -0.85, 0)
	_deck.add_child(keel)

	# the level column beside the lift
	var bottom := levels[0]
	var top := levels[levels.size() - 1]
	var column := ML.mesh_instance(ML.cylinder(0.22, 0.28, top - bottom + 3.0, 10), SP.marble_carved(Color(1.0, 0.85, 0.5), 0.2))
	column.position = post_offset + Vector3(0, (top + bottom) * 0.5 - 0.5, 0)
	add_child(column)
	for k in levels.size():
		var gm := StandardMaterial3D.new()
		gm.albedo_color = Color(0.85, 0.85, 0.9)
		gm.roughness = 0.15
		gm.emission_enabled = true
		gm.emission = Color(1.0, 0.85, 0.5)
		gm.emission_energy_multiplier = 0.2
		var gem := ML.mesh_instance(ML.sphere(0.2, 12, 8), gm, false)
		gem.position = post_offset + Vector3(0, levels[k] + 0.6, 0)
		add_child(gem)
		_gems.append(gm)
		if scale_mode and k < 7:
			var n: int = GameState.REGION_SCALES[1][k]
			gm.emission = GameState.NOTE_COLORS[n]
			var nl := FX.label(GameState.NOTE_NAMES[n], GameState.NOTE_COLORS[n].lightened(0.35), 90, 0.007)
			nl.position = gem.position + Vector3(0, 0.75, 0)
			add_child(nl)
	_label = FX.label("", Color(1, 1, 1), 110, 0.006)
	_label.position = Vector3(0, 3.4, 0)
	_label.modulate.a = 0.0
	_deck.add_child(_label)
	_refresh_gems()
	if dormant:
		_set_strings_alpha(0.15)


func _physics_process(delta: float) -> void:
	_time += delta


func _refresh_gems() -> void:
	for k in _gems.size():
		_gems[k].emission_energy_multiplier = 4.0 if k == level else (0.6 if not dormant else 0.1)
		if scale_mode and not dormant:
			_gems[k].emission_energy_multiplier = 4.5 if k == level else (1.2 if k < level else 0.35)


func _set_strings_alpha(a: float) -> void:
	for s in _strings:
		var m := s.material_override as ShaderMaterial
		if m != null:
			m.set_shader_parameter("color", Color(1.0, 0.9, 0.62, a))


func wake() -> void:
	dormant = false
	_set_strings_alpha(1.0)
	_refresh_gems()
	FX.burst(get_parent(), _deck.global_position + Vector3(0, 1.5, 0), Color(1.0, 0.9, 0.6), 40, 5.0)


func deck_top() -> Vector3:
	return _deck.global_position


func get_harp_point() -> Vector3:
	# measured along the lift's whole travel, so it hears you from above or below
	if _player == null:
		_player = get_tree().get_first_node_in_group("player") as Node3D
	var x := global_position + Vector3(0, levels[level] + 1.0, 0)
	if _player != null:
		var lo := global_position.y + levels[0]
		var hi := global_position.y + levels[levels.size() - 1]
		x.y = clampf(_player.global_position.y + 1.2, lo, hi + 1.0)
	return x


func get_prompt() -> String:
	if dormant and scale_mode and GameState.strings_found >= 3:
		return "Offer the Lost Strings to the lift"
	return "Read the lift's column"


func get_interact_point() -> Vector3:
	# a sleeping lift that is ready for its strings answers anywhere on its deck
	if dormant and scale_mode and GameState.strings_found >= 3:
		return global_position + Vector3(0, levels[level] + 0.5, 0)
	return global_position + post_offset + Vector3(0, levels[level] + 0.5, 0)


func interact() -> void:
	if dormant:
		if scale_mode and GameState.strings_found >= 3:
			get_tree().call_group("highlands", "offer_strings")
		else:
			GameState.show_message(dormant_text, 4.5)
		return
	if scale_mode:
		var names: Array[String] = []
		for n in GameState.scale():
			names.append(GameState.NOTE_NAMES[n])
		GameState.show_message("Each gem on the column is a note: %s.\nPlay the next note up to rise, the next note down to sink." % " ".join(names), 5.5)
		return
	GameState.show_message("Carved arrows climb the column: ▲ a higher note raises the lift, ▼ a lower note lowers it.\nPluck two notes on the harp, one after the other.", 5.5)


func on_harp(note: int, _origin: Vector3, sweep: bool) -> void:
	if sweep:
		_wobble()
		return
	if dormant:
		_wobble()
		GameState.show_message(dormant_text, 3.0)
		return
	var col: Color = GameState.NOTE_COLORS[note]
	if scale_mode:
		var sc: Array = GameState.scale()
		var arrow2 := ""
		if level + 1 < levels.size() and note == sc[level + 1]:
			arrow2 = "  \u25b2"
			_move(1)
		elif level - 1 >= 0 and note == sc[level - 1]:
			arrow2 = "  \u25bc"
			_move(-1)
		else:
			_wobble()
			var nxt := ""
			if level + 1 < levels.size():
				nxt = GameState.NOTE_NAMES[sc[level + 1]]
			arrow2 = ("   next: " + nxt) if nxt != "" else ""
		_show_label(GameState.NOTE_NAMES[note] + arrow2, col)
		return
	var rank := GameState.pitch_rank(note)
	var arrow := ""
	if _time - _last_t < MEMORY and _last_rank > -50.0:
		if rank > _last_rank:
			arrow = "  ▲"
			_move(1)
		elif rank < _last_rank:
			arrow = "  ▼"
			_move(-1)
	_last_rank = rank
	_last_t = _time
	_show_label(GameState.NOTE_NAMES[note] + arrow, col)


func _show_label(text: String, col: Color) -> void:
	_label.text = text
	_label.modulate = Color(col.r, col.g, col.b, 1.0).lightened(0.3)
	var tw := _label.create_tween()
	tw.tween_interval(1.4)
	tw.tween_property(_label, "modulate:a", 0.0, 0.8)


func _move(dir: int) -> void:
	var target := clampi(level + dir, 0, levels.size() - 1)
	if target == level or _moving:
		_wobble()
		Audio.play_at("echo_fail", _deck.global_position, -8.0, 1.4)
		return
	level = target
	_moving = true
	_refresh_gems()
	Audio.play_at("lift", _deck.global_position, 2.0, 1.0 if dir > 0 else 0.85)
	FX.burst(get_parent(), _deck.global_position, Color(1.0, 0.9, 0.6), 14, 2.5)
	var dist := absf(_deck.position.y - levels[level])
	var tw := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tw.tween_property(_deck, "position:y", levels[level], clampf(dist / 4.5, 0.8, 2.6)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_callback(func() -> void:
		_moving = false
		moved.emit(level)
	)


func _wobble() -> void:
	var tw := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tw.tween_property(_deck, "rotation:z", 0.04, 0.08)
	tw.tween_property(_deck, "rotation:z", -0.03, 0.12)
	tw.tween_property(_deck, "rotation:z", 0.0, 0.1)


## Moves straight to a level (used when the region is restored).
func set_level_instant(k: int) -> void:
	level = clampi(k, 0, levels.size() - 1)
	_deck.position.y = levels[level]
	_refresh_gems()
