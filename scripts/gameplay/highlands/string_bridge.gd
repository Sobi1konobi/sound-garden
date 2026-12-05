extends Node3D
## A bridge of light strung between two anchor stones. Planks of glowing
## string-light appear one after another from the near anchor to the far one.
## Call build(a, b) after adding it to the tree (positions are global).

const ML := preload("res://scripts/world/mesh_lib.gd")
const FX := preload("res://scripts/gameplay/fx.gd")
const SP := preload("res://scripts/gameplay/highlands/sky_props.gd")

const WIDTH := 2.6
const PLANK := 1.1

var _planks: Array[Node3D] = []
var _shapes: Array[CollisionShape3D] = []
var _plank_mat: StandardMaterial3D
var _rail_mat: StandardMaterial3D


func build(a: Vector3, b: Vector3, instant: bool = false) -> void:
	_plank_mat = StandardMaterial3D.new()
	_plank_mat.albedo_color = Color(1.0, 0.95, 0.82, 0.78)
	_plank_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_plank_mat.emission_enabled = true
	_plank_mat.emission = Color(1.0, 0.86, 0.55)
	_plank_mat.emission_energy_multiplier = 1.3
	_plank_mat.roughness = 0.3
	_rail_mat = SP.string_mat(Color(1.0, 0.88, 0.6), 2.6)

	var flat := Vector3(b.x - a.x, 0, b.z - a.z)
	var length := a.distance_to(b)
	var count := maxi(int(ceil(length / PLANK)), 2)
	var side := Vector3(-flat.z, 0, flat.x).normalized()
	var sag := minf(length * 0.035, 1.4)
	var body := StaticBody3D.new()
	add_child(body)

	var pts: Array[Vector3] = []
	for i in count + 1:
		var t := float(i) / count
		pts.append(a.lerp(b, t) - Vector3(0, sin(t * PI) * sag, 0))

	for i in count:
		var p0 := pts[i]
		var p1 := pts[i + 1]
		var mid := (p0 + p1) * 0.5
		var dir := (p1 - p0)
		var seg_len := dir.length()
		var bas := Basis.looking_at(dir.normalized(), Vector3.UP)
		var plank := Node3D.new()
		plank.position = mid
		plank.basis = bas
		add_child(plank)
		var mi := ML.mesh_instance(ML.box(Vector3(WIDTH, 0.1, seg_len * 0.92)), _plank_mat, false)
		plank.add_child(mi)
		_planks.append(plank)
		# collision: the deck and low invisible walls along each side
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(WIDTH, 0.4, seg_len + 0.05)
		cs.shape = bs
		cs.transform = Transform3D(bas, mid - bas.y * 0.15)
		body.add_child(cs)
		_shapes.append(cs)
		for sgn: float in [-1.0, 1.0]:
			var wall := CollisionShape3D.new()
			var ws := BoxShape3D.new()
			ws.size = Vector3(0.2, 1.3, seg_len + 0.05)
			wall.shape = ws
			wall.transform = Transform3D(bas, mid + side * sgn * (WIDTH * 0.5 + 0.1) + Vector3(0, 0.6, 0))
			body.add_child(wall)
			_shapes.append(wall)
		# hangers from the rail to the deck every few planks
		if i % 3 == 0:
			for sgn: float in [-1.0, 1.0]:
				var foot := p0 + side * sgn * WIDTH * 0.5
				plank.add_child(_local_segment(plank, foot, foot + Vector3(0, 1.1, 0), 0.02))

	# the two glowing rails
	for sgn: float in [-1.0, 1.0]:
		for i in count:
			var r0 := pts[i] + side * sgn * WIDTH * 0.5 + Vector3(0, 1.1, 0)
			var r1 := pts[i + 1] + side * sgn * WIDTH * 0.5 + Vector3(0, 1.1, 0)
			_planks[i].add_child(_local_segment(_planks[i], r0, r1, 0.035))

	if instant:
		return
	for i in _planks.size():
		_planks[i].scale = Vector3(0.01, 0.01, 0.01)
		_planks[i].visible = false
	for cs in _shapes:
		cs.disabled = true
	_grow(count)


func _local_segment(parent: Node3D, ga: Vector3, gb: Vector3, r: float) -> MeshInstance3D:
	var la := parent.transform.affine_inverse() * ga
	var lb := parent.transform.affine_inverse() * gb
	return ML.segment(la, lb, r, _rail_mat)


func _grow(count: int) -> void:
	Audio.play("string_form", 0.0)
	var per := clampf(2.4 / count, 0.04, 0.12)
	for i in count:
		var plank := _planks[i]
		get_tree().create_timer(per * i).timeout.connect(func() -> void:
			if not is_instance_valid(plank):
				return
			plank.visible = true
			var tw := plank.create_tween()
			tw.tween_property(plank, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			for k in 3:
				var idx := i * 3 + k
				if idx < _shapes.size():
					_shapes[idx].disabled = false
			if i % 4 == 0:
				FX.burst(get_parent(), plank.global_position + Vector3(0, 0.3, 0), Color(1.0, 0.9, 0.6), 8, 2.0, 0.18)
		)
