class_name RedlineEngine
extends RefCounted
## A REDLINE car's engine, gearbox and drag: speed and pedal in, acceleration out. The launch force is
## solved at setup so that a full-throttle start (gear shifts included) takes exactly stats.accel_0_100
## to 100 km/h, and drag is set so the pull runs out at stats.top_speed. Pure and deterministic.

const DT := 1.0 / 60.0
const KMH100 := 100.0 / 3.6
const SOLVE_STEPS := 8
const SOLVE_TICKS := 1800  ## give up on a car slower than 30 s to 100

var h: RedlineHandling
var top: float
var gears: int
var gear: int = 1
var rpm: float = 0.0  ## 0..1, as shown
var shifts: int = 0  ## upshifts so far
var _tops: PackedFloat32Array = []  ## m/s each gear runs out at
var _launch: float = 1.0  ## m/s² at the peak of the torque curve
var _drag_top: float = 0.0  ## aero drag (m/s²) at top speed
var _shift_left: float = 0.0

func setup(p_h: RedlineHandling, s: RedlineStats) -> void:
	h = p_h
	top = s.top_speed
	gears = maxi(1, s.gears)
	var first := maxf(h.first_gear_top, h.first_gear_min / top)
	_tops.clear()
	for i in gears:
		var f := pow(float(i) / maxf(1.0, gears - 1.0), h.gear_spread)
		_tops.append(top * h.top_gear_reach * lerpf(first, 1.0, f))
	_set_launch(KMH100 / s.accel_0_100)
	for i in SOLVE_STEPS:  # time to 100 is almost exactly 1 / launch force: converges in a few steps
		_set_launch(_launch * _time_to_100() / s.accel_0_100)
	reset()

func reset() -> void:
	gear = 1
	rpm = h.idle_rpm
	_shift_left = 0.0

func _set_launch(a: float) -> void:
	_launch = a
	_drag_top = _force(top, gears) - h.rolling_drag

func _time_to_100() -> float:
	gear = 1
	_shift_left = 0.0
	var v := 0.0
	for i in SOLVE_TICKS:
		shift(v, 1.0, DT)
		var a := pull(v, 1.0) - drag(v)
		if v + a * DT >= KMH100:
			return (i + (KMH100 - v) / (a * DT)) * DT
		v += a * DT
	return SOLVE_TICKS * DT

func gear_rpm(v: float, g: int) -> float:
	return v / _tops[g - 1]

func _torque(r: float) -> float:
	if r < h.torque_peak_rpm:
		return lerpf(h.torque_low, 1.0, smoothstep(0.0, h.torque_peak_rpm, r))
	return lerpf(1.0, h.torque_redline, smoothstep(h.torque_peak_rpm, 1.0, r))

func _force(v: float, g: int) -> float:
	return _launch * pow(maxf(1.0, v / h.pull_fade_speed), -h.pull_fade) * _torque(minf(1.0, gear_rpm(v, g)))

## Engine acceleration (m/s²) at speed `v` with this much gas, in the current gear.
func pull(v: float, throttle: float) -> float:
	return _force(v, maxi(1, gear)) * throttle * (h.shift_dip if _shift_left > 0.0 else 1.0)

func drag(v: float) -> float:
	return h.rolling_drag * minf(1.0, v) + _drag_top * pow(v / top, h.drag_power)

## Pick the gear for speed `v`. True on the tick of an upshift.
func shift(v: float, throttle: float, delta: float) -> bool:
	_shift_left = maxf(0.0, _shift_left - delta)
	gear = clampi(gear, 1, gears)
	if gear < gears and gear_rpm(v, gear) >= h.shift_up_rpm:
		gear += 1
		if throttle > 0.0:
			_shift_left = h.shift_time
		shifts += 1
		return true
	while gear > 1 and gear_rpm(v, gear - 1) < h.shift_down_rpm:
		gear -= 1
	return false

## The needle: follows the gear at speed, the gas pedal on the grid.
func update_rpm(v: float, throttle: float, spin: float, delta: float) -> void:
	var r := gear_rpm(v, maxi(1, gear))
	if gear <= 1:
		r = maxf(r, lerpf(h.idle_rpm, 1.0, maxf(spin, throttle * 0.8 if v < 1.0 else 0.0)))
	rpm = lerpf(rpm, clampf(r, h.idle_rpm, 1.0), 1.0 - exp(-h.rpm_follow * delta))
