extends Node3D
## Sound Garden: game flow.
## Loading -> main menu above the clouds -> camera falls into the
## Verdant Forest -> play. Also handles pausing, settings, character
## creation, respawning, restoration and the end of the demo.

const Forest := preload("res://scripts/world/forest.gd")
const Highlands := preload("res://scripts/world/highlands.gd")
const Swamp := preload("res://scripts/world/swamp.gd")
const Ocean := preload("res://scripts/world/ocean.gd")
const Player := preload("res://scripts/player/player.gd")
const InstrumentLoader := preload("res://scripts/ui/instrument_loader.gd")
const MainMenu := preload("res://scripts/ui/main_menu.gd")
const CharacterCreator := preload("res://scripts/ui/character_creator.gd")
const HB := preload("res://scripts/player/human_body.gd")
const CharModel := preload("res://scripts/player/character_model.gd")
const DayNight := preload("res://scripts/world/day_night.gd")
const EnemySpacing := preload("res://scripts/gameplay/enemy_spacing.gd")
const ML := preload("res://scripts/world/mesh_lib.gd")
const CK := preload("res://scripts/gameplay/creature_kit.gd")
const SettingsMenu := preload("res://scripts/ui/settings_menu.gd")
const PauseMenu := preload("res://scripts/ui/pause_menu.gd")
const HUD := preload("res://scripts/ui/hud.gd")
const UI := preload("res://scripts/ui/ui_theme.gd")
const StudioIntro := preload("res://scripts/ui/studio_intro.gd")
const ComboScript := preload("res://scripts/gameplay/combo.gd")

enum Mode { LOADING, MENU, CREATOR, SETTINGS, CINEMATIC, PLAYING, PAUSED, END, MAP }

const MENU_POS := Vector3(70.0, 140.0, 170.0)
const MENU_LOOK := Vector3(-30.0, 116.0, -120.0)
const FALL_TIME := 5.8

var mode := Mode.LOADING
var forest = null    # the Forest script (scripts/world/forest.gd)
var player = null    # the Player script (scripts/player/player.gd)
var menu_cam: Camera3D

var _ui: CanvasLayer
var _loading: Control
var _loading_bar: Control
var _loading_label: Label
var _warm_cam: Camera3D
var _body_task := -1
var _warm_done := false
var _menu: Control
var _creator: Control
var _settings: Control
var _pause: Control
var _hud: Control
var _end: Control
var _settings_return := Mode.MENU

var _menu_t := 0.0
var _fall_t := 0.0
var _fall_from := Transform3D.IDENTITY
var _prev_cam_y := 0.0
var _region := 0
var _cine := "fall"            # "fall" (menu -> forest), "flyover" (arrival in the Highlands) or "portal" (the forest's portal rebuilds)
var _portal: Node3D
var _portal_start := Transform3D.IDENTITY
var _portal_ending := false
var _fly_pts: Array = []
var _end_title: Label
var _end_body: Label


func _ready() -> void:
	add_to_group("main")
	process_mode = Node.PROCESS_MODE_ALWAYS
	_region = GameState.pending_region
	GameState.reset_run(_region)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	_ui = CanvasLayer.new()
	_ui.layer = 10
	add_child(_ui)
	# the studio's ident, once per launch
	if not GameState.intro_shown:
		GameState.intro_shown = true
		# the studio's sting plays alone; the menu music follows it
		Audio.hold_music(true)
		var intro := StudioIntro.new()
		_ui.add_child(intro)
		await intro.finished
		Audio.hold_music(false)
		# let the sting's last bell ring out under the fade
		intro.visible = false
		get_tree().create_timer(1.0).timeout.connect(intro.queue_free)
	_build_loading()
	await get_tree().process_frame
	await get_tree().process_frame

	forest = [Forest, Highlands, Swamp, Ocean][_region].new()
	# the world is built a slice at a time so the loading animation keeps
	# moving; it stays still (no processing) until it's finished
	forest.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(forest)
	forest.progress.connect(_on_progress)
	# once the world's light and air exist, the materials are warmed up
	forest.progress.connect(func(_f: float, _l: String) -> void: _warm_materials(), CONNECT_ONE_SHOT)
	_start_warmup()
	# meanwhile the Traveler's body is worked out on another thread, so
	# building it later doesn't stall the loading animation
	# (the Traveler is the adventurer model; its meshes decode on another thread)
	_body_task = WorkerThreadPool.add_task(func() -> void: CharModel.prewarm_adventurer())
	await forest.generate()
	# the sun and moon, the night glow and the night flora
	var dn := DayNight.new()
	forest.add_child(dn)
	dn.setup(forest)
	# enemies never stand inside one another
	var spacing := EnemySpacing.new()
	spacing.name = "EnemySpacing"
	forest.add_child(spacing)
	while not _warm_done:
		await get_tree().process_frame
	await _reveal_world()
	await get_tree().process_frame
	forest.process_mode = Node.PROCESS_MODE_PAUSABLE

	# (the Traveler was built during the warm-up; see _warm_materials)
	player.process_mode = Node.PROCESS_MODE_PAUSABLE
	player.visible = true
	player.global_position = forest.spawn_point
	player.call("set_view", 0.0, -0.12)
	player.checkpoint = forest.spawn_point
	player.set("_last_safe", forest.spawn_point)
	player.died.connect(_on_player_died)
	forest.listener_target = player
	for key in ["water_y", "fall_y", "fall_damage", "rescue_text", "underwater"]:
		var v = forest.get(key)
		if v != null:
			player.set(key, v)
	player.call("reset_selected_note")
	await get_tree().process_frame
	# the first time a region is reached, photograph a few views of it for
	# the title screen's slideshow (behind the loading screen)
	player.visible = false
	await _capture_slides()
	player.visible = true

	menu_cam = Camera3D.new()
	menu_cam.fov = 62.0
	menu_cam.far = 2500.0
	add_child(menu_cam)
	menu_cam.look_at_from_position(MENU_POS, MENU_LOOK)
	menu_cam.current = true
	_stop_warmup()

	_hud = HUD.new()
	_ui.add_child(_hud)
	_hud.call("set_player", player)
	_hud.call("set_world", forest)
	await get_tree().process_frame
	_menu = MainMenu.new()
	_ui.add_child(_menu)
	_menu.connect("play_pressed", _on_play)
	_menu.connect("character_pressed", _on_character)
	_menu.connect("settings_pressed", _on_settings.bind(Mode.MENU))
	_menu.connect("quit_pressed", _on_quit)
	await get_tree().process_frame
	# (the character creator is built the first time it's opened)
	_pause = PauseMenu.new()
	_pause.visible = false
	_ui.add_child(_pause)
	_pause.connect("resume_pressed", _resume)
	_pause.connect("settings_pressed", _on_settings.bind(Mode.PAUSED))
	_pause.connect("menu_pressed", _return_to_menu)
	_pause.connect("quit_pressed", _on_quit)
	_settings = SettingsMenu.new()
	_settings.visible = false
	_ui.add_child(_settings)
	_settings.connect("closed", _on_settings_closed)
	_build_end_card()
	_ui.move_child(_loading, -1)

	GameState.settings_changed.connect(_on_settings_changed)
	GameState.region_restored.connect(_on_restored)
	_on_settings_changed()
	if _menu.has_signal("highlands_pressed"):
		_menu.connect("highlands_pressed", _on_travel_from_menu.bind(1))
	if _menu.has_signal("swamp_pressed"):
		_menu.connect("swamp_pressed", _on_travel_from_menu.bind(2))
	if _menu.has_signal("ocean_pressed"):
		_menu.connect("ocean_pressed", _on_travel_from_menu.bind(3))

	if _region >= 1:
		# straight into the Highlands or the swamp: a flyover, then play
		_menu.visible = false
		Audio.set_music_mode(["", "highlands", "swamp", "ocean"][_region])
		Audio.duck_music(0.8)
		_start_flyover()
		var tw1 := create_tween()
		tw1.tween_property(_loading, "modulate:a", 0.0, 1.2)
		tw1.tween_callback(_loading.queue_free)
		return
	Audio.set_music_mode("menu")
	Audio.duck_music(1.0)
	mode = Mode.MENU
	forest.call("set_menu_view", true, 0.0)
	_menu.call("show_animated")
	var tw := create_tween()
	tw.tween_property(_loading, "modulate:a", 0.0, 1.0)
	tw.tween_callback(_loading.queue_free)


