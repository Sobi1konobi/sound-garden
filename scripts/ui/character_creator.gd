extends Control
## Character creation: four tabs (Body, Face, Hair, Outfit) with a live,
## lit 3D preview. The camera frames the face for Face and Hair, and the
## whole traveler for Body and Outfit. Drag to turn, scroll to zoom.

signal closed

const UI := preload("res://scripts/ui/ui_theme.gd")
const ML := preload("res://scripts/world/mesh_lib.gd")
const FX := preload("res://scripts/gameplay/fx.gd")
const Model := preload("res://scripts/player/character_model.gd")
const FL := preload("res://scripts/world/flora.gd")
const PEDESTAL_TOP := 0.016

const TABS := ["Body", "Face", "Hair", "Outfit"]

var _model: Node3D
var _pivot: Node3D
var _cam: Camera3D
var _world: Node3D
var _noise: FastNoiseLite
var _dragging := false
var _auto_spin := true
var _zoom := 1.0
var _tab := 0
var _cam_from := Transform3D.IDENTITY
var _cam_to := Transform3D.IDENTITY
var _cam_t := 1.0
var _play_t := 0.0

var _rows: Dictionary = {}      # key -> Array[Button]
var _sliders: Dictionary = {}   # key -> HSlider
var _tab_buttons: Array[Button] = []
var _pages: Array[Control] = []
var _name_edit: LineEdit
var _title_label: Label
var _caption: Label
var _spin_button: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UI.theme()
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.05, 0.035, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 44)
	add_child(margin)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 30)
	margin.add_child(row)

	# ---------------- options panel
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(560, 0)
	row.add_child(panel)
	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 10)
	panel.add_child(pv)
	pv.add_child(UI.label("Character Creation", 44, UI.bold()))
	pv.add_child(UI.label("Who walks into the silent forest?", 21, UI.italic(), UI.GOLD))

	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	pv.add_child(tabs)
	for i in TABS.size():
		var b := UI.button(TABS[i], 21)
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(_select_tab.bind(i))
		tabs.add_child(b)
		_tab_buttons.append(b)
	var sep := HSeparator.new()
	sep.add_theme_stylebox_override("separator", UI.flat(UI.GOLD_DIM, Color(0, 0, 0, 0), 0, 0, 0.0, 0.5))
	pv.add_child(sep)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	pv.add_child(scroll)
	var stack := VBoxContainer.new()
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(stack)

	# Body
	var body := _page(stack)
	body.add_child(_heading("Body type"))
	body.add_child(_text_row("body_type", GameState.BODY_TYPES))
	body.add_child(_heading("Name"))
	_name_edit = LineEdit.new()
	_name_edit.max_length = 18
	_name_edit.placeholder_text = "Traveler"
	_name_edit.add_theme_font_size_override("font_size", 24)
	_name_edit.text_changed.connect(_on_name_changed)
	body.add_child(_name_edit)
	body.add_child(_heading("Skin tone"))
	body.add_child(_swatch_row("skin", GameState.SKIN_TONES))
	body.add_child(_heading("Height"))
	body.add_child(_slider("height", 0.9, 1.1, 0.005))
	body.add_child(_heading("Build"))
	body.add_child(_slider("build", 0.0, 1.0, 0.01))
	body.add_child(_heading("Head size"))
	body.add_child(_slider("head_size", 0.9, 1.35, 0.005))

	# Face
	var face := _page(stack)
	face.add_child(_heading("Eye shape"))
	face.add_child(_text_row("eye_shape", GameState.EYE_SHAPES))
	face.add_child(_heading("Eye color"))
	face.add_child(_swatch_row("eye_color", GameState.EYE_COLORS))
	face.add_child(_heading("Eyebrows"))
	face.add_child(_text_row("brow_style", GameState.BROW_STYLES))
	face.add_child(_heading("Markings"))
	face.add_child(_text_row("marking", GameState.MARKINGS))
	face.add_child(_heading("Marking & feather color"))
	face.add_child(_swatch_row("marking_color", GameState.MARKING_COLORS))

	# Hair
	var hair := _page(stack)
	hair.add_child(_heading("Hair style"))
	hair.add_child(_text_row("hair_style", GameState.HAIR_STYLES))
	hair.add_child(_heading("Hair color"))
	hair.add_child(_swatch_row("hair_color", GameState.HAIR_COLORS))
	hair.add_child(_heading("Accessory"))
	hair.add_child(_text_row("accessory", GameState.ACCESSORIES))

	# Outfit
	var outfit := _page(stack)
	outfit.add_child(_heading("Outfit"))
	outfit.add_child(_text_row("outfit", GameState.OUTFITS))
	outfit.add_child(_heading("Scarf / cloak"))
	outfit.add_child(_text_row("cloak", GameState.CLOAKS))
	outfit.add_child(_swatch_row("scarf_color", GameState.CLOTH_COLORS))
	outfit.add_child(_heading("Shirt / tunic"))
	outfit.add_child(_swatch_row("tunic_color", GameState.CLOTH_COLORS))
	outfit.add_child(_heading("Hat"))
	outfit.add_child(_swatch_row("hat_color", GameState.CLOTH_COLORS))
	outfit.add_child(_heading("Shorts / trousers"))
	outfit.add_child(_swatch_row("pants_color", GameState.LEATHER_COLORS))
	outfit.add_child(_heading("Boots & belt"))
	outfit.add_child(_swatch_row("boots_color", GameState.LEATHER_COLORS))

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 10)
	pv.add_child(buttons)
	for spec in [["Randomize", _randomize], ["Reset", _reset], ["Done", _done]]:
		var b := UI.button(spec[0], 22)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(spec[1])
		buttons.add_child(b)

	# ---------------- 3D preview
	var preview_box := VBoxContainer.new()
	preview_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview_box.add_theme_constant_override("separation", 8)
	row.add_child(preview_box)
	var head_row := HBoxContainer.new()
	preview_box.add_child(head_row)
	_title_label = UI.label("Traveler", 34, UI.bold())
	_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head_row.add_child(_title_label)
	_caption = UI.label("", 18, UI.italic(), Color(1, 1, 1, 0.6))
	_caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head_row.add_child(_caption)

	var frame := PanelContainer.new()
	frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	frame.add_theme_stylebox_override("panel", UI.flat(Color(0, 0, 0, 0.2), UI.GOLD_DIM, 2, 18, 4.0, 4.0))
	preview_box.add_child(frame)
	var svc := SubViewportContainer.new()
	svc.stretch = true
	svc.gui_input.connect(_on_preview_input)
	frame.add_child(svc)
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.size = Vector2i(900, 900)
	svc.add_child(vp)
	_build_stage(vp)

	var tools := HBoxContainer.new()
	tools.add_theme_constant_override("separation", 10)
	preview_box.add_child(tools)
	_spin_button = UI.button("Turntable: On", 19)
	_spin_button.pressed.connect(_toggle_spin)
	tools.add_child(_spin_button)
	var play := UI.button("Play a Note", 19)
	play.pressed.connect(_preview_play)
	tools.add_child(play)
	var hint := UI.label("Drag to turn  ·  Scroll to zoom", 17, UI.italic(), Color(1, 1, 1, 0.55))
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tools.add_child(hint)

	visibility_changed.connect(_on_visibility_changed)
	_select_tab(0)
	_sync_from_state()


