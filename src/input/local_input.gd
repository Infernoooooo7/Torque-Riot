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
## Settings > Controls > Steering: Tilt. The phone's roll steers; the touch stick only drives.
var tilt_steering: bool = false
var tilt := TiltSteer.new()

func _ready() -> void:
	if use_prefs:
		drift_toggle = bool(Prefs.get_value("access", "drift_toggle"))
		load_steering()
		Prefs.changed.connect(func(section: String, key: String) -> void:
			if section == "access" and key == "drift_toggle":
				drift_toggle = bool(Prefs.get_value("access", "drift_toggle"))
			if section == "access" and (key.is_empty() or key == "steering" or key.begins_with("tilt_")):
				load_steering())

func load_steering() -> void:
	tilt_steering = str(Prefs.get_value("access", "steering")) == "tilt"
	tilt.sensitivity = float(Prefs.get_value("access", "tilt_sensitivity"))
	tilt.neutral_deg = float(Prefs.get_value("access", "tilt_neutral"))
	if not tilt_steering:
		tilt.reset()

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
	var pad_steer := f.steer
	if touch != null and touch.is_visible_in_tree():
		touch.merge_into(f)
	if tilt_steering:
		# Sampled every tick so the smoothing never stalls; a held key / pad stick still wins.
		var tilted := tilt.sample(1.0 / NetConstants.TICK_RATE)
		f.steer = tilted if is_zero_approx(pad_steer) else pad_steer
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