# ================================================================ loading screen

func _build_loading() -> void:
	_loading = Control.new()
	_loading.set_anchors_preset(Control.PRESET_FULL_RECT)
	_loading.theme = UI.theme()
	_ui.add_child(_loading)
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_loading.add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_loading.add_child(center)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 16)
	center.add_child(v)
	var title := UI.label("Sound Garden", 84, UI.bold())
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	var subs := ["The world's melodies are waking...", "The wind lifts you toward the Floating Highlands...", "The mists of the Forgotten Swamp close around you...", "You sink into the singing dark of the Ocean of Echoes..."]
	var sub := UI.label(subs[clampi(GameState.pending_region, 0, 3)], 24, UI.italic(), UI.GOLD)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(sub)
	# an instrument playing itself instead of a bar (a random one each time)
	_loading_bar = InstrumentLoader.new()
	_loading_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	# hidden until the materials are warmed up (see _warm_materials)
	_loading_bar.modulate.a = 0.0
	v.add_child(_loading_bar)
	_loading_label = UI.label("", 18, UI.italic(), Color(1, 1, 1, 0.6))
	_loading_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_loading_label)


## Photographs a handful of views of the region into user://slides for the
## title screen's slideshow, once per region.
func _capture_slides() -> void:
	# (slides2: the first set was taken too soon after each camera cut and
	# caught the volumetric fog still blending in the previous view, which
	# showed as a faint double image)
	var dir := "user://slides2"
	DirAccess.make_dir_recursive_absolute(dir)
	var tag := "r%d" % _region
	if FileAccess.file_exists("%s/%s_0.jpg" % [dir, tag]):
		print("Slides for %s already taken" % tag)
		return
	var views: Array = []
	if _region == 0:
		views.append([MENU_POS, MENU_LOOK])
	if forest.has_method("flyover_points"):
		var fp: Array = forest.call("flyover_points")
		for i in mini(fp.size(), 3):
			views.append(fp[i])
	var spots: Array = forest.call("debug_spots")
	for k in [1, int(spots.size() * 0.5), spots.size() - 2]:
		var sp: Array = spots[clampi(k, 0, spots.size() - 1)]
		var at: Vector3 = sp[1]
		var look: Vector3 = sp[2]
		var back := (at - look)
		back.y = 0.0
		views.append([at + back.normalized() * 3.0 + Vector3(0, 2.4, 0), look + Vector3(0, 0.6, 0)])
	# the volumetric fog blends each frame with the last one; after a camera
	# cut that leaves a ghost of the previous view, so turn the blending off
	# while photographing and let every view settle
	var env: Environment = get_viewport().find_world_3d().environment
	var had_reproj := false
	if env != null:
		had_reproj = env.volumetric_fog_temporal_reprojection_enabled
		env.volumetric_fog_temporal_reprojection_enabled = false
	var sv := SubViewport.new()
	sv.use_taa = false
	sv.size = Vector2i(1600, 900)
	sv.msaa_3d = Viewport.MSAA_2X
	sv.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(sv)
	var cam := Camera3D.new()
	cam.fov = 62.0
	cam.far = 2500.0
	sv.add_child(cam)
	cam.current = true
	for i in views.size():
		var v: Array = views[i]
		cam.look_at_from_position(v[0], v[1])
		_on_progress(1.0, "Remembering the view...")
		for f in 30:
			await get_tree().process_frame
		var img := sv.get_texture().get_image()
		if img != null and not img.is_empty():
			var err := img.save_jpg("%s/%s_%d.jpg" % [dir, tag, i], 0.88)
			print("Slide %s_%d saved: %s" % [tag, i, error_string(err)])
		else:
			print("Slide %s_%d: no image" % [tag, i])
	sv.queue_free()
	if env != null:
		env.volumetric_fog_temporal_reprojection_enabled = had_reproj


