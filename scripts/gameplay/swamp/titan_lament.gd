extends Node3D
## The Weeping Titan's Tears (C#). A walk of planks rings the Titan's trunk
## just above the black water, and four hollows in its bark hold its tears:
##
##   Grief 15     Longing 14     Heart 8     Regret 7
##
## Grief starts brim-full; the others are dry. Shoot B at a hollow to draw
## from it (it glows gold), then D at another to pour into it. A pour runs
## until the first hollow is empty or the second is full; nothing is ever
## lost, and nothing is measured but by filling and emptying. Leave exactly
## 4 tears in the Heart to quiet the Titan. It takes twelve pours at the
## very least, and after sixteen the Titan sobs and its tears spill back as
## they began. Sing to the mourning stone by the arch to start over at any
## time; the stone also shows every hollow, since the trunk hides the far
## ones.
##
## Placed at the trunk's centre (y = 0 at the water). Emits `solved`.

signal solved

const ML := preload("res://scripts/world/mesh_lib.gd")
const FX := preload("res://scripts/gameplay/fx.gd")
const CK := preload("res://scripts/gameplay/creature_kit.gd")
const SP := preload("res://scripts/world/swamp_props.gd")

const NOTE_B := 6
const NOTE_D := 1
const WALK_Y := 1.8
const HOLLOW_Y := 4.0
const WALK_IN := 4.15
const WALK_OUT := 7.3
const NAMES := ["Grief", "Longing", "Heart", "Regret"]
const CAPS := [15, 14, 8, 7]
const START := [15, 0, 0, 0]
const HEART := 2
const GOAL := 4
const POURS := 16
const TEAR := Color(0.55, 0.8, 1.0)
const DRAW := Color(1.0, 0.78, 0.35)
const HEART_COL := Color(1.0, 0.55, 0.75)

## the trunk's radius at a height (set by the swamp)
var trunk_r: Callable
## the direction (angle round the trunk) of the root arch, where you arrive
var front_angle := -PI * 0.5

var level: Array[int] = []
var pours := 0
var source := -1
var done := false
var _hollows: Array[Node3D] = []
var _beads: Array = []           # per hollow: its bead materials, bottom up
var _counts: Array[Label3D] = []
var _rims: Array[StandardMaterial3D] = []
var _pools: Array[MeshInstance3D] = []
var _stone_label: Label3D
var _hold := 0.0
var _hint_cd := 0.0
var _greeted := false
var _player: Node3D


func _ready() -> void:
	add_to_group("titan_lament")
	_player = get_tree().get_first_node_in_group("player") as Node3D
	_build_walk()
	for i in CAPS.size():
		_build_hollow(i)
	_build_stone()
	_set_levels(START)


# ---------------------------------------------------------------- the rules

## Pours hollow i into hollow j: until i is empty or j is full.
static func pour(s: Array, i: int, j: int) -> Array:
	var out := s.duplicate()
	var amount := mini(int(s[i]), int(CAPS[j]) - int(s[j]))
	out[i] = int(s[i]) - amount
	out[j] = int(s[j]) + amount
	return out


## The fewest pours from the start to a quiet Titan (breadth-first).
static func shortest() -> int:
	var seen := {str(START): 0}
	var queue: Array = [START.duplicate()]
	while not queue.is_empty():
		var s: Array = queue.pop_front()
		var d: int = seen[str(s)]
		if int(s[HEART]) == GOAL:
			return d
		for i in CAPS.size():
			for j in CAPS.size():
				if i == j:
					continue
				var t := pour(s, i, j)
				if not seen.has(str(t)):
					seen[str(t)] = d + 1
					queue.append(t)
	return -1


