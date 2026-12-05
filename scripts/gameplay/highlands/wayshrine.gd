extends Area3D
## A wayshrine: a floating crystal on a marble plinth. Touching it restores
## your Harmony, and if it fades you will wake here.

const ML := preload("res://scripts/world/mesh_lib.gd")
const FX := preload("res://scripts/gameplay/fx.gd")
const SP := preload("res://scripts/gameplay/highlands/sky_props.gd")
const SW := preload("res://scripts/world/swamp_props.gd")

var shrine_name := "Wayshrine"
## "marble" (the Highlands) or "swamp" (a mossy stone lantern shrine)
var style := "marble"
var _crystal: MeshInstance3D
var _mat: StandardMaterial3D
var _light: OmniLight3D
var _active := false
var _t := 0.0

static var _first_shown := false


func _ready() -> void:
	add_to_group("wayshrine")
	collision_layer = 16
	collision_mask = 2
	monitorable = false
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = 2.4
	sh.height = 3.0
	cs.shape = sh
	cs.position = Vector3(0, 1.5, 0)
	add_child(cs)
	var swamp := style == "swamp"
	var marble: Material = SW.stone(0.8, 0.0, Color(0.4, 0.4, 0.35)) if swamp else SP.marble()
	var plinth := ML.mesh_instance(ML.cylinder(0.75, 0.95, 0.9, 8), marble)
	plinth.position = Vector3(0, 0.45, 0)
	add_child(plinth)
	var bowl := ML.mesh_instance(ML.cylinder(0.85, 0.55, 0.3, 16), ML.std(Color(0.3, 0.42, 0.34), 0.45, 0.7) if swamp else SP.gold())
	bowl.position = Vector3(0, 1.05, 0)
	add_child(bowl)
	if swamp:
		# four mossy posts and a little reed roof over the crystal
		for k in 4:
			var a := float(k) / 4.0 * TAU + PI * 0.25
			var post := ML.mesh_instance(ML.cylinder(0.08, 0.1, 2.6, 6), SW.wood(Vector3.UP, Vector3.RIGHT, 0.0, 1))
			post.position = Vector3(cos(a) * 1.0, 1.3, sin(a) * 1.0)
			add_child(post)
		var roof := ML.mesh_instance(ML.cylinder(0.0, 1.5, 0.9, 4), _roof_mat())
		roof.position = Vector3(0, 3.0, 0)
		roof.rotation.y = PI * 0.25
		add_child(roof)
	var sb := StaticBody3D.new()
	var scs := CollisionShape3D.new()
	var scyl := CylinderShape3D.new()
	scyl.radius = 0.9
	scyl.height = 1.2
	scs.shape = scyl
	scs.position = Vector3(0, 0.6, 0)
	sb.add_child(scs)
	add_child(sb)
	_mat = StandardMaterial3D.new()
	_mat.albedo_color = Color(0.7, 1.0, 0.95) if not swamp else Color(0.85, 1.0, 0.6)
	_mat.roughness = 0.05
	_mat.metallic = 0.2
	_mat.emission_enabled = true
	_mat.emission = Color(0.45, 1.0, 0.85) if not swamp else Color(0.7, 1.0, 0.45)
	_mat.emission_energy_multiplier = 0.6
	_crystal = ML.mesh_instance(_crystal_mesh(), _mat, false)
	_crystal.position = Vector3(0, 1.9, 0)
	add_child(_crystal)
	_light = OmniLight3D.new()
	_light.light_color = Color(0.5, 1.0, 0.88)
	_light.light_energy = 0.6
	_light.omni_range = 6.0
	_light.position = Vector3(0, 1.9, 0)
	add_child(_light)
	body_entered.connect(_on_body)


func _crystal_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top := Vector3(0, 0.55, 0)
	var bot := Vector3(0, -0.55, 0)
	var ring: Array[Vector3] = []
	for i in 6:
		var a := float(i) / 6.0 * TAU
		ring.append(Vector3(cos(a) * 0.3, 0.05, sin(a) * 0.3))
	for i in 6:
		var a := ring[i]
		var b := ring[(i + 1) % 6]
		st.add_vertex(top); st.add_vertex(b); st.add_vertex(a)
		st.add_vertex(bot); st.add_vertex(a); st.add_vertex(b)
	st.generate_normals()
	return st.commit()


func _process(delta: float) -> void:
	_t += delta
	_crystal.rotation.y += delta * (1.6 if _active else 0.6)
	_crystal.position.y = 1.9 + sin(_t * 2.0) * 0.12


func _on_body(body: Node3D) -> void:
	if not body.is_in_group("player"):
		return
	body.set("checkpoint", global_position + Vector3(0, 0.2, 2.6).rotated(Vector3.UP, rotation.y))
	if GameState.harmony < GameState.max_harmony():
		GameState.heal_full()
		Audio.play_at("lantern", global_position, 0.0)
	if _active:
		return
	for w in get_tree().get_nodes_in_group("wayshrine"):
		if w != self:
			w.call("dim")
	_active = true
	_mat.emission_energy_multiplier = 3.5
	_light.light_energy = 2.2
	Audio.play_at("bloom", global_position, 0.0)
	FX.burst(get_parent(), global_position + Vector3(0, 1.9, 0), Color(0.5, 1.0, 0.88), 30, 4.0)
	if not _first_shown:
		_first_shown = true
		GameState.show_message("Wayshrine attuned: your Harmony is restored,\nand if it fades you'll wake here.", 4.0)
	else:
		GameState.show_message("Wayshrine attuned: %s" % shrine_name, 2.5)


func dim() -> void:
	_active = false
	_mat.emission_energy_multiplier = 0.6
	_light.light_energy = 0.6


func _roof_mat() -> Material:
	var m := ML.std(Color(0.42, 0.36, 0.22), 1.0)
	return m
