extends Node3D
## A brass marker over a puzzle that needs the Tide Trumpet at a set pitch:
## two glowing chevrons pointing up (HIGH) or down (LOW), bobbing gently,
## with a small label. Hidden once the puzzle is done (call `finish()`).

const ML := preload("res://scripts/world/mesh_lib.gd")
const FX := preload("res://scripts/gameplay/fx.gd")

var dir := 1
var label_size := 70

var _t := 0.0
var _chev: Node3D
var _label: Label3D


static func make(pitch: int, size: float = 1.0) -> Node3D:
	var m = (load("res://scripts/gameplay/pitch_mark.gd") as GDScript).new()
	m.dir = pitch
	m.scale = Vector3.ONE * size
	return m


func _ready() -> void:
	_chev = Node3D.new()
	add_child(_chev)
	var mat := ML.emissive(Color(1.0, 0.76, 0.3), 3.0, true)
	for k in 2:
		var pm := PrismMesh.new()
		pm.size = Vector3(0.6, 0.32, 0.1)
		var mi := ML.mesh_instance(pm, mat, false)
		mi.position = Vector3(0, (0.3 * k) * (1.0 if dir > 0 else -1.0), 0)
		if dir < 0:
			mi.rotation.z = PI
		_chev.add_child(mi)
	_label = FX.label("HIGH" if dir > 0 else "LOW", Color(1.0, 0.85, 0.45), label_size, 0.006)
	_label.outline_size = 12
	_label.outline_modulate = Color(0.15, 0.06, 0.0, 0.85)
	_label.position = Vector3(0, -0.45 if dir > 0 else 0.6, 0)
	add_child(_label)
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.75, 0.35)
	l.light_energy = 0.8
	l.omni_range = 3.0
	add_child(l)


func _process(delta: float) -> void:
	_t += delta
	_chev.position.y = sin(_t * 2.4) * 0.12 * dir
	_chev.rotation.y += delta * 1.2


## The puzzle is solved: the marker flares and fades.
func finish() -> void:
	FX.sparkle_burst(get_parent(), global_position, Color(1.0, 0.8, 0.4), 18, 2.0, 0.14)
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector3.ONE * 0.01, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_callback(queue_free)
