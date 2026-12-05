extends Node3D
## A giant dormant flower bud. Play its note on the flute and it blooms,
## its stem rising and its petals opening into a platform you can stand on.
##
## Puzzle buds can be made harder:
##   wilt_time   seconds it stays open before it closes again (0 = never)
##   hear_range  it only stirs for a note played within this many metres
##               (measured across the ground; 0 = any range)
##   asleep      it ignores every note until wake() is called (the bell)
##   guard       a Callable(flower) -> bool asked before it opens; return
##               false to refuse (the spire's ascending-scale rule)
## A bloomed puzzle bud is "puzzle ground": standing on it doesn't recharge
## the wind, and the traveler isn't rescued back onto it.

signal opened(flower: Node3D)
signal wilted(flower: Node3D)

const ML := preload("res://scripts/world/mesh_lib.gd")
const FX := preload("res://scripts/gameplay/fx.gd")

var note := 0
var platform_height := 2.0
var decorative := false
var bloomed := false
var wilt_time := 0.0
var hear_range := 0.0
var asleep := false
var guard: Callable
var asleep_text := "This bud is fast asleep. Perhaps something nearby could wake it."

var _stem_pivot: Node3D
var _head: Node3D
var _bud: MeshInstance3D
var _petals: Array[Node3D] = []
var _label: Label3D
var _light: OmniLight3D
var _body: StaticBody3D
var _area: Area3D
var _hint_cd := 0.0
var _shake := 0.0
var _t := 0.0
var _open_t := 0.0
var _tween: Tween
var _petal_mat: StandardMaterial3D
var _petal_col := Color.WHITE
var _shapes: Array[CollisionShape3D] = []


func _ready() -> void:
	add_to_group("bloom_flower")
	if not decorative:
		add_to_group("note_target")
	var col: Color = GameState.NOTE_COLORS[note]
	var petal_col := col.lerp(Color(1, 1, 1), 0.25)
	if decorative:
		petal_col = [Color(0.75, 0.5, 0.95), Color(0.98, 0.62, 0.78), Color(0.55, 0.65, 1.0), Color(1.0, 0.85, 0.55)][note % 4]

	# stem (unit height, scaled by the pivot)
	_stem_pivot = Node3D.new()
	add_child(_stem_pivot)
	var stem := ML.mesh_instance(ML.cylinder(0.11, 0.18, 1.0, 8), ML.std(Color(0.3, 0.52, 0.22), 0.8))
	stem.position = Vector3(0, 0.5, 0)
	_stem_pivot.add_child(stem)
	_stem_pivot.scale = Vector3(1, 0.55, 1)
	# a couple of leaves at the base
	for i in 3:
		var leaf := ML.mesh_instance(ML.sphere(0.5, 10, 6), ML.std(Color(0.32, 0.55, 0.22), 0.8))
		var ang := float(i) / 3.0 * TAU
		leaf.scale = Vector3(1.0, 0.08, 0.38)
		leaf.position = Vector3(cos(ang) * 0.45, 0.08, sin(ang) * 0.45)
		leaf.rotation.y = -ang
		add_child(leaf)

	_head = Node3D.new()
	_head.position = Vector3(0, 0.55, 0)
	add_child(_head)
	var bud_mat := ML.std(petal_col.darkened(0.35), 0.6).duplicate() as StandardMaterial3D
	bud_mat.emission_enabled = true
	bud_mat.emission = col
	bud_mat.emission_energy_multiplier = 0.35
	_bud = ML.mesh_instance(ML.sphere(0.42, 16, 10), bud_mat)
	_bud.scale = Vector3(1.0, 1.55, 1.0)
	_bud.position = Vector3(0, 0.55, 0)
	_head.add_child(_bud)

	# petals, closed around the bud until it blooms
	var petal_mat := ML.std(petal_col, 0.55).duplicate() as StandardMaterial3D
	_petal_mat = petal_mat
	_petal_col = petal_col
	var petal_mesh := ML.sphere(0.5, 12, 6)
	for i in 7:
		var pivot := Node3D.new()
		pivot.rotation.y = float(i) / 7.0 * TAU
		_head.add_child(pivot)
		var hinge := Node3D.new()
		hinge.rotation.z = 1.35   # closed (petals point up)
		pivot.add_child(hinge)
		var petal := ML.mesh_instance(petal_mesh, petal_mat)
		petal.scale = Vector3(1.45, 0.09, 0.7)
		petal.position = Vector3(0.72, 0, 0)
		hinge.add_child(petal)
		hinge.scale = Vector3.ONE * 0.35
		_petals.append(hinge)
	var center := ML.mesh_instance(ML.cylinder(0.42, 0.5, 0.14, 16), ML.emissive(Color(1.0, 0.85, 0.4), 1.2))
	center.position = Vector3(0, 0.04, 0)
	center.scale = Vector3.ONE * 0.01
	center.name = "Center"
	_head.add_child(center)

	_light = OmniLight3D.new()
	_light.light_color = col
	_light.light_energy = 0.0
	_light.omni_range = 6.0
	_light.position = Vector3(0, 0.8, 0)
	_head.add_child(_light)

	if not decorative:
		_label = FX.label(GameState.NOTE_NAMES[note], col.lightened(0.35), 64, 0.006)
		_label.position = Vector3(0, 2.0, 0)
		add_child(_label)

	# the target the flute's notes hit
	_area = Area3D.new()
	_area.collision_layer = 8
	_area.collision_mask = 0
	_area.monitoring = false
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = 0.95
	cs.shape = sh
	cs.position = Vector3(0, 1.1, 0)
	_area.add_child(cs)
	add_child(_area)


