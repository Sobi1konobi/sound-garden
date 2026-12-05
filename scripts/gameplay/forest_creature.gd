extends CharacterBody3D
## Shared behaviour for the creatures (Hollowcap, Bramble Beetle, Gloom Moth
## and the swamp's beasts): groups, the musical combo that defeats them, hit
## flashes and wandering. A creature script extends this and overrides the
## hooks below. Notes on their own do nothing to a creature: only a combo
## played correctly, note after note, breaks its dissonance.

signal calmed
signal defeated

const ML := preload("res://scripts/world/mesh_lib.gd")
const FL := preload("res://scripts/world/flora.gd")
const FX := preload("res://scripts/gameplay/fx.gd")
const CK := preload("res://scripts/gameplay/creature_kit.gd")
const Charm := preload("res://scripts/gameplay/charm.gd")
const Combo := preload("res://scripts/gameplay/combo.gd")
const EFX := preload("res://scripts/gameplay/enemy_fx.gd")

const GRAVITY := 20.0

var home := Vector3.ZERO
var dissonance := 3
## Strikes of C it can take before it is defeated.
var hp := 3
## Flying creatures move themselves; walkers get gravity and move_and_slide.
var flying := false
var target_height := 0.6
var body_radius := 0.55
var walk_speed := 1.2
var aggro_range := 14.0
## Notes in its combo (4-6).
var combo_notes := 4
var combo: Node
## The faint smoke of dissonance around it while it is hostile.
var aura_color := Color(0.42, 0.22, 0.55, 0.6)
## How many notes of its combo need the trumpet at a set pitch (0: none).
var pitched_combo := 0
var _crest: Node3D
var _stagger := 0.0
var _aura: GPUParticles3D
## > 0 while it winds up an attack: it glows a warning red-orange.
var _danger := 0.0
var _danger_len := 1.0
var _orig_emission: Dictionary = {}

var _t := 0.0
var _state_t := 0.0
var _player: Node3D
var _visual: Node3D
var _flash := 0.0
var _flash_mats: Array[StandardMaterial3D] = []
var _charm: Node3D = null
var _calm := false
var _defeated := false
var _move_dir := Vector3.ZERO
var _speed := 0.0
var _wander_target := Vector3.ZERO
var _wander_t := 0.0
var _follow_t := 0.0
var _hint_cd := 0.0
var _label: Label3D


func _ready() -> void:
	add_to_group("enemy")
	add_to_group("note_target")
	add_to_group("forest_creature")
	collision_layer = 4
	collision_mask = 0 if flying else 1
	floor_snap_length = 0.4
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = body_radius
	cs.shape = sh
	cs.position = Vector3(0, 0.0 if flying else body_radius, 0)
	add_child(cs)
	if home == Vector3.ZERO:
		home = global_position
	_wander_target = home
	_visual = Node3D.new()
	add_child(_visual)
	_label = FX.label("", Color.WHITE, 90, 0.006)
	_label.visible = false
	add_child(_label)
	_build()
	combo = Combo.attach(self, combo_notes, 1, 0.55 + target_height * 0.4)
	if pitched_combo > 0:
		combo.set("pitched", pitched_combo)
		aura_color = Color(1.0, 0.72, 0.3, 0.5)
		_build_pitch_crest()
	_aura = EFX.aura(aura_color, body_radius * 0.9, target_height * 0.7)
	add_child(_aura)


## Creatures whose combo needs the trumpet's pitch wear a brass crest: two
## chevrons, one up and one down, turning slowly over them.
func _build_pitch_crest() -> void:
	_crest = Node3D.new()
	_crest.position = Vector3(0, target_height + body_radius + 0.9, 0)
	add_child(_crest)
	var m := ML.emissive(Color(1.0, 0.75, 0.3), 2.4)
	for k in 2:
		var pm := PrismMesh.new()
		pm.size = Vector3(0.36, 0.24, 0.08)
		var mi := ML.mesh_instance(pm, m, false)
		mi.position = Vector3(0, 0.17 if k == 0 else -0.17, 0)
		if k == 1:
			mi.rotation.z = PI
		_crest.add_child(mi)


