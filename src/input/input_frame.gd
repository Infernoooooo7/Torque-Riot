class_name InputFrame
extends RefCounted
## One tick of driver input. Every input source (touch, keyboard, gamepad, bots, tests, network)
## produces these; gameplay reads nothing else (SPEC §3).

var seq: int = 0
var tick: int = 0
var throttle: float = 0.0  ## -1 (brake/reverse) .. 1 (full gas)
var steer: float = 0.0  ## -1 (left) .. 1 (right)
var drift: bool = false
var fire: bool = false
var rear_modifier: bool = false
var look_back: bool = false

static func make(p_throttle: float = 0.0, p_steer: float = 0.0, p_drift: bool = false,
		p_fire: bool = false, p_rear: bool = false, p_look_back: bool = false) -> InputFrame:
	var f := InputFrame.new()
	f.throttle = p_throttle
	f.steer = p_steer
	f.drift = p_drift
	f.fire = p_fire
	f.rear_modifier = p_rear
	f.look_back = p_look_back
	return f

## Copy with analog values clamped to [-1, 1] and NaN replaced by 0 (host-side validation).
func clamped() -> InputFrame:
	var f := duplicate_frame()
	f.throttle = 0.0 if is_nan(throttle) else clampf(throttle, -1.0, 1.0)
	f.steer = 0.0 if is_nan(steer) else clampf(steer, -1.0, 1.0)
	return f

func duplicate_frame() -> InputFrame:
	return InputFrame.from_array(to_array())

func to_array() -> Array:
	return [seq, tick, throttle, steer, drift, fire, rear_modifier, look_back]

static func from_array(a: Array) -> InputFrame:
	var f := InputFrame.new()
	if a.size() != 8:
		return f
	f.seq = int(a[0])
	f.tick = int(a[1])
	f.throttle = float(a[2])
	f.steer = float(a[3])
	f.drift = bool(a[4])
	f.fire = bool(a[5])
	f.rear_modifier = bool(a[6])
	f.look_back = bool(a[7])
	return f
