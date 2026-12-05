extends Node3D
## An anchor stone at the edge of an island. Its partner waits on another
## island. Pluck the notes carved on the stone, in order, near it with the
## harp, and a bridge of light is strung across to the partner.

signal bridged

const ML := preload("res://scripts/world/mesh_lib.gd")
const FX := preload("res://scripts/gameplay/fx.gd")
const SP := preload("res://scripts/gameplay/highlands/sky_props.gd")
const StringBridge := preload("res://scripts/gameplay/highlands/string_bridge.gd")

## Notes to pluck, in order. Empty on the far (partner) stone.
var sequence: Array[int] = []
var partner: Node3D = null
## Where the bridge starts and ends (global positions at deck height).
var deck_from := Vector3.ZERO
var deck_to := Vector3.ZERO

var done := false
var _progress := 0
var _glyphs: Array[Label3D] = []
var _gem_mat: StandardMaterial3D
var _light: OmniLight3D
var _rune_mat: ShaderMaterial
var _hint_cd := 0.0
var _t := 0.0


func _ready() -> void:
	if sequence.size() > 0:
		add_to_group("harp_target")
		add_to_group("interactable")
		set_meta("harp_range", 12.0)
	_rune_mat = SP.marble_carved(Color(1.0, 0.85, 0.5), 0.25)
	var stone := ML.mesh_instance(ML.box(Vector3(1.3, 2.6, 0.9)), _rune_mat)
	stone.position = Vector3(0, 1.3, 0)
	add_child(stone)
	var plinth := ML.mesh_instance(ML.box(Vector3(1.9, 0.4, 1.5)), SP.marble())
	plinth.position = Vector3(0, 0.2, 0)
	add_child(plinth)
	var cap := ML.mesh_instance(ML.box(Vector3(1.6, 0.25, 1.2)), SP.marble())
	cap.position = Vector3(0, 2.72, 0)
	add_child(cap)
	var ring := ML.mesh_instance(ML.torus(0.32, 0.42), SP.gold())
	ring.position = Vector3(0, 3.2, 0)
	ring.rotation.x = PI * 0.5
	add_child(ring)
	_gem_mat = StandardMaterial3D.new()
	_gem_mat.albedo_color = Color(0.85, 0.9, 1.0)
	_gem_mat.roughness = 0.1
	_gem_mat.emission_enabled = true
	_gem_mat.emission = Color(1.0, 0.85, 0.5)
	_gem_mat.emission_energy_multiplier = 0.4
	var gem := ML.mesh_instance(ML.sphere(0.22, 14, 8), _gem_mat, false)
	gem.scale = Vector3(1, 1.4, 1)
	gem.position = Vector3(0, 3.2, 0)
	add_child(gem)
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.85, 0.55)
	_light.light_energy = 0.5
	_light.omni_range = 6.0
	_light.position = Vector3(0, 3.2, 0)
	add_child(_light)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(1.4, 3.0, 1.0)
	cs.shape = bs
	cs.position = Vector3(0, 1.5, 0)
	body.add_child(cs)
	add_child(body)

	# the notes to play, floating above the stone
	var n := sequence.size()
	for k in n:
		var note := sequence[k]
		var l := FX.label(GameState.NOTE_NAMES[note], GameState.NOTE_COLORS[note].lightened(0.3), 96, 0.006)
		l.position = Vector3((k - (n - 1) * 0.5) * 0.75, 4.1, 0)
		l.modulate.a = 0.45
		add_child(l)
		_glyphs.append(l)


func _process(delta: float) -> void:
	_t += delta
	_hint_cd = maxf(_hint_cd - delta, 0.0)
	for k in _glyphs.size():
		_glyphs[k].position.y = 4.1 + sin(_t * 2.0 + k * 0.8) * 0.08


func get_harp_point() -> Vector3:
	return global_position + Vector3(0, 1.5, 0)


func get_prompt() -> String:
	return "" if done else "Read the anchor stone"


func get_interact_point() -> Vector3:
	return global_position + Vector3(0, 1.0, 0)


