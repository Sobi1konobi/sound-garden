extends "res://scripts/gameplay/forest_creature.gd"
## Shared behaviour for the Forgotten Swamp's creatures, on top of the
## forest creatures' (the musical combo that defeats them): the water and
## ground under them, and toxic splashes.

var calm_note := -1          # unused (kept so older setup code still runs)
var label_height := 1.6

var _swamp: Node


func _ready() -> void:
	super._ready()
	add_to_group("violin_target")
	add_to_group("swamp_creature")
	_swamp = get_tree().get_first_node_in_group("swamp")


static func pick_calm_note(seed_value: int) -> int:
	var sc: Array = GameState.scale()
	return int(sc[seed_value % sc.size()])


## Creatures that hide (a submerged lurker) can't be fought meanwhile.
func _label_ok() -> bool:
	return true


## The violin's beam is just music to them: only the combo counts.
func on_violin(_n: int, _delta: float, _pos: Vector3) -> void:
	pass


## Hook: the beam is on it this frame (unused now).
func _on_beamed(_delta: float, _pos: Vector3) -> void:
	pass


## Height of the water or ground under a point (via the swamp).
func surface_at(p: Vector3) -> float:
	if _swamp == null:
		return 0.0
	return _swamp.call("surface_y", p.x, p.z)


func ground_at(p: Vector3) -> float:
	if _swamp == null:
		return 0.0
	return _swamp.call("ground_y", p.x, p.z)


## A toxic splash: hurts the traveler if they are within `radius`.
func splash_hurt(at: Vector3, radius: float) -> void:
	if _player == null:
		return
	if _player.global_position.distance_to(at) < radius + 0.4:
		_player.call("take_hit", at)
