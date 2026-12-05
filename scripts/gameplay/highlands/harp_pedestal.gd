extends Node3D
## The Harp of the Highlands, resting on its pedestal in the Sanctum.
## Taking it adds the harp to the traveler's instruments.

signal taken

const ML := preload("res://scripts/world/mesh_lib.gd")
const FX := preload("res://scripts/gameplay/fx.gd")
const SP := preload("res://scripts/gameplay/highlands/sky_props.gd")

var _harp: Node3D
var _halo: MeshInstance3D
var _beam: MeshInstance3D
var _light: OmniLight3D
var _t := 0.0
var _taken := false


func _ready() -> void:
	add_to_group("interactable")
	var marble := SP.marble()
	var carved := SP.marble_carved(Color(0.45, 1.0, 0.85), 0.45)
	# a stepped round plinth with a carved column
	var step1 := ML.mesh_instance(ML.cylinder(1.6, 1.8, 0.35, 28), marble)
	step1.position = Vector3(0, 0.17, 0)
	add_child(step1)
	var step2 := ML.mesh_instance(ML.cylinder(1.15, 1.3, 0.3, 28), marble)
	step2.position = Vector3(0, 0.5, 0)
	add_child(step2)
	var col := ML.mesh_instance(ML.cylinder(0.42, 0.5, 1.0, 16), carved)
	col.position = Vector3(0, 1.15, 0)
	add_child(col)
	var top := ML.mesh_instance(ML.cylinder(0.65, 0.5, 0.18, 20), marble)
	top.position = Vector3(0, 1.72, 0)
	add_child(top)
	var ring := ML.mesh_instance(ML.torus(0.6, 0.68), SP.gold())
	ring.position = Vector3(0, 1.8, 0)
	add_child(ring)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.8
	cyl.height = 1.8
	cs.shape = cyl
	cs.position = Vector3(0, 0.9, 0)
	body.add_child(cs)
	add_child(body)

	# the harp itself, floating above the pedestal
	var cols: Array = []
	for n in GameState.REGION_SCALES[1]:
		cols.append(GameState.NOTE_COLORS[n])
	var strings: Array = []
	_harp = SP.harp(2.2, 7, cols, strings)
	_harp.position = Vector3(0, 2.3, 0)
	add_child(_harp)
	_halo = ML.mesh_instance(ML.torus(0.95, 1.02), ML.emissive(Color(0.55, 1.0, 0.88), 2.5, true), false)
	_halo.position = Vector3(0, 2.9, 0)
	_halo.rotation.x = PI * 0.5
	add_child(_halo)
	var sparkle := FX.sparkles(Color(0.6, 1.0, 0.9), 1.2, 24)
	sparkle.position = Vector3(0, 2.9, 0)
	add_child(sparkle)
	_light = OmniLight3D.new()
	_light.light_color = Color(0.55, 1.0, 0.88)
	_light.light_energy = 2.4
	_light.omni_range = 9.0
	_light.position = Vector3(0, 3.0, 0)
	add_child(_light)
	_beam = ML.mesh_instance(ML.cylinder(0.3, 0.5, 80.0, 12), SP.glow_mat(Color(0.55, 1.0, 0.88), 0.12), false)
	_beam.position = Vector3(0, 42.0, 0)
	add_child(_beam)


func _process(delta: float) -> void:
	_t += delta
	if _taken:
		return
	_harp.rotation.y += delta * 0.8
	_harp.position.y = 2.3 + sin(_t * 1.6) * 0.12
	_halo.rotation.z += delta * 0.5
	_light.light_energy = 2.2 + sin(_t * 2.6) * 0.5


func get_prompt() -> String:
	return "" if _taken else "Take the Harp"


func get_interact_point() -> Vector3:
	return global_position + Vector3(0, 1.0, 0)


func interact() -> void:
	if _taken:
		return
	_taken = true
	FX.burst(get_parent(), global_position + Vector3(0, 2.8, 0), Color(0.6, 1.0, 0.9), 70, 7.0, 0.3)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_harp, "scale", Vector3.ONE * 0.01, 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_property(_halo, "scale", Vector3.ONE * 3.0, 0.8)
	tw.tween_property(_halo, "transparency", 1.0, 0.8)
	tw.tween_property(_light, "light_energy", 0.0, 1.5)
	tw.tween_property(_beam, "transparency", 1.0, 1.5)
	Audio.play("harp_get", 2.0)
	GameState.collect_harp()
	GameState.set_instrument("harp")
	taken.emit()
