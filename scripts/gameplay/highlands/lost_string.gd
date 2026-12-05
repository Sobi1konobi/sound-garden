extends Area3D
## A Lost String of the Sky Lyre: a coil of golden light. Three are scattered
## across the Highlands. Walk into one to take it.

signal collected

const ML := preload("res://scripts/world/mesh_lib.gd")
const FX := preload("res://scripts/gameplay/fx.gd")
const SP := preload("res://scripts/gameplay/highlands/sky_props.gd")

var start_hidden := false
var _visual: Node3D
var _light: OmniLight3D
var _t := 0.0
var _taken := false


func _ready() -> void:
	add_to_group("lost_string")
	collision_layer = 16
	collision_mask = 2
	monitorable = false
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = 1.5
	cs.shape = sh
	add_child(cs)
	var gold := Color(1.0, 0.82, 0.45)
	_visual = Node3D.new()
	add_child(_visual)
	# a coil of glowing string
	var pts: Array[Vector3] = []
	for i in 90:
		var t := float(i) / 89.0
		var ang := t * TAU * 4.0
		var r := 0.42 + 0.05 * sin(t * PI * 6.0)
		pts.append(Vector3(cos(ang) * r, (t - 0.5) * 1.1, sin(ang) * r))
	_visual.add_child(ML.mesh_instance(SP.polyline_tube(pts, 0.035), SP.string_mat(gold, 3.0), false))
	var halo := ML.mesh_instance(ML.torus(0.8, 0.86), ML.emissive(gold.lightened(0.3), 3.0, true), false)
	halo.rotation.x = PI * 0.5
	_visual.add_child(halo)
	_visual.add_child(FX.sparkles(gold, 0.9, 20))
	var lbl := FX.label("Lost String", gold.lightened(0.4), 64, 0.006)
	lbl.position = Vector3(0, -1.35, 0)
	add_child(lbl)
	_light = OmniLight3D.new()
	_light.light_color = gold
	_light.light_energy = 2.2
	_light.omni_range = 8.0
	add_child(_light)
	var beam := ML.mesh_instance(ML.cylinder(0.25, 0.4, 70.0, 12), SP.glow_mat(gold, 0.12), false)
	beam.position = Vector3(0, 35.0, 0)
	add_child(beam)
	body_entered.connect(_on_body)
	if start_hidden:
		visible = false
		set_deferred("monitoring", false)


func reveal() -> void:
	if _taken or not is_inside_tree() or visible:
		return
	visible = true
	set_deferred("monitoring", true)
	scale = Vector3.ONE * 0.01
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector3.ONE, 0.9).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	Audio.play_at("string_form", global_position, 2.0)
	FX.burst(get_parent(), global_position, Color(1.0, 0.85, 0.5), 40, 6.0, 0.3)
	GameState.show_message("A Lost String has appeared!", 3.0)


func _process(delta: float) -> void:
	_t += delta
	_visual.rotation.y += delta * 1.2
	_visual.position.y = sin(_t * 1.8) * 0.18
	_light.light_energy = 2.0 + sin(_t * 3.0) * 0.5


func _on_body(body: Node3D) -> void:
	if _taken or not body.is_in_group("player") or not visible:
		return
	_taken = true
	GameState.collect_string()
	Audio.play("pickup", 1.0)
	Audio.play("harp_get", -4.0)
	FX.burst(get_parent(), global_position, Color(1.0, 0.85, 0.5), 60, 7.0, 0.3)
	var n := GameState.strings_found
	if n >= 3:
		GameState.show_message("Lost String recovered  (3 / 3)\nAll three! Restring the great lift on the Windward Terrace.", 6.0)
	else:
		GameState.show_message("Lost String recovered  (%d / 3)" % n, 4.0)
	collected.emit()
	queue_free()