func interact() -> void:
	var names: Array[String] = []
	for nt in sequence:
		names.append(GameState.NOTE_NAMES[nt])
	if not GameState.has_harp:
		GameState.show_message("A string-anchor. Faint grooves run toward the far island, as if something was once strung there.\nOnly strings can wake it.", 5.0)
	else:
		GameState.show_message("\"Pluck %s, and the sky will hold you.\"\nStand near the stone and play the notes in order on the harp." % " then ".join(names), 5.0)


func on_harp(note: int, _origin: Vector3, sweep: bool) -> void:
	if done:
		return
	if sweep:
		FX.burst(get_parent(), global_position + Vector3(0, 3.2, 0), Color(1.0, 0.9, 0.6), 10, 2.0)
		return
	if note == sequence[_progress]:
		_light_glyph(_progress)
		_progress += 1
		if _progress >= sequence.size():
			_complete()
	else:
		if _progress > 0:
			Audio.play_at("echo_fail", global_position, -6.0, 1.2)
		_reset()
		if note == sequence[0]:
			_light_glyph(0)
			_progress = 1
		elif _hint_cd <= 0.0:
			_hint_cd = 5.0
			var names: Array[String] = []
			for nt in sequence:
				names.append(GameState.NOTE_NAMES[nt])
			GameState.show_message("The anchor stone waits for %s." % " then ".join(names), 2.5)


func on_note_hit(_note: int, _pos: Vector3) -> void:
	if done or _hint_cd > 0.0:
		return
	_hint_cd = 4.0
	GameState.show_message("The note glances off the stone. Anchor stones only answer to strings: the harp.", 3.0)


func _light_glyph(k: int) -> void:
	var g := _glyphs[k]
	g.modulate.a = 1.0
	var tw := g.create_tween()
	tw.tween_property(g, "scale", Vector3.ONE * 1.4, 0.12)
	tw.tween_property(g, "scale", Vector3.ONE, 0.25)
	_gem_mat.emission_energy_multiplier = 0.8 + 1.6 * float(k + 1) / sequence.size()
	FX.burst(get_parent(), g.global_position, GameState.NOTE_COLORS[sequence[k]], 12, 2.5)


func _reset() -> void:
	_progress = 0
	for g in _glyphs:
		g.modulate.a = 0.45
	_gem_mat.emission_energy_multiplier = 0.4


func _complete() -> void:
	done = true
	remove_from_group("harp_target")
	_gem_mat.emission_energy_multiplier = 4.0
	_light.light_energy = 2.5
	_rune_mat.set_shader_parameter("rune_glow", 1.2)
	if partner != null and partner.has_method("resonate"):
		partner.call("resonate")
	# a thread of light leaps to the partner, then the planks follow
	var bolt := StandardMaterial3D.new()
	bolt.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bolt.albedo_color = Color(2.5, 2.2, 1.5)
	var thread := ML.segment(Vector3.ZERO, Vector3(0, 0, -1), 0.06, bolt)
	get_parent().add_child(thread)
	var from := global_position + Vector3(0, 3.2, 0)
	var to := partner.global_position + Vector3(0, 3.2, 0) if partner != null else deck_to
	var tw := create_tween()
	tw.tween_method(func(k: float) -> void:
		var end := from.lerp(to, k)
		thread.global_position = (from + end) * 0.5
		thread.basis = ML.up_to(end - from)
		thread.scale = Vector3(1, maxf(from.distance_to(end), 0.01), 1)
	, 0.0, 1.0, 0.7)
	tw.tween_interval(0.6)
	tw.tween_callback(thread.queue_free)
	var bridge := StringBridge.new()
	get_parent().add_child(bridge)
	bridge.global_position = Vector3.ZERO
	get_tree().create_timer(0.5).timeout.connect(func() -> void: bridge.call("build", deck_from, deck_to))
	bridged.emit()


## Called on the far stone when its partner is played.
func resonate() -> void:
	done = true
	_gem_mat.emission_energy_multiplier = 4.0
	_light.light_energy = 2.5
	_rune_mat.set_shader_parameter("rune_glow", 1.2)
	FX.burst(get_parent(), global_position + Vector3(0, 3.2, 0), Color(1.0, 0.9, 0.6), 30, 4.0)
