extends Node3D
## The note D charms an enemy: it turns friendly and fights the hostile
## creatures around it, firing orange bolts of harmony. Once no hostile
## creature is left within RANGE, it settles into its calm self for good.
##
## Added as a child of any enemy by Charm.apply(enemy). An enemy that can be
## charmed provides:
##   get_target_point() -> Vector3     where it can be hit
##   is_hostile() -> bool              still fighting the traveler
##   ally_hit(from: Vector3)           struck by a charmed creature's bolt
##   finish_charm()                    turn calm once the fight is over
## and reads `ally_target` (the enemy it is fighting, or null) to move.

const ML := preload("res://scripts/world/mesh_lib.gd")
const FX := preload("res://scripts/gameplay/fx.gd")

const CHARM_NOTE := 1          # D
const ATTACK_NOTE := 0         # C: a strike that wears a creature down until it is defeated
const SWAMP_ATTACK_NOTE := 6   # B: C isn't in B minor, so in the swamp B strikes
const RANGE := 24.0            # hostiles within this range keep an ally fighting
const ENGAGE := 20.0           # it shoots at hostiles within this range
const FIRE_EVERY := 1.25
const SETTLE_TIME := 1.6       # seconds with no hostiles before turning calm
const COLOR := Color(1.0, 0.62, 0.28)

var host: Node3D
var ally_target: Node3D = null

var _fire_t := 0.6
var _scan_t := 0.0
var _quiet_t := 0.0
var _ring: MeshInstance3D
var _ring_mat: StandardMaterial3D
var _note: Label3D
var _t := 0.0
var _done := false

static var _hint_shown := false


## The note that strikes in the current region: C, or B in the swamp.
static func attack_note() -> int:
	return SWAMP_ATTACK_NOTE if GameState.region == 2 else ATTACK_NOTE


## Charms `enemy` (if it isn't already). Returns the charm node.
static func apply(enemy: Node3D) -> Node3D:
	for c in enemy.get_children():
		if c.get_script() == load("res://scripts/gameplay/charm.gd"):
			return c
	var ch: Node3D = load("res://scripts/gameplay/charm.gd").new()
	ch.set("host", enemy)
	enemy.add_child(ch)
	return ch


## A creature struck by C: a flash of light, a knock and a shower of sparks.
## Returns true the first time, so callers can show a one-off hint.
static func strike_fx(enemy: Node3D, at: Vector3) -> void:
	FX.burst(enemy.get_parent(), at, Color(1.0, 0.55, 0.45), 18, 4.0, 0.2)
	FX.flash(enemy.get_parent(), at, Color(1.0, 0.6, 0.5), 1.2, 0.2, 1.4)
	Audio.play_at("hiss", enemy.global_position, -2.0, randf_range(0.8, 1.0))
	if not GameState.get_meta("hint_attack", false):
		GameState.set_meta("hint_attack", true)
		var an: String = GameState.NOTE_NAMES[attack_note()]
		GameState.show_message("%s strikes! Keep playing %s to drive the dissonance out of it.\nOr play D to tame it instead." % [an, an], 4.5)


