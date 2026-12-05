extends Node3D
## A sealed vault in a rock mound near the ruins. Its cracked stone face is
## too solid for the flute: a teaser for the Drum (Crystal Caverns).

const ML := preload("res://scripts/world/mesh_lib.gd")
const FX := preload("res://scripts/gameplay/fx.gd")

var _cd := 0.0
var _slab: MeshInstance3D
var _shake := 0.0


func _ready() -> void:
	add_to_group("note_target")
	var rock := ML.rock_mat(0.6)
	# the mound
	var specs := [[Vector3(-4.5, 1.5, -2.0), 4.2], [Vector3(4.6, 1.2, -1.6), 3.8], [Vector3(0, 4.6, -3.2), 4.6], [Vector3(-2.0, 0.6, -5.0), 4.0], [Vector3(2.8, 0.4, -5.2), 4.0]]
	var body := StaticBody3D.new()
	add_child(body)
	for i in specs.size():
		var spec: Array = specs[i]
		var r: float = spec[1]
		var blob := ML.mesh_instance(ML.lumpy_blob(r, 1500 + i, 0.25, 12, 16, 0.8), rock)
		blob.position = spec[0]
		add_child(blob)
		var cs := CollisionShape3D.new()
		var sph := SphereShape3D.new()
		sph.radius = r * 0.85
		cs.shape = sph
		cs.position = spec[0]
		body.add_child(cs)

	# the cracked slab door (faces +Z)
	_slab = ML.mesh_instance(ML.box(Vector3(4.2, 5.0, 1.0)), ML.rock_mat(0.25, Color(0.5, 0.5, 0.48)))
	_slab.position = Vector3(0, 2.5, 0.6)
	add_child(_slab)
	var frame := ML.std(Color(0.4, 0.4, 0.38), 0.9)
	for x in [-2.4, 2.4]:
		var post := ML.mesh_instance(ML.box(Vector3(0.6, 5.6, 1.4)), frame)
		post.position = Vector3(x, 2.8, 0.6)
		add_child(post)
	var lintel := ML.mesh_instance(ML.box(Vector3(5.4, 0.7, 1.5)), frame)
	lintel.position = Vector3(0, 5.6, 0.6)
	add_child(lintel)
	# crack lines across the face
	var crack_mat := ML.std(Color(0.08, 0.07, 0.07), 1.0)
	var pts := [Vector2(-1.6, 4.4), Vector2(-0.8, 3.4), Vector2(-1.1, 2.6), Vector2(0.1, 1.9), Vector2(-0.3, 1.0), Vector2(0.7, 0.2)]
	for i in pts.size() - 1:
		_crack(pts[i], pts[i + 1], crack_mat)
	_crack(Vector2(-0.8, 3.4), Vector2(0.8, 3.9), crack_mat)
	_crack(Vector2(0.1, 1.9), Vector2(1.5, 2.3), crack_mat)
	_crack(Vector2(-1.1, 2.6), Vector2(-1.9, 2.0), crack_mat)
	# a drum glyph carved above the door, a hint at what will open it
	var glyph := ML.mesh_instance(ML.cylinder(0.45, 0.45, 0.12, 20), ML.emissive(Color(0.95, 0.55, 0.3), 1.2))
	glyph.rotation.x = PI * 0.5
	glyph.position = Vector3(0, 6.4, 1.1)
	add_child(glyph)

	var slab_body := StaticBody3D.new()
	var scs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(5.4, 6.0, 1.4)
	scs.shape = bs
	scs.position = Vector3(0, 3.0, 0.6)
	slab_body.add_child(scs)
	add_child(slab_body)


func get_target_point() -> Vector3:
	return to_global(Vector3(0, 2.5, 1.1))


func _crack(a: Vector2, b: Vector2, mat: Material) -> void:
	var mid := (a + b) * 0.5
	var len_ab := a.distance_to(b)
	var c := ML.mesh_instance(ML.box(Vector3(len_ab, 0.07, 0.06)), mat, false)
	c.position = Vector3(mid.x, mid.y, 1.12)
	c.rotation.z = atan2(b.y - a.y, b.x - a.x)
	add_child(c)


func _process(delta: float) -> void:
	_cd = maxf(_cd - delta, 0.0)
	if _shake > 0.0:
		_shake = maxf(_shake - delta * 3.0, 0.0)
		_slab.position.x = sin(Time.get_ticks_msec() * 0.08) * 0.04 * _shake


func on_note_hit(_n: int, pos: Vector3) -> void:
	_shake = 1.0
	Audio.play_at("thud", pos, 2.0)
	FX.burst(get_parent(), pos, Color(0.7, 0.65, 0.55), 12, 2.0, 0.3)
	if _cd <= 0.0:
		_cd = 8.0
		GameState.show_message("The cracked wall barely trembles. The flute is too gentle.\nA heavier rhythm could shatter it... (The Drum: Crystal Caverns)", 5.0)
