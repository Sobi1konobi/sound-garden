extends CharacterBody3D
## The Traveler: third-person movement, the flute, the harp and the
## violin, the wind platform, and riding the Highlands' winds and songbirds.

signal died
signal prompt_changed(text: String)
signal selected_note_changed(index: int)
signal wind_ready_changed(available: bool)
signal carry_finished

const Model := preload("res://scripts/player/character_model.gd")
const Projectile := preload("res://scripts/gameplay/note_projectile.gd")
const Combo := preload("res://scripts/gameplay/combo.gd")
## Enemies this close (metres) are engaged: your notes go to their combo.
const COMBO_RANGE := 17.0
## An engaged enemy stays engaged until it is this far away.
const COMBO_KEEP := 23.0
const WindPlatform := preload("res://scripts/gameplay/wind_platform.gd")
const FX := preload("res://scripts/gameplay/fx.gd")
const ViolinBeam := preload("res://scripts/gameplay/violin_beam.gd")
const ML := preload("res://scripts/world/mesh_lib.gd")
const ChordFX := preload("res://scripts/gameplay/empowered_chord.gd")
const CHORD_WAIT := 0.75      # after the last note, the chord rings out
const CHORD_TIMEOUT := 5.0

const WALK_SPEED := 5.0
const SPRINT_SPEED := 8.0
const ACCEL := 16.0
const AIR_ACCEL := 6.0
const GRAVITY := 20.0
const JUMP_VELOCITY := 8.2
const DOUBLE_JUMP_VELOCITY := 7.6
const DASH_SPEED := 19.0
const DASH_TIME := 0.18
const DASH_COOLDOWN := 0.7
const HARP_RADIUS := 11.0
const SWEEP_RADIUS := 16.0
const SWEEP_COOLDOWN := 1.1
# the violin: a sustained beam while the bow moves, and a fog shield
const VIOLIN_RANGE := 34.0
const BOW_DRAIN := 0.15        # per second of bowing (about 6.5 s of bow)
const SHIELD_DRAIN := 0.17     # per second the shield is up
const SHIELD_HIT_COST := 0.3   # bow spent when the shield stops a blow
const BOW_REGEN := 0.3

var control_enabled := false
var selected_note := 0
var checkpoint := Vector3.ZERO
## Set by the region: water level, the height that counts as a fall,
## whether falling costs Harmony, and what the rescue message says.
var water_y := 0.0
var fall_y := -30.0
var fall_damage := false
var rescue_text := "The water carries you back to solid ground."
## Under the sea (set by the region): floaty, slow-sinking movement, and
## jumps in mid-water become swim strokes.
var underwater := false
const SWIM_STROKES := 3
const SWIM_STROKE_VELOCITY := 5.4
var _bubble_t := 0.0

var model: Node3D
var camera: Camera3D
var _cam_yaw: Node3D
var _cam_pitch: Node3D
var _spring: SpringArm3D
var _yaw := 0.0
var _pitch := -0.16
var _base_fov := 70.0

var _coyote := 0.0
var _jump_buffer := 0.0
var _wind_charges := 1
# aiming: holding right click eases the camera in over the shoulder
var _aim := 0.0
var _aim_linger := 0.0
## The note target under the crosshair (what a note will curve toward), or null.
var aim_target: Node3D = null
## The enemy whose combo your notes are playing (or null).
var combo_target: Node3D = null
## The enemy locked with Tab: your notes go to it while it's in reach.
var tab_target: Node3D = null
const TAB_RANGE := 34.0
var _tab_marker: Node3D
var _tab_arrow: Label3D
var _tab_ring: MeshInstance3D
var _tab_t := 0.0
## The Empowered Chord being gathered (the HUD shows these).
var chord_on := false
## Holding right click zooms in over the shoulder (read each frame).
var zoom_on := false
var chord_notes: Array[int] = []
var _chord_t := 0.0
var _chord_last := 0.0
var _wind_ready := true
var _play_cd := 0.0
var _play_pose := 0.0
var _invuln := 0.0
var _last_safe := Vector3.ZERO
var _safe_timer := 0.0
var _on_wind := false
var _air_jumps := 1
var _air_dashes := 1
var _dash_t := 0.0
var _dash_cd := 0.0
var _dash_dir := Vector3.FORWARD
var _spin := 0.0
var _debug_walk := 0   # J: 0 off, 1 walk, 2 run (sideways, for checking animations)
var _trail_t := 0.0
var _prompt_target = null
var _prompt_text := ""
var _prompt_timer := 0.0
var _unsafe_ground := false
var _sweep_cd := 0.0
# the Tide Trumpet's fanfare: a blast that throws creatures back
const FANFARE_COOLDOWN := 5.0
const FANFARE_RANGE := 10.0
var fanfare_cd := 0.0
var _flow := Vector3.ZERO
var _flow_t := 0.0
var _push_t := 0.0
var _carry_pts: Array[Vector3] = []
var _carry_t := -1.0
var _carry_dur := 1.0
var _carry_restore := false
## The violin's bow: drains while bowing or shielding, recovers at rest.
var bow := 1.0
var shielded := false
var _bow_note := -1
var _bow_tap := 0.0
var _bow_rest := 0.0
var _bow_wait := 0.0
var _bow_target: Node = null
var _beam: Node3D
var _vplayer: AudioStreamPlayer
var _vtween: Tween
var _shield: MeshInstance3D
var _shield_mat: ShaderMaterial
var _shield_hit := 0.0
var _tired_msg := 0.0
var _slow_t := 0.0
var _slow_k := 1.0

# ---- playing technique (Settings > Playing): fingerings, tuning a held
# wind note with the mouse, bowing the violin and flicking the harp
## A flute / trumpet note is being held and tuned (the HUD draws the gauge).
var tuning := false
## Semitones the held note is off true pitch (+ sharp), and the in-tune zone.
var tune_off := 0.0
var tune_zone := 0.15
var tune_t := 0.0
var tune_note := -1
const BREATH_TIME := 2.6          # a held note cracks when the breath runs out
const TUNE_PER_PX := 0.006        # semitones per pixel of mouse (at sensitivity 0.25)
var _tune_base := 0.0
var _tune_wobble := 0.0
var _tune_src := ""
var _tune_player: AudioStreamPlayer
var _tune_ref: AudioStreamPlayer
var _tune_tw: Tween
var _tune_inst := ""              # the instrument the held note is tuned on
var _vbase := 1.0                 # the violin's in-tune pitch_scale for its note
var _holes := 0
var _holes_t := 0.0
## Violin bowing with the mouse: how hard the bow is moving (0..1) and where
## it is along its stroke (-1 frog .. 1 tip). At either end it has to turn.
var bow_energy := 0.0
var bow_stroke := 0.0
const STROKE_PX := 560.0
var _bow_px := 0.0
var _bow_landed := true
## Harp plucking with a flick: the note waiting for its flick, and time left.
var pluck_note := -1
var pluck_t := 0.0
var _flick_px := 0.0
const PLUCK_WINDOW := 0.7
const FLICK_PX := 55.0


func _ready() -> void:
	add_to_group("player")
	collision_layer = 2
	collision_mask = 1
	floor_max_angle = deg_to_rad(50.0)
	floor_snap_length = 0.5
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.34
	cap.height = 1.72
	cs.shape = cap
	cs.position = Vector3(0, 0.86, 0)
	add_child(cs)

	model = Model.new()
	add_child(model)

	_cam_yaw = Node3D.new()
	_cam_yaw.position = Vector3(0, 1.55, 0)
	add_child(_cam_yaw)
	_cam_pitch = Node3D.new()
	_cam_yaw.add_child(_cam_pitch)
	_spring = SpringArm3D.new()
	_spring.spring_length = 4.6
	_spring.margin = 0.25
	_spring.collision_mask = 1
	var sph := SphereShape3D.new()
	sph.radius = 0.25
	_spring.shape = sph
	_spring.position = Vector3(0.45, 0.1, 0)
	_spring.add_excluded_object(get_rid())
	_cam_pitch.add_child(_spring)
	camera = Camera3D.new()
	camera.near = 0.05
	camera.far = 1500.0
	_spring.add_child(camera)

	add_child(_build_motes())

	_beam = ViolinBeam.new()
	add_child(_beam)
	_vplayer = AudioStreamPlayer.new()
	_vplayer.bus = "SFX"
	add_child(_vplayer)
	_tune_player = AudioStreamPlayer.new()
	_tune_player.bus = "SFX"
	add_child(_tune_player)
	_tune_ref = AudioStreamPlayer.new()
	_tune_ref.bus = "SFX"
	add_child(_tune_ref)
	_shield_mat = ML.shader_mat("res://shaders/shield_bubble.gdshader", {"strength": 0.0})
	_shield = ML.mesh_instance(ML.sphere(1.25, 32, 16), _shield_mat, false)
	_shield.position = Vector3(0, 0.95, 0)
	_shield.visible = false
	add_child(_shield)

	checkpoint = global_position
	_last_safe = global_position
	GameState.settings_changed.connect(_apply_settings)
	GameState.character_changed.connect(_on_character_changed)
	GameState.objectives_changed.connect(_sync_instrument)
	GameState.instrument_changed.connect(func(_w: String) -> void: _sync_instrument())
	_apply_settings()
	_sync_instrument.call_deferred()


