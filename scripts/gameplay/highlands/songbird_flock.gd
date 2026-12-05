extends Node3D
## A flock of songbirds around a roost tree. Once gathered, they sing a short
## phrase; play it back on the harp and they lift you along `path_up`.
## From the top, they will carry you back down along `path_down`.

signal gathered_signal
signal lifted

const ML := preload("res://scripts/world/mesh_lib.gd")
const FX := preload("res://scripts/gameplay/fx.gd")

const SING_EVERY := 8.0
const LISTEN_RANGE := 20.0

var roost := Vector3.ZERO           # centre of the birds' circle
var listen_point := Vector3.ZERO    # ground spot near the roost tree
var phrase: Array[int] = [4, 6, 1]
var path_up: Array[Vector3] = []
var path_down: Array[Vector3] = []
var bird_count := 14
var gathered := false
var at_top := false

var _birds: Array[Node3D] = []
var _wings: Array = []
var _phase: Array[float] = []
var _radius: Array[float] = []
var _height: Array[float] = []
var _speed: Array[float] = []
var _center := Vector3.ZERO
var _sing_t := 3.0
var _progress := 0
var _carrying := false
var _player: Node3D
var _t := 0.0


func _ready() -> void:
	add_to_group("interactable")
	_center = roost
	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = Color(0.98, 0.95, 0.88)
	body_mat.roughness = 0.6
	body_mat.emission_enabled = true
	body_mat.emission = Color(1.0, 0.85, 0.5)
	body_mat.emission_energy_multiplier = 0.25
	var wing_mat := StandardMaterial3D.new()
	wing_mat.albedo_color = Color(1.0, 0.9, 0.65)
	wing_mat.roughness = 0.6
	wing_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var beak_mat := ML.std(Color(1.0, 0.65, 0.25), 0.5)
	var body_mesh := ML.sphere(0.16, 10, 8)
	var wing_mesh := ML.box(Vector3(0.42, 0.02, 0.2))
	for i in bird_count:
		var b := Node3D.new()
		add_child(b)
		var body := ML.mesh_instance(body_mesh, body_mat, false)
		body.scale = Vector3(0.85, 0.8, 1.4)
		b.add_child(body)
		var head := ML.mesh_instance(ML.sphere(0.1, 8, 6), body_mat, false)
		head.position = Vector3(0, 0.08, -0.2)
		b.add_child(head)
		var beak := ML.mesh_instance(ML.cylinder(0.0, 0.035, 0.1, 5), beak_mat, false)
		beak.rotation.x = -PI * 0.5
		beak.position = Vector3(0, 0.07, -0.32)
		b.add_child(beak)
		var tail := ML.mesh_instance(ML.box(Vector3(0.14, 0.02, 0.22)), wing_mat, false)
		tail.position = Vector3(0, 0.02, 0.26)
		b.add_child(tail)
		var pair: Array[Node3D] = []
		for side: float in [-1.0, 1.0]:
			var pv := Node3D.new()
			pv.position = Vector3(side * 0.1, 0.05, 0)
			b.add_child(pv)
			var w := ML.mesh_instance(wing_mesh, wing_mat, false)
			w.position = Vector3(side * 0.21, 0, 0)
			pv.add_child(w)
			pair.append(pv)
		_wings.append(pair)
		_birds.append(b)
		_phase.append(randf() * TAU)
		_radius.append(randf_range(3.5, 7.5))
		_height.append(randf_range(-1.5, 2.5))
		_speed.append(randf_range(0.5, 0.9) * (1.0 if randf() < 0.75 else -1.0))
		b.position = roost + Vector3(cos(_phase[i]) * _radius[i], _height[i], sin(_phase[i]) * _radius[i])
		b.visible = i < 3
	GameState.harp_played.connect(_on_harp_played)


## The scattered flock returns once the shrikes are calmed.
func gather() -> void:
	if gathered:
		return
	gathered = true
	for b in _birds:
		if not b.visible:
			b.visible = true
			b.position = roost + Vector3(randf_range(-30, 30), randf_range(12, 25), randf_range(-30, 30))
	_sing_t = 3.5
	gathered_signal.emit()


