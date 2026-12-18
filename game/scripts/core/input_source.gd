class_name InputSource
extends RefCounted
## Input abstraction: keyboard, gamepad (via InputMap) and touch all produce the same
## (move vector, dash) pair. The sim only ever sees quantized integers.

var touch: Node = null  # TouchControls or null
var _dash_latch := false


func frame_poll() -> void:
	if Input.is_action_just_pressed("dash"):
		_dash_latch = true
	if touch != null and touch.dash_pressed:
		_dash_latch = true
		touch.dash_pressed = false


func get_move() -> Vector2:
	var v := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if touch != null and touch.move.length_squared() > 0.0:
		v = touch.move
	return v


func consume_dash() -> bool:
	var d := _dash_latch
	_dash_latch = false
	return d


static func quantize(v: Vector2) -> Vector2i:
	var l := v.length()
	if l > 1.0:
		v /= l
	return Vector2i(int(round(v.x * 4.0)) * 25, int(round(v.y * 4.0)) * 25)
