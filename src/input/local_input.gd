class_name LocalInput
extends Node
## Builds this device's InputFrame each tick from input actions and (optionally) touch controls.

var touch: TouchControls = null
var _seq: int = 0

func sample(tick: int) -> InputFrame:
	var f := InputFrame.new()
	_seq += 1
	f.seq = _seq
	f.tick = tick
	f.throttle = Input.get_action_strength("throttle") - Input.get_action_strength("brake")
	f.steer = Input.get_action_strength("steer_right") - Input.get_action_strength("steer_left")
	f.drift = Input.is_action_pressed("drift")
	f.fire = Input.is_action_pressed("fire")
	f.rear_modifier = Input.is_action_pressed("rear")
	f.look_back = Input.is_action_pressed("look_back")
	if touch != null and touch.is_visible_in_tree():
		touch.merge_into(f)
	return f.clamped()
