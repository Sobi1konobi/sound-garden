extends Node3D
## The lectern in the Chapel of the Drowned Choir, where the last of the
## marsh-folk left her violin. It hums softly to itself, a single long note
## that hangs in the flooded nave. Take it to play the violin: hold a note
## to send out a beam that stills drifting things, slows time and wears
## creatures down; right-click to raise a shield against the fog.

signal taken

const ML := preload("res://scripts/world/mesh_lib.gd")
const FX := preload("res://scripts/gameplay/fx.gd")
const CK := preload("res://scripts/gameplay/creature_kit.gd")
const SP := preload("res://scripts/world/swamp_props.gd")

var _violin: Node3D
var _halo: MeshInstance3D
var _light: OmniLight3D
var _beam: MeshInstance3D
var _motes: GPUParticles3D
var _t := 0.0
var _taken := false
var _hum: AudioStreamPlayer3D


func _ready() -> void:
	add_to_group("interactable")
	var wood := SP.wood(Vector3.UP, Vector3.RIGHT, 0.0, 2)
	var dark := SP.wood(Vector3.RIGHT, Vector3.UP, 0.0, 1)
	# a carved wooden lectern, its top sloped like a music stand
	SP.part(self, ML.cylinder(0.5, 0.6, 0.18, 12), dark, Transform3D(Basis(), Vector3(0, 0.09, 0)))
	SP.part(self, ML.cylinder(0.13, 0.17, 1.0, 10), wood, Transform3D(Basis(), Vector3(0, 0.65, 0)))
	for k in 3:
		var a := float(k) / 3.0 * TAU
		SP.part(self, ML.box(Vector3(0.08, 0.55, 0.3)), dark, Transform3D(Basis(Vector3.UP, a), Vector3(cos(a) * 0.2, 0.35, sin(a) * 0.2)))
	SP.part(self, ML.box(Vector3(0.95, 0.06, 0.65)), wood, Transform3D(Basis(Vector3.RIGHT, -0.45), Vector3(0, 1.22, 0)))
	SP.part(self, ML.box(Vector3(0.95, 0.12, 0.05)), dark, Transform3D(Basis(Vector3.RIGHT, -0.45), Vector3(0, 1.1, 0.3)))
	# an old songbook, swollen with damp
	SP.part(self, ML.box(Vector3(0.6, 0.06, 0.42)), ML.std(Color(0.4, 0.26, 0.18), 0.9), Transform3D(Basis(Vector3.RIGHT, -0.45), Vector3(0, 1.27, -0.02)))
	SP.part(self, ML.box(Vector3(0.56, 0.02, 0.4)), ML.std(Color(0.85, 0.8, 0.66), 0.95), Transform3D(Basis(Vector3.RIGHT, -0.45), Vector3(0, 1.31, -0.02)))
	SP.box_body(self, Vector3(0.9, 1.3, 0.7), Transform3D(Basis(), Vector3(0, 0.65, 0)))
	# candles burning down to stubs either side
	for side: float in [-1.0, 1.0]:
		SP.part(self, ML.cylinder(0.04, 0.045, 0.22, 8), ML.std(Color(0.9, 0.86, 0.72), 0.7), Transform3D(Basis(), Vector3(side * 0.42, 1.38, 0.18)))
		var flame := ML.mesh_instance(CK.ellipsoid(0.03, 0.06, 0.03, 6, 8), CK.glow(Color(1.0, 0.72, 0.35), 4.0), false)
		flame.position = Vector3(side * 0.42, 1.54, 0.18)
		add_child(flame)
	# the violin floats above, turning slowly in a ring of light
	_violin = Node3D.new()
	_violin.position = Vector3(0, 2.1, 0)
	add_child(_violin)
	_build_violin(_violin)
	_halo = ML.mesh_instance(ML.torus(0.62, 0.68), ML.emissive(Color(1.0, 0.55, 0.75), 2.5, true), false)
	_halo.position = Vector3(0, 2.1, 0)
	add_child(_halo)
	_motes = FX.sparkles(Color(1.0, 0.65, 0.8), 0.8, 20)
	_motes.position = Vector3(0, 2.1, 0)
	add_child(_motes)
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.6, 0.78)
	_light.light_energy = 2.4
	_light.omni_range = 9.0
	_light.position = Vector3(0, 2.3, 0)
	add_child(_light)
	var bm := ML.emissive(Color(1.0, 0.6, 0.8), 1.0, true)
	bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bm.albedo_color.a = 0.1
	_beam = ML.mesh_instance(ML.cylinder(0.25, 0.45, 60.0, 12), bm, false)
	_beam.position = Vector3(0, 32.0, 0)
	add_child(_beam)
	# it hums: a long, quiet violin note
	_hum = AudioStreamPlayer3D.new()
	_hum.bus = "SFX"
	_hum.volume_db = -14.0
	_hum.unit_size = 6.0
	_hum.max_distance = 30.0
	_hum.position = Vector3(0, 2.1, 0)
	add_child(_hum)
	_start_hum()


