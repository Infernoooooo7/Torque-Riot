class_name Kart
extends Node3D
## Arcade "kart on a ball" controller (SPEC §3). A frictionless, rotation-locked sphere RigidBody3D
## is pushed with impulses once per 60 Hz physics tick from the current InputFrame. The visual kart
## (KartVisual) follows the ball; heading is a scalar yaw owned here.

signal drift_started(direction: int)
signal drift_tier_changed(tier: int)
signal drift_ended(tier: int)
signal boost_started(tier: int)

const UP := Vector3.UP
const STEER_DEADZONE := 0.25
const MIN_GROUND_DOT := 0.5  ## cos(60°): steeper surfaces are walls

@export var tuning: KartTuning = preload("res://data/kart_tuning.tres")

var heading: float = 0.0  ## yaw in radians; 0 faces -Z
var drift_dir: int = 0  ## -1 left, 1 right, 0 not drifting
var drift_time: float = 0.0
var drift_tier: int = 0
var boost_tier: int = 0
var boost_time: float = 0.0
var stun_time: float = 0.0
var grounded: bool = false
var ground_normal: Vector3 = UP

var _input: InputFrame = InputFrame.new()
var _gravity: float = 9.8

@onready var ball: RigidBody3D = $Ball
@onready var visual: KartVisual = $Visual

func _ready() -> void:
	_gravity = float(ProjectSettings.get_setting("physics/3d/default_gravity"))
	var shape := SphereShape3D.new()
	shape.radius = tuning.ball_radius
	($Ball/Shape as CollisionShape3D).shape = shape
	ball.mass = tuning.ball_mass
	ball.top_level = true
	ball.global_position = global_position + UP * tuning.ball_radius
	heading = global_rotation.y
	visual.setup(self)

func set_input(frame: InputFrame) -> void:
	_input = frame.clamped()

func get_input() -> InputFrame:
	return _input

func forward_dir() -> Vector3:
	return Vector3(-sin(heading), 0.0, -cos(heading))

## Signed speed along the heading, m/s.
func get_speed() -> float:
	return _horizontal(ball.linear_velocity).dot(forward_dir())

func get_heading() -> float:
	return heading

func is_grounded() -> bool:
	return grounded

func is_drifting() -> bool:
	return drift_dir != 0

func is_boosting() -> bool:
	return boost_time > 0.0

## Position of the kart's contact point with the ground.
func get_kart_position() -> Vector3:
	return ball.global_position - UP * tuning.ball_radius

## Shared by drift release, boost pads and Overdrive Cell (SPEC §3).
func apply_boost(tier: int) -> void:
	tier = clampi(tier, 1, tuning.boost_duration.size())
	var prev_cap := tuning.speed_cap(boost_tier) if is_boosting() else tuning.max_speed
	boost_tier = maxi(tier, boost_tier if is_boosting() else 0)
	boost_time = maxf(boost_time, tuning.boost_duration[tier - 1])
	var impulse := tuning.boost_impulse[tier - 1]
	var v := ball.linear_velocity
	var fwd := forward_dir()
	# Boost always lifts at least to top speed + impulse (a drift bleeds speed; release must still pay off).
	var new_speed := minf(maxf(v.dot(fwd), tuning.max_speed) + impulse, maxf(prev_cap, tuning.speed_cap(boost_tier)))
	ball.linear_velocity = v + fwd * (new_speed - v.dot(fwd))
	boost_started.emit(tier)

## Host-side knockback event (SPEC §3): explicit impulse plus optional spin/stun.
func apply_knockback(velocity_change: Vector3, stun: float) -> void:
	ball.linear_velocity += velocity_change
	stun_time = maxf(stun_time, stun)
	_end_drift(false)

