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
const MIN_GROUND_DOT := 0.5  ## cos(60°): steeper surfaces are walls
const WORLD_MASK := 1
const KART_LAYER := 2
const PROBE_RADIUS_FRACTION := 0.6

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

## Smashed karts are hidden and frozen until respawn (SPEC §1).
var disabled: bool = false
## Wreck Echo: a smashed kart's translucent ghost that its owner still drives (SPEC §5.1).
var ghost: bool = false
## Host-set handling modifiers (1 = normal): surface zones (oil/tar), Harbor Shifts (rain), modes
## (Beacon holder). Multiply together.
var grip_mult: float = 1.0
var speed_mult: float = 1.0
var wet: float = 0.0  ## water on the ground under it: 0 dry .. 1 a storm (it slides, see the tuning's wet values)
var in_tar: bool = false  ## set by Surface Shots: tar grabs the wheels (fast speed bleed)
## Remote karts (clients) don't simulate: they show host state from snapshots (SPEC §10).
var remote: bool = false
var grid_throttle: float = 0.0  ## presentation: gas held while the race start holds the car (engine revs)
var _remote_velocity: Vector3 = Vector3.ZERO
var _input: InputFrame = InputFrame.new()
var _gravity: float = 9.8
var _probe_params: PhysicsShapeQueryParameters3D
var _no_stick_time: float = 0.0
var _hold_suspend_ticks: int = 0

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
	if remote:
		ball.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
		ball.freeze = true
	heading = global_rotation.y
	visual.setup(self)

func set_input(frame: InputFrame) -> void:
	_input = frame.clamped()

func get_input() -> InputFrame:
	return _input

func forward_dir() -> Vector3:
	return Vector3(-sin(heading), 0.0, -cos(heading))

## World velocity (host: physics; remote: from snapshots).
func get_velocity() -> Vector3:
	return _remote_velocity if remote else ball.linear_velocity

## Signed speed along the heading, m/s.
func get_speed() -> float:
	return _horizontal(get_velocity()).dot(forward_dir())

## Remote karts: apply an interpolated host state.
func apply_remote_state(pos: Vector3, velocity: Vector3, rot: Quaternion, flags: int) -> void:
	ball.global_position = pos + UP * tuning.ball_radius
	_remote_velocity = velocity
	heading = rot.get_euler().y
	drift_dir = 0
	if flags & Snapshot.F_DRIFTING:
		drift_dir = 1 if flags & Snapshot.F_DRIFT_RIGHT else -1
	drift_tier = (flags >> Snapshot.F_DRIFT_TIER_SHIFT) & 3
	boost_time = 1.0 if flags & Snapshot.F_BOOSTING else 0.0
	stun_time = 1.0 if flags & Snapshot.F_STUNNED else 0.0

## Wreck Echo ghost: see-through, passes through other karts, can't be hit or pick crates.
func set_ghost(value: bool) -> void:
	ghost = value
	visual.set_ghost_look(value)
	ball.collision_layer = 0 if value else KART_LAYER
	ball.collision_mask = WORLD_MASK if value else (WORLD_MASK | KART_LAYER)

func set_disabled(value: bool) -> void:
	disabled = value
	visual.visible = not value
	if not remote:
		ball.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
		ball.freeze = value
		ball.linear_velocity = Vector3.ZERO
	# A disabled (eliminated) kart must not block anyone (it is invisible).
	ball.collision_layer = 0 if value else KART_LAYER
	drift_dir = 0
	drift_tier = 0
	boost_time = 0.0
	stun_time = 0.0

## Teleport to a spawn point and re-enable (respawn).
func respawn_at(pos: Vector3, p_heading: float) -> void:
	heading = p_heading
	ball.global_position = pos + UP * tuning.ball_radius
	ball.linear_velocity = Vector3.ZERO
	_remote_velocity = Vector3.ZERO
	set_ghost(false)
	set_disabled(false)
	visual.snap_to_kart()

## Host-side state for snapshots.
func to_state(id: int, last_seq: int) -> Snapshot.KartState:
	var k := Snapshot.KartState.new()
	k.id = id
	k.position = get_kart_position()
	k.rotation = Quaternion(UP, heading)
	k.velocity = ball.linear_velocity
	k.flags = Snapshot.flags_for(self)
	k.last_input_seq = last_seq
	return k

## Up axis of the body on screen (REDLINE cars pitch with crests and jumps).
func visual_up() -> Vector3:
	return ground_normal if grounded else UP

## Clients: snapshot fields a car type reads for itself (RedlineCar: the nitro tank).
func apply_snapshot_extra(_state: Snapshot.KartState) -> void:
	pass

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
	# Moving forward: lift at least to top speed + impulse (release must always pay off).
	# Rolling backwards: just add the impulse (no instant flip from reverse to full forward speed).
	var fwd_now := v.dot(fwd)
	var base := maxf(fwd_now, tuning.max_speed) if fwd_now >= 0.0 else fwd_now
	var new_speed := minf(base + impulse, maxf(prev_cap, tuning.speed_cap(boost_tier)))
	ball.linear_velocity = v + fwd * (new_speed - v.dot(fwd))
	boost_started.emit(tier)

