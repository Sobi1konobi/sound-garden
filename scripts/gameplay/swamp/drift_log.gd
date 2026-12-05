extends AnimatableBody3D
## A rotten log drifting down the Blackwater current through the Drift.
## Left alone it turns lazily in the water: stand on it for more than a
## second or so and it rolls, tipping you into the deep pool. Rest the
## violin's beam on it for a breath and time stills around it: it stops dead
## in the current, rock-steady, for several seconds, then drifts (and rolls)
## again. Its top is flat and broad underfoot. Logs sink under at the end of
## their lane and bob up again at its start, and a log never drifts into the
## one ahead of it: it waits in the current behind a stilled one.

const ML := preload("res://scripts/world/mesh_lib.gd")
const FX := preload("res://scripts/gameplay/fx.gd")
const CK := preload("res://scripts/gameplay/creature_kit.gd")
const FL := preload("res://scripts/world/flora.gd")

const STILL_NEED := 0.35      # seconds of beam to still it
const STILL_TIME := 7.5
const ROLL_GRACE := 1.6       # seconds you can stand on a drifting log
const GAP := 1.5              # open water kept between logs in a lane

## the lane: x, the z it starts and ends at, and how fast it drifts
var lane_x := 0.0
var z_from := 0.0
var z_to := 50.0
var speed := 2.2
var offset := 0.0             # metres along the lane at the start
var length := 4.6
var radius := 0.55
var water_y := 0.0

var _s := 0.0                 # distance along the lane
var _still := 0.0
var _beam := 0.0
var _stood := 0.0
var _roll := 0.0              # roll animation (0..1, tipping)
var _rolling := false
var _roll_t := 0.0
var _player: Node3D
var _vis: Node3D
var _log: Node3D
var _glow: MeshInstance3D
var _glow_mat: StandardMaterial3D
var _sparks: GPUParticles3D
var _cs: CollisionShape3D
var _ripple_t := 0.0
var _sink := 0.0
var _t := 0.0
var permanent := false


func _ready() -> void:
	add_to_group("puzzle_ground")
	add_to_group("violin_target")
	add_to_group("drift_log")
	sync_to_physics = true
	collision_layer = 1
	collision_mask = 0
	_player = get_tree().get_first_node_in_group("player") as Node3D
	_vis = Node3D.new()
	add_child(_vis)
	_log = Node3D.new()
	_vis.add_child(_log)
	var bark := FL.bark_material("snag", 3.0, {"moss": 0.55, "sway": 0.0})
	var body := ML.mesh_instance(ML.trunk(length, radius, radius * 0.9, Vector2(0.05, 0.0), int(offset * 13.0) % 997 + 5, 12, 6), bark)
	body.rotation.x = PI * 0.5
	body.position = Vector3(0, 0, -length * 0.5)
	_log.add_child(body)
	# broken-off branch stubs, a frill of fungus and moss on top
	var stubs := FL.Buf.new()
	for k in 3:
		var z := randf_range(-length * 0.35, length * 0.35)
		var a := randf_range(-1.2, 1.2)
		var base := Vector3(sin(a) * radius * 0.8, cos(a) * radius * 0.8, z)
		var pts := CK.curve(base, Vector3(sin(a), cos(a) * 0.6 + 0.4, randf_range(-0.4, 0.4)).normalized(), randf_range(0.4, 0.9), Vector3(0, 0.1, 0), 4)
		CK.tube_into(stubs, pts, CK.taper(pts.size(), 0.12, 0.03), 6)
	_log.add_child(ML.mesh_instance(stubs.to_mesh(), bark))
	var fungus := ML.std(Color(0.78, 0.62, 0.38), 0.8)
	for k in 4:
		var z2 := randf_range(-length * 0.4, length * 0.4)
		var f := ML.mesh_instance(CK.ellipsoid(0.22, 0.05, 0.16, 6, 10), fungus)
		f.position = Vector3(radius * 0.95 * (1 if k % 2 == 0 else -1), 0.05, z2)
		_log.add_child(f)
	var moss := ML.mesh_instance(CK.ellipsoid(radius * 0.7, 0.08, length * 0.38, 6, 12), CK.mat("velvet", Color(0.26, 0.36, 0.13)))
	moss.position = Vector3(0, radius * 0.92, 0.2)
	_log.add_child(moss)
	# the stilled shimmer: a rose-gold ring of time around it
	_glow_mat = ML.emissive(Color(1.0, 0.62, 0.78), 2.5, true)
	_glow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_glow_mat.albedo_color.a = 0.0
	_glow = ML.mesh_instance(CK.ellipsoid(radius * 1.6, radius * 1.6, length * 0.62, 8, 16), _glow_mat, false)
	_glow.visible = false
	_vis.add_child(_glow)
	_sparks = FX.sparkles(Color(1.0, 0.7, 0.85), length * 0.4, 18)
	_sparks.emitting = false
	_vis.add_child(_sparks)
	# a flat, broad top to stand on (wider than the log itself)
	_cs = CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(radius * 2.0 + 0.6, radius * 2.0, length + 0.3)
	_cs.shape = box
	add_child(_cs)
	_s = offset
	_place(0.0)