## The GPU has to prepare each new kind of material the first time one
## appears, which can stop everything for a second or two. The heaviest
## kinds (the creatures' relief materials, the Traveler's skin, cloth,
## leather, hair and eyes, and the common standard looks) are prepared
## as soon as the world's light exists, while the loading screen shows only
## its title, so the instrument animation that follows isn't interrupted. (Within one session this is
## only slow the first time.)
func _warm_materials() -> void:
	var root := Node3D.new()
	add_child(root)
	var meshes: Array[Mesh] = [
		ML.lathe([Vector2(0, 0), Vector2(0.5, 0.0), Vector2(0.4, 0.5), Vector2(0.0, 0.6)], 8),
		CK.ellipsoid(0.5, 0.5, 0.5, 4, 6),
		ML.box(Vector3.ONE),
		QuadMesh.new()]
	var mats: Array[Material] = []
	for kind in ["bark", "chitin", "velvet", "cap", "glass", "flesh"]:
		mats.append(CK.mat(kind, Color(0.5, 0.5, 0.5)))
		mats.append(CK.mat(kind, Color(0.5, 0.5, 0.5), Color(1, 1, 1), 1.0))
		var see_through := CK.mat(kind, Color(0.5, 0.5, 0.5, 0.6))
		see_through.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mats.append(see_through)
	# the glows, sparks, auras and soft see-through looks used all over
	for spec in [["alpha"], ["alpha", "unshaded"], ["alpha", "unshaded", "two"], ["alpha", "unshaded", "add", "two"],
			["alpha", "unshaded", "parts", "vcol"], ["alpha", "unshaded", "add", "parts", "vcol"],
			["alpha", "unshaded", "add", "parts", "vcol", "two"], ["alpha", "parts", "glow"],
			["alpha", "unshaded", "board"], ["alpha", "glow"], ["alpha", "glow", "two"], ["alpha", "two"],
			["unshaded"], ["unshaded", "vcol"], ["unshaded", "two"], ["vcol", "two", "glow"]]:
		var m := StandardMaterial3D.new()
		if spec.has("alpha"):
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		if spec.has("unshaded"):
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		if spec.has("two"):
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		if spec.has("add"):
			m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		if spec.has("parts"):
			m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		if spec.has("board"):
			m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		if spec.has("vcol"):
			m.vertex_color_use_as_albedo = true
		if spec.has("glow"):
			m.emission_enabled = true
		mats.append(m)
	mats.append(CK.glow(Color(1, 1, 1)))
	mats.append(ML.emissive(Color(1, 1, 1), 2.0, true))
	mats.append(ML.vertex_color_mat())
	mats.append(ML.vertex_color_mat(0.8, true))
	for path in _spatial_shaders():
		mats.append(ML.shader_mat(path))
	for rim in [false, true]:
		for two_sided in [false, true]:
			for glow in [false, true]:
				var m := StandardMaterial3D.new()
				m.rim_enabled = rim
				m.metallic = 0.5 if glow else 0.0
				if two_sided:
					m.cull_mode = BaseMaterial3D.CULL_DISABLED
				m.emission_enabled = glow
				mats.append(m)
	for m in mats:
		for mesh in meshes:
			var mi := ML.mesh_instance(mesh, m)
			mi.position = Vector3(0, -5000, 0)
			root.add_child(mi)
	for i in 3:
		await get_tree().process_frame
	root.queue_free()
	await get_tree().process_frame
	# the Traveler is built now too (its body worked out on another thread),
	# kept still and hidden until the world is ready
	while not WorkerThreadPool.is_task_completed(_body_task):
		await get_tree().process_frame
	WorkerThreadPool.wait_for_task_completion(_body_task)
	player = Player.new()
	player.process_mode = Node.PROCESS_MODE_DISABLED
	player.visible = false
	add_child(player)
	(player.call("get_camera") as Camera3D).clear_current(false)
	await get_tree().process_frame
	await get_tree().process_frame
	_warm_done = true
	create_tween().tween_property(_loading_bar, "modulate:a", 1.0, 0.5)


## Every 3D shader in the game (res://shaders and its folders).
func _spatial_shaders() -> Array[String]:
	var out: Array[String] = []
	var dirs := ["res://shaders"]
	while not dirs.is_empty():
		var d: String = dirs.pop_back()
		var da := DirAccess.open(d)
		if da == null:
			continue
		for sub in da.get_directories():
			dirs.append(d + "/" + sub)
		for f in da.get_files():
			var file := f.trim_suffix(".remap")
			if not file.ends_with(".gdshader"):
				continue
			var path := d + "/" + file
			var code := FileAccess.get_file_as_string(path)
			if code.contains("shader_type spatial"):
				out.append(path)
	return out


## A hidden camera (the loading screen covers it) for showing the new world
## to the GPU before the loading screen lifts.
func _start_warmup() -> void:
	_warm_cam = Camera3D.new()
	_warm_cam.fov = 75.0
	_warm_cam.far = 2500.0
	add_child(_warm_cam)
	# no camera is current while the world is built, so nothing 3D is drawn
	# and the loading animation has the frame to itself