func _process(delta: float) -> void:
	_t += delta
	_hint_cd = maxf(_hint_cd - delta, 0.0)
	if bloomed and wilt_time > 0.0:
		_open_t += delta
		var left := wilt_time - _open_t
		if left <= 2.5:
			# about to close: the petals tremble and pale, the light gutters
			var k := 1.0 - clampf(left / 2.5, 0.0, 1.0)
			_head.rotation.z = sin(_t * (18.0 + k * 22.0)) * 0.05 * k
			_petal_mat.albedo_color = _petal_col.lerp(Color(0.55, 0.5, 0.42), k * 0.7)
			_light.light_energy = 1.6 * (1.0 - k * 0.6) * (0.75 + 0.25 * sin(_t * 30.0))
		if left <= 0.0:
			wilt()
		return
	if _shake > 0.0:
		_shake = maxf(_shake - delta, 0.0)
		_head.rotation.z = sin(_t * 40.0) * 0.12 * _shake
	elif not bloomed:
		_head.rotation.z = sin(_t * 1.3 + position.x) * 0.04
	if _label != null and _label.visible:
		_label.position.y = 2.0 + sin(_t * 2.0) * 0.08


func get_target_point() -> Vector3:
	return global_position + Vector3(0, 1.1, 0)


func on_note_hit(n: int, _pos: Vector3) -> void:
	if bloomed:
		FX.burst(get_parent(), global_position + Vector3(0, platform_height, 0), GameState.NOTE_COLORS[n], 8, 2.0)
		return
	if decorative:
		_shake = 0.6
		return
	if asleep:
		_shake = 0.4
		if _hint_cd <= 0.0:
			_hint_cd = 3.0
			GameState.show_message(asleep_text, 3.0)
		return
	if hear_range > 0.0:
		var pl := get_tree().get_first_node_in_group("player") as Node3D
		var off := pl.global_position - global_position if pl != null else Vector3.ZERO
		if Vector2(off.x, off.z).length() > hear_range:
			_shake = 0.6
			Audio.play_at("echo_fail", global_position, -8.0, 1.4)
			if _hint_cd <= 0.0:
				_hint_cd = 3.0
				GameState.show_message("The bud stirs, but the note was too faint. Play it from closer.", 2.5)
			return
	if n == note:
		if guard.is_valid() and not bool(guard.call(self)):
			_shake = 0.8
			return
		bloom(false)
	else:
		_shake = 0.6
		Audio.play_at("echo_fail", global_position, -6.0, 1.3)
		if _hint_cd <= 0.0:
			_hint_cd = 3.0
			GameState.show_message("This bud stirs only for the note %s." % GameState.NOTE_NAMES[note], 2.5)


func wake() -> void:
	asleep = false


func time_left() -> float:
	return wilt_time - _open_t if bloomed and wilt_time > 0.0 else INF


## Makes the bud glimmer (the bell calls on this as a hint).
func hint_pulse() -> void:
	if bloomed:
		return
	_shake = 0.8
	FX.burst(get_parent(), global_position + Vector3(0, 1.3, 0), GameState.NOTE_COLORS[note], 12, 2.0)