## The Tide Trumpet's fanfare hit it: thrown back and stunned a moment.
func fanfare_hit(from: Vector3) -> void:
	if _defeated or _calm or _charm != null:
		return
	var d := global_position - from
	d.y = 0.0
	d = d.normalized() if d.length() > 0.01 else Vector3.FORWARD
	_stagger = 1.4
	_danger = 0.0
	for m in _flash_mats:
		m.emission = _orig_emission.get(m, m.emission)
	_flash = 1.0
	if flying:
		var tw := create_tween()
		tw.tween_property(self, "global_position", global_position + d * 3.0 + Vector3(0, 0.6, 0), 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	else:
		velocity = d * 11.0 + Vector3(0, 4.5, 0)
	FX.sparkle_burst(get_parent(), global_position + Vector3(0, target_height + 0.5, 0), Color(1.0, 0.8, 0.35), 10, 2.0, 0.14)
	_on_fanfare()


## Hook: a creature can reset its own attack when a fanfare hits it.
func _on_fanfare() -> void:
	pass


# ---------------------------------------------------------------- hooks

func _build() -> void:
	pass


## Hostile behaviour: set _move_dir/_speed (walkers) or move yourself (fliers).
func _think(_delta: float) -> void:
	pass


## A note (not D) struck it while it is hostile.
func _on_note(_n: int, _pos: Vector3) -> void:
	pass


func _on_charmed() -> void:
	pass


func _on_calm() -> void:
	pass


## Struck by C (it is still standing).
func _on_struck(_pos: Vector3) -> void:
	pass


func _animate(_delta: float) -> void:
	pass


# ---------------------------------------------------------------- shared

func get_target_point() -> Vector3:
	return global_position + Vector3(0, target_height, 0)


## Calmed or defeated: either way it no longer troubles the traveler.
func is_calm() -> bool:
	return _calm or _defeated


func is_defeated() -> bool:
	return _defeated


func is_hostile() -> bool:
	return not _calm and _charm == null


func player_active() -> bool:
	return _player != null and GameState.in_game and _player.get("control_enabled") == true and not GameState.restored


func player_dist() -> float:
	if _player == null:
		return 999.0
	return global_position.distance_to(_player.global_position)


func flat_dir(target: Vector3) -> Vector3:
	var d := target - global_position
	d.y = 0.0
	if d.length() < 0.05:
		return Vector3.ZERO
	return d.normalized()


func flash() -> void:
	_flash = 1.0


func set_state_time() -> void:
	_state_t = 0.0


func _physics_process(delta: float) -> void:
	_t += delta
	_state_t += delta
	_hint_cd = maxf(_hint_cd - delta, 0.0)
	if _player == null:
		_player = get_tree().get_first_node_in_group("player") as Node3D
	_move_dir = Vector3.ZERO
	_speed = 0.0
	if _crest != null:
		_crest.rotation.y += delta * 1.6
		_crest.visible = is_hostile() and not _defeated
	if _charm != null:
		_ally_move(delta)
	elif _calm:
		_calm_move(delta)
	elif _stagger > 0.0:
		# stunned by a fanfare: reeling, not attacking
		_stagger -= delta
		_visual.rotation.z = sin(_t * 18.0) * 0.12 * _stagger
		if _stagger <= 0.0:
			_visual.rotation.z = 0.0
			set_state_time()
	else:
		_think(delta)
	if not flying:
		if not is_on_floor():
			velocity.y -= GRAVITY * delta
		var tv := _move_dir * _speed
		velocity.x = move_toward(velocity.x, tv.x, 14.0 * delta)
		velocity.z = move_toward(velocity.z, tv.z, 14.0 * delta)
		move_and_slide()
		if global_position.y < -1.5:
			global_position = home + Vector3(0, 1.0, 0)
			velocity = Vector3.ZERO
	if _danger > 0.0:
		# winding up an attack: a pulsing warning glow
		_danger = maxf(_danger - delta, 0.0)
		var k := 1.0 - _danger / maxf(_danger_len, 0.01)
		var pulse := (0.5 + 0.5 * sin(_t * lerpf(10.0, 26.0, k))) * (0.4 + 0.6 * k)
		for m in _flash_mats:
			m.emission = EFX.DANGER
			m.emission_energy_multiplier = maxf(pulse * 1.4, _flash * 2.5)
		if _danger <= 0.0:
			for m in _flash_mats:
				m.emission = _orig_emission.get(m, Color(1, 1, 1))
				m.emission_energy_multiplier = _flash * 2.5
	elif _flash > 0.0:
		_flash = maxf(_flash - delta * 3.0, 0.0)
		for m in _flash_mats:
			m.emission_energy_multiplier = _flash * 2.5
	if _aura != null:
		_aura.emitting = is_hostile() and not _defeated
	_animate(delta)


## Attack warnings and hits, for the creatures built on this one (see
## enemy_fx.gd).
func fx_lane(from: Vector3, dir: Vector3, length: float, width: float, time: float, color: Color = EFX.DANGER) -> void:
	EFX.charge_lane(get_parent(), from, dir, length, width, time, color)


func fx_ring(pos: Vector3, radius: float, time: float, color: Color = EFX.DANGER) -> void:
	EFX.warn_ring(get_parent(), pos, radius, time, color)


func fx_swipe(pos: Vector3, dir: Vector3, color: Color, radius: float = 1.1) -> void:
	EFX.swipe(get_parent(), pos, dir, color, radius)


func fx_impact(pos: Vector3, color: Color = Color(0.72, 0.64, 0.52), size: float = 1.0) -> void:
	EFX.impact(get_parent(), pos, color, size)


## About to attack: glow a warning for `time` seconds.
func windup(time: float) -> void:
	if _defeated:
		return
	_danger = time
	_danger_len = time
	for m in _flash_mats:
		if not _orig_emission.has(m):
			_orig_emission[m] = m.emission
		m.emission = EFX.DANGER


func face(dir: Vector3, k: float) -> void:
	if Vector2(dir.x, dir.z).length() < 0.01:
		return
	var yaw := atan2(-dir.x, -dir.z)
	_visual.rotation.y = lerp_angle(_visual.rotation.y, yaw, clampf(k, 0.0, 1.0))


func facing() -> Vector3:
	return Vector3(-sin(_visual.rotation.y), 0, -cos(_visual.rotation.y))


## Charmed: keep a few metres from the creature it is fighting, or trot after you.
func _ally_move(delta: float) -> void:
	var tgt = _charm.get("ally_target")
	if tgt != null and is_instance_valid(tgt):
		var tpos: Vector3 = (tgt as Node3D).global_position
		var d := global_position.distance_to(tpos)
		_move_dir = flat_dir(tpos)
		if d < 4.0:
			_move_dir = -_move_dir
		_speed = 3.2 if (d > 6.0 or d < 4.0) else 0.0
		face(flat_dir(tpos), delta * 8.0)
	elif _player != null and player_dist() > 3.0:
		_move_dir = flat_dir(_player.global_position)
		_speed = 3.0
		face(_move_dir, delta * 8.0)


## Calm: trot after you for a little while, then potter about its home.
func _calm_move(delta: float) -> void:
	_follow_t -= delta
	if _follow_t > 0.0 and _player != null and player_dist() > 3.0:
		_move_dir = flat_dir(_player.global_position)
		_speed = 2.6
	else:
		_wander(delta, 5.0, walk_speed * 0.7)
	if _move_dir.length() > 0.1:
		face(_move_dir, delta * 6.0)


func _wander(delta: float, radius: float, spd: float) -> void:
	_wander_t -= delta
	if _wander_t <= 0.0 or global_position.distance_to(_wander_target) < 1.0:
		_wander_t = randf_range(2.5, 6.0)
		_wander_target = home + Vector3(randf_range(-radius, radius), 0, randf_range(-radius, radius))
	if Vector2(global_position.x - _wander_target.x, global_position.z - _wander_target.z).length() > 0.8:
		_move_dir = flat_dir(_wander_target)
		_speed = spd


## A single note does nothing on its own: it is the combo that counts
## (the traveler routes notes to the combo). A note that lands just glints.
func on_note_hit(n: int, pos: Vector3) -> void:
	if _defeated:
		return
	FX.sparkle_burst(get_parent(), pos, GameState.NOTE_COLORS[n], 4, 1.4, 0.1)


## Only creatures you could strike take part in combos (a submerged lurker
## doesn't).
func combo_ready() -> bool:
	return is_in_group("note_target") and not _defeated


## Each note of the combo: a right one makes it flinch, a wrong one makes it bristle.
func on_combo_note(correct: bool) -> void:
	if correct:
		flash()
		if not flying and is_on_floor():
			var away := flat_dir(_player.global_position) * -1.0 if _player != null else Vector3.ZERO
			velocity += away * 1.6 + Vector3(0, 1.6, 0)
		_on_struck(global_position)
	else:
		_flash = 0.4


func on_combo_complete(_round: int, _of: int) -> void:
	defeat()


func defeat() -> void:
	if _defeated:
		return
	if combo != null:
		combo.call("retire")
	_defeated = true
	_label.visible = false
	remove_from_group("note_target")
	remove_from_group("enemy")
	remove_from_group("forest_creature")
	collision_layer = 0
	collision_mask = 0
	set_physics_process(false)
	Charm.defeat_fx(self, get_target_point(), _visual)
	defeated.emit()
	calmed.emit()


func hurt(_amount: int = 1) -> void:
	flash()


func ally_hit(_from: Vector3) -> void:
	pass


## The region is restored: whatever still lurks simply fades away.
func calm_instantly() -> void:
	if _defeated:
		return
	if combo != null:
		combo.call("retire")
	_defeated = true
	_label.visible = false
	remove_from_group("note_target")
	remove_from_group("enemy")
	collision_layer = 0
	collision_mask = 0
	set_physics_process(false)
	FX.sparkle_burst(get_parent(), get_target_point(), Color(1.0, 0.92, 0.65), 14, 2.0, 0.14)
	var tw := create_tween()
	tw.tween_property(_visual, "scale", Vector3.ONE * 0.01, 0.6).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(func() -> void: visible = false)
	defeated.emit()
	calmed.emit()


func show_hint(text: String, flag: String) -> void:
	if GameState.get_meta(flag, false):
		return
	GameState.set_meta(flag, true)
	GameState.show_message(text, 4.5)


## Creatures no longer show a single note to play: their combo is drawn
## by the HUD instead.
func show_note_label(_n: int, _height: float) -> void:
	_label.visible = false


## Notes the traveler owns that can calm by matching (never C, which
## strikes, or D, which tames). May be empty early on.
static func owned_notes() -> Array[int]:
	var found: Array[int] = []
	for i in GameState.scale():
		if GameState.has_note(i) and i != Charm.CHARM_NOTE and i != Charm.attack_note():
			found.append(i)
	return found
