class_name SnapshotInterpolator
extends RefCounted
## Remote-kart smoothing (SPEC §10): keeps a short buffer of host states, renders `delay_ms` in the
## past with cubic Hermite interpolation on position+velocity and slerped rotation, and never
## extrapolates more than MAX_EXTRAPOLATION_MS past the newest state.

class Sample:
	var time_ms: float
	var position: Vector3
	var velocity: Vector3
	var rotation: Quaternion
	var flags: int

const MAX_SAMPLES := 32

var delay_ms: float = NetConstants.INTERP_DELAY_MS:
	set(v):
		delay_ms = clampf(v, NetConstants.INTERP_DELAY_MIN_MS, NetConstants.INTERP_DELAY_MAX_MS)
var samples: Array[Sample] = []

## Add a host state stamped with host time (ms). Older-or-equal times are ignored.
func push(time_ms: float, position: Vector3, velocity: Vector3, rotation: Quaternion, flags: int) -> bool:
	if not samples.is_empty() and time_ms <= samples[-1].time_ms:
		return false
	var s := Sample.new()
	s.time_ms = time_ms
	s.position = position
	s.velocity = velocity
	s.rotation = rotation
	s.flags = flags
	samples.append(s)
	if samples.size() > MAX_SAMPLES:
		samples.pop_front()
	return true

## State at host time `now_ms - delay_ms`. Returns {} when empty, else position/velocity/rotation/flags.
func sample_at(now_ms: float) -> Dictionary:
	if samples.is_empty():
		return {}
	var t := now_ms - delay_ms
	if t <= samples[0].time_ms:
		return _pack(samples[0].position, samples[0].velocity, samples[0].rotation, samples[0].flags)
	for i in range(samples.size() - 1, 0, -1):
		var a := samples[i - 1]
		var b := samples[i]
		if t >= a.time_ms and t <= b.time_ms:
			return _hermite(a, b, t)
	var last := samples[-1]
	var dt := minf(t - last.time_ms, NetConstants.MAX_EXTRAPOLATION_MS) / 1000.0
	return _pack(last.position + last.velocity * dt, last.velocity, last.rotation, last.flags)

static func _hermite(a: Sample, b: Sample, t: float) -> Dictionary:
	var span := (b.time_ms - a.time_ms) / 1000.0
	var u := (t - a.time_ms) / (b.time_ms - a.time_ms)
	var u2 := u * u
	var u3 := u2 * u
	var h00 := 2.0 * u3 - 3.0 * u2 + 1.0
	var h10 := u3 - 2.0 * u2 + u
	var h01 := -2.0 * u3 + 3.0 * u2
	var h11 := u3 - u2
	var pos := a.position * h00 + a.velocity * span * h10 + b.position * h01 + b.velocity * span * h11
	var vel := a.velocity.lerp(b.velocity, u)
	var rot := a.rotation.slerp(b.rotation, u)
	return _pack(pos, vel, rot, b.flags if u > 0.5 else a.flags)

static func _pack(p: Vector3, v: Vector3, r: Quaternion, f: int) -> Dictionary:
	return {"position": p, "velocity": v, "rotation": r, "flags": f}
