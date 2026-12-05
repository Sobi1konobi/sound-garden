extends Node3D
## A lobbed glob that flies in an arc to where it was aimed and bursts:
## a toad's toxic spit, a mudling's clod or one of the Mirelord's mud
## balls. A shadow on the ground shows where it will land. It hurts the
## traveler if it hits them in the air or lands close by, and can leave a
## hazard puddle behind.

const ML := preload("res://scripts/world/mesh_lib.gd")
const FX := preload("res://scripts/gameplay/fx.gd")
const CK := preload("res://scripts/gameplay/creature_kit.gd")
const Pool := preload("res://scripts/gameplay/swamp/hazard_pool.gd")
const EFX := preload("res://scripts/gameplay/enemy_fx.gd")

var kind := "mud"            # "mud" | "toxic"
var size := 0.45
var splash := 1.6            # radius that hurts on landing
var leaves := ""             # hazard kind left behind ("" = none)
var pool_radius := 1.6
var pool_life := 4.0
var start := Vector3.ZERO
var target := Vector3.ZERO
var flight := 1.1
var arc := 5.0

var _t := 0.0
var _body: MeshInstance3D
var _shadow: MeshInstance3D
var _shadow_mat: StandardMaterial3D
var _player: Node3D
var _done := false
var _trail_t := 0.0


func _ready() -> void:
	_player = get_tree().get_first_node_in_group("player") as Node3D
	var col := Color(0.24, 0.17, 0.1) if kind == "mud" else Color(0.5, 0.72, 0.12)
	var m := CK.mat("cap", col)
	m.roughness = 0.25
	if kind == "toxic":
		m.emission = Color(0.45, 0.8, 0.1)
		m.emission_energy_multiplier = 1.2
	_body = ML.mesh_instance(ML.lumpy_blob(size, randi() % 999, 0.35, 8, 12, 1.0), m, true)
	add_child(_body)
	_shadow_mat = StandardMaterial3D.new()
	_shadow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_shadow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_shadow_mat.albedo_texture = FX.soft_dot()
	_shadow_mat.albedo_color = Color(0.05, 0.03, 0.02, 0.0) if kind == "mud" else Color(0.2, 0.35, 0.05, 0.0)
	_shadow = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2.ONE * splash * 2.0
	q.orientation = PlaneMesh.FACE_Y
	_shadow.mesh = q
	_shadow.material_override = _shadow_mat
	_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	get_parent().add_child.call_deferred(_shadow)
	global_position = start
	# a warning ring the size of the splash fills in until it lands
	var warn := Color(1.0, 0.42, 0.2) if kind == "mud" else Color(0.75, 1.0, 0.25)
	EFX.warn_ring(get_parent(), target, splash, flight, warn)


func _process(delta: float) -> void:
	if _player == null:
		_player = get_tree().get_first_node_in_group("player") as Node3D
	if _done:
		return
	_t += delta
	var k := clampf(_t / flight, 0.0, 1.0)
	var p := start.lerp(target, k) + Vector3(0, sin(k * PI) * arc, 0)
	global_position = p
	_body.rotation += Vector3(delta * 5.0, delta * 3.0, 0)
	if _shadow.is_inside_tree():
		_shadow.global_position = target + Vector3(0, 0.05, 0)
		_shadow_mat.albedo_color.a = 0.25 + 0.5 * k
		_shadow.scale = Vector3.ONE * (0.4 + 0.6 * k)
	_trail_t -= delta
	if _trail_t <= 0.0:
		_trail_t = 0.06
		FX.burst(get_parent(), p, Color(0.3, 0.22, 0.12) if kind == "mud" else Color(0.55, 0.85, 0.2), 2, 0.6, size * 0.6)
	# striking the traveler in flight
	if _player != null and is_instance_valid(_player) and k > 0.2:
		if (_player.global_position + Vector3(0, 0.9, 0)).distance_to(p) < size + 0.55:
			_player.call("take_hit", p)
			_burst(p)
			return
	if k >= 1.0:
		_burst(target)


func _burst(at: Vector3) -> void:
	_done = true
	Audio.play_at("splat", at, -2.0, randf_range(0.85, 1.1) * (1.0 if kind == "mud" else 1.3))
	var col := Color(0.3, 0.22, 0.12) if kind == "mud" else Color(0.55, 0.85, 0.2)
	FX.burst(get_parent(), at + Vector3(0, 0.2, 0), col, 26, 5.0, size * 0.8)
	FX.smoke_puff(get_parent(), at, splash * 0.7, col.lightened(0.3), 8)
	if _player != null and is_instance_valid(_player):
		var d := _player.global_position - at
		if Vector2(d.x, d.z).length() < splash and absf(d.y) < 1.4:
			_player.call("take_hit", at)
	if leaves != "":
		var pool := Pool.new()
		pool.kind = leaves
		pool.radius = pool_radius
		pool.life = pool_life
		get_parent().add_child(pool)
		pool.global_position = at
	if is_instance_valid(_shadow):
		_shadow.queue_free()
	queue_free()


func _exit_tree() -> void:
	if is_instance_valid(_shadow) and not _done:
		_shadow.queue_free()