func _build_motes() -> GPUParticles3D:
	# drifting sunlit dust and pollen around the traveler
	var p := GPUParticles3D.new()
	p.amount = 80
	p.lifetime = 6.0
	p.local_coords = false
	p.preprocess = 6.0
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(9, 4, 9)
	pm.direction = Vector3(0.3, 1, 0)
	pm.spread = 90.0
	pm.initial_velocity_min = 0.05
	pm.initial_velocity_max = 0.25
	pm.gravity = Vector3(0, 0.02, 0)
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.6
	pm.turbulence_influence_min = 0.02
	pm.turbulence_influence_max = 0.08
	pm.scale_min = 0.4
	pm.scale_max = 1.0
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.3, 0.7, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.8), Color(1, 1, 1, 0.8), Color(1, 1, 1, 0)])
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_ramp = gt
	p.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(0.06, 0.06)
	quad.material = FX.glow_quad_material(Color(1.0, 0.92, 0.7), 1.4)
	p.draw_pass_1 = quad
	p.position = Vector3(0, 2.5, 0)
	p.visibility_aabb = AABB(Vector3(-14, -8, -14), Vector3(28, 16, 28))
	return p


func _apply_settings() -> void:
	_base_fov = GameState.settings["fov"]
	if camera != null:
		camera.fov = _base_fov


func _on_character_changed() -> void:
	model.call("apply_appearance", GameState.character)
	_sync_instrument()


func _sync_instrument() -> void:
	if model != null:
		model.call("set_instruments", GameState.has_harp, GameState.instrument)
		model.call("set_violin", GameState.has_violin)
		if model.has_method("set_trumpet"):
			model.call("set_trumpet", GameState.has_trumpet)


func set_control(on: bool) -> void:
	control_enabled = on
	if on:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func get_camera() -> Camera3D:
	return camera


## Points the camera the same way the player faces, e.g. after respawning.
func set_view(yaw: float, pitch: float) -> void:
	_yaw = yaw
	_pitch = pitch
	_cam_yaw.rotation.y = _yaw
	_cam_pitch.rotation.x = _pitch


# ================================================================ input

func _unhandled_input(event: InputEvent) -> void:
	if not control_enabled:
		return
	var motion := event as InputEventMouseMotion
	if motion != null and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var sens: float = GameState.settings["mouse_sensitivity"] * 0.01
		var inv := -1.0 if GameState.settings["invert_y"] else 1.0
		# while a technique needs the mouse, that axis plays instead of looking
		var px_k: float = GameState.settings["mouse_sensitivity"] / 0.25
		var use_x := false
		var use_y := false
		if tuning:
			_tune_base -= motion.relative.y * TUNE_PER_PX * px_k * inv
			use_y = true
		if _stroking():
			_bow_motion(motion.relative.x * px_k)
			use_x = true
		elif pluck_note >= 0:
			_flick_px += absf(motion.relative.x) * px_k
			use_x = true
			if _flick_px >= FLICK_PX:
				_do_pluck(clampf(absf(motion.relative.x) * px_k / 45.0, 0.35, 1.0))
		if not use_x:
			_yaw -= motion.relative.x * sens
		if not use_y:
			_pitch = clampf(_pitch - motion.relative.y * sens * inv, -1.25, 0.6)
		return
	if _carry_t >= 0.0:
		return
	# letting go of a held wind note sounds it, if it's in tune
	if tuning and _tune_src != "" and event.is_action_released(_tune_src):
		_tune_end()
		return
	if event.is_action_pressed("empowered_chord"):
		_tune_cancel()
		_chord_key()
		return
	var sc: Array = GameState.scale()
	# with fingerings, 1-4 are finger holes: they choose the note, they don't play it
	if not GameState.fingering_mode():
		for k in 7:
			if event.is_action_pressed("note_%d" % (k + 1)):
				if chord_on:
					_chord_add(sc[k])
				else:
					_press_note(sc[k], "note_%d" % (k + 1), false)
				return
	# with the trumpet in hand, the mouse wheel moves its pitch instead
	var wheel := event as InputEventMouseButton
	if GameState.instrument == "trumpet" and wheel != null and wheel.pressed \
			and (wheel.button_index == MOUSE_BUTTON_WHEEL_UP or wheel.button_index == MOUSE_BUTTON_WHEEL_DOWN):
		_shift_pitch(1 if wheel.button_index == MOUSE_BUTTON_WHEEL_UP else -1)
		return
	if event.is_action_pressed("note_next"):
		_cycle_note(1)
	elif event.is_action_pressed("note_prev"):
		_cycle_note(-1)
	elif event.is_action_pressed("play_note"):
		# a gamepad plays the selected note; with fingerings the keyboard and
		# mouse play whatever the held holes finger
		var pad := event is InputEventJoypadButton
		var n := selected_note
		if GameState.fingering_mode() and not pad:
			n = GameState.fingered_note()
		if chord_on:
			if n >= 0:
				_chord_add(n)
			else:
				_no_fingering()
		else:
			_press_note(n, "play_note", pad)
	elif event.is_action_pressed("alt_play"):
		if GameState.instrument == "harp":
			_try_sweep()
		elif GameState.instrument == "violin":
			_toggle_shield()
		elif GameState.instrument == "trumpet":
			_try_fanfare()
		else:
			_try_wind()
	elif event.is_action_pressed("wind_platform"):
		_try_wind()
	elif event.is_action_pressed("switch_instrument"):
		_switch_instrument()
	elif event.is_action_pressed("target_enemy"):
		_cycle_target()
	elif event.is_action_pressed("interact"):
		_interact()
	elif event.is_action_pressed("dash"):
		_try_dash()


## Steps through the notes of the region's scale that have been found.
func _cycle_note(dir: int) -> void:
	var sc: Array = GameState.scale()
	var d := maxi(sc.find(selected_note), 0)
	for k in 7:
		d = posmod(d + dir, 7)
		if GameState.has_note(sc[d]):
			break
	selected_note = sc[d]
	selected_note_changed.emit(selected_note)


## Makes sure the selected note belongs to the current region's scale.
func reset_selected_note() -> void:
	selected_note = GameState.scale()[0]
	selected_note_changed.emit(selected_note)


## Moves the trumpet's pitch up or down a step (low / middle / high).
func _shift_pitch(dir: int) -> void:
	var before := GameState.trumpet_pitch
	GameState.set_trumpet_pitch(before + dir)
	if GameState.trumpet_pitch == before:
		Audio.play("pitch_tick", -14.0, 0.7)
		return
	Audio.play("pitch_tick", -6.0, 1.0 + 0.25 * GameState.trumpet_pitch)
	Audio.play_trumpet(selected_note, GameState.trumpet_pitch, -14.0)
	_play_pose = maxf(_play_pose, 0.25)


## The Tide Trumpet's Fanfare: a blazing blast in front of the traveler that
## throws creatures back and stuns them a moment, and bursts the gloom orbs
## and notes they've thrown.
func _try_fanfare() -> void:
	if not control_enabled:
		return
	if fanfare_cd > 0.0:
		Audio.play("echo_fail", -12.0, 1.4)
		return
	fanfare_cd = FANFARE_COOLDOWN
	_play_pose = 0.9
	Audio.play("fanfare", 0.0)
	var fwd := -camera.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var chest := global_position + Vector3(0, 1.3, 0)
	FX.shock_ring(get_parent(), chest + fwd * 1.2, Color(1.0, 0.7, 0.25), FANFARE_RANGE * 0.8, 0.45, fwd, 3.0)
	FX.shock_ring(get_parent(), chest + fwd * 0.6, Color(1.0, 0.3, 0.2), FANFARE_RANGE * 0.5, 0.35, fwd, 2.0)
	FX.sparkle_burst(get_parent(), chest + fwd * 1.5, Color(1.0, 0.8, 0.35), 40, 8.0, 0.18)
	for k in 6:
		FX.note_spray(get_parent(), chest + fwd * 1.2, Color(1.0, 0.75, 0.3), 1, 5.0, 0.3)
	for e in get_tree().get_nodes_in_group("enemy"):
		if not (e is Node3D) or not is_instance_valid(e):
			continue
		var off: Vector3 = (e as Node3D).global_position - global_position
		var flat := Vector2(off.x, off.z)
		if flat.length() > FANFARE_RANGE or flat.length() < 0.01:
			continue
		if Vector2(fwd.x, fwd.z).dot(flat.normalized()) < 0.35:
			continue
		if e.has_method("fanfare_hit"):
			e.call("fanfare_hit", global_position)
	# thrown things in the way burst
	for s in get_tree().get_nodes_in_group("note_target"):
		if s is Node3D and is_instance_valid(s) and s.has_method("is_hostile") and not s.is_in_group("enemy") and s.has_method("on_note_hit"):
			var off2: Vector3 = (s as Node3D).global_position - global_position
			if off2.length() < FANFARE_RANGE and fwd.dot(off2.normalized()) > 0.3:
				s.call("on_note_hit", -1, global_position)


func _switch_instrument() -> void:
	var owned := GameState.instruments()
	if owned.size() < 2:
		GameState.show_message("You only carry the flute. Somewhere in these lands another instrument waits.", 2.5)
		return
	var k := owned.find(GameState.instrument)
	GameState.set_instrument(owned[(k + 1) % owned.size()])
	Audio.play("switch_" + GameState.instrument, -3.0)
	_play_pose = 0.3
	if GameState.instrument != "violin":
		_end_bow()
		if shielded:
			_toggle_shield()


# ================================================================ movement