# ================================================================ option widgets

func _page(stack: VBoxContainer) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stack.add_child(v)
	_pages.append(v)
	return v


func _heading(text: String) -> Label:
	return UI.label(text.to_upper(), 15, UI.bold(), Color(UI.GOLD.r, UI.GOLD.g, UI.GOLD.b, 0.9))


func _swatch_row(key: String, colors: Array) -> HFlowContainer:
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 10)
	flow.add_theme_constant_override("v_separation", 10)
	var list: Array[Button] = []
	for i in colors.size():
		var b := Button.new()
		b.custom_minimum_size = Vector2(42, 42)
		b.focus_mode = Control.FOCUS_NONE
		b.toggle_mode = true
		var c: Color = colors[i]
		for state in ["normal", "hover", "pressed", "hover_pressed"]:
			var selected: bool = state == "pressed" or state == "hover_pressed"
			var border: Color = UI.GOLD if selected else (Color(1, 1, 1, 0.5) if state == "hover" else Color(1, 1, 1, 0.15))
			var sb := UI.flat(c, border, 4 if selected else 2, 21, 0.0, 0.0)
			if selected:
				sb.shadow_color = Color(UI.GOLD.r, UI.GOLD.g, UI.GOLD.b, 0.45)
				sb.shadow_size = 6
			b.add_theme_stylebox_override(state, sb)
		b.pressed.connect(_set_value.bind(key, i))
		b.mouse_entered.connect(func() -> void: Audio.play("hover", -12.0))
		flow.add_child(b)
		list.append(b)
	_rows[key] = list
	return flow


