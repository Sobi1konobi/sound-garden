extends Node3D
## The Giant's Chimes (the Bones' Heartbloom). Five vertebrae hang on old
## sinew from the giant's spine and swing in the wind off the bog, each at
## its own pace (the longer the sinew, the slower the swing). A glowing ring
## in the mud below each one marks where it hangs straight down.
##
## Bow a chime with the violin and time slows around it; let the beam go and
## the chime holds still exactly where it is. Held straight down, it rings
## true (gold) and stays still for a good while; held crooked, it rings sour
## (red) and shakes loose after a moment. Get all five ringing true at once
## and the giant's heart blooms on top of its spine.
##
## Set `pivots` (local points on the spine) and `ground` (the mud height under
## each) before adding it. Emits `solved`.

signal solved

const ML := preload("res://scripts/world/mesh_lib.gd")
const FX := preload("res://scripts/gameplay/fx.gd")
const CK := preload("res://scripts/gameplay/creature_kit.gd")
const SP := preload("res://scripts/world/swamp_props.gd")

const AMP := 0.3                 # how far they swing (radians), along the spine
const SLOW := 0.3                # time runs this fast for a bowed chime
const TRUE_TOL := 0.06           # how near straight down counts as true
const MIN_BOW := 0.3             # seconds of beam before letting go holds it
const STILL_TIME := 14.0
const SOUR_TIME := 1.0
const TRUE_COL := Color(1.0, 0.82, 0.4)
const SOUR_COL := Color(1.0, 0.3, 0.25)
const IDLE_COL := Color(0.75, 0.85, 1.0)
const CLEARANCE := 1.6           # how high the chimes hang over the mud

var pivots: Array[Vector3] = []
## the spine's heading: the chimes swing along it
var yaw := 0.0
var ground: Array[float] = []
var done := false
var _chimes: Array = []          # per chime: a Dictionary of its state
var _hint_cd := 0.0
var _greeted := false
var _player: Node3D


func _ready() -> void:
	add_to_group("bone_chimes")
	_player = get_tree().get_first_node_in_group("player") as Node3D
	for i in pivots.size():
		_build_chime(i)


func _build_chime(i: int) -> void:
	var pivot := pivots[i]
	var length := maxf(pivot.y - (ground[i] + CLEARANCE), 2.0)
	var arm := Node3D.new()
	arm.name = "Chime%d" % i
	arm.position = pivot
	arm.rotation.y = yaw
	add_child(arm)
	# the sinew and the vertebra on it
	var sinew := ML.mesh_instance(ML.cylinder(0.035, 0.045, length, 6), CK.mat("velvet", Color(0.42, 0.28, 0.22)), false)
	sinew.position = Vector3(0, -length * 0.5, 0)
	arm.add_child(sinew)
	var bob := Node3D.new()
	bob.position = Vector3(0, -length, 0)
	arm.add_child(bob)
	var bm := SP.bone()
	var body := ML.mesh_instance(CK.ellipsoid(0.55, 0.42, 0.5, 8, 14), bm)
	bob.add_child(body)
	for side: float in [-1.0, 1.0]:
		var wing := ML.mesh_instance(CK.ellipsoid(0.42, 0.12, 0.16, 6, 10), bm)
		wing.position = Vector3(side * 0.6, 0.05, 0)
		wing.rotation.z = side * -0.3
		bob.add_child(wing)
	var spike := ML.mesh_instance(CK.ellipsoid(0.12, 0.45, 0.14, 6, 10), bm)
	spike.position = Vector3(0, -0.6, 0)
	bob.add_child(spike)
	# its glow: pale while it swings, gold when true, red when sour
	var gm := ML.emissive(IDLE_COL, 0.6, true)
	gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gm.albedo_color.a = 0.25
	var halo := ML.mesh_instance(ML.sphere(0.75, 12, 8), gm, false)
	bob.add_child(halo)
	var light := OmniLight3D.new()
	light.omni_range = 3.5
	light.light_energy = 0.3
	light.light_color = IDLE_COL
	light.shadow_enabled = false
	bob.add_child(light)
	# what the beam aims at
	var target := ChimeTarget.new()
	target.chimes = self
	target.index = i
	bob.add_child(target)
	# the ring in the mud below, where straight down is
	var ring_mat := ML.emissive(IDLE_COL, 2.2, true)
	var ring := ML.mesh_instance(ML.torus(0.5, 0.78), ring_mat, false)
	ring.position = Vector3(pivot.x, ground[i] + 0.06, pivot.z)
	add_child(ring)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7700 + i
	_chimes.append({
		"arm": arm, "bob": bob, "gm": gm, "light": light, "ring": ring_mat,
		"omega": sqrt(9.8 / length), "phase": rng.randf() * TAU, "theta": 0.0,
		"bow": 0.0, "bowing": false, "still": 0.0, "true": false,
		"pending": false, "pend_t": 0.0, "rel_theta": 0.0,
	})


## The violin's beam rests on a chime: time slows around it.
func bow(i: int, delta: float) -> void:
	if done:
		return
	var c: Dictionary = _chimes[i]
	if float(c["still"]) > 0.0:
		return
	c["bowing"] = true
	c["pending"] = false
	c["bow"] = float(c["bow"]) + delta


