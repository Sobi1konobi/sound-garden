extends Node3D
## The style-test glade: a proof of concept for Sound Garden's "lush storybook
## realism" look (docs/style-guide.md). Not part of the game: open
## scenes/test/style_glade.tscn and press F6 to run it on its own.
##
## Keys: 1 Morning mist, 2 Golden hour, 3 Dusk. F fog on/off, H hide help,
## Space camera drift, Esc quit. Mouse drag looks around, wheel zooms.
## Run with `-- --shot=<file.png>` to save a screenshot after a few seconds
## and quit (handy for comparing looks).

const PRESETS := [
	{
		"name": "Morning mist",
		"sun_rot": Vector3(-12.0, 120.0, 0.0), "sun_color": Color(1.0, 0.88, 0.74), "sun_energy": 1.6,
		"fog": 0.035, "fog_albedo": Color(0.9, 0.95, 1.0), "mist": 0.35, "ambient": 0.8,
		"sky_top": Color(0.45, 0.6, 0.8), "sky_horizon": Color(0.86, 0.88, 0.86),
		"exposure": 1.0, "fireflies": 0.0, "pollen": 0.6, "glow": 0.6, "fill": 0.3,
	},
	{
		"name": "Golden hour",
		"sun_rot": Vector3(-17.0, 165.0, 0.0), "sun_color": Color(1.0, 0.78, 0.5), "sun_energy": 2.4,
		"fog": 0.018, "fog_albedo": Color(1.0, 0.93, 0.82), "mist": 0.18, "ambient": 0.7,
		"sky_top": Color(0.3, 0.47, 0.72), "sky_horizon": Color(0.98, 0.8, 0.58),
		"exposure": 1.0, "fireflies": 0.15, "pollen": 1.0, "glow": 1.0, "fill": 0.45,
	},
	{
		"name": "Dusk",
		"sun_rot": Vector3(-4.0, 200.0, 0.0), "sun_color": Color(1.0, 0.5, 0.34), "sun_energy": 0.9,
		"fog": 0.03, "fog_albedo": Color(0.75, 0.72, 0.95), "mist": 0.3, "ambient": 0.35,
		"sky_top": Color(0.1, 0.12, 0.3), "sky_horizon": Color(0.85, 0.45, 0.38),
		"exposure": 1.25, "fireflies": 1.0, "pollen": 0.3, "glow": 2.2, "fill": 0.25,
	},
]

@onready var env: Environment = $WorldEnvironment.environment
@onready var sun: DirectionalLight3D = $Sun
@onready var fill: DirectionalLight3D = $Fill
@onready var mist: FogVolume = $GroundMist
@onready var dresser: Node3D = $Dresser

var preset := 1
var _help: Label


func _ready() -> void:
	_build_help()
	_apply(preset, 0.0)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shot="):
			_screenshot(arg.trim_prefix("--shot="))
		elif arg.begins_with("--preset="):
			_apply(int(arg.trim_prefix("--preset=")) - 1, 0.0)
		elif arg.begins_with("--cam="):  # yaw,pitch,distance[,target x,y,z] (radians, metres)
			var v := arg.trim_prefix("--cam=").split_floats(",")
			var cam: Node = $Camera
			cam.yaw = v[0]
			cam.pitch = v[1]
			cam.distance = v[2]
			if v.size() >= 6:
				cam.target = Vector3(v[3], v[4], v[5])
			cam.auto = false


func _unhandled_input(e: InputEvent) -> void:
	if not (e is InputEventKey and e.pressed and not e.echo):
		return
	match e.keycode:
		KEY_1, KEY_2, KEY_3:
			_apply(e.keycode - KEY_1, 2.5)
		KEY_F:
			env.volumetric_fog_enabled = not env.volumetric_fog_enabled
			mist.visible = env.volumetric_fog_enabled
		KEY_H:
			_help.visible = not _help.visible
		KEY_ESCAPE:
			get_tree().quit()


func _apply(i: int, time: float) -> void:
	preset = clampi(i, 0, PRESETS.size() - 1)
	var p: Dictionary = PRESETS[preset]
	var sky_mat: ProceduralSkyMaterial = env.sky.sky_material
	var fog_mat: FogMaterial = mist.material
	if time <= 0.0:
		sun.rotation_degrees = p.sun_rot
		sun.light_color = p.sun_color
		sun.light_energy = p.sun_energy
		fill.light_energy = p.fill
		env.volumetric_fog_density = p.fog
		env.volumetric_fog_albedo = p.fog_albedo
		env.ambient_light_energy = p.ambient
		env.tonemap_exposure = p.exposure
		sky_mat.sky_top_color = p.sky_top
		sky_mat.sky_horizon_color = p.sky_horizon
		fog_mat.density = p.mist
	else:
		var tw := create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
		tw.tween_property(sun, "rotation_degrees", p.sun_rot, time)
		tw.tween_property(sun, "light_color", p.sun_color, time)
		tw.tween_property(sun, "light_energy", p.sun_energy, time)
		tw.tween_property(fill, "light_energy", p.fill, time)
		tw.tween_property(env, "volumetric_fog_density", p.fog, time)
		tw.tween_property(env, "volumetric_fog_albedo", p.fog_albedo, time)
		tw.tween_property(env, "ambient_light_energy", p.ambient, time)
		tw.tween_property(env, "tonemap_exposure", p.exposure, time)
		tw.tween_property(sky_mat, "sky_top_color", p.sky_top, time)
		tw.tween_property(sky_mat, "sky_horizon_color", p.sky_horizon, time)
		tw.tween_property(fog_mat, "density", p.mist, time)
	dresser.set_glow_boost(p.glow)
	if dresser.fireflies:
		dresser.fireflies.amount_ratio = p.fireflies
		dresser.pollen.amount_ratio = p.pollen
	if _help:
		_help.text = _help_text()


func _help_text() -> String:
	return "Sound Garden · style test glade   (%s)\n1 Morning mist   2 Golden hour   3 Dusk\nDrag: look around   Wheel: zoom   Space: camera drift   F: fog   H: hide   Esc: quit" % PRESETS[preset].name


func _build_help() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_help = Label.new()
	_help.position = Vector2(24, 18)
	_help.add_theme_font_override("font", load("res://fonts/Cardo-Regular.ttf"))
	_help.add_theme_font_size_override("font_size", 20)
	_help.add_theme_color_override("font_color", Color(1.0, 0.95, 0.85, 0.85))
	_help.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	_help.text = _help_text()
	layer.add_child(_help)


func _screenshot(path: String) -> void:
	_help.visible = false
	await get_tree().create_timer(6.0).timeout
	var img := get_viewport().get_texture().get_image()
	img.save_png(path)
	print("saved ", path)
	get_tree().quit()