func _text_row(key: String, names: Array) -> HFlowContainer:
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 8)
	flow.add_theme_constant_override("v_separation", 8)
	var list: Array[Button] = []
	for i in names.size():
		var b := UI.button(names[i], 19)
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(_set_value.bind(key, i))
		flow.add_child(b)
		list.append(b)
	_rows[key] = list
	return flow


func _slider(key: String, lo: float, hi: float, step: float) -> HSlider:
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.custom_minimum_size = Vector2(0, 30)
	s.value_changed.connect(_on_slider.bind(key))
	_sliders[key] = s
	return s


# ================================================================ preview stage

func _build_stage(vp: SubViewport) -> void:
	_world = Node3D.new()
	vp.add_child(_world)
	var env := Environment.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.08, 0.16, 0.18)
	sky_mat.sky_horizon_color = Color(0.35, 0.42, 0.32)
	sky_mat.ground_bottom_color = Color(0.04, 0.07, 0.05)
	sky_mat.ground_horizon_color = Color(0.3, 0.36, 0.28)
	sky_mat.sun_angle_max = 0.0
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.1
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_bloom = 0.05
	env.ssao_enabled = true
	env.ssao_intensity = 1.5
	env.fog_enabled = true
	env.fog_light_color = Color(0.2, 0.3, 0.25)
	env.fog_density = 0.04
	var we := WorldEnvironment.new()
	we.environment = env
	_world.add_child(we)

	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-32, 28, 0)
	key.light_color = Color(1.0, 0.9, 0.76)
	key.light_energy = 1.25
	key.shadow_enabled = true
	key.shadow_blur = 1.5
	_world.add_child(key)
	var rim := OmniLight3D.new()
	rim.position = Vector3(-1.4, 2.0, 1.7)
	rim.light_color = Color(0.45, 0.85, 1.0)
	rim.light_energy = 2.4
	rim.omni_range = 6.0
	_world.add_child(rim)
	var warm := OmniLight3D.new()
	warm.position = Vector3(1.6, 1.4, 1.2)
	warm.light_color = Color(1.0, 0.75, 0.45)
	warm.light_energy = 0.9
	warm.omni_range = 5.0
	_world.add_child(warm)
	var face_fill := OmniLight3D.new()
	face_fill.position = Vector3(0.0, 1.7, 1.4)
	face_fill.light_color = Color(1.0, 0.95, 0.9)
	face_fill.light_energy = 0.3
	face_fill.omni_range = 3.0
	_world.add_child(face_fill)

	_build_meadow()
	_pivot = Node3D.new()
	_world.add_child(_pivot)
	_model = Model.new()
	_model.rotation.y = PI   # face the camera
	_model.position.y = PEDESTAL_TOP
	_pivot.add_child(_model)

	_cam = Camera3D.new()
	_cam.fov = 34.0
	_world.add_child(_cam)
	_cam.transform = _camera_for_tab(0)
	_cam_to = _cam.transform
	_cam.current = true


## The meadow round the pedestal: its height at a point.
func _meadow_h(x: float, z: float) -> float:
	var r := Vector2(x, z).length()
	var n := _noise.get_noise_2d(x * 6.0, z * 6.0)
	return -0.36 + smoothstep(3.0, 13.0, r) * (2.0 + n * 0.9) + n * 0.12 * smoothstep(1.4, 3.0, r)