## The creature's dissonance breaks apart: it dissolves into motes of light.
static func defeat_fx(enemy: Node3D, at: Vector3, visual: Node3D) -> void:
	FX.burst(enemy.get_parent(), at, Color(0.35, 0.15, 0.4), 34, 4.5, 0.32)
	FX.sparkle_burst(enemy.get_parent(), at, Color(1.0, 0.9, 0.6), 30, 3.0, 0.2)
	FX.flash(enemy.get_parent(), at, Color(1.0, 0.85, 0.6), 2.5, 0.35, 2.0)
	Audio.play_at("puff", at, 2.0, 0.7)
	Audio.play_at("bloom", at, -6.0, 0.8)
	if visual != null:
		var tw := enemy.create_tween().set_parallel(true)
		tw.tween_property(visual, "scale", Vector3.ONE * 0.01, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
		tw.tween_property(visual, "position:y", visual.position.y + 0.6, 0.45)
		tw.chain().tween_callback(func() -> void: enemy.visible = false)


static func is_charmed(enemy: Node) -> bool:
	for c in enemy.get_children():
		if c.get_script() == load("res://scripts/gameplay/charm.gd"):
			return true
	return false


func _ready() -> void:
	host.add_to_group("ally")
	host.remove_from_group("note_target")
	var tp: Vector3 = host.call("get_target_point")
	var local_y := tp.y - host.global_position.y
	_ring_mat = StandardMaterial3D.new()
	_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_ring_mat.albedo_color = Color(COLOR.r, COLOR.g, COLOR.b, 0.8)
	_ring = ML.mesh_instance(ML.torus(0.75, 0.85), _ring_mat, false)
	_ring.position = Vector3(0, local_y, 0)
	add_child(_ring)
	_note = FX.label("♪", COLOR.lightened(0.3), 120, 0.007)
	_note.position = Vector3(0, local_y + 1.3, 0)
	add_child(_note)
	add_child(FX.sparkles(COLOR, 0.8, 14))
	Audio.play_at("calm", tp, -2.0, 0.85)
	FX.burst(host.get_parent(), tp, COLOR, 30, 4.0)
	if not _hint_shown:
		_hint_shown = true
		GameState.show_message("Charmed by D! It fights at your side now -\nonce no dissonance is left nearby, it will settle into its calm self.", 5.0)


func _physics_process(delta: float) -> void:
	if _done or not is_instance_valid(host):
		return
	_t += delta
	_ring.rotation.y += delta * 2.0
	_ring.scale = Vector3.ONE * (1.0 + sin(_t * 4.0) * 0.08)
	_note.position.y += sin(_t * 3.0) * 0.002
	_scan_t -= delta
	if _scan_t <= 0.0:
		_scan_t = 0.3
		ally_target = _nearest_hostile(RANGE)
	if ally_target == null or not is_instance_valid(ally_target) or not ally_target.call("is_hostile"):
		ally_target = null
		_quiet_t += delta
		if _quiet_t >= SETTLE_TIME:
			_settle()
		return
	_quiet_t = 0.0
	_fire_t -= delta
	var from: Vector3 = host.call("get_target_point")
	var to: Vector3 = ally_target.call("get_target_point")
	if _fire_t <= 0.0 and from.distance_to(to) <= ENGAGE:
		_fire_t = FIRE_EVERY
		_fire(from, ally_target)


func _nearest_hostile(within: float) -> Node3D:
	var best: Node3D = null
	var best_d := within
	var here: Vector3 = host.global_position
	for e in get_tree().get_nodes_in_group("enemy"):
		if e == host or not is_instance_valid(e) or not e.call("is_hostile"):
			continue
		var d := here.distance_to((e as Node3D).global_position)
		if d < best_d:
			best_d = d
			best = e
	return best


## A homing bolt of harmony.
func _fire(from: Vector3, target: Node3D) -> void:
	var bolt := Node3D.new()
	host.get_parent().add_child(bolt)
	bolt.global_position = from
	bolt.add_child(ML.mesh_instance(ML.sphere(0.18, 10, 8), ML.emissive(COLOR, 4.0, true), false))
	var trail := FX.sparkles(COLOR, 0.2, 12)
	trail.local_coords = false
	bolt.add_child(trail)
	Audio.play_harp_at(CHARM_NOTE, from, -10.0, 1)
	var src := from
	var state := {"t": 0.0}
	var step := func(dt: float) -> bool:
		state["t"] += dt
		if not is_instance_valid(target) or not is_instance_valid(bolt):
			return true
		var aim: Vector3 = target.call("get_target_point")
		var to := aim - bolt.global_position
		var move := 18.0 * dt
		if to.length() <= move + 0.3:
			if target.call("is_hostile"):
				target.call("ally_hit", src)
				FX.burst(bolt.get_parent(), aim, COLOR, 14, 3.0)
			return true
		bolt.global_position += to.normalized() * move
		return state["t"] > 3.0
	var tick := Timer.new()
	tick.wait_time = 1.0 / 60.0
	tick.autostart = true
	bolt.add_child(tick)
	tick.timeout.connect(func() -> void:
		if step.call(tick.wait_time):
			bolt.queue_free()
	)


## The fight is over: the creature becomes its calm self.
func _settle() -> void:
	_done = true
	host.remove_from_group("ally")
	host.call("finish_charm")
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_ring, "scale", Vector3.ONE * 2.5, 0.8)
	tw.tween_property(_ring_mat, "albedo_color:a", 0.0, 0.8)
	tw.tween_property(_note, "modulate:a", 0.0, 0.8)
	tw.chain().tween_callback(queue_free)


## Used by restoration: settle at once.
func settle_now() -> void:
	if not _done:
		_settle()