func _sing(i: int, note: int) -> void:
	if done or _hold > 0.0:
		return
	if note != NOTE_B and note != NOTE_D:
		_hollows[i].set_meta("shake", 0.6)
		_hint("The Titan doesn't know that note.\nB draws from a hollow; D pours into one.")
		Audio.play("echo_fail", -10.0, 0.8)
		return
	if note == NOTE_B:
		if level[i] == 0:
			_hollows[i].set_meta("shake", 0.6)
			_hint("%s is dry: there's nothing to draw." % NAMES[i])
			Audio.play("echo_fail", -10.0, 0.9)
			return
		source = i
		Audio.play("echo_ok", -10.0, 0.7)
		FX.sparkle_burst(get_parent(), _hollows[i].global_position, DRAW, 12, 2.0, 0.16)
		_show()
		return
	# D: pour the chosen hollow in here
	if source < 0:
		_hollows[i].set_meta("shake", 0.6)
		_hint("Draw first: B at the hollow to pour from, then D at the one to fill.")
		Audio.play("echo_fail", -10.0, 0.9)
		return
	if source == i:
		source = -1
		_show()
		Audio.play("echo_fail", -12.0, 1.1)
		return
	if level[i] >= int(CAPS[i]):
		_hollows[i].set_meta("shake", 0.6)
		_hint("%s is already full." % NAMES[i])
		Audio.play("echo_fail", -10.0, 0.9)
		return
	var from := source
	source = -1
	pours += 1
	_stream(from, i)
	_set_levels(pour(level, from, i))
	Audio.play("echo_ok", -10.0, 0.84)
	_hollows[i].set_meta("pulse", 1.0)
	if level[HEART] == GOAL:
		_quiet()
	elif pours >= POURS:
		_sob()
	elif pours >= POURS - 4:
		var left := POURS - pours
		GameState.show_message("%d %s left before the Titan sobs." % [left, "pour" if left == 1 else "pours"], 1.6)


func _hint(text: String) -> void:
	if _hint_cd <= 0.0:
		_hint_cd = 4.0
		GameState.show_message(text, 3.0)


func _quiet() -> void:
	done = true
	_hold = 3.0
	Audio.play("restore", -6.0, 1.1)
	for h in _hollows:
		FX.flash(get_parent(), h.global_position, HEART_COL, 2.2, 0.5, 2.6)
	_show()
	get_tree().create_timer(1.6, false).timeout.connect(func() -> void:
		solved.emit())


func _sob() -> void:
	_hold = 2.4
	source = -1
	Audio.play("thud", -2.0, 0.5)
	GameState.show_message("The Titan sobs! Its tears spill back as they began.", 3.5)
	for h in _hollows:
		FX.burst(get_parent(), h.global_position, TEAR, 10, 3.0)
	FX.shock_ring(get_parent(), global_position + Vector3(0, WALK_Y + 0.2, 0), TEAR, 9.0, 0.8)
	get_tree().create_timer(1.6, false).timeout.connect(func() -> void:
		pours = 0
		_set_levels(START))


## Sung at the mourning stone: start over (no sob, no penalty).
func restart() -> void:
	if done or _hold > 0.0 or (pours == 0 and source < 0):
		return
	_hold = 1.0
	source = -1
	pours = 0
	Audio.play("gloop", -4.0, 0.7)
	GameState.show_message("The tears run back: Grief full, the rest dry.", 2.5)
	_set_levels(START)


# ---------------------------------------------------------------- building

func _angle(i: int) -> float:
	# Grief faces the arch; the Heart is round the far side
	return front_angle + float(i) / CAPS.size() * TAU + 0.35


func _dir(a: float) -> Vector3:
	return Vector3(cos(a), 0, sin(a))