func _physics_process(delta: float) -> void:
	_probe_ground()
	var t := tuning
	var input := _input if stun_time <= 0.0 else InputFrame.new()
	stun_time = maxf(0.0, stun_time - delta)
	var v := ball.linear_velocity
	var vh := _horizontal(v)
	var fwd := forward_dir()
	var fwd_speed := vh.dot(fwd)
	var speed_ratio := absf(fwd_speed) / t.max_speed
	var control := 1.0 if grounded else t.air_control

	_update_drift(input, fwd_speed, delta)
	# Drift release may have boosted this tick: re-read the velocity so it isn't overwritten.
	v = ball.linear_velocity
	vh = _horizontal(v)

	# --- steering: turn rate depends on speed, so a stopped kart cannot spin in place
	var turn_deg := 0.0
	if is_drifting():
		var into := clampf(input.steer * drift_dir, -1.0, 1.0)
		turn_deg = drift_dir * lerpf(t.drift_turn_min, t.drift_turn_max, (into + 1.0) * 0.5)
		turn_deg *= minf(1.0, speed_ratio * 2.0)
	else:
		turn_deg = t.turn_rate_curve.sample(minf(speed_ratio, 1.0)) * input.steer
		if fwd_speed < -0.5:
			turn_deg = -turn_deg
	heading = wrapf(heading - deg_to_rad(turn_deg) * control * delta, -PI, PI)
	fwd = forward_dir()
	fwd_speed = vh.dot(fwd)

	# --- longitudinal
	boost_time = maxf(0.0, boost_time - delta)
	if boost_time <= 0.0:
		boost_tier = 0
	var cap := t.speed_cap(boost_tier)
	var throttle := 1.0 if is_boosting() else input.throttle
	var dv := Vector3.ZERO
	var speed_mag := vh.length()
	if throttle > 0.0:
		# Caps apply to total horizontal speed so a sliding (drifting) kart can't exceed them.
		if speed_mag < cap or fwd_speed < 0.0:
			var ratio := clampf(fwd_speed / cap, 0.0, 1.0)
			var a := t.accel * t.accel_curve.sample(ratio) * throttle * control
			dv += fwd * minf(a * delta, maxf(cap - speed_mag, 0.0) if fwd_speed >= 0.0 else a * delta)
	elif throttle < 0.0:
		if fwd_speed > 0.5:
			dv -= fwd * minf(t.brake_decel * -throttle * delta, fwd_speed) * control
		elif fwd_speed > -t.reverse_speed:
			var a_rev := t.accel * 0.6 * -throttle * control
			dv -= fwd * minf(a_rev * delta, t.reverse_speed + fwd_speed)
	elif grounded:
		dv -= fwd * fwd_speed * minf(1.0, t.coast_drag * delta)

	# Above the current cap (boost ended, knockback): bleed speed smoothly.
	if speed_mag > cap:
		dv -= vh.normalized() * minf(t.overspeed_decel * delta, speed_mag - cap)

	# --- grip: turn the velocity towards the heading, keeping its magnitude (arcade: corners and
	# drifts keep speed; low drift grip = the kart slides at an angle)
	if grounded and vh.length() > 0.1:
		var grip := t.drift_grip if is_drifting() else t.grip
		var desired := fwd if vh.dot(fwd) >= 0.0 else -fwd
		var turned := vh.normalized().slerp(desired, minf(1.0, grip * delta)) * vh.length()
		dv += turned - vh

	# --- gravity: extra pull, and hold an idle kart still on slopes
	dv += Vector3.DOWN * _gravity * (t.extra_gravity - 1.0) * delta
	if grounded and absf(input.throttle) < 0.05 and vh.length() < t.hold_speed and not is_boosting():
		var g_tangent := (Vector3.DOWN * _gravity * t.extra_gravity).slide(ground_normal)
		dv -= g_tangent * delta
		dv -= vh

	var new_v := v + dv
	if new_v.length() > t.hard_speed_cap:
		new_v = new_v.normalized() * t.hard_speed_cap
	ball.linear_velocity = new_v

func _update_drift(input: InputFrame, fwd_speed: float, delta: float) -> void:
	var t := tuning
	if not is_drifting():
		if input.drift and grounded and absf(input.steer) >= STEER_DEADZONE and fwd_speed >= t.drift_min_speed:
			drift_dir = 1 if input.steer > 0.0 else -1
			drift_time = 0.0
			drift_tier = 0
			drift_started.emit(drift_dir)
		return
	if not input.drift:
		_end_drift(true)
		return
	if fwd_speed < t.drift_min_speed * 0.5:
		_end_drift(false)
		return
	drift_time += delta
	var tier := 0
	for i in t.drift_tiers.size():
		if drift_time >= t.drift_tiers[i]:
			tier = i + 1
	if tier != drift_tier:
		drift_tier = tier
		drift_tier_changed.emit(tier)

func _end_drift(release_boost: bool) -> void:
	if not is_drifting():
		return
	var tier := drift_tier
	drift_dir = 0
	drift_time = 0.0
	drift_tier = 0
	drift_ended.emit(tier)
	if release_boost and tier > 0:
		apply_boost(tier)

func _probe_ground() -> void:
	var space := ball.get_world_3d().direct_space_state
	var from := ball.global_position
	var to := from + Vector3.DOWN * (tuning.ball_radius + tuning.ground_probe)
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.exclude = [ball.get_rid()]
	var hit := space.intersect_ray(q)
	# Only walkable surfaces count as ground (a ray grazing a wall face must not tilt the kart).
	grounded = not hit.is_empty() and (hit["normal"] as Vector3).dot(UP) > MIN_GROUND_DOT
	ground_normal = (hit["normal"] as Vector3) if grounded else UP

static func _horizontal(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)
