extends Node3D
## The Tide Trumpet, the Ocean of Echoes' instrument. It rests in a great
## pearl conch on a coral pedestal at the edge of the South Plaza. The conch
## is shut; play the Ocean's first note (A) twice beside it and it opens,
## and the trumpet can be taken.
##
## The trumpet plays notes like the flute, but each one low, middle or high
## (the mouse wheel moves the pitch); some locks, flowers, clams and
## creatures in the sea need a note at a set pitch. Its R power is the
## Fanfare: a blast that throws creatures back.
##
## build() makes the instrument itself (used by the Traveler's model too):
## a brass trumpet along -Z with the mouthpiece at the origin.

signal taken

const ML := preload("res://scripts/world/mesh_lib.gd")
const FX := preload("res://scripts/gameplay/fx.gd")
const SongLock := preload("res://scripts/gameplay/ocean/song_lock.gd")

var _open := false
var _taken := false
var _lid: Node3D
var _horn: Node3D
var _light: OmniLight3D
var _beam: MeshInstance3D
var _lock: Node3D
var _t := 0.0


## A brass trumpet, mouthpiece at the origin, bell toward -Z.
static func build(brass: Material = null) -> Node3D:
	var root := Node3D.new()
	if brass == null:
		var b := StandardMaterial3D.new()
		b.albedo_color = Color(0.95, 0.72, 0.3)
		b.metallic = 0.9
		b.roughness = 0.22
		b.emission_enabled = true
		b.emission = Color(0.4, 0.25, 0.05)
		b.emission_energy_multiplier = 0.25
		brass = b
	var bell_mat := (brass as StandardMaterial3D).duplicate() as StandardMaterial3D
	bell_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var to_z := Basis(Vector3.RIGHT, -PI * 0.5)       # a mesh's +Y now points along -Z
	var add := func(mesh: Mesh, mat: Material, pos: Vector3, b: Basis) -> MeshInstance3D:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = mat
		mi.transform = Transform3D(b, pos)
		root.add_child(mi)
		return mi
	# mouthpiece and lead pipe
	add.call(ML.lathe([Vector2(0.0, 0.0), Vector2(0.016, 0.0), Vector2(0.012, 0.012), Vector2(0.006, 0.03), Vector2(0.0, 0.03)], 12), brass, Vector3.ZERO, to_z)
	add.call(ML.cylinder(0.0065, 0.0065, 0.24, 10), brass, Vector3(0, 0, -0.15), to_z)
	# the lower loop, and the bends joining it
	add.call(ML.cylinder(0.0075, 0.0075, 0.21, 10), brass, Vector3(0, -0.065, -0.135), to_z)
	add.call(ML.cylinder(0.008, 0.008, 0.066, 10), brass, Vector3(0, -0.0325, -0.03), Basis())
	add.call(ML.cylinder(0.008, 0.008, 0.066, 10), brass, Vector3(0, -0.0325, -0.24), Basis())
	for z in [-0.03, -0.24]:
		add.call(ML.sphere(0.009, 8, 6), brass, Vector3(0, 0, z), Basis())
		add.call(ML.sphere(0.009, 8, 6), brass, Vector3(0, -0.065, z), Basis())
	# three valves, with pearl buttons on top
	var pearl := StandardMaterial3D.new()
	pearl.albedo_color = Color(0.96, 0.94, 0.9)
	pearl.roughness = 0.2
	for k in 3:
		var z := -0.1 - k * 0.034
		add.call(ML.cylinder(0.012, 0.012, 0.1, 12), brass, Vector3(0, -0.03, z), Basis())
		add.call(ML.cylinder(0.004, 0.004, 0.03, 8), brass, Vector3(0, 0.03, z), Basis())
		add.call(ML.cylinder(0.009, 0.009, 0.006, 12), pearl, Vector3(0, 0.047, z), Basis())
	# the bell
	add.call(ML.lathe([Vector2(0.0075, 0.0), Vector2(0.011, 0.06), Vector2(0.018, 0.12), Vector2(0.032, 0.16), Vector2(0.055, 0.185), Vector2(0.078, 0.198)], 20), bell_mat, Vector3(0, 0, -0.25), to_z)
	var rim := MeshInstance3D.new()
	rim.mesh = ML.torus(0.074, 0.082)
	rim.material_override = brass
	rim.transform = Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 0, -0.448))
	root.add_child(rim)
	# a red banner with a gold sun hangs from the pipe
	var cloth := StandardMaterial3D.new()
	cloth.albedo_color = Color(0.75, 0.1, 0.08)
	cloth.cull_mode = BaseMaterial3D.CULL_DISABLED
	cloth.roughness = 0.7
	var q := QuadMesh.new()
	q.size = Vector2(0.1, 0.13)
	add.call(q, cloth, Vector3(0.0, -0.14, -0.15), Basis(Vector3.UP, PI * 0.5))
	var sun := StandardMaterial3D.new()
	sun.albedo_color = Color(1.0, 0.78, 0.3)
	sun.emission_enabled = true
	sun.emission = Color(1.0, 0.7, 0.2)
	sun.emission_energy_multiplier = 0.8
	sun.cull_mode = BaseMaterial3D.CULL_DISABLED
	add.call(ML.disc(0.025, 12), sun, Vector3(0.002, -0.13, -0.15), Basis(Vector3.FORWARD, PI * 0.5))
	return root