func _start_hum() -> void:
	if not Audio.has_violin_sounds():
		get_tree().create_timer(1.0).timeout.connect(_start_hum)
		return
	if _taken:
		return
	var sp: Array = Audio.violin_stream(6)
	if sp[0] != null:
		_hum.stream = sp[0]
		_hum.pitch_scale = float(sp[1]) * 0.5
		_hum.play()


func _build_violin(root: Node3D) -> void:
	var body := CK.mat("chitin", Color(0.55, 0.26, 0.12))
	var dark := ML.std(Color(0.08, 0.05, 0.04), 0.4)
	root.add_child(_mi(CK.ellipsoid(0.17, 0.035, 0.12, 8, 14), body, Vector3(0, 0.12, 0)))
	root.add_child(_mi(CK.ellipsoid(0.2, 0.035, 0.15, 8, 14), body, Vector3(0, -0.13, 0)))
	root.add_child(_mi(CK.ellipsoid(0.12, 0.034, 0.08, 6, 10), body, Vector3(0, 0.0, 0)))
	root.rotation.x = PI * 0.5
	var neck := _mi(ML.box(Vector3(0.045, 0.32, 0.025)), dark, Vector3(0, 0.42, 0.03))
	root.add_child(neck)
	root.add_child(_mi(ML.torus(0.025, 0.045), body, Vector3(0, 0.6, 0.03)))
	for k in 4:
		var s := _mi(ML.box(Vector3(0.003, 0.65, 0.003)), ML.emissive(Color(1, 0.95, 0.85), 0.6), Vector3(-0.015 + k * 0.01, 0.2, 0.05))
		root.add_child(s)
	var bow := _mi(ML.box(Vector3(0.012, 0.75, 0.012)), ML.std(Color(0.35, 0.2, 0.1), 0.5), Vector3(0.28, 0.0, 0.0))
	bow.rotation.z = 0.25
	root.add_child(bow)


func _mi(mesh: Mesh, mat: Material, pos: Vector3) -> MeshInstance3D:
	var m := ML.mesh_instance(mesh, mat, false)
	m.position = pos
	return m


func _process(delta: float) -> void:
	_t += delta
	if _taken:
		return
	_violin.rotation.y += delta * 0.6
	_violin.position.y = 2.1 + sin(_t * 1.4) * 0.1
	_halo.rotation.x = sin(_t * 0.5) * 0.4
	_halo.rotation.z += delta * 0.4
	_light.light_energy = 2.2 + sin(_t * 2.1) * 0.4


func get_prompt() -> String:
	return "" if _taken else "Take the Violin"


func get_interact_point() -> Vector3:
	return global_position + Vector3(0, 1.0, 0)


func interact() -> void:
	if _taken:
		return
	_taken = true
	_hum.stop()
	FX.burst(get_parent(), _violin.global_position, Color(1.0, 0.65, 0.8), 70, 7.0, 0.3)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_violin, "scale", Vector3.ONE * 0.01, 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_property(_halo, "scale", Vector3.ONE * 3.0, 0.8)
	tw.tween_property(_halo, "transparency", 1.0, 0.8)
	tw.tween_property(_light, "light_energy", 0.0, 1.5)
	tw.tween_property(_beam, "transparency", 1.0, 1.5)
	_motes.emitting = false
	_play_phrase()
	GameState.collect_violin()
	GameState.set_instrument("violin")
	taken.emit()


## A rising B minor phrase on the violin, as it comes to your hands.
func _play_phrase() -> void:
	var notes := [6, 1, 7, 6]
	for k in notes.size():
		var sp: Array = Audio.violin_stream(notes[k])
		if sp[0] == null:
			Audio.play("harp_get", 2.0, 0.84)
			return
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		p.stream = sp[0]
		p.pitch_scale = float(sp[1]) * (2.0 if k == 3 else 1.0)
		p.volume_db = -60.0
		add_child(p)
		get_tree().create_timer(0.45 * k).timeout.connect(func() -> void:
			p.volume_db = -3.0
			p.play()
			var tw := p.create_tween()
			tw.tween_interval(0.55 if k < 3 else 1.4)
			tw.tween_property(p, "volume_db", -60.0, 0.4 if k < 3 else 1.2)
			tw.tween_callback(p.queue_free)
		)
