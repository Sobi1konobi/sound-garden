extends Node3D
## A dark glass lantern in the Silent Grove. Play its note and a swarm of
## fireflies wakes inside it, pushing back the grove's silence.
## With `lit_time` set, the fireflies only stay for that long (dwindling
## toward the end) before the lantern goes dark again - unless hold() is
## called, which keeps it lit for good. Its note letter can only be read
## from close by (`label_range`), so in the fog you have to go and look.

signal lit
signal dimmed

const ML := preload("res://scripts/world/mesh_lib.gd")
const FX := preload("res://scripts/gameplay/fx.gd")

var required_note := 0
var is_lit := false
var lit_time := 0.0
var label_range := 0.0

var _lit_t := 0.0
var _held := false

var _orb_mat: StandardMaterial3D
var _light: OmniLight3D
var _flies: GPUParticles3D
var _label: Label3D
var _hint_cd := 0.0
var _t := 0.0


func _ready() -> void:
	add_to_group("note_target")
	var stone := ML.rock_mat(0.6)
	var base := ML.mesh_instance(ML.cylinder(0.45, 0.65, 1.2, 10), stone)
	base.position = Vector3(0, 0.6, 0)
	add_child(base)
	var bowl := ML.mesh_instance(ML.torus(0.42, 0.6), ML.std(Color(0.3, 0.26, 0.22), 0.6, 0.4))
	bowl.position = Vector3(0, 1.25, 0)
	add_child(bowl)
	for i in 3:
		var ang := float(i) / 3.0 * TAU
		var rib := ML.mesh_instance(ML.cylinder(0.03, 0.03, 1.1, 5), ML.std(Color(0.3, 0.26, 0.22), 0.6, 0.4))
		rib.position = Vector3(cos(ang) * 0.5, 1.75, sin(ang) * 0.5)
		add_child(rib)

	_orb_mat = StandardMaterial3D.new()
	_orb_mat.albedo_color = Color(0.5, 0.6, 0.7, 0.35)
	_orb_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_orb_mat.roughness = 0.05
	_orb_mat.metallic_specular = 0.9
	_orb_mat.emission_enabled = true
	_orb_mat.emission = Color(0.3, 0.35, 0.45)
	_orb_mat.emission_energy_multiplier = 0.2
	var orb := ML.mesh_instance(ML.sphere(0.5, 20, 10), _orb_mat, false)
	orb.position = Vector3(0, 1.8, 0)
	add_child(orb)

	_light = OmniLight3D.new()
	_light.light_color = Color(0.85, 1.0, 0.55)
	_light.light_energy = 0.0
	_light.omni_range = 13.0
	_light.position = Vector3(0, 2.0, 0)
	add_child(_light)

	_flies = FX.sparkles(Color(0.85, 1.0, 0.5), 0.35, 24)
	_flies.position = Vector3(0, 1.8, 0)
	_flies.emitting = false
	add_child(_flies)

	var col: Color = GameState.NOTE_COLORS[required_note]
	_label = FX.label(GameState.NOTE_NAMES[required_note], col.lightened(0.35), 56, 0.006)
	_label.position = Vector3(0, 2.8, 0)
	if label_range > 0.0:
		_label.visibility_range_end = label_range
		_label.visibility_range_end_margin = 2.0
		_label.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	add_child(_label)

	var area := Area3D.new()
	area.collision_layer = 8
	area.collision_mask = 0
	area.monitoring = false
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = 0.8
	cs.shape = sh
	cs.position = Vector3(0, 1.8, 0)
	area.add_child(cs)
	add_child(area)

	var body := StaticBody3D.new()
	var bcs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.6
	cyl.height = 2.3
	bcs.shape = cyl
	bcs.position = Vector3(0, 1.15, 0)
	body.add_child(bcs)
	add_child(body)


func _process(delta: float) -> void:
	_t += delta
	_hint_cd = maxf(_hint_cd - delta, 0.0)
	if is_lit:
		var strength := 1.0
		if lit_time > 0.0 and not _held:
			_lit_t += delta
			var left := lit_time - _lit_t
			if left <= 5.0:
				# the swarm is drifting away: the light gutters and fades
				strength = clampf(left / 5.0, 0.0, 1.0)
				strength *= 0.7 + 0.3 * sin(_t * (9.0 + (1.0 - strength) * 20.0))
				_flies.amount_ratio = clampf(left / 5.0, 0.15, 1.0)
			if left <= 0.0:
				_go_dark()
				return
		_light.light_energy = lerpf(_light.light_energy, (2.6 + sin(_t * 5.0) * 0.4) * strength, delta * 6.0)


func get_target_point() -> Vector3:
	return global_position + Vector3(0, 1.8, 0)


func on_note_hit(n: int, _pos: Vector3) -> void:
	if is_lit:
		return
	if n != required_note:
		Audio.play_at("echo_fail", global_position, -6.0, 1.2)
		if _hint_cd <= 0.0:
			_hint_cd = 3.0
			GameState.show_message("The lantern stays dark. It waits for the note %s." % GameState.NOTE_NAMES[required_note], 2.5)
		return
	is_lit = true
	_lit_t = 0.0
	remove_from_group("note_target")
	_label.visible = false
	_flies.amount_ratio = 1.0
	_flies.emitting = true
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_orb_mat, "emission", Color(0.8, 1.0, 0.5), 1.0)
	tw.tween_property(_orb_mat, "emission_energy_multiplier", 3.5, 1.0)
	Audio.play_at("lantern", global_position, 2.0)
	FX.burst(get_parent(), global_position + Vector3(0, 1.8, 0), Color(0.85, 1.0, 0.5), 30, 4.0)
	lit.emit()


## Keeps the lantern lit for good.
func hold() -> void:
	_held = true
	_flies.amount_ratio = 1.0


func time_left() -> float:
	if not is_lit:
		return 0.0
	if _held or lit_time <= 0.0:
		return INF
	return lit_time - _lit_t


func _go_dark() -> void:
	is_lit = false
	add_to_group("note_target")
	_label.visible = true
	_flies.emitting = false
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_orb_mat, "emission", Color(0.3, 0.35, 0.45), 1.0)
	tw.tween_property(_orb_mat, "emission_energy_multiplier", 0.2, 1.0)
	tw.tween_property(_light, "light_energy", 0.0, 0.8)
	Audio.play_at("puff", global_position, -8.0, 0.7)
	dimmed.emit()
