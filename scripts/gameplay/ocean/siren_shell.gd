extends Node3D
## A siren's conch, left on a wreck: a fragment of a drowned ship's song.
## Swim up to it and it sings its fragment (and the fragment is yours to
## remember). Used in the Ship Graveyard, where the fragments together make
## the song that opens the galleon's treasure room. Also used as a "memory
## crystal" in the Singing Caverns (`style = "crystal"`).

signal learned(index: int)

const ML := preload("res://scripts/world/mesh_lib.gd")
const FX := preload("res://scripts/gameplay/fx.gd")
const CK := preload("res://scripts/gameplay/creature_kit.gd")

var notes: Array = [5, 6]
var index := 0                 # fragment number (0-based)
var style := "shell"           # "shell" | "crystal"
var title := "Fragment"
var trigger_range := 4.5

var _known := false
var _label: Label3D
var _visual: Node3D
var _light: OmniLight3D
var _t := 0.0
var _player: Node3D
var _sing_cd := 0.0


func _ready() -> void:
	_visual = Node3D.new()
	add_child(_visual)
	var col: Color = GameState.NOTE_COLORS[int(notes[0])]
	if style == "crystal":
		var cm := CK.mat("glass", col.lightened(0.35), col, 1.4)
		cm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		cm.albedo_color.a = 0.75
		for k in 5:
			var h := 2.6 + (3.6 if k == 0 else randf_range(0.6, 2.0))
			var cr := ML.mesh_instance(ML.cylinder(0.02, 0.45 if k == 0 else 0.25, h, 6), cm)
			cr.position = Vector3(0, h * 0.5, 0) if k == 0 else Vector3(cos(k * 1.7) * 0.7, h * 0.4, sin(k * 1.7) * 0.7)
			cr.rotation = Vector3(0.0 if k == 0 else 0.35 * sin(k * 2.3), 0, 0.0 if k == 0 else 0.35 * cos(k * 2.3))
			_visual.add_child(cr)
			if k == 0:
				ML.make_solid_convex(cr)
	else:
		var shell := CK.mat("chitin", Color(0.95, 0.82, 0.78), Color(1.0, 0.7, 0.75), 0.25)
		var pts: Array[Vector3] = []
		var radii: Array[float] = []
		for k in 10:
			var t := float(k) / 9.0
			var a := t * TAU * 1.6
			pts.append(Vector3(cos(a) * 0.35 * (1.0 - t), 0.25 + t * 0.9, sin(a) * 0.35 * (1.0 - t)))
			radii.append(lerpf(0.5, 0.05, t))
		var conch := ML.mesh_instance(CK.tube(pts, radii, 12), shell)
		conch.rotation.z = 1.2
		conch.position = Vector3(0.4, 1.2, 0)
		_visual.add_child(conch)
		var stand := ML.mesh_instance(ML.cylinder(0.5, 0.7, 1.0, 8), ML.std(Color(0.55, 0.5, 0.6), 0.9))
		stand.position = Vector3(0, 0.5, 0)
		_visual.add_child(stand)
		ML.make_solid_convex(stand)
	_light = OmniLight3D.new()
	_light.light_color = col
	_light.light_energy = 0.7
	_light.omni_range = 7.0
	_light.position = Vector3(0, 2.0, 0)
	add_child(_light)
	_label = FX.label(title, Color(0.9, 0.95, 1.0), 64, 0.006)
	_label.position = Vector3(0, 4.6 if style == "crystal" else 2.9, 0)
	_label.visible = false
	add_child(_label)


func is_known() -> bool:
	return _known


func sing() -> void:
	for k in notes.size():
		var n: int = int(notes[k])
		get_tree().create_timer(0.55 * k).timeout.connect(func() -> void:
			if is_inside_tree():
				Audio.play_harp_at(n, global_position + Vector3(0, 1.5, 0), 0.0)
				FX.note_spray(get_parent(), global_position + Vector3(0, 2.0, 0), GameState.NOTE_COLORS[n], 3, 1.2, 0.3))


func _process(delta: float) -> void:
	_t += delta
	_sing_cd = maxf(_sing_cd - delta, 0.0)
	_visual.rotation.y = sin(_t * 0.4) * 0.15
	_light.light_energy = 0.7 + 0.3 * sin(_t * 2.0)
	if _player == null:
		_player = get_tree().get_first_node_in_group("player") as Node3D
		return
	if _player.global_position.distance_to(global_position) > trigger_range or _sing_cd > 0.0:
		return
	_sing_cd = 6.0
	sing()
	var names: PackedStringArray = []
	for n in notes:
		names.append(GameState.NOTE_NAMES[int(n)])
	_label.text = "%s\n%s" % [title, "  ".join(names)]
	_label.visible = true
	if not _known:
		_known = true
		learned.emit(index)