## A meadow rising into low hills, a carved stone pedestal ringed with mossy
## stones, dense swaying grass and wildflowers, ferns and glowing mushrooms,
## a ring of trees, light shafts, fireflies and drifting petals.
func _build_meadow() -> void:
	_noise = FastNoiseLite.new()
	_noise.seed = 812
	_noise.frequency = 0.02
	var rng := RandomNumberGenerator.new()
	rng.seed = 2024
	# the ground: a fine polar grid painted in grass greens, lit by the
	# forest's own ground shader (grass texture, moss, bumps)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 48
	var segs := 160
	for ri in rings + 1:
		var r := 0.9 + pow(float(ri) / rings, 1.6) * 15.0
		for si in segs + 1:
			var a := float(si) / segs * TAU
			var x := cos(a) * r
			var z := sin(a) * r
			var h := _meadow_h(x, z)
			var n := _noise.get_noise_2d(x * 3.0, z * 3.0)
			var col := Color(0.22, 0.36, 0.14).lerp(Color(0.33, 0.47, 0.18), 0.5 + n * 0.5).lerp(Color(0.16, 0.24, 0.12), smoothstep(9.0, 15.0, r) * 0.6)
			st.set_color(col)
			st.set_uv(Vector2(0.0, 0.0))
			st.add_vertex(Vector3(x, h, z))
	for ri in rings:
		for si in segs:
			var i0 := ri * (segs + 1) + si
			var i1 := i0 + segs + 1
			st.add_index(i0)
			st.add_index(i0 + 1)
			st.add_index(i1)
			st.add_index(i0 + 1)
			st.add_index(i1 + 1)
			st.add_index(i1)
	st.generate_normals()
	var ground := MeshInstance3D.new()
	ground.mesh = st.commit()
	ground.material_override = ML.shader_mat("res://shaders/terrain.gdshader", {"water_level": -6.0})
	_world.add_child(ground)
	# the pedestal: a carved, bevelled stone drum with a moss-filled groove
	var stone := ML.mesh_instance(ML.lathe([Vector2(1.24, -0.4), Vector2(1.25, -0.3), Vector2(1.21, -0.26), Vector2(1.2, -0.17), Vector2(1.23, -0.13), Vector2(1.22, -0.06), Vector2(1.17, -0.015), Vector2(1.1, 0.0), Vector2(0.0, 0.0)], 128), ML.rock_mat(0.45, Color(0.62, 0.6, 0.55)))
	_world.add_child(stone)
	var groove := ML.mesh_instance(ML.torus(1.205, 1.245), ML.std(Color(0.24, 0.42, 0.16), 0.95))
	groove.position = Vector3(0, -0.215, 0)
	groove.scale = Vector3(1, 0.5, 1)
	_world.add_child(groove)
	var moss := ML.mesh_instance(ML.cylinder(1.06, 1.1, 0.02, 128), ML.std(Color(0.3, 0.47, 0.2), 0.95))
	moss.position = Vector3(0, 0.002, 0)
	_world.add_child(moss)
	var rune := ML.mesh_instance(ML.disc(0.82, 128), ML.shader_mat("res://shaders/rune.gdshader", {"color": Color(1.0, 0.82, 0.45), "energy": 0.35}), false)
	rune.position = Vector3(0, 0.014, 0)
	_world.add_child(rune)
	var rim_mat := ML.rock_mat(0.6, Color(0.5, 0.52, 0.46))
	for k in 14:
		var a2 := float(k) / 14.0 * TAU + rng.randf_range(-0.08, 0.08)
		var rr := 1.38 + rng.randf_range(-0.04, 0.1)
		var rock := ML.mesh_instance(ML.lumpy_blob(1.0, 300 + k, 0.2, 12, 18, 0.7), rim_mat)
		var sc := rng.randf_range(0.13, 0.24)
		rock.scale = Vector3(sc * 1.3, sc, sc)
		rock.position = Vector3(cos(a2) * rr, _meadow_h(cos(a2) * rr, sin(a2) * rr) + sc * 0.25, sin(a2) * rr)
		rock.rotation.y = rng.randf() * TAU
		_world.add_child(rock)
	# grass and flowers: the forest's own plants, swaying in the breeze
	var plant_mat := FL.material("plant", {"wind_strength": 0.1, "bend_height": 0.5})
	var tall_mat := FL.material("plant", {"wind_strength": 0.12, "bend_height": 1.4})
	var glow_mat := FL.material("glow", {"bend_height": 0.5, "glow_strength": 2.0})
	_scatter(FL.grass_tuft(6, 11, 0.16, 0.42, 0.3), plant_mat, 700, 1.32, 10.0, 0.8, 1.3, rng, Color(0.85, 1.0, 0.8), Color(1.0, 1.0, 0.85))
	_scatter(FL.grass_tuft(4, 16), plant_mat, 260, 1.8, 10.0, 0.55, 0.85, rng, Color(0.85, 1.0, 0.8), Color(1.0, 1.0, 0.85))
	_scatter(FL.meadow_grass(7), tall_mat, 90, 3.0, 11.0, 0.45, 0.7, rng, Color(0.9, 1.0, 0.85), Color(1, 1, 1))
	_scatter(FL.daisy(9), plant_mat, 60, 1.4, 7.0, 0.6, 0.9, rng, Color(1, 1, 1), Color(1, 1, 1))
	_scatter(FL.bellflower(10), plant_mat, 40, 1.5, 7.0, 0.6, 0.9, rng, Color(1, 1, 1), Color(1, 1, 1))
	_scatter(FL.lupine(11), tall_mat, 22, 2.5, 8.0, 0.55, 0.8, rng, Color(1, 1, 1), Color(1, 1, 1))
	_scatter(FL.fern(13), tall_mat, 24, 2.4, 9.0, 0.45, 0.75, rng, Color(1, 1, 1), Color(1, 1, 1))
	_scatter(FL.glowcaps(16), glow_mat, 14, 1.4, 4.5, 0.5, 0.8, rng, Color(1, 1, 1), Color(1, 1, 1))
	for p in [Vector3(-1.15, 0, -0.75), Vector3(1.25, 0, -0.95), Vector3(-0.6, 0, -1.55), Vector3(1.85, 0, -0.2), Vector3(-1.9, 0, -0.3)]:
		var pv: Vector3 = p
		var mush := ML.mesh_instance(ML.mushroom_cluster(int(pv.x * 10.0) + 40), ML.shader_mat("res://shaders/glow_plant.gdshader"))
		mush.position = Vector3(pv.x, _meadow_h(pv.x, pv.z), pv.z)
		mush.scale = Vector3.ONE * 0.38
		_world.add_child(mush)
	# a ring of trees round the clearing
	var kinds: Array = [FL.tree("oak", 11), FL.tree("birch", 21), FL.tree("oak", 12), FL.tree("birch", 22)]
	for k in 11:
		var a3 := float(k) / 11.0 * TAU + rng.randf_range(-0.12, 0.12)
		var rr2 := rng.randf_range(8.5, 12.5)
		var t: Dictionary = kinds[k % kinds.size()]
		var tree := ML.mesh_instance(t["hi"], null)
		var px := cos(a3) * rr2
		var pz := sin(a3) * rr2
		tree.position = Vector3(px, _meadow_h(px, pz) - 0.2, pz)
		tree.rotation.y = rng.randf() * TAU
		tree.scale = Vector3.ONE * rng.randf_range(0.8, 1.05)
		_world.add_child(tree)
	# light shafts falling through the canopy, slowly breathing
	for k in 3:
		var shaft := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(1.6, 9.0)
		shaft.mesh = q
		var sm := StandardMaterial3D.new()
		sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		sm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		sm.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
		sm.cull_mode = BaseMaterial3D.CULL_DISABLED
		# soft on every side: brightest a little below the top, fading out
		var img := Image.create(32, 128, false, Image.FORMAT_RGBA8)
		for iy in 128:
			var v := float(iy) / 127.0
			var vy := smoothstep(0.0, 0.25, v) * (1.0 - smoothstep(0.55, 1.0, v))
			for ix in 32:
				var u := float(ix) / 31.0
				var ux := sin(u * PI)
				img.set_pixel(ix, iy, Color(1.0, 0.92, 0.7, ux * ux * vy * 0.07))
		sm.albedo_texture = ImageTexture.create_from_image(img)
		shaft.material_override = sm
		shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shaft.position = Vector3(-2.6 + k * 2.4, 3.2, -3.2 - k * 0.8)
		shaft.rotation.z = 0.32
		_world.add_child(shaft)
		var tw := shaft.create_tween().set_loops()
		tw.tween_property(sm, "albedo_color:a", 0.45, 2.6 + k).set_trans(Tween.TRANS_SINE)
		tw.tween_property(sm, "albedo_color:a", 1.0, 2.6 + k).set_trans(Tween.TRANS_SINE)
	# fireflies wandering the clearing, and petals drifting down
	var flies := FX.sparkles(Color(1.0, 0.92, 0.6), 4.0, 40)
	var fq := QuadMesh.new()
	fq.size = Vector2(0.04, 0.04)
	fq.material = FX.glow_quad_material(Color(1.0, 0.9, 0.55), 1.4)
	flies.draw_pass_1 = fq
	flies.position = Vector3(0, 1.2, -1.0)
	_world.add_child(flies)
	var petals := GPUParticles3D.new()
	petals.amount = 26
	petals.lifetime = 9.0
	petals.preprocess = 9.0
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(4.0, 0.2, 3.0)
	pm.direction = Vector3(0.3, -1, 0)
	pm.spread = 25.0
	pm.initial_velocity_min = 0.15
	pm.initial_velocity_max = 0.35
	pm.gravity = Vector3(0.05, -0.12, 0)
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.8
	pm.turbulence_influence_min = 0.05
	pm.turbulence_influence_max = 0.12
	pm.angular_velocity_min = -90.0
	pm.angular_velocity_max = 90.0
	pm.scale_min = 0.7
	pm.scale_max = 1.2
	pm.color = Color(1.0, 0.78, 0.86)
	petals.process_material = pm
	var pq := QuadMesh.new()
	pq.size = Vector2(0.05, 0.035)
	var pmat := StandardMaterial3D.new()
	pmat.albedo_color = Color(1.0, 0.82, 0.9)
	pmat.vertex_color_use_as_albedo = true
	pmat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	pmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	pmat.roughness = 0.8
	pq.material = pmat
	petals.draw_pass_1 = pq
	petals.position = Vector3(0, 4.0, -1.5)
	_world.add_child(petals)