## The beam leaves a chime. A flicker (the beam skipping off for a frame as
## it swings behind a rib) shouldn't count, so it only holds once the beam has
## stayed off a moment, and then exactly where it was let go.
func release(i: int) -> void:
	if done:
		return
	var c: Dictionary = _chimes[i]
	if bool(c["pending"]):
		return
	c["pending"] = true
	c["pend_t"] = 0.0
	c["rel_theta"] = c["theta"]


func _commit(i: int) -> void:
	var c: Dictionary = _chimes[i]
	var bowed := float(c["bow"])
	c["bow"] = 0.0
	if bowed < MIN_BOW or float(c["still"]) > 0.0:
		return
	var theta := float(c["rel_theta"])
	c["theta"] = theta
	var bob := c["bob"] as Node3D
	if absf(theta) < TRUE_TOL:
		c["true"] = true
		c["still"] = STILL_TIME
		Audio.play_at("freeze", bob.global_position, -2.0, 0.8 + i * 0.08)
		FX.sparkle_burst(get_parent(), bob.global_position, TRUE_COL, 18, 2.0, 0.16)
		_check()
	else:
		c["true"] = false
		c["still"] = SOUR_TIME
		Audio.play_at("echo_fail", bob.global_position, -6.0, 0.6)
		FX.burst(get_parent(), bob.global_position, SOUR_COL, 8, 2.0)
		if _hint_cd <= 0.0:
			_hint_cd = 6.0
			GameState.show_message("It rings sour: crooked. Let the beam go just as it hangs\nstraight over its ring in the mud.", 3.5)


func _check() -> void:
	for c in _chimes:
		if not bool(c["true"]) or float(c["still"]) <= 0.0:
			return
	_finish()


func _finish() -> void:
	done = true
	Audio.play("restore", -6.0, 1.2)
	for c in _chimes:
		c["true"] = true
		c["still"] = 1.0
		c["theta"] = 0.0
		FX.flash(get_parent(), (c["bob"] as Node3D).global_position, TRUE_COL, 2.0, 0.5, 2.2)
	_show_all()
	get_tree().create_timer(1.2, false).timeout.connect(func() -> void:
		solved.emit())


## All five hang still and true for good (debug, or after the heart is won).
func settle() -> void:
	done = true
	for c in _chimes:
		c["true"] = true
		c["still"] = 1.0
		c["theta"] = 0.0
	_show_all()


func debug_solve() -> void:
	if not done:
		_finish()


func _show_all() -> void:
	for c in _chimes:
		_show(c)


func _show(c: Dictionary) -> void:
	var arm := c["arm"] as Node3D
	arm.rotation = Vector3(float(c["theta"]), yaw, 0)
	var still := float(c["still"])
	var col := IDLE_COL
	var energy := 0.6
	if done or (still > 0.0 and bool(c["true"])):
		col = TRUE_COL
		energy = 2.4
		# blinks as its stillness runs out
		if not done and still < 3.0 and fmod(still, 0.5) < 0.25:
			energy = 0.8
	elif still > 0.0:
		col = SOUR_COL
		energy = 2.0
	elif bool(c["bowing"]):
		col = Color(1.0, 0.7, 0.85)
		energy = 1.4
	var gm := c["gm"] as StandardMaterial3D
	gm.emission = col
	gm.emission_energy_multiplier = energy
	gm.albedo_color = Color(col.r, col.g, col.b, 0.25)
	var light := c["light"] as OmniLight3D
	light.light_color = col
	light.light_energy = energy * 0.5
	var rm := c["ring"] as StandardMaterial3D
	rm.emission = TRUE_COL if (done or (still > 0.0 and bool(c["true"]))) else IDLE_COL


func _physics_process(delta: float) -> void:
	_hint_cd = maxf(_hint_cd - delta, 0.0)
	for ci in _chimes.size():
		if done:
			break
		var c: Dictionary = _chimes[ci]
		if bool(c["pending"]):
			c["pend_t"] = float(c["pend_t"]) + delta
			if bool(c["bowing"]):
				c["pending"] = false
			elif float(c["pend_t"]) > 0.15:
				c["pending"] = false
				_commit(ci)
		var still := float(c["still"])
		if still > 0.0:
			still = maxf(still - delta, 0.0)
			c["still"] = still
			if still <= 0.0:
				c["true"] = false
		else:
			var rate := SLOW if (bool(c["bowing"]) or bool(c["pending"])) else 1.0
			c["phase"] = float(c["phase"]) + float(c["omega"]) * delta * rate
			c["theta"] = AMP * sin(float(c["phase"]))
		_show(c)
		# the beam marks it again each frame it's still on it
		c["bowing"] = false
	if not done and not _greeted and _player != null and is_instance_valid(_player):
		var d := _player.global_position - global_position
		if Vector2(d.x, d.z).length() < 16.0:
			_greeted = true
			GameState.show_message("Bones hang from the giant's spine on old sinew, swinging.\nThe post by the skull tells how to still them.", 5.0)


## What the violin's beam aims at: the hanging vertebra.
class ChimeTarget extends Area3D:
	var chimes: Node
	var index := 0

	func _ready() -> void:
		add_to_group("violin_target")
		collision_layer = 8
		collision_mask = 0
		monitoring = false
		var cs := CollisionShape3D.new()
		var sp := SphereShape3D.new()
		sp.radius = 0.8
		cs.shape = sp
		add_child(cs)

	func get_target_point() -> Vector3:
		return global_position

	func on_violin(_n: int, delta: float, _pos: Vector3) -> void:
		chimes.call("bow", index, delta)

	func on_violin_end() -> void:
		chimes.call("release", index)
