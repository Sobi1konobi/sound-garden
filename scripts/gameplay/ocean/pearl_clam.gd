extends Node3D
## A giant clam with a Moon Pearl inside. It stays shut until it hears a
## note played close by; then it yawns open and the pearl glows. Touch the
## pearl to take it.

signal collected

const ML := preload("res://scripts/world/mesh_lib.gd")
const FX := preload("res://scripts/gameplay/fx.gd")
const PitchMark := preload("res://scripts/gameplay/pitch_mark.gd")
const CK := preload("res://scripts/gameplay/creature_kit.gd")

var hear_range := 8.0
## 0: any note opens it. -1 / 1: only a LOW / HIGH note on the Tide Trumpet.
var pitch_need := 0
var _mark: Node3D
var _pitch_hint_cd := 0.0

var _lid: Node3D
var _pearl: MeshInstance3D
var _area: Area3D
var _light: OmniLight3D
var _open := false
var _taken := false
var _t := 0.0
var _hinted := false


func _ready() -> void:
	add_to_group("pearl_clam")
	var shell := CK.mat("chitin", Color(0.78, 0.74, 0.86), Color(0.5, 0.4, 0.8), 0.15)
	var inner := ML.std(Color(0.95, 0.9, 0.98), 0.25, 0.1)
	var base := ML.mesh_instance(_shell_mesh(), shell)
	add_child(base)
	ML.make_solid_convex(base)
	var lip := ML.mesh_instance(CK.ellipsoid(1.05, 0.18, 0.85), inner)
	lip.position = Vector3(0, 0.12, 0)
	add_child(lip)
	_lid = Node3D.new()
	_lid.position = Vector3(0, 0.1, -0.8)
	add_child(_lid)
	var top := ML.mesh_instance(_shell_mesh(), shell)
	top.rotation.x = PI
	top.position = Vector3(0, 0.02, 0.8)
	_lid.add_child(top)
	_pearl = ML.mesh_instance(ML.sphere(0.28, 18, 10), ML.emissive(Color(0.95, 0.95, 1.0), 1.2))
	(_pearl.material_override as StandardMaterial3D).roughness = 0.1
	_pearl.position = Vector3(0, 0.38, 0.05)
	add_child(_pearl)
	_light = OmniLight3D.new()
	_light.light_color = Color(0.85, 0.9, 1.0)
	_light.light_energy = 0.0
	_light.omni_range = 5.0
	_light.position = Vector3(0, 0.8, 0)
	add_child(_light)
	_area = Area3D.new()
	_area.collision_layer = 0
	_area.collision_mask = 2
	_area.monitoring = false
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = 1.3
	cs.shape = sh
	cs.position = Vector3(0, 0.5, 0)
	_area.add_child(cs)
	add_child(_area)
	_area.body_entered.connect(_on_body)
	GameState.note_played.connect(_on_note)
	if pitch_need != 0:
		_mark = PitchMark.make(pitch_need, 0.9)
		_mark.position = Vector3(0, 2.2, 0)
		add_child(_mark)
		# a deep-sea clam (low) or a sunrise clam (high)
		var tint := Color(0.35, 0.4, 0.85) if pitch_need < 0 else Color(1.0, 0.6, 0.55)
		for c in get_children():
			if c is MeshInstance3D and (c as MeshInstance3D).material_override is StandardMaterial3D and c != _pearl:
				var m := ((c as MeshInstance3D).material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
				m.albedo_color = m.albedo_color.lerp(tint, 0.45)
				(c as MeshInstance3D).material_override = m


static func _shell_mesh() -> ArrayMesh:
	# a fluted half-shell
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 8
	var segs := 20
	var pts: Array = []
	for r in rings + 1:
		var row: Array = []
		var v := float(r) / rings
		for s in segs + 1:
			var u := float(s) / segs
			var ang := PI * u
			var flute := 1.0 + 0.08 * sin(u * PI * 9.0)
			var rad := 1.1 * v * flute
			row.append(Vector3(cos(ang) * rad, -sin(v * PI * 0.5) * 0.45 * flute * (1.0 - v * 0.3) + (1.0 - v) * 0.0, -sin(ang) * rad * 0.85 + 0.0) + Vector3(0, 0, 0))
		pts.append(row)
	for r in rings:
		for s in segs:
			var a: Vector3 = pts[r][s]
			var b: Vector3 = pts[r][s + 1]
			var c: Vector3 = pts[r + 1][s]
			var d: Vector3 = pts[r + 1][s + 1]
			st.add_vertex(a)
			st.add_vertex(c)
			st.add_vertex(b)
			st.add_vertex(b)
			st.add_vertex(c)
			st.add_vertex(d)
	st.generate_normals()
	var m := st.commit()
	return m


func is_taken() -> bool:
	return _taken


func _on_note(_n: int, pos: Vector3) -> void:
	if _open or pos.distance_to(global_position) > hear_range:
		return
	if pitch_need != 0 and not GameState.heard_pitch(pitch_need):
		var t := Time.get_ticks_msec() * 0.001
		if t > _pitch_hint_cd:
			_pitch_hint_cd = t + 5.0
			FX.burst(get_parent(), global_position + Vector3(0, 0.6, 0), Color(1.0, 0.75, 0.35), 8, 1.2, 0.1)
			GameState.show_message("The clam shivers but stays shut. It only opens to a %s note on the Tide Trumpet\n(scroll the mouse wheel to change the trumpet's pitch)." % GameState.PITCH_NAMES[pitch_need], 4.0)
		return
	_open = true
	if _mark != null:
		_mark.call("finish")
		_mark = null
	_area.monitoring = true
	Audio.play_at("bubbles", global_position, -2.0, 0.8)
	FX.burst(get_parent(), global_position + Vector3(0, 0.6, 0), Color(0.85, 0.95, 1.0), 18, 2.0, 0.12)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_lid, "rotation:x", -1.05, 0.9).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_light, "light_energy", 1.4, 0.9)
	tw.tween_property(_pearl.material_override, "emission_energy_multiplier", 3.0, 0.9)


func _on_body(b: Node3D) -> void:
	if _taken or not b.is_in_group("player"):
		return
	_taken = true
	Audio.play("pickup", -2.0, 1.25)
	FX.sparkle_burst(get_parent(), _pearl.global_position, Color(1.0, 0.97, 0.9), 34, 3.0, 0.14)
	var tw := create_tween()
	tw.tween_property(_pearl, "scale", Vector3.ONE * 0.01, 0.35)
	tw.parallel().tween_property(_light, "light_energy", 0.0, 0.5)
	collected.emit()


func _process(delta: float) -> void:
	_t += delta
	if not _open:
		_lid.rotation.x = -0.05 - 0.05 * maxf(sin(_t * 0.7), 0.0)
		if not _hinted:
			var p := get_tree().get_first_node_in_group("player") as Node3D
			if p != null and p.global_position.distance_to(global_position) < 4.0 and not GameState.get_meta("hint_clam", false):
				_hinted = true
				GameState.set_meta("hint_clam", true)
				GameState.show_message("A giant clam, shut tight... perhaps a note would coax it open.", 4.0)
	elif not _taken:
		_pearl.position.y = 0.38 + sin(_t * 2.0) * 0.05
