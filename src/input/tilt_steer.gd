class_name TiltSteer
extends RefCounted
## Tilt steering (Settings > Controls > Steering: Tilt): the phone's roll in landscape, read from the
## gravity sensor (accelerometer as a fallback), relative to the calibrated neutral -> steer -1..1.
## LocalInput samples it once per 60 Hz physics tick while it builds the InputFrame, so gameplay
## and the network still see only InputFrames. Pure rules are static (tests/unit/test_tilt_steer.gd).
##
## Godot's Android layer already turns sensor readings into the current screen's axes, but only
## when Android reports a configuration change, which a 180° landscape flip does not do; and
## DisplayServer.screen_get_orientation() returns the requested orientation (always sensor
## landscape here), not the current one. So the turned landscape is detected from the reading
## itself: the screen's up axis pointing down means the frame is turned 180°.

const TUNING: TiltTuning = preload("res://data/tilt_tuning.tres")

## Seam for tests (and any future source): returns the gravity reading in screen axes. Unset = the
## device's sensors.
static var gravity_override: Callable = Callable()

var tuning: TiltTuning = TUNING
var neutral_deg: float = 0.0  ## calibrated roll that reads as straight (Prefs access.tilt_neutral)
var sensitivity: float = 1.0  ## Prefs access.tilt_sensitivity
var _smoothed: float = 0.0
var _turned: bool = false

## The current reading: gravity sensor, else the accelerometer (includes motion; smoothing helps).
static func read_gravity() -> Vector3:
	if gravity_override.is_valid():
		return gravity_override.call()
	var g := Input.get_gravity()
	if g.is_zero_approx():
		g = Input.get_accelerometer()
	return g

## Roll in degrees from a reading in screen axes (x right, y up, z out of the screen); positive =
## right edge down. Measured against the horizontal plane, so how far the phone is reclined
## doesn't matter.
static func roll_deg(g: Vector3, t: TiltTuning) -> float:
	return rad_to_deg(atan2(t.sensor_x_sign * g.x, Vector2(g.y, g.z).length()))

## Is the reading's frame turned 180° (screen-up axis pointing down)? Keeps `was` near level.
static func is_turned(g: Vector3, was: bool, t: TiltTuning) -> bool:
	var limit := t.flip_threshold * g.length()
	if g.y < -limit:
		return true
	if g.y > limit:
		return false
	return was

## Roll as the player sees it on the screen, whichever way up the landscape is.
static func screen_roll_deg(g: Vector3, turned: bool, t: TiltTuning) -> float:
	return roll_deg(g, t) * (-1.0 if turned else 1.0)

## Roll relative to neutral -> steer. Dead zone in real degrees; full lock at full_lock_deg divided
## by the sensitivity; linear in between, clamped to -1..1.
static func steer_from_roll(roll: float, neutral: float, p_sensitivity: float, t: TiltTuning) -> float:
	var rel := wrapf(roll - neutral, -180.0, 180.0)
	var a := absf(rel)
	if a <= t.dead_zone_deg:
		return 0.0
	var lock := maxf(t.full_lock_deg / maxf(p_sensitivity, 0.01), t.dead_zone_deg + 0.01)
	return signf(rel) * clampf((a - t.dead_zone_deg) / (lock - t.dead_zone_deg), 0.0, 1.0)

## Exponential smoothing with time constant `tau`, the same result at any step size.
static func smooth(prev: float, target: float, dt: float, tau: float) -> float:
	if tau <= 0.0:
		return target
	return lerpf(prev, target, 1.0 - exp(-dt / tau))

func has_reading(g: Vector3) -> bool:
	return g.length() >= tuning.min_gravity

## Current screen roll (what Calibrate stores). 0 without a reading.
func current_roll_deg() -> float:
	var g := read_gravity()
	if not has_reading(g):
		return 0.0
	_turned = is_turned(g, _turned, tuning)
	return screen_roll_deg(g, _turned, tuning)

## One tick: the smoothed steer value.
func sample(dt: float) -> float:
	var g := read_gravity()
	var target := 0.0
	if has_reading(g):
		_turned = is_turned(g, _turned, tuning)
		target = steer_from_roll(screen_roll_deg(g, _turned, tuning), neutral_deg, sensitivity, tuning)
	_smoothed = smooth(_smoothed, target, dt, tuning.smoothing_s)
	return _smoothed

func reset() -> void:
	_smoothed = 0.0