func _physics_process(delta: float) -> void:
	RenderingServer.global_shader_parameter_set("player_pos", global_position)
	_chord_step(delta)
	if _carry_t >= 0.0:
		_carry_step(delta)
		return
	# gamepad camera
	var jx := Input.get_joy_axis(0, JOY_AXIS_RIGHT_X)
	var jy := Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y)
	if control_enabled:
		if absf(jx) > 0.15:
			_yaw -= jx * delta * 2.6
		if absf(jy) > 0.15:
			_pitch = clampf(_pitch - jy * delta * 1.8, -1.25, 0.6)
	_cam_yaw.rotation.y = _yaw
	_cam_pitch.rotation.x = _pitch

	_play_cd = maxf(_play_cd - delta, 0.0)
	_play_pose = maxf(_play_pose - delta, 0.0)
	_invuln = maxf(_invuln - delta, 0.0)
	_coyote = maxf(_coyote - delta, 0.0)
	_jump_buffer = maxf(_jump_buffer - delta, 0.0)
	_dash_cd = maxf(_dash_cd - delta, 0.0)
	_sweep_cd = maxf(_sweep_cd - delta, 0.0)
	fanfare_cd = maxf(fanfare_cd - delta, 0.0)
	_flow_t = maxf(_flow_t - delta, 0.0)
	_push_t = maxf(_push_t - delta, 0.0)
	var in_flow := _flow_t > 0.0

	if not is_on_floor() and _dash_t <= 0.0 and not in_flow:
		if underwater:
			# the water holds you up: you drift down slowly, slower still
			# while you hold jump
			velocity.y -= GRAVITY * 0.36 * delta
			var sink := -2.6 if Input.is_action_pressed("jump") else -7.5
			velocity.y = maxf(velocity.y, sink)
		else:
			velocity.y -= GRAVITY * delta
			velocity.y = maxf(velocity.y, -40.0)

	var inp := Vector2.ZERO
	var sprinting := false
	if control_enabled:
		inp = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		sprinting = Input.is_action_pressed("sprint")
		if _debug_walk > 0 and inp == Vector2.ZERO:
			inp = Vector2(1, 0)
			sprinting = _debug_walk == 2
		if Input.is_action_just_pressed("jump"):
			_jump_buffer = 0.13
	var forward := Vector3(-sin(_yaw), 0, -cos(_yaw))
	var right := Vector3(cos(_yaw), 0, -sin(_yaw))
	var dir := right * inp.x - forward * inp.y
	if dir.length() > 1.0:
		dir = dir.normalized()
	var speed := SPRINT_SPEED if sprinting else WALK_SPEED
	if underwater:
		speed *= 0.92
	var wading := global_position.y < water_y + 0.1
	if wading:
		speed *= 0.6
	_slow_t = maxf(_slow_t - delta, 0.0)
	if _slow_t > 0.0:
		speed *= _slow_k
	else:
		_slow_k = 1.0
	speed *= lerpf(1.0, 0.72, _aim)
	var accel := ACCEL if is_on_floor() else AIR_ACCEL
	if _push_t > 0.0:
		accel *= 0.15   # a gust carries you; you can barely steer against it
	velocity.x = move_toward(velocity.x, dir.x * speed, accel * speed * delta * 0.25)
	velocity.z = move_toward(velocity.z, dir.z * speed, accel * speed * delta * 0.25)
	if in_flow:
		# riding a wind stream: carried along it, steering a little
		var want := _flow + dir * 3.0
		velocity = velocity.lerp(want, clampf(delta * 3.5, 0.0, 1.0))
		_air_jumps = 1
		_air_dashes = 1

	# dash: a short burst that ignores gravity
	if _dash_t > 0.0:
		_dash_t -= delta
		velocity.x = _dash_dir.x * DASH_SPEED
		velocity.z = _dash_dir.z * DASH_SPEED
		velocity.y = maxf(velocity.y, 0.0) * 0.5
		_trail_t -= delta
		if _trail_t <= 0.0:
			_trail_t = 0.03
			FX.burst(get_parent(), global_position + Vector3(0, 0.9, 0), Color(0.75, 1.0, 0.95), 4, 0.6, 0.18)
		if _dash_t <= 0.0:
			velocity.x = _dash_dir.x * speed
			velocity.z = _dash_dir.z * speed

	if is_on_floor():
		_coyote = 0.12
	if _jump_buffer > 0.0 and _coyote > 0.0:
		velocity.y = JUMP_VELOCITY * (0.72 if underwater else 1.0)
		_jump_buffer = 0.0
		_coyote = 0.0
		if underwater:
			FX.burst(get_parent(), global_position + Vector3(0, 0.2, 0), Color(0.8, 0.95, 1.0), 10, 1.6, 0.12)
	elif _jump_buffer > 0.0 and not is_on_floor() and _air_jumps > 0 and underwater:
		# a swim stroke: a kick upward in a cloud of bubbles
		_air_jumps -= 1
		_jump_buffer = 0.0
		_dash_t = 0.0
		velocity.y = maxf(velocity.y, SWIM_STROKE_VELOCITY)
		if _air_jumps == SWIM_STROKES - 1:
			model.call("start_flip")
		Audio.play("bubbles", -10.0, randf_range(0.9, 1.15))
		FX.burst(get_parent(), global_position + Vector3(0, 0.4, 0), Color(0.82, 0.97, 1.0), 18, 2.2, 0.14)
	elif _jump_buffer > 0.0 and not is_on_floor() and _air_jumps > 0:
		# double jump: a front flip and a puff of wind
		_air_jumps -= 1
		_jump_buffer = 0.0
		_dash_t = 0.0
		velocity.y = DOUBLE_JUMP_VELOCITY
		model.call("start_flip")
		Audio.play("double_jump", -3.0, randf_range(0.95, 1.08))
		FX.burst(get_parent(), global_position + Vector3(0, 0.1, 0), Color(0.85, 1.0, 0.95), 16, 2.5, 0.22)
	# releasing jump early gives a shorter hop
	if velocity.y > 0.0 and not Input.is_action_pressed("jump") and not is_on_floor():
		velocity.y -= GRAVITY * 0.9 * delta

	move_and_slide()

	var ground = _ground_collider() if is_on_floor() else null
	_on_wind = ground != null and ground.is_in_group("wind_platform")
	# puzzle ground (sinking stones, wilting buds): not a safe spot to be
	# rescued back to, and the wind doesn't gather there
	var puzzle_ground := ground != null and ground.is_in_group("puzzle_ground")
	_unsafe_ground = ground != null and (_on_wind or puzzle_ground or ground.is_in_group("unsafe_ground"))
	# the wind recharges only on real ground, never on a wind platform
	if is_on_floor() and not _on_wind and not puzzle_ground:
		_wind_charges = 1
	if is_on_floor():
		_air_jumps = SWIM_STROKES if underwater else 1
		_air_dashes = 1
	# a thin trail of bubbles from your mouth now and then
	if underwater:
		_bubble_t -= delta
		if _bubble_t <= 0.0:
			_bubble_t = randf_range(1.2, 2.6) if hvel_len() < 3.0 else randf_range(0.4, 0.8)
			FX.burst(get_parent(), global_position + Vector3(0, 1.6, 0), Color(0.85, 0.97, 1.0), 4, 0.6, 0.08)
	var wind_now := _wind_charges > 0
	if wind_now != _wind_ready:
		_wind_ready = wind_now
		wind_ready_changed.emit(wind_now)

	# facing (holding the play button keeps the instrument up, without zooming)
	var hvel := Vector3(velocity.x, 0, velocity.z)
	var holding_play := control_enabled and _carry_t < 0.0 and Input.is_action_pressed("play_note")
	if _dash_t > 0.0:
		model.rotation.y = atan2(-_dash_dir.x, -_dash_dir.z)
	elif _play_pose > 0.0 or _aim > 0.3 or holding_play:
		model.rotation.y = lerp_angle(model.rotation.y, _yaw, delta * 14.0)
	elif hvel.length() > 0.4:
		model.rotation.y = lerp_angle(model.rotation.y, atan2(-hvel.x, -hvel.z), delta * 11.0)
	if _spin > 0.0:
		var step := minf(_spin, delta * 2.6)
		_spin -= step
		model.rotation.y += step * TAU
	model.rotation.x = lerpf(model.rotation.x, -0.18 if _dash_t > 0.0 else 0.0, delta * 14.0)
	model.call("set_dashing", _dash_t > 0.0)
	model.call("animate", delta, hvel.length(), is_on_floor(), velocity.y, 1.0 if (_play_pose > 0.0 or _aim > 0.5 or holding_play) else 0.0)
	if model.get("stride_event") == true:
		Audio.play("thud", -26.0, randf_range(1.6, 2.0))

	# aiming: only while the zoom button (right click) is held does the
	# camera ease in over the shoulder; playing an instrument never does
	zoom_on = Input.is_action_pressed("aim_zoom")
	var aiming := control_enabled and _carry_t < 0.0 and zoom_on
	_aim_linger = maxf(_aim_linger - delta, 0.0)
	_aim = move_toward(_aim, 1.0 if aiming else 0.0, delta * (6.0 if aiming else 3.0))
	var ease_aim := _aim * _aim * (3.0 - 2.0 * _aim)
	# zoom in 20% less than before (was 4.6 -> 2.5)
	_spring.spring_length = lerpf(4.6, 2.92, ease_aim)
	_spring.position = Vector3(lerpf(0.45, 0.77, ease_aim), lerpf(0.1, 0.26, ease_aim), 0.0)
	aim_target = _find_aim_target(GameState.instrument == "violin") if control_enabled else null
	_update_combo_target()
	_update_tab_marker(delta)
	_technique_step(delta)
	_violin_step(delta)

	# camera: a little wider when sprinting, a little narrower when aiming
	var target_fov := _base_fov + (7.0 if sprinting and hvel.length() > 6.0 else 0.0) - 10.4 * ease_aim
	if _dash_t > 0.0:
		target_fov += 12.0
	camera.fov = lerpf(camera.fov, target_fov, delta * 6.0)

	# invulnerability blink
	model.visible = _invuln <= 0.0 or fmod(_invuln, 0.2) > 0.1

	# safety: remember solid ground; rescue from deep water or a fall
	if is_on_floor() and not _unsafe_ground and global_position.y > water_y + 0.3:
		_safe_timer += delta
		if _safe_timer > 0.4:
			_safe_timer = 0.0
			_last_safe = global_position
	if global_position.y < water_y - 1.1 or global_position.y < fall_y:
		_rescue()

	_prompt_timer -= delta
	if _prompt_timer <= 0.0:
		_prompt_timer = 0.15
		_update_prompt()