func _build_walk() -> void:
	# planks round the trunk on root-beams
	var plank := SP.wood(Vector3.RIGHT, Vector3(0, 0, 1), 0.3, 1)
	var pm := CK.mat("bark", Color(0.22, 0.18, 0.12))
	var segs := 30
	var mid_r := (WALK_IN + WALK_OUT) * 0.5
	var w := WALK_OUT - WALK_IN
	var arc := TAU * mid_r / segs + 0.12
	for k in segs:
		var a := float(k) / segs * TAU
		var d := _dir(a)
		var xf := Transform3D(Basis(Vector3.UP, -a + PI * 0.5), d * mid_r + Vector3(0, WALK_Y - 0.2, 0))
		var tilt := sin(k * 2.7) * 0.03
		var xf_vis := xf * Transform3D(Basis(Vector3.FORWARD, tilt), Vector3.ZERO)
		SP.part(self, ML.box(Vector3(arc, 0.36, w)), plank, xf_vis)
		SP.box_body(self, Vector3(arc, 0.4, w), xf)
		if k % 2 == 0:
			for rr in [WALK_IN + 0.5, WALK_OUT - 0.4]:
				var pp := d * float(rr) + Vector3(0, WALK_Y - 2.2, 0)
				SP.part(self, ML.cylinder(0.16, 0.2, 3.8, 7), pm, Transform3D(Basis(), pp))


func _build_hollow(i: int) -> void:
	var a := _angle(i)
	var d := _dir(a)
	var r: float = trunk_r.call(HOLLOW_Y) if trunk_r.is_valid() else 4.1
	var h := Node3D.new()
	h.name = "Hollow%d" % i
	h.position = d * (r + 0.25) + Vector3(0, HOLLOW_Y, 0)
	h.rotation.y = atan2(d.x, d.z)
	add_child(h)
	h.set_meta("shake", 0.0)
	h.set_meta("pulse", 0.0)
	var is_heart := i == HEART
	# a swollen lip of bark round a deep cup, the tears pooled inside
	var bark := CK.mat("bark", Color(0.24, 0.2, 0.14))
	var size := 0.75 + float(CAPS[i]) / 15.0 * 0.55
	var knot := ML.mesh_instance(ML.lumpy_blob(1.0, 4500 + i, 0.16, 8, 14, 1.0), bark)
	knot.scale = Vector3(1.2, 0.9, 0.55) * size
	knot.position = Vector3(0, -0.1, -0.5)
	h.add_child(knot)
	var rim_mat := StandardMaterial3D.new()
	rim_mat.albedo_color = Color(0.26, 0.21, 0.15)
	rim_mat.emission_enabled = true
	rim_mat.emission = HEART_COL if is_heart else TEAR
	rim_mat.emission_energy_multiplier = 0.25
	var rim := ML.mesh_instance(ML.torus(0.62 * size, 0.9 * size), rim_mat)
	rim.rotation.x = PI * 0.5
	rim.scale = Vector3(1.0, 1.0, 0.72)
	h.add_child(rim)
	_rims.append(rim_mat)
	var cup := ML.mesh_instance(ML.sphere(0.66 * size, 14, 10), ML.std(Color(0.02, 0.015, 0.01), 1.0))
	cup.scale = Vector3(1.0, 0.75, 0.35)
	h.add_child(cup)
	# the tears themselves: a glowing orb in the socket, as full as the hollow
	var pool_mat := ML.emissive(HEART_COL if is_heart else TEAR, 1.8, false)
	var pool := ML.mesh_instance(ML.sphere(0.5 * size, 14, 10), pool_mat, false)
	pool.position = Vector3(0, 0.0, 0.3)
	pool.set_meta("y", 0.0)
	h.add_child(pool)
	_pools.append(pool)
	var glow := OmniLight3D.new()
	glow.omni_range = 3.5
	glow.shadow_enabled = false
	glow.light_color = TEAR
	glow.light_energy = 0.7
	glow.position = Vector3(0, 0.5, 1.0)
	h.add_child(glow)
	# the measure: a column of tear-beads up the bark beside the hollow, one
	# for each tear it can hold, and its name and count below
	var mats: Array[StandardMaterial3D] = []
	var cap: int = CAPS[i]
	for k in cap:
		var bm := StandardMaterial3D.new()
		bm.emission_enabled = true
		var bead := ML.mesh_instance(ML.sphere(0.075, 8, 6), bm, false)
		bead.position = Vector3(1.05 * size + 0.15, -0.75 + k * 0.15, 0.12)
		h.add_child(bead)
		mats.append(bm)
	_beads.append(mats)
	var lab := Label3D.new()
	lab.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lab.font_size = 56
	lab.outline_size = 12
	lab.pixel_size = 0.006
	lab.modulate = Color(1, 0.95, 0.85)
	lab.no_depth_test = false
	lab.position = Vector3(0, -1.05 * size - 0.15, 0.4)
	h.add_child(lab)
	_counts.append(lab)
	# what notes aim at
	var target := HollowTarget.new()
	target.lament = self
	target.index = i
	target.position = Vector3(0, 0.1, 0.6)
	h.add_child(target)
	_hollows.append(h)


