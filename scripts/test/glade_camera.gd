extends Camera3D
## Orbit camera for the style-test glade. Drag with a mouse button to look
## around, wheel to zoom, Space to toggle the slow automatic drift.

@export var target := Vector3(0.0, 1.7, -2.0)
@export var distance := 13.0
@export var yaw := 0.0
@export var pitch := -0.14

var auto := true
var _t := 0.0


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion and e.button_mask != 0:
		yaw -= e.relative.x * 0.005
		pitch = clampf(pitch - e.relative.y * 0.004, -1.1, 0.2)
		auto = false
	elif e is InputEventMouseButton and e.pressed:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP:
			distance = maxf(2.5, distance * 0.9)
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			distance = minf(32.0, distance * 1.1)
	elif e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_SPACE:
		auto = not auto


func _process(delta: float) -> void:
	_t += delta
	var y := yaw + (sin(_t * 0.08) * 0.35 if auto else 0.0)
	var off := Vector3(sin(y) * cos(pitch), -sin(pitch), cos(y) * cos(pitch)) * distance
	global_position = target + off
	look_at(target)