func bloom(silent: bool) -> void:
	if bloomed:
		return
	bloomed = true
	_open_t = 0.0
	remove_from_group("note_target")
	if _label != null:
		_label.visible = false
	_petal_mat.albedo_color = _petal_col
	var h := maxf(platform_height, 0.8)
	if _tween != null:
		_tween.kill()
	_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var tw := _tween
	tw.tween_property(_stem_pivot, "scale", Vector3(1.6, h, 1.6), 1.1)
	tw.tween_property(_head, "position", Vector3(0, h, 0), 1.1)
	tw.tween_property(_bud, "scale", Vector3(0.6, 0.35, 0.6), 0.8)
	tw.tween_property(_bud, "position", Vector3(0, 0.1, 0), 0.8)
	tw.tween_property(_head.get_node("Center"), "scale", Vector3.ONE * 2.6, 1.0)
	for i in _petals.size():
		var hinge := _petals[i]
		tw.tween_property(hinge, "rotation:z", 0.12, 1.0).set_delay(0.35 + i * 0.04)
		tw.tween_property(hinge, "scale", Vector3.ONE * 1.25, 1.0).set_delay(0.35)
	tw.tween_property(_light, "light_energy", 1.6, 1.2)
	if not decorative:
		# the open flower becomes a platform
		if _body == null:
			_body = StaticBody3D.new()
			if wilt_time > 0.0:
				_body.add_to_group("puzzle_ground")
			var cs := CollisionShape3D.new()
			var cyl := CylinderShape3D.new()
			cyl.radius = 1.45
			cyl.height = 0.4
			cs.shape = cyl
			cs.position = Vector3(0, h - 0.1, 0)
			_body.add_child(cs)
			# the stem itself is solid too, so you can't walk through it
			var stem_cs := CollisionShape3D.new()
			var stem_shape := CylinderShape3D.new()
			stem_shape.radius = 0.28
			stem_shape.height = h
			stem_cs.shape = stem_shape
			stem_cs.position = Vector3(0, h * 0.5, 0)
			_body.add_child(stem_cs)
			_shapes = [cs, stem_cs]
			add_child(_body)
		else:
			for c in _shapes:
				c.set_deferred("disabled", false)
	if not silent:
		Audio.play_at("bloom", global_position + Vector3(0, h, 0), 2.0)
		Audio.play_at("bell_small", global_position, -8.0, 1.0 + note * 0.06)
		get_tree().create_timer(0.5).timeout.connect(_late_burst.bind(h))
	opened.emit(self)


## Closes back into a bud: the petals fold, the stem sinks and the platform
## is gone (anyone standing on it drops). It can be bloomed again.
func wilt(quick: bool = false) -> void:
	if not bloomed or decorative:
		return
	bloomed = false
	_open_t = 0.0
	add_to_group("note_target")
	if _label != null:
		_label.visible = true
	for c in _shapes:
		c.set_deferred("disabled", true)
	var dur := 0.45 if quick else 0.9
	if _tween != null:
		_tween.kill()
	_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	var tw := _tween
	tw.tween_property(_stem_pivot, "scale", Vector3(1, 0.55, 1), dur)
	tw.tween_property(_head, "position", Vector3(0, 0.55, 0), dur)
	tw.tween_property(_head, "rotation:z", 0.0, dur)
	tw.tween_property(_bud, "scale", Vector3(1.0, 1.55, 1.0), dur)
	tw.tween_property(_bud, "position", Vector3(0, 0.55, 0), dur)
	tw.tween_property(_head.get_node("Center"), "scale", Vector3.ONE * 0.01, dur * 0.7)
	for hinge in _petals:
		tw.tween_property(hinge, "rotation:z", 1.35, dur * 0.8)
		tw.tween_property(hinge, "scale", Vector3.ONE * 0.35, dur * 0.8)
	tw.tween_property(_light, "light_energy", 0.0, dur)
	tw.tween_property(_petal_mat, "albedo_color", _petal_col, dur)
	Audio.play_at("puff", global_position + Vector3(0, platform_height, 0), -8.0, 0.8)
	FX.burst(get_parent(), global_position + Vector3(0, maxf(platform_height, 0.8), 0), _petal_col, 12, 2.0, 0.25)
	wilted.emit(self)


func _late_burst(h: float) -> void:
	if is_inside_tree():
		FX.burst(get_parent(), global_position + Vector3(0, h, 0), GameState.NOTE_COLORS[note], 30, 4.5)