func _build_stone() -> void:
	# the mourning stone, in the water off the arch: it shows every hollow
	var d := _dir(front_angle)
	var c := d * (WALK_OUT + 2.6)
	var stone := SP.part(self, ML.cylinder(1.5, 1.7, 1.2, 18), SP.stone(0.5, 0.0), Transform3D(Basis(), c + Vector3(0, 0.25, 0)))
	stone.name = "MourningStone"
	SP.cyl_body(self, 1.7, 1.2, c + Vector3(0, 0.25, 0))
	_stone_label = Label3D.new()
	_stone_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_stone_label.font_size = 40
	_stone_label.outline_size = 10
	_stone_label.pixel_size = 0.004
	_stone_label.modulate = Color(0.85, 0.93, 1.0)
	_stone_label.position = c + Vector3(0, 1.75, 0)
	# hidden when the camera is right on top of it (it would fill the screen)
	_stone_label.visibility_range_begin = 3.0
	add_child(_stone_label)
	var target := StoneTarget.new()
	target.lament = self
	target.position = c + Vector3(0, 1.2, 0)
	add_child(target)
	# the riddle, carved on a post at the arch
	# (on the far side of the arch from Grief, so it doesn't block your aim)
	var post := d * (WALK_OUT - 0.6) + _dir(front_angle - PI * 0.5) * 1.9 + Vector3(0, WALK_Y, 0)
	SP.signpost(get_parent(), global_transform * post, front_angle - PI * 0.5, "THE TITAN'S TEARS\nFour hollows: Grief 15, Longing 14, Heart 8, Regret 7.\nB at a hollow draws from it; D at another pours into it,\nuntil the first is empty or the second is full.\nLeave exactly 4 tears in the Heart. It sobs after 16 pours.\nSing to the stone in the water to start again.")


# ---------------------------------------------------------------- showing it

func _set_levels(s: Array) -> void:
	level.clear()
	for x in s:
		level.append(int(x))
	_show()


func _show() -> void:
	var lines := ""
	for i in CAPS.size():
		var cap: int = CAPS[i]
		var lv := level[i]
		var mats: Array = _beads[i]
		var col := HEART_COL if i == HEART else TEAR
		for k in cap:
			var bm := mats[k] as StandardMaterial3D
			var full := k < lv
			bm.albedo_color = col if full else Color(0.12, 0.12, 0.14)
			bm.emission = col if full else Color(0.2, 0.22, 0.3)
			bm.emission_energy_multiplier = 1.8 if full else 0.15
		var pool := _pools[i]
		pool.visible = lv > 0
		pool.scale = Vector3(1.0, 0.85, 0.55) * (0.3 + 0.7 * float(lv) / cap)
		var picked := i == source
		_rims[i].emission = DRAW if picked else (HEART_COL if i == HEART else TEAR)
		_rims[i].emission_energy_multiplier = 2.4 if picked else 0.25
		_counts[i].text = "%s\n%d / %d" % [NAMES[i], lv, cap]
		_counts[i].modulate = DRAW if picked else Color(1, 0.95, 0.85)
		lines += "%s %d/%d%s\n" % [NAMES[i], lv, cap, "  <" if picked else ""]
	if done:
		lines += "The Titan is quiet."
	else:
		lines += "Pours left: %d" % (POURS - pours)
	_stone_label.text = lines


