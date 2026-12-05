extends Area3D
## A note fired from the flute. Anything with an `on_note_hit(note, pos)`
## method (on the node it hits or one of its parents) reacts to it.

const ML := preload("res://scripts/world/mesh_lib.gd")
const FX := preload("res://scripts/gameplay/fx.gd")

var note := 0
## The trumpet's pitch this note was played at (-1 low, 0 middle, 1 high), and
## whether it came from the trumpet at all.
var pitch := 0
var trumpet := false
var direction := Vector3.FORWARD
var speed := 30.0
var life := 1.8
## How far a note carries before it fades out (metres along its flight).
var max_range := 26.0
const FADE_LEN := 5.0
var _dist := 0.0
## The target under the crosshair when it was played: the note curves after it.
var homing: Node3D = null

var _t := 0.0
var _done := false
var _vis: Node3D
var _glyph: MeshInstance3D
var _halo: MeshInstance3D
var _halo_mat: StandardMaterial3D
var _motes: Array[MeshInstance3D] = []
var _trails: Array = []
var _light: OmniLight3D
var _color: Color

const Trail := preload("res://scripts/gameplay/note_trail.gd")


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	collision_layer = 0
	collision_mask = 1 | 4 | 8   # world, creatures, note targets
	monitoring = true
	monitorable = false
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = 0.32
	cs.shape = sh
	add_child(cs)

	_color = GameState.NOTE_COLORS[note]
	# everything you see sits under _vis, so it can swell into being
	_vis = Node3D.new()
	add_child(_vis)
	var core := ML.mesh_instance(ML.sphere(0.09, 12, 6), ML.emissive(_color.lightened(0.6), 2.2, true), false)
	_vis.add_child(core)
	_glyph = ML.mesh_instance(ML.note_glyph(0.55), ML.emissive(_color, 1.8, true), false)
	_glyph.position = Vector3(0, -0.14, 0)
	_vis.add_child(_glyph)
	if trumpet:
		# trumpet notes: bigger and brassier low, small and bright high,
		# with a golden ring marking the pitch
		_glyph.scale = Vector3.ONE * [1.45, 1.15, 0.9][pitch + 1]
		var ring := ML.mesh_instance(ML.torus(0.2, 0.25), ML.emissive(Color(1.0, 0.78, 0.35), 2.5, true), false)
		ring.rotation.x = PI * 0.5
		ring.scale = Vector3.ONE * [1.35, 1.0, 0.7][pitch + 1]
		_vis.add_child(ring)
	# a soft halo that beats like a held note
	_halo = MeshInstance3D.new()
	var hq := QuadMesh.new()
	hq.size = Vector2(1.0, 1.0)
	_halo_mat = FX.glow_quad_material(_color, 1.5)
	_halo_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_halo_mat.vertex_color_use_as_albedo = false
	hq.material = _halo_mat
	_halo.mesh = hq
	_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_vis.add_child(_halo)
	# two motes that spiral around the note, drawing a twisting double ribbon
	for k in 2:
		var m := MeshInstance3D.new()
		var mq := QuadMesh.new()
		mq.size = Vector2(0.16, 0.16)
		var mm := FX.glow_quad_material(Color(1, 1, 1).lerp(_color, 0.35), 4.0)
		mm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		mm.vertex_color_use_as_albedo = false
		mq.material = mm
		m.mesh = mq
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_vis.add_child(m)
		_motes.append(m)
	_light = OmniLight3D.new()
	_light.light_color = _color
	_light.light_energy = 1.5
	_light.omni_range = 4.5
	add_child(_light)
	# a sprinkle of glitter left hanging in the air
	var glitter := FX.sparkles(_color.lightened(0.3), 0.12, 20)
	glitter.local_coords = false
	(glitter.process_material as ParticleProcessMaterial).initial_velocity_max = 0.3
	(glitter.process_material as ParticleProcessMaterial).gravity = Vector3(0, -0.4, 0)
	glitter.lifetime = 0.6
	_vis.add_child(glitter)
	# the ribbons live in the world, so they can linger after the note is gone
	var main_trail := Trail.new()
	main_trail.color = _color
	main_trail.width = 0.13
	main_trail.max_age = 0.2
	main_trail.energy = 1.4
	var helix_a := Trail.new()
	helix_a.color = _color.lightened(0.4)
	helix_a.width = 0.045
	helix_a.max_age = 0.32
	helix_a.energy = 1.6
	var helix_b := Trail.new()
	helix_b.color = _color.lightened(0.4)
	helix_b.width = 0.045
	helix_b.max_age = 0.32
	helix_b.energy = 1.6
	_trails = [main_trail, helix_a, helix_b]
	var world := get_parent()
	for t in _trails:
		world.add_child.call_deferred(t)

	# it swells into being with a little overshoot
	_vis.scale = Vector3.ONE * 0.25
	var tw := create_tween()
	tw.tween_property(_vis, "scale", Vector3.ONE, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	body_entered.connect(_on_body)
	area_entered.connect(_on_area)


func _physics_process(delta: float) -> void:
	_t += delta
	_dist += speed * delta
	if _t > life or _dist > max_range:
		_pop(false, Vector3.ZERO, true)
		return
	if homing != null and is_instance_valid(homing) and homing.is_visible_in_tree() and homing.is_in_group("note_target"):
		var want := (homing.call("get_target_point") - global_position) as Vector3
		if want.length() > 0.05 and want.normalized().dot(direction) > 0.0:
			direction = direction.slerp(want.normalized(), clampf(delta * 9.0, 0.0, 1.0)).normalized()
	global_position += direction * speed * delta


func _process(_delta: float) -> void:
	if _done:
		return
	# the glyph turns and beats; the halo breathes with it
	_glyph.rotation.y = _t * 9.0
	var beat := 0.5 + 0.5 * sin(_t * 22.0)
	_glyph.scale = Vector3.ONE * (1.0 + 0.12 * beat)
	_halo.scale = Vector3.ONE * (0.85 + 0.3 * beat)
	_halo_mat.albedo_color.a = 0.75 + 0.25 * beat
	# out of breath: it thins away over the last few metres
	var fade := clampf((max_range - _dist) / FADE_LEN, 0.0, 1.0)
	_halo_mat.albedo_color.a *= fade
	_light.light_energy = (1.3 + 0.5 * beat) * fade
	if fade < 1.0:
		_vis.scale = Vector3.ONE * lerpf(0.35, 1.0, fade)
	# the two motes spiral around the line of flight
	var a := direction.cross(Vector3.UP)
	if a.length_squared() < 0.01:
		a = direction.cross(Vector3.RIGHT)
	a = a.normalized()
	var b := a.cross(direction).normalized()
	var phase := _t * 17.0
	var r := 0.19 * clampf(_t * 9.0, 0.0, 1.0)
	for k in _motes.size():
		var ang := phase + PI * k
		_motes[k].position = (a * cos(ang) + b * sin(ang)) * r
	# the note dances along its path, rising and dipping like a melody
	var grow := clampf(_t * 6.0, 0.0, 1.0)
	_vis.position = b * sin(_t * 15.0) * 0.12 * grow
	_glyph.rotation.z = sin(_t * 15.0 + 0.8) * 0.35
	var p := global_position + _vis.position
	if _trails.size() == 3:
		(_trails[0] as Node).call("push", p)
		(_trails[1] as Node).call("push", p + _motes[0].position)
		(_trails[2] as Node).call("push", p + _motes[1].position)


## Tells whatever it strikes how this note was played (see GameState.played_pitch).
func _stamp() -> void:
	GameState.played_on_trumpet = trumpet
	GameState.played_pitch = pitch


func _on_area(a: Area3D) -> void:
	var target = _find_target(a)
	if target != null:
		GameState.note_landed.emit(global_position, _is_creature(target))
		_stamp()
		target.on_note_hit(note, global_position)
		_pop(true)


func _on_body(b: Node3D) -> void:
	if b.is_in_group("player"):
		return
	var target = _find_target(b)
	if target != null:
		GameState.note_landed.emit(global_position, _is_creature(target))
		_stamp()
		target.on_note_hit(note, global_position)
		_pop(true)
	else:
		_pop(false, -direction)


func _is_creature(n: Node) -> bool:
	return n.is_in_group("enemy") or n.is_in_group("note_target") and n.has_method("is_hostile")


func _find_target(n: Node) -> Node:
	var c := n
	for i in 4:
		if c == null:
			return null
		if c.has_method("on_note_hit"):
			return c
		c = c.get_parent()
	return null


## The note ends: a ringing burst on a target, a soft fizzle against the
## world, or (out of breath) it just fades away.
func _pop(strong: bool, normal: Vector3 = Vector3.ZERO, faded: bool = false) -> void:
	if _done:
		return
	_done = true
	for t in _trails:
		if is_instance_valid(t):
			(t as Node).call("release")
	if faded:
		FX.flash(get_parent(), global_position, _color, 0.7, 0.25, 0.6)
		FX.sparkle_burst(get_parent(), global_position, _color, 6, 0.9, 0.12)
	else:
		FX.note_impact(get_parent(), global_position, _color, strong, normal)
	queue_free()
