extends Node3D
## The Drowned Gate: a great arch of green-stained stone sunk to its knees
## in the mire, its doors sealed, seven empty sockets set in a curve over
## the lintel. Play the whole scale of B minor, rising - B C# D E F# G A -
## near it and each note lights its socket; the last one unseals it and
## the doors grind down into the mud. It only answers once every note of
## the scale has been won back.

signal opened

const ML := preload("res://scripts/world/mesh_lib.gd")
const FX := preload("res://scripts/gameplay/fx.gd")
const CK := preload("res://scripts/gameplay/creature_kit.gd")
const SP := preload("res://scripts/world/swamp_props.gd")
const FL := preload("res://scripts/world/flora.gd")

const ORDER := [6, 8, 1, 2, 7, 4, 5]
const LISTEN := 18.0
const WIDTH := 10.0
const HEIGHT := 8.0

var _progress := 0
var _open := false
var _doors: Array[Node3D] = []
var _door_bodies: Array[CollisionShape3D] = []
var _sockets: Array[MeshInstance3D] = []
var _socket_mats: Array[StandardMaterial3D] = []
var _lights: Array[OmniLight3D] = []
var _player: Node3D
var _last_t := 0.0
var _t := 0.0
var _hinted := false
var _door_y := 0.0
var _rune_mat: StandardMaterial3D


func _ready() -> void:
	add_to_group("drowned_gate")
	_player = get_tree().get_first_node_in_group("player") as Node3D
	_build()
	GameState.note_played.connect(_on_note)


func _build() -> void:
	var sm := SP.stone(0.8, 1.0, Color(0.38, 0.42, 0.36))
	var dark := SP.stone(0.6, 0.0, Color(0.26, 0.3, 0.26))
	# two massive pillars and a stepped lintel
	for side: float in [-1.0, 1.0]:
		var x := side * (WIDTH * 0.5 + 1.2)
		SP.part(self, ML.box(Vector3(2.4, HEIGHT + 2.0, 2.6)), sm, Transform3D(Basis(), Vector3(x, HEIGHT * 0.5, 0)))
		SP.box_body(self, Vector3(2.4, HEIGHT + 2.0, 2.6), Transform3D(Basis(), Vector3(x, HEIGHT * 0.5, 0)))
		SP.part(self, ML.box(Vector3(3.0, 0.6, 3.2)), dark, Transform3D(Basis(), Vector3(x, HEIGHT + 1.2, 0)))
		SP.part(self, ML.box(Vector3(3.0, 0.8, 3.2)), dark, Transform3D(Basis(), Vector3(x, 0.0, 0)))
		# a weeping face carved on each pillar
		var face := Node3D.new()
		face.position = Vector3(x, HEIGHT * 0.62, 1.32)
		add_child(face)
		face.add_child(ML.mesh_instance(CK.ellipsoid(0.7, 0.9, 0.2, 8, 12), dark))
		for e: float in [-1.0, 1.0]:
			var eye := ML.mesh_instance(CK.ellipsoid(0.16, 0.08, 0.1, 6, 8), ML.std(Color(0.05, 0.06, 0.05), 1.0), false)
			eye.position = Vector3(e * 0.28, 0.18, 0.15)
			face.add_child(eye)
			var tear := ML.mesh_instance(ML.box(Vector3(0.06, 0.8, 0.05)), ML.emissive(Color(0.4, 0.8, 0.7), 0.8), false)
			tear.position = Vector3(e * 0.28, -0.3, 0.16)
			face.add_child(tear)
	SP.part(self, ML.box(Vector3(WIDTH + 5.4, 1.4, 2.8)), sm, Transform3D(Basis(), Vector3(0, HEIGHT + 0.7, 0)))
	SP.box_body(self, Vector3(WIDTH + 5.4, 1.4, 2.8), Transform3D(Basis(), Vector3(0, HEIGHT + 0.7, 0)))
	# the arc of seven sockets
	for i in ORDER.size():
		var t := float(i) / (ORDER.size() - 1)
		var a := lerpf(-0.95, 0.95, t)
		var p := Vector3(sin(a) * 4.6, HEIGHT + 1.6 + cos(a) * 1.6, 1.45)
		SP.part(self, ML.cylinder(0.42, 0.48, 0.3, 14), dark, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), p - Vector3(0, 0, 0.1)))
		var m := ML.emissive(GameState.NOTE_COLORS[ORDER[i]], 0.0)
		m.albedo_color = Color(0.15, 0.16, 0.14)
		var gem := ML.mesh_instance(CK.ellipsoid(0.28, 0.28, 0.14, 8, 12), m, false)
		gem.position = p + Vector3(0, 0, 0.12)
		add_child(gem)
		_sockets.append(gem)
		_socket_mats.append(m)
		var l := OmniLight3D.new()
		l.light_color = GameState.NOTE_COLORS[ORDER[i]]
		l.light_energy = 0.0
		l.omni_range = 4.0
		l.position = p + Vector3(0, 0, 0.6)
		add_child(l)
		_lights.append(l)
		var lb := FX.label(GameState.NOTE_NAMES[ORDER[i]], Color(0.75, 0.8, 0.7), 64, 0.006)
		lb.position = p + Vector3(0, -0.62, 0.2)
		lb.modulate.a = 0.6
		add_child(lb)
	SP.part(self, ML.box(Vector3(WIDTH + 5.0, 0.3, 0.6)), dark, Transform3D(Basis(), Vector3(0, HEIGHT + 2.6, 1.1)))
	# the doors: two great slabs carved with a drowned tree
	_rune_mat = ML.emissive(Color(0.5, 0.9, 0.75), 0.3)
	for side: float in [-1.0, 1.0]:
		var d := Node3D.new()
		d.position = Vector3(side * WIDTH * 0.25, 0, 0)
		add_child(d)
		SP.part(d, ML.box(Vector3(WIDTH * 0.5 - 0.05, HEIGHT, 0.7)), dark, Transform3D(Basis(), Vector3(0, HEIGHT * 0.5, 0)))
		for k in 5:
			var r := ML.mesh_instance(ML.box(Vector3(0.08, randf_range(1.0, 3.0), 0.05)), _rune_mat, false)
			r.position = Vector3(randf_range(-1.8, 1.8), randf_range(1.5, 6.0), 0.38)
			r.rotation.z = randf_range(-0.5, 0.5)
			d.add_child(r)
		var ring := ML.mesh_instance(ML.torus(0.7, 0.85), ML.std(Color(0.3, 0.38, 0.32), 0.4, 0.6))
		ring.position = Vector3(-side * 1.6, HEIGHT * 0.45, 0.42)
		ring.rotation.x = PI * 0.5
		d.add_child(ring)
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(WIDTH * 0.5, HEIGHT, 0.8)
		cs.shape = box
		cs.position.y = HEIGHT * 0.5
		body.add_child(cs)
		d.add_child(body)
		_doors.append(d)
		_door_bodies.append(cs)
	# moss and roots creeping over it all
	var moss := SP.moss_material()
	for k in 9:
		var mm := ML.mesh_instance(SP.moss_strands(500 + k, 6, 2.2), moss, false)
		mm.position = Vector3(randf_range(-WIDTH * 0.5 - 2.0, WIDTH * 0.5 + 2.0), HEIGHT + 0.1, randf_range(-1.2, 1.4))
		add_child(mm)
	var ivy_mat := FL.leaf_material("cluster", 4.0, {"leaf_color": Color(0.26, 0.4, 0.16)})
	for side: float in [-1.0, 1.0]:
		var ivy := ML.mesh_instance(FL.ivy(2.2, 6.0, 31 + int(side)), ivy_mat)
		ivy.position = Vector3(side * (WIDTH * 0.5 + 1.2), HEIGHT, 1.33)
		add_child(ivy)