## Scatters a plant over the meadow between radii r0 and r1 (more of them
## near the pedestal), each tinted between two colours.
func _scatter(mesh: Mesh, mat: Material, count: int, r0: float, r1: float, s0: float, s1: float, rng: RandomNumberGenerator, c0: Color, c1: Color) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = count
	for i in count:
		var a := rng.randf() * TAU
		var r := lerpf(r0, r1, pow(rng.randf(), 1.7))
		var x := cos(a) * r
		var z := sin(a) * r
		# keep the view from the camera (at +Z) to the pedestal clear
		var tries := 0
		while z > 0.0 and absf(x) < z * 0.9 + 0.9 and r < 7.5 and tries < 12:
			a = rng.randf() * TAU
			x = cos(a) * r
			z = sin(a) * r
			tries += 1
		var sc := rng.randf_range(s0, s1)
		mm.set_instance_transform(i, Transform3D(Basis().rotated(Vector3.UP, rng.randf() * TAU).scaled(Vector3(sc, sc, sc)), Vector3(x, _meadow_h(x, z) - 0.02, z)))
		mm.set_instance_color(i, c0.lerp(c1, rng.randf()))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_world.add_child(mi)


func _camera_for_tab(i: int) -> Transform3D:
	var c := GameState.character
	var h: float = float(c.get("height", 1.0))
	var close := i == 1 or i == 2
	var look := Vector3(0, (1.5 if close else 0.92) * h, 0)
	var dist := (1.35 if close else 3.4) * _zoom
	var pos := look + Vector3(0.0, 0.05 if close else 0.25, dist)
	return Transform3D(Basis.looking_at(look - pos, Vector3.UP), pos)