func get_target_point() -> Vector3:
	return global_position + Vector3(0, radius * 0.6, 0)


func is_still() -> bool:
	return _still > 0.0 or permanent


func on_violin(_n: int, delta: float, _pos: Vector3) -> void:
	if permanent or _sink > 0.3:
		return
	_beam += delta
	if _beam >= STILL_NEED and _still < STILL_TIME - 0.3:
		if _still <= 0.0:
			Audio.play_at("freeze", global_position, -2.0, 1.1)
			FX.sparkle_burst(get_parent(), global_position + Vector3(0, 0.6, 0), Color(1.0, 0.7, 0.85), 18, 2.0, 0.15)
		_still = STILL_TIME
		_rolling = false
		_roll_t = 0.0


func on_violin_end() -> void:
	_beam = 0.0


## The Drift has been stilled for good (E is found).
func make_permanent() -> void:
	permanent = true
	_still = 0.0
	_rolling = false


func _lane_len() -> float:
	return absf(z_to - z_from)


func _place(delta: float) -> void:
	var L := _lane_len()
	var dirz := signf(z_to - z_from)
	var z := z_from + dirz * fposmod(_s, L)
	# sinks under over the last 3 m of the lane, bobs up over the first 3 m
	var along := fposmod(_s, L)
	_sink = maxf(smoothstep(L - 3.0, L, along), smoothstep(3.0, 0.0, along))
	var bob := sin(_t * 1.3 + offset) * 0.03
	var y := water_y + radius * 0.25 + bob - _sink * 1.6
	var yaw := 0.0 if dirz > 0.0 else PI
	var wobble := sin(_t * 0.7 + offset * 0.3) * 0.04
	var target := Transform3D(Basis(Vector3.UP, yaw + wobble), Vector3(lane_x + sin(_t * 0.4 + offset) * 0.08, y, z))
	if delta <= 0.0:
		global_transform = target
	else:
		global_transform = target
	_cs.disabled = _sink > 0.55 or (_rolling and _roll > 0.35)


func _physics_process(delta: float) -> void:
	if _player == null:
		_player = get_tree().get_first_node_in_group("player") as Node3D
	_t += delta
	var stilled := is_still()
	if _still > 0.0:
		_still = maxf(_still - delta, 0.0)
	if not stilled and not _blocked():
		_s += speed * delta
	# standing on a drifting log: it starts to turn, then rolls you off
	var on := _player_on()
	if on and not stilled:
		_stood += delta
		if _stood > ROLL_GRACE and not _rolling:
			_rolling = true
			_roll_t = 0.0
			Audio.play_at("gloop", global_position, -2.0, 0.9)
			if not GameState.get_meta("hint_drift_roll", false):
				GameState.set_meta("hint_drift_roll", true)
				GameState.show_message("The log rolls under you! Still it with the violin's beam before you land on it.", 4.0)
	else:
		_stood = maxf(_stood - delta * 2.0, 0.0)
	if _rolling:
		_roll_t += delta
		_roll = clampf(_roll_t / 0.5, 0.0, 1.0)
		if _roll_t > 1.6:
			_rolling = false
			_roll = 0.0
	else:
		_roll = move_toward(_roll, 0.0, delta * 2.0)
	_log.rotation.z = _roll * PI * 1.1 + (0.0 if stilled else sin(_t * 0.9 + offset) * 0.04)
	_place(delta)
	# the stilled look
	var still_k := 1.0 if permanent else clampf(_still / 1.2, 0.0, 1.0)
	if _still > 0.0 and _still < 1.2:
		still_k *= 0.5 + 0.5 * sin(_t * 18.0)
	_glow.visible = still_k > 0.01 and not permanent
	_glow_mat.albedo_color.a = 0.14 * still_k
	_glow.rotation.z += delta * 0.6
	_sparks.emitting = stilled and not permanent and _sink < 0.3
	# ripples and the odd bubble in its wake
	_ripple_t -= delta
	if _ripple_t <= 0.0 and _sink < 0.4:
		_ripple_t = randf_range(0.6, 1.2) if not stilled else 2.5
		FX.shock_ring(get_parent(), Vector3(global_position.x, water_y + 0.03, global_position.z), Color(0.7, 0.8, 0.7), 1.4, 0.9, Vector3.UP, 0.3)


## Whether the log ahead in the same lane is too close to drift on.
func _blocked() -> bool:
	var L := _lane_len()
	var here := fposmod(_s, L)
	for o in get_tree().get_nodes_in_group("drift_log"):
		if o == self or absf(float(o.get("lane_x")) - lane_x) > 0.1:
			continue
		var ahead := fposmod(float(o.get("_s")), L) - here
		if ahead > 0.0 and ahead < (length + float(o.get("length"))) * 0.5 + GAP:
			return true
	return false


func _player_on() -> bool:
	if _player == null or _cs.disabled:
		return false
	if not bool(_player.call("is_on_floor")):
		return false
	var local := global_transform.affine_inverse() * _player.global_position
	return absf(local.z) < length * 0.5 + 0.3 and absf(local.x) < radius + 0.5 and local.y > 0.0 and local.y < radius + 1.4
