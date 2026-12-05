extends Node3D
## A broken bridge of the Sunken Kingdom. Its stones lie scattered on the
## floor of the rift below; when it is restored they lift out of the dark one
## after another, turning slowly, and lock into place end to end.

signal restored

const ML := preload("res://scripts/world/mesh_lib.gd")
const FX := preload("res://scripts/gameplay/fx.gd")

var from := Vector3.ZERO           # world: near end (deck level)
var to := Vector3.ZERO             # world: far end
var width := 4.6
var rubble_y := -18.0              # where the stones lie
var stone_mat: Material
var trim_mat: Material
var glow_color := Color(0.4, 0.95, 1.0)

var _segs: Array[AnimatableBody3D] = []
var _slots: Array[Transform3D] = []
var _done := false


func _ready() -> void:
	var d := to - from
	var flat := Vector3(d.x, 0, d.z)
	var length := flat.length()
	var n := maxi(int(length / 4.0), 3)
	var seg_len := length / n
	var yaw := atan2(flat.x, flat.z)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(from.x * 13.0 + from.z * 7.0)
	for k in n:
		var t := (float(k) + 0.5) / n
		# a gentle arch over the rift
		var p := from.lerp(to, t) + Vector3(0, sin(t * PI) * 2.2, 0)
		var slot := Transform3D(Basis(Vector3.UP, yaw), p)
		_slots.append(slot)
		var body := AnimatableBody3D.new()
		body.sync_to_physics = false
		var deck := ML.mesh_instance(ML.box(Vector3(width, 0.7, seg_len * 0.98)), stone_mat)
		body.add_child(deck)
		# low parapets with glowing inlay
		for side in [-1.0, 1.0]:
			var rail := ML.mesh_instance(ML.box(Vector3(0.45, 0.9, seg_len * 0.98)), stone_mat)
			rail.position = Vector3(side * (width * 0.5 - 0.22), 0.75, 0)
			body.add_child(rail)
			var inlay := ML.mesh_instance(ML.box(Vector3(0.08, 0.12, seg_len * 0.9)), ML.emissive(glow_color, 2.2), false)
			inlay.position = Vector3(side * (width * 0.5 - 0.22), 1.15, 0)
			body.add_child(inlay)
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = Vector3(width, 0.7, seg_len)
		cs.shape = sh
		cs.disabled = true
		body.add_child(cs)
		# lying broken on the rift floor
		var lie := Vector3(p.x + rng.randf_range(-5, 5), rubble_y + rng.randf_range(0.2, 1.0), p.z + rng.randf_range(-5, 5))
		body.transform = Transform3D(Basis.from_euler(Vector3(rng.randf_range(-0.5, 0.5), rng.randf_range(0, TAU), rng.randf_range(-0.6, 0.6))), lie)
		add_child(body)
		_segs.append(body)


func is_restored() -> bool:
	return _done


## Lifts the stones into place (instantly if `now`).
func restore(now: bool = false) -> void:
	if _done:
		return
	_done = true
	for k in _segs.size():
		var b := _segs[k]
		var slot := _slots[k]
		if now:
			b.global_transform = slot
			(b.get_child(b.get_child_count() - 1) as CollisionShape3D).disabled = false
			continue
		var start := b.global_transform
		var delay := 0.35 * k
		var tw := b.create_tween()
		tw.tween_interval(delay)
		tw.tween_callback(func() -> void:
			FX.burst(get_parent(), start.origin, Color(0.6, 0.85, 1.0), 14, 2.5, 0.2)
			Audio.play_at("stone_grind", start.origin, -2.0, randf_range(0.8, 1.1)))
		tw.tween_method(func(k2: float) -> void:
			var e := k2 * k2 * (3.0 - 2.0 * k2)
			var xf := start.interpolate_with(slot, e)
			xf.origin += Vector3(0, sin(e * PI) * 3.0, 0)
			b.global_transform = xf
		, 0.0, 1.0, 2.6)
		tw.tween_callback(func() -> void:
			b.global_transform = slot
			(b.get_child(b.get_child_count() - 1) as CollisionShape3D).disabled = false
			FX.sparkle_burst(get_parent(), slot.origin + Vector3(0, 0.6, 0), glow_color, 10, 2.0, 0.14)
			Audio.play_at("thud", slot.origin, -4.0, 0.7))
	if not now:
		get_tree().create_timer(0.35 * _segs.size() + 2.8).timeout.connect(func() -> void: restored.emit())
	else:
		restored.emit()