func _retarget_camera() -> void:
	_cam_from = _cam.transform
	_cam_to = _camera_for_tab(_tab)
	_cam_t = 0.0


# ================================================================ per frame

func _process(delta: float) -> void:
	if not visible or _model == null:
		return
	if _auto_spin and not _dragging:
		_pivot.rotation.y += delta * 0.35
	_play_t = maxf(_play_t - delta, 0.0)
	_model.call("animate", delta, 0.0, true, 0.0, 1.0 if _play_t > 0.0 else 0.0)
	if _cam_t < 1.0:
		_cam_t = minf(_cam_t + delta * 2.2, 1.0)
		var k := smoothstep(0.0, 1.0, _cam_t)
		_cam.transform = _cam_from.interpolate_with(_cam_to, k)


func _on_preview_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null:
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging = mb.pressed
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom = clampf(_zoom - 0.08, 0.6, 1.4)
			_retarget_camera()
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom = clampf(_zoom + 0.08, 0.6, 1.4)
			_retarget_camera()
	var mm := event as InputEventMouseMotion
	if mm != null and _dragging:
		_pivot.rotation.y += mm.relative.x * 0.01


# ================================================================ actions

func _select_tab(i: int) -> void:
	_tab = i
	for k in _tab_buttons.size():
		_tab_buttons[k].set_pressed_no_signal(k == i)
		_pages[k].visible = k == i
	if i == 1 or i == 2:
		# swing the traveler round to face the camera for close-ups
		var front := roundf(_pivot.rotation.y / TAU) * TAU
		create_tween().tween_property(_pivot, "rotation:y", front, 0.5).set_trans(Tween.TRANS_SINE)
	_retarget_camera()
	_update_caption()


