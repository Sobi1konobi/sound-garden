extends AnimatableBody3D
## A hidden stepping stone of the Whispering Fen. It lies under the black
## water, a faint rune glimmering on its face, until the fen wisp lights
## the way: then it rises to the surface, glowing, for a while, flickers
## and slips back under. Once you've walked a lit path all the way to the
## next station, the stones behind you stay up for good.
## A "sink" stone is a false light: it rises like the others, but crumbles
## and sinks the moment you put your weight on it.

const ML := preload("res://scripts/world/mesh_lib.gd")
const FX := preload("res://scripts/gameplay/fx.gd")
const CK := preload("res://scripts/gameplay/creature_kit.gd")

var kind := "true"        # "true" | "sink"
var radius := 0.85
var top_y := 0.38
var tint := Color(0.6, 0.85, 1.0)

var _lit := 0.0           # seconds left lit
var _up := 0.0            # 0 under .. 1 surfaced
var _permanent := false
var _stood := 0.0
var _sinking := false
var _t := 0.0
var _rest := Vector3.ZERO
var _player: Node3D
var _rune_mat: StandardMaterial3D
var _cs: CollisionShape3D
var _light: OmniLight3D
var _vis: Node3D


func _ready() -> void:
	add_to_group("puzzle_ground")
	add_to_group("fen_stone")
	collision_layer = 1
	collision_mask = 0
	_player = get_tree().get_first_node_in_group("player") as Node3D
	_vis = Node3D.new()
	add_child(_vis)
	var h := 2.6
	var rock := ML.mesh_instance(ML.trunk(h, radius * 1.05, radius * 0.95, Vector2.ZERO, int(position.x * 13.0 + position.z * 7.0) & 1023, 10, 5), ML.rock_mat(0.85, Color(0.36, 0.38, 0.36)))
	rock.position.y = -h
	_vis.add_child(rock)
	var cap := ML.mesh_instance(ML.cylinder(radius * 0.92, radius, 0.16, 14), ML.std(Color(0.28, 0.33, 0.24), 0.95))
	cap.position.y = -0.07
	_vis.add_child(cap)
	# a rune carved into the face, glowing when the stone is lit
	_rune_mat = ML.emissive(tint, 0.4, true)
	var rune := ML.mesh_instance(ML.torus(radius * 0.42, radius * 0.52), _rune_mat, false)
	rune.position.y = 0.02
	rune.scale.y = 0.2
	_vis.add_child(rune)
	for k in 3:
		var bar := ML.mesh_instance(ML.box(Vector3(radius * 0.85, 0.02, 0.06)), _rune_mat, false)
		bar.position.y = 0.025
		bar.rotation.y = float(k) / 3.0 * PI
		_vis.add_child(bar)
	if kind == "sink":
		var crack := ML.mesh_instance(ML.box(Vector3(radius * 1.6, 0.03, 0.05)), ML.std(Color(0.08, 0.08, 0.07), 1.0), false)
		crack.position.y = 0.03
		crack.rotation.y = 0.7
		_vis.add_child(crack)
	_light = OmniLight3D.new()
	_light.light_color = tint
	_light.light_energy = 0.0
	_light.omni_range = 4.0
	_light.position.y = 0.6
	_vis.add_child(_light)
	_cs = CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = radius
	cyl.height = 1.2
	_cs.shape = cyl
	_cs.position.y = -0.6
	_cs.disabled = true
	add_child(_cs)
	_rest = Vector3(position.x, top_y, position.z)
	position = _rest - Vector3(0, 1.0, 0)


## Rises and glows for `time` seconds.
func light(time: float) -> void:
	if _permanent:
		return
	_lit = maxf(_lit, time)
	_sinking = false
	_stood = 0.0


func make_permanent() -> void:
	if kind == "sink":
		return
	_permanent = true
	_lit = 1.0


func is_up() -> bool:
	return _up > 0.8 and not _cs.disabled


func _physics_process(delta: float) -> void:
	if _player == null:
		_player = get_tree().get_first_node_in_group("player") as Node3D
	_t += delta
	if not _permanent and _lit > 0.0:
		_lit = maxf(_lit - delta, 0.0)
	var want := 1.0 if (_permanent or _lit > 0.0) and not _sinking else 0.0
	var was_up := _up > 0.5
	_up = move_toward(_up, want, delta * (2.5 if want > 0.5 else 1.2))
	if (_up > 0.5) != was_up:
		Audio.play_at("bubble" if want > 0.5 else "gloop", global_position, -20.0, randf_range(1.1, 1.4))
		FX.shock_ring(get_parent(), Vector3(global_position.x, 0.04, global_position.z), tint, 1.6, 0.8, Vector3.UP, 0.8)
	# false lights crumble under your weight
	if kind == "sink" and _up > 0.8 and _player_on():
		_stood += delta
		_vis.rotation.z = sin(_t * 40.0) * 0.05
		if _stood > 0.55 and not _sinking:
			_sinking = true
			Audio.play_at("gloop", global_position, -2.0, 0.7)
			FX.burst(get_parent(), global_position, Color(0.4, 0.42, 0.36), 16, 2.0, 0.15)
	else:
		_vis.rotation.z = 0.0
	# flicker in the last two seconds, so you know it's going
	var glow := _up
	if not _permanent and _lit > 0.0 and _lit < 2.0:
		glow *= 0.5 + 0.5 * signf(sin(_t * 22.0))
	_rune_mat.emission_energy_multiplier = 0.35 + glow * (2.2 if not _permanent else 1.2)
	_light.light_energy = glow * (1.4 if not _permanent else 0.6)
	_light.visible = _light.light_energy > 0.02
	var bob := sin(_t * 1.4 + _rest.x) * 0.03 * _up
	global_position = _rest + Vector3(0, -1.0 + _up + bob, 0)
	_cs.disabled = _up < 0.6


func _player_on() -> bool:
	if _player == null or not bool(_player.call("is_on_floor")):
		return false
	var d := _player.global_position - global_position
	return Vector2(d.x, d.z).length() < radius + 0.3 and absf(d.y) < 0.8