func _process(delta: float) -> void:
	_t += delta
	if _player == null:
		_player = get_tree().get_first_node_in_group("player") as Node3D
	var carry_center := Vector3.ZERO
	if _carrying and _player != null:
		carry_center = _player.global_position + Vector3(0, 1.6, 0)
	for i in _birds.size():
		var b := _birds[i]
		if not b.visible:
			continue
		_phase[i] += _speed[i] * delta
		var target: Vector3
		if _carrying:
			var a := _phase[i] * 3.0
			target = carry_center + Vector3(cos(a) * 1.4, 0.6 + sin(a * 1.3) * 0.5 + (i % 3) * 0.35, sin(a) * 1.4)
		else:
			target = _center + Vector3(cos(_phase[i]) * _radius[i], _height[i] + sin(_t + i) * 0.6, sin(_phase[i]) * _radius[i])
		var to := target - b.position
		b.position += to * clampf(delta * (6.0 if _carrying else 1.6), 0.0, 1.0)
		if to.length() > 0.01:
			b.rotation.y = lerp_angle(b.rotation.y, atan2(-to.x, -to.z), clampf(delta * 6.0, 0.0, 1.0))
		var flap := sin(_t * (18.0 if _carrying else 12.0) + i)
		var pair: Array = _wings[i]
		(pair[0] as Node3D).rotation.z = flap * 0.7
		(pair[1] as Node3D).rotation.z = -flap * 0.7
	if gathered and not _carrying and not at_top:
		_sing_t -= delta
		if _sing_t <= 0.0:
			_sing_t = SING_EVERY
			if _player != null and _player.global_position.distance_to(roost) < 45.0 and GameState.in_game:
				sing()


## The flock sings its phrase, with each note shown above the roost.
func sing() -> void:
	for k in phrase.size():
		var n := phrase[k]
		get_tree().create_timer(0.55 * k).timeout.connect(func() -> void:
			if not is_inside_tree():
				return
			var pos := roost + Vector3((k - (phrase.size() - 1) * 0.5) * 1.6, 3.0, 0)
			Audio.play_at("tweet_%d" % n, pos, 2.0)
			var l := FX.label(GameState.NOTE_NAMES[n], GameState.NOTE_COLORS[n].lightened(0.3), 130, 0.008)
			add_child(l)
			l.global_position = pos
			var tw := l.create_tween().set_parallel(true)
			tw.tween_property(l, "position:y", l.position.y + 1.5, 2.2)
			tw.tween_property(l, "modulate:a", 0.0, 2.2).set_delay(0.6)
			tw.chain().tween_callback(l.queue_free)
		)


func _on_harp_played(note: int, pos: Vector3, sweep: bool) -> void:
	if not gathered or _carrying or at_top or sweep:
		return
	if pos.distance_to(roost) > LISTEN_RANGE and pos.distance_to(listen_point) > LISTEN_RANGE:
		return
	if note == phrase[_progress]:
		_progress += 1
		FX.burst(get_parent(), roost + Vector3(0, 2.0, 0), GameState.NOTE_COLORS[note], 10, 3.0)
		if _progress >= phrase.size():
			_progress = 0
			_carry(path_up, false)
	else:
		_progress = 1 if note == phrase[0] else 0


func _carry(path: Array[Vector3], down: bool) -> void:
	if _player == null or path.size() < 2:
		return
	var pts: Array[Vector3] = [_player.global_position]
	pts.append_array(path)
	_carrying = true
	Audio.play("chord_ok", 0.0)
	for k in 4:
		get_tree().create_timer(0.3 * k).timeout.connect(func() -> void:
			Audio.play("tweet_%d" % phrase[k % phrase.size()], -2.0))
	if not down:
		GameState.show_message("The songbirds sing your melody back... and lift you into the sky!", 3.5)
	_player.call("carry_along", pts, 5.5 if not down else 4.5)
	await Signal(_player, "carry_finished")
	_carrying = false
	at_top = not down
	_center = (path[path.size() - 1] + Vector3(0, 5.0, 0)) if not down else roost
	if not down:
		lifted.emit()


func carry_down() -> void:
	if _carrying:
		return
	_carry(path_down, true)


func get_prompt() -> String:
	if _carrying:
		return ""
	if at_top:
		return "Call the songbirds to carry you down"
	if gathered:
		return "Listen to the songbirds"
	return ""


func get_interact_point() -> Vector3:
	if at_top and path_up.size() > 0:
		return path_up[path_up.size() - 1]
	return listen_point


func interact() -> void:
	if at_top:
		carry_down()
	elif gathered:
		_sing_t = SING_EVERY
		sing()
		var names: Array[String] = []
		for n in phrase:
			names.append(GameState.NOTE_NAMES[n])
		GameState.show_message("The songbirds sing %s. Play it back to them on the harp." % " - ".join(names), 4.5)
