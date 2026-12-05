extends Node
## Keeps enemies out of one another. Every physics frame, any two enemies
## that overlap (by the size of their bodies) are eased apart: ground
## creatures slide along the ground (and can't be pushed through walls),
## flyers drift; a boss holds its ground and the others give way. A flyer
## passing well above a ground creature is left alone.
##
## Added to each region by main.gd.

const EASE := 10.0          # how quickly an overlap is worked out (per second)
const MAX_STEP := 0.35      # metres per frame, at most

var _rng := RandomNumberGenerator.new()


func _physics_process(delta: float) -> void:
	var es: Array[Node3D] = []
	for e in get_tree().get_nodes_in_group("enemy"):
		if not (e is Node3D) or not (e as Node3D).is_inside_tree() or not (e as Node3D).is_visible_in_tree():
			continue
		# a defeated creature drops its collision while it fades
		if e is CollisionObject3D and (e as CollisionObject3D).collision_layer == 0:
			continue
		es.append(e)
	var k := clampf(delta * EASE, 0.0, 1.0)
	for i in es.size():
		var a := es[i]
		var ra := radius_of(a)
		for j in range(i + 1, es.size()):
			var b := es[j]
			var rb := radius_of(b)
			var d := b.global_position - a.global_position
			var min_d := ra + rb
			if absf(d.y) > min_d * 1.1:
				continue
			var dh := Vector2(d.x, d.z)
			var dist := dh.length()
			if dist >= min_d:
				continue
			var n := dh / dist if dist > 0.001 else Vector2.from_angle(_rng.randf() * TAU)
			var wa := 0.0 if a.is_in_group("boss") else 1.0
			var wb := 0.0 if b.is_in_group("boss") else 1.0
			if wa + wb <= 0.0:
				continue
			var step := minf((min_d - dist) * k, MAX_STEP)
			_nudge(a, -n * step * wa / (wa + wb))
			_nudge(b, n * step * wb / (wa + wb))


func _nudge(e: Node3D, v: Vector2) -> void:
	if v.length_squared() < 1e-8:
		return
	var m := Vector3(v.x, 0.0, v.y)
	if e is CharacterBody3D and ((e as CharacterBody3D).collision_mask & 1) != 0:
		# slide it, so walls and rocks still stop it
		(e as CharacterBody3D).move_and_collide(m)
	else:
		e.global_position += m


## How much room an enemy takes up across: its own "sep_radius" if it set
## one, else the size of its collision shape (at least half a metre).
static func radius_of(e: Node3D) -> float:
	if e.has_meta("sep_radius"):
		return float(e.get_meta("sep_radius"))
	var r := 0.0
	for c in e.get_children():
		if c is CollisionShape3D and (c as CollisionShape3D).shape != null:
			var sh := (c as CollisionShape3D).shape
			var sc := (c as Node3D).global_basis.get_scale().x
			if sh is SphereShape3D:
				r = maxf(r, (sh as SphereShape3D).radius * sc + Vector2((c as Node3D).position.x, (c as Node3D).position.z).length())
			elif sh is CapsuleShape3D:
				r = maxf(r, (sh as CapsuleShape3D).radius * sc)
			elif sh is CylinderShape3D:
				r = maxf(r, (sh as CylinderShape3D).radius * sc)
			elif sh is BoxShape3D:
				var bs := (sh as BoxShape3D).size
				r = maxf(r, maxf(bs.x, bs.z) * 0.5 * sc)
	r = maxf(r, 0.5)
	e.set_meta("sep_radius", r)
	return r