## Shows the finished world to the hidden camera a slice at a time, looking
## round the spawn point and down from the menu view, so the GPU's first-
## draw work (shaders, shadows, particles) is spread over many short frames
## rather than one long freeze the moment the loading screen lifts.
func _reveal_world() -> void:
	var hidden: Array[Node3D] = []
	for ch in forest.get_children():
		if ch is Node3D and not ch is Light3D and (ch as Node3D).visible:
			(ch as Node3D).visible = false
			hidden.append(ch)
	_warm_cam.current = true
	var steps := 36
	var per := ceili(hidden.size() / float(steps))
	var i := 0
	for step in steps + 6:
		if step % 4 == 3:
			_warm_cam.look_at_from_position(MENU_POS, MENU_LOOK)
		else:
			var at: Vector3 = forest.spawn_point + Vector3(0, 1.7, 0)
			var yaw := step * 1.9
			_warm_cam.look_at_from_position(at, at + Vector3(sin(yaw), -0.12, cos(yaw)))
		for k in per:
			if i < hidden.size():
				if is_instance_valid(hidden[i]):
					hidden[i].visible = true
				i += 1
		await get_tree().process_frame


func _stop_warmup() -> void:
	if _warm_cam != null:
		_warm_cam.queue_free()
		_warm_cam = null


func _on_progress(fraction: float, label: String) -> void:
	if _loading_bar != null and is_instance_valid(_loading_bar):
		_loading_bar.set("progress", fraction)
		_loading_label.text = label


# ================================================================ end-of-demo card

func _build_end_card() -> void:
	_end = Control.new()
	_end.set_anchors_preset(Control.PRESET_FULL_RECT)
	_end.theme = UI.theme()
	_end.visible = false
	_ui.add_child(_end)
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.05, 0.035, 0.7)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_end.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_end.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(760, 0)
	center.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	panel.add_child(v)
	var t := UI.label("The Forgotten Swamp awaits", 50, UI.bold())
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	_end_title = t
	var body := UI.label("Far below the clouds, a dark marsh hums in B minor.\nThe Violin waits there, and the lost note C\u266f.\n\nThank you for playing the Floating Highlands.", 23, UI.italic(), UI.CREAM)
	_end_body = body
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.custom_minimum_size = Vector2(680, 0)
	v.add_child(body)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 18)
	v.add_child(row)
	var keep := UI.button("Keep Exploring", 24)
	keep.pressed.connect(_close_end_card)
	row.add_child(keep)
	if _region == 1:
		var down := UI.button("Descend to the Swamp", 24)
		down.pressed.connect(travel_to_swamp)
		row.add_child(down)
	if _region == 2:
		var dive := UI.button("Dive into the Ocean", 24)
		dive.pressed.connect(travel_to_ocean)
		row.add_child(dive)
	var back := UI.button("Return to Main Menu", 24)
	back.pressed.connect(_return_to_menu)
	row.add_child(back)


## Walks through the open rune gate in the Verdant Forest.
func travel_to_highlands() -> void:
	if mode != Mode.PLAYING:
		return
	mode = Mode.CINEMATIC
	player.call("set_control", false)
	GameState.unlock("highlands_unlocked")
	Audio.play("whoosh_fall", 0.0)
	Audio.duck_music(0.0)
	(_hud.get("_fade") as ColorRect).color = Color(1, 1, 1, 0)
	var tw: Tween = _hud.call("fade_to", 1.0, 1.6)
	await tw.finished
	GameState.pending_region = 1
	get_tree().reload_current_scene()


func _on_travel_from_menu(to_region: int) -> void:
	if mode != Mode.MENU:
		return
	mode = Mode.CINEMATIC
	_menu.call("hide_animated")
	Audio.play("whoosh_fall", 0.0)
	(_hud.get("_fade") as ColorRect).color = [Color(1, 1, 1, 0), Color(1, 1, 1, 0), Color(0.02, 0.04, 0.02, 0), Color(0.02, 0.05, 0.1, 0)][to_region]
	var tw: Tween = _hud.call("fade_to", 1.0, 1.2)
	await tw.finished
	GameState.pending_region = to_region
	get_tree().reload_current_scene()


## From the end of the Highlands, down through the clouds to the swamp.
func travel_to_swamp() -> void:
	if mode != Mode.END and mode != Mode.PLAYING:
		return
	mode = Mode.CINEMATIC
	_end.visible = false
	player.call("set_control", false)
	GameState.unlock("swamp_unlocked")
	Audio.play("whoosh_fall", 0.0)
	Audio.duck_music(0.0)
	(_hud.get("_fade") as ColorRect).color = Color(0.02, 0.04, 0.02, 0)
	var tw: Tween = _hud.call("fade_to", 1.0, 1.8)
	await tw.finished
	GameState.pending_region = 2
	get_tree().reload_current_scene()


## From the healed swamp, out past the marsh and down into the sea.
func travel_to_ocean() -> void:
	if mode != Mode.END and mode != Mode.PLAYING:
		return
	mode = Mode.CINEMATIC
	_end.visible = false
	player.call("set_control", false)
	GameState.unlock("ocean_unlocked")
	Audio.play("bubbles", 0.0, 0.8)
	Audio.duck_music(0.0)
	(_hud.get("_fade") as ColorRect).color = Color(0.02, 0.05, 0.1, 0)
	var tw: Tween = _hud.call("fade_to", 1.0, 1.8)
	await tw.finished
	GameState.pending_region = 3
	get_tree().reload_current_scene()


