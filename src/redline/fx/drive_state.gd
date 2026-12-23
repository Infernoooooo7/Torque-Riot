class_name RedlineDriveState
extends RefCounted
## What the show reads off one car each frame, for cars this device simulates and cars it only sees in
## snapshots alike: revs, gear, load, slide, nitro. A car that reports no revs (a rival on a LAN
## client) gets them worked out from its speed, with the same gearbox rules its engine sound uses.

const LOAD_FOLLOW := 9.0  ## /s
const REMOTE_FULL_ACCEL := 6.0  ## m/s² that reads as full throttle on a snapshot car
const CRUISE_LOAD := 0.6
const REV_FOLLOW := 12.0
const KMH := 3.6
const LOST := 45.0  ## m from the centreline: the hint is stale

var car: Kart
var voice: EngineVoice
var top_speed: float = 60.0  ## m/s without nitro
var speed: float = 0.0  ## m/s, never negative
var kmh: float = 0.0
var gear: int = 1
var rpm: float = 0.0  ## 0..1 of the rev range
var load: float = 0.0  ## 0..1 how hard the engine pulls
var throttle: float = 0.0  ## unsmoothed
var braking: float = 0.0
var slip: float = 0.0  ## rad, how far the car points away from its travel (unsigned)
var nitro: float = 0.0
var nitro_active: bool = false
var burn_level: int = 0  ## RedlineCar.BURN .. BLAST while the nitro burns
var wheelspin: float = 0.0
var drifting: bool = false
var grounded: bool = true
var _reports: bool = false  ## the car has real revs
var _last_speed: float = 0.0

func setup(p_car: Kart) -> void:
	car = p_car
	var rc := car as RedlineCar
	voice = engine_voice(car)
	top_speed = rc.stats.top_speed if rc != null and rc.stats != null else car.tuning.max_speed

static func engine_voice(k: Kart) -> EngineVoice:
	var rc := k as RedlineCar
	var id := rc.spec.engine_voice if rc != null and rc.spec != null else "v8_crossplane"
	return load("res://data/engines/%s.tres" % id)

## Nearest centreline sample, starting from the last one; looks round the whole lap after a jump (a
## respawn), where the nearby search would stay stuck on the old stretch.
static func sample_at(path: TrackPath, p: Vector3, hint: int) -> int:
	var i := path.closest(p, hint)
	return i if hint < 0 or path.positions[i].distance_squared_to(p) < LOST * LOST else path.closest(p)

func update(delta: float) -> void:
	var v := car.get_velocity()
	speed = v.length()
	kmh = speed * KMH
	var along := car.get_speed()
	var ratio := speed / maxf(top_speed, 1.0)
	var rc := car as RedlineCar
	grounded = car.is_grounded() or (car.remote and absf(v.y) < 3.0)
	drifting = car.is_drifting()
	nitro = rc.nitro if rc != null else 0.0
	nitro_active = (rc != null and rc.nitro_active) or (car.remote and car.is_boosting())
	burn_level = rc.nitro_level if rc != null and rc.nitro_active else (1 if nitro_active else 0)
	wheelspin = rc.wheelspin if rc != null else 0.0
	var side := Vector2(v.x, v.z)
	slip = 0.0
	if side.length_squared() > 4.0:
		slip = absf(rc.slip) if rc != null and rc.slip != 0.0 else absf(Vector2(-sin(car.heading), -cos(car.heading)).angle_to(side))
		if along < 0.0:
			slip = 0.0
	_read_pedals(along, ratio, delta)
	load = lerpf(load, throttle, 1.0 - exp(-LOAD_FOLLOW * delta))
	if rc != null and rc.rpm > 0.0:
		_reports = true
	if _reports:
		rpm = rc.rpm
		gear = rc.gear
	else:
		gear = EngineSound.next_gear(ratio, maxi(1, gear), voice)
		var want := EngineSound.rpm_at(ratio, gear, voice, load)
		rpm = lerpf(rpm, inverse_lerp(voice.idle_rpm, voice.redline_rpm, want), 1.0 - exp(-REV_FOLLOW * delta))
	if car.grid_throttle > 0.0 and speed < 2.0:  # revving on the grid
		rpm = maxf(rpm, car.grid_throttle * 0.8)
	_last_speed = along

func _read_pedals(along: float, ratio: float, delta: float) -> void:
	if car.remote:  # snapshots carry no pedals: read them from how the car speeds up
		var accel := (along - _last_speed) / maxf(delta, 0.001)
		throttle = clampf(accel / REMOTE_FULL_ACCEL, 0.0, 1.0)
		if ratio > 0.85 and accel > -1.0:
			throttle = maxf(throttle, CRUISE_LOAD)
		braking = clampf(-accel / (REMOTE_FULL_ACCEL * 1.5), 0.0, 1.0)
		if accel > -REMOTE_FULL_ACCEL:
			braking = 0.0
		return
	var f := car.get_input()
	throttle = maxf(maxf(f.throttle, 0.0), car.grid_throttle)
	braking = maxf(-f.throttle, 0.0) if along > 1.0 else 0.0
