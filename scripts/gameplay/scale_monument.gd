extends Node3D
## The Monument of the Harmonic beneath the Great Tree.
## Seven standing stones, one per note of C major. Once all seven notes are
## recovered, playing C-D-E-F-G-A-B in order here restores the forest.

signal scale_completed

const ML := preload("res://scripts/world/mesh_lib.gd")
const FX := preload("res://scripts/gameplay/fx.gd")

const RANGE := 11.0

var _gems: Array[StandardMaterial3D] = []
var _gem_lights: Array[OmniLight3D] = []
var _rune_mat: ShaderMaterial
var _progress := 0
var _done := false
var _hint_cd := 0.0


func _ready() -> void:
	add_to_group("interactable")
	var stone := ML.rock_mat(0.35, Color(0.6, 0.59, 0.55))
	var dais := ML.mesh_instance(ML.cylinder(6.5, 7.0, 0.8, 40), stone)
	dais.position = Vector3(0, 0.15, 0)
	add_child(dais)
	var inner := ML.mesh_instance(ML.cylinder(4.6, 4.6, 0.2, 40), ML.rock_mat(0.15, Color(0.66, 0.64, 0.6)))
	inner.position = Vector3(0, 0.6, 0)
	add_child(inner)
	_rune_mat = ML.shader_mat("res://shaders/rune.gdshader", {"color": Color(1.0, 0.82, 0.45), "energy": 0.3})
	var rune := ML.mesh_instance(ML.disc(4.4, 48), _rune_mat, false)
	rune.position = Vector3(0, 0.72, 0)
	add_child(rune)

	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 6.8
	cyl.height = 0.8
	cs.shape = cyl
	cs.position = Vector3(0, 0.3, 0)
	body.add_child(cs)
	add_child(body)

	# seven stones in a crescent opening toward the path (+Z)
	var carved := ML.shader_mat("res://shaders/rock.gdshader", {"moss_amount": 0.4, "rune_glow": 0.4, "rune_color": Color(1.0, 0.8, 0.45), "stone_color": Color(0.6, 0.59, 0.55)})
	for i in 7:
		var ang := lerpf(PI * 1.12, PI * 1.88, float(i) / 6.0)
		var p := Vector3(cos(ang), 0, sin(ang)) * 5.7
		var h := 2.4 + sin(float(i) / 6.0 * PI) * 0.9
		var mono := ML.mesh_instance(ML.box(Vector3(1.0, h, 0.7)), carved)
		mono.position = p + Vector3(0, 0.55 + h * 0.5, 0)
		mono.rotation.y = -ang + PI * 0.5
		add_child(mono)
		var mb := StaticBody3D.new()
		var mcs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(1.0, h, 0.7)
		mcs.shape = bs
		mb.add_child(mcs)
		mono.add_child(mb)
		var gem_mat := StandardMaterial3D.new()
		gem_mat.albedo_color = Color(0.25, 0.25, 0.28)
		gem_mat.roughness = 0.15
		gem_mat.metallic = 0.3
		gem_mat.emission_enabled = true
		gem_mat.emission = GameState.NOTE_COLORS[i]
		gem_mat.emission_energy_multiplier = 0.0
		var gem := ML.mesh_instance(ML.sphere(0.26, 14, 8), gem_mat, false)
		gem.scale = Vector3(1, 1.4, 1)
		gem.position = p + Vector3(0, 0.55 + h + 0.45, 0)
		add_child(gem)
		_gems.append(gem_mat)
		var gl := OmniLight3D.new()
		gl.light_color = GameState.NOTE_COLORS[i]
		gl.light_energy = 0.0
		gl.omni_range = 4.0
		gl.position = gem.position
		add_child(gl)
		_gem_lights.append(gl)
		var letter := FX.label(GameState.NOTE_NAMES[i], Color(0.95, 0.9, 0.78), 48, 0.006)
		letter.position = gem.position + Vector3(0, 0.6, 0)
		add_child(letter)

	GameState.note_played.connect(_on_note_played)
	GameState.notes_changed.connect(_refresh_gems)
	_refresh_gems()


func _refresh_gems() -> void:
	for i in 7:
		var found := GameState.has_note(i)
		_gems[i].albedo_color = GameState.NOTE_COLORS[i].darkened(0.3) if found else Color(0.25, 0.25, 0.28)
		_gems[i].emission_energy_multiplier = 0.8 if found else 0.0


func _process(delta: float) -> void:
	_hint_cd = maxf(_hint_cd - delta, 0.0)


# ---------------------------------------------------------------- interaction

func get_prompt() -> String:
	return "Read the monument's inscription"


func get_interact_point() -> Vector3:
	return global_position + Vector3(0, 1.0, 0)


func interact() -> void:
	if _done:
		GameState.show_message("The Harmonic flows through the forest once more.", 3.0)
		return
	var n := GameState.found_count()
	if n < 7:
		GameState.show_message("\"Seven voices make one song.\"\nThe stones wait for every note of C major. (%d / 7 found)" % n, 5.0)
	else:
		GameState.show_message("\"Seven voices make one song.\"\nStand within the stones and play C, D, E, F, G, A, B in order.", 5.0)


func _on_note_played(n: int, pos: Vector3) -> void:
	if _done or pos.distance_to(global_position) > RANGE:
		return
	if GameState.found_count() < 7:
		if _hint_cd <= 0.0:
			_hint_cd = 6.0
			GameState.show_message("The stones hum, but stay asleep. Find all seven notes first. (%d / 7)" % GameState.found_count(), 3.5)
		return
	if n == _progress:
		_light_gem(n)
		_progress += 1
		_rune_mat.set_shader_parameter("energy", 0.3 + _progress * 0.15)
		if _progress == 7:
			_complete()
	else:
		_reset_progress()
		if n == 0:
			_light_gem(0)
			_progress = 1


func _light_gem(i: int) -> void:
	_gems[i].emission_energy_multiplier = 6.0
	_gem_lights[i].light_energy = 2.5
	FX.burst(get_parent(), global_position + _gem_lights[i].position, GameState.NOTE_COLORS[i], 16, 3.0)


func _reset_progress() -> void:
	if _progress > 0:
		Audio.play_at("echo_fail", global_position, -2.0)
	_progress = 0
	_rune_mat.set_shader_parameter("energy", 0.3)
	for i in 7:
		_gem_lights[i].light_energy = 0.0
	_refresh_gems()


func _complete() -> void:
	_done = true
	_rune_mat.set_shader_parameter("energy", 1.6)
	GameState.show_message("The scale rings out through the roots of the Great Tree...", 5.0)
	await get_tree().create_timer(1.2).timeout
	for i in 7:
		_gems[i].emission_energy_multiplier = 8.0
		_gem_lights[i].light_energy = 3.0
	# a pillar of light rises from the monument
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(1.0, 0.85, 0.5, 0.5)
	var pillar := ML.mesh_instance(ML.cylinder(3.0, 4.2, 80.0, 24), mat, false)
	pillar.position = Vector3(0, 40, 0)
	pillar.scale = Vector3(0.01, 1, 0.01)
	add_child(pillar)
	var tw := create_tween()
	tw.tween_property(pillar, "scale", Vector3(1, 1, 1), 0.8).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.tween_interval(2.0)
	tw.tween_property(mat, "albedo_color:a", 0.0, 3.0)
	tw.tween_callback(pillar.queue_free)
	scale_completed.emit()