## What the traveler is standing on (or null).
func _ground_collider() -> Node:
	var from := global_position + Vector3(0, 0.3, 0)
	var q := PhysicsRayQueryParameters3D.create(from, from - Vector3(0, 0.7, 0), 1)
	q.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return null
	var c = hit["collider"]
	if c == null or not (c is Node):
		return null
	var n := c as Node
	# shapes often sit under a parent that carries the group
	if not n.is_in_group("wind_platform") and not n.is_in_group("unsafe_ground") and not n.is_in_group("puzzle_ground") and n.get_parent() != null:
		var par := n.get_parent()
		if par.is_in_group("wind_platform") or par.is_in_group("unsafe_ground") or par.is_in_group("puzzle_ground"):
			return par
	return n


func _rescue() -> void:
	global_position = _last_safe + Vector3(0, 0.4, 0)
	velocity = Vector3.ZERO
	_flow_t = 0.0
	_push_t = 0.0
	Audio.play("wind", -4.0, 0.8)
	if fall_damage and control_enabled:
		GameState.show_message(rescue_text, 2.5)
		_invuln = 0.0
		take_hit(global_position, false, true)
	else:
		GameState.show_message(rescue_text, 2.5)


func hvel_len() -> float:
	return Vector2(velocity.x, velocity.z).length()


func respawn_at(pos: Vector3) -> void:
	global_position = pos
	velocity = Vector3.ZERO
	_last_safe = pos
	_invuln = 2.0
	_flow_t = 0.0
	_push_t = 0.0


# ================================================================ forces from the world

## A shove (e.g. a Squall's gust). Steering is weak for a moment after.
func apply_push(v: Vector3) -> void:
	if _carry_t >= 0.0:
		return
	velocity += v
	_push_t = 0.6


## Called every physics frame while inside a wind stream.
func apply_flow(v: Vector3) -> void:
	if _carry_t >= 0.0:
		return
	if _flow_t <= 0.0:
		Audio.play("wind", -6.0, 1.3)
	_flow = v
	_flow_t = 0.12


func is_riding_wind() -> bool:
	return _flow_t > 0.0


## Flies the traveler along a smooth path (songbirds carrying them).
func carry_along(points: Array[Vector3], duration: float) -> void:
	if points.size() < 2:
		return
	_carry_pts = points
	_carry_t = 0.0
	_carry_dur = duration
	_carry_restore = control_enabled
	control_enabled = false
	velocity = Vector3.ZERO
	_flow_t = 0.0
	_push_t = 0.0


func is_carried() -> bool:
	return _carry_t >= 0.0


func _carry_step(delta: float) -> void:
	_cam_yaw.rotation.y = _yaw
	_cam_pitch.rotation.x = _pitch
	_carry_t += delta
	var k := clampf(_carry_t / _carry_dur, 0.0, 1.0)
	var e := k * k * (3.0 - 2.0 * k)
	var prev := global_position
	global_position = _catmull(_carry_pts, e)
	var mv := global_position - prev
	if Vector2(mv.x, mv.z).length() > 0.001:
		model.rotation.y = lerp_angle(model.rotation.y, atan2(-mv.x, -mv.z), delta * 6.0)
	model.call("animate", delta, 0.0, false, 0.0, 0.0)
	if k >= 1.0:
		_carry_t = -1.0
		velocity = Vector3.ZERO
		_last_safe = global_position
		control_enabled = _carry_restore
		carry_finished.emit()


func _catmull(pts: Array[Vector3], t: float) -> Vector3:
	var segs := pts.size() - 1
	var f := t * segs
	var i := clampi(int(f), 0, segs - 1)
	var u := f - i
	var p0 := pts[maxi(i - 1, 0)]
	var p1 := pts[i]
	var p2 := pts[i + 1]
	var p3 := pts[mini(i + 2, segs)]
	var u2 := u * u
	var u3 := u2 * u
	return 0.5 * ((2.0 * p1) + (-p0 + p2) * u + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * u2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * u3)


# ================================================================ the flute

func _try_play(i: int) -> void:
	if not control_enabled:
		return
	if not GameState.has_note(i):
		Audio.play("echo_fail", -10.0, 1.2)
		GameState.show_message("You haven't recovered the note %s yet." % GameState.NOTE_NAMES[i], 2.0)
		return
	if selected_note != i:
		selected_note = i
		selected_note_changed.emit(i)
	if _play_cd > 0.0 and GameState.instrument != "violin":
		return
	# puzzles and creatures that care about pitch read it while they hear this note
	var trumpet := GameState.instrument == "trumpet"
	GameState.played_on_trumpet = trumpet
	GameState.played_pitch = GameState.trumpet_pitch if trumpet else 0
	if GameState.instrument == "violin":
		if _violin_press(i):
			_combo_note(i)
		return
	if GameState.instrument == "harp":
		_harp_pluck(i)
		_combo_note(i)
		return
	var engaged := _combo_note(i)
	_play_cd = 0.16
	_play_pose = 0.55
	_aim_linger = 0.9
	if trumpet:
		Audio.play_trumpet(i, GameState.trumpet_pitch)
	else:
		Audio.play_note(i)

	# aim through the centre of the screen, starting past the player
	var fwd := -camera.global_basis.z
	var chest := global_position + Vector3(0, 1.45, 0)
	var start := camera.global_position + fwd * camera.global_position.distance_to(chest)
	var target := camera.global_position + fwd * 120.0
	var q := PhysicsRayQueryParameters3D.create(start, target, 1 | 4 | 8)
	q.collide_with_areas = true
	q.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		target = hit["position"]
	# the target under the crosshair (if any): the note flies to it and
	# curves after it if it moves
	var locked := _find_aim_target()
	if engaged and combo_target != null:
		locked = combo_target
	if locked != null:
		target = locked.call("get_target_point")
	var origin := chest + Vector3(fwd.x, 0, fwd.z).normalized() * 0.5 + Vector3(0, 0.1, 0)
	var dir := (target - origin).normalized()

	var p := Projectile.new()
	p.note = i
	p.pitch = GameState.played_pitch
	p.trumpet = trumpet
	p.direction = dir
	p.homing = locked
	# notes carry about 26 m; one sent to a puzzle further off reaches it
	if locked != null and not locked.is_in_group("combo_enemy"):
		p.max_range = maxf(26.0, origin.distance_to(target) + 3.0)
	get_parent().add_child(p)
	p.global_position = origin
	var ncol: Color = GameState.NOTE_COLORS[i]
	var tip: Vector3 = origin
	if GameState.instrument == "flute":
		tip = model.call("flute_tip_global")
	elif trumpet and model.has_method("trumpet_bell_global"):
		tip = model.call("trumpet_bell_global")
	if tip.distance_to(origin) > 1.2:
		tip = origin
	FX.note_cast(get_parent(), tip, dir, ncol)
	GameState.note_played.emit(i, global_position)
	GameState.played_on_trumpet = false
	GameState.played_pitch = 0


# ================================================================ the Empowered Chord

func _chord_key() -> void:
	if chord_on:
		if chord_notes.size() >= 3:
			_chord_release()
		else:
			_chord_cancel("The chord needs at least three notes.")
		return
	if not GameState.empower_full():
		GameState.show_message("Empowered Chord: %d / %d charged.\nCalm creatures to charge it." % [GameState.empower, GameState.EMPOWER_MAX], 2.5)
		Audio.play("echo_fail", -12.0, 1.3)
		return
	chord_on = true
	chord_notes.clear()
	_chord_t = 0.0
	_chord_last = 0.0
	Audio.play("harp_get", -8.0, 1.0)
	FX.flash(get_parent(), global_position + Vector3(0, 1.3, 0), ChordFX.GOLD, 1.6, 0.35, 1.8)


func _chord_add(i: int) -> void:
	if not GameState.has_note(i):
		Audio.play("echo_fail", -10.0, 1.2)
		return
	if chord_notes.has(i):
		return
	chord_notes.append(i)
	_chord_last = _chord_t
	_play_pose = 0.5
	Audio.play_harp(i, -5.0)
	var p := global_position + Vector3(0, 1.5 + chord_notes.size() * 0.14, 0)
	FX.sparkle_burst(get_parent(), p, ChordFX.GOLD, 10, 1.4, 0.12)
	FX.note_spray(get_parent(), p, ChordFX.GOLD, 1, 1.2, 0.26)
	if chord_notes.size() >= 5:
		_chord_release()


func _chord_step(delta: float) -> void:
	if not chord_on:
		return
	if not control_enabled:
		_chord_cancel("")
		return
	_chord_t += delta
	if chord_notes.size() >= 3 and _chord_t - _chord_last > CHORD_WAIT:
		_chord_release()
	elif _chord_t > CHORD_TIMEOUT:
		if chord_notes.size() >= 3:
			_chord_release()
		else:
			_chord_cancel("The chord faded. Play at least three notes.")


func _chord_cancel(msg: String) -> void:
	chord_on = false
	chord_notes.clear()
	if msg != "":
		GameState.show_message(msg, 2.5)