func show_demo_end() -> void:
	if mode != Mode.PLAYING:
		return
	mode = Mode.END
	player.call("set_control", false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_end.visible = true
	_end.modulate.a = 0.0
	create_tween().tween_property(_end, "modulate:a", 1.0, 0.8)
	Audio.play("echo_ok", 0.0)


func _close_end_card() -> void:
	_end.visible = false
	mode = Mode.PLAYING
	player.call("set_control", true)


# ================================================================ menu actions

func _on_play() -> void:
	if mode != Mode.MENU:
		return
	mode = Mode.CINEMATIC
	GameState.harmony_changed.emit(GameState.harmony, GameState.max_harmony())
	_menu.call("hide_animated")
	_fall_t = 0.0
	_fall_from = menu_cam.global_transform
	_prev_cam_y = _fall_from.origin.y
	Audio.play("whoosh_fall", 2.0)
	forest.call("set_ground_fog", 1.0, FALL_TIME)
	forest.call("set_menu_view", false, FALL_TIME * 0.8)
	Audio.duck_music(0.35)
	Audio.set_music_mode("forest")


func _on_character() -> void:
	if mode != Mode.MENU:
		return
	mode = Mode.CREATOR
	_menu.call("hide_animated")
	if _creator == null:
		_creator = CharacterCreator.new()
		_creator.visible = false
		_ui.add_child(_creator)
		_ui.move_child(_creator, _menu.get_index() + 1)
		_creator.connect("closed", _on_creator_closed)
	_creator.visible = true


func _on_creator_closed() -> void:
	_creator.visible = false
	mode = Mode.MENU
	_menu.call("show_animated")


func _on_settings(from_mode: Mode) -> void:
	_settings_return = from_mode
	if from_mode == Mode.MENU:
		if mode != Mode.MENU:
			return
		_menu.call("hide_animated")
	else:
		_pause.visible = false
	mode = Mode.SETTINGS
	_settings.visible = true


func _on_settings_closed() -> void:
	_settings.visible = false
	mode = _settings_return
	if mode == Mode.MENU:
		_menu.call("show_animated")
	else:
		_pause.visible = true


func _on_settings_changed() -> void:
	var q: int = int(GameState.settings["quality"])
	if forest != null:
		forest.call("apply_quality", q)
	get_viewport().msaa_3d = Viewport.MSAA_2X if q >= 1 else Viewport.MSAA_DISABLED


func _on_quit() -> void:
	GameState.save_settings()
	get_tree().quit()


func _return_to_menu() -> void:
	get_tree().paused = false
	GameState.pending_region = 0
	GameState.reset_run()
	get_tree().reload_current_scene()


# ================================================================ pause

func _unhandled_input(event: InputEvent) -> void:
	# any key or click skips the arrival flyover
	if mode == Mode.CINEMATIC and _cine == "flyover" and _fall_t > 1.0 and _fall_t < FLY_TIME:
		if (event is InputEventKey and event.pressed) or (event is InputEventMouseButton and event.pressed):
			_fall_t = FLY_TIME
			get_viewport().set_input_as_handled()
			return
	# any key or click skips the portal rebuilding
	if mode == Mode.CINEMATIC and _cine == "portal" and _fall_t > 1.5 and not _portal_ending:
		if (event is InputEventKey and event.pressed) or (event is InputEventMouseButton and event.pressed):
			_portal.call("finish_now")
			_fall_t = float(_portal.get("cine_len")) - 0.9
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed("toggle_map") or (mode == Mode.MAP and event.is_action_pressed("pause")):
		if mode == Mode.PLAYING:
			mode = Mode.MAP
			get_tree().paused = true
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			_hud.call("open_map")
			get_viewport().set_input_as_handled()
			return
		if mode == Mode.MAP:
			_hud.call("close_map")
			get_tree().paused = false
			mode = Mode.PLAYING
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed("pause"):
		if mode == Mode.PLAYING:
			_pause_game()
			get_viewport().set_input_as_handled()
		elif mode == Mode.PAUSED:
			_resume()
			get_viewport().set_input_as_handled()
		elif mode == Mode.CREATOR:
			_creator.call("_done")
			get_viewport().set_input_as_handled()
		return
	# debug shortcuts, only when run from the Godot editor
	var key := event as InputEventKey
	if GameState.dev_mode() and mode == Mode.PLAYING and key != null and key.pressed and not key.echo:
		if key.physical_keycode == KEY_J:
			# autopilot: walk, then run, sideways past the camera to watch the animations
			var w := (int(player.get("_debug_walk")) + 1) % 3
			player.set("_debug_walk", w)
			GameState.show_message("[Debug] Autopilot: %s" % ["off", "walk", "run"][w], 1.5)
			return
		if key.physical_keycode == KEY_T:
			_debug_teleport()
			return
		if key.physical_keycode == KEY_SEMICOLON:
			var dn2: Node = forest.get_node_or_null("DayNight")
			if dn2 != null:
				var spot: Array = dn2.call("debug_next_flora")
				if not spot.is_empty():
					var at: Vector3 = spot[1]
					var from := at + Vector3(4.5, 2.0, 4.5)
					player.global_position = from
					player.velocity = Vector3.ZERO
					var dir := (at - from)
					player.call("set_view", atan2(-dir.x, -dir.z), -0.15)
					GameState.show_message("[Debug] Night flora: %s" % spot[0], 2.0)
			return
		if key.physical_keycode == KEY_I and forest.has_method("restore") and not GameState.restored:
			forest.call("restore")
			GameState.show_message("[Debug] Region restored.", 2.0)
			return
		if key.physical_keycode == KEY_L:
			var cycle: Node = forest.get_node_or_null("DayNight")
			if cycle != null:
				GameState.show_message("[Debug] Time skips to: %s" % cycle.call("skip_ahead"), 1.5)
			return
		if key.physical_keycode == KEY_G:
			var dn3: Node = forest.get_node_or_null("DayNight")
			if dn3 != null:
				dn3.call("debug_spawn_wisps")
				GameState.show_message("[Debug] Luminara Wisps called.", 1.5)
			return
		if key.physical_keycode == KEY_Y:
			forest.call("debug_parade", player.global_position, float(player.get("_yaw")))
			return
		if key.physical_keycode == KEY_BACKSLASH and forest.has_method("debug_open_secret"):
			forest.call("debug_open_secret")
			return
		if key.physical_keycode == KEY_O:
			# slow motion, for looking closely at animation
			Engine.time_scale = 0.2 if Engine.time_scale > 0.5 else 1.0
			GameState.show_message("[Debug] Time scale %.1f" % Engine.time_scale, 1.0)
			return
		if key.physical_keycode == KEY_K and _region == 1:
			forest.call("debug_calm_all")
			GameState.show_message("[Debug] Every creature cleared.", 2.0)
			return
		if key.physical_keycode == KEY_U and forest.has_method("debug_selftest"):
			forest.call("debug_selftest")
			GameState.show_message("[Debug] Puzzle self-test running (see Output).", 2.0)
			return
		if key.physical_keycode == KEY_K and _region != 1:
			# forest: quiet every creature within 40 m (steps the ruins' trial on)
			var n := 0
			for c in get_tree().get_nodes_in_group("enemy"):
				if c is Node3D and not c.is_in_group("boss") and (c as Node3D).global_position.distance_to(player.global_position) < 40.0 and c.call("is_hostile"):
					var cb := ComboScript.of(c)
					if cb != null:
						cb.call("debug_finish_round")
					elif c.has_method("defeat"):
						c.call("defeat")
					n += 1
			for b in get_tree().get_nodes_in_group("boss"):
				if bool(b.call("is_active")) and (b as Node3D).global_position.distance_to(player.global_position) < 70.0:
					b.call("debug_hurt")
					GameState.show_message("[Debug] One of the boss's combos finished.", 2.0)
					return
			GameState.show_message("[Debug] %d creatures nearby defeated." % n, 2.0)
			return
		if key.physical_keycode == KEY_N:
			GameState.add_empower(GameState.EMPOWER_MAX)
			if _region == 3:
				for i in GameState.scale():
					GameState.collect_note(i)
				if not GameState.has_trumpet:
					GameState.collect_trumpet()
				GameState.show_message("[Debug] Every note of A major and the Tide Trumpet granted.", 2.0)
				return
			if _region == 2:
				if not GameState.has_violin:
					GameState.collect_violin()
				for i in GameState.scale():
					GameState.collect_note(i)
				GameState.show_message("[Debug] Violin and every note of B minor granted.", 2.0)
				return
			if _region == 1:
				if not GameState.has_harp:
					GameState.collect_harp()
				GameState.collect_note(7)
				while GameState.strings_found < 3:
					GameState.collect_string()
				GameState.show_message("[Debug] Harp, F\u266f and three Lost Strings granted.", 2.0)
				return
			for i in 7:
				GameState.collect_note(i)
			GameState.show_message("[Debug] All seven notes granted.", 2.0)
			return
	# click back into the game if the mouse was released (e.g. after alt-tab)
	var mb := event as InputEventMouseButton
	if mode == Mode.PLAYING and mb != null and mb.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		get_viewport().set_input_as_handled()


var _debug_spot := -1


func _debug_teleport() -> void:
	var spots: Array = forest.call("debug_spots")
	_debug_spot = (_debug_spot + 1) % spots.size()
	var spot: Array = spots[_debug_spot]
	var at: Vector3 = spot[1]
	var look: Vector3 = spot[2]
	player.call("respawn_at", at)
	var d := look - at
	player.call("set_view", atan2(-d.x, -d.z), -0.12)
	GameState.show_message("[Debug] Teleported to: %s" % spot[0], 2.0)


func _pause_game() -> void:
	mode = Mode.PAUSED
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_pause.visible = true
	Audio.duck_music(0.5)


func _resume() -> void:
	_pause.visible = false
	get_tree().paused = false
	mode = Mode.PLAYING
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	Audio.duck_music(1.0)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and mode == Mode.PLAYING:
		_pause_game()


# ================================================================ per-frame: menu drift and the fall

func _process(delta: float) -> void:
	match mode:
		Mode.MENU, Mode.CREATOR, Mode.SETTINGS:
			if menu_cam != null and menu_cam.current:
				_menu_t += delta
				var drift := Vector3(sin(_menu_t * 0.07) * 9.0, sin(_menu_t * 0.11) * 2.5, cos(_menu_t * 0.05) * 6.0)
				var look := MENU_LOOK + Vector3(sin(_menu_t * 0.04) * 14.0, 0, 0)
				menu_cam.look_at_from_position(MENU_POS + drift, look)
		Mode.CINEMATIC:
			_fall_t += delta
			if _cine == "flyover":
				_update_flyover()
			elif _cine == "portal":
				_update_portal_cine(delta)
			elif _cine == "fall":
				_update_fall()


func _update_fall() -> void:
	var t := _fall_t
	var spawn: Vector3 = player.global_position
	var target: Transform3D = player.call("get_camera").global_transform
	var down := Basis.looking_at(Vector3(0.0, -1.0, -0.35).normalized(), Vector3(0, 0, -1))
	var lifted := _fall_from.origin + Vector3(0, 5.0, -6.0)
	var above_spawn := Vector3(spawn.x, spawn.y + 18.0, spawn.z + 5.0)
	var xf: Transform3D
	var fov := 62.0
	if t < 1.3:
		# tip over the edge: rise slightly and pitch down
		var k := smoothstep(0.0, 1.0, t / 1.3)
		xf = Transform3D(_fall_from.basis.slerp(down, k), _fall_from.origin.lerp(lifted, sin(k * PI * 0.5)))
		fov = lerpf(62.0, 70.0, k)
	elif t < 4.1:
		# the fall: accelerate down through the clouds with a slow turn
		var k := (t - 1.3) / 2.8
		var e := k * k * (1.6 - 0.6 * k)
		var spin := Basis(Vector3.UP, sin(k * PI) * 0.5)
		var pos := lifted.lerp(above_spawn, e)
		xf = Transform3D(spin * down, pos)
		fov = lerpf(70.0, 92.0, sin(k * PI * 0.9))
	elif t < FALL_TIME:
		# swoop out of the dive and settle behind the traveler
		var k := smoothstep(0.0, 1.0, (t - 4.1) / (FALL_TIME - 4.1))
		xf = Transform3D(down, above_spawn).interpolate_with(target, k)
		fov = lerpf(80.0, float(GameState.settings["fov"]), k)
	else:
		_finish_fall()
		return
	menu_cam.global_transform = xf
	menu_cam.fov = fov
	# a burst of white as the camera punches through the cloud layer
	var y := xf.origin.y
	if _prev_cam_y > 104.0 and y <= 104.0:
		_hud.call("flash_white", 0.75)
	if _prev_cam_y > 92.0 and y <= 92.0:
		_hud.call("flash_white", 0.45)
	_prev_cam_y = y


func _finish_fall() -> void:
	mode = Mode.PLAYING
	(_hud.get("_fade") as ColorRect).color = Color(0, 0, 0, 0)
	GameState.in_game = true
	var cam: Camera3D = player.call("get_camera")
	cam.make_current()
	player.call("set_control", true)
	_hud.call("set_game_ui_visible", true)
	Audio.duck_music(1.0)
	if _region == 0:
		_hud.call("show_title", "The Verdant Forest", "REGION  I")
	_intro_messages()


func _intro_messages() -> void:
	var who: String = GameState.character["name"]
	if _region == 3:
		forest.call("arrival_event", player)
		await get_tree().create_timer(9.5).timeout
		GameState.show_message("Only A and B still ring true, %s. Hold jump to sink slowly;\njump again in the water to swim upward (three strokes before you touch bottom)." % who, 8.0)
		await get_tree().create_timer(8.5).timeout
		GameState.show_message("Each reach of the sea keeps one note: the Coral Gardens, the Tidewind Shoals,\nthe Ship Graveyard, the Singing Caverns and the Sunken Kingdom itself.", 7.5)
		await get_tree().create_timer(8.0).timeout
		GameState.show_message("Moon Pearls hide all over the sea floor. Pearl shrines restore your Harmony.", 6.0)
		return
	if _region == 2:
		forest.call("arrival_event", player)
		await get_tree().create_timer(9.0).timeout
		GameState.show_message("Only B and D still cling to your instruments, %s.\nThe swamp's creatures break only to their combos, played in B minor." % who, 7.0)
		await get_tree().create_timer(7.5).timeout
		GameState.show_message("East along the boardwalk, a chapel sinks into the mire.\nSomething in there is still humming.", 6.0)
		await get_tree().create_timer(6.5).timeout
		GameState.show_message("The bog is deep and cruel: falling in costs Harmony.\nLantern shrines restore it.", 6.0)
		return
	if _region == 1:
		await get_tree().create_timer(5.5).timeout
		GameState.show_message("Islands drift on the wind, %s, and their song is out of tune:\nsomewhere up here, the note F\u266f has been lost." % who, 6.5)
		await get_tree().create_timer(7.0).timeout
		GameState.show_message("Follow the stepping stones west to the Sanctum.\nAn instrument of strings waits there.", 6.0)
		await get_tree().create_timer(6.5).timeout
		GameState.show_message("Falling costs a little Harmony - the wind always carries you back.\nTouch a wayshrine's crystal to restore your Harmony.", 6.0)
		return
	await get_tree().create_timer(5.5).timeout
	GameState.show_message("Welcome, %s. The forest has fallen silent;\nonly the note C still lingers in your flute." % who, 6.0)
	await get_tree().create_timer(6.5).timeout
	GameState.show_message("Left-click (or press 1) to play C.\nTry it on the old bell on the knoll to the east.", 6.0)
	await get_tree().create_timer(6.5).timeout
	GameState.show_message("Recover the seven notes of C major,\nthen play the full scale beneath the Great Tree.", 6.0)


# ================================================================ death and restoration

func _on_player_died() -> void:
	if mode != Mode.PLAYING:
		return
	player.call("set_control", false)
	GameState.show_message("Your Harmony fades...", 2.5)
	await (_hud.call("fade_to", 1.0, 1.0) as Tween).finished
	player.call("respawn_at", player.checkpoint)
	GameState.heal_full()
	await get_tree().create_timer(0.6).timeout
	_hud.call("fade_to", 0.0, 1.0)
	if mode == Mode.PLAYING:
		player.call("set_control", true)
	GameState.show_message("You wake, the song still in your heart. Harmony restored.", 3.5)


func _on_restored() -> void:
	player.checkpoint = forest.monument_point
	GameState.heal_full()
	if _region == 3:
		player.checkpoint = forest.get("restore_point")
		await get_tree().create_timer(4.0).timeout
		_hud.call("show_title", "The Ocean of Echoes Restored", "THE HARMONIC SINGS IN FOUR KEYS", 5.0)
		await get_tree().create_timer(10.0).timeout
		_end_title.text = "The Ocean of Echoes sings"
		_end_body.text = "The Sunken Kingdom remembers its song, and the whales answer it.\nThe Harmonic now sings in four keys.\n\nThank you for playing the Ocean of Echoes."
		show_demo_end()
		return
	if _region == 2:
		player.checkpoint = forest.get("restore_point")
		await get_tree().create_timer(4.0).timeout
		_hud.call("show_title", "The Mooncap Sanctuary", "THE FORGOTTEN SWAMP IS RESTORED", 5.0)
		await get_tree().create_timer(10.0).timeout
		GameState.show_message("Somewhere past the marsh, the sea is singing in A major...", 6.0)
		await get_tree().create_timer(7.0).timeout
		_end_title.text = "The Ocean of Echoes awaits"
		_end_body.text = "Beyond the Mooncap Sanctuary, a vast sea sings in A major.\nA sunken kingdom waits there, and the lost note G\u266f.\n\nThank you for playing the Forgotten Swamp."
		show_demo_end()
		return
	if _region == 1:
		player.checkpoint = forest.get("restore_point")
		await get_tree().create_timer(3.0).timeout
		_hud.call("show_title", "The Floating Highlands Restored", "THE HARMONIC GROWS STRONGER", 5.0)
		# no end card: the Sky Lyre opens into a portal down to the swamp
		await get_tree().create_timer(8.0).timeout
		GameState.show_message("The Sky Lyre has become a portal. Far below the clouds, something dark hums in B minor...\nStep into the portal to descend to the Forgotten Swamp.", 8.0)
		return
	GameState.unlock("forest_restored")
	GameState.unlock("highlands_unlocked")
	# let the wave of light sweep out from the monument, then show the
	# broken portal in the ruins putting itself back together
	await get_tree().create_timer(2.6).timeout
	var portal = forest.get("gate")
	if portal != null and portal.has_method("assemble") and mode == Mode.PLAYING:
		await _portal_cinematic(portal)
	else:
		await get_tree().create_timer(0.4).timeout
	_hud.call("show_title", "The Verdant Forest Restored", "THE HARMONIC STIRS", 5.0)
	_hud.call("set_game_ui_visible", true)
	await get_tree().create_timer(7.0).timeout
	GameState.show_message("The portal in the ruins stands whole again, far to the west.\nStep into it to reach the Floating Highlands.", 6.0)


## The camera leaves the traveler, sweeps over the forest to the ruins and
## watches the portal rebuild itself, then returns. Any key skips it.
func _portal_cinematic(portal: Node3D) -> void:
	mode = Mode.CINEMATIC
	_cine = "portal"
	_fall_t = 0.0
	_portal = portal
	_portal_ending = false
	player.call("set_control", false)
	_hud.call("set_game_ui_visible", false)
	var cam: Camera3D = player.call("get_camera")
	_portal_start = cam.global_transform
	menu_cam.global_transform = _portal_start
	menu_cam.fov = cam.fov
	menu_cam.make_current()
	portal.call("assemble")
	while _cine == "portal" and mode == Mode.CINEMATIC:
		await get_tree().process_frame
	await get_tree().create_timer(0.3).timeout


func _update_portal_cine(delta: float) -> void:
	var clen: float = _portal.get("cine_len")
	menu_cam.global_transform = _portal.call("camera_xf", _fall_t, _portal_start)
	menu_cam.fov = lerpf(menu_cam.fov, 58.0, delta * 1.5)
	if _fall_t >= clen - 0.9 and not _portal_ending:
		_portal_ending = true
		(_hud.get("_fade") as ColorRect).color = Color(1, 1, 1, 0)
		var tw: Tween = _hud.call("fade_to", 1.0, 0.8)
		tw.finished.connect(_end_portal_cine)


func _end_portal_cine() -> void:
	if _cine != "portal":
		return
	_cine = "fall"
	var cam: Camera3D = player.call("get_camera")
	cam.make_current()
	mode = Mode.PLAYING
	player.call("set_control", true)
	_hud.call("fade_to", 0.0, 1.2)


# ================================================================ arrival in the Highlands

func _start_flyover() -> void:
	mode = Mode.CINEMATIC
	_cine = "flyover"
	_fall_t = 0.0
	_fly_pts = forest.call("flyover_points")
	forest.call("set_ground_fog", 1.0, 4.0)
	menu_cam.fov = 60.0
	_update_flyover()
	(_hud.get("_fade") as ColorRect).color = Color(1, 1, 1, 1)
	_hud.call("fade_to", 0.0, 2.0)
	if _region == 3:
		_hud.call("show_title", "The Ocean of Echoes", "REGION  IV", 4.5)
		(_hud.get("_fade") as ColorRect).color = Color(0.02, 0.05, 0.1, 1)
	elif _region == 2:
		_hud.call("show_title", "The Forgotten Swamp", "REGION  III", 4.5)
		(_hud.get("_fade") as ColorRect).color = Color(0.02, 0.04, 0.02, 1)
	else:
		_hud.call("show_title", "The Floating Highlands", "REGION  II", 4.5)


const FLY_TIME := 10.0
const FLY_BLEND := 1.8

func _update_flyover() -> void:
	var t := _fall_t
	var n := _fly_pts.size()
	if n < 2:
		_finish_fall()
		return
	if t < FLY_TIME:
		var k := t / FLY_TIME
		var e := k * k * (3.0 - 2.0 * k) * 0.4 + k * 0.6
		var pos := _spline(_fly_pts, e, 0)
		var look := _spline(_fly_pts, e, 1)
		menu_cam.look_at_from_position(pos, look)
		menu_cam.fov = lerpf(60.0, 70.0, k)
	elif t < FLY_TIME + FLY_BLEND:
		var k := smoothstep(0.0, 1.0, (t - FLY_TIME) / FLY_BLEND)
		var last: Array = _fly_pts[n - 1]
		var from := Transform3D(Basis.looking_at((last[1] as Vector3) - (last[0] as Vector3), Vector3.UP), last[0])
		var target: Transform3D = player.call("get_camera").global_transform
		menu_cam.global_transform = from.interpolate_with(target, k)
		menu_cam.fov = lerpf(70.0, float(GameState.settings["fov"]), k)
	else:
		_hud.call("set_game_ui_visible", false)
		_finish_fall()


func _spline(pts: Array, t: float, which: int) -> Vector3:
	var segs := pts.size() - 1
	var f := clampf(t, 0.0, 1.0) * segs
	var i := clampi(int(f), 0, segs - 1)
	var u := f - i
	var p0: Vector3 = pts[maxi(i - 1, 0)][which]
	var p1: Vector3 = pts[i][which]
	var p2: Vector3 = pts[i + 1][which]
	var p3: Vector3 = pts[mini(i + 2, segs)][which]
	var u2 := u * u
	var u3 := u2 * u
	return 0.5 * ((2.0 * p1) + (-p0 + p2) * u + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * u2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * u3)