func _ready() -> void:
	add_to_group("interactable")
	var coral := StandardMaterial3D.new()
	coral.albedo_color = Color(0.95, 0.55, 0.5)
	coral.roughness = 0.6
	coral.emission_enabled = true
	coral.emission = Color(0.6, 0.2, 0.25)
	coral.emission_energy_multiplier = 0.25
	var pearl := StandardMaterial3D.new()
	pearl.albedo_color = Color(0.95, 0.92, 0.98)
	pearl.metallic = 0.3
	pearl.roughness = 0.15
	pearl.rim_enabled = true
	pearl.rim = 0.6
	pearl.cull_mode = BaseMaterial3D.CULL_DISABLED
	# the coral pedestal
	var ped := ML.mesh_instance(ML.lathe([Vector2(0.0, 0.0), Vector2(1.4, 0.0), Vector2(1.1, 0.4), Vector2(0.7, 0.6), Vector2(0.6, 1.6), Vector2(1.0, 1.9), Vector2(1.1, 2.1), Vector2(0.0, 2.1)], 18), coral)
	add_child(ped)
	ML.make_solid_convex(ped)
	# the conch: a pearl bowl with a lid that lifts away
	var bowl := ML.mesh_instance(ML.lathe([Vector2(0.0, 0.0), Vector2(0.9, 0.05), Vector2(1.2, 0.35), Vector2(1.25, 0.55), Vector2(1.1, 0.5), Vector2(0.0, 0.2)], 22), pearl)
	bowl.position = Vector3(0, 2.1, 0)
	add_child(bowl)
	_lid = Node3D.new()
	_lid.position = Vector3(0, 2.62, -1.15)
	add_child(_lid)
	var lid := ML.mesh_instance(ML.lathe([Vector2(0.0, 0.7), Vector2(0.55, 0.62), Vector2(1.0, 0.38), Vector2(1.25, 0.05), Vector2(1.2, 0.0), Vector2(0.0, 0.0)], 22), pearl)
	lid.position = Vector3(0, 0, 1.15)
	_lid.add_child(lid)
	# the trumpet inside, lying across the bowl, gleaming
	_horn = build()
	_horn.scale = Vector3.ONE * 3.2
	_horn.position = Vector3(0.0, 2.55, 0.7)
	add_child(_horn)
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.75, 0.4)
	_light.light_energy = 0.6
	_light.omni_range = 8.0
	_light.position = Vector3(0, 3.2, 0)
	add_child(_light)
	var bm := StandardMaterial3D.new()
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	bm.cull_mode = BaseMaterial3D.CULL_DISABLED
	bm.albedo_color = Color(1.0, 0.75, 0.35, 0.12)
	_beam = ML.mesh_instance(ML.cylinder(0.6, 1.3, 14.0, 20), bm, false)
	_beam.position = Vector3(0, 9.5, 0)
	_beam.visible = false
	add_child(_beam)
	_lock = SongLock.new()
	_lock.set("phrase", [int(GameState.scale()[0]), int(GameState.scale()[0])])
	_lock.set("show_height", 4.6)
	_lock.set("radius", 10.0)
	add_child(_lock)
	_lock.connect("solved", _open_conch)


func _open_conch() -> void:
	if _open:
		return
	_open = true
	Audio.play_at("bubbles", global_position + Vector3(0, 2.5, 0), 0.0, 0.7)
	Audio.play_at("shimmer", global_position + Vector3(0, 2.5, 0), -2.0, 1.1)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_lid, "rotation:x", -1.5, 1.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_light, "light_energy", 2.6, 1.2)
	tw.tween_property(_horn, "position:y", 3.4, 1.6).set_trans(Tween.TRANS_SINE)
	_beam.visible = true
	FX.sparkle_burst(get_parent(), global_position + Vector3(0, 3.0, 0), Color(1.0, 0.8, 0.4), 40, 3.5, 0.18)
	GameState.show_message("The great conch opens. Something golden gleams inside...", 3.5)


func _process(delta: float) -> void:
	_t += delta
	if _open and not _taken:
		_horn.rotation.y += delta * 0.7
		_horn.position.y = 3.4 + sin(_t * 1.6) * 0.12


func get_prompt() -> String:
	if _taken:
		return ""
	return "Take the Tide Trumpet" if _open else ""


func get_interact_point() -> Vector3:
	return global_position + Vector3(0, 1.4, 0)


func interact() -> void:
	if _taken:
		return
	if not _open:
		GameState.show_message("A great pearl conch, sealed tight. The letters over it show the notes that open it.", 3.0)
		return
	_taken = true
	FX.burst(get_parent(), _horn.global_position, Color(1.0, 0.8, 0.4), 70, 7.0, 0.3)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_horn, "scale", Vector3.ONE * 0.01, 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_property(_light, "light_energy", 0.0, 1.5)
	tw.tween_property(_beam, "transparency", 1.0, 1.5)
	Audio.play("fanfare", 0.0)
	GameState.collect_trumpet()
	GameState.set_instrument("trumpet")
	GameState.set_trumpet_pitch(0)
	var hud := get_tree().get_first_node_in_group("hud")
	if hud != null:
		hud.call("show_title", "The Tide Trumpet", "INSTRUMENT FOUND", 4.0)
	get_tree().create_timer(4.5).timeout.connect(func() -> void:
		GameState.show_message("The Tide Trumpet plays every note LOW, MIDDLE or HIGH.\nScroll the mouse wheel to change its pitch.  R: Fanfare, a blast that throws creatures back.\nLook for the brass chevrons: some clams, flowers, chimes and creatures need a note at the right pitch.", 9.0))
	taken.emit()
