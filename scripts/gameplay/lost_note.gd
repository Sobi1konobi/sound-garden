extends Area3D
## A lost note of the C major scale, floating where it was hidden.
## Walk into it to recover it. Hidden notes appear when a puzzle is solved.

signal collected

const ML := preload("res://scripts/world/mesh_lib.gd")
const FX := preload("res://scripts/gameplay/fx.gd")

var note := 0
var start_hidden := false

var _visual: Node3D
var _beam: MeshInstance3D
var _light: OmniLight3D
var _t := 0.0
var _taken := false
var _chk := 0.0


func _ready() -> void:
	add_to_group("lost_note")
	if GameState.has_note(note):
		queue_free()
		return
	collision_layer = 16
	collision_mask = 2
	monitorable = false
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = 1.4
	cs.shape = sh
	add_child(cs)

	var col: Color = GameState.NOTE_COLORS[note]
	_visual = Node3D.new()
	add_child(_visual)
	var glyph := ML.mesh_instance(ML.note_glyph(1.5), ML.emissive(col, 4.0), false)
	glyph.position = Vector3(-0.2, -0.55, 0)
	_visual.add_child(glyph)
	var halo := ML.mesh_instance(ML.torus(1.0, 1.08), ML.emissive(col.lightened(0.3), 3.0, true), false)
	halo.rotation.x = PI * 0.5
	_visual.add_child(halo)
	var letter := FX.label(GameState.NOTE_NAMES[note], col.lightened(0.45), 110, 0.006)
	letter.position = Vector3(0, -1.5, 0)
	add_child(letter)
	_visual.add_child(FX.sparkles(col, 1.0, 20))

	_light = OmniLight3D.new()
	_light.light_color = col
	_light.light_energy = 2.2
	_light.omni_range = 8.0
	add_child(_light)

	# A tall soft beam so the note can be spotted from a distance.
	var beam_mat := StandardMaterial3D.new()
	beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	beam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	beam_mat.albedo_color = Color(col.r, col.g, col.b, 0.13)
	_beam = ML.mesh_instance(ML.cylinder(0.25, 0.4, 70.0, 12), beam_mat, false)
	_beam.position = Vector3(0, 35.0, 0)
	add_child(_beam)

	body_entered.connect(_on_body)
	if start_hidden:
		visible = false
		set_deferred("monitoring", false)


func reveal() -> void:
	if _taken or not is_inside_tree():
		return
	visible = true
	set_deferred("monitoring", true)
	scale = Vector3.ONE * 0.01
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector3.ONE, 0.9).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	Audio.play_at("bloom", global_position, 2.0)
	FX.burst(get_parent(), global_position, GameState.NOTE_COLORS[note], 40, 6.0, 0.3)
	GameState.show_message("A lost note has appeared: %s" % GameState.NOTE_NAMES[note], 3.5)


func _process(delta: float) -> void:
	_t += delta
	if _visual != null:
		_visual.rotation.y += delta * 1.4
		_visual.position.y = sin(_t * 2.0) * 0.18
	if _light != null:
		_light.light_energy = 2.0 + sin(_t * 3.0) * 0.5
	# a distance check as well as the trigger, so a note revealed right on top
	# of the player (or reached by swimming up into it) is always picked up
	_chk -= delta
	if _chk <= 0.0 and not _taken and visible:
		_chk = 0.2
		var pl := get_tree().get_first_node_in_group("player") as Node3D
		if pl != null and (pl.global_position + Vector3(0, 0.9, 0)).distance_to(global_position) < 2.0:
			_on_body(pl)


func _on_body(body: Node3D) -> void:
	if _taken or not body.is_in_group("player") or not visible:
		return
	_taken = true
	GameState.collect_note(note)
	Audio.play("pickup", 1.0)
	Audio.play_note(note)
	FX.burst(get_parent(), global_position, GameState.NOTE_COLORS[note], 50, 7.0, 0.3)
	collected.emit()
	queue_free()