func is_open() -> bool:
	return _open


func _on_note(n: int, _pos: Vector3) -> void:
	if _open or _player == null:
		return
	if _player.global_position.distance_to(global_position) > LISTEN:
		return
	var missing := 0
	for i in ORDER:
		if not GameState.has_note(i):
			missing += 1
	if missing > 0:
		if not _hinted or _t - _last_t > 20.0:
			_hinted = true
			_last_t = _t
			GameState.show_message("The sockets stay dark. The gate wants the whole scale of B minor,\nand %d of its notes are still lost in the swamp." % missing, 4.5)
		return
	if n == ORDER[_progress]:
		_light(_progress, true)
		_progress += 1
		if _progress >= ORDER.size():
			_unseal()
	else:
		if _progress > 0:
			Audio.play_at("echo_fail", global_position + Vector3(0, 6, 0), -4.0, 0.85)
			for i in _progress:
				_light(i, false)
		_progress = 0
		if n == ORDER[0]:
			_light(0, true)
			_progress = 1
		if not _hinted:
			_hinted = true
			GameState.show_message("Play the scale of B minor, rising: B C♯ D E F♯ G A.", 4.0)


func _light(i: int, on: bool) -> void:
	var m := _socket_mats[i]
	var col: Color = GameState.NOTE_COLORS[ORDER[i]]
	m.albedo_color = col if on else Color(0.15, 0.16, 0.14)
	m.emission = col
	m.emission_energy_multiplier = 3.0 if on else 0.0
	_lights[i].light_energy = 1.6 if on else 0.0
	if on:
		FX.sparkle_burst(get_parent(), _sockets[i].global_position, col, 14, 1.5, 0.12)
		Audio.play_at("chime_%d" % ORDER[i], _sockets[i].global_position, -2.0)


func _unseal() -> void:
	_open = true
	Audio.play_at("chord_ok", global_position + Vector3(0, 6, 0), 2.0)
	GameState.show_message("The Drowned Gate unseals. Beyond it lies the Heart of the Mire...\nSomething vast stirs in the mud.", 5.0)
	await get_tree().create_timer(1.0).timeout
	set_doors(false)
	opened.emit()


## Opens (false) or shuts (true) the doors; used for the fight in the Heart of the Mire.
func set_doors(shut: bool) -> void:
	Audio.play_at("slam" if shut else "thud", global_position + Vector3(0, 2, 0), 4.0, 0.5)
	FX.smoke_puff(get_parent(), global_position + Vector3(0, 0.5, 0), 6.0, Color(0.45, 0.42, 0.32), 22)
	var tw := create_tween().set_parallel(true)
	for d in _doors:
		tw.tween_property(d, "position:y", 0.0 if shut else -HEIGHT - 0.4, 0.6 if shut else 3.5).set_trans(Tween.TRANS_SINE)
	for cs in _door_bodies:
		cs.set_deferred("disabled", not shut)
	_rune_mat.emission_energy_multiplier = 2.0 if shut else 0.3


func light_all() -> void:
	for i in ORDER.size():
		_light(i, true)


func _process(delta: float) -> void:
	if _player == null:
		_player = get_tree().get_first_node_in_group("player") as Node3D
	_t += delta
	if _open:
		return
	# the lit sockets pulse while you're working through the scale
	for i in _progress:
		_socket_mats[i].emission_energy_multiplier = 2.6 + sin(_t * 4.0 + i) * 0.6