## The chord rings out: the staff unrolls ahead, and every hostile creature
## it reaches has its combo broken (a boss loses one round).
func _chord_release() -> void:
	chord_on = false
	var played := chord_notes.duplicate()
	chord_notes.clear()
	GameState.use_empower()
	var freqs := Audio.play_empowered_chord(played)
	_play_pose = 0.9
	_play_cd = 0.4
	var fwd := -camera.global_basis.z
	var flat := Vector3(fwd.x, 0, fwd.z)
	if flat.length_squared() < 0.01:
		flat = Vector3(-sin(model.rotation.y), 0, -cos(model.rotation.y))
	flat = flat.normalized()
	var chest := global_position + Vector3(0, 1.3, 0)
	var targets: Array = []
	for e in get_tree().get_nodes_in_group("combo_enemy"):
		if not _combo_ok(e):
			continue
		var tp: Vector3 = (e as Node3D).call("get_target_point") if e.has_method("get_target_point") else (e as Node3D).global_position
		var to := tp - chest
		var d := Vector2(to.x, to.z).length()
		if d > ChordFX.RANGE + 2.0:
			continue
		var dot := Vector3(to.x, 0, to.z).normalized().dot(flat) if d > 0.1 else 1.0
		if dot > 0.35 or d < 8.0:
			targets.append([e, clampf(d - 1.0, ChordFX.START, ChordFX.RANGE)])
	var fx := ChordFX.new()
	fx.voices = freqs.size()
	fx.targets = targets
	fx.on_reach = func(e: Node) -> void:
		var c := Combo.of(e)
		if c != null:
			c.call("chord_strike")
	get_parent().add_child(fx)
	fx.global_position = chest
	fx.look_at(chest + flat, Vector3.UP)
	GameState.played_on_trumpet = false
	GameState.played_pitch = 0
	GameState.note_played.emit(played[0], global_position)


# ================================================================ combos

func _combo_ok(e: Node) -> bool:
	if e == null or not is_instance_valid(e) or not e.is_inside_tree() or not e.is_in_group("combo_enemy"):
		return false
	if not (e as Node3D).is_visible_in_tree():
		return false
	if e.has_method("is_hostile") and not bool(e.call("is_hostile")):
		return false
	if e.has_method("combo_ready") and not bool(e.call("combo_ready")):
		return false
	var c := Combo.of(e)
	return c != null and not bool(c.get("finished"))


func _combo_dist(e: Node3D) -> float:
	var tp: Vector3 = e.call("get_target_point") if e.has_method("get_target_point") else e.global_position
	return tp.distance_to(global_position + Vector3(0, 1.2, 0))


## Picks the enemy your notes play to: the one under the crosshair, else the
## one you're already fighting, else the nearest hostile one in reach.
func _update_combo_target() -> void:
	if not control_enabled or not GameState.in_game:
		combo_target = null
		return
	# the enemy you've locked with Tab, while it's in reach
	if tab_target != null:
		if _combo_ok(tab_target) and _combo_dist(tab_target) < TAB_RANGE + 8.0:
			combo_target = tab_target
			return
		tab_target = null
	# only creatures close enough engage: the combo floats in as you approach
	if aim_target != null and _combo_ok(aim_target) \
			and _combo_dist(aim_target) < float(aim_target.get_meta("combo_range", COMBO_RANGE)) + 4.0:
		combo_target = aim_target
		return
	if combo_target != null and _combo_ok(combo_target) \
			and _combo_dist(combo_target) < float(combo_target.get_meta("combo_keep", COMBO_KEEP)):
		return
	var best: Node3D = null
	var best_d := INF
	for e in get_tree().get_nodes_in_group("combo_enemy"):
		if not _combo_ok(e):
			continue
		var d := _combo_dist(e as Node3D)
		if d < float(e.get_meta("combo_range", COMBO_RANGE)) and d < best_d:
			best_d = d
			best = e as Node3D
	combo_target = best


## Tab: locks onto the enemy most in front of you (and nearest); pressing
## again moves to the next one, round them all.
func _cycle_target() -> void:
	if not control_enabled:
		return
	var fwd := -global_basis.z
	if camera != null:
		fwd = -camera.global_basis.z
	var cands: Array = []
	for e in get_tree().get_nodes_in_group("combo_enemy"):
		if not _combo_ok(e):
			continue
		var d := _combo_dist(e as Node3D)
		if d > TAB_RANGE:
			continue
		var to := (e as Node3D).global_position - global_position
		var ang := absf(Vector2(fwd.x, fwd.z).angle_to(Vector2(to.x, to.z)))
		cands.append([e, ang * 12.0 + d])
	if cands.is_empty():
		tab_target = null
		GameState.show_message("No enemies in reach.", 1.2)
		return
	cands.sort_custom(func(a, b) -> bool: return float(a[1]) < float(b[1]))
	var i := 0
	if tab_target != null:
		for k in cands.size():
			if cands[k][0] == tab_target:
				i = (k + 1) % cands.size()
				break
	tab_target = cands[i][0]
	combo_target = tab_target
	_tab_t = 0.0
	Audio.play("click", -10.0, 1.3)


## The marker over the locked enemy: a pulsing arrow above it and a ring
## at its feet.
func _update_tab_marker(delta: float) -> void:
	if _tab_marker == null:
		_tab_marker = Node3D.new()
		_tab_marker.top_level = true
		add_child(_tab_marker)
		_tab_arrow = Label3D.new()
		_tab_arrow.text = "▼"
		_tab_arrow.font_size = 64
		_tab_arrow.pixel_size = 0.0012
		_tab_arrow.fixed_size = true
		_tab_arrow.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_tab_arrow.no_depth_test = true
		_tab_arrow.modulate = Color(1.0, 0.55, 0.4)
		_tab_arrow.outline_size = 10
		_tab_arrow.outline_modulate = Color(0.15, 0.02, 0.02, 0.9)
		_tab_marker.add_child(_tab_arrow)
		_tab_ring = MeshInstance3D.new()
		var t := TorusMesh.new()
		t.inner_radius = 0.9
		t.outer_radius = 1.0
		t.rings = 48
		t.ring_segments = 4
		_tab_ring.mesh = t
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color(1.0, 0.5, 0.35, 0.8)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.no_depth_test = true
		_tab_ring.material_override = m
		_tab_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_tab_ring.scale = Vector3(1, 0.15, 1)
		_tab_marker.add_child(_tab_ring)
	var t_ok := tab_target != null and is_instance_valid(tab_target)
	_tab_marker.visible = t_ok
	if not t_ok:
		return
	_tab_t += delta
	var tp: Vector3 = tab_target.call("get_target_point") if tab_target.has_method("get_target_point") else tab_target.global_position + Vector3(0, 1, 0)
	var size := 1.0
	var r = tab_target.get_meta("sep_radius", null)
	if r != null:
		size = float(r)
	_tab_marker.global_position = Vector3(tab_target.global_position.x, 0.0, tab_target.global_position.z)
	# just over the creature, below its floating combo
	_tab_arrow.global_position = tp + Vector3(0, 0.25 + size * 0.35 + sin(_tab_t * 5.0) * 0.08, 0)
	_tab_ring.global_position = Vector3(tab_target.global_position.x, tab_target.global_position.y + 0.08, tab_target.global_position.z)
	var pulse := 1.0 + sin(_tab_t * 4.0) * 0.06
	_tab_ring.scale = Vector3(size * 1.1 * pulse, 0.15, size * 1.1 * pulse)
	_tab_ring.rotation.y = _tab_t * 0.8


## Sends a played note to the engaged enemy's combo. Returns true if an
## enemy heard it (a note aimed at a puzzle under the crosshair goes there instead).
func _combo_note(i: int) -> bool:
	_update_combo_target()
	if combo_target == null:
		return false
	if tab_target == null and aim_target != null and aim_target != combo_target and not aim_target.is_in_group("combo_enemy"):
		return false
	var c := Combo.of(combo_target)
	if c == null:
		return false
	c.call("input", i)
	return true


## The note target nearest the centre of the screen, within a small circle
## around the crosshair (a little tighter when zoomed in to aim) and in sight.
func _find_aim_target(include_violin: bool = false) -> Node3D:
	if camera == null:
		return null
	var fwd := -camera.global_basis.z
	var cam := camera.global_position
	var best: Node3D = null
	var best_dot := cos(deg_to_rad(lerpf(10.0, 7.0, _aim)))
	var pool := get_tree().get_nodes_in_group("note_target")
	if include_violin:
		for v in get_tree().get_nodes_in_group("violin_target"):
			if not pool.has(v):
				pool.append(v)
	for t in pool:
		if not is_instance_valid(t) or not (t is Node3D) or not (t as Node3D).is_visible_in_tree():
			continue
		var tp: Vector3 = t.call("get_target_point")
		var to := tp - cam
		var dist := to.length()
		if dist < 1.5 or dist > (VIOLIN_RANGE + 6.0 if include_violin else 55.0):
			continue
		var dot := to.normalized().dot(fwd)
		if dot > best_dot:
			best_dot = dot
			best = t
	if best != null:
		# not through a wall or a hill
		var tp2: Vector3 = best.call("get_target_point")
		var q := PhysicsRayQueryParameters3D.create(cam, tp2, 1)
		q.exclude = [get_rid()]
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty() and (hit["position"] as Vector3).distance_to(tp2) > 1.2:
			var c = hit["collider"]
			if c != best and not (c is Node and ((c as Node).is_ancestor_of(best) or best.is_ancestor_of(c))):
				return null
	return best


## How far the camera has eased in to aim (0..1), for the crosshair.
func get_aim() -> float:
	return _aim


# ================================================================ the harp

