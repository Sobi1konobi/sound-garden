extends Node3D
## A singing frog on a lily pad. Every so often it puffs its throat and
## croaks out a little tune in B minor - but while C# is lost, a sour C
## creeps in where C# belongs, and the sour note drifts off across the
## swamp as a rose-coloured light, toward where the missing note waits.
## Once C# is found, the frogs sing it true.

const ML := preload("res://scripts/world/mesh_lib.gd")
const FX := preload("res://scripts/gameplay/fx.gd")
const CK := preload("res://scripts/gameplay/creature_kit.gd")

const PHRASES := [
	[6, 1, 8, 6], [1, 2, 8], [6, 8, 1, 2, 1], [7, 2, 8, 6], [5, 7, 1, 8, 6], [6, 1, 7, 8],
]

var clue_target := Vector3.ZERO
var seed_value := 0
var pad_r := 0.9

var _t := 0.0
var _sing_t := 0.0
var _rig: Node3D
var _sac: MeshInstance3D
var _sac_mat: StandardMaterial3D
var _player: Node3D
var _water_y := 0.0
var _hop := 0.0


func _ready() -> void:
	add_to_group("sour_frog")
	_player = get_tree().get_first_node_in_group("player") as Node3D
	_sing_t = 4.0 + float(seed_value % 7) * 1.3
	var pad_mat := CK.mat("velvet", Color(0.26, 0.44, 0.18))
	var pad := ML.mesh_instance(ML.cylinder(pad_r, pad_r, 0.04, 18), pad_mat)
	pad.position.y = 0.02
	add_child(pad)
	var notch := ML.mesh_instance(ML.box(Vector3(0.05, 0.05, pad_r)), ML.std(Color(0.1, 0.14, 0.08)), false)
	notch.position = Vector3(0, 0.03, pad_r * 0.5)
	add_child(notch)
	_rig = Node3D.new()
	_rig.position.y = 0.04
	_rig.rotation.y = float(seed_value) * 1.7
	add_child(_rig)
	var skin := CK.mat("chitin", Color(0.34, 0.5, 0.2).lerp(Color(0.5, 0.48, 0.18), float(seed_value % 3) / 3.0))
	var belly := CK.mat("velvet", Color(0.8, 0.78, 0.55))
	_rig.add_child(_mi(CK.ellipsoid(0.26, 0.2, 0.32, 10, 14), skin, Vector3(0, 0.2, 0)))
	_rig.add_child(_mi(CK.ellipsoid(0.22, 0.12, 0.26, 8, 12), belly, Vector3(0, 0.12, -0.03)))
	_rig.add_child(_mi(CK.ellipsoid(0.22, 0.14, 0.2, 10, 14), skin, Vector3(0, 0.32, -0.2)))
	var eye := CK.mat("glass", Color(0.9, 0.7, 0.2))
	var pupil := ML.std(Color(0.02, 0.02, 0.02), 0.2)
	for side: float in [-1.0, 1.0]:
		_rig.add_child(_mi(CK.ellipsoid(0.08, 0.08, 0.08, 8, 10), eye, Vector3(side * 0.13, 0.44, -0.24)))
		_rig.add_child(_mi(CK.ellipsoid(0.05, 0.025, 0.02, 6, 8), pupil, Vector3(side * 0.15, 0.45, -0.31)))
		_rig.add_child(_mi(CK.ellipsoid(0.08, 0.06, 0.2, 6, 10), skin, Vector3(side * 0.22, 0.1, 0.12)))
		_rig.add_child(_mi(CK.ellipsoid(0.05, 0.03, 0.08, 6, 8), skin, Vector3(side * 0.24, 0.03, -0.2)))
	_sac_mat = CK.mat("cap", Color(0.95, 0.85, 0.55))
	_sac_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_sac_mat.albedo_color.a = 0.85
	_sac = _mi(CK.ellipsoid(0.13, 0.11, 0.11, 8, 12), _sac_mat, Vector3(0, 0.22, -0.32))
	_rig.add_child(_sac)


func _mi(mesh: Mesh, mat: Material, pos: Vector3) -> MeshInstance3D:
	var m := ML.mesh_instance(mesh, mat, false)
	m.position = pos
	return m


func _process(delta: float) -> void:
	if _player == null:
		_player = get_tree().get_first_node_in_group("player") as Node3D
	_t += delta
	_sing_t -= delta
	_hop = maxf(_hop - delta * 3.0, 0.0)
	_rig.position.y = 0.04 + sin(_hop * PI) * 0.25
	position.y = _water_y + sin(_t * 1.1 + seed_value) * 0.02
	if _sing_t <= 0.0:
		_sing_t = randf_range(9.0, 15.0)
		if _player != null and _player.global_position.distance_to(global_position) < 45.0:
			_sing()


func _sing() -> void:
	var ph: Array = PHRASES[(seed_value + int(_t)) % PHRASES.size()]
	for k in ph.size():
		var n: int = ph[k]
		var sour: bool = n == 8 and not GameState.has_note(8)
		var played := 0 if sour else n
		get_tree().create_timer(0.32 * k).timeout.connect(func() -> void:
			if not is_inside_tree():
				return
			Audio.play_at("frog_%d" % played, global_position + Vector3(0, 0.4, 0), -10.0)
			_croak_pulse(sour)
			if sour:
				_send_clue()
		)


func _croak_pulse(sour: bool) -> void:
	var col := Color(1.0, 0.42, 0.72) if sour else Color(0.95, 0.85, 0.55)
	_sac_mat.albedo_color = Color(col.r, col.g, col.b, 0.85)
	var tw := create_tween()
	tw.tween_property(_sac, "scale", Vector3.ONE * 2.2, 0.08)
	tw.tween_property(_sac, "scale", Vector3.ONE, 0.2)
	FX.shock_ring(get_parent(), global_position + Vector3(0, 0.03, 0), Color(0.8, 0.85, 0.75), 1.2, 0.5, Vector3.UP, 0.3)


## The sour C drifts away as a rose light, toward the missing C#.
func _send_clue() -> void:
	if clue_target == Vector3.ZERO:
		return
	var from := global_position + Vector3(0, 0.6, 0)
	var orb := Node3D.new()
	get_parent().add_child(orb)
	orb.global_position = from
	var col := Color(1.0, 0.42, 0.72)
	orb.add_child(ML.mesh_instance(ML.sphere(0.14, 10, 8), ML.emissive(col, 5.0, true), false))
	var trail := FX.sparkles(col, 0.25, 16)
	trail.local_coords = false
	orb.add_child(trail)
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = 1.2
	l.omni_range = 4.0
	orb.add_child(l)
	var dist := from.distance_to(clue_target)
	var travel := minf(dist, 60.0)
	var end := from + (clue_target - from).normalized() * travel
	var dur := travel / 8.0
	var tw := orb.create_tween()
	tw.tween_method(func(k: float) -> void:
		orb.global_position = from.lerp(end, k) + Vector3(0, sin(k * PI) * travel * 0.12, 0)
	, 0.0, 1.0, dur).set_trans(Tween.TRANS_SINE)
	tw.tween_property(orb, "scale", Vector3.ONE * 0.01, 1.0)
	tw.tween_callback(orb.queue_free)
	if not GameState.get_meta("hint_sour_frog", false) and _player != null and _player.global_position.distance_to(global_position) < 25.0:
		GameState.set_meta("hint_sour_frog", true)
		GameState.show_message("The frog's song went sour - a flat C where the tune wanted C♯.\nThe sour note drifts away as a rose light... toward the missing note?", 7.0)
