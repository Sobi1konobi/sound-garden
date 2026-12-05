extends Node3D
## A telegraphed strike on the ground: a warning ring fills for `delay`
## seconds, then the spot erupts (thorns, spores, a tendril of light) and
## stings the traveler if they're still inside it.
##
##   FoeBlast.strike(parent, pos, radius, delay, color, "thorns")

const FX := preload("res://scripts/gameplay/fx.gd")
const EFX := preload("res://scripts/gameplay/enemy_fx.gd")
const ML := preload("res://scripts/world/mesh_lib.gd")

var radius := 1.6
var delay := 0.8
var color := Color(1.0, 0.45, 0.3)
## "thorns", "spores", "light" or "slam": how the eruption looks.
var kind := "thorns"
## Only strikes the traveler while they stand low (jumping clears a slam).
var ground_only := false

var _t := 0.0
var _done := false


static func strike(parent: Node, pos: Vector3, r: float, wait: float, col: Color, how: String = "thorns", low_only: bool = false) -> Node3D:
	if parent == null or not parent.is_inside_tree():
		return null
	var b = (load("res://scripts/gameplay/foe_blast.gd") as GDScript).new()
	b.radius = r
	b.delay = wait
	b.color = col
	b.kind = how
	b.ground_only = low_only
	parent.add_child(b)
	b.global_position = pos
	return b


func _ready() -> void:
	EFX.warn_ring(get_parent(), global_position, radius, delay, color)


func _process(delta: float) -> void:
	_t += delta
	if _done:
		if _t > delay + 1.2:
			queue_free()
		return
	if _t < delay:
		return
	_done = true
	_erupt()
	if GameState.restored:
		return
	var pl := get_tree().get_first_node_in_group("player") as Node3D
	if pl == null or pl.get("control_enabled") != true:
		return
	var d := pl.global_position - global_position
	var flat := Vector2(d.x, d.z).length()
	var high := d.y > (0.7 if ground_only else 2.6)
	if flat < radius + 0.2 and not high and d.y > -1.5:
		pl.call("take_hit", global_position)


func _erupt() -> void:
	var parent := get_parent()
	match kind:
		"thorns":
			Audio.play_at("snap", global_position, -4.0, 0.8)
			var mat := ML.emissive(color.darkened(0.25), 0.6)
			for k in 7:
				var a := randf() * TAU
				var rr := randf() * radius * 0.7
				var spike := ML.mesh_instance(ML.cylinder(0.0, 0.14, randf_range(0.9, 1.5), 6), mat, false)
				add_child(spike)
				spike.position = Vector3(cos(a) * rr, -0.8, sin(a) * rr)
				spike.rotation = Vector3(randf_range(-0.35, 0.35), 0, randf_range(-0.35, 0.35))
				var tw := spike.create_tween()
				tw.tween_property(spike, "position:y", 0.45, 0.09).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
				tw.tween_interval(0.45)
				tw.tween_property(spike, "position:y", -1.0, 0.35)
			FX.burst(parent, global_position + Vector3(0, 0.3, 0), Color(0.55, 0.42, 0.3), 16, 3.5, 0.22)
		"spores":
			Audio.play_at("puff", global_position, -2.0, 0.7)
			FX.smoke_puff(parent, global_position + Vector3(0, 0.4, 0), radius, color, 18)
			FX.burst(parent, global_position + Vector3(0, 0.5, 0), color, 26, 4.0, 0.28)
		"light":
			Audio.play_at("wisp_pulse", global_position, -6.0, 1.4)
			var beam := ML.mesh_instance(ML.cylinder(radius * 0.22, radius * 0.4, 7.0, 16), _beam_mat(), false)
			beam.position = Vector3(0, 3.5, 0)
			add_child(beam)
			var tw := beam.create_tween()
			tw.tween_property(beam, "scale", Vector3(0.1, 1.0, 0.1), 0.5).from(Vector3(1.4, 1.0, 1.4)).set_trans(Tween.TRANS_SINE)
			tw.parallel().tween_property(beam, "transparency", 1.0, 0.5)
			FX.sparkle_burst(parent, global_position + Vector3(0, 0.5, 0), color, 24, 3.0, 0.18)
		_:
			Audio.play_at("thud", global_position, 2.0, 0.7)
			FX.shock_ring(parent, global_position + Vector3(0, 0.1, 0), color, radius, 0.35, Vector3.UP, 2.0)
			FX.burst(parent, global_position + Vector3(0, 0.3, 0), Color(0.6, 0.52, 0.4), 20, 4.0, 0.25)
	EFX.impact(parent, global_position, color.darkened(0.2), radius * 0.6)


func _beam_mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = Color(color.r, color.g, color.b, 0.32)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m