## Plucks a note: a ring of sound washes out around the traveler and every
## harp-aware thing in reach hears it (anchor stones, sky lifts, wind harps,
## flying creatures...).
func _harp_pluck(i: int, strength: float = 1.0) -> void:
	_play_cd = 0.2
	_play_pose = 0.6
	Audio.play_harp(i, lerpf(-12.0, 0.0, strength))
	var col: Color = GameState.NOTE_COLORS[i]
	# just a faint ripple through the grass and a soft shimmer at the strings
	_harp_ring(col, HARP_RADIUS, 0.9)
	var chest := global_position + Vector3(0, 1.2, 0)
	var front := chest + Vector3(-sin(model.rotation.y), 0, -cos(model.rotation.y)) * 0.35
	FX.flash(get_parent(), front, col, 0.45, 0.4, 0.35)
	# the plucked string shivers out a few sparks, and a note floats up
	FX.sparkle_burst(get_parent(), front + Vector3(0, 0.15, 0), col, 10, 1.3, 0.11)
	FX.note_spray(get_parent(), front + Vector3(0, 0.25, 0), col, 2, 1.3, 0.24)
	# every harp-aware thing in reach hears it (enemies only hear combos)
	for t in get_tree().get_nodes_in_group("harp_target"):
		if not is_instance_valid(t) or t.is_in_group("enemy"):
			continue
		var reach: float = t.get_meta("harp_range", HARP_RADIUS)
		var tp: Vector3 = t.call("get_harp_point")
		if tp.distance_to(chest) > reach:
			continue
		t.call("on_harp", i, global_position, false)
	GameState.note_played.emit(i, global_position)
	GameState.harp_played.emit(i, global_position, false)


## A glissando: a sweep across every string. Reveals hidden cloud paths and
## rattles anything harp-aware nearby.
func _try_sweep() -> void:
	if not control_enabled or _sweep_cd > 0.0:
		return
	_sweep_cd = SWEEP_COOLDOWN
	_play_pose = 0.9
	Audio.play("gliss" if GameState.has_note(7) else "gliss_sour", 0.0)
	# two soft ripples, one after the other, like the strings ringing on
	_harp_ring(Color(1.0, 0.92, 0.7), SWEEP_RADIUS, 1.1)
	_harp_ring(Color(0.7, 0.95, 1.0), SWEEP_RADIUS * 0.7, 0.9)
	var chest := global_position + Vector3(0, 1.2, 0)
	FX.flash(get_parent(), chest, Color(1.0, 0.95, 0.85), 0.8, 0.5, 0.6)
	# a rainbow glissando: one note per string fans out around the traveler
	var sc: Array = GameState.scale()
	var fwd_a := model.rotation.y
	for k in sc.size():
		var n: int = int(sc[k])
		if not GameState.has_note(n):
			continue
		var ang := fwd_a + lerpf(-1.3, 1.3, float(k) / maxf(float(sc.size() - 1), 1.0))
		var at := chest + Vector3(-sin(ang), 0.1 + k * 0.05, -cos(ang)) * 0.9
		var ncol: Color = GameState.NOTE_COLORS[n]
		get_tree().create_timer(0.04 * k).timeout.connect(func() -> void:
			FX.note_spray(get_parent(), at, ncol, 1, 1.6, 0.26)
			FX.sparkle_burst(get_parent(), at, ncol, 5, 1.0, 0.1))
	for t in get_tree().get_nodes_in_group("harp_target"):
		if not is_instance_valid(t):
			continue
		var tp: Vector3 = t.call("get_harp_point")
		if tp.distance_to(chest) <= SWEEP_RADIUS:
			t.call("on_harp", -1, global_position, true)
	for c in get_tree().get_nodes_in_group("cloud_path"):
		c.call("reveal_from", global_position)
	GameState.harp_played.emit(-1, global_position, true)


func _harp_ring(col: Color, radius: float, time: float) -> void:
	# a single thin, faint ripple across the ground: enough to show the
	# harp's reach without drowning the scene in sparkles
	FX.sound_wave(get_parent(), global_position + Vector3(0, 0.1, 0), col, radius, time, 0, 0.9, 0.0)


func _try_dash() -> void:
	if not control_enabled or _dash_cd > 0.0 or _dash_t > 0.0:
		return
	if not is_on_floor():
		if _air_dashes <= 0:
			return
		_air_dashes -= 1
	var inp := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var forward := Vector3(-sin(_yaw), 0, -cos(_yaw))
	var right := Vector3(cos(_yaw), 0, -sin(_yaw))
	var d := right * inp.x - forward * inp.y
	if d.length() < 0.2:
		# no input: dash the way the traveler is facing
		d = Vector3(-sin(model.rotation.y), 0, -cos(model.rotation.y))
	_dash_dir = d.normalized()
	_dash_t = DASH_TIME
	_dash_cd = DASH_COOLDOWN
	_trail_t = 0.0
	Audio.play("dash", -1.0, randf_range(0.94, 1.06))


## Facing of the camera, for the minimap arrow.
func get_yaw() -> float:
	return _yaw


func _try_wind() -> void:
	if not control_enabled or is_on_floor() or _wind_charges <= 0:
		return
	# the heavy air over some of the swamp's deep waters won't hold the wind
	for z in get_tree().get_nodes_in_group("no_wind_zone"):
		var zn := z as Node3D
		var d := Vector2(global_position.x - zn.global_position.x, global_position.z - zn.global_position.z)
		if d.length() < float(zn.get_meta("radius", 0.0)):
			if _tired_msg <= 0.0:
				_tired_msg = 3.0
				GameState.show_message("The heavy marsh air here won't gather into wind.", 2.0)
			FX.smoke_puff(get_parent(), global_position, 0.5, Color(0.7, 0.8, 0.7), 6)
			return
	_wind_charges -= 1
	var w := WindPlatform.new()
	get_parent().add_child(w)
	w.global_position = global_position + Vector3(0, -0.04, 0)
	velocity.y = maxf(velocity.y, 1.6)   # a little lift as the wind gathers under you
	Audio.play("wind", 0.0, 1.1)


# ================================================================ damage

func take_hit(from_pos: Vector3, knockback: bool = true, ignore_shield: bool = false) -> void:
	if _invuln > 0.0 or not control_enabled:
		return
	if shielded and not ignore_shield:
		# the fog shield takes the blow, at the cost of some bow
		_invuln = 0.5
		bow = maxf(bow - SHIELD_HIT_COST, 0.0)
		_shield_hit = 1.0
		var hd := (from_pos - global_position)
		_shield_mat.set_shader_parameter("hit_dir", (hd.normalized() if hd.length() > 0.01 else Vector3.FORWARD))
		Audio.play("shield", -2.0, 1.2)
		FX.sparkle_burst(get_parent(), global_position + Vector3(0, 1.0, 0) + hd.normalized() * 1.1, Color(0.6, 1.0, 0.9), 16, 2.5, 0.16)
		if bow <= 0.0:
			_toggle_shield()
		return
	_invuln = 2.2
	GameState.damage(1)
	Audio.play("hurt", 0.0)
	if knockback:
		var away := global_position - from_pos
		away.y = 0.0
		velocity = away.normalized() * 7.0 + Vector3(0, 5.0, 0)
	if GameState.harmony <= 0:
		died.emit()


# ================================================================ interaction

func _update_prompt() -> void:
	var best = null
	var best_d := 3.6
	var text := ""
	if control_enabled:
		for n in get_tree().get_nodes_in_group("interactable"):
			var p: Vector3 = n.call("get_interact_point")
			var d := global_position.distance_to(p)
			if d < best_d:
				var t: String = n.call("get_prompt")
				if t != "":
					best = n
					best_d = d
					text = t
		for n in get_tree().get_nodes_in_group("readable"):
			var d := global_position.distance_to((n as Node3D).global_position)
			if d < minf(best_d, 2.8):
				best = n
				best_d = d
				text = n.get_meta("prompt", "Read")
	_prompt_target = best
	if text != _prompt_text:
		_prompt_text = text
		prompt_changed.emit(text)


func _interact() -> void:
	if _prompt_target == null or not is_instance_valid(_prompt_target):
		return
	if _prompt_target.has_meta("text"):
		GameState.show_message(_prompt_target.get_meta("text"), 6.0)
		Audio.play("click", -4.0)
	else:
		_prompt_target.call("interact")


# ================================================================ the violin

## Pressing a note with the violin: start the bow on it (left click holds
## it; a number key bows it for a moment), or change note mid-stroke,
## which is how melodies are held.
func _violin_press(i: int) -> bool:
	if _bow_rest > 0.0 or bow < 0.04:
		if _tired_msg <= 0.0:
			_tired_msg = 3.0
			GameState.show_message("Your bow arm is tired. Rest it a moment.", 1.8)
		return false
	_bow_tap = maxf(_bow_tap, 0.5)
	if i != _bow_note or combo_target != null:
		_bow_note = i
		_start_violin_sound(i)
		# with tuning on, the bowed note has to be brought into tune too
		if not GameState.tuning_params().is_empty():
			if not tuning or _tune_inst != "violin":
				_tune_cancel()
				_tune_begin(i, "")
			tune_note = i
		if _strokes_on():
			# the note lands when the bow moves (see _technique_step)
			bow_energy = maxf(bow_energy, 0.3)
			_vplayer.volume_db = _bow_volume()
		if _strokes_on() or tuning:
			_bow_landed = false
		else:
			GameState.note_played.emit(i, global_position)
		if not GameState.get_meta("hint_violin", false):
			GameState.set_meta("hint_violin", true)
			var change := "Change your fingering (1-4)" if GameState.fingering_mode() else "Press 1-7"
			var bowing := "Hold the click and sweep the mouse left and right to bow: faster is louder. When the bow reaches its end, turn it round." if _strokes_on() else "Hold the click to keep bowing."
			GameState.show_message("%s %s while you bow to change note: that's how melodies are held.\nR raises a fog shield. Both tire your bow arm." % [bowing, change], 8.0)
		return _bow_landed
	return true