## Host: an outside force (Magnet Pulse) nudges the kart; the idle slope-hold must not cancel it.
func push(velocity_change: Vector3) -> void:
	ball.linear_velocity += velocity_change
	_hold_suspend_ticks = 2

## Host-side knockback event (SPEC §3): explicit impulse plus optional spin/stun.
func apply_knockback(velocity_change: Vector3, stun: float) -> void:
	ball.linear_velocity += velocity_change
	stun_time = maxf(stun_time, stun)
	_no_stick_time = tuning.knockback_air_time
	_end_drift(false)

func _physics_process(delta: float) -> void:
	_probe_ground()
	if remote or disabled:
		return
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
		turn_deg *= minf(1.0, speed_ratio / t.drift_full_turn_speed_ratio)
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
	var cap := t.speed_cap(boost_tier) * speed_mult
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
			var a_rev := t.accel * t.reverse_accel_factor * -throttle * control
			dv -= fwd * minf(a_rev * delta, t.reverse_speed + fwd_speed)
	elif grounded:
		dv -= fwd * fwd_speed * minf(1.0, t.coast_drag * delta)

	# Above the current cap (boost ended, knockback): bleed speed smoothly.
	if speed_mag > cap:
		# Tar (speed_mult < 1) grabs the wheels: bleed speed much faster than after a boost.
		var decel := t.overspeed_decel * (t.tar_drag_factor if in_tar else 1.0)
		dv -= vh.normalized() * minf(decel * delta, speed_mag - cap)

	# --- grip: turn the velocity towards the heading, keeping its magnitude (arcade: corners and
	# drifts keep speed; low drift grip = the kart slides at an angle)
	if grounded and vh.length() > 0.1:
		var grip := (t.drift_grip * lerpf(1.0, t.wet_drift_grip, wet) if is_drifting() else t.grip * lerpf(1.0, t.wet_grip, wet)) * grip_mult
		var desired := fwd if vh.dot(fwd) >= 0.0 else -fwd
		var turned := vh.normalized().slerp(desired, minf(1.0, grip * delta)) * vh.length()
		dv += turned - vh

	# --- gravity: extra pull, and hold an idle kart still on slopes
	dv += Vector3.DOWN * _gravity * (t.extra_gravity - 1.0) * delta
	_hold_suspend_ticks = maxi(0, _hold_suspend_ticks - 1)
	if grounded and absf(input.throttle) < 0.05 and vh.length() < t.hold_speed and not is_boosting() \
			and _hold_suspend_ticks == 0:
		var g_tangent := (Vector3.DOWN * _gravity * t.extra_gravity).slide(ground_normal)
		dv -= g_tangent * delta
		dv -= vh

	var new_v := v + dv
	# Stick to the ground: a grounded kart never moves away from the surface (removes the small
	# hops contact solving can produce at floor seams). Ramp launches keep their along-ramp velocity.
	_no_stick_time = maxf(0.0, _no_stick_time - delta)
	if grounded and _no_stick_time <= 0.0:
		var away := new_v.dot(ground_normal)
		if away > 0.0:
			new_v -= ground_normal * away
	if new_v.length() > t.hard_speed_cap:
		new_v = new_v.normalized() * t.hard_speed_cap
	ball.linear_velocity = new_v

func _update_drift(input: InputFrame, fwd_speed: float, delta: float) -> void:
	var t := tuning
	if not is_drifting():
		if input.drift and grounded and absf(input.steer) >= t.steer_deadzone and fwd_speed >= t.drift_min_speed:
			drift_dir = 1 if input.steer > 0.0 else -1
			drift_time = 0.0
			drift_tier = 0
			drift_started.emit(drift_dir)
		return
	if not input.drift:
		_end_drift(true)
		return
	if fwd_speed < t.drift_cancel_speed:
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

## Ground check by a short sphere cast (a single ray can slip through the shared edge of two
## floor shapes). Only walkable surfaces on the world layer count.
func _probe_ground() -> void:
	var space := ball.get_world_3d().direct_space_state
	if _probe_params == null:
		var probe := SphereShape3D.new()
		probe.radius = tuning.ball_radius * PROBE_RADIUS_FRACTION
		_probe_params = PhysicsShapeQueryParameters3D.new()
		_probe_params.shape = probe
		_probe_params.collision_mask = WORLD_MASK
		_probe_params.exclude = [ball.get_rid()]
	var drop := tuning.ball_radius * (1.0 - PROBE_RADIUS_FRACTION) + tuning.ground_probe
	_probe_params.transform = Transform3D(Basis(), ball.global_position)
	_probe_params.motion = Vector3.DOWN * drop
	var frac := space.cast_motion(_probe_params)
	grounded = false
	ground_normal = UP
	if frac.size() < 2 or frac[1] >= 1.0:
		return
	_probe_params.transform = Transform3D(Basis(), ball.global_position + Vector3.DOWN * drop * frac[1])
	_probe_params.motion = Vector3.ZERO
	var info := space.get_rest_info(_probe_params)
	if info.is_empty():
		return
	var n: Vector3 = info["normal"]
	if n.dot(UP) > MIN_GROUND_DOT:
		grounded = true
		ground_normal = n

static func _horizontal(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)
