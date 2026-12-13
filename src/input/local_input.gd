class_name LocalInput
extends Node
## Builds this device's InputFrame each tick from input actions and (optionally) touch controls.

var touch: TouchControls = null
var _seq: int = 0
## Accessibility: Drift as a toggle (tap to start, tap again to stop) instead of hold.
var drift_toggle: bool = false
var use_prefs: bool = true
var _drift_was_down: bool = false
var _drift_on: bool = false

func _ready() -> void:
	if use_prefs:
		drift_toggle = bool(Prefs.get_value("access", "drift_toggle"))
		Prefs.changed.connect(func(section: String, key: String) -> void:
			if section == "access" and key == "drift_toggle":
				drift_toggle = bool(Prefs.get_value("access", "drift_toggle")))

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
	f.drift = apply_drift_mode(f.drift)
	return f.clamped()

## Hold: pass through. Toggle: each new press flips drifting on/off.
func apply_drift_mode(down: bool) -> bool:
	if not drift_toggle:
		_drift_was_down = down
		_drift_on = false
		return down
	if down and not _drift_was_down:
		_drift_on = not _drift_on
	_drift_was_down = down
	return _drift_on