func _start_violin_sound(i: int) -> void:
	var sp: Array = Audio.violin_stream(i)
	if sp[0] == null:
		Audio.play_note(i)
		return
	if _vtween != null:
		_vtween.kill()
	_vplayer.stream = sp[0]
	_vbase = sp[1]
	_vplayer.pitch_scale = sp[1] * (pow(2.0, tune_off / 12.0) if tuning else 1.0)
	_vplayer.volume_db = -2.0
	_vplayer.play()


func _end_bow() -> void:
	if tuning and _tune_inst == "violin":
		tuning = false
		_tune_src = ""
	if _bow_note < 0:
		return
	_bow_note = -1
	_bow_tap = 0.0
	_beam.call("stop")
	if _vplayer.playing:
		if _vtween != null:
			_vtween.kill()
		_vtween = create_tween()
		_vtween.tween_property(_vplayer, "volume_db", -40.0, 0.18)
		_vtween.tween_callback(_vplayer.stop)
	if _bow_target != null and is_instance_valid(_bow_target) and _bow_target.has_method("on_violin_end"):
		_bow_target.call("on_violin_end")
	_bow_target = null


## The violin's loudness for how hard the bow is moving.
func _bow_volume() -> float:
	return lerpf(-34.0, -2.0, sqrt(clampf(bow_energy, 0.0, 1.0)))


## Where the bow touches the strings (the beam starts here).
func violin_point() -> Vector3:
	var f := Vector3(-sin(model.rotation.y), 0, -cos(model.rotation.y))
	var r := Vector3(cos(model.rotation.y), 0, -sin(model.rotation.y))
	return global_position + Vector3(0, 1.42, 0) + f * 0.35 - r * 0.12


func _violin_step(delta: float) -> void:
	_tired_msg = maxf(_tired_msg - delta, 0.0)
	_bow_rest = maxf(_bow_rest - delta, 0.0)
	_bow_tap = maxf(_bow_tap - delta, 0.0)
	_shield_hit = maxf(_shield_hit - delta * 2.5, 0.0)
	var holding := _holding_play() and control_enabled
	var bowing := GameState.instrument == "violin" and _bow_note >= 0 and control_enabled \
		and _carry_t < 0.0 and (holding or _bow_tap > 0.0) and bow > 0.0 and _bow_rest <= 0.0
	if not bowing:
		_end_bow()
	else:
		var strokes := _strokes_on()
		var k := clampf(bow_energy * 1.4, 0.0, 1.0) if strokes else 1.0
		bow = maxf(bow - BOW_DRAIN * delta * k, 0.0)
		_bow_wait = 0.7
		_play_pose = maxf(_play_pose, 0.3)
		_aim_linger = maxf(_aim_linger, 0.3)
		if strokes:
			_vplayer.volume_db = lerpf(_vplayer.volume_db, _bow_volume(), 1.0 - exp(-delta * 14.0))
		if bow <= 0.0:
			_bow_rest = 1.4
			GameState.show_message("Your bow arm gives out. Rest it a moment.", 2.0)
			_end_bow()
		elif (not strokes or bow_energy > 0.2) and in_tune():
			_aim_beam(delta)
		else:
			# the bow has stopped: the string falls quiet and the beam fades
			_beam.call("stop")
	# the fog shield
	if shielded:
		bow = maxf(bow - SHIELD_DRAIN * delta, 0.0)
		_bow_wait = 0.7
		if bow <= 0.0:
			_bow_rest = 1.4
			_toggle_shield()
	if not bowing and not shielded:
		_bow_wait -= delta
		if _bow_wait <= 0.0:
			bow = minf(bow + BOW_REGEN * delta, 1.0)
	if _shield.visible:
		_shield_mat.set_shader_parameter("hit", _shield_hit)
		_shield_mat.set_shader_parameter("low", clampf(1.0 - bow / 0.25, 0.0, 1.0))
		_shield.rotation.y += delta * 0.4


## Finds what the beam touches and lets it hear the note.
func _aim_beam(delta: float) -> void:
	var fwd := -camera.global_basis.z
	var origin := violin_point()
	var end := camera.global_position + fwd * VIOLIN_RANGE
	var target: Node = null
	var locked := _find_aim_target(true)
	if locked != null and locked.global_position.distance_to(global_position) <= VIOLIN_RANGE + 2.0:
		end = locked.call("get_target_point")
		target = locked
	else:
		var chest := global_position + Vector3(0, 1.45, 0)
		var start := camera.global_position + fwd * camera.global_position.distance_to(chest)
		var q := PhysicsRayQueryParameters3D.create(start, start + fwd * VIOLIN_RANGE, 1 | 4 | 8)
		q.collide_with_areas = true
		q.exclude = [get_rid()]
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			end = hit["position"]
			var c = hit["collider"]
			var n: Node = c as Node
			for _up in 3:
				if n == null:
					break
				if n.has_method("on_violin"):
					target = n
					break
				n = n.get_parent()
	if target != _bow_target:
		if _bow_target != null and is_instance_valid(_bow_target) and _bow_target.has_method("on_violin_end"):
			_bow_target.call("on_violin_end")
		_bow_target = target
	if target != null and target.has_method("on_violin"):
		target.call("on_violin", _bow_note, delta, end)
	_beam.call("set_ends", origin, end, GameState.NOTE_COLORS[_bow_note])


