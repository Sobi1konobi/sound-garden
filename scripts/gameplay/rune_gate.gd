extends Node3D
## The sealed rune gate in the ruins: the way to the Floating Highlands.
## It opens when the Verdant Forest is restored.

const ML := preload("res://scripts/world/mesh_lib.gd")
const FL := preload("res://scripts/world/flora.gd")
const FX := preload("res://scripts/gameplay/fx.gd")

var is_open := false
var _rune_mat: ShaderMaterial
var _light: OmniLight3D
var _barrier: StaticBody3D


func _ready() -> void:
	add_to_group("interactable")
	var carved := ML.shader_mat("res://shaders/rock.gdshader", {"moss_amount": 0.5, "rune_glow": 0.35, "stone_color": Color(0.56, 0.56, 0.53)})
	var stone := ML.rock_mat(0.5, Color(0.56, 0.56, 0.53))
	# steps
	_static_box(Vector3(7.5, 0.4, 3.0), Vector3(0, 0.2, 0.8), stone)
	_static_box(Vector3(6.5, 0.4, 2.2), Vector3(0, 0.6, 0.4), stone)
	# pillars and lintel
	for x in [-2.9, 2.9]:
		_static_box(Vector3(1.4, 7.2, 1.4), Vector3(x, 4.2, 0), carved)
		_box(Vector3(1.8, 0.5, 1.8), Vector3(x, 0.95, 0), stone)
		_box(Vector3(1.8, 0.5, 1.8), Vector3(x, 7.9, 0), stone)
	_static_box(Vector3(8.0, 1.2, 1.7), Vector3(0, 8.6, 0), carved)
	var cap := PrismMesh.new()
	cap.size = Vector3(4.0, 1.4, 1.3)
	var cap_mi := ML.mesh_instance(cap, stone)
	cap_mi.position = Vector3(0, 9.9, 0)
	add_child(cap_mi)
	# vines
	var leaf := FL.leaf_material("shrub", 1.0, {"sway": 0.0, "leaf_color": Color(0.3, 0.5, 0.22)})
	for i in 6:
		var v := ML.mesh_instance(FL.cluster(1400 + i, 18, FL.CELL_BROAD, 0.7, 0.7), leaf)
		v.scale = Vector3.ONE * 0.75
		v.position = Vector3(randf_range(-3.6, 3.6), randf_range(6.5, 9.3), 0.8)
		add_child(v)

	# the rune disc filling the archway
	_rune_mat = ML.shader_mat("res://shaders/rune.gdshader", {"color": Color(0.35, 0.85, 1.0), "energy": 0.45, "open_amount": 0.0})
	var disc := ML.mesh_instance(ML.disc(2.6, 48), _rune_mat, false)
	disc.rotation.x = PI * 0.5
	disc.position = Vector3(0, 4.3, 0)
	add_child(disc)
	_light = OmniLight3D.new()
	_light.light_color = Color(0.4, 0.8, 1.0)
	_light.light_energy = 0.8
	_light.omni_range = 9.0
	_light.position = Vector3(0, 4.3, 1.2)
	add_child(_light)

	# an invisible barrier until the gate opens
	_barrier = StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(4.6, 7.0, 0.6)
	cs.shape = bs
	cs.position = Vector3(0, 4.3, 0)
	_barrier.add_child(cs)
	add_child(_barrier)


func _box(size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := ML.mesh_instance(ML.box(size), mat)
	mi.position = pos
	add_child(mi)
	return mi


func _static_box(size: Vector3, pos: Vector3, mat: Material) -> void:
	var mi := _box(size, pos, mat)
	var b := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	b.add_child(cs)
	mi.add_child(b)


func get_prompt() -> String:
	return "Step through to the Floating Highlands" if is_open else "Examine the sealed gate"


func get_interact_point() -> Vector3:
	return to_global(Vector3(0, 1.0, 1.5))


func interact() -> void:
	if not is_open:
		GameState.show_message("Ancient runes seal the gate. Beyond it, faintly, the wind sings in a key you don't know.\nRestore the Verdant Forest's melody to open it.", 5.0)
		return
	get_tree().call_group("main", "travel_to_highlands")


func open() -> void:
	if is_open:
		return
	is_open = true
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_rune_mat, "shader_parameter/open_amount", 1.0, 4.0)
	tw.tween_property(_rune_mat, "shader_parameter/energy", 1.4, 4.0)
	tw.tween_property(_light, "light_energy", 3.0, 4.0)
	FX.burst(self, global_position + Vector3(0, 4.3, 0), Color(0.4, 0.85, 1.0), 60, 6.0, 0.3)
