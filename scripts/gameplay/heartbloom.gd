extends Node3D
## A Heartbloom: a great closed flower that opens (bloom()) to show a
## glowing heart in its petals; walking into the heart takes it.
## Not placed anywhere yet: it is kept for the swamps, where extra Harmony
## will be earned. Whoever places it decides the reward via `claimed`.

signal claimed(key: String)

const ML := preload("res://scripts/world/mesh_lib.gd")
const FL := preload("res://scripts/world/flora.gd")
const FX := preload("res://scripts/gameplay/fx.gd")
const CK := preload("res://scripts/gameplay/creature_kit.gd")

enum S { DORMANT, OPEN, CLAIMED }

## An id for whoever listens to `claimed`.
var key := "heart_hollow"
var petal_color := Color(1.0, 0.55, 0.7)
var place_name := "the Hollow"

var _s := S.DORMANT
var _t := 0.0
var _petals: Array[Node3D] = []
var _heart: Node3D
var _heart_mat: StandardMaterial3D
var _petal_mat: StandardMaterial3D
var _light: OmniLight3D
var _motes: GPUParticles3D
var _open := 0.0
var _player: Node3D


func _ready() -> void:
	add_to_group("heartbloom")
	_build()
	if GameState.progress.get(key, false) == true:
		_s = S.CLAIMED
		_open = 1.0
		_heart.visible = false
		_light.light_energy = 0.6
	_pose()


func _build() -> void:
	var stem_mat := CK.mat("flesh", Color(0.3, 0.5, 0.22))
	var stem := FL.Buf.new()
	var sp := CK.curve(Vector3(0, -0.2, 0), Vector3(0.05, 1, 0), 1.3, Vector3(0.12, 0, 0.05), 8)
	CK.tube_into(stem, sp, CK.taper(sp.size(), 0.12, 0.08), 12)
	# broad leaves at the base
	var leaves := FL.Buf.new()
	for k in 6:
		var a := float(k) / 6.0 * TAU
		var d := Vector3(cos(a), 0.25, sin(a)).normalized()
		CK.blade_into(leaves, Vector3(0, 0.05, 0), d, Vector3.UP, 1.3, 0.55, Color(0.25, 0.45, 0.2), Color(0.45, 0.7, 0.3), 0.25, 0.35, 0.6)
	add_child(ML.mesh_instance(stem.to_mesh(), stem_mat))
	add_child(ML.mesh_instance(leaves.to_mesh(), ML.vertex_color_mat(0.7, true)))
	# the flower head: two rings of big petals that fold open
	_petal_mat = CK.mat("cap", petal_color)
	_petal_mat.vertex_color_use_as_albedo = true
	_petal_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var head := sp[sp.size() - 1]
	for ring in 2:
		var n := 6 if ring == 0 else 5
		for k in n:
			var pivot := Node3D.new()
			pivot.position = head
			pivot.rotation.y = float(k) / n * TAU + ring * 0.5
			var pb := FL.Buf.new()
			var length := 0.95 if ring == 0 else 0.75
			CK.blade_into(pb, Vector3.ZERO, Vector3(0, 1, 0.08), Vector3(0, 0, 1), length, 0.62, Color(1, 1, 1).lerp(petal_color, 0.3), Color(1, 1, 1), 0.35, 0.0, 0.9)
			pivot.add_child(ML.mesh_instance(pb.to_mesh(), _petal_mat))
			pivot.set_meta("ring", ring)
			add_child(pivot)
			_petals.append(pivot)
	# the heart: a glowing crystal heart in the middle of the open flower
	_heart = Node3D.new()
	_heart.position = head + Vector3(0, 0.75, 0)
	add_child(_heart)
	_heart_mat = CK.glow(Color(1.0, 0.45, 0.55), 3.0)
	for side: float in [-1.0, 1.0]:
		var lobe := ML.mesh_instance(CK.ellipsoid(0.16, 0.16, 0.12, 12, 20), _heart_mat, false)
		lobe.position = Vector3(side * 0.12, 0.08, 0)
		_heart.add_child(lobe)
	var tip := FL.Buf.new()
	CK.thorn_into(tip, Vector3(0, 0.05, 0), Vector3(0, -1, 0), 0.32, 0.2, Vector3.ZERO, 6)
	var tip_mi := ML.mesh_instance(tip.to_mesh(), _heart_mat, false)
	tip_mi.scale = Vector3(1.0, 1.0, 0.6)
	_heart.add_child(tip_mi)
	_heart.visible = false
	_light = OmniLight3D.new()
	_light.light_color = petal_color.lerp(Color(1, 0.9, 0.8), 0.5)
	_light.light_energy = 0.3
	_light.omni_range = 7.0
	_light.position = head + Vector3(0, 0.6, 0)
	add_child(_light)
	_motes = FX.sparkles(petal_color.lightened(0.3), 1.2, 24)
	_motes.position = head + Vector3(0, 0.6, 0)
	_motes.emitting = false
	add_child(_motes)


## Every creature here is calmed or defeated: the flower opens.
func bloom() -> void:
	if _s != S.DORMANT:
		return
	_s = S.OPEN
	_heart.visible = true
	_motes.emitting = true
	Audio.play_at("bloom", global_position, 2.0, 0.8)
	FX.burst(get_parent(), global_position + Vector3(0, 2.0, 0), petal_color, 40, 4.0, 0.25)
	GameState.show_message("Something blooms at the heart of %s..." % place_name, 4.0)


func _pose() -> void:
	for p in _petals:
		var ring: int = p.get_meta("ring")
		var closed := 0.12 if ring == 0 else 0.05
		var opened := 1.25 if ring == 0 else 0.85
		p.rotation.x = lerpf(closed, opened, _open)


func _process(delta: float) -> void:
	_t += delta
	var target := 0.0 if _s == S.DORMANT else 1.0
	if absf(_open - target) > 0.001:
		_open = move_toward(_open, target, delta * 0.8)
		_pose()
	if _s == S.DORMANT:
		# a faint pulse inside the closed bud
		_light.light_energy = 0.25 + sin(_t * 1.5) * 0.1
		return
	if _s == S.OPEN:
		_heart.rotation.y += delta * 1.2
		_heart.position.y += sin(_t * 2.0) * 0.002
		_light.light_energy = 1.4 + sin(_t * 3.0) * 0.3
		if _player == null:
			_player = get_tree().get_first_node_in_group("player") as Node3D
		if _player != null and _player.global_position.distance_to(_heart.global_position) < 2.2:
			_claim()


func _claim() -> void:
	_s = S.CLAIMED
	_motes.emitting = false
	_light.light_energy = 0.6
	FX.sparkle_burst(get_parent(), _heart.global_position, Color(1.0, 0.6, 0.7), 40, 3.5, 0.25)
	FX.flash(get_parent(), _heart.global_position, Color(1.0, 0.7, 0.75), 3.0, 0.4, 3.0)
	Audio.play("pickup", 0.0)
	_heart.visible = false
	claimed.emit(key)