## A ball of tears running round the trunk from one hollow to another.
func _stream(from: int, to: int) -> void:
	var ball := ML.mesh_instance(ML.sphere(0.22, 10, 8), ML.emissive(TEAR, 3.0, false), false)
	add_child(ball)
	var a0 := _angle(from)
	var a1 := _angle(to)
	var span := wrapf(a1 - a0, -PI, PI)
	var r: float = (float(trunk_r.call(HOLLOW_Y)) if trunk_r.is_valid() else 4.1) + 1.0
	var tw := create_tween()
	tw.tween_method(func(t: float) -> void:
		var a := a0 + span * t
		ball.position = _dir(a) * r + Vector3(0, HOLLOW_Y + 0.6 + sin(t * PI) * 1.2, 0)
		, 0.0, 1.0, 0.7)
	tw.tween_callback(func() -> void:
		FX.sparkle_burst(get_parent(), ball.global_position, TEAR, 14, 2.0, 0.16)
		ball.queue_free())


func _process(delta: float) -> void:
	_hold = maxf(_hold - delta, 0.0)
	_hint_cd = maxf(_hint_cd - delta, 0.0)
	var t := Time.get_ticks_msec() * 0.001
	for i in _hollows.size():
		var h := _hollows[i]
		var sh: float = h.get_meta("shake")
		var pu: float = h.get_meta("pulse")
		if sh > 0.0:
			sh = maxf(sh - delta, 0.0)
			h.set_meta("shake", sh)
		if pu > 0.0:
			pu = maxf(pu - delta * 2.0, 0.0)
			h.set_meta("pulse", pu)
		_pools[i].position.x = sin(t * 40.0) * 0.05 * sh
		_pools[i].position.y = float(_pools[i].get_meta("y")) + 0.03 * sin(t * 2.0 + i) + 0.1 * pu
	if not done and not _greeted and _player != null and is_instance_valid(_player):
		var dp := _player.global_position - global_position
		if Vector2(dp.x, dp.z).length() < WALK_OUT + 0.5 and dp.y > WALK_Y - 0.6:
			_greeted = true
			GameState.show_message("Four hollows in the Titan's bark hold its tears.\nRead the post by the arch: the stone in the water keeps count.", 5.0)


## Quiets the Titan at once (debug).
func debug_solve() -> void:
	_set_levels([11, 0, GOAL, 0])
	_quiet()


## The shortest answer, for the self-test.
func debug_check() -> String:
	return "tears: shortest %d pours, allowed %d" % [shortest(), POURS]


## Sings into one hollow (debug / self-test).
func debug_sing(i: int, note: int) -> void:
	_sing(i, note)


## What notes aim at and land on: a sphere in front of each hollow.
class HollowTarget extends Area3D:
	var lament: Node
	var index := 0
	var _bowed := 0.0
	var _fired := false

	func _ready() -> void:
		add_to_group("note_target")
		add_to_group("violin_target")
		collision_layer = 8
		collision_mask = 0
		monitoring = false
		var cs := CollisionShape3D.new()
		var sp := SphereShape3D.new()
		sp.radius = 1.1
		cs.shape = sp
		add_child(cs)

	func get_target_point() -> Vector3:
		return global_position

	func on_note_hit(n: int, _pos: Vector3) -> void:
		lament.call("_sing", index, n)

	func on_violin(n: int, delta: float, _pos: Vector3) -> void:
		if _fired:
			return
		_bowed += delta
		if _bowed >= 0.35:
			_fired = true
			lament.call("_sing", index, n)

	func on_violin_end() -> void:
		_bowed = 0.0
		_fired = false


## The mourning stone: any note sung to it starts the tears over.
class StoneTarget extends Area3D:
	var lament: Node

	func _ready() -> void:
		add_to_group("note_target")
		collision_layer = 8
		collision_mask = 0
		monitoring = false
		var cs := CollisionShape3D.new()
		var sp := SphereShape3D.new()
		sp.radius = 1.4
		cs.shape = sp
		add_child(cs)

	func get_target_point() -> Vector3:
		return global_position

	func on_note_hit(_n: int, _pos: Vector3) -> void:
		lament.call("restart")