func _toggle_shield() -> void:
	if shielded:
		shielded = false
		var tw := create_tween()
		tw.tween_method(func(v: float) -> void: _shield_mat.set_shader_parameter("strength", v), 1.0, 0.0, 0.25)
		tw.tween_callback(func() -> void: _shield.visible = false)
		Audio.play("shield", -8.0, 0.7)
		return
	if not control_enabled or GameState.instrument != "violin":
		return
	if bow < 0.15 or _bow_rest > 0.0:
		if _tired_msg <= 0.0:
			_tired_msg = 3.0
			GameState.show_message("Not enough bow left to raise the shield.", 1.8)
		return
	shielded = true
	_shield.visible = true
	_shield.scale = Vector3.ONE * 0.6
	var tw2 := create_tween().set_parallel(true)
	tw2.tween_property(_shield, "scale", Vector3.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw2.tween_method(func(v: float) -> void: _shield_mat.set_shader_parameter("strength", v), 0.0, 1.0, 0.25)
	Audio.play("shield", -2.0)
	_play_pose = 0.6


func is_shielded() -> bool:
	return shielded


## Mud, sludge and sticky things: move at `k` times normal speed for `time`.
func apply_slow(k: float, time: float) -> void:
	_slow_k = minf(_slow_k, k) if _slow_t > 0.0 else k
	_slow_t = maxf(_slow_t, time)


func is_bowing() -> bool:
	return _bow_note >= 0


# ================================================================ playing technique
# How a note is played depends on Settings > Playing:
#   fingerings  hold a shape on the 1-4 finger holes, then blow / bow / pluck
#   tuning      flute and trumpet: hold the note, push the mouse up or down
#               to bring it into tune (the gold band), and let go to play it
#   strokes     violin: sweep the mouse to bow  ·  harp: flick it to pluck
# A gamepad, and "Classic" with tuning and strokes off, play as before.

func _strokes_on() -> bool:
	return bool(GameState.settings.get("string_strokes", true))


## The violin is being bowed with the mouse right now.
func _stroking() -> bool:
	return GameState.instrument == "violin" and _strokes_on() and _bow_note >= 0 and _holding_play()


## The play button is held (or, in Classic, a note key).
func _holding_play() -> bool:
	if Input.is_action_pressed("play_note"):
		return true
	if not GameState.fingering_mode():
		for k in 7:
			if Input.is_action_pressed("note_%d" % (k + 1)):
				return true
	return false


## A note was asked for (a number key in Classic, or the play button).
func _press_note(i: int, src: String, from_pad: bool) -> void:
	if i < 0:
		_no_fingering()
		return
	if not GameState.has_note(i):
		_try_play(i)   # says the note hasn't been found yet
		return
	match GameState.instrument:
		"violin":
			_try_play(i)
		"harp":
			if _strokes_on() and not from_pad:
				_arm_pluck(i)
			elif not GameState.tuning_params().is_empty() and not from_pad:
				_tune_begin(i, src)
			else:
				_try_play(i)
		_:
			if not GameState.tuning_params().is_empty() and not from_pad:
				_tune_begin(i, src)
			else:
				_try_play(i)


## Blowing (or bowing) with no fingering held: just breath.
func _no_fingering() -> void:
	if not control_enabled:
		return
	Audio.play("puff", -16.0, 1.4)
	var t := Time.get_ticks_msec()
	if t - int(GameState.get_meta("finger_hint_ms", -999999)) > 9000:
		GameState.set_meta("finger_hint_ms", t)
		GameState.show_message("Hold a fingering on the 1-4 holes, then play.\nRoot: 1+2+3+4 · 2nd: 1+2+3 · 3rd: 1+2 · 4th: 1\n5th: 2+3+4 · 6th: 2+3 · 7th: 2   (the note bar shows each shape)", 6.0)


func _technique_step(delta: float) -> void:
	# fingerings: the note bar follows the shape you're holding
	if GameState.fingering_mode() and control_enabled:
		var h := GameState.held_holes()
		if h != _holes:
			_holes = h
			_holes_t = 0.0
		else:
			_holes_t += delta
		var fn := GameState.fingered_note()
		if fn >= 0 and GameState.has_note(fn) and _holes_t >= 0.05:
			if fn != selected_note:
				selected_note = fn
				selected_note_changed.emit(fn)
			# a new shape while bowing changes the note, like a real violin
			if GameState.instrument == "violin" and _bow_note >= 0 and fn != _bow_note \
					and Input.is_action_pressed("play_note"):
				if _violin_press(fn):
					_combo_note(fn)
	# the violin: how hard the bow moves, from the mouse this frame
	if _strokes_on():
		var spd := _bow_px / maxf(delta, 0.001)
		_bow_px = 0.0
		var want := clampf(spd / 420.0, 0.0, 1.0) if _stroking() else 0.0
		bow_energy = lerpf(bow_energy, want, 1.0 - exp(-delta * (9.0 if want > bow_energy else 5.0)))
	if _bow_note >= 0 and not _bow_landed and (bow_energy > 0.3 or not _strokes_on()) and in_tune():
		# the bow bites (and the note is in tune): creatures and puzzles hear it
		_bow_landed = true
		GameState.note_played.emit(_bow_note, global_position)
		_combo_note(_bow_note)
	# the harp: a note waiting for its flick
	if pluck_note >= 0:
		pluck_t -= delta
		_flick_px = maxf(_flick_px - delta * 260.0, 0.0)
		if pluck_t <= 0.0 or not control_enabled or GameState.instrument != "harp":
			pluck_note = -1
			if tuning and _tune_inst == "harp":
				_tune_stop(true)
			if control_enabled:
				Audio.play("dead_string" if Audio.has_stream("dead_string") else "echo_fail", -14.0, 1.2)
				_hint_once("hint_flick", "Flick the mouse sideways to pluck the string: a sharper flick plucks louder.", 4.0)
	# a held wind note
	if tuning:
		_tune_step(delta)


func _hint_once(key: String, text: String, time: float) -> void:
	if GameState.get_meta(key, false):
		return
	GameState.set_meta(key, true)
	GameState.show_message(text, time)


# ---------------------------------------------------------------- tuning

func _is_boss_fight() -> bool:
	var c := Combo.of(combo_target)
	return c != null and int(c.get("rounds")) > 1


func _tune_begin(i: int, src: String) -> void:
	if not control_enabled or tuning or (_play_cd > 0.0 and GameState.instrument != "violin"):
		return
	if _tune_tw != null:
		_tune_tw.kill()
	var p: Array = GameState.tuning_params()
	tuning = true
	_tune_inst = GameState.instrument
	tune_note = i
	tune_t = 0.0
	_tune_src = src
	_tune_base = randf_range(float(p[0]), float(p[1])) * (1.0 if randf() < 0.5 else -1.0)
	tune_zone = float(p[2]) * (0.75 if _is_boss_fight() else 1.0)
	_tune_wobble = float(p[3])
	tune_off = _tune_base
	# the violin bends its own sound; the others hold a tone you can tune by ear
	if _tune_inst != "violin":
		var tone := Audio.tuning_tone()
		for pl in [_tune_player, _tune_ref]:
			var ap := pl as AudioStreamPlayer
			ap.stream = tone
			ap.play()
		_tune_player.volume_db = -7.0 if _tune_inst != "harp" else -13.0
		_tune_ref.volume_db = -24.0
	_tune_pitch()
	_play_pose = 0.6
	_aim_linger = 0.9
	var how := "Hold the note and push the mouse up (sharper) or down (flatter) until the pitch gauge beside the note bar lights its middle dot: IN TUNE."
	match _tune_inst:
		"violin": how += "\nOn the violin, the note only reaches anything once it's in tune."
		"harp": how += "\nThen pluck it." if _strokes_on() else "\nThen let go to pluck it."
		_: how += "\nThen let go. Listen too: the wobble slows as you get close."
	_hint_once("hint_tuning_" + _tune_inst, how, 7.0)


## The held note is in tune (or nothing is being tuned).
func in_tune() -> bool:
	return not tuning or absf(tune_off) <= tune_zone


## The breath left for the held note, 0..1 (the HUD shows it).
func breath_left() -> float:
	return 1.0 - clampf(tune_t / BREATH_TIME, 0.0, 1.0)


func _tune_freq(i: int) -> float:
	var f := Audio.note_freq(i)
	if GameState.instrument == "trumpet":
		f *= pow(2.0, float(GameState.trumpet_pitch))
	return f


func _tune_pitch() -> void:
	if _tune_inst == "violin":
		if _vplayer.playing:
			_vplayer.pitch_scale = _vbase * pow(2.0, tune_off / 12.0)
		return
	var f := _tune_freq(tune_note)
	_tune_ref.pitch_scale = f / Audio.TUNE_HZ
	_tune_player.pitch_scale = f / Audio.TUNE_HZ * pow(2.0, tune_off / 12.0)


func _tune_step(delta: float) -> void:
	if not control_enabled or _carry_t >= 0.0 or GameState.instrument != _tune_inst:
		_tune_cancel()
		return
	tune_t += delta
	# a new fingering mid-breath changes the note, keeping how far off it is
	if GameState.fingering_mode() and _tune_inst != "violin":
		var fn := GameState.fingered_note()
		if fn >= 0 and fn != tune_note and GameState.has_note(fn) and _holes_t >= 0.05:
			tune_note = fn
	tune_off = _tune_base + _tune_wobble * (sin(tune_t * 2.3) + 0.6 * sin(tune_t * 5.3 + 1.0))
	_tune_pitch()
	_play_pose = maxf(_play_pose, 0.3)
	_aim_linger = maxf(_aim_linger, 0.3)
	if tune_t >= BREATH_TIME and _tune_inst != "violin":
		_tune_crack("Out of breath! Tune the note and let go before your breath runs out.")


## Let go of the held note: in tune, it plays; out of tune, it cracks.
func _tune_end() -> void:
	if not tuning:
		return
	var i := tune_note
	if GameState.fingering_mode():
		var fn := GameState.fingered_note()
		if fn >= 0 and GameState.has_note(fn):
			i = fn
	if absf(tune_off) > tune_zone:
		var which := "sharp" if tune_off > 0.0 else "flat"
		var fix := "down" if tune_off > 0.0 else "up"
		_tune_crack("Too %s! Move the mouse %s until the pitch gauge by the note bar reads IN TUNE, then let go." % [which, fix])
		return
	var sweet := absf(tune_off) <= tune_zone * 0.4
	_tune_stop(false)
	_play_cd = 0.0
	_try_play(i)
	if sweet:
		var tip: Vector3 = model.call("flute_tip_global") if GameState.instrument == "flute" else global_position + Vector3(0, 1.5, 0)
		FX.sparkle_burst(get_parent(), tip, Color(1.0, 0.92, 0.6), 10, 1.4, 0.1)


func _tune_crack(msg: String) -> void:
	_tune_stop(true)
	pluck_note = -1
	_play_cd = 0.25
	Audio.play("echo_fail", -13.0, 1.5)
	var t := Time.get_ticks_msec()
	if t - int(GameState.get_meta("tune_hint_ms", -999999)) > 8000:
		GameState.set_meta("tune_hint_ms", t)
		GameState.show_message(msg, 3.0)


func _tune_cancel() -> void:
	if tuning:
		_tune_stop(true)


func _tune_stop(sour: bool) -> void:
	tuning = false
	_tune_src = ""
	_tune_ref.stop()
	if _tune_tw != null:
		_tune_tw.kill()
	_tune_tw = create_tween().set_parallel(true)
	_tune_tw.tween_property(_tune_player, "volume_db", -40.0, 0.22 if sour else 0.08)
	if sour:
		_tune_tw.tween_property(_tune_player, "pitch_scale", _tune_player.pitch_scale * 0.93, 0.22)
	_tune_tw.chain().tween_callback(_tune_player.stop)


# ---------------------------------------------------------------- strings

## The mouse moved the bow `dx` pixels along its stroke.
func _bow_motion(dx: float) -> void:
	if dx == 0.0:
		return
	var nb := bow_stroke + dx / STROKE_PX
	if absf(nb) >= 1.0 and signf(nb) == signf(dx):
		# the bow has run out at its end: only turning it round plays on
		var used := (signf(dx) - bow_stroke) * STROKE_PX
		bow_stroke = signf(dx)
		_bow_px += absf(used)
		if absf(dx) > 2.0:
			_hint_once("hint_bow_end", "The bow has reached its end: sweep back the other way.", 3.0)
		return
	bow_stroke = nb
	_bow_px += absf(dx)


func _arm_pluck(i: int) -> void:
	if not control_enabled or _play_cd > 0.0:
		return
	pluck_note = i
	pluck_t = PLUCK_WINDOW
	_flick_px = 0.0
	_play_pose = 0.5
	if not GameState.tuning_params().is_empty():
		# tune the string first (mouse up / down), then flick to pluck
		_tune_begin(i, "")
		pluck_t = BREATH_TIME
	_hint_once("hint_pluck", "Harp: after you choose the note, flick the mouse sideways to pluck it. A sharp flick plucks loud, a gentle one soft.", 6.0)


func _do_pluck(strength: float) -> void:
	var i := pluck_note
	pluck_note = -1
	_flick_px = 0.0
	if i < 0 or not control_enabled:
		return
	if tuning:
		if not in_tune():
			var which := "sharp" if tune_off > 0.0 else "flat"
			_tune_crack("Too %s! Tune the string (mouse up or down) until the pitch gauge reads IN TUNE, then flick." % which)
			return
		i = tune_note
		_tune_stop(false)
	_play_cd = 0.0
	if GameState.instrument != "harp":
		return
	if selected_note != i:
		selected_note = i
		selected_note_changed.emit(i)
	_harp_pluck(i, strength)
	_combo_note(i)
