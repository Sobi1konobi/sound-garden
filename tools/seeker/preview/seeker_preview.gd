extends Node3D
## Poses the Seeker through the game's animation states and saves a PNG of each
## (run: godot --path . res://tools/seeker/preview/seeker_preview.tscn -- --out /tmp/shots).
## Used to check the model after rebuilding it in Blender.

const Model := preload("res://scripts/player/character_model.gd")

var model: Node3D
var cam: Camera3D
var out_dir := "user://seeker_shots"

# name, speed, on_floor, vel_y, play, instrument, frames, camera yaw (deg), cam height, distance, extra
var shots := [
	["idle_front", 0.0, true, 0.0, 0.0, "flute", 90, 0.0, 1.0, 3.4, ""],
	["idle_back", 0.0, true, 0.0, 0.0, "flute", 30, 180.0, 1.0, 3.4, ""],
	["idle_three_q", 0.0, true, 0.0, 0.0, "flute", 30, 35.0, 1.1, 3.2, ""],
	["face", 0.0, true, 0.0, 0.0, "flute", 30, 10.0, 1.45, 0.9, "face"],
	["walk", 2.4, true, 0.0, 0.0, "flute", 52, 70.0, 1.0, 3.6, ""],
	["run", 6.5, true, 0.0, 0.0, "flute", 47, 70.0, 1.0, 3.8, ""],
	["jump", 3.0, false, 4.0, 0.0, "flute", 20, 60.0, 1.0, 3.8, ""],
	["fall", 3.0, false, -6.0, 0.0, "flute", 25, 60.0, 1.0, 3.8, ""],
	["flip", 3.0, false, 3.0, 0.0, "flute", 14, 80.0, 1.0, 4.0, "flip"],
	["dash", 8.0, true, 0.0, 0.0, "flute", 20, 75.0, 1.0, 4.0, "dash"],
	["flute", 0.0, true, 0.0, 1.0, "flute", 60, 25.0, 1.2, 2.6, ""],
	["harp", 0.0, true, 0.0, 1.0, "harp", 60, 25.0, 1.2, 2.6, ""],
	["violin", 0.0, true, 0.0, 1.0, "violin", 60, 25.0, 1.2, 2.6, ""],
	["trumpet", 0.0, true, 0.0, 1.0, "trumpet", 60, 25.0, 1.2, 2.6, ""],
]


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	for i in args.size():
		if args[i] == "--out" and i + 1 < args.size():
			out_dir = args[i + 1]
	DirAccess.make_dir_recursive_absolute(out_dir)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.11, 0.12, 0.14)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.55, 0.6, 0.7)
	e.ambient_light_energy = 0.55
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, -35, 0)
	sun.light_energy = 1.6
	sun.shadow_enabled = true
	add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-15, 150, 0)
	fill.light_energy = 0.6
	fill.light_color = Color(0.75, 0.85, 1.0)
	add_child(fill)
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(12, 12)
	floor_mi.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.2, 0.22, 0.2)
	floor_mi.material_override = fm
	add_child(floor_mi)
	model = Model.new()
	add_child(model)
	model.call("apply_appearance", GameState.character)
	model.call("set_instruments", true, "flute")
	model.call("set_violin", true)
	model.call("set_trumpet", true)
	cam = Camera3D.new()
	cam.fov = 40
	add_child(cam)
	cam.current = true
	_run.call_deferred()


func _run() -> void:
	for s in shots:
		var name: String = s[0]
		model.call("set_instruments", true, s[5])
		model.call("set_dashing", s[10] == "dash")
		var frames: int = s[6]
		for f in frames:
			if s[10] == "flip" and f == 0:
				model.call("start_flip")
			model.call("animate", 1.0 / 60.0, float(s[1]), bool(s[2]), float(s[3]), float(s[4]))
		var yaw := deg_to_rad(float(s[7]))
		var h: float = s[8]
		var d: float = s[9]
		var tgt := Vector3(0, h, 0)
		if s[10] == "face":
			tgt = Vector3(0, 1.45, 0)
		cam.fov = 40 if s[10] != "face" else 30
		cam.position = tgt + Vector3(sin(yaw) * d, 0.05 if s[10] == "face" else 0.15, -cos(yaw) * d)
		cam.look_at(tgt)
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.save_png(out_dir.path_join(name + ".png"))
		print("shot ", name)
	get_tree().quit()