func _toggle_spin() -> void:
	_auto_spin = not _auto_spin
	_spin_button.text = "Turntable: On" if _auto_spin else "Turntable: Off"


func _preview_play() -> void:
	_play_t = 1.4
	var found: Array[int] = []
	for i in 7:
		if GameState.has_note(i):
			found.append(i)
	Audio.play_note(found[randi() % found.size()])
	var tip: Vector3 = _model.call("flute_tip_global")
	FX.burst(_world, tip, Color(1.0, 0.85, 0.5), 14, 1.5, 0.08)


func _on_visibility_changed() -> void:
	if visible:
		_sync_from_state()


func _sync_from_state() -> void:
	var c := GameState.character
	_name_edit.text = c["name"]
	for key in _sliders.keys():
		(_sliders[key] as HSlider).set_value_no_signal(float(c.get(key, 1.0)))
	for key in _rows.keys():
		var list: Array = _rows[key]
		for i in list.size():
			(list[i] as Button).set_pressed_no_signal(i == int(c.get(key, 0)))
	if _model != null:
		_model.call("apply_appearance", c)
	_update_caption()


func _update_caption() -> void:
	if _title_label == null:
		return
	var c := GameState.character
	_title_label.text = str(c.get("name", "Traveler"))
	var hair_name: String = GameState.HAIR_STYLES[clampi(int(c.get("hair_style", 0)), 0, GameState.HAIR_STYLES.size() - 1)]
	var cloak_name: String = GameState.CLOAKS[clampi(int(c.get("cloak", 0)), 0, GameState.CLOAKS.size() - 1)]
	_caption.text = "%s  ·  %s" % [hair_name, cloak_name]


func _set_value(key: String, i: int) -> void:
	GameState.character[key] = i
	_sync_from_state()


func _on_slider(v: float, key: String) -> void:
	GameState.character[key] = v
	_model.call("apply_appearance", GameState.character)
	if key == "height":
		_retarget_camera()


func _on_name_changed(t: String) -> void:
	GameState.character["name"] = t.strip_edges() if t.strip_edges() != "" else "Traveler"
	_update_caption()


func _randomize() -> void:
	var c := GameState.character
	c["body_type"] = randi() % GameState.BODY_TYPES.size()
	c["skin"] = randi() % GameState.SKIN_TONES.size()
	c["hair_style"] = randi() % GameState.HAIR_STYLES.size()
	c["hair_color"] = randi() % GameState.HAIR_COLORS.size()
	c["eye_color"] = randi() % GameState.EYE_COLORS.size()
	c["eye_shape"] = randi() % GameState.EYE_SHAPES.size()
	c["brow_style"] = randi() % GameState.BROW_STYLES.size()
	c["marking"] = randi() % GameState.MARKINGS.size()
	c["marking_color"] = randi() % GameState.MARKING_COLORS.size()
	c["accessory"] = randi() % GameState.ACCESSORIES.size()
	c["cloak"] = randi() % GameState.CLOAKS.size()
	c["scarf_color"] = randi() % GameState.CLOTH_COLORS.size()
	c["tunic_color"] = randi() % GameState.CLOTH_COLORS.size()
	c["pants_color"] = randi() % GameState.LEATHER_COLORS.size()
	c["boots_color"] = randi() % GameState.LEATHER_COLORS.size()
	c["hat_color"] = randi() % GameState.CLOTH_COLORS.size()
	c["outfit"] = randi() % GameState.OUTFITS.size()
	c["tail"] = randi() % GameState.TAILS.size()
	c["height"] = randf_range(0.93, 1.05)
	c["build"] = randf_range(0.2, 0.8)
	c["head_size"] = randf_range(1.0, 1.3)
	_sync_from_state()


func _reset() -> void:
	var name_keep: String = GameState.character.get("name", "Traveler")
	var defaults := GameState.EXPLORER_LOOK.duplicate()
	defaults["body_type"] = GameState.character.get("body_type", 0)
	for k in defaults.keys():
		GameState.character[k] = defaults[k]
	GameState.character["name"] = name_keep
	_sync_from_state()


func _done() -> void:
	GameState.save_character()
	closed.emit()
